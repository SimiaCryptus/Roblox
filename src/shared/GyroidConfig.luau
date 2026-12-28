--!strict

local Types = require("./Types")

type MutatorSpec = Types.MutatorSpec
type MutatorId = Types.MutatorId
type FieldParams = Types.FieldParams

local GyroidConfig = {
	-- Spatial 3-Torus dimensions: 2x2x2 periods of 200 studs = 400^3 canonical domain [-200, 200)^3
	PeriodLength = 200,
	CellsPerAxis = 2,
	TorusSize = 400,

	-- Mesh chunking: 2x2x2 canonical chunks (200^3 each) tiled in a 3x3x3 sliding window around the camera
	CanonicalChunksPerAxis = 2,
	ChunkSubdivisions = 14,
	FallbackChunkSubdivisions = 7,

	-- Movement & surface physics
	HipHeight = 3.2,
	FieldGravity = 145,
	CruiseSpeed = 58,
	MaxStreakSpeedBonus = 24, -- Up to 82 studs/s at max coin multiplier
	BoostPadSpeed = 116,
	BoostDuration = 1.65,
	EscapeBurstSpeed = 104,
	EscapeBurstDuration = 1.35,
	ChaserSpeedBonus = 10, -- Hunter surge floor so Chasers can close distance on unboosted runners
	GroundAccel = 150,
	GroundBrake = 180,
	GroundCoastDrag = 22,
	OverdriveDecayRate = 28,
	AirSteerAccel = 48,
	JumpImpulse = 64,
	JumpCooldownAirTime = 0.08,
	MaxStepDt = 1 / 20,

	-- Camera tuning
	CameraDistance = 22,
	CameraHeight = 8.5,
	CameraLookAheadHeight = 3.6,
	CameraUpSmoothGrounded = 8.5,
	CameraUpSmoothAirborne = 3.4,
	CameraPosSmooth = 22,
	BaseFov = 72,
	MaxFov = 94,

	-- Track elements (coins & boost strips)
	CoinRibbonCount = 14,
	CoinsPerRibbon = 10,
	CoinSpacing = 14,
	CoinHoverHeight = 3.4,
	CoinPickupRadius = 7.5,
	CoinRespawnSeconds = 7.0,
	CoinBasePoints = 10,
	CoinJackpotShare = 6,

	BoostPadCount = 16,
	BoostPadRadius = 8.5,
	BoostPadHoverHeight = 0.45,

	-- Streak & Tag rules
	StreakTimeoutSeconds = 5.5,
	MaxStreakCoins = 20, -- Reaches 3.0x multiplier at 20 consecutive coins
	MaxMultiplier = 3.0,
	LowSpeedDecayThreshold = 25,
	LowSpeedExtraDecayRate = 0.85,

	TagRadius = 8.0,
	TagImmunitySeconds = 2.75,
	TagStealFraction = 0.50,
	TagBonusFlat = 25,

	-- Match & AI bot loop
	RoundDurationSeconds = 150,
	IntermissionSeconds = 10,
	TargetParticipantCount = 6, -- Auto-fills with bots up to 6 participants
	ReplicationHz = 20,

	-- Remote names inside ReplicatedStorage
	RemotesFolderName = "GyroidRemotes",
	ClientMotionRemoteName = "ClientMotion",
	WorldSnapshotRemoteName = "WorldSnapshot",
	GameEventRemoteName = "GameEvent",
}

GyroidConfig.MutatorOrder = {
	"Standard",
	"Cathedral",
	"LowGravity",
	"Breathing",
	"HyperSpeed",
} :: { MutatorId }

GyroidConfig.Mutators = {
	Standard = {
		id = "Standard",
		title = "Classic Gyroid",
		subtitle = "Balanced symmetric minimal surface",
		harmonicsX = 2,
		harmonicsY = 2,
		harmonicsZ = 2,
		baseLevelOffset = 0.0,
		breathingAmplitude = 0.0,
		breathingFrequency = 0.0,
		gravity = 145,
		speedScale = 1.0,
	},
	Cathedral = {
		id = "Cathedral",
		title = "Cathedral Arches",
		subtitle = "Double-tall vertical loops and soaring drops",
		harmonicsX = 2,
		harmonicsY = 1,
		harmonicsZ = 2,
		baseLevelOffset = 0.05,
		breathingAmplitude = 0.0,
		breathingFrequency = 0.0,
		gravity = 145,
		speedScale = 1.05,
	},
	LowGravity = {
		id = "LowGravity",
		title = "Zero-Well Transfers",
		subtitle = "Low field gravity for cross-tunnel aerial shortcuts",
		harmonicsX = 2,
		harmonicsY = 2,
		harmonicsZ = 2,
		baseLevelOffset = -0.08,
		breathingAmplitude = 0.0,
		breathingFrequency = 0.0,
		gravity = 88,
		speedScale = 1.0,
	},
	Breathing = {
		id = "Breathing",
		title = "Living Manifold",
		subtitle = "Level-set offset pulses smoothly across the round",
		harmonicsX = 2,
		harmonicsY = 2,
		harmonicsZ = 2,
		baseLevelOffset = 0.0,
		breathingAmplitude = 0.28,
		breathingFrequency = 0.35,
		gravity = 140,
		speedScale = 1.0,
	},
	HyperSpeed = {
		id = "HyperSpeed",
		title = "Overdrive Coaster",
		subtitle = "1.25x speed envelope and high-G banking",
		harmonicsX = 2,
		harmonicsY = 2,
		harmonicsZ = 2,
		baseLevelOffset = 0.0,
		breathingAmplitude = 0.0,
		breathingFrequency = 0.0,
		gravity = 175,
		speedScale = 1.25,
	},
} :: { [MutatorId]: MutatorSpec }

function GyroidConfig.fieldParamsForMutator(
	mutatorId: MutatorId,
	elapsedRoundSeconds: number?
): FieldParams
	local spec = GyroidConfig.Mutators[mutatorId] or GyroidConfig.Mutators.Standard
	local t = elapsedRoundSeconds or 0
	local offset = spec.baseLevelOffset
	if spec.breathingAmplitude ~= 0 then
		offset += spec.breathingAmplitude * math.sin(t * spec.breathingFrequency)
	end
	return {
		torusSize = GyroidConfig.TorusSize,
		harmonicsX = spec.harmonicsX,
		harmonicsY = spec.harmonicsY,
		harmonicsZ = spec.harmonicsZ,
		levelOffset = offset,
		gravity = spec.gravity,
		speedScale = spec.speedScale,
	}
end

return GyroidConfig
