--!strict

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type SliceAxis = "X" | "Z"

export type SliceId = {
	axis: SliceAxis,
	index: number, -- Fixed orthogonal tile coordinate (gz when axis == "X", gx when axis == "Z")
}

export type TileKind =
	"Empty"
	| "Ground"
	| "Brick"
	| "Question"
	| "UsedBlock"
	| "OneWay"
	| "Monolith"
	| "Hazard"

export type CoinMarker = {
	id: string,
	s: number,
	y: number,
}

export type PowerupKind = "Fireball" | "BigSize" | "Invincible" | "MultiJump" | "SuperSpeed"

export type PowerupMarker = {
	id: string,
	kind: PowerupKind,
	s: number,
	y: number,
}

export type PowerupDrop = {
	id: number,
	kind: PowerupKind,
	sliceId: SliceId,
	s: number,
	y: number,
	vy: number,
	lifetime: number,
}

export type FireballProjectile = {
	id: number,
	sliceId: SliceId,
	s: number,
	y: number,
	vs: number,
	vy: number,
	lifetime: number,
	alive: boolean,
}

export type EnemyArchetype =
	"Goomba"
	| "LocalKoopa"
	| "Shell"
	| "DimensionalKoopa"
	| "Hunter"
	| "Wanderer"
	| "Guardian"

export type EnemySpawnSpec = {
	spawnId: string,
	archetype: EnemyArchetype,
	s: number,
	y: number,
	dir: number,
}

export type IntersectionSpec = {
	ix: number,
	iz: number,
	gx: number,
	gz: number,
	exists: boolean,
	groundY: number,
	isLandmark: boolean,
	landmarkName: string?,
	isHubGate: boolean,
	hubGateLabel: string?,
}

export type SpanArchetype =
	"Flat"
	| "Stepped"
	| "GapBridge"
	| "HighLow"
	| "BarrierWall"
	| "BarrierChasm"

export type SpanData = {
	key: string,
	sliceId: SliceId,
	spanIndex: number, -- Lattice segment index k covering [k * LATTICE_SPACING, (k + 1) * LATTICE_SPACING]
	startTile: number,
	endTile: number,
	minY: number,
	maxY: number,
	archetype: SpanArchetype,
	isBarrier: boolean,
	tiles: { [number]: { [number]: TileKind } },
	coins: { CoinMarker },
	powerups: { PowerupMarker },
	enemySpawns: { EnemySpawnSpec },
	leftFlag: IntersectionSpec?,
	rightFlag: IntersectionSpec?,
}

export type PlayerMode = "Play2D" | "Transitioning"

export type TransitionPhase = "None" | "Activate" | "Reveal" | "Orbit" | "Collapse"

export type TransitionState = {
	active: boolean,
	phase: TransitionPhase,
	elapsed: number,
	totalDuration: number,
	fromSlice: SliceId,
	toSlice: SliceId,
	fromFacing: number,
	toFacing: number,
	orbitDirection: number, -- +1 or -1
	intersection: IntersectionSpec,
}

export type PlayerInput = {
	moveScreenX: number, -- -1 (screen left) to +1 (screen right)
	jumpHeld: boolean,
	jumpPressed: boolean,
	dropHeld: boolean,
	interactPressed: boolean,
	firePressed: boolean?,
	orbitDirectionPreference: number?, -- Optional +1 or -1 override
}

export type PlayerPowerups = {
	isBig: boolean,
	fireballTimer: number,
	fireCooldownTimer: number,
	invincibleTimer: number,
	multiJumpTimer: number,
	superSpeedTimer: number,
}

export type PlayerState = {
	sliceId: SliceId,
	s: number,
	y: number,
	vs: number,
	vy: number,
	width: number,
	height: number,
	onGround: boolean,
	coyoteTimer: number,
	jumpBufferTimer: number,
	dropThroughTimer: number,
	facingDir: number, -- +1 or -1 along current slice s
	cameraFacing: number, -- 0 (+Z normal), 1 (+X normal), 2 (-Z normal), 3 (-X normal)
	health: number,
	maxHealth: number,
	invulnTimer: number,
	flagCooldownTimer: number,
	coins: number,
	score: number,
	stompCombo: number,
	mode: PlayerMode,
	overlappingFlag: IntersectionSpec?,
	lastSafeIx: number,
	lastSafeIz: number,
	lastSafeGroundY: number,
	visitedIntersections: { [string]: boolean },
	reachedLandmarks: { [string]: boolean },
	powerups: PlayerPowerups,
}

export type LatticeCoord = {
	ix: number,
	iz: number,
}

export type EmergenceTelegraph = {
	id: number,
	entityId: number,
	archetype: EnemyArchetype,
	fromSliceId: SliceId,
	targetSliceId: SliceId,
	s: number,
	y: number,
	gx: number,
	gz: number,
	remaining: number,
	duration: number,
}

export type EntityState = {
	id: number,
	spawnKey: string?,
	archetype: EnemyArchetype,
	sliceId: SliceId,
	s: number,
	y: number,
	vs: number,
	vy: number,
	width: number,
	height: number,
	dir: number,
	onGround: boolean,
	alive: boolean,
	shellMoving: boolean,
	shellSafeTimer: number,
	flagCooldown: number,
	emergeTimer: number,
	pendingSliceId: SliceId?,
	pendingS: number?,
	targetIx: number?,
	targetIz: number?,
	guardianLoop: { LatticeCoord }?,
	guardianStep: number,
	aiTimer: number,
	cachedNextIx: number?,
	cachedNextIz: number?,
}

export type SimEventKind =
	"Jump"
	| "MultiJump"
	| "CoinCollected"
	| "BlockBumped"
	| "BlockBroken"
	| "PowerupCollected"
	| "PowerupDropped"
	| "FireballThrown"
	| "EnemyStomped"
	| "ShellKicked"
	| "PlayerDamaged"
	| "PlayerRespawned"
	| "FlagTransitionStarted"
	| "FlagTransitionCompleted"
	| "EnemyEmerging"
	| "LandmarkReached"

export type SimEvent = {
	kind: SimEventKind,
	sliceId: SliceId,
	s: number,
	y: number,
	detail: string?,
}

local Types = {}

return Types
