--!strict

local MatchRules = require("../src/shared/MatchRules")
local WorldGenerator = require("../src/shared/WorldGenerator")

type TestCase = {
	name: string,
	fn: () -> (),
}

local specs: { TestCase } = {
	{
		name = "Coin pickups, combo multipliers, shimmer threshold, and Sundial Shrine banking work accurately",
		fn = function()
			local world = WorldGenerator.generate(777, { targetRooms = 15, numAtriums = 2 })
			local match =
				MatchRules.createMatch(world, { { id = "p1", name = "Ada" } }, "SoloHeist")

			-- Collect enough coins to reach >= 10 unbanked shimmer threshold
			local collectedTotal = 0
			for idx, coin in world.coins do
				if collectedTotal < 12 then
					local ok, val = MatchRules.collectCoin(match, "p1", idx)
					assert(ok and val > 0, "Should collect coin")
					collectedTotal += val
				end
			end

			local p1 = match.players["p1"]
			assert(p1.unbankedCoins == collectedTotal, "Unbanked count mismatch")
			assert(
				MatchRules.hasUnbankedShimmer(p1.unbankedCoins),
				"10+ coins should trigger shimmer"
			)

			local mult = MatchRules.computeComboMultiplier(p1.unbankedCoins)
			assert(
				mult >= 1.2,
				`Expected >= 1.2x multiplier for {p1.unbankedCoins} coins, got {mult}`
			)

			local bankedOk, gained = MatchRules.bankAtShrine(match, "p1", 1)
			assert(
				bankedOk and gained > collectedTotal,
				"Shrine banking should apply combo multiplier"
			)
			assert(p1.unbankedCoins == 0, "Banking must clear unbanked coins & silence shimmer")
			assert(
				not MatchRules.hasUnbankedShimmer(p1.unbankedCoins),
				"Shimmer must clear after banking"
			)
		end,
	},
	{
		name = "2-Axis Relativity Vault requires activating both orthogonal gravity plates within time window",
		fn = function()
			local world = WorldGenerator.generate(888, { targetRooms = 15, numAtriums = 2 })
			local match =
				MatchRules.createMatch(world, { { id = "p1", name = "Escher" } }, "SoloHeist")
			local vault = world.vaults[1]
			assert(vault ~= nil, "Expected Relativity Vault")

			local p1 = match.players["p1"]
			-- Wrong downAxis must reject plate activation
			p1.downAxis = vault.plates[2].downAxis
			local badStep, _ = MatchRules.stepVaultPlate(match, "p1", vault.id, 1)
			assert(not badStep, "Plate 1 should require standing on plate 1's downAxis")

			-- Step plate 1 on its gravity axis
			p1.downAxis = vault.plates[1].downAxis
			local ok1, unlocked1 = MatchRules.stepVaultPlate(match, "p1", vault.id, 1)
			assert(ok1 and not unlocked1, "First plate alone should not unlock vault")

			-- Step plate 2 within solo window (5s < 12s)
			MatchRules.stepTimer(match, 5.0)
			p1.downAxis = vault.plates[2].downAxis
			local ok2, unlocked2 = MatchRules.stepVaultPlate(match, "p1", vault.id, 2)
			assert(
				ok2 and unlocked2 and vault.unlocked,
				"Second orthogonal plate within window must unlock vault"
			)
			assert(p1.unbankedCoins == vault.rewardValue, "Vault should award 15 coins")
		end,
	},
	{
		name = "Crown & Coin passes Seeker Crown, blocks Crowned coin pickup, and steals 50% unbanked coins",
		fn = function()
			local world = WorldGenerator.generate(999, { targetRooms = 14, numAtriums = 2 })
			local match = MatchRules.createMatch(world, {
				{ id = "p1", name = "Alice" },
				{ id = "p2", name = "Bob" },
			}, "CrownAndCoin")

			local p1 = match.players["p1"]
			local p2 = match.players["p2"]
			assert(
				p1.role == "Crowned" and p2.role == "Runner",
				"Initial Crown & Coin roles mismatch"
			)

			-- Crowned player cannot collect coins
			local crownPickup, _ = MatchRules.collectCoin(match, "p1", 1)
			assert(not crownPickup, "Crowned player must not collect coins")

			p2.unbankedCoins = 14
			p1.position = { x = 10, y = 10, z = 10 }
			p2.position = { x = 13, y = 10, z = 10 }

			local tagged, reason = MatchRules.attemptTag(match, "p1", "p2", true)
			assert(tagged and reason == "CrownPassed", `Expected CrownPassed, got {reason}`)
			assert(p1.role == "Runner" and p2.role == "Crowned", "Crown must transfer on tag")
			assert(
				p1.unbankedCoins == 7 and p2.unbankedCoins == 7,
				"Tag must steal 50% of unbanked coins"
			)
		end,
	},
	{
		name = "Escher Hunt cages tagged Runners and requires orthogonal release plate rescue",
		fn = function()
			local world = WorldGenerator.generate(1010, { targetRooms = 16, numAtriums = 2 })
			local match = MatchRules.createMatch(world, {
				{ id = "s1", name = "Seeker" },
				{ id = "r1", name = "Runner1" },
				{ id = "r2", name = "Runner2" },
				{ id = "r3", name = "Runner3" },
			}, "EscherHunt")

			-- During 15s head start, Seekers cannot tag
			match.players["s1"].position = { x = 0, y = 0, z = 0 }
			match.players["r1"].position = { x = 2, y = 0, z = 0 }
			local earlyTag, _ = MatchRules.attemptTag(match, "s1", "r1", true)
			assert(not earlyTag, "Head start must prevent early tags")

			MatchRules.stepTimer(match, 16.0)
			local tagged, reason = MatchRules.attemptTag(match, "s1", "r1", true)
			assert(tagged and reason == "Caged", "Runner1 should be caged after head start")
			assert(match.players["r1"].role == "Caged", "Runner1 role must be Caged")

			local cageId = match.players["r1"].cagedInId :: number
			local cage = world.cages[cageId]

			-- Rescuer on wrong gravity plane cannot open cage
			match.players["r2"].downAxis = cage.cageDown
			if cage.cageDown ~= cage.releasePlateDown then
				local wrongPlaneRescue, _ = MatchRules.rescuePrismCage(match, "r2", cageId)
				assert(
					not wrongPlaneRescue,
					"Wrong gravity axis must not trigger orthogonal release plate"
				)
			end

			-- Rescuer on orthogonal releasePlateDown frees captive!
			match.players["r2"].downAxis = cage.releasePlateDown
			local rescued, count = MatchRules.rescuePrismCage(match, "r2", cageId)
			assert(rescued and count == 1, "Orthogonal release plate should free caged teammate")
			assert(match.players["r1"].role == "Runner", "Freed teammate should return to Runner")
		end,
	},
	{
		name = "Relativity Infection converts tagged Runners onto an orthogonal gravity axis and scales multiplier",
		fn = function()
			local world = WorldGenerator.generate(1212, { targetRooms = 16, numAtriums = 2 })
			local match = MatchRules.createMatch(world, {
				{ id = "s1", name = "Alpha" },
				{ id = "r1", name = "R1" },
				{ id = "r2", name = "R2" },
			}, "RelativityInfection")

			MatchRules.stepTimer(match, 16.0)
			local oldDown = match.players["r1"].downAxis
			match.players["s1"].position = { x = 0, y = 0, z = 0 }
			match.players["r1"].position = { x = 3, y = 0, z = 0 }

			local tagged, reason = MatchRules.attemptTag(match, "s1", "r1", true)
			assert(tagged and reason == "Infected", "Expected Infected")
			assert(match.players["r1"].role == "Seeker", "Tagged runner must convert to Seeker")
			assert(
				match.players["r1"].downAxis ~= oldDown,
				"Converted Seeker must re-index to orthogonal downAxis"
			)
			assert(
				MatchRules.computeInfectionSurvivalMultiplier(match) == 2.0,
				"2 Seekers should boost survival mult to 2x"
			)
		end,
	},
	{
		name = "Runner Decoy Chime and Polarity Curtain gadgets consume unbanked coins and flip pursuers",
		fn = function()
			local world = WorldGenerator.generate(1414, { targetRooms = 15, numAtriums = 2 })
			local match = MatchRules.createMatch(world, {
				{ id = "s1", name = "Seeker" },
				{ id = "r1", name = "Runner" },
			}, "EscherHunt")

			local r1 = match.players["r1"]
			local s1 = match.players["s1"]
			r1.unbankedCoins = 8
			r1.downAxis = "NegY"

			local decoyOk =
				MatchRules.useDecoyChime(match, "r1", { x = 28, y = 0, z = 0 }, 2, "PosX")
			assert(decoyOk and r1.unbankedCoins == 5, "Decoy Chime should spend 3 unbanked coins")
			assert(
				match.pings[#match.pings].kind == "DecoyChime",
				"DecoyChime ping should be recorded"
			)

			local curtain =
				MatchRules.deployPolarityCurtain(match, "r1", { x = 14, y = 0, z = 0 }, 1)
			assert(
				curtain ~= nil and r1.unbankedCoins == 2,
				"Polarity Curtain should spend 3 unbanked coins"
			)

			-- Owner walking through own curtain does not trigger it
			local selfFlip =
				MatchRules.tryTriggerPolarityCurtain(match, "r1", { x = 14, y = 0, z = 0 })
			assert(selfFlip == nil, "Owner must not trigger own Polarity Curtain")

			-- Pursuing Seeker entering curtain flips 90 degrees!
			s1.downAxis = "NegY"
			local seekerFlip =
				MatchRules.tryTriggerPolarityCurtain(match, "s1", { x = 15, y = 0, z = 0 })
			assert(
				seekerFlip ~= nil and seekerFlip ~= "NegY",
				"Pursuer must be flipped onto orthogonal axis"
			)
		end,
	},
	{
		name = "Canonical ability assignment only exposes mode-essential tools and EchoPulse/CrownSense respect cooldowns",
		fn = function()
			assert(
				MatchRules.getCanonicalAbilityForPlayer("SoloHeist", "Runner") == "DecoyChime",
				"SoloHeist Runner needs DecoyChime"
			)
			assert(
				MatchRules.getCanonicalAbilityForPlayer("CrownAndCoin", "Runner") == nil,
				"CrownAndCoin Runner should have empty hotbar"
			)
			assert(
				MatchRules.getCanonicalAbilityForPlayer("CrownAndCoin", "Crowned") == "CrownSense",
				"CrownAndCoin Crowned should equip CrownSense"
			)
			assert(
				MatchRules.getCanonicalAbilityForPlayer("EscherHunt", "Runner") == "PolaritySnare",
				"EscherHunt Runner should equip PolaritySnare"
			)
			assert(
				MatchRules.getCanonicalAbilityForPlayer("EscherHunt", "Seeker") == "EchoPulse",
				"EscherHunt Seeker should equip EchoPulse"
			)
			assert(
				MatchRules.getCanonicalAbilityForPlayer("EscherHunt", "Caged") == nil,
				"Caged player must have no tools"
			)

			local world = WorldGenerator.generate(1515, { targetRooms = 15, numAtriums = 2 })
			local match = MatchRules.createMatch(world, {
				{ id = "c1", name = "Crowned" },
				{ id = "r1", name = "PoorRunner" },
				{ id = "r2", name = "RichRunner" },
			}, "CrownAndCoin")

			match.players["r1"].unbankedCoins = 2
			match.players["r1"].position = { x = 10, y = 0, z = 0 }
			match.players["r2"].unbankedCoins = 14
			match.players["r2"].position = { x = 50, y = 20, z = 0 }

			local ok1, pingedPos = MatchRules.useEchoPulse(match, "c1")
			assert(ok1 and pingedPos ~= nil, "CrownSense pulse should succeed")
			assert(pingedPos.x == 50, "CrownSense should target the richest unbanked Runner")

			-- Immediate second activation blocked by cooldown
			local okCooldown, _ = MatchRules.useEchoPulse(match, "c1")
			assert(not okCooldown, "EchoPulse/CrownSense must respect cooldown")
		end,
	},
}

return specs
