--!strict

export type DistrictId = "CentralPark" | "CafePlaza" | "AlleyYard" | "GlassDistrict" | "MainStreet"

export type AchievementId =
	"FlappyBird"
	| "WireMaster"
	| "AirborneCavalry"
	| "GlaziersBestCustomer"
	| "GrandTheftSandwich"
	| "HeistCrew"
	| "PrecisionBomber"
	| "TrashPandaBrawler"
	| "InsiderTrading"
	| "PublicEnemy"
	| "RaptorStrike"
	| "HonorAmongThieves"

export type AchievementDef = {
	id: AchievementId,
	title: string,
	description: string,
}

local WorldConfig = {}

WorldConfig.GRAVITY = 68.0 -- Crisp 10x-scale gravity for responsive dives & zoom-climbs
WorldConfig.AIR_DENSITY = 0.014 -- Streamlined air density for 55-220 st/s flight & energy retention
WorldConfig.CITY_SCALE = 10.0

WorldConfig.DISTRICTS = {
	"CentralPark",
	"CafePlaza",
	"AlleyYard",
	"GlassDistrict",
	"MainStreet",
} :: { DistrictId }

-- Attention thresholds for district escalation (0..100)
WorldConfig.ATTENTION_TIERS = {
	{ tier = 0, minScore = 0, label = "Oblivious" },
	{ tier = 1, minScore = 15, label = "Noticed" },
	{ tier = 2, minScore = 35, label = "Chased" },
	{ tier = 3, minScore = 58, label = "Animal Control" },
	{ tier = 4, minScore = 78, label = "Deterrents Active" },
	{ tier = 5, minScore = 95, label = "War on Nature" },
}

WorldConfig.ACHIEVEMENTS = {
	FlappyBird = {
		id = "FlappyBird",
		title = "Flappy Bird",
		description = "Fly through 10 consecutive pipe gaps without understanding aerodynamics.",
	},
	WireMaster = {
		id = "WireMaster",
		title = "Wire Master",
		description = "Execute a clean flare-and-perch on a narrow power line.",
	},
	AirborneCavalry = {
		id = "AirborneCavalry",
		title = "Airborne Cavalry",
		description = "Ride a passing bird as a squirrel.",
	},
	GlaziersBestCustomer = {
		id = "GlaziersBestCustomer",
		title = "Glazier's Best Customer",
		description = "Collide with plate glass 3 times and recover.",
	},
	GrandTheftSandwich = {
		id = "GrandTheftSandwich",
		title = "Grand Theft Sandwich",
		description = "Steal food directly from an outdoor cafe or park diner.",
	},
	HeistCrew = {
		id = "HeistCrew",
		title = "Heist Crew",
		description = "Cooperatively lift a heavy item with another animal.",
	},
	PrecisionBomber = {
		id = "PrecisionBomber",
		title = "Precision Bomber",
		description = "Score a direct hit with a ballistic dropping on a moving target.",
	},
	TrashPandaBrawler = {
		id = "TrashPandaBrawler",
		title = "Trash Panda Brawler",
		description = "Fight back as a Raccoon and send an aggressive cat or dog retreating.",
	},
	InsiderTrading = {
		id = "InsiderTrading",
		title = "Insider Trading",
		description = "Consult your species totem and raid the tipped-off food stash.",
	},
	PublicEnemy = {
		id = "PublicEnemy",
		title = "Public Enemy #1",
		description = "Rack up 1,000+ points stealing food across the city.",
	},
	RaptorStrike = {
		id = "RaptorStrike",
		title = "Apex Talons",
		description = "Swoop down and catch a street rat as a Hawk.",
	},
	HonorAmongThieves = {
		id = "HonorAmongThieves",
		title = "No Honor Among Thieves",
		description = "Chase down a food-stealing street rat and re-steal its prize.",
	},
} :: { [AchievementId]: AchievementDef }

return WorldConfig
