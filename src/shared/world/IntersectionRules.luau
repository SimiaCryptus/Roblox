--!strict

local Config = require("../Config")
local Coordinates = require("../math/Coordinates")
local SeedHash = require("../math/SeedHash")
local Types = require("../Types")

type IntersectionSpec = Types.IntersectionSpec
type SliceAxis = Types.SliceAxis

local IntersectionRules = {}

local SALT_EXISTS = SeedHash.stringSalt("intersection_exists")
local SALT_HEIGHT = SeedHash.stringSalt("intersection_height")
local SALT_BARRIER = SeedHash.stringSalt("span_barrier")
local SALT_BARRIER_KIND = SeedHash.stringSalt("span_barrier_kind")

local LANDMARK_NAMES = {
	"Prism Spire",
	"Orthogonal Citadel",
	"Horizon Beacon",
	"Meridian Arch",
	"Lattice Watchtower",
	"Vertex Obelisk",
	"Crosswind Belltower",
	"Parallax Pillar",
}

-- Raw O(1) barrier decision on parity-restricted candidate spans:
-- Only spans on EVEN slices (sliceLattice % 2 == 0) at ODD span indices (spanIndex % 2 ~= 0)
-- can ever be barriers. Consequently, the unit orthogonal detour via sliceLattice + 1
-- (an ODD slice + EVEN vertical/horizontal connector spans) is mathematically guaranteed
-- to contain ZERO barriers.
local function rawBarrierCandidate(
	worldSeed: number,
	axis: SliceAxis,
	sliceLattice: number,
	spanIndex: number
): boolean
	if sliceLattice % 2 ~= 0 then
		return false
	end
	if spanIndex % 2 == 0 then
		return false
	end

	-- Signature starter puzzle: place a barrier on H(0) between (1, 0) and (2, 0)
	-- so players discover orthogonal detouring via (1,0) -> (1,1) -> (2,1) -> (2,0) early.
	if axis == "X" and sliceLattice == 0 and spanIndex == 1 then
		return true
	end

	-- Keep immediate spawn span [-1, 0] on H(0) and V(0) clear
	if sliceLattice == 0 and (spanIndex == -1 or spanIndex == 0) then
		return false
	end

	local axisCode = if axis == "X" then 1 else 2
	local openChance = Config.EXTRA_EDGE_OPEN_CHANCE
	local u = SeedHash.unitFloat(worldSeed, SALT_BARRIER, axisCode, sliceLattice, spanIndex)
	return u >= openChance
end

-- Returns true if (ix, iz) is one of the 4 corners required by any active barrier's bypass loop.
local function isRequiredByAdjacentBarrier(worldSeed: number, ix: number, iz: number): boolean
	-- An X-axis barrier at (iz_even, k_odd) requires corners:
	-- (k, iz_even), (k+1, iz_even), (k, iz_even+1), (k+1, iz_even+1)
	local izBase = if iz % 2 == 0 then iz else iz - 1
	if rawBarrierCandidate(worldSeed, "X", izBase, ix) then
		return true
	end
	if rawBarrierCandidate(worldSeed, "X", izBase, ix - 1) then
		return true
	end

	-- A Z-axis barrier at (ix_even, k_odd) requires corners:
	-- (ix_even, k), (ix_even, k+1), (ix_even+1, k), (ix_even+1, k+1)
	local ixBase = if ix % 2 == 0 then ix else ix - 1
	if rawBarrierCandidate(worldSeed, "Z", ixBase, iz) then
		return true
	end
	if rawBarrierCandidate(worldSeed, "Z", ixBase, iz - 1) then
		return true
	end

	return false
end

local function computeCanonicalGroundY(worldSeed: number, ix: number, iz: number): number
	if ix == 0 and iz == 0 then
		return 3
	end

	-- Smooth low-frequency height + small local detail within [MIN_GROUND_Y, MAX_GROUND_Y]
	local macroX = math.floor(ix / 2)
	local macroZ = math.floor(iz / 2)
	local base = SeedHash.intRange(
		worldSeed,
		SALT_HEIGHT,
		Config.MIN_GROUND_Y + 1,
		Config.MAX_GROUND_Y - 1,
		macroX,
		macroZ,
		0
	)
	local detail = SeedHash.intRange(worldSeed, SALT_HEIGHT, -1, 1, ix, iz, 1)
	return math.clamp(base + detail, Config.MIN_GROUND_Y, Config.MAX_GROUND_Y)
end

local function computeLandmark(
	worldSeed: number,
	ix: number,
	iz: number,
	exists: boolean
): (boolean, string?)
	if not exists then
		return false, nil
	end
	if ix == 2 and iz == 0 then
		return true, "Monolith Gate Beacon"
	end
	local dist = math.abs(ix) + math.abs(iz)
	if
		dist >= 3
		and (ix % Config.LANDMARK_INTERVAL == 0)
		and (iz % Config.LANDMARK_INTERVAL == 0)
	then
		local idx = SeedHash.intRange(worldSeed, SALT_HEIGHT, 1, #LANDMARK_NAMES, ix, iz, 77)
		return true, `{LANDMARK_NAMES[idx]} ({ix}, {iz})`
	end
	return false, nil
end

function IntersectionRules.getAt(worldSeed: number, ix: number, iz: number): IntersectionSpec
	local exists = false

	local alwaysExists = (math.abs(ix) <= 1 and math.abs(iz) <= 1)
		or ((ix % 2 == 0) and (iz % 2 == 0))
		or isRequiredByAdjacentBarrier(worldSeed, ix, iz)

	if alwaysExists then
		exists = true
	else
		local u = SeedHash.unitFloat(worldSeed, SALT_EXISTS, ix, iz)
		exists = u < Config.INTERSECTION_DENSITY
	end

	local groundY = computeCanonicalGroundY(worldSeed, ix, iz)
	local isLandmark, landmarkName = computeLandmark(worldSeed, ix, iz, exists)

	return {
		ix = ix,
		iz = iz,
		gx = Coordinates.latticeToTile(ix),
		gz = Coordinates.latticeToTile(iz),
		exists = exists,
		groundY = groundY,
		isLandmark = isLandmark,
		landmarkName = landmarkName,
	}
end

function IntersectionRules.isBarrierSpan(
	worldSeed: number,
	axis: SliceAxis,
	sliceLattice: number,
	spanIndex: number
): boolean
	return rawBarrierCandidate(worldSeed, axis, sliceLattice, spanIndex)
end

function IntersectionRules.getBarrierKind(
	worldSeed: number,
	axis: SliceAxis,
	sliceLattice: number,
	spanIndex: number
): "BarrierWall" | "BarrierChasm"
	if axis == "X" and sliceLattice == 0 and spanIndex == 1 then
		return "BarrierWall"
	end
	local axisCode = if axis == "X" then 1 else 2
	local pick =
		SeedHash.intRange(worldSeed, SALT_BARRIER_KIND, 0, 1, axisCode, sliceLattice, spanIndex)
	if pick == 0 then
		return "BarrierWall"
	end
	return "BarrierChasm"
end

return IntersectionRules
