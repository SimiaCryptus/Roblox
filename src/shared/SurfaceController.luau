--!strict

local GyroidConfig = require("./GyroidConfig")
local GyroidField = require("./GyroidField")
local ParallelFrame = require("./ParallelFrame")
local Types = require("./Types")
local Vec3 = require("./Vec3")

type Vec3 = Types.Vec3
type FieldParams = Types.FieldParams
type TangentFrame = Types.TangentFrame
type ControllerInput = Types.ControllerInput
type MotionState = Types.MotionState

local SurfaceController = {}

function SurfaceController.createInitialState(
	seedPos: Vec3,
	params: FieldParams,
	forwardHint: Vec3?
): MotionState
	local surfacePos, upNormal = GyroidField.projectToSurface(seedPos, params, Vec3.yAxis, 7)
	local frame = ParallelFrame.fromUpAndHint(upNormal, forwardHint or Vec3.zAxis)
	return {
		pos = surfacePos,
		vel = Vec3.zero,
		frame = frame,
		grounded = true,
		boostTimer = 0,
		boostSpeedFloor = 0,
		speedCapBonus = 0,
		airTime = 0,
		wrapOffset = Vec3.zero,
	}
end

function SurfaceController.applyBoost(
	state: MotionState,
	boostDirection: Vec3?,
	targetSpeed: number,
	duration: number
)
	local dirHint = boostDirection
	if dirHint == nil or Vec3.magSq(dirHint) < 1e-6 then
		local vTan = Vec3.projectOnPlane(state.vel, state.frame.up)
		dirHint = if Vec3.magSq(vTan) > 1 then vTan else state.frame.forward
	end
	local tangentDir =
		Vec3.safeUnit(Vec3.projectOnPlane(dirHint :: Vec3, state.frame.up), state.frame.forward)
	local curTanSpeed = Vec3.mag(Vec3.projectOnPlane(state.vel, state.frame.up))
	local launchSpeed = math.max(curTanSpeed, targetSpeed)
	local normalComp = Vec3.dot(state.vel, state.frame.up)

	state.vel = Vec3.addScaled(Vec3.scale(tangentDir, launchSpeed), state.frame.up, normalComp)
	state.boostTimer = math.max(state.boostTimer, duration)
	state.boostSpeedFloor = math.max(state.boostSpeedFloor, targetSpeed)
end

local function stepSingle(
	state: MotionState,
	moveForward: number,
	moveRight: number,
	jumpPressed: boolean,
	yawDelta: number,
	dt: number,
	params: FieldParams,
	roleSpeedBonus: number
)
	if dt <= 0 then
		return
	end

	local frame = ParallelFrame.applyYaw(state.frame, yawDelta)
	local speedScale = params.speedScale

	if state.boostTimer > 0 then
		state.boostTimer = math.max(0, state.boostTimer - dt)
		if state.boostTimer == 0 then
			state.boostSpeedFloor = 0
		end
	end

	local naturalCap = (GyroidConfig.CruiseSpeed + state.speedCapBonus + roleSpeedBonus)
		* speedScale
	local activeCap = naturalCap
	if state.boostTimer > 0 then
		activeCap = math.max(activeCap, state.boostSpeedFloor * speedScale)
	end
	local absoluteMaxSpeed = GyroidConfig.BoostPadSpeed * speedScale * 1.25

	-- Clamp input vector onto unit disk
	local inFwd = moveForward
	local inRight = moveRight
	local inMag = math.sqrt(inFwd * inFwd + inRight * inRight)
	if inMag > 1 then
		inFwd /= inMag
		inRight /= inMag
		inMag = 1
	end

	if state.grounded then
		if jumpPressed then
			local vTan = Vec3.projectOnPlane(state.vel, frame.up)
			local jumpSpeed = GyroidConfig.JumpImpulse * math.sqrt(speedScale)
			local launchVel = Vec3.addScaled(vTan, frame.up, jumpSpeed)
			local unwrapped = Vec3.addScaled(state.pos, launchVel, math.max(dt, 0.016))
			local wrapped = GyroidField.wrapPoint(unwrapped, params.torusSize)

			state.wrapOffset = Vec3.add(state.wrapOffset, Vec3.sub(wrapped, unwrapped))
			state.pos = wrapped
			state.vel = launchVel
			state.frame = frame
			state.grounded = false
			state.airTime = dt
			return
		end

		local vTan = Vec3.projectOnPlane(state.vel, frame.up)
		local curSpeed = Vec3.mag(vTan)

		if inMag > 1e-3 then
			local wishDir = Vec3.safeUnit(
				Vec3.add(Vec3.scale(frame.forward, inFwd), Vec3.scale(frame.right, inRight)),
				frame.forward
			)
			local targetSpeed = activeCap * inMag

			if curSpeed < 1e-3 then
				local newSpeed = math.min(targetSpeed, GyroidConfig.GroundAccel * speedScale * dt)
				vTan = Vec3.scale(wishDir, newSpeed)
			else
				local curDir = Vec3.scale(vTan, 1 / curSpeed)
				local alignment = Vec3.dot(curDir, wishDir)

				-- High nimble turn rate at cruise speed; sweeping skatepark carving arc at overdrive speed
				local speedRatio = math.clamp(
					curSpeed / math.max(1, GyroidConfig.BoostPadSpeed * speedScale),
					0,
					1
				)
				local turnRate = 11.5 - 5.2 * speedRatio
				local steeredDir = Vec3.slerpUnit(curDir, wishDir, math.clamp(turnRate * dt, 0, 1))

				local nextSpeed = curSpeed
				if alignment < -0.25 then
					-- Hard braking / reverse pivot
					nextSpeed = math.max(0, curSpeed - GyroidConfig.GroundBrake * speedScale * dt)
				elseif curSpeed < targetSpeed then
					nextSpeed =
						math.min(targetSpeed, curSpeed + GyroidConfig.GroundAccel * speedScale * dt)
				else
					-- Preserve boost overdrive with gentle decay rather than hard clamping
					nextSpeed =
						math.max(targetSpeed, curSpeed - GyroidConfig.OverdriveDecayRate * dt)
				end
				vTan = Vec3.scale(steeredDir, math.min(nextSpeed, absoluteMaxSpeed))
			end
		elseif state.boostTimer > 0 then
			local boostDir = if curSpeed > 1 then Vec3.scale(vTan, 1 / curSpeed) else frame.forward
			local targetBoost = state.boostSpeedFloor * speedScale
			local nextSpeed = math.max(curSpeed, targetBoost)
			vTan = Vec3.scale(boostDir, math.min(nextSpeed, absoluteMaxSpeed))
		else
			local nextSpeed = math.max(0, curSpeed - GyroidConfig.GroundCoastDrag * dt)
			vTan = if curSpeed > 1e-4 then Vec3.scale(vTan, nextSpeed / curSpeed) else Vec3.zero
		end

		local oldUp = frame.up
		local steppedUnwrapped = Vec3.addScaled(state.pos, vTan, dt)
		local projectedWrapped, newUp =
			GyroidField.projectToSurface(steppedUnwrapped, params, oldUp, 4)
		local projectedNear =
			GyroidField.unwrapNear(projectedWrapped, steppedUnwrapped, params.torusSize)

		state.wrapOffset = Vec3.add(state.wrapOffset, Vec3.sub(projectedWrapped, projectedNear))
		state.pos = projectedWrapped
		state.frame = ParallelFrame.transport(frame, newUp)
		-- Parallel-transport tangent velocity across surface curvature so loops preserve 100% kinetic energy
		local transportedVel = Vec3.rotateBetweenUnitVectors(oldUp, newUp, vTan)
		state.vel = Vec3.projectOnPlane(transportedVel, newUp)
		state.airTime = 0
	else
		-- Airborne trajectory under continuous field-directed gravity: g(p) = -g0 * normal(p)
		local fieldUp = GyroidField.normal(state.pos, params, frame.up)
		local gravityAcc = Vec3.scale(fieldUp, -params.gravity)

		local airSteer = Vec3.zero
		if inMag > 1e-3 then
			local wish =
				Vec3.add(Vec3.scale(frame.forward, inFwd), Vec3.scale(frame.right, inRight))
			local wishTan = Vec3.projectOnPlane(wish, fieldUp)
			airSteer = Vec3.scale(
				Vec3.safeUnit(wishTan, frame.forward),
				GyroidConfig.AirSteerAccel * inMag
			)
		end

		local nextVel = Vec3.addScaled(state.vel, Vec3.add(gravityAcc, airSteer), dt)
		nextVel = Vec3.clampMag(nextVel, absoluteMaxSpeed * 1.1)

		local airAlignAlpha = 1 - math.exp(-5.5 * dt)
		local blendedUp = Vec3.slerpUnit(frame.up, fieldUp, airAlignAlpha)
		local airFrame = ParallelFrame.transport(frame, blendedUp)

		local prevPos = state.pos
		local fPrev = GyroidField.evaluate(prevPos, params)
		local unwrappedNext = Vec3.addScaled(prevPos, nextVel, dt)
		local fNext = GyroidField.evaluate(unwrappedNext, params)
		local nextAirTime = state.airTime + dt

		if (nextAirTime >= GyroidConfig.JumpCooldownAirTime and fNext <= 0) or fNext < -0.35 then
			-- Crossed back onto the f(p) = 0 surface (possibly on an entirely new branch of the gyroid!)
			local denom = fPrev - fNext
			local tHit = if math.abs(denom) > 1e-6 then math.clamp(fPrev / denom, 0, 1) else 0
			local hitEstimate = Vec3.lerp(prevPos, unwrappedNext, tHit)
			local landWrapped, landUp =
				GyroidField.projectToSurface(hitEstimate, params, fieldUp, 5)
			local landNear = GyroidField.unwrapNear(landWrapped, unwrappedNext, params.torusSize)

			local landFrame = ParallelFrame.transport(airFrame, landUp)
			local landTanVel = Vec3.projectOnPlane(nextVel, landUp)
			local landSpeed = Vec3.mag(landTanVel)

			-- Reward smooth, shallow-angle skatepark landings with a clean flow pump
			local impactSpeed = Vec3.mag(nextVel)
			if impactSpeed > 25 and landSpeed > 15 then
				local steepness = math.abs(Vec3.dot(Vec3.scale(nextVel, 1 / impactSpeed), landUp))
				if steepness < 0.62 then
					local pumpSpeed = math.min(absoluteMaxSpeed, landSpeed + 6 * speedScale)
					landTanVel = Vec3.scale(landTanVel, pumpSpeed / landSpeed)
				end
			end

			state.wrapOffset = Vec3.add(state.wrapOffset, Vec3.sub(landWrapped, landNear))
			state.pos = landWrapped
			state.vel = landTanVel
			state.frame = landFrame
			state.grounded = true
			state.airTime = 0
		else
			local wrappedNext = GyroidField.wrapPoint(unwrappedNext, params.torusSize)
			state.wrapOffset = Vec3.add(state.wrapOffset, Vec3.sub(wrappedNext, unwrappedNext))
			state.pos = wrappedNext
			state.vel = nextVel
			state.frame = airFrame
			state.airTime = nextAirTime
		end
	end
end

function SurfaceController.step(
	state: MotionState,
	input: ControllerInput,
	params: FieldParams,
	roleSpeedBonus: number?
): MotionState
	state.wrapOffset = Vec3.zero
	local bonus = roleSpeedBonus or 0
	local totalDt = math.clamp(input.dt, 0, 0.25)
	if totalDt <= 0 then
		return state
	end

	local steps = math.max(1, math.ceil(totalDt / GyroidConfig.MaxStepDt))
	local subDt = totalDt / steps
	local subYaw = input.yawDelta / steps
	local jumpPending = input.jumpPressed

	for _ = 1, steps do
		stepSingle(
			state,
			input.moveForward,
			input.moveRight,
			jumpPending,
			subYaw,
			subDt,
			params,
			bonus
		)
		jumpPending = false
	end

	return state
end

return SurfaceController
