--!strict

local Types = require("./Types")

local Navigation = {}

type GraphNodeLike = {
	position: Types.Vec3,
	neighbors: { string },
}

function Navigation.distance(a: Types.Vec3, b: Types.Vec3): number
	local dx = b.x - a.x
	local dy = b.y - a.y
	local dz = b.z - a.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Navigation.distanceXZ(a: Types.Vec3, b: Types.Vec3): number
	local dx = b.x - a.x
	local dz = b.z - a.z
	return math.sqrt(dx * dx + dz * dz)
end

function Navigation.yawDegreesBetween(fromPos: Types.Vec3, toPos: Types.Vec3): number
	local dx = toPos.x - fromPos.x
	local dz = toPos.z - fromPos.z
	if math.abs(dx) < 0.001 and math.abs(dz) < 0.001 then
		return 0
	end
	local radians = math.atan2(-dx, -dz)
	return math.deg(radians)
end

local function solveAStar(
	nodes: { [string]: GraphNodeLike },
	startNodeId: string,
	goalNodeId: string
): ({ string }, number)
	local startNode = nodes[startNodeId]
	local goalNode = nodes[goalNodeId]
	if startNode == nil or goalNode == nil then
		return {}, math.huge
	end
	if startNodeId == goalNodeId then
		return { startNodeId }, 0
	end

	local openList: { string } = { startNodeId }
	local inOpen: { [string]: boolean } = { [startNodeId] = true }
	local closed: { [string]: boolean } = {}
	local cameFrom: { [string]: string } = {}
	local gScore: { [string]: number } = { [startNodeId] = 0 }
	local fScore: { [string]: number } = {
		[startNodeId] = Navigation.distance(startNode.position, goalNode.position),
	}

	while #openList > 0 do
		local bestIdx = 1
		local bestId = openList[1]
		local bestF = fScore[bestId] or math.huge
		for i = 2, #openList do
			local candidateId = openList[i]
			local candidateF = fScore[candidateId] or math.huge
			if candidateF < bestF then
				bestF = candidateF
				bestId = candidateId
				bestIdx = i
			end
		end

		if bestId == goalNodeId then
			local reversed: { string } = { goalNodeId }
			local cursor: string? = cameFrom[goalNodeId]
			while cursor ~= nil do
				table.insert(reversed, cursor)
				cursor = cameFrom[cursor]
			end
			local path: { string } = {}
			for i = #reversed, 1, -1 do
				table.insert(path, reversed[i])
			end
			return path, gScore[goalNodeId] or 0
		end

		table.remove(openList, bestIdx)
		inOpen[bestId] = nil
		closed[bestId] = true

		local currentNode = nodes[bestId]
		if currentNode ~= nil then
			local currentG = gScore[bestId] or 0
			for _, neighborId in currentNode.neighbors do
				if not closed[neighborId] then
					local neighborNode = nodes[neighborId]
					if neighborNode ~= nil then
						local stepCost =
							Navigation.distance(currentNode.position, neighborNode.position)
						local tentativeG = currentG + stepCost
						local existingG = gScore[neighborId]
						if existingG == nil or tentativeG < existingG then
							cameFrom[neighborId] = bestId
							gScore[neighborId] = tentativeG
							fScore[neighborId] = tentativeG
								+ Navigation.distance(neighborNode.position, goalNode.position)
							if not inOpen[neighborId] then
								table.insert(openList, neighborId)
								inOpen[neighborId] = true
							end
						end
					end
				end
			end
		end
	end

	return {}, math.huge
end

function Navigation.findPath(
	navNodes: { [string]: Types.NavNode },
	startNodeId: string,
	goalNodeId: string
): ({ string }, number)
	return solveAStar((navNodes :: any) :: { [string]: GraphNodeLike }, startNodeId, goalNodeId)
end

function Navigation.findRoadPath(
	roadNodes: { [string]: Types.RoadNode },
	startNodeId: string,
	goalNodeId: string
): ({ string }, number)
	return solveAStar((roadNodes :: any) :: { [string]: GraphNodeLike }, startNodeId, goalNodeId)
end

function Navigation.findNearestNodeId(
	navNodes: { [string]: Types.NavNode },
	pos: Types.Vec3
): string
	local bestId = ""
	local bestDist = math.huge
	for id, node in navNodes do
		local d = Navigation.distance(pos, node.position)
		if d < bestDist then
			bestDist = d
			bestId = id
		end
	end
	return bestId
end

function Navigation.findNearestRoadNodeId(
	roadNodes: { [string]: Types.RoadNode },
	pos: Types.Vec3
): string
	local bestId = ""
	local bestDist = math.huge
	for id, node in roadNodes do
		local d = Navigation.distance(pos, node.position)
		if d < bestDist then
			bestDist = d
			bestId = id
		end
	end
	return bestId
end

return Navigation
