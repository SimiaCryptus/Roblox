--!strict

local Config = require("../Config")
local Coordinates = require("../math/Coordinates")
local IntersectionRules = require("./IntersectionRules")
local Types = require("../Types")

type LatticeCoord = Types.LatticeCoord
type SliceAxis = Types.SliceAxis

export type GraphEdge = {
	toIx: number,
	toIz: number,
	axis: SliceAxis,
	dir: number, -- +1 or -1 along axis
	distanceLattice: number,
	costTiles: number,
}

local NavigationGraph = {}

local MAX_SKIP_WITHOUT_FLAG = 6

function NavigationGraph.isUnitSpanOpen(
	worldSeed: number,
	axis: SliceAxis,
	sliceLattice: number,
	spanIndex: number
): boolean
	return not IntersectionRules.isBarrierSpan(worldSeed, axis, sliceLattice, spanIndex)
end

-- Returns all directly reachable flag intersections from (ix, iz) by traveling
-- along H(iz) (+/-X) or V(ix) (+/-Z) without crossing a Barrier span.
function NavigationGraph.getNeighbors(worldSeed: number, ix: number, iz: number): { GraphEdge }
	local edges: { GraphEdge } = {}

	-- Scan +/- X along H(iz)
	for _, dir in { 1, -1 } do
		local curIx = ix
		for step = 1, MAX_SKIP_WITHOUT_FLAG do
			local spanIdx = if dir == 1 then curIx else curIx - 1
			if not NavigationGraph.isUnitSpanOpen(worldSeed, "X", iz, spanIdx) then
				break
			end
			curIx += dir
			local spec = IntersectionRules.getAt(worldSeed, curIx, iz)
			if spec.exists then
				table.insert(edges, {
					toIx = curIx,
					toIz = iz,
					axis = "X" :: SliceAxis,
					dir = dir,
					distanceLattice = step,
					costTiles = step * Config.LATTICE_SPACING,
				})
				break
			end
		end
	end

	-- Scan +/- Z along V(ix)
	for _, dir in { 1, -1 } do
		local curIz = iz
		for step = 1, MAX_SKIP_WITHOUT_FLAG do
			local spanIdx = if dir == 1 then curIz else curIz - 1
			if not NavigationGraph.isUnitSpanOpen(worldSeed, "Z", ix, spanIdx) then
				break
			end
			curIz += dir
			local spec = IntersectionRules.getAt(worldSeed, ix, curIz)
			if spec.exists then
				table.insert(edges, {
					toIx = ix,
					toIz = curIz,
					axis = "Z" :: SliceAxis,
					dir = dir,
					distanceLattice = step,
					costTiles = step * Config.LATTICE_SPACING,
				})
				break
			end
		end
	end

	return edges
end

-- Bounded Dijkstra / A* shortest path between two intersections.
-- Optional penalizedTargetKey allows Hunter AI to prefer an orthogonal shortcut
-- rather than trailing directly down the exact edge the player just used.
function NavigationGraph.findPath(
	worldSeed: number,
	startIx: number,
	startIz: number,
	goalIx: number,
	goalIz: number,
	maxRadius: number?,
	avoidDirectFirstNeighborKey: string?,
	forbidOriginHubSlices: boolean?
): { LatticeCoord }?
	local radius = maxRadius or 10
	local startKey = Coordinates.intersectionKey(startIx, startIz)
	local goalKey = Coordinates.intersectionKey(goalIx, goalIz)

	if startKey == goalKey then
		return { { ix = startIx, iz = startIz } }
	end

	type NodeRecord = {
		ix: number,
		iz: number,
		key: string,
		g: number,
		f: number,
	}

	local openList: { NodeRecord } = {
		{
			ix = startIx,
			iz = startIz,
			key = startKey,
			g = 0,
			f = (math.abs(goalIx - startIx) + math.abs(goalIz - startIz)) * Config.LATTICE_SPACING,
		},
	}
	local bestG: { [string]: number } = { [startKey] = 0 }
	local cameFrom: { [string]: string } = {}
	local coordsByKey: { [string]: LatticeCoord } = {
		[startKey] = { ix = startIx, iz = startIz },
	}
	local closed: { [string]: boolean } = {}

	while #openList > 0 do
		local bestIdx = 1
		local bestF = openList[1].f
		for i = 2, #openList do
			if openList[i].f < bestF then
				bestF = openList[i].f
				bestIdx = i
			end
		end

		local current = table.remove(openList, bestIdx) :: NodeRecord
		if current.key == goalKey then
			local path: { LatticeCoord } = {}
			local cursor: string? = goalKey
			while cursor ~= nil do
				table.insert(path, 1, coordsByKey[cursor])
				cursor = cameFrom[cursor]
			end
			return path
		end

		if not closed[current.key] then
			closed[current.key] = true
			local edges = NavigationGraph.getNeighbors(worldSeed, current.ix, current.iz)
			for _, edge in edges do
				-- When forbidOriginHubSlices is true, enemies may cross X=0 or Z=0 on perpendicular adventure slices,
				-- but may not travel ALONG H(0) (axis=="X" at iz==0) or V(0) (axis=="Z" at ix==0) unless starting there.
				local usesOriginHub = forbidOriginHubSlices == true
					and not (current.key == startKey and (startIx == 0 or startIz == 0))
					and (
						(edge.axis == "X" and current.iz == 0)
						or (edge.axis == "Z" and current.ix == 0)
					)
				if
					not usesOriginHub
					and math.abs(edge.toIx - startIx) <= radius
					and math.abs(edge.toIz - startIz) <= radius
				then
					local nextKey = Coordinates.intersectionKey(edge.toIx, edge.toIz)
					if not closed[nextKey] then
						local extraPenalty = 0
						if current.key == startKey and avoidDirectFirstNeighborKey == nextKey then
							extraPenalty = Config.LATTICE_SPACING * 4
						end
						local tentativeG = current.g + edge.costTiles + extraPenalty
						local prevBest = bestG[nextKey]
						if prevBest == nil or tentativeG < prevBest then
							bestG[nextKey] = tentativeG
							cameFrom[nextKey] = current.key
							coordsByKey[nextKey] = { ix = edge.toIx, iz = edge.toIz }
							local h = (math.abs(goalIx - edge.toIx) + math.abs(goalIz - edge.toIz))
								* Config.LATTICE_SPACING
							table.insert(openList, {
								ix = edge.toIx,
								iz = edge.toIz,
								key = nextKey,
								g = tentativeG,
								f = tentativeG + h,
							})
						end
					end
				end
			end
		end
	end

	return nil
end

-- Builds a deterministic 4-corner patrol loop away from Origin Hub planes (ix~=0, iz~=0) for Guardian enemies
function NavigationGraph.buildGuardianLoop(
	worldSeed: number,
	ix: number,
	iz: number
): { LatticeCoord }
	local bx = if ix % 2 == 0 then ix else ix - 1
	local bz = if iz % 2 == 0 then iz else iz - 1
	if bx == 0 then
		bx = 1
	elseif bx == -1 then
		bx = -2
	end
	if bz == 0 then
		bz = 1
	elseif bz == -1 then
		bz = -2
	end
	local candidates = {
		{ ix = bx, iz = bz },
		{ ix = bx + 1, iz = bz },
		{ ix = bx + 1, iz = bz + 1 },
		{ ix = bx, iz = bz + 1 },
	}
	local valid: { LatticeCoord } = {}
	for _, c in candidates do
		if IntersectionRules.getAt(worldSeed, c.ix, c.iz).exists then
			table.insert(valid, c)
		end
	end
	if #valid >= 2 then
		return valid
	end
	return { { ix = ix, iz = iz } }
end

return NavigationGraph
