--!strict

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

local Vec3 = {}

function Vec3.new(x: number, y: number, z: number): Vec3
	return { x = x, y = y, z = z }
end

Vec3.ZERO = { x = 0, y = 0, z = 0 } :: Vec3
Vec3.UP = { x = 0, y = 1, z = 0 } :: Vec3
Vec3.FORWARD = { x = 0, y = 0, z = -1 } :: Vec3
Vec3.RIGHT = { x = 1, y = 0, z = 0 } :: Vec3

function Vec3.add(a: Vec3, b: Vec3): Vec3
	return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }
end

function Vec3.sub(a: Vec3, b: Vec3): Vec3
	return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
end

function Vec3.scale(v: Vec3, s: number): Vec3
	return { x = v.x * s, y = v.y * s, z = v.z * s }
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
	return Vec3.magnitude(Vec3.sub(a, b))
end

function Vec3.unit(v: Vec3): Vec3
	local mag = Vec3.magnitude(v)
	if mag < 1e-6 then
		return Vec3.ZERO
	end
	return { x = v.x / mag, y = v.y / mag, z = v.z / mag }
end

function Vec3.horizontal(v: Vec3): Vec3
	return { x = v.x, y = 0, z = v.z }
end

function Vec3.horizontalSpeed(v: Vec3): number
	return math.sqrt(v.x * v.x + v.z * v.z)
end

function Vec3.clampMagnitude(v: Vec3, maxMag: number): Vec3
	local mag = Vec3.magnitude(v)
	if mag <= maxMag or mag < 1e-6 then
		return v
	end
	local factor = maxMag / mag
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

function Vec3.projectOnPlane(v: Vec3, normal: Vec3): Vec3
	local n = Vec3.unit(normal)
	local d = Vec3.dot(v, n)
	return Vec3.sub(v, Vec3.scale(n, d))
end

return Vec3
