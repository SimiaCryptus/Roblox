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
local SALT_THEME = SeedHash.stringSalt("level_gate_theme")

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

local LEVEL_ADJECTIVES = {
	"Sunlit",
	"Amber",
	"Cobalt",
	"Breezy",
	"Terracotta",
	"emerald",
	"Skyline",
	"Starlight",
	"Copper",
	"Driftwind",
}

local LEVEL_NOUNS = {
	"Steps",
	"Terrace",
	"Bridges",
	"Walkway",
	"Viaduct",
	"Causeway",
	"Ridge",
	"Overpass",
}

-- Raw O(1) barrier decision on parity-restricted candidate spans:
-- 1. Origin Hub slices H(0) and V(0) (sliceLattice == 0) NEVER contain barriers: they are open social boulevards.
-- 2. Only spans on non-zero EVEN slices (sliceLattice % 2 == 0) at ODD span indices (spanIndex % 2 ~= 0)
--    that do not cross 0 can be barriers. Their unit orthogonal detour via sliceLattice + 1 (an ODD slice)
--    is guaranteed 100% barrier-free.
local function rawBarrierCandidate(
	worldSeed: number,
	axis: SliceAxis,
	sliceLattice: number,
	spanIndex: number
): boolean
	if sliceLattice == 0 then
		return false
	end
	if sliceLattice % 2 ~= 0 then
		return false
	end
	if spanIndex % 2 == 0 then
		return false
	end
	-- Keep the gate spans immediately bordering the Origin Hub planes (-1->0 and 0->1) open
	if spanIndex == -1 or spanIndex == 0 then
		return false
	end

	-- Signature deterministic topological puzzle on adventure slice H(2) between (1, 2) and (2, 2)
	if axis == "X" and sliceLattice == 2 and spanIndex == 1 then
		return true
	end

	local axisCode = if axis == "X" then 1 else 2
	local openChance = Config.EXTRA_EDGE_OPEN_CHANCE
	local u = SeedHash.unitFloat(worldSeed, SALT_BARRIER, axisCode, sliceLattice, spanIndex)
	return u >= openChance
end

-- Returns true if (ix, iz) is one of the 4 corners required by any active barrier's bypass loop.
local function isRequiredByAdjacentBarrier(worldSeed: number, ix: number, iz: number): boolean
	local izBase = if iz % 2 == 0 then iz else iz - 1
	if rawBarrierCandidate(worldSeed, "X", izBase, ix) then
		return true
	end
	if rawBarrierCandidate(worldSeed, "X", izBase, ix - 1) then
		return true
	end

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
	-- Origin Hub planes H(0) and V(0) maintain a welcoming, gentle promenade level
	if ix == 0 or iz == 0 then
		return Config.HUB_GROUND_Y
	end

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

local function computeTierTag(levelIdx: number): string
	local absIdx = math.abs(levelIdx)
	if absIdx <= 2 then
		return "Tier I"
	elseif absIdx <= 4 then
		return "Tier II"
	end
	return "Tier III"
end

local function computeHubGate(worldSeed: number, ix: number, iz: number): (boolean, string?)
	if ix == 0 and iz == 0 then
		return true, "Origin Plaza (0, 0) · Central Hub"
	end
	if iz == 0 then
		-- Flag along H(0) selects orthogonal adventure slice V(ix)
		local adjIdx = SeedHash.intRange(worldSeed, SALT_THEME, 1, #LEVEL_ADJECTIVES, ix, 0, 1)
		local nounIdx = SeedHash.intRange(worldSeed, SALT_THEME, 1, #LEVEL_NOUNS, ix, 0, 2)
		local adj = string.upper(string.sub(LEVEL_ADJECTIVES[adjIdx], 1, 1))
			.. string.sub(LEVEL_ADJECTIVES[adjIdx], 2)
		return true, `V({ix}) · {adj} {LEVEL_NOUNS[nounIdx]} [{computeTierTag(ix)}]`
	elseif ix == 0 then
		-- Flag along V(0) selects orthogonal adventure slice H(iz)
		local adjIdx = SeedHash.intRange(worldSeed, SALT_THEME, 1, #LEVEL_ADJECTIVES, 0, iz, 1)
		local nounIdx = SeedHash.intRange(worldSeed, SALT_THEME, 1, #LEVEL_NOUNS, 0, iz, 2)
		local adj = string.upper(string.sub(LEVEL_ADJECTIVES[adjIdx], 1, 1))
			.. string.sub(LEVEL_ADJECTIVES[adjIdx], 2)
		return true, `H({iz}) · {adj} {LEVEL_NOUNS[nounIdx]} [{computeTierTag(iz)}]`
	end
	return false, nil
end

local function computeLandmark(
	worldSeed: number,
	ix: number,
	iz: number,
	exists: boolean
): (boolean, string?)
	if not exists or ix == 0 or iz == 0 then
		return false, nil
	end
	if ix == 2 and iz == 2 then
		return true, "Monolith Gate Beacon"
	end
	local dist = math.abs(ix) + math.abs(iz)
	if
		dist >= 4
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

	-- Every intersection along the Origin Hub planes H(0) (iz == 0) and V(0) (ix == 0)
	-- always exists as a level-selection gate!
	local alwaysExists = (ix == 0 or iz == 0)
		or (math.abs(ix) <= 1 and math.abs(iz) <= 1)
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
	local isHubGate, hubGateLabel = computeHubGate(worldSeed, ix, iz)

	return {
		ix = ix,
		iz = iz,
		gx = Coordinates.latticeToTile(ix),
		gz = Coordinates.latticeToTile(iz),
		exists = exists,
		groundY = groundY,
		isLandmark = isLandmark,
		landmarkName = landmarkName,
		isHubGate = isHubGate,
		hubGateLabel = hubGateLabel,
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
	if axis == "X" and sliceLattice == 2 and spanIndex == 1 then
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
