--!strict

local Types = require("./Types")

type UnitAxis = Types.UnitAxis
type AxisPair = Types.AxisPair
type Vec3 = Types.Vec3
type Int3 = Types.Int3
type Basis3 = Types.Basis3
type Quat = Types.Quat

local GravityMath = {}

GravityMath.ALL_AXES = {
	"NegY",
	"PosY",
	"NegX",
	"PosX",
	"NegZ",
	"PosZ",
} :: { UnitAxis }

local AXIS_VECTORS: { [UnitAxis]: Vec3 } = {
	PosX = { x = 1, y = 0, z = 0 },
	NegX = { x = -1, y = 0, z = 0 },
	PosY = { x = 0, y = 1, z = 0 },
	NegY = { x = 0, y = -1, z = 0 },
	PosZ = { x = 0, y = 0, z = 1 },
	NegZ = { x = 0, y = 0, z = -1 },
}

local AXIS_INT3: { [UnitAxis]: Int3 } = {
	PosX = { x = 1, y = 0, z = 0 },
	NegX = { x = -1, y = 0, z = 0 },
	PosY = { x = 0, y = 1, z = 0 },
	NegY = { x = 0, y = -1, z = 0 },
	PosZ = { x = 0, y = 0, z = 1 },
	NegZ = { x = 0, y = 0, z = -1 },
}

local OPPOSITE_AXIS: { [UnitAxis]: UnitAxis } = {
	PosX = "NegX",
	NegX = "PosX",
	PosY = "NegY",
	NegY = "PosY",
	PosZ = "NegZ",
	NegZ = "PosZ",
}

local AXIS_PAIR: { [UnitAxis]: AxisPair } = {
	PosX = "X",
	NegX = "X",
	PosY = "Y",
	NegY = "Y",
	PosZ = "Z",
	NegZ = "Z",
}

function GravityMath.vec3(x: number, y: number, z: number): Vec3
	return { x = x, y = y, z = z }
end

function GravityMath.int3(x: number, y: number, z: number): Int3
	return {
		x = math.floor(x + 0.5),
		y = math.floor(y + 0.5),
		z = math.floor(z + 0.5),
	}
end

function GravityMath.add(a: Vec3, b: Vec3): Vec3
	return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }
end

function GravityMath.sub(a: Vec3, b: Vec3): Vec3
	return { x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }
end

function GravityMath.scale(v: Vec3, s: number): Vec3
	return { x = v.x * s, y = v.y * s, z = v.z * s }
end

function GravityMath.addInt3(a: Int3, b: Int3): Int3
	return { x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }
end

function GravityMath.int3Key(c: Int3): string
	return `{c.x},{c.y},{c.z}`
end

function GravityMath.int3Equals(a: Int3, b: Int3): boolean
	return a.x == b.x and a.y == b.y and a.z == b.z
end

function GravityMath.dot(a: Vec3, b: Vec3): number
	return a.x * b.x + a.y * b.y + a.z * b.z
end

function GravityMath.cross(a: Vec3, b: Vec3): Vec3
	return {
		x = a.y * b.z - a.z * b.y,
		y = a.z * b.x - a.x * b.z,
		z = a.x * b.y - a.y * b.x,
	}
end

function GravityMath.length(v: Vec3): number
	return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
end

function GravityMath.distance(a: Vec3, b: Vec3): number
	local dx = a.x - b.x
	local dy = a.y - b.y
	local dz = a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function GravityMath.normalize(v: Vec3): Vec3
	local len = GravityMath.length(v)
	if len < 1e-7 then
		return { x = 0, y = 1, z = 0 }
	end
	return { x = v.x / len, y = v.y / len, z = v.z / len }
end

function GravityMath.lerpVec3(a: Vec3, b: Vec3, t: number): Vec3
	local alpha = math.clamp(t, 0, 1)
	return {
		x = a.x + (b.x - a.x) * alpha,
		y = a.y + (b.y - a.y) * alpha,
		z = a.z + (b.z - a.z) * alpha,
	}
end

function GravityMath.projectOntoPlane(v: Vec3, planeNormal: Vec3): Vec3
	local n = GravityMath.normalize(planeNormal)
	local d = GravityMath.dot(v, n)
	return GravityMath.sub(v, GravityMath.scale(n, d))
end

function GravityMath.axisToVec3(axis: UnitAxis): Vec3
	local v = AXIS_VECTORS[axis]
	return { x = v.x, y = v.y, z = v.z }
end

function GravityMath.axisToInt3(axis: UnitAxis): Int3
	local v = AXIS_INT3[axis]
	return { x = v.x, y = v.y, z = v.z }
end

function GravityMath.oppositeAxis(axis: UnitAxis): UnitAxis
	return OPPOSITE_AXIS[axis]
end

function GravityMath.upAxisForDown(downAxis: UnitAxis): UnitAxis
	return OPPOSITE_AXIS[downAxis]
end

function GravityMath.axisPair(axis: UnitAxis): AxisPair
	return AXIS_PAIR[axis]
end

function GravityMath.areOrthogonalAxes(a: UnitAxis, b: UnitAxis): boolean
	return AXIS_PAIR[a] ~= AXIS_PAIR[b]
end

function GravityMath.getOrthogonalAxes(axis: UnitAxis): { UnitAxis }
	local result: { UnitAxis } = {}
	for _, candidate in GravityMath.ALL_AXES do
		if AXIS_PAIR[candidate] ~= AXIS_PAIR[axis] then
			table.insert(result, candidate)
		end
	end
	return result
end

function GravityMath.snapToUnitAxis(v: Vec3): UnitAxis
	local ax = math.abs(v.x)
	local ay = math.abs(v.y)
	local az = math.abs(v.z)
	if ax >= ay and ax >= az then
		return if v.x >= 0 then "PosX" else "NegX"
	elseif ay >= ax and ay >= az then
		return if v.y >= 0 then "PosY" else "NegY"
	else
		return if v.z >= 0 then "PosZ" else "NegZ"
	end
end

function GravityMath.classifyTransition(fromDown: UnitAxis, toDown: UnitAxis): Types.ConnectorKind
	if fromDown == toDown then
		return "Flat"
	elseif OPPOSITE_AXIS[fromDown] == toDown then
		return "Twist180"
	else
		return "Fold90"
	end
end

-- Build all 24 right-handed cube symmetry rotations deterministically.
local CUBE_ROTATIONS: { Basis3 } = {}
do
	for _, upAxis in GravityMath.ALL_AXES do
		local upVec = AXIS_VECTORS[upAxis]
		for _, rightAxis in GravityMath.ALL_AXES do
			if AXIS_PAIR[rightAxis] ~= AXIS_PAIR[upAxis] then
				local rightVec = AXIS_VECTORS[rightAxis]
				local backVec = GravityMath.cross(rightVec, upVec)
				table.insert(CUBE_ROTATIONS, {
					right = { x = rightVec.x, y = rightVec.y, z = rightVec.z },
					up = { x = upVec.x, y = upVec.y, z = upVec.z },
					back = backVec,
				})
			end
		end
	end
end

GravityMath.CUBE_ROTATIONS = CUBE_ROTATIONS

function GravityMath.identityBasis(): Basis3
	return {
		right = { x = 1, y = 0, z = 0 },
		up = { x = 0, y = 1, z = 0 },
		back = { x = 0, y = 0, z = 1 },
	}
end

function GravityMath.rotateVec3(basis: Basis3, localVec: Vec3): Vec3
	return {
		x = basis.right.x * localVec.x + basis.up.x * localVec.y + basis.back.x * localVec.z,
		y = basis.right.y * localVec.x + basis.up.y * localVec.y + basis.back.y * localVec.z,
		z = basis.right.z * localVec.x + basis.up.z * localVec.y + basis.back.z * localVec.z,
	}
end

function GravityMath.inverseRotateVec3(basis: Basis3, worldVec: Vec3): Vec3
	return {
		x = GravityMath.dot(basis.right, worldVec),
		y = GravityMath.dot(basis.up, worldVec),
		z = GravityMath.dot(basis.back, worldVec),
	}
end

function GravityMath.rotateInt3(basis: Basis3, localCell: Int3): Int3
	local rotated = GravityMath.rotateVec3(basis, {
		x = localCell.x,
		y = localCell.y,
		z = localCell.z,
	})
	return GravityMath.int3(rotated.x, rotated.y, rotated.z)
end

function GravityMath.rotateAxis(basis: Basis3, localAxis: UnitAxis): UnitAxis
	local rotated = GravityMath.rotateVec3(basis, AXIS_VECTORS[localAxis])
	return GravityMath.snapToUnitAxis(rotated)
end

function GravityMath.composeBasis(outer: Basis3, inner: Basis3): Basis3
	return {
		right = GravityMath.rotateVec3(outer, inner.right),
		up = GravityMath.rotateVec3(outer, inner.up),
		back = GravityMath.rotateVec3(outer, inner.back),
	}
end

function GravityMath.inverseBasis(b: Basis3): Basis3
	return {
		right = { x = b.right.x, y = b.up.x, z = b.back.x },
		up = { x = b.right.y, y = b.up.y, z = b.back.y },
		back = { x = b.right.z, y = b.up.z, z = b.back.z },
	}
end

function GravityMath.findRotationIndex(b: Basis3): number
	for idx, candidate in CUBE_ROTATIONS do
		local dr = GravityMath.distance(candidate.right, b.right)
		local du = GravityMath.distance(candidate.up, b.up)
		local db = GravityMath.distance(candidate.back, b.back)
		if dr < 1e-4 and du < 1e-4 and db < 1e-4 then
			return idx
		end
	end
	return 1
end

function GravityMath.transportVectorAcrossUpChange(
	oldUpRaw: Vec3,
	newUpRaw: Vec3,
	vec: Vec3,
	fallbackAxisRaw: Vec3?
): Vec3
	local oldUp = GravityMath.normalize(oldUpRaw)
	local newUp = GravityMath.normalize(newUpRaw)
	local cosTheta = math.clamp(GravityMath.dot(oldUp, newUp), -1, 1)

	if cosTheta > 0.99999 then
		return vec
	end

	local rotAxis: Vec3
	local angle: number
	if cosTheta < -0.9999 then
		-- 180-degree inversion: rotate around fallback lateral axis so forward continuity holds.
		angle = math.pi
		local fallback = if fallbackAxisRaw ~= nil
			then GravityMath.projectOntoPlane(fallbackAxisRaw, oldUp)
			else GravityMath.vec3(0, 0, 0)
		if GravityMath.length(fallback) > 1e-5 then
			rotAxis = GravityMath.normalize(fallback)
		else
			local trial = if math.abs(oldUp.x) < 0.8
				then GravityMath.vec3(1, 0, 0)
				else GravityMath.vec3(0, 0, 1)
			rotAxis = GravityMath.normalize(GravityMath.cross(oldUp, trial))
		end
	else
		rotAxis = GravityMath.normalize(GravityMath.cross(oldUp, newUp))
		angle = math.acos(cosTheta)
	end

	-- Rodrigues' rotation formula
	local c = math.cos(angle)
	local s = math.sin(angle)
	local term1 = GravityMath.scale(vec, c)
	local term2 = GravityMath.scale(GravityMath.cross(rotAxis, vec), s)
	local term3 = GravityMath.scale(rotAxis, GravityMath.dot(rotAxis, vec) * (1 - c))
	return GravityMath.add(GravityMath.add(term1, term2), term3)
end

function GravityMath.basisFromUpAndForward(upRaw: Vec3, forwardRaw: Vec3): Basis3
	local up = GravityMath.normalize(upRaw)
	local projectedForward = GravityMath.projectOntoPlane(forwardRaw, up)
	if GravityMath.length(projectedForward) < 1e-5 then
		local trial = if math.abs(up.z) < 0.8
			then GravityMath.vec3(0, 0, -1)
			else GravityMath.vec3(1, 0, 0)
		projectedForward = GravityMath.projectOntoPlane(trial, up)
	end
	local forward = GravityMath.normalize(projectedForward)
	local back = GravityMath.scale(forward, -1)
	local right = GravityMath.normalize(GravityMath.cross(up, back))
	return {
		right = right,
		up = up,
		back = back,
	}
end

function GravityMath.transportBasis(currentBasis: Basis3, newUpRaw: Vec3): Basis3
	local newUp = GravityMath.normalize(newUpRaw)
	local oldForward = GravityMath.scale(currentBasis.back, -1)
	local transportedForward = GravityMath.transportVectorAcrossUpChange(
		currentBasis.up,
		newUp,
		oldForward,
		currentBasis.right
	)
	return GravityMath.basisFromUpAndForward(newUp, transportedForward)
end

function GravityMath.quatNormalize(q: Quat): Quat
	local len = math.sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
	if len < 1e-7 then
		return { x = 0, y = 0, z = 0, w = 1 }
	end
	return { x = q.x / len, y = q.y / len, z = q.z / len, w = q.w / len }
end

function GravityMath.quatFromBasis(b: Basis3): Quat
	local m00, m01, m02 = b.right.x, b.up.x, b.back.x
	local m10, m11, m12 = b.right.y, b.up.y, b.back.y
	local m20, m21, m22 = b.right.z, b.up.z, b.back.z

	local trace = m00 + m11 + m22
	local q: Quat
	if trace > 0 then
		local s = math.sqrt(trace + 1.0) * 2
		q = {
			w = 0.25 * s,
			x = (m21 - m12) / s,
			y = (m02 - m20) / s,
			z = (m10 - m01) / s,
		}
	elseif m00 > m11 and m00 > m22 then
		local s = math.sqrt(1.0 + m00 - m11 - m22) * 2
		q = {
			w = (m21 - m12) / s,
			x = 0.25 * s,
			y = (m01 + m10) / s,
			z = (m02 + m20) / s,
		}
	elseif m11 > m22 then
		local s = math.sqrt(1.0 + m11 - m00 - m22) * 2
		q = {
			w = (m02 - m20) / s,
			x = (m01 + m10) / s,
			y = 0.25 * s,
			z = (m12 + m21) / s,
		}
	else
		local s = math.sqrt(1.0 + m22 - m00 - m11) * 2
		q = {
			w = (m10 - m01) / s,
			x = (m02 + m20) / s,
			y = (m12 + m21) / s,
			z = 0.25 * s,
		}
	end
	return GravityMath.quatNormalize(q)
end

function GravityMath.basisFromQuat(qRaw: Quat): Basis3
	local q = GravityMath.quatNormalize(qRaw)
	local xx = q.x * q.x
	local yy = q.y * q.y
	local zz = q.z * q.z
	local xy = q.x * q.y
	local xz = q.x * q.z
	local yz = q.y * q.z
	local wx = q.w * q.x
	local wy = q.w * q.y
	local wz = q.w * q.z

	return {
		right = {
			x = 1 - 2 * (yy + zz),
			y = 2 * (xy + wz),
			z = 2 * (xz - wy),
		},
		up = {
			x = 2 * (xy - wz),
			y = 1 - 2 * (xx + zz),
			z = 2 * (yz + wx),
		},
		back = {
			x = 2 * (xz + wy),
			y = 2 * (yz - wx),
			z = 1 - 2 * (xx + yy),
		},
	}
end

function GravityMath.quatSlerp(aRaw: Quat, bRaw: Quat, tRaw: number): Quat
	local t = math.clamp(tRaw, 0, 1)
	local a = GravityMath.quatNormalize(aRaw)
	local b = GravityMath.quatNormalize(bRaw)

	local dot = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w
	if dot < 0 then
		dot = -dot
		b = { x = -b.x, y = -b.y, z = -b.z, w = -b.w }
	end

	if dot > 0.9995 then
		return GravityMath.quatNormalize({
			x = a.x + (b.x - a.x) * t,
			y = a.y + (b.y - a.y) * t,
			z = a.z + (b.z - a.z) * t,
			w = a.w + (b.w - a.w) * t,
		})
	end

	local theta0 = math.acos(math.clamp(dot, -1, 1))
	local theta = theta0 * t
	local sinTheta = math.sin(theta)
	local sinTheta0 = math.sin(theta0)

	local s0 = math.cos(theta) - dot * sinTheta / sinTheta0
	local s1 = sinTheta / sinTheta0

	return GravityMath.quatNormalize({
		x = s0 * a.x + s1 * b.x,
		y = s0 * a.y + s1 * b.y,
		z = s0 * a.z + s1 * b.z,
		w = s0 * a.w + s1 * b.w,
	})
end

function GravityMath.slerpBasis(a: Basis3, b: Basis3, t: number): Basis3
	local qa = GravityMath.quatFromBasis(a)
	local qb = GravityMath.quatFromBasis(b)
	return GravityMath.basisFromQuat(GravityMath.quatSlerp(qa, qb, t))
end

export type LeapCandidate = {
	hitDistance: number,
	surfaceNormal: Vec3,
	isClaimable: boolean,
}

export type LeapDecision = {
	canLeap: boolean,
	targetDown: UnitAxis,
}

function GravityMath.evaluateGravityLeap(
	currentDown: UnitAxis,
	cooldownRemaining: number,
	maxCaptureDistance: number,
	candidate: LeapCandidate?
): LeapDecision
	if cooldownRemaining > 0 or candidate == nil or not candidate.isClaimable then
		return { canLeap = false, targetDown = currentDown }
	end
	if candidate.hitDistance > maxCaptureDistance then
		return { canLeap = false, targetDown = currentDown }
	end
	-- Surface outward normal points away from the floor, so claiming that surface sets down = -normal.
	local inward = GravityMath.scale(candidate.surfaceNormal, -1)
	local targetDown = GravityMath.snapToUnitAxis(inward)
	if targetDown == currentDown then
		return { canLeap = false, targetDown = currentDown }
	end
	return {
		canLeap = true,
		targetDown = targetDown,
	}
end

return GravityMath
