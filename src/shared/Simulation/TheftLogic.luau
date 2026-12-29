--!strict

local FoodConfig = require("../Config/FoodConfig")
local SpeciesConfig = require("../Config/SpeciesConfig")
local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3
export type FoodId = FoodConfig.FoodId
export type FoodDef = FoodConfig.FoodDef
export type SpeciesId = SpeciesConfig.SpeciesId

export type StashTemplate = {
	title: string,
	rumorText: string,
	items: { FoodId },
	completionBonus: number,
}

export type TotemDef = {
	speciesId: SpeciesId,
	totemName: string,
	habitatLabel: string,
	wrongSpeciesHint: string,
	beaconColor: { r: number, g: number, b: number },
	stashes: { StashTemplate },
}

export type TheftScoreResult = {
	points: number,
	multiplier: number,
	headline: string,
	isHotHumanTheft: boolean,
}

export type StashOffer = {
	speciesId: SpeciesId,
	title: string,
	rumorText: string,
	targetPos: Vec3,
	items: { FoodId },
	completionBonus: number,
}

local TheftLogic = {}

TheftLogic.PICKPOCKET_RADIUS = 18.0 -- 3.0x points: snatching right out of a human's personal space!
TheftLogic.HUMAN_WITNESS_RADIUS = 46.0 -- 2.0x points: brazen theft near a watching human
TheftLogic.STASH_ITEM_BONUS = 75 -- Bonus per item stolen from a totem-tipped stash

TheftLogic.TOTEMS = {
	Pigeon = {
		speciesId = "Pigeon",
		totemName = "Rooftop Birdseed Pile",
		habitatLabel = "Rooftop Ledge",
		wrongSpeciesHint = "A spilled rooftop birdseed pile—only Pigeons understand the flock's crumbs-and-seed gossip!",
		beaconColor = { r = 162, g = 214, b = 255 },
		stashes = {
			{
				title = "Unattended Bench Lunch",
				rumorText = "The flock coos of a careless human who left sandwiches and fries on a park promenade!",
				items = { "Sandwich", "FrenchFry", "FrenchFry", "Crumb" },
				completionBonus = 220,
			},
			{
				title = "Hot Dog Cart Spill",
				rumorText = "Word on the parapet: a street vendor dropped hot dogs and buns near the plaza curb!",
				items = { "HotDog", "HotDog", "FrenchFry", "Crumb" },
				completionBonus = 250,
			},
			{
				title = "Bistro Breadbasket Raid",
				rumorText = "Coo-roo! An outdoor cafe table is loaded with fresh chips, fries, and deli crusts!",
				items = { "BagOfChips", "Sandwich", "FrenchFry", "Crumb" },
				completionBonus = 240,
			},
		},
	},

	Crow = {
		speciesId = "Crow",
		totemName = "Shiny Trinket Hoard",
		habitatLabel = "High Cornice",
		wrongSpeciesHint = "A gleaming ring of bottle caps and keys—only Crows can read the murder's treasure map!",
		beaconColor = { r = 216, g = 176, b = 255 },
		stashes = {
			{
				title = "Vendor's Keys & Foil Chips",
				rumorText = "CAW! A distracted vendor left gleaming keys, crinkly foil chip bags, and a hot dog unguarded!",
				items = { "ShinyKey", "BagOfChips", "BagOfChips", "HotDog" },
				completionBonus = 280,
			},
			{
				title = "Patio Shinies & Deli Club",
				rumorText = "The murder spotted shiny keys beside a stacked deli sandwich and fries!",
				items = { "ShinyKey", "Sandwich", "FrenchFry", "FrenchFry" },
				completionBonus = 270,
			},
		},
	},

	Hawk = {
		speciesId = "Hawk",
		totemName = "Skyscraper Eyrie Roost",
		habitatLabel = "Tower Summit",
		wrongSpeciesHint = "A windswept raptor eyrie high atop the tower—only Hawks command this hunting vantage!",
		beaconColor = { r = 255, g = 164, b = 88 },
		stashes = {
			{
				title = "Plaza Banquet Drop",
				rumorText = "From the thermals above: humans laid out a heavy pizza and hot dogs in an open clearing!",
				items = { "WholePizza", "HotDog", "HotDog" },
				completionBonus = 340,
			},
			{
				title = "Picnic Feast Exposed",
				rumorText = "Sharp eyes spot an exposed deli feast—heavy sandwiches and hot dogs ripe for a stooping snatch!",
				items = { "Sandwich", "Sandwich", "HotDog" },
				completionBonus = 310,
			},
		},
	},

	Squirrel = {
		speciesId = "Squirrel",
		totemName = "Ancient Tree Acorn Nook",
		habitatLabel = "Giant Oak Hollow",
		wrongSpeciesHint = "A mossy oak knot-hole packed with acorns—only Squirrels know these canopy scent trails!",
		beaconColor = { r = 138, g = 242, b = 128 },
		stashes = {
			{
				title = "Mother-Lode Acorn & Picnic Stash",
				rumorText = "Chkk-chkk! A bumper drop of prime acorns and an open picnic snack bag awaits near the park roots!",
				items = { "Acorn", "Acorn", "Acorn", "BagOfChips", "Sandwich" },
				completionBonus = 260,
			},
			{
				title = "Grove Forager's Jackpot",
				rumorText = "Scent on the bark points to fallen acorns, fries, and a fresh sandwich beneath the boughs!",
				items = { "Acorn", "Acorn", "Sandwich", "FrenchFry" },
				completionBonus = 240,
			},
		},
	},

	Raccoon = {
		speciesId = "Raccoon",
		totemName = "King Trash-Can Dumpster Shrine",
		habitatLabel = "Back Alley",
		wrongSpeciesHint = "An overflowing alley dumpster shrine—only Raccoons know the night-shift heist routes!",
		beaconColor = { r = 255, g = 208, b = 92 },
		stashes = {
			{
				title = "Back-Door Pizzeria Haul",
				rumorText = "Chitter! Somebody left an entire hot pizza, a deli sandwich, and a hot dog outside!",
				items = { "WholePizza", "Sandwich", "HotDog" },
				completionBonus = 350,
			},
			{
				title = "Caterer's Curbside Jackpot",
				rumorText = "Heavy loot alert: a whole pizza and two crinkly bags of chips sitting ripe for a bandit!",
				items = { "WholePizza", "BagOfChips", "BagOfChips" },
				completionBonus = 330,
			},
		},
	},

	Rat = {
		speciesId = "Rat",
		totemName = "Sewer Crumb & Cheese Altar",
		habitatLabel = "Sewer Alcove",
		wrongSpeciesHint = "A candle-lit sewer alcove—only Rats understand the subterranean tunnel whispers!",
		beaconColor = { r = 255, g = 148, b = 178 },
		stashes = {
			{
				title = "Curbside Diner Spill",
				rumorText = "Squeak! Right up through the storm drains: humans dropped fries, bread, and a sandwich on the street!",
				items = { "Sandwich", "FrenchFry", "FrenchFry", "Crumb", "Crumb" },
				completionBonus = 250,
			},
			{
				title = "Sidewalk Hot Dog & Chips",
				rumorText = "Tunnel vibrations report a dropped hot dog, chips, and fries near a storm grate!",
				items = { "HotDog", "BagOfChips", "FrenchFry", "Crumb" },
				completionBonus = 260,
			},
		},
	},
} :: { [SpeciesId]: TotemDef }

function TheftLogic.getTotemDef(speciesId: SpeciesId): TotemDef
	return TheftLogic.TOTEMS[speciesId]
end

function TheftLogic.canUseTotem(
	playerSpecies: SpeciesId,
	totemSpecies: SpeciesId
): (boolean, string)
	local def = TheftLogic.TOTEMS[totemSpecies]
	if playerSpecies ~= totemSpecies then
		return false, def.wrongSpeciesHint
	end
	return true, `Consulted {def.totemName}!`
end

function TheftLogic.computeTheftScore(
	foodDef: FoodDef,
	nearestHumanDist: number,
	isHumanFood: boolean,
	isQuestStashItem: boolean,
	isShinyCollector: boolean
): TheftScoreResult
	local base = foodDef.theftPoints
	if isShinyCollector and foodDef.isShiny then
		base = math.floor(base * 1.35 + 0.5)
	end

	local mult = 1.0
	local headline = `Stole {foodDef.displayName}`
	local isHot = false

	if nearestHumanDist <= TheftLogic.PICKPOCKET_RADIUS then
		mult = 3.0
		isHot = true
		headline = `DARING HUMAN THEFT (3x)! Snatched {foodDef.displayName} right from a Human!`
	elseif nearestHumanDist <= TheftLogic.HUMAN_WITNESS_RADIUS or isHumanFood then
		mult = 2.0
		isHot = true
		headline = `HUMAN FOOD THEFT (2x)! Stole {foodDef.displayName}!`
	end

	local points = math.floor(base * mult + 0.5)
	if isQuestStashItem then
		points += TheftLogic.STASH_ITEM_BONUS
		headline = `STASH RAID! +{points} ({foodDef.displayName})`
	else
		headline = `+{points} {headline}`
	end

	return {
		points = points,
		multiplier = mult,
		headline = headline,
		isHotHumanTheft = isHot,
	}
end

-- Computes a clean eating / extraction bonus (~50% of base theft value) when consuming stolen food safely
function TheftLogic.computeEatBonus(foodDef: FoodDef): number
	return math.max(10, math.floor(foodDef.theftPoints * 0.5 + 0.5))
end

-- Deterministically picks a themed stash offer 220..440 studs away from the consulted totem
function TheftLogic.generateStashOffer(
	speciesId: SpeciesId,
	totemPos: Vec3,
	questNonce: number
): StashOffer
	local def = TheftLogic.TOTEMS[speciesId]
	local idx = (math.abs(questNonce) % #def.stashes) + 1
	local template = def.stashes[idx]

	local angle = ((questNonce * 1.6180339) % 1.0) * math.pi * 2
	local dist = 230 + (math.abs(questNonce * 73) % 190) -- 230 .. 420 studs away!
	local targetX = totemPos.x + math.cos(angle) * dist
	local targetZ = totemPos.z + math.sin(angle) * dist

	return {
		speciesId = speciesId,
		title = template.title,
		rumorText = template.rumorText,
		targetPos = Vec3.new(targetX, 1.5, targetZ),
		items = template.items,
		completionBonus = template.completionBonus,
	}
end

return TheftLogic
