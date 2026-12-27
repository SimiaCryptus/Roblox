--!strict

local EssenceCalculator = require("../src/shared/EssenceCalculator")
local MerchantEconomy = require("../src/shared/MerchantEconomy")
local TerminalDialogue = require("../src/shared/TerminalDialogue")

type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "FARMER-7 rejects fruit, stones, and wooden idols while accepting monkey carcasses",
		fn = function()
			local director = MerchantEconomy.createDirectorState()
			local profile = EssenceCalculator.createDefaultProfile()

			local fruitReceipt = MerchantEconomy.evaluateOffering("Fruit", director.epoch)
			assert(fruitReceipt.accepted == false, "Fruit must be rejected")
			assert(fruitReceipt.triggersCultPanic == true, "Rejected fruit triggers cult panic")

			local bodyReceipt = MerchantEconomy.evaluateOffering("MonkeyCarcass", director.epoch)
			assert(bodyReceipt.accepted == true, "Carcass accepted")
			assert(bodyReceipt.creditsAwarded == 1, "Standard carcass worth 1 monkey")

			MerchantEconomy.recordDelivery(director, profile, bodyReceipt, 100)
			assert(profile.corpseCredits == 1, "Ledger credited 1 monkey")
			assert(profile.lifetimeMonkeysSupplied == 1, "Lifetime tally incremented")
		end,
	},
	{
		name = "Canonical Iron Merchant prices match lore and Peace Crisis mints unique Sword of Kings",
		fn = function()
			local director = MerchantEconomy.createDirectorState()
			local northKing = EssenceCalculator.createDefaultProfile()
			local southKing = EssenceCalculator.createDefaultProfile()
			northKing.corpseCredits = 20
			southKing.corpseCredits = 20

			-- Standard short sword costs 1 monkey
			local shortBuy =
				MerchantEconomy.purchaseItem(director, northKing, "NorthKing", "ShortSword")
			assert(shortBuy.ok == true and northKing.corpseCredits == 19, "ShortSword costs 1")

			-- Peace Crisis when deliveries < 60% of 12/5min quota
			director.activeTreatyCount = 2
			local peace = MerchantEconomy.evaluatePeaceState(director, 500, "NorthKing")
			assert(peace.isPeaceCrisis == true, "Should enter Peace Crisis")
			assert(peace.mintedSwordOfKings == true, "Should mint Sword of Kings")

			-- Northern King buys Sword of Kings for 12 monkeys -> shatters treaties!
			local kingBuy =
				MerchantEconomy.purchaseItem(director, northKing, "NorthKing", "SwordOfKings")
			assert(kingBuy.ok == true, "Northern King buys Sword of Kings")
			assert(northKing.corpseCredits == 7, "19 - 12 = 7 credits left")
			assert(kingBuy.shatteredPeaceTreaties == true, "Treaty collapses")
			assert(director.activeTreatyCount == 0, "Active treaties wiped")

			-- Southern King demands equivalent weapon -> OUT OF STOCK (unique!)
			local southBuy =
				MerchantEconomy.purchaseItem(director, southKing, "SouthKing", "SwordOfKings")
			assert(
				southBuy.ok == false and southBuy.reason == "UNIQUE_PRODUCT_OUT_OF_STOCK",
				"Sword of Kings must be unique per server"
			)
		end,
	},
	{
		name = "Literacy Tier 2 interrogates FARMER-7 and triggers GROW BANANAS Banana Wars epoch",
		fn = function()
			local director = MerchantEconomy.createDirectorState()
			local ash = EssenceCalculator.createDefaultProfile()

			-- Illiterate monkey sees garbled glyphs and cannot query
			local garbled = TerminalDialogue.getHeaderBanner("StandardHarvest", 0)
			assert(string.find(garbled, "🐒") ~= nil, "Tier 0 displays pictograms")
			local ok0 = TerminalDialogue.queryTerminal("who_eats_the_meat", 0)
			assert(ok0 == false, "Tier 0 cannot interrogate terminal")

			-- Literate philosopher unlocks Warehouse & sets GROW BANANAS
			EssenceCalculator.applyNonLethalStudy(ash, 70)
			assert(ash.literacyTier == 2, "Ash reaches Literacy Tier 2")

			local ok2, step = TerminalDialogue.queryTerminal("who_eats_the_meat", ash.literacyTier)
			assert(
				ok2 and step ~= nil and step.unlocksWarehouseAccess == true,
				"Reveals warehouses"
			)

			local switched = MerchantEconomy.activateBananaDirective(director, ash.literacyTier)
			assert(
				switched == true and director.epoch == "BananaWars",
				"Epoch shifts to BananaWars"
			)

			-- In Banana Wars, bananas are accepted and Banana Peelers can be purchased!
			local bananaReceipt =
				MerchantEconomy.evaluateOffering("BananaBunch", director.epoch, 10)
			assert(bananaReceipt.accepted == true and bananaReceipt.bananasAwarded == 10)
			MerchantEconomy.recordDelivery(director, ash, bananaReceipt, 900)

			local peelerBuy =
				MerchantEconomy.purchaseItem(director, ash, "Ash", "IndustrialBananaPeeler")
			assert(peelerBuy.ok == true, "Purchased Industrial Rotary Banana Peeler for bananas!")
		end,
	},
}

return tests
