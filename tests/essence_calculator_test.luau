--!strict

local Constants = require("../src/shared/Constants")
local EssenceCalculator = require("../src/shared/EssenceCalculator")

type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "Essence tiers scale stature from 0.90x Flu Survivor to 1.50x Apex Monkeylander",
		fn = function()
			local t1 = EssenceCalculator.getTierInfo(10)
			local t3 = EssenceCalculator.getTierInfo(200)
			local t5 = EssenceCalculator.getTierInfo(1000)

			assert(t1.tier == 1 and t1.scaleMultiplier == 0.90, "Tier 1 scale mismatch")
			assert(t3.tier == 3 and t3.scaleMultiplier == 1.15, "Tier 3 scale mismatch")
			assert(t5.tier == 5 and t5.scaleMultiplier == 1.50, "Tier 5 scale mismatch")
			assert(t5.coordinationChannels == 4, "Tier 5 grants 4 channels")
		end,
	},
	{
		name = "Same-victim PvP anti-farming cooldown returns 0 Essence within 10 minutes",
		fn = function()
			local firstKill = EssenceCalculator.computeEssenceGain(50, 120, true, nil, 1000)
			assert(firstKill > 0, "First PvP kill yields essence")

			local repeatKill = EssenceCalculator.computeEssenceGain(50, 120, true, 1000, 1250)
			assert(repeatKill == 0, "Repeat kill inside 600s must yield 0")

			local afterCooldown = EssenceCalculator.computeEssenceGain(50, 120, true, 1000, 1650)
			assert(afterCooldown > 0, "Kill after 600s yields essence again")
		end,
	},
	{
		name = "Consuming Martial & Boss victims inherits techniques and royal claims",
		fn = function()
			local profile = EssenceCalculator.createDefaultProfile()
			local res = EssenceCalculator.applyConsumption(
				profile,
				950,
				"Martial",
				105,
				{ Constants.TECHNIQUES.UnreasonableNumberOfSwords },
				"NorthernIronCrown",
				false,
				nil,
				nil
			)
			assert(res.essenceGained > 50, "Boss grants large essence")
			assert(
				profile.unlockedTechniques[Constants.TECHNIQUES.MonkeyBlender] == true,
				"105 Martial unlocks MonkeyBlender"
			)
			assert(
				profile.unlockedTechniques[Constants.TECHNIQUES.BladeAnchorClimbing] == true,
				"105 Martial unlocks BladeAnchorClimbing"
			)
			assert(
				profile.unlockedTechniques[Constants.TECHNIQUES.UnreasonableNumberOfSwords] == true,
				"Boss direct technique inherited"
			)
			assert(
				profile.claimedKingdoms["NorthernIronCrown"] == true,
				"Royal territory claim inherited"
			)
		end,
	},
	{
		name = "Non-cannibal Philosophy route unlocks Literacy Tier 2 with zero monkeys consumed",
		fn = function()
			local ashDisciple = EssenceCalculator.createDefaultProfile()
			local tier1 = EssenceCalculator.applyNonLethalStudy(ashDisciple, 25)
			assert(tier1 == 1, "Expected Literacy Tier 1")

			local tier2, unlocked = EssenceCalculator.applyNonLethalStudy(ashDisciple, 60)
			assert(tier2 == 2, "Expected Literacy Tier 2")
			assert(ashDisciple.lifetimeMonkeysConsumed == 0, "Zero monkeys consumed")
			assert(#unlocked >= 1, "TreatyManipulation unlocked")
		end,
	},
}

return tests
