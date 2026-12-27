--!strict

export type RGB = {
	r: number,
	g: number,
	b: number,
}

export type BuffType = "Speed" | "Jump" | "Luck" | "Value" | "Rainbow"

export type FlavorDef = {
	id: string,
	name: string,
	description: string,
	color: RGB,
	accentColor: RGB,
	baseValue: number,
	unlockCost: number,
	orderWeight: number,
	buffType: BuffType,
	buffLabel: string,
}

export type MoldDef = {
	id: string,
	name: string,
	description: string,
	valueMultiplier: number,
	unlockCost: number,
	sizeScale: number,
}

export type CoatingDef = {
	id: string,
	name: string,
	description: string,
	valueMultiplier: number,
	luckBonus: number,
	unlockCost: number,
	particleColor: RGB,
}

export type RarityDef = {
	id: string,
	name: string,
	minScore: number,
	valueMultiplier: number,
	color: RGB,
	rank: number,
}

export type MutationDef = {
	id: string,
	name: string,
	chance: number,
	valueMultiplier: number,
	color: RGB,
}

export type SecretRecipeDef = {
	id: string,
	name: string,
	flavorId: string,
	moldId: string,
	coatingId: string,
	bonusMultiplier: number,
	discoveryRewardCoins: number,
	discoveryRewardStars: number,
	tagline: string,
}

export type UpgradeId = "VatSize" | "PrecisionMixer" | "TurboChiller" | "MegaJar" | "AutoChef"

export type UpgradeDef = {
	id: UpgradeId,
	name: string,
	description: string,
	maxLevel: number,
	baseCost: number,
	costScale: number,
}

local GummyCatalog = {}

GummyCatalog.FLAVORS = {
	{
		id = "strawberry",
		name = "Ruby Strawberry",
		description = "Classic sweet red berry chew.",
		color = { r = 255, g = 71, b = 111 },
		accentColor = { r = 255, g = 166, b = 188 },
		baseValue = 12,
		unlockCost = 0,
		orderWeight = 10,
		buffType = "Speed",
		buffLabel = "+30% Sugar Zoom",
	},
	{
		id = "blue_razz",
		name = "Electric Blue Razz",
		description = "Zingy neon blue raspberry splash.",
		color = { r = 46, g = 184, b = 255 },
		accentColor = { r = 160, g = 232, b = 255 },
		baseValue = 22,
		unlockCost = 75,
		orderWeight = 10,
		buffType = "Jump",
		buffLabel = "+40% Gummy Bounce",
	},
	{
		id = "sour_apple",
		name = "Nuclear Sour Apple",
		description = "Tart bright green pucker blast.",
		color = { r = 82, g = 235, b = 98 },
		accentColor = { r = 185, g = 255, b = 160 },
		baseValue = 38,
		unlockCost = 220,
		orderWeight = 9,
		buffType = "Speed",
		buffLabel = "+40% Hyper Sprint",
	},
	{
		id = "mango_tango",
		name = "Sunny Mango Tango",
		description = "Tropical sunset peach-mango nectar.",
		color = { r = 255, g = 168, b = 46 },
		accentColor = { r = 255, g = 224, b = 130 },
		baseValue = 65,
		unlockCost = 520,
		orderWeight = 8,
		buffType = "Value",
		buffLabel = "+25% Sell Bonus",
	},
	{
		id = "grape_fizz",
		name = "Midnight Grape Fizz",
		description = "Velvety purple soda pop burst.",
		color = { r = 164, g = 74, b = 255 },
		accentColor = { r = 220, g = 170, b = 255 },
		baseValue = 110,
		unlockCost = 1200,
		orderWeight = 7,
		buffType = "Luck",
		buffLabel = "+35% Mutation Luck",
	},
	{
		id = "cosmic_berry",
		name = "Cosmic Nebula Berry",
		description = "Swirling starlight gelatin from outer space.",
		color = { r = 64, g = 92, b = 255 },
		accentColor = { r = 255, g = 110, b = 235 },
		baseValue = 195,
		unlockCost = 2800,
		orderWeight = 6,
		buffType = "Jump",
		buffLabel = "Low-Gravity Bounce",
	},
	{
		id = "golden_honey",
		name = "Royal Golden Honey",
		description = "Liquid sunshine spun with honeycomb.",
		color = { r = 255, g = 209, b = 46 },
		accentColor = { r = 255, g = 248, b = 186 },
		baseValue = 340,
		unlockCost = 6500,
		orderWeight = 5,
		buffType = "Value",
		buffLabel = "+50% Golden Sales",
	},
	{
		id = "rainbow_prism",
		name = "Rainbow Prism",
		description = "Every flavor in the universe harmonized.",
		color = { r = 255, g = 92, b = 214 },
		accentColor = { r = 102, g = 255, b = 235 },
		baseValue = 620,
		unlockCost = 15000,
		orderWeight = 4,
		buffType = "Rainbow",
		buffLabel = "ALL SUGAR BUFFS!",
	},
} :: { FlavorDef }

GummyCatalog.MOLDS = {
	{
		id = "bear",
		name = "Gummy Bear",
		description = "The iconic cuddly chewy classic.",
		valueMultiplier = 1.0,
		unlockCost = 0,
		sizeScale = 1.0,
	},
	{
		id = "worm",
		name = "Wiggly Worm",
		description = "Long, curvy, double-tone noodle.",
		valueMultiplier = 1.25,
		unlockCost = 90,
		sizeScale = 1.05,
	},
	{
		id = "shark",
		name = "Bluefin Shark",
		description = "Sleek finned ocean chomper.",
		valueMultiplier = 1.6,
		unlockCost = 320,
		sizeScale = 1.15,
	},
	{
		id = "star",
		name = "Supernova Star",
		description = "Five-pointed sparkling treat.",
		valueMultiplier = 2.0,
		unlockCost = 900,
		sizeScale = 1.15,
	},
	{
		id = "dino",
		name = "Gummy T-Rex",
		description = "Prehistoric stompy gelatin legend.",
		valueMultiplier = 2.6,
		unlockCost = 2400,
		sizeScale = 1.25,
	},
	{
		id = "crown",
		name = "Royal Crown",
		description = "Jeweled confection fit for candy royalty.",
		valueMultiplier = 3.5,
		unlockCost = 6000,
		sizeScale = 1.25,
	},
	{
		id = "mega_bear",
		name = "Colossal Mega-Bear",
		description = "An absurdly huge showstopper bear.",
		valueMultiplier = 5.0,
		unlockCost = 14000,
		sizeScale = 1.55,
	},
} :: { MoldDef }

GummyCatalog.COATINGS = {
	{
		id = "none",
		name = "Glossy Glaze",
		description = "Pure mirror-shine naked jelly.",
		valueMultiplier = 1.0,
		luckBonus = 0,
		unlockCost = 0,
		particleColor = { r = 255, g = 255, b = 255 },
	},
	{
		id = "sour_sugar",
		name = "Sour Sugar Crystals",
		description = "Sparkling tangy crystals that make you grin.",
		valueMultiplier = 1.35,
		luckBonus = 0.05,
		unlockCost = 140,
		particleColor = { r = 230, g = 255, b = 150 },
	},
	{
		id = "fizzy_pop",
		name = "Fizzy Pop Dust",
		description = "Crackling soda-pop stardust.",
		valueMultiplier = 1.75,
		luckBonus = 0.12,
		unlockCost = 680,
		particleColor = { r = 135, g = 225, b = 255 },
	},
	{
		id = "chill_frost",
		name = "Arctic Chill Frost",
		description = "Crystalline mint frost that glows cool blue.",
		valueMultiplier = 2.35,
		luckBonus = 0.2,
		unlockCost = 2200,
		particleColor = { r = 180, g = 245, b = 255 },
	},
	{
		id = "gold_leaf",
		name = "24K Edible Gold Leaf",
		description = "Shimmering luxury gold flakes.",
		valueMultiplier = 3.4,
		luckBonus = 0.35,
		unlockCost = 7500,
		particleColor = { r = 255, g = 220, b = 75 },
	},
} :: { CoatingDef }

GummyCatalog.RARITIES = {
	{
		id = "common",
		name = "Chewy",
		minScore = 0,
		valueMultiplier = 1.0,
		color = { r = 190, g = 205, b = 220 },
		rank = 1,
	},
	{
		id = "tasty",
		name = "Tasty",
		minScore = 45,
		valueMultiplier = 1.35,
		color = { r = 98, g = 224, b = 134 },
		rank = 2,
	},
	{
		id = "juicy",
		name = "Juicy",
		minScore = 72,
		valueMultiplier = 1.85,
		color = { r = 64, g = 186, b = 255 },
		rank = 3,
	},
	{
		id = "gourmet",
		name = "Gourmet",
		minScore = 92,
		valueMultiplier = 2.75,
		color = { r = 194, g = 104, b = 255 },
		rank = 4,
	},
	{
		id = "mythic",
		name = "Mythic",
		minScore = 112,
		valueMultiplier = 4.5,
		color = { r = 255, g = 186, b = 46 },
		rank = 5,
	},
	{
		id = "transcendent",
		name = "TRANSCENDENT",
		minScore = 132,
		valueMultiplier = 8.0,
		color = { r = 255, g = 74, b = 212 },
		rank = 6,
	},
} :: { RarityDef }

GummyCatalog.MUTATIONS = {
	{
		id = "shiny",
		name = "Shiny",
		chance = 0.16,
		valueMultiplier = 1.5,
		color = { r = 255, g = 248, b = 166 },
	},
	{
		id = "bouncy",
		name = "Ultra-Bouncy",
		chance = 0.12,
		valueMultiplier = 1.65,
		color = { r = 118, g = 255, b = 190 },
	},
	{
		id = "neon",
		name = "Neon Glow",
		chance = 0.08,
		valueMultiplier = 2.1,
		color = { r = 68, g = 245, b = 255 },
	},
	{
		id = "prismatic",
		name = "Prismatic",
		chance = 0.035,
		valueMultiplier = 3.25,
		color = { r = 255, g = 92, b = 235 },
	},
} :: { MutationDef }

GummyCatalog.SECRET_RECIPES = {
	{
		id = "classic_ruby_bear",
		name = "Classic Ruby Cub",
		flavorId = "strawberry",
		moldId = "bear",
		coatingId = "none",
		bonusMultiplier = 1.25,
		discoveryRewardCoins = 45,
		discoveryRewardStars = 2,
		tagline = "Every candy master starts with a perfect red bear!",
	},
	{
		id = "sour_berry_cub",
		name = "Tangy Berry Pop",
		flavorId = "strawberry",
		moldId = "bear",
		coatingId = "sour_sugar",
		bonusMultiplier = 1.4,
		discoveryRewardCoins = 95,
		discoveryRewardStars = 3,
		tagline = "Sweet heart, electric sour crunch!",
	},
	{
		id = "ocean_chomper",
		name = "Tidal Blue Shark",
		flavorId = "blue_razz",
		moldId = "shark",
		coatingId = "none",
		bonusMultiplier = 1.5,
		discoveryRewardCoins = 180,
		discoveryRewardStars = 4,
		tagline = "Jaws of pure blue raspberry bliss.",
	},
	{
		id = "glacier_megalodon",
		name = "Glacier Megalodon",
		flavorId = "blue_razz",
		moldId = "shark",
		coatingId = "chill_frost",
		bonusMultiplier = 2.0,
		discoveryRewardCoins = 750,
		discoveryRewardStars = 10,
		tagline = "Sub-zero apex gummy predator!",
	},
	{
		id = "toxic_wiggler",
		name = "Toxic Sour Wiggler",
		flavorId = "sour_apple",
		moldId = "worm",
		coatingId = "sour_sugar",
		bonusMultiplier = 1.6,
		discoveryRewardCoins = 220,
		discoveryRewardStars = 5,
		tagline = "So sour your face turns into a smiley!",
	},
	{
		id = "jurassic_acid_rex",
		name = "Jurassic Acid Rex",
		flavorId = "sour_apple",
		moldId = "dino",
		coatingId = "fizzy_pop",
		bonusMultiplier = 1.95,
		discoveryRewardCoins = 920,
		discoveryRewardStars = 12,
		tagline = "Roaring with fizzy lime-apple energy!",
	},
	{
		id = "solar_flare_star",
		name = "Solar Flare Star",
		flavorId = "mango_tango",
		moldId = "star",
		coatingId = "fizzy_pop",
		bonusMultiplier = 1.75,
		discoveryRewardCoins = 450,
		discoveryRewardStars = 7,
		tagline = "Crackling tropical starburst!",
	},
	{
		id = "golden_mango_dino",
		name = "Sunburst Raptor",
		flavorId = "mango_tango",
		moldId = "dino",
		coatingId = "sour_sugar",
		bonusMultiplier = 1.85,
		discoveryRewardCoins = 680,
		discoveryRewardStars = 9,
		tagline = "Tropical crunch from the Cretaceous era.",
	},
	{
		id = "soda_worm",
		name = "Grape Soda Noodle",
		flavorId = "grape_fizz",
		moldId = "worm",
		coatingId = "fizzy_pop",
		bonusMultiplier = 1.7,
		discoveryRewardCoins = 520,
		discoveryRewardStars = 8,
		tagline = "Bubbles all the way down!",
	},
	{
		id = "amethyst_crown",
		name = "Amethyst Tiara",
		flavorId = "grape_fizz",
		moldId = "crown",
		coatingId = "chill_frost",
		bonusMultiplier = 2.1,
		discoveryRewardCoins = 1600,
		discoveryRewardStars = 16,
		tagline = "Frosted purple majesty.",
	},
	{
		id = "supernova_star",
		name = "Supernova Pop",
		flavorId = "cosmic_berry",
		moldId = "star",
		coatingId = "fizzy_pop",
		bonusMultiplier = 2.0,
		discoveryRewardCoins = 1250,
		discoveryRewardStars = 14,
		tagline = "Tastes like an exploding nebula!",
	},
	{
		id = "astral_leviathan",
		name = "Astral Void Shark",
		flavorId = "cosmic_berry",
		moldId = "shark",
		coatingId = "chill_frost",
		bonusMultiplier = 2.15,
		discoveryRewardCoins = 1800,
		discoveryRewardStars = 18,
		tagline = "Swims through galaxies of jelly.",
	},
	{
		id = "honey_bear_deluxe",
		name = "Pooh's Dream Bear",
		flavorId = "golden_honey",
		moldId = "bear",
		coatingId = "gold_leaf",
		bonusMultiplier = 2.25,
		discoveryRewardCoins = 2600,
		discoveryRewardStars = 22,
		tagline = "Dripping in pure 24K honeycomb glow.",
	},
	{
		id = "sovereign_crown",
		name = "Candy Emperor Crown",
		flavorId = "golden_honey",
		moldId = "crown",
		coatingId = "gold_leaf",
		bonusMultiplier = 2.5,
		discoveryRewardCoins = 4200,
		discoveryRewardStars = 30,
		tagline = "The crown jewel of the entire confectionery!",
	},
	{
		id = "prism_star",
		name = "Hypernova Prism Star",
		flavorId = "rainbow_prism",
		moldId = "star",
		coatingId = "fizzy_pop",
		bonusMultiplier = 2.4,
		discoveryRewardCoins = 3800,
		discoveryRewardStars = 28,
		tagline = "Refracts pure joy across the room.",
	},
	{
		id = "rainbow_rex",
		name = "Technicolor Titan Rex",
		flavorId = "rainbow_prism",
		moldId = "dino",
		coatingId = "chill_frost",
		bonusMultiplier = 2.6,
		discoveryRewardCoins = 5200,
		discoveryRewardStars = 35,
		tagline = "Rainbow stomps, arctic sparkles!",
	},
	{
		id = "frost_colossus",
		name = "Crystal Frost Colossus",
		flavorId = "cosmic_berry",
		moldId = "mega_bear",
		coatingId = "chill_frost",
		bonusMultiplier = 2.7,
		discoveryRewardCoins = 6000,
		discoveryRewardStars = 40,
		tagline = "A towering cosmic glacier bear!",
	},
	{
		id = "mythic_gummy_god",
		name = "Gummy Sovereign Mega-Bear",
		flavorId = "rainbow_prism",
		moldId = "mega_bear",
		coatingId = "gold_leaf",
		bonusMultiplier = 3.25,
		discoveryRewardCoins = 12000,
		discoveryRewardStars = 75,
		tagline = "The ultimate legendary confection of legends!",
	},
} :: { SecretRecipeDef }

GummyCatalog.UPGRADES = {
	{
		id = "VatSize",
		name = "Mega Syrup Vat",
		description = "+1 extra gummy popped per craft batch!",
		maxLevel = 5,
		baseCost = 100,
		costScale = 2.4,
	},
	{
		id = "PrecisionMixer",
		name = "Precision Whisk",
		description = "Wider Perfect zone & +12% mutation luck per level.",
		maxLevel = 6,
		baseCost = 130,
		costScale = 2.1,
	},
	{
		id = "TurboChiller",
		name = "Turbo Cryo-Chiller",
		description = "+15% sell value & +15% faster Sugar Rush charge.",
		maxLevel = 6,
		baseCost = 160,
		costScale = 2.2,
	},
	{
		id = "MegaJar",
		name = "Bottomless Gummy Jar",
		description = "+10 gummy storage capacity per level.",
		maxLevel = 6,
		baseCost = 85,
		costScale = 1.9,
	},
	{
		id = "AutoChef",
		name = "Auto-Gummy Bot",
		description = "Automatically crafts fresh gummies onto your conveyor!",
		maxLevel = 5,
		baseCost = 350,
		costScale = 2.6,
	},
} :: { UpgradeDef }

GummyCatalog.REBIRTH_BASE_COST = 25000
GummyCatalog.REBIRTH_COST_MULTIPLIER = 2.5
GummyCatalog.REBIRTH_VALUE_BONUS_PER_LEVEL = 0.5
GummyCatalog.BASE_JAR_CAPACITY = 20
GummyCatalog.JAR_CAPACITY_PER_LEVEL = 10
GummyCatalog.SUGAR_RUSH_MAX = 100
GummyCatalog.SUGAR_RUSH_DURATION = 30
GummyCatalog.BUFF_DURATION = 25

local flavorById: { [string]: FlavorDef } = {}
for _, item in GummyCatalog.FLAVORS do
	flavorById[item.id] = item
end

local moldById: { [string]: MoldDef } = {}
for _, item in GummyCatalog.MOLDS do
	moldById[item.id] = item
end

local coatingById: { [string]: CoatingDef } = {}
for _, item in GummyCatalog.COATINGS do
	coatingById[item.id] = item
end

local rarityById: { [string]: RarityDef } = {}
for _, item in GummyCatalog.RARITIES do
	rarityById[item.id] = item
end

local mutationById: { [string]: MutationDef } = {}
for _, item in GummyCatalog.MUTATIONS do
	mutationById[item.id] = item
end

local upgradeById: { [string]: UpgradeDef } = {}
for _, item in GummyCatalog.UPGRADES do
	upgradeById[item.id] = item
end

local recipeByKey: { [string]: SecretRecipeDef } = {}
local recipeById: { [string]: SecretRecipeDef } = {}
for _, recipe in GummyCatalog.SECRET_RECIPES do
	local key = `{recipe.flavorId}|{recipe.moldId}|{recipe.coatingId}`
	recipeByKey[key] = recipe
	recipeById[recipe.id] = recipe
end

function GummyCatalog.getFlavor(id: string): FlavorDef?
	return flavorById[id]
end

function GummyCatalog.getMold(id: string): MoldDef?
	return moldById[id]
end

function GummyCatalog.getCoating(id: string): CoatingDef?
	return coatingById[id]
end

function GummyCatalog.getRarity(id: string): RarityDef?
	return rarityById[id]
end

function GummyCatalog.getMutation(id: string): MutationDef?
	return mutationById[id]
end

function GummyCatalog.getUpgrade(id: string): UpgradeDef?
	return upgradeById[id]
end

function GummyCatalog.getSecretRecipe(
	flavorId: string,
	moldId: string,
	coatingId: string
): SecretRecipeDef?
	return recipeByKey[`{flavorId}|{moldId}|{coatingId}`]
end

function GummyCatalog.getSecretRecipeById(id: string): SecretRecipeDef?
	return recipeById[id]
end

function GummyCatalog.getUpgradeCost(upgradeId: UpgradeId, currentLevel: number): number?
	local def = upgradeById[upgradeId]
	if not def then
		return nil
	end
	if currentLevel >= def.maxLevel then
		return nil
	end
	return math.floor(def.baseCost * (def.costScale ^ currentLevel) + 0.5)
end

function GummyCatalog.getRebirthCost(currentRebirths: number): number
	return math.floor(
		GummyCatalog.REBIRTH_BASE_COST * (GummyCatalog.REBIRTH_COST_MULTIPLIER ^ currentRebirths)
			+ 0.5
	)
end

return GummyCatalog
