--!strict

local Types = require("../Types")

type PieceType = Types.PieceType
type ClassProfile = Types.ClassProfile

local ClassStats = {}

ClassStats.PROFILES = {
	Pawn = {
		pieceType = "Pawn",
		archetype = "Agile Sprinter",
		materialValue = 1,
		walkSpeed = 17.5,
		jumpHeight = 7.5,
		airControl = 1.15,
		friction = 1.15,
		hitboxScale = 0.90,
		knockbackResistance = 0.15,
		respawnDelayMultiplier = 0.60,
		extraAirJumps = 0,
		glideFallMultiplier = 1.0,
		voidSaveTokens = 0,
		passiveId = "QuickRecovery",
		passiveName = "Quick Recovery",
		passiveDescription = "-40% respawn delay after falling.",
		signatureCategory = "Dash & Hurdle Lanes",
	},
	Knight = {
		pieceType = "Knight",
		archetype = "Vault Trickster",
		materialValue = 3,
		walkSpeed = 16.0,
		jumpHeight = 10.5,
		airControl = 1.35,
		friction = 1.05,
		hitboxScale = 1.00,
		knockbackResistance = 0.20,
		respawnDelayMultiplier = 1.00,
		extraAirJumps = 1,
		glideFallMultiplier = 1.0,
		voidSaveTokens = 0,
		passiveId = "LVault",
		passiveName = "L-Vault Double Hop",
		passiveDescription = "Press Jump again mid-air for an extra directional boost.",
		signatureCategory = "Vertical Pillars & Gap Vaults",
	},
	Bishop = {
		pieceType = "Bishop",
		archetype = "Precision Glider",
		materialValue = 3,
		walkSpeed = 18.5,
		jumpHeight = 7.2,
		airControl = 1.25,
		friction = 1.50,
		hitboxScale = 0.95,
		knockbackResistance = 0.15,
		respawnDelayMultiplier = 1.00,
		extraAirJumps = 0,
		glideFallMultiplier = 0.65,
		voidSaveTokens = 0,
		passiveId = "FeatherGlide",
		passiveName = "Feather Glide",
		passiveDescription = "Hold Jump while falling for -35% descent speed and laser-tight stops.",
		signatureCategory = "Diagonal Tightropes & Sweepers",
	},
	Rook = {
		pieceType = "Rook",
		archetype = "Heavy Juggernaut",
		materialValue = 5,
		walkSpeed = 20.0,
		jumpHeight = 6.6,
		airControl = 0.85,
		friction = 0.95,
		hitboxScale = 1.10,
		knockbackResistance = 0.75,
		respawnDelayMultiplier = 1.05,
		extraAirJumps = 0,
		glideFallMultiplier = 1.0,
		voidSaveTokens = 0,
		passiveId = "UnstoppableMass",
		passiveName = "Unstoppable Mass",
		passiveDescription = "75% resistance to conveyor headwinds and hammer knockback.",
		signatureCategory = "Crusher & Conveyor Gauntlets",
	},
	Queen = {
		pieceType = "Queen",
		archetype = "Grandmaster Ace",
		materialValue = 9,
		walkSpeed = 19.0,
		jumpHeight = 9.0,
		airControl = 1.25,
		friction = 1.30,
		hitboxScale = 1.00,
		knockbackResistance = 0.45,
		respawnDelayMultiplier = 0.90,
		extraAirJumps = 0,
		glideFallMultiplier = 0.85,
		voidSaveTokens = 0,
		passiveId = "RoyalPoise",
		passiveName = "Royal Poise",
		passiveDescription = "Top-tier all-around agility with mild glide and knockback poise.",
		signatureCategory = "Grand Medley Courses",
	},
	King = {
		pieceType = "King",
		archetype = "Royal Tactician",
		materialValue = 10,
		walkSpeed = 15.5,
		jumpHeight = 7.0,
		airControl = 1.05,
		friction = 1.65,
		hitboxScale = 1.00,
		knockbackResistance = 0.40,
		respawnDelayMultiplier = 0.95,
		extraAirJumps = 0,
		glideFallMultiplier = 1.0,
		voidSaveTokens = 1,
		passiveId = "SecondWind",
		passiveName = "Second Wind",
		passiveDescription = "1 automatic void-save recovery per duel before taking a fall delay.",
		signatureCategory = "Fortress Timing Courses",
	},
} :: { [PieceType]: ClassProfile }

ClassStats.ALL_CLASSES = { "Pawn", "Knight", "Bishop", "Rook", "Queen", "King" } :: { PieceType }

function ClassStats.getProfile(pieceType: PieceType): ClassProfile
	local profile = ClassStats.PROFILES[pieceType]
	assert(profile ~= nil, `Unknown pieceType "{pieceType}"`)
	return profile
end

return ClassStats
