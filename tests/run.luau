--!strict

local process = require("@lune/process")

local CourseData = require("../src/shared/CourseData")
local GravityField = require("../src/shared/GravityField")
local MovingPlatform = require("../src/shared/MovingPlatform")
local RunState = require("../src/shared/RunState")
local Trampoline = require("../src/shared/Trampoline")
local Vec3 = require("../src/shared/Vec3")

type TestCase = {
	name: string,
	fn: () -> (),
}

local function assertNear(actual: number, expected: number, tol: number, label: string)
	local diff = math.abs(actual - expected)
	assert(diff <= tol, `{label}: expected {expected} (+/- {tol}), got {actual} (diff={diff})`)
end

local tests: { TestCase } = {
	{
		name = "Vec3 algebra, Rodrigues rotation, and antipodal slerpDirection stay finite and unit-length",
		fn = function()
			local a = Vec3.new(3, 4, 0)
			assertNear(Vec3.magnitude(a), 5, 1e-6, "magnitude")

			local rotated = Vec3.rotateAroundAxis(Vec3.RIGHT, Vec3.UP, math.pi * 0.5)
			assertNear(rotated.x, 0, 1e-6, "rot.x")
			assertNear(rotated.y, 0, 1e-6, "rot.y")
			assertNear(rotated.z, -1, 1e-6, "rot.z")

			-- 180-degree antipodal slerp must smoothly step without NaN
			local mid = Vec3.slerpDirection(Vec3.UP, Vec3.DOWN, math.pi * 0.5)
			assert(Vec3.isFinite(mid), "antipodal slerp must be finite")
			assertNear(Vec3.magnitude(mid), 1, 1e-5, "antipodal slerp unit length")
			assertNear(mid.y, 0, 1e-4, "antipodal halfway y")
		end,
	},
	{
		name = "CourseData.validate passes with 9 sequential checkpoints and valid references",
		fn = function()
			local res = CourseData.validate()
			assert(res.ok, "CourseData validation failed: " .. table.concat(res.errors, "; "))
			assert(
				#CourseData.CHECKPOINTS == 9,
				`Expected 9 checkpoints, got {#CourseData.CHECKPOINTS}`
			)
			assert(#CourseData.GRAVITY_ZONES >= 8, "Expected at least 8 nonlinear gravity zones")
			assert(#CourseData.MOVING_PLATFORMS >= 16, "Expected moving platforms across stages")
			assert(#CourseData.TRAMPOLINES >= 18, "Expected trampolines across stages")
		end,
	},
	{
		name = "GravityField tidal_pulse breathes nonlinearly between featherlight (<0.35G) and crush (>1.75G)",
		fn = function()
			local samplePos = Vec3.new(0, 20, 100)
			local minG = math.huge
			local maxG = 0
			for i = 0, 40 do
				local t = i * 0.08
				local s =
					GravityField.evaluate(CourseData.GRAVITY_ZONES, samplePos, Vec3.ZERO, t, 1)
				assert(
					s.activeZoneId == "zone_1_tidal",
					`Expected zone_1_tidal, got {s.activeZoneId}`
				)
				minG = math.min(minG, s.gMultiple)
				maxG = math.max(maxG, s.gMultiple)
			end
			assert(minG < 0.35, `Expected low-G trough < 0.35G, got {minG}`)
			assert(maxG > 1.75, `Expected high-G crest > 1.75G, got {maxG}`)
		end,
	},
	{
		name = "GravityField radial_core supports 360-degree spherical walking and inverse-power decay",
		fn = function()
			local center = Vec3.new(0, 36, 242)
			-- Top pole: upDirection should be +Y
			local top = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(center.x, center.y + 22, center.z),
				Vec3.ZERO,
				0,
				1
			)
			assert(top.upDirection.y > 0.98, `Expected top upDirection +Y, got {top.upDirection.y}`)

			-- Bottom south underbelly: upDirection should point DOWN (-Y) so player walks upside down!
			local bottom = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(center.x, center.y - 22, center.z),
				Vec3.ZERO,
				0,
				1
			)
			assert(
				bottom.upDirection.y < -0.98,
				`Expected bottom upDirection -Y, got {bottom.upDirection.y}`
			)

			-- Side flank (+X): upDirection should point +X
			local side = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(center.x + 22, center.y, center.z),
				Vec3.ZERO,
				0,
				1
			)
			assert(
				side.upDirection.x > 0.98,
				`Expected side upDirection +X, got {side.upDirection.x}`
			)

			-- Inverse-power magnitude decay with distance
			local outer = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(center.x, center.y + 38, center.z),
				Vec3.ZERO,
				0,
				1
			)
			assert(
				outer.gMultiple < top.gMultiple * 0.55,
				`Expected inverse-power decay: surface={top.gMultiple}, outer={outer.gMultiple}`
			)
		end,
	},
	{
		name = "GravityField helical_corkscrew twists upDirection through walls and upside-down ceiling",
		fn = function()
			local startSample = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(0, 46, 401),
				Vec3.ZERO,
				0,
				1
			)
			local rightWallSample = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(16, 62, 431),
				Vec3.ZERO,
				0,
				1
			)
			local ceilingSample = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(0, 78, 462),
				Vec3.ZERO,
				0,
				1
			)
			local leftWallSample = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(-16, 62, 493),
				Vec3.ZERO,
				0,
				1
			)

			assert(startSample.upDirection.y > 0.85, "Start of helix should be floor-up (+Y)")
			assert(
				rightWallSample.upDirection.x < -0.75,
				"Quarter helix should stand on +X wall (up = -X)"
			)
			assert(
				ceilingSample.upDirection.y < -0.85,
				"Half helix should walk upside-down on ceiling (up = -Y)"
			)
			assert(
				leftWallSample.upDirection.x > 0.75,
				"Three-quarter helix should stand on -X wall (up = +X)"
			)
		end,
	},
	{
		name = "GravityField magnetic_dipole curves 3D field lines from North repulsor into South attractor",
		fn = function()
			local nearNorth = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(-24, 84, 824),
				Vec3.ZERO,
				0,
				1
			)
			local nearSouth = GravityField.evaluate(
				CourseData.GRAVITY_ZONES,
				Vec3.new(24, 84, 892),
				Vec3.ZERO,
				0,
				1
			)
			-- Above North repulsor, field pushes upward/outward; above South attractor, field pulls strongly down into South
			assert(
				nearNorth.acceleration.y > nearSouth.acceleration.y + 120,
				`Expected dipole asymmetry between poles: north.ay={nearNorth.acceleration.y}, south.ay={nearSouth.acceleration.y}`
			)
		end,
	},
	{
		name = "GravityField lorentz_velocity depends nonlinearly on player velocity (v x B + speed^2 lift)",
		fn = function()
			local pos = Vec3.new(0, 70, 1046)
			local atRest = GravityField.evaluate(CourseData.GRAVITY_ZONES, pos, Vec3.ZERO, 0, 1)
			local highSpeed =
				GravityField.evaluate(CourseData.GRAVITY_ZONES, pos, Vec3.new(0, 15, 75), 0, 1)
			-- At rest, heavy downward pull; at high speed, downward pull lifts dramatically AND lateral Lorentz force appears!
			assert(atRest.gMultiple > 1.25, `Expected heavy rest G > 1.25, got {atRest.gMultiple}`)
			assert(
				highSpeed.acceleration.y > atRest.acceleration.y + 140,
				"Expected speed^2 anti-gravity lift at high velocity"
			)
			assert(
				math.abs(highSpeed.acceleration.x) > 25,
				`Expected lateral Lorentz v x B deflection, got gx={highSpeed.acceleration.x}`
			)
		end,
	},
	{
		name = "GravityField standing_wave inverts vertical gravity between downward crush and upward swell",
		fn = function()
			local pos = Vec3.new(0, 88, 1230)
			local minAy = math.huge
			local maxAy = -math.huge
			for i = 0, 50 do
				local s =
					GravityField.evaluate(CourseData.GRAVITY_ZONES, pos, Vec3.ZERO, i * 0.1, 1)
				minAy = math.min(minAy, s.acceleration.y)
				maxAy = math.max(maxAy, s.acceleration.y)
			end
			assert(minAy < -260, `Expected downward wave crush < -260, got {minAy}`)
			assert(maxAy > 100, `Expected upward anti-gravity wave crest > +100, got {maxAy}`)
		end,
	},
	{
		name = "GravityField personal polarity -1 cleanly inverts acceleration and upDirection",
		fn = function()
			local pos = Vec3.new(0, 72, 668)
			local normal = GravityField.evaluate(CourseData.GRAVITY_ZONES, pos, Vec3.ZERO, 1.0, 1)
			local inverted =
				GravityField.evaluate(CourseData.GRAVITY_ZONES, pos, Vec3.ZERO, 1.0, -1)
			assertNear(
				Vec3.dot(normal.upDirection, inverted.upDirection),
				-1,
				1e-5,
				"inverted upDirection"
			)
			assertNear(normal.magnitude, inverted.magnitude, 1e-5, "inverted magnitude preserved")
		end,
	},
	{
		name = "MovingPlatform analytical velocities match central finite-difference derivatives across all motion kinds",
		fn = function()
			local dt = 1e-4
			local t = 2.35
			for _, spec in CourseData.MOVING_PLATFORMS do
				local poseBefore = MovingPlatform.evaluate(spec, t - dt)
				local poseMid = MovingPlatform.evaluate(spec, t)
				local poseAfter = MovingPlatform.evaluate(spec, t + dt)

				local numVel =
					Vec3.scale(Vec3.sub(poseAfter.position, poseBefore.position), 1 / (2 * dt))
				assertNear(poseMid.linearVelocity.x, numVel.x, 1e-2, `{spec.id} vx`)
				assertNear(poseMid.linearVelocity.y, numVel.y, 1e-2, `{spec.id} vy`)
				assertNear(poseMid.linearVelocity.z, numVel.z, 1e-2, `{spec.id} vz`)
				assertNear(Vec3.magnitude(poseMid.upVector), 1, 1e-5, `{spec.id} unit up`)
				assertNear(Vec3.magnitude(poseMid.rightVector), 1, 1e-5, `{spec.id} unit right`)
			end
		end,
	},
	{
		name = "Trampoline nonlinear restitution, cooldown, phase_flip, and resonance_chain combos work accurately",
		fn = function()
			local elasticSpec = CourseData.TRAMPOLINES[1] -- tr_1a elastic_boost
			local gentleDrop = Trampoline.evaluateBounce(elasticSpec, {
				incomingVelocity = Vec3.new(0, -10, 0),
				platformVelocity = Vec3.ZERO,
				currentPolarity = 1,
				currentComboCount = 0,
				lastBounceTimeSec = -10,
				lastTrampolineId = nil,
				nowSec = 5.0,
			})
			local highDrop = Trampoline.evaluateBounce(elasticSpec, {
				incomingVelocity = Vec3.new(0, -85, 0),
				platformVelocity = Vec3.ZERO,
				currentPolarity = 1,
				currentComboCount = 0,
				lastBounceTimeSec = -10,
				lastTrampolineId = nil,
				nowSec = 5.0,
			})
			assert(gentleDrop.triggered and highDrop.triggered, "Elastic bounces should trigger")
			assert(
				highDrop.launchSpeedAlongNormal > gentleDrop.launchSpeedAlongNormal + 35,
				"High drop must amplify launch nonlinearly"
			)

			-- Cooldown blocks immediate re-trigger on same pad
			local blocked = Trampoline.evaluateBounce(elasticSpec, {
				incomingVelocity = Vec3.new(0, -20, 0),
				platformVelocity = Vec3.ZERO,
				currentPolarity = 1,
				currentComboCount = 1,
				lastBounceTimeSec = 5.0,
				lastTrampolineId = elasticSpec.id,
				nowSec = 5.05,
			})
			assert(not blocked.triggered, "Same-pad cooldown must suppress duplicate bounce")

			-- Phase-flip trampoline toggles personal gravity polarity
			local phaseSpec: Trampoline.TrampolineSpec? = nil
			local resSpec: Trampoline.TrampolineSpec? = nil
			for _, tr in CourseData.TRAMPOLINES do
				if tr.kind == "phase_flip" and not phaseSpec then
					phaseSpec = tr
				elseif tr.kind == "resonance_chain" and not resSpec then
					resSpec = tr
				end
			end
			assert(
				phaseSpec ~= nil and resSpec ~= nil,
				"Course must include phase_flip and resonance_chain pads"
			)

			if phaseSpec then
				local flip1 = Trampoline.evaluateBounce(phaseSpec, {
					incomingVelocity = Vec3.new(0, -30, 0),
					platformVelocity = Vec3.ZERO,
					currentPolarity = 1,
					currentComboCount = 0,
					lastBounceTimeSec = 0,
					lastTrampolineId = nil,
					nowSec = 10.0,
				})
				assert(flip1.newPolarity == -1, "First phase_flip must invert polarity to -1")
				assert(
					flip1.phaseInvertedUntilSec ~= nil,
					"Inverted phase must set expiration time"
				)

				local flip2 = Trampoline.evaluateBounce(phaseSpec, {
					incomingVelocity = Vec3.new(0, 30, 0),
					platformVelocity = Vec3.ZERO,
					currentPolarity = -1,
					currentComboCount = 1,
					lastBounceTimeSec = 10.0,
					lastTrampolineId = phaseSpec.id,
					nowSec = 12.0,
				})
				assert(flip2.newPolarity == 1, "Second phase_flip must restore polarity to +1")
			end

			-- Resonance chain builds combo up to 4x (~1.90x multiplier)
			if resSpec then
				local combo = 0
				local lastT = -10
				local prevLaunch = 0
				for step = 1, 4 do
					local now = step * 1.5
					local r = Trampoline.evaluateBounce(resSpec, {
						incomingVelocity = Vec3.new(0, -25, 0),
						platformVelocity = Vec3.ZERO,
						currentPolarity = 1,
						currentComboCount = combo,
						lastBounceTimeSec = lastT,
						lastTrampolineId = nil,
						nowSec = now,
					})
					assert(r.newComboCount == step, `Expected combo {step}, got {r.newComboCount}`)
					assert(
						r.launchSpeedAlongNormal > prevLaunch,
						"Resonance chain must escalate launch speed"
					)
					combo = r.newComboCount
					lastT = now
					prevLaunch = r.launchSpeedAlongNormal
				end
			end
		end,
	},
	{
		name = "RunState enforces sequential stages, stabilizes polarity, and distinguishes practice warps from speedruns",
		fn = function()
			local st = RunState.new(9, 100.0)
			st.polarity = -1

			-- Cannot skip directly from Stage 1 to Stage 4 without unlocking
			local advSkip, finSkip = RunState.reachCheckpoint(st, 4, 105.0)
			assert(
				not advSkip and not finSkip and st.currentStage == 1,
				"Should reject unreached stage skip"
			)
			assert(st.polarity == 1, "Checkpoint touch should stabilize polarity")

			-- Legitimate progression 1 -> 9 records bestTimeSec
			for stage = 2, 9 do
				local adv, fin = RunState.reachCheckpoint(st, stage, 100.0 + stage * 5)
				assert(adv, `Expected advance at stage {stage}`)
				if stage == 9 then
					assert(fin, "Reaching final checkpoint must mark completion")
				end
			end
			assert(
				st.bestTimeSec ~= nil and math.abs((st.bestTimeSec :: number) - 45.0) < 1e-5,
				"Best time recorded"
			)

			-- Practice warp marks usedPracticeSkip, and warping to Stage 1 starts a clean run
			RunState.practiceWarpToStage(st, 1, 200.0)
			assert(
				st.currentStage == 1 and not st.usedPracticeSkip and st.completedTimeSec == nil,
				"Clean reset"
			)
			RunState.practiceWarpToStage(st, 6, 202.0)
			assert(
				st.usedPracticeSkip and st.currentStage == 6,
				"Forward warp must flag practice mode"
			)
		end,
	},
}

local passed = 0
local failed = 0

for _, test in tests do
	local ok, err = pcall(test.fn)
	if ok then
		passed += 1
		print(`[PASS] {test.name}`)
	else
		failed += 1
		print(`[FAIL] {test.name}: {err}`)
	end
end

print(`\nResults: {passed} passed, {failed} failed`)

if failed > 0 then
	process.exit(1)
end
