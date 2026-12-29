--!strict

local Types = require("../Types")

type DebuffId = Types.DebuffId
type DebuffProfile = Types.DebuffProfile

local MirrorDebuffs = {}

MirrorDebuffs.ORDER = {
	"LeadBoots",
	"HeavyAnkles",
	"FrostSoles",
	"RespawnTax",
	"MirrorMist",
	"TremorStep",
} :: { DebuffId }

MirrorDebuffs.PROFILES = {
	LeadBoots = {
		id = "LeadBoots",
		name = "Lead Boots",
		description = "-12% top WalkSpeed during this mirror duel.",
		speedMultiplier = 0.88,
		jumpMultiplier = 1.00,
		frictionMultiplier = 1.00,
		extraRespawnSeconds = 0.0,
		fogMaxDistance = nil,
		cameraTremor = 0.0,
	},
	HeavyAnkles = {
		id = "HeavyAnkles",
		name = "Heavy Ankles",
		description = "-12% JumpHeight—jump closer to platform edges!",
		speedMultiplier = 1.00,
		jumpMultiplier = 0.88,
		frictionMultiplier = 1.00,
		extraRespawnSeconds = 0.0,
		fogMaxDistance = nil,
		cameraTremor = 0.0,
	},
	FrostSoles = {
		id = "FrostSoles",
		name = "Frost Soles",
		description = "-55% ground traction—platforms feel icy!",
		speedMultiplier = 1.00,
		jumpMultiplier = 1.00,
		frictionMultiplier = 0.45,
		extraRespawnSeconds = 0.0,
		fogMaxDistance = nil,
		cameraTremor = 0.0,
	},
	RespawnTax = {
		id = "RespawnTax",
		name = "Respawn Tax",
		description = "+1.25s respawn penalty if you fall into the void.",
		speedMultiplier = 1.00,
		jumpMultiplier = 1.00,
		frictionMultiplier = 1.00,
		extraRespawnSeconds = 1.25,
		fogMaxDistance = nil,
		cameraTremor = 0.0,
	},
	MirrorMist = {
		id = "MirrorMist",
		name = "Mirror Mist",
		description = "Dense arena fog limits forward visibility to ~48 studs.",
		speedMultiplier = 1.00,
		jumpMultiplier = 1.00,
		frictionMultiplier = 1.00,
		extraRespawnSeconds = 0.0,
		fogMaxDistance = 48.0,
		cameraTremor = 0.0,
	},
	TremorStep = {
		id = "TremorStep",
		name = "Tremor Step",
		description = "Rhythmic arena tremor shakes your camera on narrow beams.",
		speedMultiplier = 1.00,
		jumpMultiplier = 1.00,
		frictionMultiplier = 1.00,
		extraRespawnSeconds = 0.0,
		fogMaxDistance = nil,
		cameraTremor = 0.45,
	},
} :: { [DebuffId]: DebuffProfile }

function MirrorDebuffs.getProfile(id: DebuffId): DebuffProfile
	local profile = MirrorDebuffs.PROFILES[id]
	assert(profile ~= nil, `Unknown DebuffId "{id}"`)
	return profile
end

function MirrorDebuffs.rollRandom(randInt: ((number, number) -> number)?): DebuffId
	local picker = randInt or math.random
	local idx = picker(1, #MirrorDebuffs.ORDER)
	return MirrorDebuffs.ORDER[idx]
end

return MirrorDebuffs
