--!strict

export type FoodId =
	"Crumb"
	| "FrenchFry"
	| "Acorn"
	| "HotDog"
	| "Sandwich"
	| "BagOfChips"
	| "WholePizza"
	| "ShinyKey"

export type FoodDef = {
	id: FoodId,
	displayName: string,
	mass: number, -- Mass in kg (affects bird flight & lift requirements)
	theftPoints: number, -- Base points earned for stealing this item
	nutrition: number, -- Hunger restored per bite
	staminaRestore: number,
	portions: number, -- Number of bites before consumed
	maxCarriers: number, -- Simultaneous grip points for cooperative lift
	isEdible: boolean,
	isShiny: boolean, -- Crows love these
	size: { x: number, y: number, z: number },
	color: { r: number, g: number, b: number },
}

local FoodConfig = {}

FoodConfig.ITEMS = {
	Crumb = {
		id = "Crumb",
		displayName = "Bread Crumb",
		mass = 0.04,
		theftPoints = 15,
		nutrition = 12,
		staminaRestore = 10,
		portions = 1,
		maxCarriers = 1,
		isEdible = true,
		isShiny = false,
		size = { x = 0.6, y = 0.4, z = 0.6 },
		color = { r = 218, g = 186, b = 126 },
	},
	FrenchFry = {
		id = "FrenchFry",
		displayName = "French Fry",
		mass = 0.08,
		theftPoints = 30,
		nutrition = 18,
		staminaRestore = 15,
		portions = 1,
		maxCarriers = 1,
		isEdible = true,
		isShiny = false,
		size = { x = 0.35, y = 0.35, z = 1.6 },
		color = { r = 240, g = 200, b = 78 },
	},
	Acorn = {
		id = "Acorn",
		displayName = "Acorn",
		mass = 0.12,
		theftPoints = 25,
		nutrition = 22,
		staminaRestore = 18,
		portions = 1,
		maxCarriers = 1,
		isEdible = true,
		isShiny = false,
		size = { x = 0.7, y = 0.9, z = 0.7 },
		color = { r = 136, g = 88, b = 46 },
	},
	HotDog = {
		id = "HotDog",
		displayName = "Hot Dog",
		mass = 0.42,
		theftPoints = 75,
		nutrition = 32,
		staminaRestore = 25,
		portions = 3,
		maxCarriers = 2,
		isEdible = true,
		isShiny = false,
		size = { x = 0.9, y = 0.8, z = 2.4 },
		color = { r = 198, g = 92, b = 62 },
	},
	Sandwich = {
		id = "Sandwich",
		displayName = "Deli Sandwich",
		mass = 0.65,
		theftPoints = 95,
		nutrition = 38,
		staminaRestore = 30,
		portions = 4,
		maxCarriers = 3,
		isEdible = true,
		isShiny = false,
		size = { x = 1.8, y = 1.1, z = 1.8 },
		color = { r = 216, g = 184, b = 128 },
	},
	BagOfChips = {
		id = "BagOfChips",
		displayName = "Bag of Chips",
		mass = 0.35,
		theftPoints = 55,
		nutrition = 24,
		staminaRestore = 20,
		portions = 4,
		maxCarriers = 2,
		isEdible = true,
		isShiny = true,
		size = { x = 1.4, y = 1.8, z = 0.7 },
		color = { r = 214, g = 64, b = 52 },
	},
	WholePizza = {
		id = "WholePizza",
		displayName = "Whole Pizza",
		mass = 1.65, -- Requires ~6 pigeons or 2 hawks or 1 raccoon!
		theftPoints = 220,
		nutrition = 45,
		staminaRestore = 35,
		portions = 8,
		maxCarriers = 6,
		isEdible = true,
		isShiny = false,
		size = { x = 4.2, y = 0.5, z = 4.2 },
		color = { r = 232, g = 172, b = 68 },
	},
	ShinyKey = {
		id = "ShinyKey",
		displayName = "Vendor's Keys",
		mass = 0.18,
		theftPoints = 90,
		nutrition = 0,
		staminaRestore = 0,
		portions = 1,
		maxCarriers = 1,
		isEdible = false,
		isShiny = true,
		size = { x = 0.6, y = 0.25, z = 1.1 },
		color = { r = 235, g = 210, b = 96 },
	},
} :: { [FoodId]: FoodDef }

function FoodConfig.get(id: FoodId): FoodDef
	return FoodConfig.ITEMS[id]
end

return FoodConfig
