--!strict

local SpeciesConfig = require("../Config/SpeciesConfig")
local WorldConfig = require("../Config/WorldConfig")
local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3
export type SpeciesDef = SpeciesConfig.SpeciesDef
export type AeroProfile = SpeciesConfig.AeroProfile

export type WingState = {
	extension: number, -- 0 (folded/tucked) .. 1 (fully spread)
	sweep: number, -- 0 (neutral) .. 1 (swept back for speed)
	flapPhase: number, -- 0 .. 2*pi continuous cycle
	flapActive: boolean, -- true while executing a wingbeat
	flareActive: boolean, -- airbrake / landing flare
	tuckActive: boolean, -- high-speed dive tuck
	feetExtended: boolean, -- landing gear ready
	stamina: number,
	bonkTimer: number, -- >0 while tumbling after window/wall impact
	stalled: boolean,
	stallIntensity: number, -- 0..1 for HUD/audio
	wingLoading: number, -- normalized G-load
	aoaRad: number,
	airspeed: number,
}

export type FlightInput = {
	flapPressed: boolean,
	tuckHeld: boolean,
	flareHeld: boolean,
	feetExtended: boolean,
	pitchInput: number, -- -1 (nose down) .. +1 (nose up)
	rollInput: number, -- -1 (left) .. +1 (right)
	yawInput: number, -- -1 .. +1
}

export type FlightFrame = {
	position: Vec3,
	velocity: Vec3,
	forward: Vec3, -- unit vector
	up: Vec3, -- unit vector
	right: Vec3, -- unit vector
	wind: Vec3, -- local air velocity (includes thermals)
	payloadMass: number, -- carried food + any mounted squirrel
}

export type AeroStepResult = {
	netForce: Vec3,
	liftForce: Vec3,
	dragForce: Vec3,
	thrustForce: Vec3,
	gravityForce: Vec3,
	newVelocity: Vec3,
	stalled: boolean,
	stallIntensity: number,
	aoaRad: number,
	airspeed: number,
	wingLoading: number,
	flapDownstroke: boolean,
	pitchTorqueBias: number, -- CoG nose-down/up bias from payload or stall
}

local Aerodynamics = {}

function Aerodynamics.newWingState(species: SpeciesDef): WingState
	return {
		extension = 1.0,
		sweep = 0.0,
		flapPhase = 0.0,
		flapActive = false,
		flareActive = false,
		tuckActive = false,
		feetExtended = false,
		stamina = species.maxStamina,
		bonkTimer = 0.0,
		stalled = false,
		stallIntensity = 0.0,
		wingLoading = 0.0,
		aoaRad = 0.0,
		airspeed = 0.0,
	}
end

function Aerodynamics.computeLiftCoefficient(
	aoaRad: number,
	aero: AeroProfile
): (number, boolean, number)
	local stallAngle = aero.stallAngleRad
	local negStallAngle = -stallAngle * 1.45

	-- Normal attached-flow envelope (includes negative AoA pushover into dives without stalling!)
	if aoaRad <= stallAngle and aoaRad >= negStallAngle then
		local rawCl = aero.clZero + aero.clSlope * aoaRad
		local cl = math.clamp(rawCl, -aero.clMax * 0.75, aero.clMax)
		local stallProximity = if aoaRad > 0
			then math.clamp((aoaRad - stallAngle * 0.78) / (stallAngle * 0.22), 0, 1) * 0.45
			else 0
		return cl, false, stallProximity
	end

	-- Post-stall separated flow: lift drops sharply past critical positive (or extreme negative) AoA
	local limit = if aoaRad > 0 then stallAngle else math.abs(negStallAngle)
	local excess = math.abs(aoaRad) - limit
	local dropFactor = math.exp(-excess * 4.2)
	local sign = if aoaRad >= 0 then 1 else -0.75
	local postStallCl = sign * aero.clMax * (0.28 + 0.72 * dropFactor)
	local intensity = math.clamp(0.55 + excess / math.rad(25), 0.55, 1.0)
	return postStallCl, true, intensity
end

function Aerodynamics.computeDragCoefficient(
	cl: number,
	aero: AeroProfile,
	flareActive: boolean,
	tuckActive: boolean,
	stalled: boolean
): number
	local oswald = 0.86
	local induced = (cl * cl) / (math.pi * math.max(2.0, aero.aspectRatio) * oswald)
	local baseParasitic = if tuckActive then aero.cdParasitic * 0.45 else aero.cdParasitic
	local cd = baseParasitic + induced
	if flareActive then
		cd += 0.95 -- Strong wing-flare airbrake so holding Flare & Land slows quickly for wires/branches
	end
	if stalled then
		cd += 0.36
	end
	return cd
end

function Aerodynamics.step(
	species: SpeciesDef,
	state: WingState,
	frame: FlightFrame,
	input: FlightInput,
	dt: number
): AeroStepResult
	local aero = species.aero
	assert(aero ~= nil, `Species {species.id} has no AeroProfile`)

	local safeDt = math.clamp(dt, 1 / 240, 0.1)
	local totalMass = math.max(0.05, species.mass + math.max(0, frame.payloadMass))

	-- Bonk recovery timer
	if state.bonkTimer > 0 then
		state.bonkTimer = math.max(0, state.bonkTimer - safeDt)
	end

	local controlDisabled = state.bonkTimer > 0

	-- Wing deployment target (physical transition, not instant)
	state.tuckActive = (not controlDisabled) and input.tuckHeld
	state.flareActive = (not controlDisabled) and input.flareHeld and not state.tuckActive
	state.feetExtended = (not controlDisabled) and input.feetExtended

	local targetExtension = if state.tuckActive then 0.16 elseif state.flareActive then 1.0 else 0.95
	local targetSweep = if state.tuckActive then 0.96 elseif state.flareActive then 0.0 else 0.22
	local deployRate = 6.5
	state.extension += (targetExtension - state.extension) * math.min(1, safeDt * deployRate)
	state.sweep += (targetSweep - state.sweep) * math.min(1, safeDt * deployRate)

	-- Flap cycle (downstroke vs upstroke)
	local flapDownstroke = false
	if
		not controlDisabled
		and input.flapPressed
		and not state.tuckActive
		and state.stamina >= aero.flapStaminaCost
	then
		if not state.flapActive then
			state.flapActive = true
			state.flapPhase = 0
			state.stamina = math.max(0, state.stamina - aero.flapStaminaCost)
		end
	end

	if state.flapActive then
		local omega = aero.flapFrequency * math.pi * 2
		state.flapPhase += omega * safeDt
		if state.flapPhase < math.pi then
			flapDownstroke = true
		end
		if state.flapPhase >= math.pi * 2 then
			state.flapPhase = 0
			state.flapActive = false
		end
	else
		-- Stamina recovery while soaring/gliding
		state.stamina = math.min(species.maxStamina, state.stamina + 6.5 * safeDt)
	end

	-- Relative air velocity (bird velocity minus local wind/thermal)
	local relVel = Vec3.sub(frame.velocity, frame.wind)
	local airspeed = Vec3.magnitude(relVel)

	-- Angle of attack: angle between forward wing chord and relative airflow
	local aoaRad = 0.0
	if airspeed > 1.0 then
		local airDir = Vec3.unit(relVel)
		local forwardComp = Vec3.dot(airDir, frame.forward)
		local upComp = Vec3.dot(airDir, frame.up)
		-- Positive AoA when air comes from slightly below the wing (upComp < 0)
		aoaRad = math.atan2(-upComp, math.max(0.05, forwardComp))
		if state.flareActive then
			aoaRad += math.rad(8)
		end
	end

	local cl, stalled, stallIntensity = Aerodynamics.computeLiftCoefficient(aoaRad, aero)
	if airspeed < 15.0 and not flapDownstroke and not state.flapActive then
		-- Below minimum gliding airspeed without flapping
		stalled = true
		stallIntensity = math.max(stallIntensity, math.clamp((15.0 - airspeed) / 10.0, 0.35, 0.9))
	end

	local cd =
		Aerodynamics.computeDragCoefficient(cl, aero, state.flareActive, state.tuckActive, stalled)

	-- Effective wing surface S scales with wing extension
	local effectiveArea = aero.wingArea * math.max(0.14, state.extension)
	local q = 0.5 * WorldConfig.AIR_DENSITY * airspeed * airspeed -- dynamic pressure

	-- Lift acts strictly perpendicular to relative velocity in the wing's up-plane (preserves kinetic energy!)
	local liftMag = q * effectiveArea * cl
	local liftDir = frame.up
	if airspeed > 1.0 then
		local airDir = Vec3.unit(relVel)
		local projectedUp = Vec3.projectOnPlane(frame.up, airDir)
		if Vec3.magnitudeSq(projectedUp) > 1e-4 then
			liftDir = Vec3.unit(projectedUp)
		end
	end
	local liftForce = Vec3.scale(liftDir, liftMag)

	-- Drag opposes relative air velocity
	local dragMag = q * effectiveArea * cd
	if frame.payloadMass > 0 then
		dragMag += q * (frame.payloadMass * 0.14)
	end
	local dragForce = if airspeed > 0.1 then Vec3.scale(Vec3.unit(relVel), -dragMag) else Vec3.ZERO

	-- Active flap thrust & lift pulse (or active wing-flare braking backbeat when landing!)
	local thrustForce = Vec3.ZERO
	if state.flareActive then
		-- Active flare braking: Crows get extra canopy-brake authority for pinpoint tree landings!
		local flareMult = if aero.autoTreeBranchGrip then 1.45 else 1.0
		local horizVel = Vec3.horizontal(relVel)
		local horizSpd = Vec3.magnitude(horizVel)
		local brakeBack = if horizSpd > 1.0
			then Vec3.scale(
				Vec3.unit(horizVel),
				-math.min(horizSpd * 1.6 * flareMult, 48 * flareMult) * totalMass
			)
			else Vec3.ZERO
		local sinkCushion = if frame.velocity.y < -8.0
			then Vec3.new(
				0,
				math.min((-frame.velocity.y - 6.0) * 3.2 * flareMult, 56 * flareMult) * totalMass,
				0
			)
			else Vec3.ZERO
		thrustForce = Vec3.add(brakeBack, sinkCushion)
	elseif flapDownstroke then
		local strokePulse = math.sin(state.flapPhase)
		local forwardThrust =
			Vec3.scale(frame.forward, aero.flapThrust * strokePulse * state.extension)
		local verticalLift =
			Vec3.scale(frame.up, aero.flapLiftBonus * strokePulse * state.extension)
		thrustForce = Vec3.add(forwardThrust, verticalLift)
	end

	-- Gravity converts altitude (potential energy) <-> airspeed (kinetic energy)
	local gravityForce = Vec3.new(0, -totalMass * WorldConfig.GRAVITY, 0)

	local netForce = Vec3.add(Vec3.add(liftForce, dragForce), Vec3.add(thrustForce, gravityForce))
	local accel = Vec3.scale(netForce, 1 / totalMass)
	local newVelocity =
		Vec3.clampMagnitude(Vec3.add(frame.velocity, Vec3.scale(accel, safeDt)), aero.maxAirspeed)

	-- Wing loading telemetry & CoG pitch bias
	local weight = totalMass * WorldConfig.GRAVITY
	local wingLoading = if weight > 0 then math.abs(liftMag) / weight else 0
	local payloadRatio = frame.payloadMass / math.max(0.1, species.carryCapacity)
	local pitchTorqueBias = -payloadRatio * 0.25
	if stalled then
		pitchTorqueBias -= 0.75 * stallIntensity -- natural nose-drop recovery on low-speed stall
	end

	state.stalled = stalled
	state.stallIntensity = stallIntensity
	state.wingLoading = wingLoading
	state.aoaRad = aoaRad
	state.airspeed = airspeed

	return {
		netForce = netForce,
		liftForce = liftForce,
		dragForce = dragForce,
		thrustForce = thrustForce,
		gravityForce = gravityForce,
		newVelocity = newVelocity,
		stalled = stalled,
		stallIntensity = stallIntensity,
		aoaRad = aoaRad,
		airspeed = airspeed,
		wingLoading = wingLoading,
		flapDownstroke = flapDownstroke,
		pitchTorqueBias = pitchTorqueBias,
	}
end

function Aerodynamics.normalizePitchFromCamera(
	cameraPitchRad: number,
	takeoffCameraPitchRad: number,
	keyboardOffsetRad: number
): number
	-- 1:1 pitch delta from the camera view at takeoff (with a 1.5-deg comfort deadzone)
	local rawDelta = cameraPitchRad - takeoffCameraPitchRad
	local deadzone = math.rad(1.5)
	local camDelta = if math.abs(rawDelta) <= deadzone
		then 0
		elseif rawDelta > 0 then rawDelta - deadzone
		else rawDelta + deadzone

	return math.clamp(camDelta + keyboardOffsetRad, math.rad(-78), math.rad(68))
end

-- Computes target body pitch combining takeoff-normalized camera pitch, momentary keyboard input,
-- and aerodynamic AoA weathervaning so high-speed dives & pull-ups conserve energy without fake stall drag.
function Aerodynamics.computeTargetPitch(
	cameraPitchRad: number,
	takeoffCameraPitchRad: number,
	keyboardOffsetRad: number,
	isFlapping: boolean,
	tuckHeld: boolean,
	velocity: Vec3,
	aero: AeroProfile
): number
	local controlPitch = Aerodynamics.normalizePitchFromCamera(
		cameraPitchRad,
		takeoffCameraPitchRad,
		keyboardOffsetRad
	)

	-- At the exact takeoff camera angle (controlPitch == 0):
	-- flapping holds an effortless +9 deg climb; gliding settles at -1.5 deg efficient forward trim;
	-- holding tuck biases into a dive if no upward command is given.
	local baseline = if tuckHeld and controlPitch <= 0
		then math.rad(-18)
		elseif isFlapping then math.rad(9)
		else math.rad(-1.5)

	local desiredPitch = math.clamp(baseline + controlPitch, math.rad(-78), math.rad(68))

	local speed = Vec3.magnitude(velocity)
	if speed > 10.0 then
		local flightPathPitch = math.asin(math.clamp(velocity.y / speed, -1, 1))
		-- At high airspeed, aerodynamic weathervaning keeps AoA inside peak unstalled CLmax
		-- so pulling out of a fast dive curves the flight path smoothly upward and converts
		-- kinetic energy back into altitude instead of snapping broadside into stall drag!
		-- At low airspeed (< 32 st/s), the envelope widens so pulling up too steeply stalls authentically.
		local speedAlpha = math.clamp((speed - 20.0) / 26.0, 0, 1)
		local maxLeadUp = aero.stallAngleRad * (2.2 - 1.32 * speedAlpha) -- ~44 deg slow -> ~17.6 deg fast
		local maxLeadDown = aero.stallAngleRad * (2.2 - 0.90 * speedAlpha) -- ~44 deg slow -> ~26 deg fast
		desiredPitch =
			math.clamp(desiredPitch, flightPathPitch - maxLeadDown, flightPathPitch + maxLeadUp)
	end

	return math.clamp(desiredPitch, math.rad(-78), math.rad(68))
end

function Aerodynamics.computeBonkRecovery(
	velocity: Vec3,
	surfaceNormal: Vec3,
	aero: AeroProfile
): (boolean, Vec3, number)
	local impactSpeed = -Vec3.dot(velocity, Vec3.unit(surfaceNormal))
	if impactSpeed < aero.bonkSpeedThreshold then
		return false, velocity, 0
	end

	local n = Vec3.unit(surfaceNormal)
	local reflected = Vec3.sub(velocity, Vec3.scale(n, 2 * Vec3.dot(velocity, n)))
	local dampedBounce = Vec3.scale(reflected, 0.38)
	local tumbleDuration =
		math.clamp(0.45 + (impactSpeed - aero.bonkSpeedThreshold) * 0.025, 0.45, 1.8)
	return true, dampedBounce, tumbleDuration
end

return Aerodynamics
