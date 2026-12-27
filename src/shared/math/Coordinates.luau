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

-- Origin planes H(0) (Z=0) and V(0) (X=0) serve as enemy-free public social hubs & level-selection boulevards
function Coordinates.isOriginHubSlice(sliceId: SliceId): boolean
	return sliceId.index == 0
end

export type HubPointerInfo = {
	inHub: boolean,
	atOriginPlaza: boolean,
	targetHubName: string,
	distanceTiles: number,
	screenDir: number, -- -1 = screen left, +1 = screen right, 0 = right here
	worldDirS: number, -- -1 or +1 along active slice s toward s=0
}

-- Computes direction and distance along the current slice toward the Origin Hub planes (H(0) / V(0)).
-- Because H(0) and V(0) form an infinite '+' cross through (0, 0), EVERY slice H(iz) crosses V(0) at s = 0
-- and EVERY slice V(ix) crosses H(0) at s = 0!
function Coordinates.getHubPointer(
	sliceId: SliceId,
	s: number,
	cameraFacing: number
): HubPointerInfo
	local inHub = Coordinates.isOriginHubSlice(sliceId)
	local distTiles = math.floor(math.abs(s) + 0.5)
	local atGateOrPlaza = math.abs(s) <= 1.5
	local worldDirS = if atGateOrPlaza then 0 elseif s > 0 then -1 else 1
	local screenDir = worldDirS * Coordinates.screenRightSign(cameraFacing)

	local targetHubName = if inHub
		then "Origin Plaza (0, 0)"
		elseif sliceId.axis == "X" then "Hub V(0)"
		else "Hub H(0)"

	return {
		inHub = inHub,
		atOriginPlaza = inHub and atGateOrPlaza,
		targetHubName = targetHubName,
		distanceTiles = distTiles,
		screenDir = screenDir,
		worldDirS = worldDirS,
	}
end

-- Computes the exact closest point on either Origin Hub plane H(0) (Z=0) or V(0) (X=0)
-- from the given (sliceId, s), returning (destSliceId, destS, alignedCameraFacing).
function Coordinates.closestPointOnOriginPlane(
	sliceId: SliceId,
	s: number,
	currentCameraFacing: number
): (SliceId, number, number)
	local grid = Coordinates.toGrid3D(sliceId, s, 0)
	local distToH0 = math.abs(grid.z)
	local distToV0 = math.abs(grid.x)

	if distToH0 <= distToV0 then
		-- Closest plane is H(0) (Z = 0) at X = grid.x
		local facing = if Coordinates.axisForFacing(currentCameraFacing) == "X"
			then Coordinates.normalizeFacing(currentCameraFacing)
			else 0
		return Coordinates.horizontalSlice(0), grid.x, facing
	else
		-- Closest plane is V(0) (X = 0) at Z = grid.z
		local facing = if Coordinates.axisForFacing(currentCameraFacing) == "Z"
			then Coordinates.normalizeFacing(currentCameraFacing)
			else 3
		return Coordinates.verticalSlice(0), grid.z, facing
	end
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
