--!strict

local GummyCatalog = require("./GummyCatalog")
local GummyCrafting = require("./GummyCrafting")
local OrderSystem = require("./OrderSystem")

export type ActiveBuff = {
	buffType: GummyCatalog.BuffType,
	label: string,
	expiresAt: number,
}

export type PlayerData = {
	coins: number,
	sugarStars: number,
	totalCrafted: number,
	totalEarned: number,
	rebirths: number,
	orderStreak: number,
	sugarRushCharge: number,
	sugarRushEndsAt: number,
	nextItemId: number,
	nextOrderId: number,
	selectedFlavorId: string,
	selectedMoldId: string,
	selectedCoatingId: string,
	unlockedFlavors: { [string]: boolean },
	unlockedMolds: { [string]: boolean },
	unlockedCoatings: { [string]: boolean },
	upgrades: { [string]: number },
	discoveredRecipes: { [string]: boolean },
	inventory: { GummyCrafting.GummyItem },
	orders: { OrderSystem.CustomerOrder },
	activeBuff: ActiveBuff?,
	showcaseGummy: GummyCrafting.GummyItem?,
}

export type CraftBatchResult = {
	ok: boolean,
	reason: string?,
	crafted: { GummyCrafting.GummyItem },
	newRecipes: { GummyCatalog.SecretRecipeDef },
	triggeredFever: boolean,
	trimmedCount: number,
}

export type ActionResult = {
	ok: boolean,
	reason: string?,
	coinsDelta: number?,
	starsDelta: number?,
	soldCount: number?,
	buff: ActiveBuff?,
}

local PlayerState = {}

local MAX_ACTIVE_ORDERS = 3

local function countMapKeys(map: { [string]: boolean }): number
	local count = 0
	for _, value in map do
		if value then
			count += 1
		end
	end
	return count
end

function PlayerState.getCodexCount(data: PlayerData): number
	return countMapKeys(data.discoveredRecipes)
end

function PlayerState.getJarCapacity(data: PlayerData): number
	local level = data.upgrades.MegaJar or 0
	return GummyCatalog.BASE_JAR_CAPACITY + level * GummyCatalog.JAR_CAPACITY_PER_LEVEL
end

function PlayerState.getBatchSize(data: PlayerData): number
	return 1 + (data.upgrades.VatSize or 0)
end

function PlayerState.isSugarRushActive(data: PlayerData, now: number): boolean
	return now < data.sugarRushEndsAt
end

function PlayerState.hasBuff(
	data: PlayerData,
	buffType: GummyCatalog.BuffType,
	now: number
): boolean
	local buff = data.activeBuff
	if not buff or now >= buff.expiresAt then
		return false
	end
	return buff.buffType == buffType or buff.buffType == "Rainbow"
end

function PlayerState.refillOrders(data: PlayerData, rng: OrderSystem.RandomFn?)
	while #data.orders < MAX_ACTIVE_ORDERS do
		local order = OrderSystem.generateOrder(
			data.nextOrderId,
			data.unlockedFlavors,
			data.unlockedMolds,
			data.unlockedCoatings,
			rng
		)
		data.nextOrderId += 1
		table.insert(data.orders, order)
	end
end

function PlayerState.createDefault(rng: OrderSystem.RandomFn?): PlayerData
	local data: PlayerData = {
		coins = 25,
		sugarStars = 0,
		totalCrafted = 0,
		totalEarned = 25,
		rebirths = 0,
		orderStreak = 0,
		sugarRushCharge = 0,
		sugarRushEndsAt = 0,
		nextItemId = 1,
		nextOrderId = 1,
		selectedFlavorId = "strawberry",
		selectedMoldId = "bear",
		selectedCoatingId = "none",
		unlockedFlavors = { strawberry = true },
		unlockedMolds = { bear = true },
		unlockedCoatings = { none = true },
		upgrades = {
			VatSize = 0,
			PrecisionMixer = 0,
			TurboChiller = 0,
			MegaJar = 0,
			AutoChef = 0,
		},
		discoveredRecipes = {},
		inventory = {},
		orders = {},
		activeBuff = nil,
		showcaseGummy = nil,
	}
	PlayerState.refillOrders(data, rng)
	return data
end

function PlayerState.addSugarRushCharge(data: PlayerData, amount: number, now: number): boolean
	if PlayerState.isSugarRushActive(data, now) then
		return false
	end
	local chillerLevel = data.upgrades.TurboChiller or 0
	local scaled = amount * (1.0 + chillerLevel * 0.15)
	data.sugarRushCharge = math.min(GummyCatalog.SUGAR_RUSH_MAX, data.sugarRushCharge + scaled)
	if data.sugarRushCharge >= GummyCatalog.SUGAR_RUSH_MAX then
		data.sugarRushCharge = 0
		data.sugarRushEndsAt = now + GummyCatalog.SUGAR_RUSH_DURATION
		return true
	end
	return false
end

function PlayerState.selectLoadout(
	data: PlayerData,
	flavorId: string,
	moldId: string,
	coatingId: string
): ActionResult
	if not data.unlockedFlavors[flavorId] or not GummyCatalog.getFlavor(flavorId) then
		return { ok = false, reason = "Flavor not unlocked" }
	end
	if not data.unlockedMolds[moldId] or not GummyCatalog.getMold(moldId) then
		return { ok = false, reason = "Mold not unlocked" }
	end
	if not data.unlockedCoatings[coatingId] or not GummyCatalog.getCoating(coatingId) then
		return { ok = false, reason = "Coating not unlocked" }
	end

	data.selectedFlavorId = flavorId
	data.selectedMoldId = moldId
	data.selectedCoatingId = coatingId
	return { ok = true }
end

function PlayerState.craftBatch(
	data: PlayerData,
	grades: { GummyCrafting.TimingGrade },
	now: number,
	batchCountOverride: number?,
	rng: GummyCrafting.RandomFn?
): CraftBatchResult
	local capacity = PlayerState.getJarCapacity(data)
	local freeSlots = capacity - #data.inventory
	if freeSlots <= 0 then
		return {
			ok = false,
			reason = "Your Gummy Jar is full! Sell or eat some gummies first.",
			crafted = {},
			newRecipes = {},
			triggeredFever = false,
			trimmedCount = 0,
		}
	end

	local requestedCount = batchCountOverride or PlayerState.getBatchSize(data)
	local actualCount = math.min(math.max(1, requestedCount), freeSlots)
	local trimmedCount = math.max(0, requestedCount - actualCount)

	local isSugarRush = PlayerState.isSugarRushActive(data, now)
	local hasLuckBuff = PlayerState.hasBuff(data, "Luck", now)
	local hasValueBuff = PlayerState.hasBuff(data, "Value", now)
	local codexCount = PlayerState.getCodexCount(data)

	local crafted: { GummyCrafting.GummyItem } = {}
	local newRecipes: { GummyCatalog.SecretRecipeDef } = {}

	for _ = 1, actualCount do
		local item = GummyCrafting.craftOne({
			flavorId = data.selectedFlavorId,
			moldId = data.selectedMoldId,
			coatingId = data.selectedCoatingId,
			grades = grades,
			precisionLevel = data.upgrades.PrecisionMixer or 0,
			chillerLevel = data.upgrades.TurboChiller or 0,
			rebirths = data.rebirths,
			codexCount = codexCount,
			isSugarRush = isSugarRush,
			hasLuckBuff = hasLuckBuff,
			hasValueBuff = hasValueBuff,
			nextId = data.nextItemId,
		}, now, rng)

		if item then
			data.nextItemId += 1
			data.totalCrafted += 1
			table.insert(data.inventory, item)
			table.insert(crafted, item)

			-- Update showcase automatically if this is the new best gummy!
			if data.showcaseGummy == nil or item.value > data.showcaseGummy.value then
				data.showcaseGummy = item
			end

			-- Check secret recipe discovery
			if item.recipeId and not data.discoveredRecipes[item.recipeId] then
				data.discoveredRecipes[item.recipeId] = true
				codexCount += 1
				local recipe = GummyCatalog.getSecretRecipeById(item.recipeId)
				if recipe then
					data.coins += recipe.discoveryRewardCoins
					data.totalEarned += recipe.discoveryRewardCoins
					data.sugarStars += recipe.discoveryRewardStars
					table.insert(newRecipes, recipe)
				end
			end
		end
	end

	local chargeGain = 14 + actualCount * 3
	local triggeredFever = PlayerState.addSugarRushCharge(data, chargeGain, now)

	return {
		ok = true,
		crafted = crafted,
		newRecipes = newRecipes,
		triggeredFever = triggeredFever,
		trimmedCount = trimmedCount,
	}
end

local function findInventoryIndex(data: PlayerData, gummyId: number): number?
	for i, item in data.inventory do
		if item.id == gummyId then
			return i
		end
	end
	return nil
end

function PlayerState.toggleFavorite(data: PlayerData, gummyId: number): ActionResult
	local index = findInventoryIndex(data, gummyId)
	if not index then
		return { ok = false, reason = "Gummy not found" }
	end
	data.inventory[index].favorite = not data.inventory[index].favorite
	return { ok = true }
end

function PlayerState.setShowcase(data: PlayerData, gummyId: number): ActionResult
	local index = findInventoryIndex(data, gummyId)
	if not index then
		return { ok = false, reason = "Gummy not found" }
	end
	data.showcaseGummy = data.inventory[index]
	return { ok = true }
end

function PlayerState.sellGummy(data: PlayerData, gummyId: number): ActionResult
	local index = findInventoryIndex(data, gummyId)
	if not index then
		return { ok = false, reason = "Gummy not found" }
	end
	local item = data.inventory[index]
	if item.favorite then
		return { ok = false, reason = "Unfavorite this gummy before selling it." }
	end
	table.remove(data.inventory, index)
	data.coins += item.value
	data.totalEarned += item.value
	return { ok = true, coinsDelta = item.value, soldCount = 1 }
end

function PlayerState.sellAll(data: PlayerData): ActionResult
	local kept: { GummyCrafting.GummyItem } = {}
	local earned = 0
	local soldCount = 0

	for _, item in data.inventory do
		if item.favorite then
			table.insert(kept, item)
		else
			earned += item.value
			soldCount += 1
		end
	end

	if soldCount == 0 then
		return { ok = false, reason = "No unfavorited gummies to sell." }
	end

	data.inventory = kept
	data.coins += earned
	data.totalEarned += earned
	return { ok = true, coinsDelta = earned, soldCount = soldCount }
end

function PlayerState.eatGummy(data: PlayerData, gummyId: number, now: number): ActionResult
	local index = findInventoryIndex(data, gummyId)
	if not index then
		return { ok = false, reason = "Gummy not found" }
	end
	local item = data.inventory[index]
	if item.favorite then
		return { ok = false, reason = "Unfavorite this gummy before eating it." }
	end

	local flavor = GummyCatalog.getFlavor(item.flavorId)
	if not flavor then
		return { ok = false, reason = "Unknown flavor" }
	end

	table.remove(data.inventory, index)

	local rarity = GummyCatalog.getRarity(item.rarityId)
	local extraSeconds = if rarity then (rarity.rank - 1) * 5 else 0
	local buff: ActiveBuff = {
		buffType = flavor.buffType,
		label = flavor.buffLabel,
		expiresAt = now + GummyCatalog.BUFF_DURATION + extraSeconds,
	}
	data.activeBuff = buff
	PlayerState.addSugarRushCharge(data, 10, now)

	return { ok = true, buff = buff }
end

function PlayerState.fulfillOrder(
	data: PlayerData,
	orderId: number,
	gummyId: number,
	now: number,
	rng: OrderSystem.RandomFn?
): ActionResult
	local orderIndex: number? = nil
	for i, order in data.orders do
		if order.id == orderId then
			orderIndex = i
			break
		end
	end
	if not orderIndex then
		return { ok = false, reason = "Order expired or not found" }
	end

	local itemIndex = findInventoryIndex(data, gummyId)
	if not itemIndex then
		return { ok = false, reason = "Gummy not found in jar" }
	end

	local order = data.orders[orderIndex]
	local gummy = data.inventory[itemIndex]
	if not OrderSystem.matchesOrder(order, gummy) then
		return { ok = false, reason = "That gummy does not match the customer's order!" }
	end

	table.remove(data.inventory, itemIndex)
	table.remove(data.orders, orderIndex)

	data.orderStreak += 1
	local coins, stars = OrderSystem.calculatePayout(order, gummy, data.orderStreak)
	if PlayerState.isSugarRushActive(data, now) then
		coins *= 2
	end

	data.coins += coins
	data.totalEarned += coins
	data.sugarStars += stars
	PlayerState.addSugarRushCharge(data, 22, now)
	PlayerState.refillOrders(data, rng)

	return {
		ok = true,
		coinsDelta = coins,
		starsDelta = stars,
	}
end

function PlayerState.buyUnlock(data: PlayerData, category: string, id: string): ActionResult
	if category == "Flavor" then
		local def = GummyCatalog.getFlavor(id)
		if not def then
			return { ok = false, reason = "Unknown flavor" }
		end
		if data.unlockedFlavors[id] then
			return { ok = false, reason = "Already unlocked" }
		end
		if data.coins < def.unlockCost then
			return { ok = false, reason = "Not enough Coins" }
		end
		data.coins -= def.unlockCost
		data.unlockedFlavors[id] = true
		data.selectedFlavorId = id
		return { ok = true, coinsDelta = -def.unlockCost }
	elseif category == "Mold" then
		local def = GummyCatalog.getMold(id)
		if not def then
			return { ok = false, reason = "Unknown mold" }
		end
		if data.unlockedMolds[id] then
			return { ok = false, reason = "Already unlocked" }
		end
		if data.coins < def.unlockCost then
			return { ok = false, reason = "Not enough Coins" }
		end
		data.coins -= def.unlockCost
		data.unlockedMolds[id] = true
		data.selectedMoldId = id
		return { ok = true, coinsDelta = -def.unlockCost }
	elseif category == "Coating" then
		local def = GummyCatalog.getCoating(id)
		if not def then
			return { ok = false, reason = "Unknown coating" }
		end
		if data.unlockedCoatings[id] then
			return { ok = false, reason = "Already unlocked" }
		end
		if data.coins < def.unlockCost then
			return { ok = false, reason = "Not enough Coins" }
		end
		data.coins -= def.unlockCost
		data.unlockedCoatings[id] = true
		data.selectedCoatingId = id
		return { ok = true, coinsDelta = -def.unlockCost }
	end

	return { ok = false, reason = "Invalid unlock category" }
end

function PlayerState.buyUpgrade(data: PlayerData, upgradeId: GummyCatalog.UpgradeId): ActionResult
	local currentLevel = data.upgrades[upgradeId] or 0
	local cost = GummyCatalog.getUpgradeCost(upgradeId, currentLevel)
	if not cost then
		return { ok = false, reason = "Already at max level!" }
	end
	if data.coins < cost then
		return { ok = false, reason = "Not enough Coins" }
	end

	data.coins -= cost
	data.upgrades[upgradeId] = currentLevel + 1
	return { ok = true, coinsDelta = -cost }
end

function PlayerState.performRebirth(data: PlayerData, rng: OrderSystem.RandomFn?): ActionResult
	local cost = GummyCatalog.getRebirthCost(data.rebirths)
	if data.coins < cost then
		return { ok = false, reason = `Need {cost} Coins to Rebirth!` }
	end

	data.rebirths += 1
	data.coins = 50 + data.rebirths * 100
	data.orderStreak = 0
	data.sugarRushCharge = 0
	data.sugarRushEndsAt = 0
	data.selectedFlavorId = "strawberry"
	data.selectedMoldId = "bear"
	data.selectedCoatingId = "none"
	data.unlockedFlavors = { strawberry = true }
	data.unlockedMolds = { bear = true }
	data.unlockedCoatings = { none = true }
	data.upgrades = {
		VatSize = 0,
		PrecisionMixer = 0,
		TurboChiller = 0,
		MegaJar = 0,
		AutoChef = 0,
	}
	data.inventory = {}
	data.orders = {}
	data.activeBuff = nil
	-- Keep discoveredRecipes, sugarStars, totalCrafted, totalEarned, showcaseGummy!
	PlayerState.refillOrders(data, rng)

	return { ok = true, starsDelta = 25 }
end

function PlayerState.serialize(data: PlayerData): { [string]: any }
	return {
		coins = data.coins,
		sugarStars = data.sugarStars,
		totalCrafted = data.totalCrafted,
		totalEarned = data.totalEarned,
		rebirths = data.rebirths,
		orderStreak = data.orderStreak,
		nextItemId = data.nextItemId,
		selectedFlavorId = data.selectedFlavorId,
		selectedMoldId = data.selectedMoldId,
		selectedCoatingId = data.selectedCoatingId,
		unlockedFlavors = data.unlockedFlavors,
		unlockedMolds = data.unlockedMolds,
		unlockedCoatings = data.unlockedCoatings,
		upgrades = data.upgrades,
		discoveredRecipes = data.discoveredRecipes,
		inventory = data.inventory,
		showcaseGummy = data.showcaseGummy,
	}
end

function PlayerState.deserialize(raw: any, rng: OrderSystem.RandomFn?): PlayerData
	local data = PlayerState.createDefault(rng)
	if type(raw) ~= "table" then
		return data
	end

	if type(raw.coins) == "number" and raw.coins >= 0 then
		data.coins = math.floor(raw.coins)
	end
	if type(raw.sugarStars) == "number" and raw.sugarStars >= 0 then
		data.sugarStars = math.floor(raw.sugarStars)
	end
	if type(raw.totalCrafted) == "number" and raw.totalCrafted >= 0 then
		data.totalCrafted = math.floor(raw.totalCrafted)
	end
	if type(raw.totalEarned) == "number" and raw.totalEarned >= 0 then
		data.totalEarned = math.floor(raw.totalEarned)
	end
	if type(raw.rebirths) == "number" and raw.rebirths >= 0 then
		data.rebirths = math.floor(raw.rebirths)
	end
	if type(raw.orderStreak) == "number" and raw.orderStreak >= 0 then
		data.orderStreak = math.floor(raw.orderStreak)
	end
	if type(raw.nextItemId) == "number" and raw.nextItemId >= 1 then
		data.nextItemId = math.floor(raw.nextItemId)
	end

	if type(raw.unlockedFlavors) == "table" then
		for id, unlocked in raw.unlockedFlavors do
			if unlocked == true and GummyCatalog.getFlavor(id) then
				data.unlockedFlavors[id] = true
			end
		end
	end
	if type(raw.unlockedMolds) == "table" then
		for id, unlocked in raw.unlockedMolds do
			if unlocked == true and GummyCatalog.getMold(id) then
				data.unlockedMolds[id] = true
			end
		end
	end
	if type(raw.unlockedCoatings) == "table" then
		for id, unlocked in raw.unlockedCoatings do
			if unlocked == true and GummyCatalog.getCoating(id) then
				data.unlockedCoatings[id] = true
			end
		end
	end

	if type(raw.selectedFlavorId) == "string" and data.unlockedFlavors[raw.selectedFlavorId] then
		data.selectedFlavorId = raw.selectedFlavorId
	end
	if type(raw.selectedMoldId) == "string" and data.unlockedMolds[raw.selectedMoldId] then
		data.selectedMoldId = raw.selectedMoldId
	end
	if type(raw.selectedCoatingId) == "string" and data.unlockedCoatings[raw.selectedCoatingId] then
		data.selectedCoatingId = raw.selectedCoatingId
	end

	if type(raw.upgrades) == "table" then
		for _, def in GummyCatalog.UPGRADES do
			local savedLevel = raw.upgrades[def.id]
			if type(savedLevel) == "number" then
				data.upgrades[def.id] = math.clamp(math.floor(savedLevel), 0, def.maxLevel)
			end
		end
	end

	if type(raw.discoveredRecipes) == "table" then
		for id, found in raw.discoveredRecipes do
			if found == true and GummyCatalog.getSecretRecipeById(id) then
				data.discoveredRecipes[id] = true
			end
		end
	end

	if type(raw.inventory) == "table" then
		local cap = PlayerState.getJarCapacity(data)
		for _, item in raw.inventory do
			if #data.inventory >= cap then
				break
			end
			if
				type(item) == "table"
				and type(item.id) == "number"
				and type(item.displayName) == "string"
				and type(item.flavorId) == "string"
				and GummyCatalog.getFlavor(item.flavorId)
				and type(item.moldId) == "string"
				and GummyCatalog.getMold(item.moldId)
				and type(item.coatingId) == "string"
				and GummyCatalog.getCoating(item.coatingId)
				and type(item.rarityId) == "string"
				and GummyCatalog.getRarity(item.rarityId)
				and type(item.value) == "number"
			then
				table.insert(data.inventory, {
					id = math.floor(item.id),
					displayName = item.displayName,
					flavorId = item.flavorId,
					moldId = item.moldId,
					coatingId = item.coatingId,
					rarityId = item.rarityId,
					mutationId = if type(item.mutationId) == "string"
							and GummyCatalog.getMutation(item.mutationId)
						then item.mutationId
						else nil,
					recipeId = if type(item.recipeId) == "string"
							and GummyCatalog.getSecretRecipeById(item.recipeId)
						then item.recipeId
						else nil,
					weightGrams = if type(item.weightGrams) == "number"
						then math.floor(item.weightGrams)
						else 30,
					sizeLabel = if type(item.sizeLabel) == "string"
						then item.sizeLabel
						else "Regular",
					sizeMultiplier = if type(item.sizeMultiplier) == "number"
						then item.sizeMultiplier
						else 1.0,
					qualityScore = if type(item.qualityScore) == "number"
						then math.floor(item.qualityScore)
						else 50,
					value = math.max(1, math.floor(item.value)),
					favorite = item.favorite == true,
					craftedAt = if type(item.craftedAt) == "number" then item.craftedAt else 0,
				})
				if item.id >= data.nextItemId then
					data.nextItemId = math.floor(item.id) + 1
				end
			end
		end
	end

	if type(raw.showcaseGummy) == "table" and type(raw.showcaseGummy.flavorId) == "string" then
		local s = raw.showcaseGummy
		if
			GummyCatalog.getFlavor(s.flavorId)
			and GummyCatalog.getMold(s.moldId)
			and GummyCatalog.getCoating(s.coatingId)
		then
			data.showcaseGummy = {
				id = if type(s.id) == "number" then math.floor(s.id) else 0,
				displayName = if type(s.displayName) == "string"
					then s.displayName
					else "Showcase Gummy",
				flavorId = s.flavorId,
				moldId = s.moldId,
				coatingId = s.coatingId,
				rarityId = if type(s.rarityId) == "string"
						and GummyCatalog.getRarity(s.rarityId)
					then s.rarityId
					else "common",
				mutationId = if type(s.mutationId) == "string"
						and GummyCatalog.getMutation(s.mutationId)
					then s.mutationId
					else nil,
				recipeId = if type(s.recipeId) == "string"
						and GummyCatalog.getSecretRecipeById(s.recipeId)
					then s.recipeId
					else nil,
				weightGrams = if type(s.weightGrams) == "number"
					then math.floor(s.weightGrams)
					else 30,
				sizeLabel = if type(s.sizeLabel) == "string" then s.sizeLabel else "Regular",
				sizeMultiplier = if type(s.sizeMultiplier) == "number"
					then s.sizeMultiplier
					else 1.0,
				qualityScore = if type(s.qualityScore) == "number"
					then math.floor(s.qualityScore)
					else 50,
				value = if type(s.value) == "number" then math.max(1, math.floor(s.value)) else 10,
				favorite = false,
				craftedAt = 0,
			}
		end
	end

	data.orders = {}
	PlayerState.refillOrders(data, rng)

	return data
end

return PlayerState
