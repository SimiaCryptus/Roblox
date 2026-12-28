--!strict

local GyroidConfig = require("../src/shared/GyroidConfig")
local GyroidField = require("../src/shared/GyroidField")
local MomentumRules = require("../src/shared/MomentumRules")
local SurfaceController = require("../src/shared/SurfaceController")
local TrackGenerator = require("../src/shared/TrackGenerator")
local Types = require("../src/shared/Types")
local Vec3 = require("../src/shared/Vec3")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local function makeDummyParticipant(
	pos: Types.Vec3,
	role: Types.Role,
	params: Types.FieldParams
): Types.ParticipantState
	return {
		id = "p1",
		displayName = "Tester",
		isBot = false,
		role = role,
		score = 0,
		streakCount = 0,
		multiplier = 1.0,
		streakTimer = 0,
		jackpot = 0,
		tagImmunityTimer = 0,
		boostPadCooldown = 0,
		motion = SurfaceController.createInitialState(pos, params, Vec3.zAxis),
		botSeed = 1,
		botJumpCooldown = 0,
	}
end

local tests: { TestCase } = {
	{
		name = "TrackGenerator deterministically places coins, tangent boost strips, and spawns on f(p) = 0",
		fn = function()
			local params = GyroidField.defaultParams()
			local trackA = TrackGenerator.generateTrack(params, 20261227)
			local trackB = TrackGenerator.generateTrack(params, 20261227)

			local expectedCoins = GyroidConfig.CoinRibbonCount * GyroidConfig.CoinsPerRibbon
			assert(
				#trackA.coins == expectedCoins,
				`Expected {expectedCoins} coins, got {#trackA.coins}`
			)
			assert(#trackA.boostPads > 0, "Expected boost pads to be generated")
			assert(#trackA.spawns == 12, `Expected 12 spawn anchors, got {#trackA.spawns}`)

			-- Deterministic parity between client and server
			for i = 1, #trackA.coins do
				assert(
					Vec3.approxEq(trackA.coins[i].pos, trackB.coins[i].pos, 1e-9),
					"Coin generation not deterministic"
				)
				local residual = math.abs(GyroidField.evaluate(trackA.coins[i].pos, params))
				assert(residual < 1e-4, `Coin {i} off f=0 surface: {residual}`)
			end

			for i, pad in trackA.boostPads do
				assert(
					Vec3.approxEq(pad.pos, trackB.boostPads[i].pos, 1e-9),
					"Boost pad generation not deterministic"
				)
				local residual = math.abs(GyroidField.evaluate(pad.pos, params))
				assert(residual < 1e-4, `Boost pad {i} off f=0 surface: {residual}`)
				assert(
					math.abs(Vec3.dot(pad.up, pad.forward)) < 1e-6,
					"Boost pad forward vector is not tangent"
				)
			end
		end,
	},
	{
		name = "Consecutive coin pickups escalate multiplier up to 3.0x, boost speed cap, and decay on timeout",
		fn = function()
			local params = GyroidField.defaultParams()
			local track = TrackGenerator.generateTrack(params, 99)
			local runner = makeDummyParticipant(track.coins[1].pos, "Runner", params)

			-- Sweep along the first ribbon collecting all 10 coins
			for i = 1, 10 do
				local coin = track.coins[i]
				runner.motion.pos = coin.pos
				runner.motion.frame.up = coin.up
				local picked =
					MomentumRules.collectNearbyCoins(runner, track.coins, params.torusSize)
				assert(#picked >= 1, `Expected coin {i} pickup`)
			end

			assert(runner.streakCount >= 10, "Expected streak >= 10")
			assert(
				runner.multiplier >= 2.0,
				`Expected >= 2.0x multiplier at 10 coins, got {runner.multiplier}`
			)
			assert(runner.motion.speedCapBonus > 10, "Expected streak speed cap bonus")
			assert(
				runner.score > 100 and runner.jackpot > 50,
				"Expected score and stealable jackpot accumulation"
			)

			-- Let streak expire while stationary (accelerated low-speed decay)
			MomentumRules.stepParticipantTimers(runner, GyroidConfig.StreakTimeoutSeconds)
			assert(
				runner.streakCount == 0 and runner.multiplier == 1.0,
				"Expected streak reset on timeout"
			)
			assert(
				runner.jackpot == 0,
				"Expected unbanked volatile jackpot reset when streak drops"
			)
			assert(runner.score > 100, "Permanent coin score must persist after streak timeout")

			-- Coins respawn after cooldown
			MomentumRules.stepCoinRespawns(track.coins, GyroidConfig.CoinRespawnSeconds + 0.1)
			assert(track.coins[1].active, "Expected collected coin to respawn after timer")
		end,
	},
}

return tests
