--!strict

local GravityMath = require("./GravityMath")
local StateGraph = require("./StateGraph")
local Types = require("./Types")

type UnitAxis = Types.UnitAxis
type Vec3 = Types.Vec3
type StateNodeKey = Types.StateNodeKey
type GeneratedWorld = Types.GeneratedWorld
type GraphData = StateGraph.GraphData

export type WardenAlertState = "Patrol" | "Investigate" | "Pursue"

export type WardenAgent = {
	id: number,
	state: WardenAlertState,
	currentNodeKey: StateNodeKey,
	nextNodeKey: StateNodeKey?,
	pathQueue: { StateNodeKey },
	segmentProgress: number,
	downAxis: UnitAxis,
	roomId: number,
	worldPos: Vec3,
	forward: Vec3,
	baseSpeed: number,
	speedBonus: number,
	alertTimer: number,
	visitedAt: { [StateNodeKey]: number },
}

export type WardenSystem = {
	graph: GraphData,
	world: GeneratedWorld,
	elapsed: number,
	wardens: { WardenAgent },
}

local WardenBrain = {}

WardenBrain.VISION_RANGE = 96.0
WardenBrain.VISION_COS_HALF_ANGLE = 0.42 -- ~65 deg half-cone across open Atriums
WardenBrain.WARDEN_TAG_RADIUS = 5.2

function WardenBrain.recommendedWardenCount(delveFloor: number): number
	return math.clamp(1 + math.floor(math.max(0, delveFloor - 1) / 1), 1, 3)
end

local function pickNextPatrolGoal(system: WardenSystem, warden: WardenAgent): StateNodeKey
	local roomById: { [number]: Types.PlacedRoom } = {}
	for _, r in system.world.rooms do
		roomById[r.id] = r
	end

	local bestKey = warden.currentNodeKey
	local bestScore = -math.huge

	for idx, key in system.graph.nodeOrder do
		if key ~= warden.currentNodeKey then
			local node = system.graph.nodes[key]
			local lastVisit = warden.visitedAt[key] or -50
			local staleness = system.elapsed - lastVisit
			local room = roomById[node.roomId]
			local hubBonus = 0
			if room then
				if room.category == "Atrium" then
					hubBonus = 14
				elseif room.hasShrine or room.hasVault then
					hubBonus = 10
				end
			end
			-- Deterministic tie-break offset per warden id so multiple Wardens fan out across axes
			local spread = ((idx * 17 + warden.id * 31) % 11) * 0.7
			local score = staleness + hubBonus + spread
			if score > bestScore then
				bestScore = score
				bestKey = key
			end
		end
	end

	return bestKey
end

local function assignRouteTo(system: WardenSystem, warden: WardenAgent, goalKey: StateNodeKey)
	local anchor = warden.nextNodeKey or warden.currentNodeKey
	local path, _ = StateGraph.shortestPath(system.graph, anchor, goalKey)
	local queue: { StateNodeKey } = {}
	for i = 2, #path do
		table.insert(queue, path[i])
	end
	warden.pathQueue = queue
	if warden.nextNodeKey == nil and #warden.pathQueue > 0 then
		warden.nextNodeKey = table.remove(warden.pathQueue, 1)
		warden.segmentProgress = 0.0
	end
end

function WardenBrain.createSystem(
	world: GeneratedWorld,
	wardenCount: number,
	avoidRoomId: number
): WardenSystem
	local graph = StateGraph.build(world.rooms, world.connections, world.cellSize)
	local candidates: { StateNodeKey } = {}
	for _, key in graph.nodeOrder do
		local n = graph.nodes[key]
		if n.roomId ~= avoidRoomId then
			table.insert(candidates, key)
		end
	end
	if #candidates == 0 then
		candidates = table.clone(graph.nodeOrder)
	end

	local wardens: { WardenAgent } = {}
	local count = math.max(1, wardenCount)
	for i = 1, count do
		local pickIdx = (((i - 1) * math.max(1, math.floor(#candidates / count))) % #candidates) + 1
		local spawnKey = candidates[pickIdx]
		local spawnNode = graph.nodes[spawnKey]
		local orthos = GravityMath.getOrthogonalAxes(spawnNode.downAxis)
		local agent: WardenAgent = {
			id = i,
			state = "Patrol",
			currentNodeKey = spawnKey,
			nextNodeKey = nil,
			pathQueue = {},
			segmentProgress = 0.0,
			downAxis = spawnNode.downAxis,
			roomId = spawnNode.roomId,
			worldPos = spawnNode.worldPos,
			forward = GravityMath.axisToVec3(orthos[1]),
			baseSpeed = 16.5 + (i - 1) * 1.2,
			speedBonus = 0.0,
			alertTimer = 0.0,
			visitedAt = { [spawnKey] = 0.0 },
		}
		table.insert(wardens, agent)
	end

	local sys: WardenSystem = {
		graph = graph,
		world = world,
		elapsed = 0.0,
		wardens = wardens,
	}

	for _, w in sys.wardens do
		local goal = pickNextPatrolGoal(sys, w)
		assignRouteTo(sys, w, goal)
	end

	return sys
end

function WardenBrain.canSpotTarget(
	warden: WardenAgent,
	targetPos: Vec3,
	hasUnobstructedLOS: boolean
): boolean
	if not hasUnobstructedLOS then
		return false
	end
	local toTarget = GravityMath.sub(targetPos, warden.worldPos)
	local dist = GravityMath.length(toTarget)
	if dist < 0.01 then
		return true
	end
	if dist > WardenBrain.VISION_RANGE then
		return false
	end
	-- Very close proximity sense (3.5 studs) always detects even behind
	if dist <= 3.5 then
		return true
	end
	local dir = GravityMath.scale(toTarget, 1 / dist)
	local cosAngle = GravityMath.dot(GravityMath.normalize(warden.forward), dir)
	return cosAngle >= WardenBrain.VISION_COS_HALF_ANGLE
end

-- Dispatches the nearest Warden in G_state graph distance (not naive 3D Euclidean distance!)
function WardenBrain.notifySoundPing(
	system: WardenSystem,
	roomId: number,
	downAxis: UnitAxis
): number?
	local targetKey = StateGraph.makeKey(roomId, downAxis)
	if not system.graph.nodes[targetKey] then
		local fallbackRoom = system.world.rooms[roomId]
		if not fallbackRoom then
			return nil
		end
		targetKey = StateGraph.makeKey(roomId, fallbackRoom.walkableDowns[1])
	end

	local bestWarden: WardenAgent? = nil
	local bestGraphCost = math.huge

	for _, w in system.wardens do
		if w.state ~= "Pursue" then
			local anchor = w.nextNodeKey or w.currentNodeKey
			local _, cost = StateGraph.shortestPath(system.graph, anchor, targetKey)
			if cost < bestGraphCost then
				bestGraphCost = cost
				bestWarden = w
			end
		end
	end

	if bestWarden ~= nil then
		bestWarden.state = "Investigate"
		bestWarden.alertTimer = 9.0
		assignRouteTo(system, bestWarden, targetKey)
		return bestWarden.id
	end
	return nil
end

function WardenBrain.escalateAllWardens(system: WardenSystem)
	for _, w in system.wardens do
		w.speedBonus += 1.8
	end
end

export type PlayerObservation = {
	playerId: string,
	roomId: number,
	downAxis: UnitAxis,
	position: Vec3,
	visibleToWarden: { [number]: boolean },
}

-- Steps all Wardens along G_state and returns the playerId if any Warden achieved a tag!
function WardenBrain.step(system: WardenSystem, dt: number, target: PlayerObservation?): string?
	system.elapsed += dt

	for _, w in system.wardens do
		if w.alertTimer > 0 then
			w.alertTimer = math.max(0, w.alertTimer - dt)
			if w.alertTimer == 0 and w.state ~= "Patrol" then
				w.state = "Patrol"
			end
		end

		-- Check cross-axis 3D vision cone
		if target ~= nil then
			local hasLOS = target.visibleToWarden[w.id] == true
			if WardenBrain.canSpotTarget(w, target.position, hasLOS) then
				local targetKey = StateGraph.makeKey(target.roomId, target.downAxis)
				if not system.graph.nodes[targetKey] then
					local r = system.world.rooms[target.roomId] or system.world.rooms[1]
					targetKey = StateGraph.makeKey(r.id, r.walkableDowns[1])
				end
				w.state = "Pursue"
				w.alertTimer = 7.0
				assignRouteTo(system, w, targetKey)
			end
		end

		if w.nextNodeKey == nil then
			if #w.pathQueue > 0 then
				w.nextNodeKey = table.remove(w.pathQueue, 1)
				w.segmentProgress = 0.0
			else
				if w.state ~= "Pursue" then
					w.state = "Patrol"
				end
				local nextGoal = pickNextPatrolGoal(system, w)
				assignRouteTo(system, w, nextGoal)
			end
		end

		local fromNode = system.graph.nodes[w.currentNodeKey]
		local toNode = if w.nextNodeKey ~= nil then system.graph.nodes[w.nextNodeKey] else nil

		if fromNode and toNode then
			local segDist = math.max(4.0, GravityMath.distance(fromNode.worldPos, toNode.worldPos))
			local stateMult = if w.state == "Pursue"
				then 1.34
				elseif w.state == "Investigate" then 1.15
				else 1.0
			local speed = (w.baseSpeed + w.speedBonus) * stateMult
			w.segmentProgress += (speed * dt) / segDist

			local dir = GravityMath.sub(toNode.worldPos, fromNode.worldPos)
			if GravityMath.length(dir) > 0.05 then
				local upVec = GravityMath.scale(GravityMath.axisToVec3(w.downAxis), -1)
				local planar = GravityMath.projectOntoPlane(dir, upVec)
				if GravityMath.length(planar) > 0.05 then
					w.forward = GravityMath.normalize(planar)
				else
					w.forward = GravityMath.normalize(dir)
				end
			end

			if w.segmentProgress >= 0.55 then
				w.downAxis = toNode.downAxis
				w.roomId = toNode.roomId
			end

			if w.segmentProgress >= 1.0 then
				w.currentNodeKey = toNode.key
				w.downAxis = toNode.downAxis
				w.roomId = toNode.roomId
				w.worldPos = toNode.worldPos
				w.visitedAt[toNode.key] = system.elapsed
				w.nextNodeKey = nil
				w.segmentProgress = 0.0
			else
				w.worldPos =
					GravityMath.lerpVec3(fromNode.worldPos, toNode.worldPos, w.segmentProgress)
			end
		elseif fromNode then
			w.worldPos = fromNode.worldPos
			w.downAxis = fromNode.downAxis
			w.roomId = fromNode.roomId
		end

		-- Check Solo Tag contact
		if target ~= nil then
			local hasLOS = target.visibleToWarden[w.id] == true
			if
				hasLOS
				and GravityMath.distance(w.worldPos, target.position)
					<= WardenBrain.WARDEN_TAG_RADIUS
			then
				return target.playerId
			end
		end
	end

	return nil
end

return WardenBrain
