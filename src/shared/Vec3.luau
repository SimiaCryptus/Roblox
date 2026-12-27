--!strict

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

local Vec3 = {}

local EPSILON = 1e-7

Vec3.ZERO = { x = 0, y = 0, z = 0 } :: Vec3
Vec3.UP = { x = 0, y = 1, z = 0 } :: Vec3
Vec3.DOWN = { x = 0, y = -1, z = 0 } :: Vec3
Vec3.RIGHT = { x = 1, y = 0, z = 0 } :: Vec3
Vec3.FORWARD = { x = 0, y = 0, z = -1 } :: Vec3

function Vec3.new(x: number, y: number, z: number): Vec3
	return { x = x, y = y, z = z }
end

function Vec3.isFinite(v: Vec3): boolean
	return v.x == v.x
		and v.y == v.y
		and v.z == v.z
		and math.abs(v.x) < math.huge
		and math.abs(v.y) < math.huge
		and math.abs(v.z) < math.huge
end

function Vec3.add(a: Vec3, b: Vec3): Vec3
	return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }
end

function Vec3.sub(a: Vec3, b: Vec3): Vec3
	return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
end

function Vec3.scale(v: Vec3, s: number): Vec3
	return { x = v.x * s, y = v.y * s, z = v.z * s }
end

function Vec3.negate(v: Vec3): Vec3
	return { x = -v.x, y = -v.y, z = -v.z }
end

function Vec3.dot(a: Vec3, b: Vec3): number
	return a.x * b.x + a.y * b.y + a.z * b.z
end

function Vec3.cross(a: Vec3, b: Vec3): Vec3
	return {
		x = a.y * b.z - a.z * b.y,
		y = a.z * b.x - a.x * b.z,
		z = a.x * b.y - a.y * b.x,
	}
end

function Vec3.magnitudeSq(v: Vec3): number
	return v.x * v.x + v.y * v.y + v.z * v.z
end

function Vec3.magnitude(v: Vec3): number
	return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

function Vec3.distance(a: Vec3, b: Vec3): number
	local dx = a.x - b.x
	local dy = a.y - b.y
	local dz = a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Vec3.unitOr(v: Vec3, fallback: Vec3): Vec3
	local mag = Vec3.magnitude(v)
	if mag <= EPSILON or mag ~= mag then
		return { x = fallback.x, y = fallback.y, z = fallback.z }
	end
	local inv = 1 / mag
	return { x = v.x * inv, y = v.y * inv, z = v.z * inv }
end

function Vec3.unit(v: Vec3): Vec3
	return Vec3.unitOr(v, Vec3.UP)
end

function Vec3.clampMagnitude(v: Vec3, minMag: number, maxMag: number): Vec3
	local mag = Vec3.magnitude(v)
	if mag <= EPSILON then
		if minMag <= 0 then
			return { x = 0, y = 0, z = 0 }
		end
		return Vec3.scale(Vec3.DOWN, minMag)
	end
	local clamped = math.clamp(mag, minMag, maxMag)
	local factor = clamped / mag
	return { x = v.x * factor, y = v.y * factor, z = v.z * factor }
end

function Vec3.lerp(a: Vec3, b: Vec3, alpha: number): Vec3
	local t = math.clamp(alpha, 0, 1)
	return {
		x = a.x + (b.x - a.x) * t,
		y = a.y + (b.y - a.y) * t,
		z = a.z + (b.z - a.z) * t,
	}
end

function Vec3.projectOnPlane(v: Vec3, planeNormalUnit: Vec3): Vec3
	local d = Vec3.dot(v, planeNormalUnit)
	return {
		x = v.x - planeNormalUnit.x * d,
		y = v.y - planeNormalUnit.y * d,
		z = v.z - planeNormalUnit.z * d,
	}
end

function Vec3.rotateAroundAxis(v: Vec3, axisUnit: Vec3, angleRad: number): Vec3
	local c = math.cos(angleRad)
	local s = math.sin(angleRad)
	local kDotV = Vec3.dot(axisUnit, v)
	local kCrossV = Vec3.cross(axisUnit, v)
	return {
		x = v.x * c + kCrossV.x * s + axisUnit.x * kDotV * (1 - c),
		y = v.y * c + kCrossV.y * s + axisUnit.y * kDotV * (1 - c),
		z = v.z * c + kCrossV.z * s + axisUnit.z * kDotV * (1 - c),
	}
end

function Vec3.anyPerpendicularUnit(unitVec: Vec3): Vec3
	local candidate = if math.abs(unitVec.y) < 0.85 then Vec3.UP else Vec3.RIGHT
	return Vec3.unit(Vec3.cross(candidate, unitVec))
end

function Vec3.slerpDirection(fromUnit: Vec3, toUnit: Vec3, maxAngleRad: number): Vec3
	local d = math.clamp(Vec3.dot(fromUnit, toUnit), -1, 1)
	local theta = math.acos(d)
	if theta <= 1e-5 then
		return { x = toUnit.x, y = toUnit.y, z = toUnit.z }
	end
	local step = math.min(theta, math.max(0, maxAngleRad))
	if theta > math.pi - 1e-3 then
		local axis = Vec3.anyPerpendicularUnit(fromUnit)
		return Vec3.unit(Vec3.rotateAroundAxis(fromUnit, axis, step))
	end
	local axis = Vec3.unit(Vec3.cross(fromUnit, toUnit))
	return Vec3.unit(Vec3.rotateAroundAxis(fromUnit, axis, step))
end

return Vec3
