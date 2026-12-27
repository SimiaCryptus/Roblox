--!strict

local Config = require("../Config")
local Types = require("../Types")

type Vec3 = Types.Vec3
type SliceAxis = Types.SliceAxis
type SliceId = Types.SliceId

local Coordinates = {}

function Coordinates.horizontalSlice(gz: number): SliceId
	return {
		axis = "X",
		index = gz,
	}
end

function Coordinates.verticalSlice(gx: number): SliceId
	return {
		axis = "Z",
		index = gx,
	}
end

function Coordinates.orthogonalAxis(axis: SliceAxis): SliceAxis
	if axis == "X" then
		return "Z"
	end
	return "X"
end

function Coordinates.slicesEqual(a: SliceId, b: SliceId): boolean
	return a.axis == b.axis and a.index == b.index
end

function Coordinates.sliceKey(sliceId: SliceId): string
	return `{sliceId.axis}:{sliceId.index}`
end

function Coordinates.sliceDisplayName(sliceId: SliceId): string
	local latticeIdx = math.floor((sliceId.index / Config.LATTICE_SPACING) + 0.5)
	if sliceId.axis == "X" then
		return `H({latticeIdx})`
	end
	return `V({latticeIdx})`
end

function Coordinates.intersectionKey(ix: number, iz: number): string
	return `{ix},{iz}`
end

function Coordinates.latticeToTile(latticeIndex: number): number
	return latticeIndex * Config.LATTICE_SPACING
end

function Coordinates.tileToSpanIndex(tileCoord: number): number
	return math.floor(tileCoord / Config.LATTICE_SPACING)
end

function Coordinates.tileToNearestLattice(tileCoord: number): number
	return math.floor((tileCoord / Config.LATTICE_SPACING) + 0.5)
end

-- Converts local slice coordinates (in tiles) to global 3D grid coordinates (in tiles)
function Coordinates.toGrid3D(sliceId: SliceId, s: number, y: number): Vec3
	if sliceId.axis == "X" then
		return {
			x = s,
			y = y,
			z = sliceId.index,
		}
	end
	return {
		x = sliceId.index,
		y = y,
		z = s,
	}
end

-- Converts local slice coordinates (in tiles) to Roblox Workspace coordinates (in studs)
function Coordinates.toWorldStuds(sliceId: SliceId, s: number, y: number): Vec3
	local grid = Coordinates.toGrid3D(sliceId, s, y)
	local scale = Config.TILE_SIZE
	return {
		x = grid.x * scale,
		y = grid.y * scale,
		z = grid.z * scale,
	}
end

-- At an intersection (gx, gz), returns the destination orthogonal SliceId and starting local s
function Coordinates.switchAtIntersection(
	currentSlice: SliceId,
	gx: number,
	gz: number
): (SliceId, number)
	if currentSlice.axis == "X" then
		return Coordinates.verticalSlice(gx), gz
	end
	return Coordinates.horizontalSlice(gz), gx
end

-- Normalizes camera cardinal facing to 0..3:
-- 0: camera offset along +Z (views X slice, screen-right = +X)
-- 1: camera offset along +X (views Z slice, screen-right = -Z)
-- 2: camera offset along -Z (views X slice, screen-right = -X)
-- 3: camera offset along -X (views Z slice, screen-right = +Z)
function Coordinates.normalizeFacing(facing: number): number
	return ((math.floor(facing + 0.5) % 4) + 4) % 4
end

function Coordinates.axisForFacing(facing: number): SliceAxis
	local f = Coordinates.normalizeFacing(facing)
	if f % 2 == 0 then
		return "X"
	end
	return "Z"
end

function Coordinates.facingToYawRadians(facing: number): number
	return Coordinates.normalizeFacing(facing) * (math.pi * 0.5)
end

-- Unit vector from target toward camera at a continuous yaw angle (radians)
-- yaw = 0 -> (0, 0, +1); yaw = pi/2 -> (+1, 0, 0); yaw = pi -> (0, 0, -1); yaw = 3pi/2 -> (-1, 0, 0)
function Coordinates.cameraNormalFromYaw(yawRadians: number): Vec3
	return {
		x = math.sin(yawRadians),
		y = 0,
		z = math.cos(yawRadians),
	}
end

function Coordinates.cameraNormalForFacing(facing: number): Vec3
	local f = Coordinates.normalizeFacing(facing)
	if f == 0 then
		return { x = 0, y = 0, z = 1 }
	elseif f == 1 then
		return { x = 1, y = 0, z = 0 }
	elseif f == 2 then
		return { x = 0, y = 0, z = -1 }
	end
	return { x = -1, y = 0, z = 0 }
end

-- Unit vector along +s of the given slice axis in 3D world space
function Coordinates.sliceAxisUnit(axis: SliceAxis): Vec3
	if axis == "X" then
		return { x = 1, y = 0, z = 0 }
	end
	return { x = 0, y = 0, z = 1 }
end

-- Returns +1 if pressing Screen-Right increases local slice coordinate s, or -1 if it decreases s.
function Coordinates.screenRightSign(facing: number): number
	local f = Coordinates.normalizeFacing(facing)
	if f == 0 or f == 3 then
		return 1
	end
	return -1
end

-- Picks the next camera facing (+/- 90 deg) when rotating onto orthogonal axis
function Coordinates.rotateFacing(currentFacing: number, orbitDirection: number): number
	local step = if orbitDirection >= 0 then 1 else -1
	return Coordinates.normalizeFacing(currentFacing + step)
end

return Coordinates
