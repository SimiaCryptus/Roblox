--!strict

local GravityMath = require("./GravityMath")
local RoomArchetypes = require("./RoomArchetypes")
local Types = require("./Types")

type UnitAxis = Types.UnitAxis
type Vec3 = Types.Vec3
type PlacedRoom = Types.PlacedRoom
type WorldConnection = Types.WorldConnection
type StateNode = Types.StateNode
type StateNodeKey = Types.StateNodeKey
type WorldInvariantsReport = Types.WorldInvariantsReport

export type GraphData = {
	nodes: { [StateNodeKey]: StateNode },
	nodeOrder: { StateNodeKey },
}

local StateGraph = {}

function StateGraph.makeKey(roomId: number, downAxis: UnitAxis): StateNodeKey
	return `{roomId}:{downAxis}`
end

local WALL_INSET = 1.5

local function computeRoomCenterWorld(room: PlacedRoom, cellSize: number): Vec3
	local sx, sy, sz = 0, 0, 0
	local count = math.max(#room.worldCells, 1)
	for _, c in room.worldCells do
		sx += c.x * cellSize
		sy += c.y * cellSize
		sz += c.z * cellSize
	end
	return { x = sx / count, y = sy / count, z = sz / count }
end

function StateGraph.roomBoundsWorld(room: PlacedRoom, cellSize: number): (Vec3, Vec3)
	local half = cellSize * 0.5
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge

	for _, c in room.worldCells do
		local cx = c.x * cellSize
		local cy = c.y * cellSize
		local cz = c.z * cellSize
		minX = math.min(minX, cx - half)
		minY = math.min(minY, cy - half)
		minZ = math.min(minZ, cz - half)
		maxX = math.max(maxX, cx + half)
		maxY = math.max(maxY, cy + half)
		maxZ = math.max(maxZ, cz + half)
	end

	return { x = minX, y = minY, z = minZ }, { x = maxX, y = maxY, z = maxZ }
end

function StateGraph.innerHalfExtentAlong(room: PlacedRoom, axis: UnitAxis, cellSize: number): number
	local minB, maxB = StateGraph.roomBoundsWorld(room, cellSize)
	local pair = GravityMath.axisPair(axis)
	local span = if pair == "X"
		then (maxB.x - minB.x)
		elseif pair == "Y" then (maxB.y - minB.y)
		else (maxB.z - minB.z)
	return math.max(4.0, span * 0.5 - WALL_INSET)
end

function StateGraph.surfaceWorldPos(room: PlacedRoom, downAxis: UnitAxis, cellSize: number): Vec3
	local center = computeRoomCenterWorld(room, cellSize)
	local minB, maxB = StateGraph.roomBoundsWorld(room, cellSize)
	if downAxis == "NegY" then
		return { x = center.x, y = minB.y + WALL_INSET, z = center.z }
	elseif downAxis == "PosY" then
		return { x = center.x, y = maxB.y - WALL_INSET, z = center.z }
	elseif downAxis == "NegX" then
		return { x = minB.x + WALL_INSET, y = center.y, z = center.z }
	elseif downAxis == "PosX" then
		return { x = maxB.x - WALL_INSET, y = center.y, z = center.z }
	elseif downAxis == "NegZ" then
		return { x = center.x, y = center.y, z = minB.z + WALL_INSET }
	else
		return { x = center.x, y = center.y, z = maxB.z - WALL_INSET }
	end
end

local function addUniqueEdge(
	node: StateNode,
	toKey: StateNodeKey,
	toRoomId: number,
	toDown: UnitAxis,
	cost: number,
	viaLeap: boolean
)
	if toKey == node.key then
		return
	end
	for _, existing in node.edges do
		if existing.toKey == toKey then
			if cost < existing.cost then
				existing.cost = cost
				existing.viaLeap = viaLeap
			end
			return
		end
	end
	table.insert(node.edges, {
		toKey = toKey,
		toRoomId = toRoomId,
		toDown = toDown,
		cost = cost,
		viaLeap = viaLeap,
	})
end

function StateGraph.build(
	rooms: { PlacedRoom },
	connections: { WorldConnection },
	cellSize: number
): GraphData
	local nodes: { [StateNodeKey]: StateNode } = {}
	local nodeOrder: { StateNodeKey } = {}

	for _, room in rooms do
		for _, downAxis in room.walkableDowns do
			local key = StateGraph.makeKey(room.id, downAxis)
			nodes[key] = {
				key = key,
				roomId = room.id,
				downAxis = downAxis,
				worldPos = StateGraph.surfaceWorldPos(room, downAxis, cellSize),
				edges = {},
			}
			table.insert(nodeOrder, key)
		end

		local arch = RoomArchetypes.getById(room.archetypeId)
		for _, internal in arch.internalTransitions do
			local d1 = GravityMath.rotateAxis(room.basis, internal.fromDown)
			local d2 = GravityMath.rotateAxis(room.basis, internal.toDown)
			local k1 = StateGraph.makeKey(room.id, d1)
			local k2 = StateGraph.makeKey(room.id, d2)
			if nodes[k1] and nodes[k2] then
				local stepCost = if internal.kind == "Twist180" then 1.35 else 1.0
				addUniqueEdge(nodes[k1], k2, room.id, d2, stepCost, false)
				addUniqueEdge(nodes[k2], k1, room.id, d1, stepCost, false)
			end
		end

		for _, leap in arch.leapEdges do
			local d1 = GravityMath.rotateAxis(room.basis, leap.fromDown)
			local d2 = GravityMath.rotateAxis(room.basis, leap.toDown)
			local k1 = StateGraph.makeKey(room.id, d1)
			local k2 = StateGraph.makeKey(room.id, d2)
			if nodes[k1] and nodes[k2] then
				addUniqueEdge(nodes[k1], k2, room.id, d2, 1.5, true)
				addUniqueEdge(nodes[k2], k1, room.id, d1, 1.5, true)
			end
		end
	end

	for _, conn in connections do
		local kA = StateGraph.makeKey(conn.fromRoomId, conn.fromDown)
		local kB = StateGraph.makeKey(conn.toRoomId, conn.toDown)
		if nodes[kA] and nodes[kB] then
			local cost = if conn.kind == "Flat"
				then 1.0
				elseif conn.kind == "Fold90" then 1.15
				else 1.3
			addUniqueEdge(nodes[kA], kB, conn.toRoomId, conn.toDown, cost, false)
			addUniqueEdge(nodes[kB], kA, conn.fromRoomId, conn.fromDown, cost, false)
		end
	end

	return {
		nodes = nodes,
		nodeOrder = nodeOrder,
	}
end

-- Tarjan's Strongly Connected Components algorithm
function StateGraph.computeSCCs(graph: GraphData): { { StateNodeKey } }
	local index = 0
	local indices: { [StateNodeKey]: number } = {}
	local lowlink: { [StateNodeKey]: number } = {}
	local onStack: { [StateNodeKey]: boolean } = {}
	local stack: { StateNodeKey } = {}
	local sccs: { { StateNodeKey } } = {}

	local function strongConnect(vKey: StateNodeKey)
		index += 1
		indices[vKey] = index
		lowlink[vKey] = index
		table.insert(stack, vKey)
		onStack[vKey] = true

		local node = graph.nodes[vKey]
		if node then
			for _, edge in node.edges do
				local wKey = edge.toKey
				if indices[wKey] == nil then
					strongConnect(wKey)
					lowlink[vKey] = math.min(lowlink[vKey], lowlink[wKey])
				elseif onStack[wKey] then
					lowlink[vKey] = math.min(lowlink[vKey], indices[wKey])
				end
			end
		end

		if lowlink[vKey] == indices[vKey] then
			local component: { StateNodeKey } = {}
			while true do
				local popped = table.remove(stack) :: StateNodeKey
				onStack[popped] = false
				table.insert(component, popped)
				if popped == vKey then
					break
				end
			end
			table.insert(sccs, component)
		end
	end

	for _, key in graph.nodeOrder do
		if indices[key] == nil then
			strongConnect(key)
		end
	end

	return sccs
end

-- Shortest path on G_state using Dijkstra / A* (returns ordered list of StateNodeKey including start and goal)
function StateGraph.shortestPath(
	graph: GraphData,
	startKey: StateNodeKey,
	goalKey: StateNodeKey
): ({ StateNodeKey }, number)
	if startKey == goalKey then
		if graph.nodes[startKey] then
			return { startKey }, 0
		end
		return {}, math.huge
	end
	if not graph.nodes[startKey] or not graph.nodes[goalKey] then
		return {}, math.huge
	end

	local dist: { [StateNodeKey]: number } = {}
	local prev: { [StateNodeKey]: StateNodeKey } = {}
	local visited: { [StateNodeKey]: boolean } = {}
	local open: { StateNodeKey } = { startKey }
	dist[startKey] = 0

	while #open > 0 do
		local bestIdx = 1
		local bestKey = open[1]
		local bestDist = dist[bestKey] or math.huge
		for i = 2, #open do
			local candidate = open[i]
			local d = dist[candidate] or math.huge
			if d < bestDist then
				bestDist = d
				bestKey = candidate
				bestIdx = i
			end
		end

		table.remove(open, bestIdx)
		if bestKey == goalKey then
			break
		end
		if not visited[bestKey] then
			visited[bestKey] = true
			local node = graph.nodes[bestKey]
			if node then
				for _, edge in node.edges do
					if not visited[edge.toKey] then
						local candDist = bestDist + edge.cost
						local oldDist = dist[edge.toKey]
						if oldDist == nil or candDist < oldDist then
							dist[edge.toKey] = candDist
							prev[edge.toKey] = bestKey
							table.insert(open, edge.toKey)
						end
					end
				end
			end
		end
	end

	local finalDist = dist[goalKey]
	if finalDist == nil then
		return {}, math.huge
	end

	local reversed: { StateNodeKey } = {}
	local cursor: StateNodeKey? = goalKey
	while cursor ~= nil do
		table.insert(reversed, cursor)
		cursor = prev[cursor]
	end

	local path: { StateNodeKey } = {}
	for i = #reversed, 1, -1 do
		table.insert(path, reversed[i])
	end
	return path, finalDist
end

local function computeMaxCoplanarRun(
	rooms: { PlacedRoom },
	connections: { WorldConnection }
): number
	-- Build per-axis flat room adjacency and find longest simple path of consecutive flat connectors
	local maxRun = 0
	for _, axis in GravityMath.ALL_AXES do
		local adj: { [number]: { number } } = {}
		for _, r in rooms do
			adj[r.id] = {}
		end
		for _, conn in connections do
			if conn.kind == "Flat" and conn.fromDown == axis and conn.toDown == axis then
				table.insert(adj[conn.fromRoomId], conn.toRoomId)
				table.insert(adj[conn.toRoomId], conn.fromRoomId)
			end
		end

		local visited: { [number]: boolean } = {}
		local function dfs(roomId: number, depth: number)
			if depth > maxRun then
				maxRun = depth
			end
			visited[roomId] = true
			for _, nxt in adj[roomId] do
				if not visited[nxt] then
					dfs(nxt, depth + 1)
				end
			end
			visited[roomId] = false
		end

		for _, r in rooms do
			if #adj[r.id] > 0 then
				dfs(r.id, 0)
			end
		end
	end
	return maxRun
end

local function hasExternalHolonomyLoop(graph: GraphData, atrium: PlacedRoom): boolean
	-- Must leave (atrium.id, D1) into an external room ~= atrium.id, stay outside atrium.id,
	-- and re-enter (atrium.id, D2) with D2 ~= D1.
	for _, startDown in atrium.walkableDowns do
		local startKey = StateGraph.makeKey(atrium.id, startDown)
		local startNode = graph.nodes[startKey]
		if startNode then
			local queue: { StateNodeKey } = {}
			local visited: { [StateNodeKey]: boolean } = {}

			for _, firstEdge in startNode.edges do
				if firstEdge.toRoomId ~= atrium.id then
					visited[firstEdge.toKey] = true
					table.insert(queue, firstEdge.toKey)
				end
			end

			local head = 1
			while head <= #queue do
				local currKey = queue[head]
				head += 1
				local currNode = graph.nodes[currKey]
				if currNode then
					for _, edge in currNode.edges do
						if edge.toRoomId == atrium.id then
							if edge.toDown ~= startDown then
								return true
							end
						elseif not visited[edge.toKey] then
							visited[edge.toKey] = true
							table.insert(queue, edge.toKey)
						end
					end
				end
			end
		end
	end
	return false
end

function StateGraph.auditWorld(
	rooms: { PlacedRoom },
	connections: { WorldConnection },
	cellSize: number
): (WorldInvariantsReport, GraphData)
	local failures: { string } = {}

	-- 0. Check 3D cell non-overlap
	local seenCells: { [string]: number } = {}
	local noCellOverlap = true
	for _, room in rooms do
		for _, c in room.worldCells do
			local ck = GravityMath.int3Key(c)
			if seenCells[ck] ~= nil then
				noCellOverlap = false
				table.insert(
					failures,
					`Cell overlap at {ck} between rooms {seenCells[ck]} and {room.id}`
				)
			else
				seenCells[ck] = room.id
			end
		end
	end

	-- Build expanded state graph G_state
	local graph = StateGraph.build(rooms, connections, cellSize)

	-- 1. Anti-Monotony Bound (MaxCoplanarRun <= 2)
	local maxCoplanarRun = computeMaxCoplanarRun(rooms, connections)
	local coplanarBoundOk = maxCoplanarRun <= 2
	if not coplanarBoundOk then
		table.insert(failures, `MaxCoplanarRun {maxCoplanarRun} exceeds limit 2`)
	end

	-- 2. Non-Trivial Cycle Holonomy for every Atrium
	local atriumHolonomyOk = true
	local atriumCount = 0
	for _, room in rooms do
		if room.category == "Atrium" then
			atriumCount += 1
			if not hasExternalHolonomyLoop(graph, room) then
				atriumHolonomyOk = false
				table.insert(
					failures,
					`Atrium room {room.id} lacks external non-trivial holonomy loop`
				)
			end
		end
	end
	if atriumCount == 0 then
		atriumHolonomyOk = false
		table.insert(failures, "World contains zero Atrium rooms")
	end

	-- 3. Full 6-Axis Parity (>= 10% share per cardinal gravity direction)
	local axisCounts: { [UnitAxis]: number } = {
		PosX = 0,
		NegX = 0,
		PosY = 0,
		NegY = 0,
		PosZ = 0,
		NegZ = 0,
	}
	local totalSurfaceNodes = #graph.nodeOrder
	for _, key in graph.nodeOrder do
		local n = graph.nodes[key]
		axisCounts[n.downAxis] += 1
	end

	local allSixAxesPresent = true
	local minAxisShare = 1.0
	for _, axis in GravityMath.ALL_AXES do
		local count = axisCounts[axis]
		if count == 0 then
			allSixAxesPresent = false
		end
		local share = if totalSurfaceNodes > 0 then count / totalSurfaceNodes else 0
		if share < minAxisShare then
			minAxisShare = share
		end
	end
	if not allSixAxesPresent or minAxisShare < 0.10 then
		table.insert(
			failures,
			`6-axis parity failed (allPresent={allSixAxesPresent}, minShare={string.format(
				"%.3f",
				minAxisShare
			)})`
		)
	end

	-- 4. Multi-Axis Hub Requirement
	local roomDegree: { [number]: number } = {}
	for _, r in rooms do
		roomDegree[r.id] = 0
	end
	for _, conn in connections do
		roomDegree[conn.fromRoomId] += 1
		roomDegree[conn.toRoomId] += 1
	end
	local multiAxisHubsOk = true
	for _, r in rooms do
		local deg = roomDegree[r.id]
		if deg >= 3 and #r.walkableDowns < 2 then
			multiAxisHubsOk = false
			table.insert(failures, `Hub room {r.id} (deg {deg}) has < 2 walkable downs`)
		end
		if r.category == "Atrium" and #r.walkableDowns < 3 then
			multiAxisHubsOk = false
			table.insert(failures, `Atrium room {r.id} has < 3 walkable downs`)
		end
	end

	-- 5. Strong Connectivity & Anti-Trap OutDegree >= 2
	local sccs = StateGraph.computeSCCs(graph)
	local stronglyConnected = (#sccs == 1) and (totalSurfaceNodes > 0)
	if not stronglyConnected then
		table.insert(
			failures,
			`G_state is not strongly connected ({#sccs} SCCs across {totalSurfaceNodes} nodes)`
		)
	end

	local minOutDegree = if totalSurfaceNodes > 0 then math.huge else 0
	for _, key in graph.nodeOrder do
		local deg = #graph.nodes[key].edges
		if deg < minOutDegree then
			minOutDegree = deg
		end
	end
	local antiTrapDegreeOk = minOutDegree >= 2
	if not antiTrapDegreeOk then
		table.insert(failures, `Anti-trap OutDegree failed: minOutDegree={minOutDegree} (< 2)`)
	end

	local valid = noCellOverlap
		and coplanarBoundOk
		and atriumHolonomyOk
		and allSixAxesPresent
		and (minAxisShare >= 0.10)
		and multiAxisHubsOk
		and stronglyConnected
		and antiTrapDegreeOk

	return {
		valid = valid,
		noCellOverlap = noCellOverlap,
		maxCoplanarRun = maxCoplanarRun,
		coplanarBoundOk = coplanarBoundOk,
		allSixAxesPresent = allSixAxesPresent,
		axisCounts = axisCounts,
		minAxisShare = minAxisShare,
		atriumHolonomyOk = atriumHolonomyOk,
		multiAxisHubsOk = multiAxisHubsOk,
		stronglyConnected = stronglyConnected,
		minOutDegree = minOutDegree,
		antiTrapDegreeOk = antiTrapDegreeOk,
		failureReasons = failures,
	},
		graph
end

return StateGraph
