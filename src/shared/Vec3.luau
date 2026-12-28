--!strict

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type ColorRGB = {
	r: number,
	g: number,
	b: number,
}

local Vec3 = {}

Vec3.zero = { x = 0, y = 0, z = 0 }
Vec3.xAxis = { x = 1, y = 0, z = 0 }
Vec3.yAxis = { x = 0, y = 1, z = 0 }
Vec3.zAxis = { x = 0, y = 0, z = 1 }

function Vec3.new(x: number, y: number, z: number): Vec3
	return { x = x, y = y, z = z }
end

function Vec3.rgb(r: number, g: number, b: number): ColorRGB
	return { r = r, g = g, b = b }
end

function Vec3.add(a: Vec3, b: Vec3): Vec3
	return {
		x = a.x + b.x,
		y = a.y + b.y,
		z = a.z + b.z,
	}
end

function Vec3.sub(a: Vec3, b: Vec3): Vec3
	return {
		x = a.x - b.x,
		y = a.y - b.y,
		z = a.z - b.z,
	}
end

function Vec3.scale(v: Vec3, s: number): Vec3
	return {
		x = v.x * s,
		y = v.y * s,
		z = v.z * s,
	}
end

function Vec3.addScaled(a: Vec3, b: Vec3, s: number): Vec3
	return {
		x = a.x + b.x * s,
		y = a.y + b.y * s,
		z = a.z + b.z * s,
	}
end

function Vec3.neg(v: Vec3): Vec3
	return {
		x = -v.x,
		y = -v.y,
		z = -v.z,
	}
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

function Vec3.magSq(v: Vec3): number
	return v.x * v.x + v.y * v.y + v.z * v.z
end

function Vec3.mag(v: Vec3): number
	return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

function Vec3.distSq(a: Vec3, b: Vec3): number
	local dx = a.x - b.x
	local dy = a.y - b.y
	local dz = a.z - b.z
	return dx * dx + dy * dy + dz * dz
end

function Vec3.dist(a: Vec3, b: Vec3): number
	return math.sqrt(Vec3.distSq(a, b))
end

function Vec3.safeUnit(v: Vec3, fallback: Vec3?): Vec3
	local lenSq = v.x * v.x + v.y * v.y + v.z * v.z
	if lenSq < 1e-12 then
		return fallback or Vec3.yAxis
	end
	local inv = 1 / math.sqrt(lenSq)
	return {
		x = v.x * inv,
		y = v.y * inv,
		z = v.z * inv,
	}
end

function Vec3.lerp(a: Vec3, b: Vec3, alpha: number): Vec3
	local t = math.clamp(alpha, 0, 1)
	return {
		x = a.x + (b.x - a.x) * t,
		y = a.y + (b.y - a.y) * t,
		z = a.z + (b.z - a.z) * t,
	}
end

function Vec3.projectOnPlane(v: Vec3, unitNormal: Vec3): Vec3
	local d = Vec3.dot(v, unitNormal)
	return {
		x = v.x - unitNormal.x * d,
		y = v.y - unitNormal.y * d,
		z = v.z - unitNormal.z * d,
	}
end

function Vec3.clampMag(v: Vec3, maxLen: number): Vec3
	local lenSq = Vec3.magSq(v)
	if lenSq <= maxLen * maxLen or lenSq < 1e-12 then
		return v
	end
	local s = maxLen / math.sqrt(lenSq)
	return Vec3.scale(v, s)
end

-- Rodrigues' rotation formula around a unit axis
function Vec3.rotateAroundAxis(v: Vec3, unitAxis: Vec3, angleRad: number): Vec3
	local c = math.cos(angleRad)
	local s = math.sin(angleRad)
	local kDotV = Vec3.dot(unitAxis, v)
	local kCrossV = Vec3.cross(unitAxis, v)
	return {
		x = v.x * c + kCrossV.x * s + unitAxis.x * kDotV * (1 - c),
		y = v.y * c + kCrossV.y * s + unitAxis.y * kDotV * (1 - c),
		z = v.z * c + kCrossV.z * s + unitAxis.z * kDotV * (1 - c),
	}
end

-- Minimal-angle rotation mapping unit vector `fromUnit` onto `toUnit`, applied to `v`
function Vec3.rotateBetweenUnitVectors(fromUnit: Vec3, toUnit: Vec3, v: Vec3): Vec3
	local cosTheta = math.clamp(Vec3.dot(fromUnit, toUnit), -1, 1)
	if cosTheta > 1 - 1e-8 then
		return v
	end

	local axis = Vec3.cross(fromUnit, toUnit)
	local axisLenSq = Vec3.magSq(axis)
	if axisLenSq < 1e-12 then
		-- 180-degree antiparallel fallback: pick any orthogonal unit axis
		local candidate = if math.abs(fromUnit.x) < 0.8 then Vec3.xAxis else Vec3.yAxis
		local ortho = Vec3.safeUnit(Vec3.cross(fromUnit, candidate), Vec3.zAxis)
		return Vec3.rotateAroundAxis(v, ortho, math.pi)
	end

	local unitAxis = Vec3.scale(axis, 1 / math.sqrt(axisLenSq))
	local angle = math.acos(cosTheta)
	return Vec3.rotateAroundAxis(v, unitAxis, angle)
end

function Vec3.slerpUnit(aUnit: Vec3, bUnit: Vec3, alpha: number): Vec3
	local t = math.clamp(alpha, 0, 1)
	local cosTheta = math.clamp(Vec3.dot(aUnit, bUnit), -1, 1)
	if cosTheta > 0.9995 then
		return Vec3.safeUnit(Vec3.lerp(aUnit, bUnit, t), aUnit)
	end
	local axis = Vec3.cross(aUnit, bUnit)
	local axisLenSq = Vec3.magSq(axis)
	if axisLenSq < 1e-12 then
		local candidate = if math.abs(aUnit.x) < 0.8 then Vec3.xAxis else Vec3.yAxis
		local ortho = Vec3.safeUnit(Vec3.cross(aUnit, candidate), Vec3.zAxis)
		return Vec3.rotateAroundAxis(aUnit, ortho, math.pi * t)
	end
	local unitAxis = Vec3.scale(axis, 1 / math.sqrt(axisLenSq))
	local angle = math.acos(cosTheta) * t
	return Vec3.safeUnit(Vec3.rotateAroundAxis(aUnit, unitAxis, angle), bUnit)
end

function Vec3.isFinite(v: Vec3): boolean
	return v.x == v.x
		and v.y == v.y
		and v.z == v.z
		and math.abs(v.x) < math.huge
		and math.abs(v.y) < math.huge
		and math.abs(v.z) < math.huge
end

function Vec3.approxEq(a: Vec3, b: Vec3, eps: number?): boolean
	local tol = eps or 1e-5
	return math.abs(a.x - b.x) <= tol and math.abs(a.y - b.y) <= tol and math.abs(a.z - b.z) <= tol
end

return Vec3
