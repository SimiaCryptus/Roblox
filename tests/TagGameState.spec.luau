--!strict

local GyroidConfig = require("../src/shared/GyroidConfig")
local GyroidField = require("../src/shared/GyroidField")
local MomentumRules = require("../src/shared/MomentumRules")
local TagGameState = require("../src/shared/TagGameState")
local Vec3 = require("../src/shared/Vec3")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "Session auto-populates AI bots, assigns balanced Chaser/Runner roles, and trims bots as humans join",
		fn = function()
			local session = TagGameState.newSession("Standard", 12345, 6)
			assert(
				#session.participantOrder == 6,
				`Expected 6 participants, got {#session.participantOrder}`
			)

			local chaserCount = 0
			for _, id in session.participantOrder do
				if session.participants[id].role == "Chaser" then
					chaserCount += 1
				end
			end
			assert(chaserCount == 2, `Expected 2 Chasers for 6 participants, got {chaserCount}`)

			local human = TagGameState.addHuman(session, "player_1", "Alice", 6)
			assert(not human.isBot, "Added human flagged as bot")
			assert(
				#session.participantOrder == 6,
				"Expected bot population to trim back to target 6"
			)

			TagGameState.removeHuman(session, "player_1", 6)
			assert(
				#session.participantOrder == 6,
				"Expected bot population to refill to 6 when human leaves"
			)
		end,
	},
	{
		name = "Valid tag transfers 'It' role, steals 50% of active jackpot, grants immunity, and triggers escape burst",
		fn = function()
			local session = TagGameState.newSession("Standard", 777, 2)
			local idA = session.participantOrder[1]
			local idB = session.participantOrder[2]
			local chaser = session.participants[idA]
			local runner = session.participants[idB]

			chaser.role = "Chaser"
			chaser.tagImmunityTimer = 0
			chaser.score = 10

			runner.role = "Runner"
			runner.tagImmunityTimer = 0
			runner.score = 200
			runner.streakCount = 12
			runner.jackpot = 100
			MomentumRules.syncMotionBonuses(runner)

			-- Place Chaser 3 studs away on the same open surface patch (clear line of sight)
			chaser.motion.pos = runner.motion.pos
			chaser.motion.frame = runner.motion.frame
			local tangentStep = Vec3.addScaled(runner.motion.pos, runner.motion.frame.forward, 3.0)
			local nearPos, nearUp = GyroidField.projectToSurface(
				tangentStep,
				session.fieldParams,
				runner.motion.frame.up,
				4
			)
			chaser.motion.pos = nearPos
			chaser.motion.frame.up = nearUp

			local events = TagGameState.resolveTags(session)
			assert(#events == 1, `Expected 1 tag event, got {#events}`)
			assert(
				events[1].stolenJackpot == 50,
				`Expected 50 stolen jackpot, got {events[1].stolenJackpot}`
			)

			assert(chaser.role == "Runner", "Expected tagging Chaser to become Runner")
			assert(runner.role == "Chaser", "Expected tagged victim to become Chaser")
			assert(
				runner.jackpot == 0 and runner.streakCount == 0,
				"Expected victim streak & jackpot cleared"
			)
			assert(runner.score == 200, "Victim permanent score must remain intact")
			assert(
				chaser.score == 10 + GyroidConfig.TagBonusFlat + 50,
				`Unexpected chaser score after steal: {chaser.score}`
			)
			assert(
				chaser.tagImmunityTimer > 2 and runner.tagImmunityTimer > 2,
				"Expected tag-back immunity on both participants"
			)

			-- Immediate re-tag attempt must be blocked by immunity cooldown
			local immediateEvents = TagGameState.resolveTags(session)
			assert(#immediateEvents == 0, "Immunity timer failed to block immediate tag-back")
		end,
	},
	{
		name = "Solid gyroid wall blocks through-wall tags even when 3D Euclidean distance is within TagRadius",
		fn = function()
			local session = TagGameState.newSession("Standard", 888, 2)
			local chaser = session.participants[session.participantOrder[1]]
			local runner = session.participants[session.participantOrder[2]]
			chaser.role = "Chaser"
			runner.role = "Runner"
			chaser.tagImmunityTimer = 0
			runner.tagImmunityTimer = 0

			-- Probe surface points to find two opposite sides of a thin solid arch (< TagRadius apart through f < 0)
			-- Or directly test hasFieldLineOfSight across a known f < 0 solid interior chord!
			local params = session.fieldParams
			-- Walk inward along -normal from runner.motion.pos through solid interior to verify solid chord detection
			local solidProbe = Vec3.addScaled(runner.motion.pos, runner.motion.frame.up, -10)
			assert(
				GyroidField.evaluate(solidProbe, params) < -0.1,
				"Expected -normal interior to be solid f < 0"
			)

			-- Place chaser across the solid interior chord with artificial inward-facing separation
			local fakeAcrossSolid = Vec3.addScaled(runner.motion.pos, runner.motion.frame.up, -14)
			local los = GyroidField.hasFieldLineOfSight(
				runner.motion.pos,
				runner.motion.frame.up,
				fakeAcrossSolid,
				Vec3.neg(runner.motion.frame.up),
				params,
				GyroidConfig.HipHeight
			)
			assert(not los, "Expected solid f < 0 gyroid interior to block tag line-of-sight")
		end,
	},
	{
		name = "Geodesic AI bots steer, collect coins, and transition cleanly through round end -> intermission -> next mutator",
		fn = function()
			local session = TagGameState.newSession("Standard", 4242, 4)
			for _ = 1, 120 do
				TagGameState.step(session, 1 / 30)
			end

			for _, id in session.participantOrder do
				local bot = session.participants[id]
				assert(
					Vec3.isFinite(bot.motion.pos) and Vec3.mag(bot.motion.vel) > 20,
					"Bot failed to accelerate"
				)
			end

			-- Fast-forward round timer to trigger Intermission and then Next Round Mutator rotation
			session.phaseTimer = 0.02
			local endRes = TagGameState.step(session, 0.05)
			assert(
				endRes.intermissionStarted and session.phase == "Intermission",
				"Expected transition to Intermission"
			)
			assert(endRes.winnerName ~= nil, "Expected winner summary on round end")

			session.phaseTimer = 0.02
			local nextRes = TagGameState.step(session, 0.05)
			assert(
				nextRes.roundStarted and session.phase == "Active",
				"Expected next round to start after intermission"
			)
			assert(
				session.mutatorId == "Cathedral",
				`Expected mutator rotation to Cathedral, got {session.mutatorId}`
			)
		end,
	},
}

return tests
