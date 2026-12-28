--!strict

local SpeciesConfig = require("../Config/SpeciesConfig")
local WorldConfig = require("../Config/WorldConfig")

export type SpeciesId = SpeciesConfig.SpeciesId
export type DistrictId = WorldConfig.DistrictId
export type AchievementId = WorldConfig.AchievementId

local Protocol = {}

Protocol.REMOTES_FOLDER = "GameRemotes"

Protocol.EVENTS = {
	RequestSpecies = "RequestSpecies",
	SpeciesAssigned = "SpeciesAssigned",
	DropPoop = "DropPoop",
	Vocalize = "Vocalize",
	InteractFood = "InteractFood", -- grab / release / eat / cache
	InteractContainer = "InteractContainer", -- open dumpster / picnic basket
	BuildNest = "BuildNest",
	ReportGlassBonk = "ReportGlassBonk",
	ReportPerch = "ReportPerch",
	ReportPipeGate = "ReportPipeGate",
	MountBird = "MountBird", -- squirrel leaping onto a bird
	DismountBird = "DismountBird",
	HawkStrike = "HawkStrike", -- hawk talon grab on prey
	WorldStateUpdate = "WorldStateUpdate", -- district attention, hawk slots, wind
	AchievementUnlocked = "AchievementUnlocked",
	FeedbackEvent = "FeedbackEvent", -- VFX/SFX broadcast (bonk, poop splat, chirp, alarm)
	PlayerStatusUpdate = "PlayerStatusUpdate", -- hunger, carryMass, ridingState
}

return Protocol
