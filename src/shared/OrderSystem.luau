--!strict

local GummyCatalog = require("./GummyCatalog")
local GummyCrafting = require("./GummyCrafting")

export type CustomerOrder = {
	id: number,
	customerName: string,
	customerColor: GummyCatalog.RGB,
	promptText: string,
	requiredFlavorId: string?,
	requiredMoldId: string?,
	requiredCoatingId: string?,
	minRarityRank: number,
	requireMutation: boolean,
	bonusMultiplier: number,
	starReward: number,
}

export type RandomFn = () -> number

local OrderSystem = {}

local CUSTOMERS = {
	{ name = "Chef Sprinkles", color = { r = 255, g = 112, b = 166 } },
	{ name = "Captain Berry", color = { r = 74, g = 196, b = 255 } },
	{ name = "Professor Fizzy", color = { r = 175, g = 104, b = 255 } },
	{ name = "Sunny Jellybean", color = { r = 255, g = 196, b = 54 } },
	{ name = "DJ Sourdrop", color = { r = 104, g = 238, b = 122 } },
	{ name = "Princess Glaze", color = { r = 255, g = 148, b = 224 } },
}

local function pickRandom<T>(list: { T }, rng: RandomFn): T
	local index = math.clamp(math.floor(rng() * #list) + 1, 1, #list)
	return list[index]
end

function OrderSystem.generateOrder(
	orderId: number,
	unlockedFlavors: { [string]: boolean },
	unlockedMolds: { [string]: boolean },
	unlockedCoatings: { [string]: boolean },
	rngOverride: RandomFn?
): CustomerOrder
	local rng: RandomFn = rngOverride or function(): number
		return math.random()
	end

	local flavors: { GummyCatalog.FlavorDef } = {}
	for _, f in GummyCatalog.FLAVORS do
		if unlockedFlavors[f.id] then
			table.insert(flavors, f)
		end
	end
	if #flavors == 0 then
		table.insert(flavors, GummyCatalog.FLAVORS[1])
	end

	local molds: { GummyCatalog.MoldDef } = {}
	for _, m in GummyCatalog.MOLDS do
		if unlockedMolds[m.id] then
			table.insert(molds, m)
		end
	end
	if #molds == 0 then
		table.insert(molds, GummyCatalog.MOLDS[1])
	end

	local coatings: { GummyCatalog.CoatingDef } = {}
	for _, c in GummyCatalog.COATINGS do
		if unlockedCoatings[c.id] and c.id ~= "none" then
			table.insert(coatings, c)
		end
	end

	local customer = pickRandom(CUSTOMERS, rng)
	local chosenFlavor = pickRandom(flavors, rng)
	local chosenMold = pickRandom(molds, rng)

	local roll = rng()
	local requiredFlavorId: string? = chosenFlavor.id
	local requiredMoldId: string? = nil
	local requiredCoatingId: string? = nil
	local minRarityRank = 1
	local requireMutation = false
	local bonusMultiplier = 1.75
	local starReward = 2
	local promptText = ""

	if #coatings > 0 and roll > 0.68 then
		local chosenCoating = pickRandom(coatings, rng)
		requiredMoldId = chosenMold.id
		requiredCoatingId = chosenCoating.id
		bonusMultiplier = 2.6
		starReward = 5
		promptText = `I crave a {chosenFlavor.name} {chosenMold.name} with {chosenCoating.name}!`
	elseif roll > 0.42 then
		requiredMoldId = chosenMold.id
		minRarityRank = 2
		bonusMultiplier = 2.2
		starReward = 4
		promptText = `Make me a Tasty+ {chosenFlavor.name} {chosenMold.name}!`
	elseif roll > 0.2 then
		requiredFlavorId = nil
		requireMutation = true
		bonusMultiplier = 2.8
		starReward = 6
		promptText = "Surprise me with ANY Mutated gummy!"
	else
		minRarityRank = 2
		bonusMultiplier = 1.85
		starReward = 3
		promptText = `Bring me a Tasty+ {chosenFlavor.name} gummy!`
	end

	return {
		id = orderId,
		customerName = customer.name,
		customerColor = customer.color,
		promptText = promptText,
		requiredFlavorId = requiredFlavorId,
		requiredMoldId = requiredMoldId,
		requiredCoatingId = requiredCoatingId,
		minRarityRank = minRarityRank,
		requireMutation = requireMutation,
		bonusMultiplier = bonusMultiplier,
		starReward = starReward,
	}
end

function OrderSystem.matchesOrder(order: CustomerOrder, gummy: GummyCrafting.GummyItem): boolean
	if order.requiredFlavorId and gummy.flavorId ~= order.requiredFlavorId then
		return false
	end
	if order.requiredMoldId and gummy.moldId ~= order.requiredMoldId then
		return false
	end
	if order.requiredCoatingId and gummy.coatingId ~= order.requiredCoatingId then
		return false
	end
	if order.requireMutation and gummy.mutationId == nil then
		return false
	end
	local rarity = GummyCatalog.getRarity(gummy.rarityId)
	local rank = if rarity then rarity.rank else 1
	if rank < order.minRarityRank then
		return false
	end
	return true
end

function OrderSystem.calculatePayout(
	order: CustomerOrder,
	gummy: GummyCrafting.GummyItem,
	currentStreak: number
): (number, number)
	local streakMultiplier = 1.0 + math.min(currentStreak, 10) * 0.1
	local coins =
		math.max(1, math.floor(gummy.value * order.bonusMultiplier * streakMultiplier + 0.5))
	local stars = order.starReward + math.floor(math.min(currentStreak, 10) / 3)
	return coins, stars
end

return OrderSystem
