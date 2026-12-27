--!strict

local Vec3 = require("./Vec3")
type Vec3 = Vec3.Vec3

export type MotionKind = "linear_oscillator" | "orbital_ring" | "lissajous_3d" | "pendulum_arc"

export type PlatformColor = {
	r: number,
	g: number,
	b: number,
}

export type MovingPlatformSpec = {
	id: string,
	stage: number,
	kind: MotionKind,
	size: Vec3,
	color: PlatformColor,
	origin: Vec3,
	-- Linear oscillator: moves origin <-> target
	target: Vec3?,
	-- Orbital ring & pendulum: radius/amplitudes, axis, frequency, phase
	amplitude: Vec3?,
	axis: Vec3?,
	radius: number?,
	secondaryRadius: number?,
	frequency: number, -- cycles or radians parameter (radians/sec)
	freqY: number?,
	freqZ: number?,
	phase: number,
	phaseY: number?,
	phaseZ: number?,
	orientRadiallyFromOrigin: boolean?,
	swingAngleRad: number?,
	fixedUp: Vec3?,
}

export type PlatformPose = {
	position: Vec3,
	linearVelocity: Vec3,
	upVector: Vec3,
	rightVector: Vec3,
	angularVelocity: Vec3,
}

local MovingPlatform = {}

local function buildBasisFromUp(upRaw: Vec3, preferredForward: Vec3): (Vec3, Vec3)
	local up = Vec3.unitOr(upRaw, Vec3.UP)
	local tangent = Vec3.projectOnPlane(preferredForward, up)
	if Vec3.magnitudeSq(tangent) < 1e-5 then
		tangent = Vec3.anyPerpendicularUnit(up)
	else
		tangent = Vec3.unit(tangent)
	end
	local right = Vec3.unit(Vec3.cross(tangent, up))
	return up, right
end

function MovingPlatform.evaluate(spec: MovingPlatformSpec, timeSec: number): PlatformPose
	local w = spec.frequency
	local phi = spec.phase
	local defaultUp = spec.fixedUp or Vec3.UP

	if spec.kind == "linear_oscillator" then
		local target = spec.target or spec.origin
		local mid = Vec3.lerp(spec.origin, target, 0.5)
		local halfSpan = Vec3.scale(Vec3.sub(target, spec.origin), 0.5)
		local s = math.sin(w * timeSec + phi)
		local ds = w * math.cos(w * timeSec + phi)

		local pos = Vec3.add(mid, Vec3.scale(halfSpan, s))
		local vel = Vec3.scale(halfSpan, ds)
		local up, right = buildBasisFromUp(defaultUp, Vec3.FORWARD)
		return {
			position = pos,
			linearVelocity = vel,
			upVector = up,
			rightVector = right,
			angularVelocity = Vec3.ZERO,
		}
	elseif spec.kind == "orbital_ring" then
		local axis = Vec3.unitOr(spec.axis or Vec3.UP, Vec3.UP)
		local basisA = Vec3.anyPerpendicularUnit(axis)
		local basisB = Vec3.unit(Vec3.cross(axis, basisA))
		local r1 = spec.radius or 24
		local r2 = spec.secondaryRadius or r1
		local theta = w * timeSec + phi
		local c = math.cos(theta)
		local s = math.sin(theta)

		local offset = Vec3.add(Vec3.scale(basisA, r1 * c), Vec3.scale(basisB, r2 * s))
		local pos = Vec3.add(spec.origin, offset)
		local vel = Vec3.add(Vec3.scale(basisA, -r1 * w * s), Vec3.scale(basisB, r2 * w * c))

		if spec.orientRadiallyFromOrigin then
			local radialUp = Vec3.unitOr(offset, defaultUp)
			local tangentDir = Vec3.unitOr(vel, axis)
			local up, right = buildBasisFromUp(radialUp, tangentDir)
			-- For circular orbit (r1 == r2), angular velocity is w * axis
			local angVel = if math.abs(r1 - r2) < 1e-3 then Vec3.scale(axis, w) else Vec3.ZERO
			return {
				position = pos,
				linearVelocity = vel,
				upVector = up,
				rightVector = right,
				angularVelocity = angVel,
			}
		end

		local up, right = buildBasisFromUp(defaultUp, Vec3.FORWARD)
		return {
			position = pos,
			linearVelocity = vel,
			upVector = up,
			rightVector = right,
			angularVelocity = Vec3.ZERO,
		}
	elseif spec.kind == "lissajous_3d" then
		local amp = spec.amplitude or { x = 16, y = 6, z = 14 }
		local wx = w
		local wy = spec.freqY or (w * 2)
		local wz = spec.freqZ or (w * 1.5)
		local px = phi
		local py = spec.phaseY or 0
		local pz = spec.phaseZ or (math.pi * 0.5)

		local pos = {
			x = spec.origin.x + amp.x * math.sin(wx * timeSec + px),
			y = spec.origin.y + amp.y * math.sin(wy * timeSec + py),
			z = spec.origin.z + amp.z * math.sin(wz * timeSec + pz),
		}
		local vel = {
			x = amp.x * wx * math.cos(wx * timeSec + px),
			y = amp.y * wy * math.cos(wy * timeSec + py),
			z = amp.z * wz * math.cos(wz * timeSec + pz),
		}
		local up, right = buildBasisFromUp(defaultUp, Vec3.FORWARD)
		return {
			position = pos,
			linearVelocity = vel,
			upVector = up,
			rightVector = right,
			angularVelocity = Vec3.ZERO,
		}
	elseif spec.kind == "pendulum_arc" then
		local pivotAxis = Vec3.unitOr(spec.axis or { x = 0, y = 0, z = 1 }, { x = 0, y = 0, z = 1 })
		local armLen = spec.radius or 26
		local maxSwing = spec.swingAngleRad or 0.72
		local restDir = Vec3.unitOr(Vec3.projectOnPlane(Vec3.DOWN, pivotAxis), Vec3.DOWN)

		local angle = maxSwing * math.sin(w * timeSec + phi)
		local dAngle = maxSwing * w * math.cos(w * timeSec + phi)

		local armDir = Vec3.rotateAroundAxis(restDir, pivotAxis, angle)
		local armVec = Vec3.scale(armDir, armLen)
		local pos = Vec3.add(spec.origin, armVec)
		local omegaVec = Vec3.scale(pivotAxis, dAngle)
		local vel = Vec3.cross(omegaVec, armVec)

		local up, right = buildBasisFromUp(defaultUp, Vec3.FORWARD)
		return {
			position = pos,
			linearVelocity = vel,
			upVector = up,
			rightVector = right,
			angularVelocity = Vec3.ZERO,
		}
	end

	local up, right = buildBasisFromUp(defaultUp, Vec3.FORWARD)
	return {
		position = spec.origin,
		linearVelocity = Vec3.ZERO,
		upVector = up,
		rightVector = right,
		angularVelocity = Vec3.ZERO,
	}
end

return MovingPlatform
