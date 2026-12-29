--!strict

local SpeciesConfig = require("../Config/SpeciesConfig")
local WorldConfig = require("../Config/WorldConfig")

export type SpeciesId = SpeciesConfig.SpeciesId
export type DistrictId = WorldConfig.DistrictId
export type AchievementId = WorldConfig.AchievementId

local Protocol = {}

Protocol.REMOTES_FOLDER = "GameRemotes"

Protocol.EVENTS = {
	SyncTransform = "SyncTransform", -- client -> server kinematic CFrame replication
	RequestSpecies = "RequestSpecies",
	SpeciesAssigned = "SpeciesAssigned",
	DropPoop = "DropPoop",
	Vocalize = "Vocalize",
	InteractFood = "InteractFood", -- grab / release / eat / cache
	InteractContainer = "InteractContainer", -- open dumpster / picnic basket
	InteractTotem = "InteractTotem", -- consult species-specific quest totem for food stash tip-off
	QuestUpdate = "QuestUpdate", -- active stash tip-off waypoint & completion status
	BuildNest = "BuildNest",
	ReportGlassBonk = "ReportGlassBonk",
	ReportPerch = "ReportPerch",
	ReportPipeGate = "ReportPipeGate",
	MountBird = "MountBird", -- squirrel leaping onto a bird
	DismountBird = "DismountBird",
	HawkStrike = "HawkStrike", -- hawk talon grab on prey
	HawkEatRat = "HawkEatRat", -- hawk swoops and eats an NPC street rat
	RaccoonSwipe = "RaccoonSwipe", -- raccoon fights back against aggressive cats/dogs
	PredatorAttackHit = "PredatorAttackHit", -- server notifies client of cat/dog bite knockback
	WorldStateUpdate = "WorldStateUpdate", -- district attention, hawk slots, wind
	AchievementUnlocked = "AchievementUnlocked",
	FeedbackEvent = "FeedbackEvent", -- VFX/SFX broadcast (bonk, poop splat, chirp, alarm)
	PlayerStatusUpdate = "PlayerStatusUpdate", -- hunger, carryMass, ridingState
}

return Protocol
