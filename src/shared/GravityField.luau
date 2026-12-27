--!strict

local Vec3 = require("./Vec3")
type Vec3 = Vec3.Vec3

export type FieldKind =
	"uniform_tilted"
	| "tidal_pulse"
	| "radial_core"
	| "helical_corkscrew"
	| "magnetic_dipole"
	| "lorentz_velocity"
	| "standing_wave"
	| "binary_singularity"

export type BoundsShape = "box" | "sphere"

export type GravityZoneSpec = {
	id: string,
	name: string,
	modeLabel: string,
	kind: FieldKind,
	priority: number,
	shape: BoundsShape,
	center: Vec3,
	halfExtents: Vec3, -- used for "box"
	radius: number, -- used for "sphere"
	falloff: number, -- smoothstep feather distance at boundary
	baseG: number, -- multiplier of DEFAULT_GRAVITY
	-- Mode-specific parameters (optional with clean defaults)
	direction: Vec3?,
	pulseFreq: number?,
	spatialFreq: number?,
	swayAmp: number?,
	swayFreq: number?,
	coreRadius: number?,
	exponent: number?,
	repulsive: boolean?,
	twistPeriodZ: number?,
	twistStartZ: number?,
	twistHarmonicAmp: number?,
	radialPullG: number?,
	poleNorth: Vec3?,
	poleSouth: Vec3?,
	dipoleSoftening: number?,
	magneticAxis: Vec3?,
	lorentzGain: number?,
	liftGainG: number?,
	referenceSpeed: number?,
	waveAmpX: number?,
	waveAmpZ: number?,
	binaryOrbitRadius: number?,
	binaryOrbitFreq: number?,
}

export type GravitySample = {
	acceleration: Vec3,
	upDirection: Vec3,
	magnitude: number,
	gMultiple: number,
	activeZoneId: string,
	activeZoneName: string,
	modeLabel: string,
	polarity: number,
}

local GravityField = {}

GravityField.DEFAULT_GRAVITY = 196.2
GravityField.MIN_GRAVITY_ACCEL = 18.0
GravityField.MAX_GRAVITY_ACCEL = 520.0

local function smoothstep01(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

function GravityField.zoneWeight(zone: GravityZoneSpec, pos: Vec3): number
	local falloff = math.max(zone.falloff, 0.001)
	if zone.shape == "sphere" then
		local dist = Vec3.distance(pos, zone.center)
		if dist >= zone.radius + falloff then
			return 0
		elseif dist <= zone.radius then
			return 1
		end
		return 1 - smoothstep01((dist - zone.radius) / falloff)
	else
		local dx = math.max(0, math.abs(pos.x - zone.center.x) - zone.halfExtents.x)
		local dy = math.max(0, math.abs(pos.y - zone.center.y) - zone.halfExtents.y)
		local dz = math.max(0, math.abs(pos.z - zone.center.z) - zone.halfExtents.z)
		local outsideDist = math.sqrt(dx * dx + dy * dy + dz * dz)
		if outsideDist <= 0 then
			return 1
		elseif outsideDist >= falloff then
			return 0
		end
		return 1 - smoothstep01(outsideDist / falloff)
	end
end

function GravityField.evaluateZoneRaw(
	zone: GravityZoneSpec,
	pos: Vec3,
	vel: Vec3,
	timeSec: number
): Vec3
	local g0 = GravityField.DEFAULT_GRAVITY * zone.baseG

	if zone.kind == "uniform_tilted" then
		local dir = Vec3.unitOr(zone.direction or Vec3.DOWN, Vec3.DOWN)
		return Vec3.scale(dir, g0)
	elseif zone.kind == "tidal_pulse" then
		local omega = zone.pulseFreq or 1.35
		local ky = zone.spatialFreq or 0.025
		local swayAmp = zone.swayAmp or 0.36
		local swayFreq = zone.swayFreq or 0.9
		local s = math.sin(omega * timeSec + ky * pos.y)
		-- Nonlinear sin^4 breathing between ~0.24g and ~1.92g
		local magFactor = 0.24 + 1.68 * (s * s * s * s)
		local tiltX = math.sin(swayFreq * timeSec + 0.03 * pos.z) * swayAmp
		local tiltZ = math.cos(swayFreq * 0.7 * timeSec + 0.02 * pos.x) * (swayAmp * 0.35)
		local dir = Vec3.unitOr({ x = tiltX, y = -1, z = tiltZ }, Vec3.DOWN)
		return Vec3.scale(dir, g0 * magFactor)
	elseif zone.kind == "radial_core" then
		local offset = Vec3.sub(pos, zone.center)
		local dist = Vec3.magnitude(offset)
		local coreR = math.max(zone.coreRadius or 20, 4)
		local safeDist = math.max(dist, coreR * 0.75)
		local expPower = zone.exponent or 1.7
		-- Inverse-power law scaled at reference surface coreR
		local scaleFactor = math.clamp((coreR / safeDist) ^ expPower, 0.22, 2.35)
		local radialOut = Vec3.unitOr(offset, Vec3.UP)
		local sign = if zone.repulsive then 1 else -1
		return Vec3.scale(radialOut, sign * g0 * scaleFactor)
	elseif zone.kind == "helical_corkscrew" then
		local startZ = zone.twistStartZ or (zone.center.z - zone.halfExtents.z)
		local periodZ = math.max(zone.twistPeriodZ or 125, 20)
		local harmonic = zone.twistHarmonicAmp or 0.32
		local swirlRate = zone.pulseFreq or 0.18
		local relZ = pos.z - startZ
		-- Nonlinear helical angle theta(z, t)
		local theta = (2 * math.pi * relZ / periodZ)
			+ harmonic * math.sin(0.075 * relZ)
			+ swirlRate * math.sin(0.8 * timeSec)
		-- At theta = 0, down is (0, -1, 0); at pi/2, (+1, 0, 0); at pi, (0, +1, 0); at 3pi/2, (-1, 0, 0)
		local helicalDown = {
			x = math.sin(theta),
			y = -math.cos(theta),
			z = 0,
		}
		-- Add mild radial outward centrifugal confinement toward the tunnel walls
		local radialX = pos.x - zone.center.x
		local radialY = pos.y - zone.center.y
		local rho = math.sqrt(radialX * radialX + radialY * radialY)
		local radialBoost = zone.radialPullG or 0.28
		if rho > 1.0 then
			local invRho = 1 / rho
			local wallFactor = math.clamp(rho / 20, 0, 1.25) * radialBoost
			helicalDown = Vec3.unitOr({
				x = helicalDown.x + radialX * invRho * wallFactor,
				y = helicalDown.y + radialY * invRho * wallFactor,
				z = 0,
			}, Vec3.DOWN)
		end
		return Vec3.scale(helicalDown, g0)
	elseif zone.kind == "magnetic_dipole" then
		local pNorth = zone.poleNorth
			or { x = zone.center.x - 24, y = zone.center.y + 8, z = zone.center.z - 28 }
		local pSouth = zone.poleSouth
			or { x = zone.center.x + 24, y = zone.center.y + 8, z = zone.center.z + 28 }
		local epsSq = (zone.dipoleSoftening or 24) ^ 2

		local rN = Vec3.sub(pos, pNorth)
		local rS = Vec3.sub(pos, pSouth)
		local dN3 = (Vec3.magnitudeSq(rN) + epsSq) ^ 1.5
		local dS3 = (Vec3.magnitudeSq(rS) + epsSq) ^ 1.5

		-- Field lines arch out from North repulsor and curve into South attractor, mixed with gentle floor anchor
		local field = {
			x = (rN.x / dN3 - rS.x / dS3) * 28000,
			y = (rN.y / dN3 - rS.y / dS3) * 28000 - 0.55,
			z = (rN.z / dN3 - rS.z / dS3) * 28000,
		}
		local rawMag = Vec3.magnitude(field)
		local shapedMag = g0 * math.clamp(0.45 + 0.75 * rawMag, 0.42, 1.85)
		return Vec3.scale(Vec3.unitOr(field, Vec3.DOWN), shapedMag)
	elseif zone.kind == "lorentz_velocity" then
		local bAxis =
			Vec3.unitOr(zone.magneticAxis or { x = 0, y = -1, z = 0.15 }, { x = 0, y = -1, z = 0 })
		local lorentzGain = zone.lorentzGain or 1.85
		local liftGain = (zone.liftGainG or 1.08) * GravityField.DEFAULT_GRAVITY
		local vRef = math.max(zone.referenceSpeed or 32, 5)

		local speedSq = Vec3.magnitudeSq(vel)
		local sat = speedSq / (vRef * vRef + speedSq)

		-- Base heavy gravity + velocity cross B sideways bank + nonlinear speed^2 anti-gravity lift
		local vCrossB = Vec3.cross(vel, bAxis)
		local raw = {
			x = vCrossB.x * lorentzGain,
			y = -g0 + liftGain * sat + vCrossB.y * (lorentzGain * 0.45),
			z = vCrossB.z * lorentzGain,
		}
		return Vec3.clampMagnitude(
			raw,
			GravityField.DEFAULT_GRAVITY * 0.22,
			GravityField.DEFAULT_GRAVITY * 2.15
		)
	elseif zone.kind == "standing_wave" then
		local omega = zone.pulseFreq or 1.45
		local kz = zone.spatialFreq or 0.048
		local ampX = (zone.waveAmpX or 0.42) * GravityField.DEFAULT_GRAVITY
		local ampZ = (zone.waveAmpZ or 0.20) * GravityField.DEFAULT_GRAVITY

		local phase = kz * pos.z - omega * timeSec
		local c = math.cos(phase)
		-- Signed quadratic wave: swings between heavy downward (-1.62g) and upward anti-gravity swell (+0.72g)!
		local signedQuad = c * math.abs(c)
		local gy = -GravityField.DEFAULT_GRAVITY * (0.45 + 1.17 * signedQuad)
		local gx = ampX
			* math.sin(kz * 0.85 * pos.z + omega * 0.8 * timeSec)
			* math.cos(0.03 * pos.y)
		local gz = ampZ * math.sin(0.06 * pos.x - omega * 1.1 * timeSec)
		return Vec3.clampMagnitude(
			{ x = gx, y = gy, z = gz },
			GravityField.MIN_GRAVITY_ACCEL,
			GravityField.DEFAULT_GRAVITY * 2.1
		)
	elseif zone.kind == "binary_singularity" then
		local orbitR = zone.binaryOrbitRadius or 28
		local orbitOmega = zone.binaryOrbitFreq or 0.75
		local angle = orbitOmega * timeSec

		-- Twin orbiting cores revolving in 3D tilted plane
		local coreA = {
			x = zone.center.x + orbitR * math.cos(angle),
			y = zone.center.y + 10 * math.sin(angle * 1.5),
			z = zone.center.z + orbitR * 0.65 * math.sin(angle),
		}
		local coreB = {
			x = zone.center.x - orbitR * math.cos(angle),
			y = zone.center.y - 10 * math.sin(angle * 1.5),
			z = zone.center.z - orbitR * 0.65 * math.sin(angle),
		}

		local softSq = (zone.coreRadius or 22) ^ 2
		local rA = Vec3.sub(coreA, pos)
		local rB = Vec3.sub(coreB, pos)
		local wA = 1 / ((Vec3.magnitudeSq(rA) + softSq) ^ 1.25)
		local wB = 0.82 / ((Vec3.magnitudeSq(rB) + softSq) ^ 1.25)

		-- Combine binary attraction + downward anchor + gentle Lorentz swirl + tidal pulse
		local swirl = Vec3.cross(vel, Vec3.UP)
		local pulse = 0.78 + 0.42 * math.sin(1.7 * timeSec + 0.03 * pos.z)
		local combined = {
			x = (rA.x * wA + rB.x * wB) * 18500 + swirl.x * 1.1,
			y = (rA.y * wA + rB.y * wB) * 18500 - 0.72 * g0,
			z = (rA.z * wA + rB.z * wB) * 18500 + swirl.z * 1.1,
		}
		local dir = Vec3.unitOr(combined, Vec3.DOWN)
		return Vec3.scale(
			dir,
			math.clamp(g0 * pulse, GravityField.MIN_GRAVITY_ACCEL, GravityField.MAX_GRAVITY_ACCEL)
		)
	end

	return { x = 0, y = -g0, z = 0 }
end

function GravityField.evaluate(
	zones: { GravityZoneSpec },
	pos: Vec3,
	vel: Vec3,
	timeSec: number,
	polarity: number?
): GravitySample
	local pol = if polarity ~= nil and polarity < 0 then -1 else 1
	local defaultAccel = { x = 0, y = -GravityField.DEFAULT_GRAVITY, z = 0 }

	local bestZone: GravityZoneSpec? = nil
	local bestScore = 0
	local weightedSum = { x = 0, y = 0, z = 0 }
	local totalWeight = 0

	for _, zone in zones do
		local w = GravityField.zoneWeight(zone, pos)
		if w > 0 then
			local priorityBoost = 1 + math.max(0, zone.priority) * 0.25
			local effWeight = w * priorityBoost
			local zoneAccel = GravityField.evaluateZoneRaw(zone, pos, vel, timeSec)
			weightedSum.x += zoneAccel.x * effWeight
			weightedSum.y += zoneAccel.y * effWeight
			weightedSum.z += zoneAccel.z * effWeight
			totalWeight += effWeight

			if effWeight > bestScore then
				bestScore = effWeight
				bestZone = zone
			end
		end
	end

	local blended: Vec3
	if totalWeight <= 0 then
		blended = defaultAccel
	elseif totalWeight < 1 then
		local zoneAvg = Vec3.scale(weightedSum, 1 / totalWeight)
		blended = Vec3.lerp(defaultAccel, zoneAvg, totalWeight)
	else
		blended = Vec3.scale(weightedSum, 1 / totalWeight)
	end

	if not Vec3.isFinite(blended) then
		blended = defaultAccel
	end

	local polarized = Vec3.scale(blended, pol)
	local clamped = Vec3.clampMagnitude(
		polarized,
		GravityField.MIN_GRAVITY_ACCEL,
		GravityField.MAX_GRAVITY_ACCEL
	)
	local mag = Vec3.magnitude(clamped)
	local upDir = Vec3.unitOr(Vec3.negate(clamped), Vec3.UP)

	return {
		acceleration = clamped,
		upDirection = upDir,
		magnitude = mag,
		gMultiple = mag / GravityField.DEFAULT_GRAVITY,
		activeZoneId = if bestZone then bestZone.id else "void_baseline",
		activeZoneName = if bestZone then bestZone.name else "Baseline Anchor Well",
		modeLabel = if bestZone then bestZone.modeLabel else "1.0G STANDARD",
		polarity = pol,
	}
end

return GravityField
