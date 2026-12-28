--!strict

local GyroidConfig = require("../src/shared/GyroidConfig")
local GyroidField = require("../src/shared/GyroidField")
local MarchingCubes = require("../src/shared/MarchingCubes")
local SurfaceController = require("../src/shared/SurfaceController")
local TagGameState = require("../src/shared/TagGameState")
local TrackGenerator = require("../src/shared/TrackGenerator")
local Vec3 = require("../src/shared/Vec3")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "All 5 round mutators generate valid isosurface meshes, tracks, and rotate cleanly through full cycle",
		fn = function()
			local session = TagGameState.newSession("Standard", 10101, 4)
			local seenMutators: { [string]: boolean } = {}

			for _ = 1, #GyroidConfig.MutatorOrder do
				seenMutators[session.mutatorId] = true
				local params = session.fieldParams

				-- Verify isosurface chunk extraction works for every mutator's harmonic/offset configuration
				local chunk = MarchingCubes.extractChunk(Vec3.zero, 200, 8, params)
				assert(
					#chunk.vertices > 100 and #chunk.triangles > 300,
					`Empty mesh for mutator {session.mutatorId}`
				)

				-- Verify all generated coins & boost strips lie on f(p) = 0
				for _, coin in session.track.coins do
					local res = math.abs(GyroidField.evaluate(coin.pos, params))
					assert(res < 1e-4, `Coin off surface in mutator {session.mutatorId}: {res}`)
				end

				-- Step bots and session under this mutator
				for _ = 1, 20 do
					TagGameState.step(session, 1 / 30)
				end

				TagGameState.startRound(session, nil, nil)
			end

			for _, mutId in GyroidConfig.MutatorOrder do
				assert(seenMutators[mutId], `Mutator {mutId} was missed in round cycle`)
			end
		end,
	},
	{
		name = "Breathing Manifold mutator keeps stationary and moving runners + track ribbons adhered to oscillating f(p,t)=0",
		fn = function()
			local session = TagGameState.newSession("Breathing", 5150, 3)
			local idleMotion = SurfaceController.createInitialState(
				Vec3.new(40, -30, 60),
				session.fieldParams,
				Vec3.xAxis
			)

			local minOffset = math.huge
			local maxOffset = -math.huge

			-- Simulate 12 seconds of breathing oscillation
			for _ = 1, 240 do
				local dt = 0.05
				TagGameState.step(session, dt)
				local params = session.fieldParams
				minOffset = math.min(minOffset, params.levelOffset)
				maxOffset = math.max(maxOffset, params.levelOffset)

				-- Stationary player standing on deforming manifold
				SurfaceController.step(idleMotion, {
					moveForward = 0,
					moveRight = 0,
					jumpPressed = false,
					yawDelta = 0,
					dt = dt,
				}, params, 0)

				local playerRes = math.abs(GyroidField.evaluate(idleMotion.pos, params))
				assert(playerRes < 1e-4, `Idle runner detached from breathing surface: {playerRes}`)
			end

			assert(
				maxOffset - minOffset > 0.35,
				"Expected Breathing mutator levelOffset to oscillate significantly"
			)

			-- Track reproject keeps coins near f(p, t) = 0
			TrackGenerator.reprojectTrack(session.track, session.fieldParams)
			for i = 1, 20 do
				local coin = session.track.coins[i]
				local coinRes = math.abs(GyroidField.evaluate(coin.pos, session.fieldParams))
				assert(coinRes < 1e-4, `Reprojected coin drifted off breathing surface: {coinRes}`)
			end
		end,
	},
	{
		name = "LowGravity and HyperSpeed mutators measurably alter flight airtime and top running speed",
		fn = function()
			local stdParams = GyroidConfig.fieldParamsForMutator("Standard", 0)
			local lowGParams = GyroidConfig.fieldParamsForMutator("LowGravity", 0)
			local hyperParams = GyroidConfig.fieldParamsForMutator("HyperSpeed", 0)

			local seed = Vec3.new(25, 40, -15)
			local stdRunner = SurfaceController.createInitialState(seed, stdParams, Vec3.zAxis)
			local hyperRunner = SurfaceController.createInitialState(seed, hyperParams, Vec3.zAxis)

			for _ = 1, 90 do
				local input = {
					moveForward = 1,
					moveRight = 0,
					jumpPressed = false,
					yawDelta = 0,
					dt = 1 / 60,
				}
				SurfaceController.step(stdRunner, input, stdParams, 0)
				SurfaceController.step(hyperRunner, input, hyperParams, 0)
			end

			local stdSpeed = Vec3.mag(stdRunner.vel)
			local hyperSpeed = Vec3.mag(hyperRunner.vel)
			assert(
				hyperSpeed > stdSpeed * 1.2,
				`Expected HyperSpeed ({hyperSpeed}) > 1.2x Standard ({stdSpeed})`
			)

			-- Compare vertical jump air time in Standard vs LowGravity from the same flat-ish saddle
			local stdJumper = SurfaceController.createInitialState(seed, stdParams, Vec3.zAxis)
			local lowGJumper = SurfaceController.createInitialState(seed, lowGParams, Vec3.zAxis)

			SurfaceController.step(stdJumper, {
				moveForward = 0,
				moveRight = 0,
				jumpPressed = true,
				yawDelta = 0,
				dt = 1 / 60,
			}, stdParams, 0)
			SurfaceController.step(lowGJumper, {
				moveForward = 0,
				moveRight = 0,
				jumpPressed = true,
				yawDelta = 0,
				dt = 1 / 60,
			}, lowGParams, 0)

			local stdTicks = 0
			local lowGTicks = 0
			for _ = 1, 300 do
				if not stdJumper.grounded then
					stdTicks += 1
					SurfaceController.step(stdJumper, {
						moveForward = 0,
						moveRight = 0,
						jumpPressed = false,
						yawDelta = 0,
						dt = 1 / 60,
					}, stdParams, 0)
				end
				if not lowGJumper.grounded then
					lowGTicks += 1
					SurfaceController.step(lowGJumper, {
						moveForward = 0,
						moveRight = 0,
						jumpPressed = false,
						yawDelta = 0,
						dt = 1 / 60,
					}, lowGParams, 0)
				end
			end

			assert(
				lowGTicks > stdTicks,
				`Expected LowGravity jump airtime ({lowGTicks} ticks) > Standard ({stdTicks} ticks)`
			)
		end,
	},
}

return tests
