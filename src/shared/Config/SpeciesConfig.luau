--!strict

export type SpeciesId = "Pigeon" | "Crow" | "Hawk" | "Squirrel" | "Raccoon" | "Rat"
export type MovementNetwork = "Airspace" | "Surface" | "Interior"

export type AeroProfile = {
	wingArea: number, -- Effective max wing area S (scaled units)
	aspectRatio: number, -- Higher = better glide, lower induced drag
	clZero: number, -- Lift coefficient at 0 AoA
	clSlope: number, -- Lift slope per radian before stall
	clMax: number, -- Peak CL before stall
	stallAngleRad: number, -- Critical angle of attack (radians)
	cdParasitic: number, -- Base parasitic drag coefficient
	flapThrust: number, -- Peak forward/upward thrust from active downstroke
	flapLiftBonus: number, -- Direct vertical lift pulse on downstroke
	flapFrequency: number, -- Max wingbeats per second
	flapStaminaCost: number, -- Stamina cost per flap
	pitchRate: number, -- Radians/sec pitch authority
	rollRate: number, -- Radians/sec roll/bank authority
	yawRate: number, -- Radians/sec yaw authority
	maxAirspeed: number, -- Terminal / dive speed cap (studs/s)
	safePerchSpeed: number, -- Max total speed for clean perch
	safePerchVerticalSpeed: number, -- Max downward speed for clean perch
	bonkSpeedThreshold: number, -- Impact speed that triggers a bonk/tumble
	treePerchSpeedMultiplier: number, -- Extra speed/sink tolerance when landing on tree branches
	treeCatchRadiusBonus: number, -- Extra magnetic branch-catch radius in trees (studs)
	autoTreeBranchGrip: boolean, -- Auto-extends talons & prevents bark bonks on tree branches
	canDiveAttack: boolean, -- Hawk talon-dive predation
}

export type GroundProfile = {
	walkSpeed: number,
	sprintSpeed: number,
	jumpSpeed: number,
	canClimb: boolean,
	climbSpeed: number,
	canPowerLineRun: boolean,
	tailAirControl: number, -- 0..1 midair stabilization
	canMountBirds: boolean, -- Squirrel airborne cavalry
	canOpenContainers: boolean, -- Raccoon / Crow manipulation
	canUseSewerGrates: boolean, -- Rat micro-hull access
	canCacheFood: boolean,
	canFightPredators: boolean, -- Raccoon brawl / swipe defense
}

export type VisualProfile = {
	bodySize: { x: number, y: number, z: number },
	wingSpan: number,
	primaryColor: { r: number, g: number, b: number },
	accentColor: { r: number, g: number, b: number },
	collisionGroup: string,
}

export type SpeciesDef = {
	id: SpeciesId,
	displayName: string,
	roleLabel: string,
	description: string,
	isFlyer: boolean,
	primaryNetwork: MovementNetwork,
	mass: number, -- Body mass in gameplay kg
	maxStamina: number,
	staminaRegenPerch: number,
	staminaRegenGround: number,
	maxHunger: number,
	carryCapacity: number, -- Max comfortable solo carry mass (kg)
	maxSimultaneousFraction: number, -- e.g. 0.1 for Hawks (at least 1)
	maxSimultaneousCap: number?, -- Optional hard cap
	canDropPoop: boolean,
	canVocalize: boolean,
	vocalCalls: { string },
	aero: AeroProfile?,
	ground: GroundProfile,
	visual: VisualProfile,
}

local SpeciesConfig = {}

SpeciesConfig.ORDER = {
	"Pigeon",
	"Crow",
	"Hawk",
	"Squirrel",
	"Raccoon",
	"Rat",
} :: { SpeciesId }

SpeciesConfig.SPECIES = {
	Pigeon = {
		id = "Pigeon",
		displayName = "Pigeon",
		roleLabel = "Air Mobility",
		description = "Agile urban flyer. Quick wingbeats, tight turns, easy sidewalk foraging, low carry capacity.",
		isFlyer = true,
		primaryNetwork = "Airspace",
		mass = 0.35,
		maxStamina = 100,
		staminaRegenPerch = 26,
		staminaRegenGround = 22,
		maxHunger = 100,
		carryCapacity = 0.30,
		maxSimultaneousFraction = 1.0,
		maxSimultaneousCap = nil,
		canDropPoop = true,
		canVocalize = true,
		vocalCalls = { "Coo!", "Coo-roo!", "Flutter!" },
		aero = {
			wingArea = 1.25,
			aspectRatio = 7.2,
			clZero = 0.18,
			clSlope = 4.8,
			clMax = 1.55,
			stallAngleRad = math.rad(20),
			cdParasitic = 0.015,
			flapThrust = 54,
			flapLiftBonus = 40,
			flapFrequency = 5.2,
			flapStaminaCost = 2.4,
			pitchRate = 3.8,
			rollRate = 4.2,
			yawRate = 2.4,
			maxAirspeed = 165,
			safePerchSpeed = 44,
			safePerchVerticalSpeed = 28,
			bonkSpeedThreshold = 44,
			treePerchSpeedMultiplier = 1.0,
			treeCatchRadiusBonus = 0.0,
			autoTreeBranchGrip = false,
			canDiveAttack = false,
		},
		ground = {
			walkSpeed = 12,
			sprintSpeed = 18,
			jumpSpeed = 27,
			canClimb = false,
			climbSpeed = 0,
			canPowerLineRun = false,
			tailAirControl = 0,
			canMountBirds = false,
			canOpenContainers = false,
			canUseSewerGrates = false,
			canCacheFood = false,
			canFightPredators = false,
		},
		visual = {
			bodySize = { x = 1.2, y = 1.0, z = 1.8 },
			wingSpan = 3.4,
			primaryColor = { r = 138, g = 146, b = 158 },
			accentColor = { r = 72, g = 128, b = 108 },
			collisionGroup = "SmallBird",
		},
	},

	Crow = {
		id = "Crow",
		displayName = "Crow",
		roleLabel = "Air Manipulation",
		description = "Fast, tree-master corvid. Effortlessly catches canopy branches at speed, faster than pigeons, opens latches & hoards shinies.",
		isFlyer = true,
		primaryNetwork = "Airspace",
		mass = 0.52,
		maxStamina = 120,
		staminaRegenPerch = 26,
		staminaRegenGround = 20,
		maxHunger = 100,
		carryCapacity = 0.55,
		maxSimultaneousFraction = 1.0,
		maxSimultaneousCap = nil,
		canDropPoop = true,
		canVocalize = true,
		vocalCalls = { "CAW!", "CAW-CAW! (Alarm)", "Hey! (Mimic)" },
		aero = {
			wingArea = 1.62,
			aspectRatio = 8.8,
			clZero = 0.20,
			clSlope = 5.0,
			clMax = 1.62,
			stallAngleRad = math.rad(22),
			cdParasitic = 0.0108,
			flapThrust = 92,
			flapLiftBonus = 64,
			flapFrequency = 4.6,
			flapStaminaCost = 2.5,
			pitchRate = 3.6,
			rollRate = 3.8,
			yawRate = 2.2,
			maxAirspeed = 205,
			safePerchSpeed = 52,
			safePerchVerticalSpeed = 34,
			bonkSpeedThreshold = 54,
			treePerchSpeedMultiplier = 2.15,
			treeCatchRadiusBonus = 6.4,
			autoTreeBranchGrip = true,
			canDiveAttack = false,
		},
		ground = {
			walkSpeed = 13,
			sprintSpeed = 19,
			jumpSpeed = 31,
			canClimb = false,
			climbSpeed = 0,
			canPowerLineRun = false,
			tailAirControl = 0,
			canMountBirds = false,
			canOpenContainers = true,
			canUseSewerGrates = false,
			canCacheFood = true,
			canFightPredators = false,
		},
		visual = {
			bodySize = { x = 1.4, y = 1.2, z = 2.2 },
			wingSpan = 4.2,
			primaryColor = { r = 30, g = 32, b = 38 },
			accentColor = { r = 54, g = 60, b = 74 },
			collisionGroup = "SmallBird",
		},
	},

	Hawk = {
		id = "Hawk",
		displayName = "Red-Tailed Hawk",
		roleLabel = "Aerial Predator",
		description = "High wing-loading apex flyer. Soars on thermals, tucks wings for blistering dives, struggles in tight trees.",
		isFlyer = true,
		primaryNetwork = "Airspace",
		mass = 1.15,
		maxStamina = 140,
		staminaRegenPerch = 22,
		staminaRegenGround = 16,
		maxHunger = 120,
		carryCapacity = 1.35,
		maxSimultaneousFraction = 0.12,
		maxSimultaneousCap = 2,
		canDropPoop = true,
		canVocalize = true,
		vocalCalls = { "KREE-EEE-AR!", "Screech!" },
		aero = {
			wingArea = 2.65,
			aspectRatio = 10.5,
			clZero = 0.22,
			clSlope = 5.3,
			clMax = 1.68,
			stallAngleRad = math.rad(19),
			cdParasitic = 0.0082,
			flapThrust = 224,
			flapLiftBonus = 134,
			flapFrequency = 3.5,
			flapStaminaCost = 4.4,
			pitchRate = 2.9,
			rollRate = 3.0,
			yawRate = 1.7,
			maxAirspeed = 255,
			safePerchSpeed = 52,
			safePerchVerticalSpeed = 32,
			bonkSpeedThreshold = 62,
			treePerchSpeedMultiplier = 0.90,
			treeCatchRadiusBonus = 0.0,
			autoTreeBranchGrip = false,
			canDiveAttack = true,
		},
		ground = {
			walkSpeed = 10,
			sprintSpeed = 14,
			jumpSpeed = 35,
			canClimb = false,
			climbSpeed = 0,
			canPowerLineRun = false,
			tailAirControl = 0,
			canMountBirds = false,
			canOpenContainers = false,
			canUseSewerGrates = false,
			canCacheFood = false,
			canFightPredators = false,
		},
		visual = {
			bodySize = { x = 1.9, y = 1.6, z = 3.0 },
			wingSpan = 6.2,
			primaryColor = { r = 112, g = 74, b = 48 },
			accentColor = { r = 168, g = 68, b = 42 },
			collisionGroup = "LargeBird",
		},
	},

	Squirrel = {
		id = "Squirrel",
		displayName = "Gray Squirrel",
		roleLabel = "Surface Mobility",
		description = "3D arboreal parkour specialist. Climbs trunks and walls, runs power lines, caches food, and can leap onto passing birds.",
		isFlyer = false,
		primaryNetwork = "Surface",
		mass = 0.55,
		maxStamina = 110,
		staminaRegenPerch = 28,
		staminaRegenGround = 26,
		maxHunger = 100,
		carryCapacity = 0.65,
		maxSimultaneousFraction = 1.0,
		maxSimultaneousCap = nil,
		canDropPoop = false,
		canVocalize = true,
		vocalCalls = { "Chkk-chkk!", "Kuk-kuk-kuk!" },
		aero = nil,
		ground = {
			walkSpeed = 26,
			sprintSpeed = 42,
			jumpSpeed = 58,
			canClimb = true,
			climbSpeed = 40,
			canPowerLineRun = true,
			tailAirControl = 0.92,
			canMountBirds = true,
			canOpenContainers = false,
			canUseSewerGrates = false,
			canCacheFood = true,
			canFightPredators = false,
		},
		visual = {
			bodySize = { x = 1.1, y = 1.0, z = 2.0 },
			wingSpan = 0,
			primaryColor = { r = 132, g = 118, b = 104 },
			accentColor = { r = 196, g = 182, b = 168 },
			collisionGroup = "SquirrelHull",
		},
	},

	Raccoon = {
		id = "Raccoon",
		displayName = "Raccoon",
		roleLabel = "Surface Manipulation",
		description = "Heavy urban burglar. Opens locked dumpsters and picnic baskets, hauls heavy loot, climbs steady surfaces.",
		isFlyer = false,
		primaryNetwork = "Surface",
		mass = 5.5,
		maxStamina = 130,
		staminaRegenPerch = 20,
		staminaRegenGround = 22,
		maxHunger = 120,
		carryCapacity = 4.5,
		maxSimultaneousFraction = 1.0,
		maxSimultaneousCap = nil,
		canDropPoop = false,
		canVocalize = true,
		vocalCalls = { "Chitter!", "Growl!" },
		aero = nil,
		ground = {
			walkSpeed = 16,
			sprintSpeed = 26,
			jumpSpeed = 30,
			canClimb = true,
			climbSpeed = 17,
			canPowerLineRun = false,
			tailAirControl = 0.2,
			canMountBirds = false,
			canOpenContainers = true,
			canUseSewerGrates = false,
			canCacheFood = true,
			canFightPredators = true,
		},
		visual = {
			bodySize = { x = 2.0, y = 1.7, z = 3.2 },
			wingSpan = 0,
			primaryColor = { r = 96, g = 96, b = 102 },
			accentColor = { r = 28, g = 28, b = 32 },
			collisionGroup = "LargeAnimal",
		},
	},

	Rat = {
		id = "Rat",
		displayName = "City Rat",
		roleLabel = "Interior Access",
		description = "Micro-scale stealth scavenger. Slips through storm drains, grates, and under-bench gaps unreachable by predators.",
		isFlyer = false,
		primaryNetwork = "Interior",
		mass = 0.30,
		maxStamina = 105,
		staminaRegenPerch = 30,
		staminaRegenGround = 30,
		maxHunger = 90,
		carryCapacity = 0.40,
		maxSimultaneousFraction = 1.0,
		maxSimultaneousCap = nil,
		canDropPoop = false,
		canVocalize = true,
		vocalCalls = { "Squeak!", "Chirp!" },
		aero = nil,
		ground = {
			walkSpeed = 22,
			sprintSpeed = 32,
			jumpSpeed = 26,
			canClimb = false,
			climbSpeed = 0,
			canPowerLineRun = false,
			tailAirControl = 0.15,
			canMountBirds = false,
			canOpenContainers = false,
			canUseSewerGrates = true,
			canCacheFood = true,
			canFightPredators = false,
		},
		visual = {
			bodySize = { x = 0.65, y = 0.55, z = 1.3 },
			wingSpan = 0,
			primaryColor = { r = 88, g = 80, b = 76 },
			accentColor = { r = 186, g = 132, b = 132 },
			collisionGroup = "RatHull",
		},
	},
} :: { [SpeciesId]: SpeciesDef }

function SpeciesConfig.get(id: SpeciesId): SpeciesDef
	return SpeciesConfig.SPECIES[id]
end

function SpeciesConfig.isValid(id: string): boolean
	return SpeciesConfig.SPECIES[id :: SpeciesId] ~= nil
end

function SpeciesConfig.getMaxSlots(id: SpeciesId, totalPlayers: number): number
	local def = SpeciesConfig.SPECIES[id]
	local count = math.max(1, math.floor(totalPlayers * def.maxSimultaneousFraction))
	if def.maxSimultaneousCap ~= nil then
		count = math.min(count, def.maxSimultaneousCap)
	end
	return count
end

return SpeciesConfig
