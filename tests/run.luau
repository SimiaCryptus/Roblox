--!strict

local process = require("@lune/process")
local GummyCatalog = require("../src/shared/GummyCatalog")
local GummyCrafting = require("../src/shared/GummyCrafting")
local OrderSystem = require("../src/shared/OrderSystem")
local PlayerState = require("../src/shared/PlayerState")
local Remotes = require("../src/shared/Remotes")

type TestCase = {
	name: string,
	fn: () -> (),
}

local function makeSequenceRng(values: { number }): () -> number
	local idx = 0
	return function(): number
		idx += 1
		if idx > #values then
			idx = 1
		end
		return values[idx]
	end
end

local tests: { TestCase } = {
	{
		name = "Catalog: all secret recipes reference valid flavors, molds, and coatings",
		fn = function()
			assert(#GummyCatalog.SECRET_RECIPES >= 18, "Expected at least 18 secret recipes")
			local seenKeys: { [string]: boolean } = {}
			for _, recipe in GummyCatalog.SECRET_RECIPES do
				assert(
					GummyCatalog.getFlavor(recipe.flavorId) ~= nil,
					`Invalid flavor {recipe.flavorId}`
				)
				assert(GummyCatalog.getMold(recipe.moldId) ~= nil, `Invalid mold {recipe.moldId}`)
				assert(
					GummyCatalog.getCoating(recipe.coatingId) ~= nil,
					`Invalid coating {recipe.coatingId}`
				)
				local key = `{recipe.flavorId}|{recipe.moldId}|{recipe.coatingId}`
				assert(not seenKeys[key], `Duplicate secret recipe combo {key}`)
				seenKeys[key] = true
			end
		end,
	},
	{
		name = "Catalog: upgrade cost scales and returns nil at max level",
		fn = function()
			local lvl0 = GummyCatalog.getUpgradeCost("VatSize", 0)
			local lvl1 = GummyCatalog.getUpgradeCost("VatSize", 1)
			local maxed = GummyCatalog.getUpgradeCost("VatSize", 5)
			assert(lvl0 ~= nil and lvl1 ~= nil and lvl1 > lvl0, "Upgrade cost should scale up")
			assert(maxed == nil, "Upgrade cost at max level should be nil")
		end,
	},
	{
		name = "Crafting: gradeFromAccuracy widens with PrecisionMixer level",
		fn = function()
			assert(GummyCrafting.gradeFromAccuracy(0.05, 0) == "Perfect", "0.05 should be Perfect")
			assert(
				GummyCrafting.gradeFromAccuracy(0.14, 0) == "Great",
				"0.14 at level 0 should be Great"
			)
			assert(
				GummyCrafting.gradeFromAccuracy(0.14, 5) == "Perfect",
				"0.14 at level 5 should be Perfect"
			)
			assert(GummyCrafting.gradeFromAccuracy(0.6, 0) == "Miss", "0.6 should be Miss")
		end,
	},
	{
		name = "Crafting: 3x Perfect streak produces high rarity and honors secret recipe",
		fn = function()
			local rng = makeSequenceRng({ 0.8, 0.99, 0.99, 0.99, 0.99, 0.5, 0.5 })
			local gummy = GummyCrafting.craftOne({
				flavorId = "strawberry",
				moldId = "bear",
				coatingId = "none",
				grades = { "Perfect", "Perfect", "Perfect" },
				precisionLevel = 2,
				chillerLevel = 1,
				rebirths = 0,
				codexCount = 0,
				isSugarRush = false,
				hasLuckBuff = false,
				hasValueBuff = false,
				nextId = 42,
			}, 1000, rng)
			assert(gummy ~= nil, "Expected crafted gummy")
			assert(gummy.id == 42, "Expected id 42")
			assert(
				gummy.recipeId == "classic_ruby_bear",
				`Expected classic_ruby_bear, got {tostring(gummy.recipeId)}`
			)
			assert(
				gummy.rarityId == "mythic" or gummy.rarityId == "transcendent",
				`Expected Mythic+, got {gummy.rarityId}`
			)
			assert(gummy.value > 50, `Expected high value, got {gummy.value}`)
		end,
	},
	{
		name = "Crafting: Sugar Rush doubles value and clamps extra client grades",
		fn = function()
			local baseRng = makeSequenceRng({ 0.5, 0.99, 0.99, 0.99, 0.99, 0.5, 0.5 })
			local rushRng = makeSequenceRng({ 0.5, 0.99, 0.99, 0.99, 0.99, 0.5, 0.5 })
			local normal = GummyCrafting.craftOne({
				flavorId = "strawberry",
				moldId = "bear",
				coatingId = "none",
				grades = { "Good", "Good", "Good", "Perfect", "Perfect" },
				precisionLevel = 0,
				chillerLevel = 0,
				rebirths = 0,
				codexCount = 0,
				isSugarRush = false,
				hasLuckBuff = false,
				hasValueBuff = false,
				nextId = 1,
			}, 100, baseRng)
			local fever = GummyCrafting.craftOne({
				flavorId = "strawberry",
				moldId = "bear",
				coatingId = "none",
				grades = { "Good", "Good", "Good" },
				precisionLevel = 0,
				chillerLevel = 0,
				rebirths = 0,
				codexCount = 0,
				isSugarRush = true,
				hasLuckBuff = false,
				hasValueBuff = false,
				nextId = 2,
			}, 100, rushRng)
			assert(normal ~= nil and fever ~= nil, "Expected both gummies")
			assert(normal.qualityScore < 60, "Extra grades past 3 must be ignored")
			assert(fever.value >= normal.value * 2, "Sugar Rush should at least double value")
		end,
	},
	{
		name = "Orders: generated orders match player unlocks and verify properly",
		fn = function()
			local rng = makeSequenceRng({ 0.1, 0.1, 0.1, 0.5 })
			local order = OrderSystem.generateOrder(
				1,
				{ strawberry = true },
				{ bear = true },
				{ none = true },
				rng
			)
			assert(order.requiredFlavorId == "strawberry", "Order should use unlocked flavor")
			assert(order.requiredMoldId == "bear", "Order should use unlocked mold")

			local goodGummy = GummyCrafting.craftOne({
				flavorId = "strawberry",
				moldId = "bear",
				coatingId = "none",
				grades = { "Great", "Great", "Great" },
				precisionLevel = 0,
				chillerLevel = 0,
				rebirths = 0,
				codexCount = 0,
				isSugarRush = false,
				hasLuckBuff = false,
				hasValueBuff = false,
				nextId = 1,
			}, 100, makeSequenceRng({ 0.5, 0.99, 0.99, 0.99, 0.99, 0.5, 0.5 }))
			assert(goodGummy ~= nil, "Expected gummy")
			assert(
				OrderSystem.matchesOrder(order, goodGummy),
				"Expected matching gummy to satisfy order"
			)

			local wrongGummy = table.clone(goodGummy)
			wrongGummy.flavorId = "blue_razz"
			assert(
				not OrderSystem.matchesOrder(order, wrongGummy),
				"Wrong flavor must fail order check"
			)
		end,
	},
	{
		name = "PlayerState: craft discovers secret recipe, updates showcase, protects favorites on sellAll",
		fn = function()
			local rng = makeSequenceRng({ 0.5, 0.99, 0.99, 0.99, 0.99, 0.5, 0.5 })
			local state = PlayerState.createDefault(rng)
			local startCoins = state.coins

			local res = PlayerState.craftBatch(state, { "Great", "Great", "Great" }, 100, nil, rng)
			assert(res.ok, "Craft should succeed")
			assert(#res.crafted == 1, "Default batch size should be 1")
			assert(
				#res.newRecipes == 1 and res.newRecipes[1].id == "classic_ruby_bear",
				"Should discover Classic Ruby Cub"
			)
			assert(state.coins > startCoins, "Recipe discovery should award bonus coins")
			assert(
				state.showcaseGummy ~= nil and state.showcaseGummy.id == res.crafted[1].id,
				"Showcase should auto-update"
			)

			-- Craft a second gummy, favorite the first, then sellAll
			local res2 = PlayerState.craftBatch(state, { "Good", "Good", "Good" }, 105, nil, rng)
			assert(res2.ok and #res2.crafted == 1, "Second craft should succeed")
			local favRes = PlayerState.toggleFavorite(state, res.crafted[1].id)
			assert(favRes.ok, "Toggle favorite should succeed")

			local sellRes = PlayerState.sellAll(state)
			assert(
				sellRes.ok and sellRes.soldCount == 1,
				"SellAll should sell only the 1 unfavorited gummy"
			)
			assert(
				#state.inventory == 1 and state.inventory[1].id == res.crafted[1].id,
				"Favorited gummy must remain"
			)
		end,
	},
	{
		name = "PlayerState: eatGummy grants buff and charges Sugar Rush",
		fn = function()
			local rng = makeSequenceRng({ 0.5, 0.99, 0.99, 0.99, 0.99, 0.5, 0.5 })
			local state = PlayerState.createDefault(rng)
			local craftRes =
				PlayerState.craftBatch(state, { "Perfect", "Perfect", "Great" }, 200, nil, rng)
			assert(craftRes.ok and #craftRes.crafted == 1, "Craft should succeed")

			local eatRes = PlayerState.eatGummy(state, craftRes.crafted[1].id, 205)
			assert(eatRes.ok and eatRes.buff ~= nil, "Eating gummy should grant buff")
			assert(PlayerState.hasBuff(state, "Speed", 210), "Strawberry should grant Speed buff")
			assert(#state.inventory == 0, "Eaten gummy should be removed from inventory")
		end,
	},
	{
		name = "PlayerState: buying unlocks, upgrades, fulfilling order, fever trigger, and rebirth",
		fn = function()
			local rng = makeSequenceRng({ 0.1, 0.1, 0.1, 0.5, 0.5, 0.5 })
			local state = PlayerState.createDefault(rng)
			state.coins = 50000

			local buyFlavor = PlayerState.buyUnlock(state, "Flavor", "blue_razz")
			assert(buyFlavor.ok and state.unlockedFlavors.blue_razz, "Should unlock Blue Razz")

			local buyUpgrade = PlayerState.buyUpgrade(state, "VatSize")
			assert(
				buyUpgrade.ok and PlayerState.getBatchSize(state) == 2,
				"VatSize should increase batch size to 2"
			)

			-- Trigger Sugar Rush Fever
			local feverTriggered = PlayerState.addSugarRushCharge(state, 100, 500)
			assert(
				feverTriggered and PlayerState.isSugarRushActive(state, 510),
				"Sugar Rush should activate"
			)
			assert(not PlayerState.isSugarRushActive(state, 540), "Sugar Rush should end after 30s")

			-- Discover a recipe then Rebirth and verify Codex persists
			PlayerState.selectLoadout(state, "strawberry", "bear", "none")
			PlayerState.craftBatch(state, { "Good", "Good", "Good" }, 600, nil, rng)
			assert(PlayerState.getCodexCount(state) == 1, "Should have 1 discovered recipe")

			local rebirthRes = PlayerState.performRebirth(state, rng)
			assert(rebirthRes.ok and state.rebirths == 1, "Rebirth should succeed")
			assert(
				PlayerState.getCodexCount(state) == 1,
				"Codex discoveries must persist across rebirth"
			)
			assert(state.upgrades.VatSize == 0, "Upgrades should reset on rebirth")
		end,
	},
	{
		name = "PlayerState: fulfillOrder awards streak bonus, stars, and refills order board",
		fn = function()
			local rng = makeSequenceRng({ 0.1, 0.1, 0.1, 0.5 })
			local state = PlayerState.createDefault(rng)
			local targetOrder = state.orders[1]
			local craftRes =
				PlayerState.craftBatch(state, { "Great", "Great", "Great" }, 100, nil, rng)
			assert(craftRes.ok and #craftRes.crafted == 1, "Craft should succeed")
			local gummy = craftRes.crafted[1]

			local fulfillRes = PlayerState.fulfillOrder(state, targetOrder.id, gummy.id, 105, rng)
			assert(fulfillRes.ok, `Expected fulfillOrder ok, got {tostring(fulfillRes.reason)}`)
			assert(state.orderStreak == 1, "Order streak should increment to 1")
			assert(#state.orders == 3, "Order board should stay refilled at 3")
			assert(#state.inventory == 0, "Fulfilled gummy should be removed from jar")
			assert(
				fulfillRes.coinsDelta ~= nil and fulfillRes.coinsDelta > gummy.value,
				"Order payout should exceed base value"
			)
		end,
	},
	{
		name = "PlayerState: serialize and deserialize preserve valid data and sanitize corrupt data",
		fn = function()
			local rng = makeSequenceRng({ 0.5, 0.99, 0.99, 0.99, 0.99, 0.5, 0.5 })
			local original = PlayerState.createDefault(rng)
			original.coins = 1234
			original.rebirths = 2
			original.unlockedFlavors.blue_razz = true
			original.upgrades.MegaJar = 3
			PlayerState.craftBatch(original, { "Perfect", "Perfect", "Perfect" }, 100, nil, rng)

			local saved = PlayerState.serialize(original)
			saved.unlockedFlavors.fake_hack_flavor = true
			saved.upgrades.MegaJar = 999

			local restored = PlayerState.deserialize(saved, rng)
			assert(
				restored.coins == original.coins,
				`Coins should round-trip (expected {original.coins}, got {restored.coins})`
			)
			assert(restored.rebirths == 2, "Rebirths should round-trip")
			assert(restored.unlockedFlavors.blue_razz == true, "Valid unlock should round-trip")
			assert(
				restored.unlockedFlavors.fake_hack_flavor == nil,
				"Invalid unlock must be stripped"
			)
			assert(restored.upgrades.MegaJar == 6, "Upgrade level must clamp to maxLevel")
			assert(#restored.inventory == 1, "Inventory should round-trip")
			assert(Remotes.FOLDER_NAME == "GummyRemotes", "Remotes constant should exist")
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
