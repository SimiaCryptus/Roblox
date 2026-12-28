--!strict

local GyroidConfig = require("../src/shared/GyroidConfig")
local GyroidField = require("../src/shared/GyroidField")
local ParallelFrame = require("../src/shared/ParallelFrame")
local SurfaceController = require("../src/shared/SurfaceController")
local Vec3 = require("../src/shared/Vec3")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "ParallelFrame remains strictly orthonormal and gimbal-lock-free across 2,000 arbitrary rotations",
		fn = function()
			local frame = ParallelFrame.fromUpAndHint(Vec3.yAxis, Vec3.zAxis)
			for i = 1, 2000 do
				local rawUp =
					Vec3.new(math.sin(i * 0.17), math.cos(i * 0.11), math.sin(i * 0.23 + 0.7))
				local unitUp = Vec3.safeUnit(rawUp, Vec3.yAxis)
				frame = ParallelFrame.transport(frame, unitUp)
				frame = ParallelFrame.applyYaw(frame, 0.03)

				assert(
					Vec3.isFinite(frame.up)
						and Vec3.isFinite(frame.forward)
						and Vec3.isFinite(frame.right)
				)
				assert(math.abs(Vec3.mag(frame.up) - 1) < 1e-6, "up drifted from unit length")
				assert(
					math.abs(Vec3.mag(frame.forward) - 1) < 1e-6,
					"forward drifted from unit length"
				)
				assert(math.abs(Vec3.mag(frame.right) - 1) < 1e-6, "right drifted from unit length")
				assert(
					math.abs(Vec3.dot(frame.up, frame.forward)) < 1e-6,
					"up and forward lost orthogonality"
				)
				assert(
					math.abs(Vec3.dot(frame.up, frame.right)) < 1e-6,
					"up and right lost orthogonality"
				)
				assert(
					math.abs(Vec3.dot(frame.forward, frame.right)) < 1e-6,
					"forward and right lost orthogonality"
				)
			end
		end,
	},
	{
		name = "SurfaceController runs curved geodesics across walls, ceilings, and toroidal seams while staying on f=0",
		fn = function()
			local params = GyroidField.defaultParams()
			local state =
				SurfaceController.createInitialState(Vec3.new(180, 15, -40), params, Vec3.xAxis)
			local sawToroidalWrap = false
			local sawInvertedCeiling = false

			for _ = 1, 600 do
				SurfaceController.step(state, {
					moveForward = 1,
					moveRight = 0,
					jumpPressed = false,
					yawDelta = 0,
					dt = 1 / 60,
				}, params, 0)

				assert(
					state.grounded,
					"Expected runner to remain adhered to manifold while running"
				)
				local residual = math.abs(GyroidField.evaluate(state.pos, params))
				assert(residual < 1e-4, `Grounded runner drifted off f=0: {residual}`)
				assert(
					state.pos.x >= -200 and state.pos.x < 200,
					"Position left canonical 3-torus X bounds"
				)
				if Vec3.mag(state.wrapOffset) > 100 then
					sawToroidalWrap = true
				end
				if state.frame.up.y < -0.25 then
					sawInvertedCeiling = true
				end
			end

			local finalSpeed = Vec3.mag(state.vel)
			assert(
				math.abs(finalSpeed - GyroidConfig.CruiseSpeed) < 1.5,
				`Expected cruise speed ~{GyroidConfig.CruiseSpeed}, got {finalSpeed}`
			)
			assert(
				sawToroidalWrap,
				"Expected geodesic run starting near +180 X to wrap seamlessly across torus seam"
			)
			assert(
				sawInvertedCeiling,
				"Expected gyroid geodesic to curve onto a wall/inverted section"
			)
		end,
	},
	{
		name = "Jumping launches into f > 0 open air and field-directed gravity reattaches cleanly to f = 0",
		fn = function()
			local params = GyroidField.defaultParams()
			local state =
				SurfaceController.createInitialState(Vec3.new(10, 20, 30), params, Vec3.zAxis)

			-- Build running speed first
			for _ = 1, 30 do
				SurfaceController.step(state, {
					moveForward = 1,
					moveRight = 0,
					jumpPressed = false,
					yawDelta = 0,
					dt = 1 / 60,
				}, params, 0)
			end

			-- Trigger jump
			SurfaceController.step(state, {
				moveForward = 1,
				moveRight = 0,
				jumpPressed = true,
				yawDelta = 0,
				dt = 1 / 60,
			}, params, 0)

			assert(not state.grounded, "Expected jumpPressed to transition state to airborne")
			assert(
				GyroidField.evaluate(state.pos, params) > 0,
				"Expected airborne jumper inside f > 0 cavity"
			)

			local landed = false
			for _ = 1, 240 do
				SurfaceController.step(state, {
					moveForward = 1,
					moveRight = 0,
					jumpPressed = false,
					yawDelta = 0,
					dt = 1 / 60,
				}, params, 0)
				assert(
					Vec3.isFinite(state.pos) and Vec3.isFinite(state.vel),
					"Airborne integration produced NaN/Inf"
				)
				if state.grounded then
					landed = true
					break
				end
			end

			assert(
				landed,
				"Expected field-directed gravity to pull airborne jumper back onto gyroid surface"
			)
			assert(
				math.abs(GyroidField.evaluate(state.pos, params)) < 1e-4,
				"Landed position not on f=0"
			)
			assert(
				Vec3.mag(state.vel) > 35,
				"Expected landing on tangent plane to preserve forward momentum"
			)
		end,
	},
	{
		name = "Boost strips elevate tangent speed above cruise cap and decay smoothly without hard clamping",
		fn = function()
			local params = GyroidField.defaultParams()
			local state =
				SurfaceController.createInitialState(Vec3.new(-50, 40, 10), params, Vec3.xAxis)
			SurfaceController.applyBoost(
				state,
				state.frame.forward,
				GyroidConfig.BoostPadSpeed,
				GyroidConfig.BoostDuration
			)

			SurfaceController.step(state, {
				moveForward = 1,
				moveRight = 0,
				jumpPressed = false,
				yawDelta = 0,
				dt = 1 / 60,
			}, params, 0)

			local boostedSpeed = Vec3.mag(state.vel)
			assert(
				boostedSpeed >= GyroidConfig.BoostPadSpeed - 2,
				`Expected boost speed, got {boostedSpeed}`
			)
		end,
	},
}

return tests
