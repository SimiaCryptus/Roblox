--!strict

local GravityMath = require("./GravityMath")
local Types = require("./Types")

type Vec3 = Types.Vec3
type Int3 = Types.Int3
type Basis3 = Types.Basis3
type UnitAxis = Types.UnitAxis

local RobloxAdapter = {}

function RobloxAdapter.toVector3(v: Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

function RobloxAdapter.fromVector3(v: Vector3): Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

function RobloxAdapter.cellCenterToVector3(cell: Int3, cellSize: number): Vector3
	return Vector3.new(cell.x * cellSize, cell.y * cellSize, cell.z * cellSize)
end

function RobloxAdapter.cellCenterToVec3(cell: Int3, cellSize: number): Vec3
	return {
		x = cell.x * cellSize,
		y = cell.y * cellSize,
		z = cell.z * cellSize,
	}
end

function RobloxAdapter.toCFrame(pos: Vec3, basis: Basis3): CFrame
	return CFrame.fromMatrix(
		Vector3.new(pos.x, pos.y, pos.z),
		Vector3.new(basis.right.x, basis.right.y, basis.right.z),
		Vector3.new(basis.up.x, basis.up.y, basis.up.z),
		Vector3.new(basis.back.x, basis.back.y, basis.back.z)
	)
end

function RobloxAdapter.basisFromCFrame(cf: CFrame): Basis3
	return {
		right = RobloxAdapter.fromVector3(cf.XVector),
		up = RobloxAdapter.fromVector3(cf.YVector),
		back = RobloxAdapter.fromVector3(cf.ZVector),
	}
end

-- Surreal Lithograph / Clockwork Stone architectural palette per axis pair
function RobloxAdapter.axisSurfaceColor(downAxis: UnitAxis): Color3
	if downAxis == "NegY" then
		return Color3.fromRGB(224, 214, 193) -- Warm ivory limestone
	elseif downAxis == "PosY" then
		return Color3.fromRGB(203, 189, 162) -- Coffered limestone vault
	elseif downAxis == "PosX" or downAxis == "NegX" then
		return Color3.fromRGB(110, 129, 152) -- Slate blue astrolabe stone
	else
		return Color3.fromRGB(179, 123, 98) -- Terracotta arch masonry
	end
end

function RobloxAdapter.axisAccentColor(downAxis: UnitAxis): Color3
	local pair = GravityMath.axisPair(downAxis)
	if pair == "Y" then
		return Color3.fromRGB(227, 184, 87) -- Burnished brass / gold
	elseif pair == "X" then
		return Color3.fromRGB(122, 197, 240) -- Cobalt / silver astrolabe glow
	else
		return Color3.fromRGB(235, 134, 96) -- Copper / crimson glow
	end
end

return RobloxAdapter
