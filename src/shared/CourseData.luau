--!strict

local GravityField = require("./GravityField")
local MovingPlatform = require("./MovingPlatform")
local Trampoline = require("./Trampoline")
local Vec3 = require("./Vec3")

type Vec3 = Vec3.Vec3
type GravityZoneSpec = GravityField.GravityZoneSpec
type MovingPlatformSpec = MovingPlatform.MovingPlatformSpec
type TrampolineSpec = Trampoline.TrampolineSpec

export type RgbColor = {
	r: number,
	g: number,
	b: number,
}

export type StaticPartShape = "Block" | "Ball" | "Cylinder"

export type StaticGeometrySpec = {
	id: string,
	stage: number,
	shape: StaticPartShape,
	position: Vec3,
	size: Vec3,
	upVector: Vec3?,
	forwardVector: Vec3?,
	color: RgbColor,
	material: "SmoothPlastic" | "Neon" | "Glass" | "ForceField" | "Metal",
	transparency: number?,
	canCollide: boolean?,
	isHazard: boolean?,
	stabilizesPolarity: boolean?,
}

export type CheckpointSpec = {
	stage: number,
	title: string,
	subtitle: string,
	position: Vec3,
	size: Vec3,
	spawnUp: Vec3,
	spawnForward: Vec3,
	accentColor: RgbColor,
}

export type CourseValidationResult = {
	ok: boolean,
	errors: { string },
}

local CourseData = {}

CourseData.GAME_TITLE = "SINGULARITY DRIFT"
CourseData.VOID_RESPAWN_MIN_Y = -95
CourseData.VOID_RESPAWN_MAX_Y = 340
CourseData.VOID_RESPAWN_MAX_X = 240

local function rgb(r: number, g: number, b: number): RgbColor
	return { r = r / 255, g = g / 255, b = b / 255 }
end

local COLOR_DECK_DARK = rgb(26, 32, 48)
local COLOR_DECK_SLATE = rgb(36, 46, 68)
local COLOR_CYAN = rgb(0, 225, 255)
local COLOR_GOLD = rgb(255, 185, 40)
local COLOR_MAGENTA = rgb(235, 65, 255)
local COLOR_EMERALD = rgb(40, 245, 155)
local COLOR_VIOLET = rgb(135, 95, 255)
local COLOR_CORAL = rgb(255, 85, 110)
local COLOR_PLANET_ALPHA = rgb(44, 72, 130)
local COLOR_PLANET_BETA = rgb(92, 54, 140)
local COLOR_HAZARD = rgb(255, 45, 75)

CourseData.CHECKPOINTS = {
	{
		stage = 1,
		title = "STAGE 1: THE BREATHING WELL",
		subtitle = "Gravity pulses from 0.24G feather-float to 1.9G crush — jump in the cyan trough!",
		position = Vec3.new(0, 4, 0),
		size = Vec3.new(26, 2.5, 26),
		spawnUp = Vec3.UP,
		spawnForward = Vec3.new(0, 0, 1),
		accentColor = COLOR_CYAN,
	},
	{
		stage = 2,
		title = "STAGE 2: ORBITAL PLANETOIDS",
		subtitle = "Inverse-power spherical gravity (r^-1.7) — walk all 360° around floating worlds!",
		position = Vec3.new(0, 34, 180),
		size = Vec3.new(22, 2.5, 22),
		spawnUp = Vec3.UP,
		spawnForward = Vec3.new(0, 0, 1),
		accentColor = COLOR_VIOLET,
	},
	{
		stage = 3,
		title = "STAGE 3: HELICAL CORKSCREW",
		subtitle = "Down twists 450° down the tunnel — walls and ceilings become your floor!",
		position = Vec3.new(0, 52, 378),
		size = Vec3.new(22, 2.5, 22),
		spawnUp = Vec3.UP,
		spawnForward = Vec3.new(0, 0, 1),
		accentColor = COLOR_GOLD,
	},
	{
		stage = 4,
		title = "STAGE 4: PHASE-FLIP MIRROR HALL",
		subtitle = "Magenta trampolines invert your personal gravity (+G <-> -G) — bounce onto the ceiling!",
		position = Vec3.new(0, 52, 572),
		size = Vec3.new(22, 2.5, 22),
		spawnUp = Vec3.UP,
		spawnForward = Vec3.new(0, 0, 1),
		accentColor = COLOR_MAGENTA,
	},
	{
		stage = 5,
		title = "STAGE 5: MAGNETIC DIPOLE ARCH",
		subtitle = "Curved 3D magnetic field lines bend your mid-air flight from North to South pole!",
		position = Vec3.new(0, 56, 762),
		size = Vec3.new(22, 2.5, 22),
		spawnUp = Vec3.UP,
		spawnForward = Vec3.new(0, 0, 1),
		accentColor = COLOR_CORAL,
	},
	{
		stage = 6,
		title = "STAGE 6: LORENTZ VELOCITY WARP",
		subtitle = "Gravity depends on your velocity (v x B + speed^2 lift) — fast launches bend into banked glides!",
		position = Vec3.new(0, 60, 952),
		size = Vec3.new(22, 2.5, 22),
		spawnUp = Vec3.UP,
		spawnForward = Vec3.new(0, 0, 1),
		accentColor = COLOR_CYAN,
	},
	{
		stage = 7,
		title = "STAGE 7: WAVE INTERFERENCE & RESONANCE",
		subtitle = "Traveling gravity waves invert mid-air! Chain Emerald trampolines for up to 1.9x combo boost!",
		position = Vec3.new(0, 68, 1138),
		size = Vec3.new(22, 2.5, 22),
		spawnUp = Vec3.UP,
		spawnForward = Vec3.new(0, 0, 1),
		accentColor = COLOR_EMERALD,
	},
	{
		stage = 8,
		title = "STAGE 8: BINARY SINGULARITY GAUNTLET",
		subtitle = "Twin orbiting black/white cores warp space-time — slingshot to the Singularity Crown!",
		position = Vec3.new(0, 104, 1322),
		size = Vec3.new(24, 2.5, 24),
		spawnUp = Vec3.UP,
		spawnForward = Vec3.new(0, 0, 1),
		accentColor = COLOR_GOLD,
	},
	{
		stage = 9,
		title = "SUMMIT: THE SINGULARITY CROWN",
		subtitle = "You conquered all 8 nonlinear gravity fields! Press Stage 1 to speedrun again.",
		position = Vec3.new(0, 136, 1522),
		size = Vec3.new(32, 3, 32),
		spawnUp = Vec3.UP,
		spawnForward = Vec3.new(0, 0, -1),
		accentColor = COLOR_GOLD,
	},
} :: { CheckpointSpec }

CourseData.GRAVITY_ZONES = {
	-- Stage 1: Tidal Breathing Pulse
	{
		id = "zone_1_tidal",
		name = "Tidal Pulse Well",
		modeLabel = "TIDAL PULSE (sin^4)",
		kind = "tidal_pulse",
		priority = 2,
		shape = "box",
		center = Vec3.new(0, 28, 100),
		halfExtents = Vec3.new(65, 55, 68),
		radius = 0,
		falloff = 10,
		baseG = 1.0,
		pulseFreq = 1.35,
		spatialFreq = 0.022,
		swayAmp = 0.30,
		swayFreq = 0.85,
	},
	-- Stage 2: Planetoid Alpha & Planetoid Beta spherical inverse-power wells
	{
		id = "zone_2_planet_alpha",
		name = "Planetoid Alpha Core",
		modeLabel = "SPHERICAL CORE (r^-1.65)",
		kind = "radial_core",
		priority = 5,
		shape = "sphere",
		center = Vec3.new(0, 36, 242),
		halfExtents = Vec3.ZERO,
		radius = 48,
		falloff = 12,
		baseG = 1.08,
		coreRadius = 21,
		exponent = 1.65,
	},
	{
		id = "zone_2_planet_beta",
		name = "Planetoid Beta Core",
		modeLabel = "SPHERICAL CORE (r^-1.80)",
		kind = "radial_core",
		priority = 6,
		shape = "sphere",
		center = Vec3.new(14, 48, 322),
		halfExtents = Vec3.ZERO,
		radius = 46,
		falloff = 12,
		baseG = 1.12,
		coreRadius = 19,
		exponent = 1.80,
	},
	-- Stage 3: Helical Corkscrew Vortex
	{
		id = "zone_3_corkscrew",
		name = "Helical Corkscrew Tunnel",
		modeLabel = "HELICAL TWIST (360°+)",
		kind = "helical_corkscrew",
		priority = 4,
		shape = "box",
		center = Vec3.new(0, 62, 476),
		halfExtents = Vec3.new(48, 48, 78),
		radius = 0,
		falloff = 10,
		baseG = 1.04,
		twistStartZ = 400,
		twistPeriodZ = 124,
		twistHarmonicAmp = 0.25,
		radialPullG = 0.30,
		pulseFreq = 0.14,
	},
	-- Stage 4: Phase-Flip Mirror Hall (slight canted uniform field; trampolines flip polarity!)
	{
		id = "zone_4_mirror",
		name = "Bipolar Mirror Chamber",
		modeLabel = "BIPOLAR MIRROR CHAMBER",
		kind = "uniform_tilted",
		priority = 3,
		shape = "box",
		center = Vec3.new(0, 72, 668),
		halfExtents = Vec3.new(55, 48, 78),
		radius = 0,
		falloff = 10,
		baseG = 0.94,
		direction = Vec3.new(0.06, -1, 0),
	},
	-- Stage 5: Magnetic Dipole Saddle
	{
		id = "zone_5_dipole",
		name = "Magnetic Dipole Arch",
		modeLabel = "3D MAGNETIC DIPOLE",
		kind = "magnetic_dipole",
		priority = 4,
		shape = "box",
		center = Vec3.new(0, 72, 858),
		halfExtents = Vec3.new(68, 56, 78),
		radius = 0,
		falloff = 12,
		baseG = 0.98,
		poleNorth = Vec3.new(-24, 72, 824),
		poleSouth = Vec3.new(24, 72, 892),
		dipoleSoftening = 25,
	},
	-- Stage 6: Lorentz Velocity Warp
	{
		id = "zone_6_lorentz",
		name = "Lorentz Velocity Corridor",
		modeLabel = "LORENTZ WARP (g(v))",
		kind = "lorentz_velocity",
		priority = 4,
		shape = "box",
		center = Vec3.new(0, 74, 1046),
		halfExtents = Vec3.new(68, 56, 76),
		radius = 0,
		falloff = 10,
		baseG = 1.32,
		magneticAxis = Vec3.new(0, -1, 0.15),
		lorentzGain = 1.85,
		liftGainG = 1.08,
		referenceSpeed = 30,
	},
	-- Stage 7: Standing-Wave Interference
	{
		id = "zone_7_waves",
		name = "Gravity Wave Interference Sea",
		modeLabel = "SIGNED-QUAD WAVE (+/-G)",
		kind = "standing_wave",
		priority = 4,
		shape = "box",
		center = Vec3.new(0, 88, 1230),
		halfExtents = Vec3.new(68, 60, 74),
		radius = 0,
		falloff = 10,
		baseG = 1.0,
		pulseFreq = 1.38,
		spatialFreq = 0.048,
		waveAmpX = 0.36,
		waveAmpZ = 0.16,
	},
	-- Stage 8: Binary Orbiting Singularity Gauntlet
	{
		id = "zone_8_singularity",
		name = "Binary Singularity Maelstrom",
		modeLabel = "BINARY SINGULARITY",
		kind = "binary_singularity",
		priority = 5,
		shape = "box",
		center = Vec3.new(0, 122, 1422),
		halfExtents = Vec3.new(75, 68, 82),
		radius = 0,
		falloff = 12,
		baseG = 1.02,
		coreRadius = 25,
		binaryOrbitRadius = 26,
		binaryOrbitFreq = 0.72,
	},
} :: { GravityZoneSpec }

local function buildStaticGeometry(): { StaticGeometrySpec }
	local parts: { StaticGeometrySpec } = {}
	local function add(spec: StaticGeometrySpec)
		table.insert(parts, spec)
	end

	-- =========================================================
	-- STAGE 1: THE BREATHING WELL (Z = 20..170)
	-- =========================================================
	add({
		id = "s1_step_1",
		stage = 1,
		shape = "Block",
		position = Vec3.new(0, 5, 32),
		size = Vec3.new(18, 2, 18),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	add({
		id = "s1_step_2",
		stage = 1,
		shape = "Block",
		position = Vec3.new(-8, 9, 58),
		size = Vec3.new(16, 2, 16),
		color = COLOR_DECK_DARK,
		material = "SmoothPlastic",
	})
	add({
		id = "s1_pad_deck",
		stage = 1,
		shape = "Block",
		position = Vec3.new(0, 12, 114),
		size = Vec3.new(20, 2.5, 20),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	-- High drop perch next to trampoline tr_1a to reward supernonlinear impact amplification!
	add({
		id = "s1_high_drop_perch",
		stage = 1,
		shape = "Block",
		position = Vec3.new(14, 24, 114),
		size = Vec3.new(10, 2, 12),
		color = COLOR_CYAN,
		material = "Glass",
		transparency = 0.2,
	})
	add({
		id = "s1_upper_landing",
		stage = 1,
		shape = "Block",
		position = Vec3.new(0, 33, 154),
		size = Vec3.new(20, 2.5, 20),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})

	-- =========================================================
	-- STAGE 2: ORBITAL PLANETOIDS (Z = 195..365)
	-- =========================================================
	add({
		id = "s2_entry_bridge",
		stage = 2,
		shape = "Block",
		position = Vec3.new(0, 44, 206),
		size = Vec3.new(12, 2, 20),
		upVector = Vec3.unit(Vec3.new(0, 0.92, -0.39)),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	-- Planetoid Alpha (Solid walkable sphere + glowing inner core!)
	add({
		id = "s2_planet_alpha",
		stage = 2,
		shape = "Ball",
		position = Vec3.new(0, 36, 242),
		size = Vec3.new(42, 42, 42),
		color = COLOR_PLANET_ALPHA,
		material = "SmoothPlastic",
	})
	add({
		id = "s2_planet_alpha_ring",
		stage = 2,
		shape = "Cylinder",
		position = Vec3.new(0, 36, 242),
		size = Vec3.new(1.5, 52, 52),
		color = COLOR_CYAN,
		material = "Neon",
		transparency = 0.45,
		canCollide = false,
	})
	-- Planetoid Beta
	add({
		id = "s2_planet_beta",
		stage = 2,
		shape = "Ball",
		position = Vec3.new(14, 48, 322),
		size = Vec3.new(38, 38, 38),
		color = COLOR_PLANET_BETA,
		material = "SmoothPlastic",
	})
	add({
		id = "s2_planet_beta_ring",
		stage = 2,
		shape = "Cylinder",
		position = Vec3.new(14, 48, 322),
		size = Vec3.new(1.5, 48, 48),
		color = COLOR_MAGENTA,
		material = "Neon",
		transparency = 0.45,
		canCollide = false,
	})
	add({
		id = "s2_exit_island",
		stage = 2,
		shape = "Block",
		position = Vec3.new(4, 52, 356),
		size = Vec3.new(16, 2, 14),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})

	-- =========================================================
	-- STAGE 3: HELICAL CORKSCREW (Z = 398..556, axis at X=0, Y=62)
	-- =========================================================
	-- Build 10 helical ribbon platforms spiralling 405 degrees around the tunnel perimeter!
	local twistStartZ = 400
	local twistPeriodZ = 124
	for i = 0, 9 do
		local z = 402 + i * 15
		local relZ = z - twistStartZ
		local theta = (2 * math.pi * relZ / twistPeriodZ) + 0.25 * math.sin(0.075 * relZ)
		local downX = math.sin(theta)
		local downY = -math.cos(theta)
		local radius = 17
		local cx = downX * radius
		local cy = 62 + downY * radius
		local localUp = Vec3.unit(Vec3.new(-downX, -downY, 0))
		add({
			id = `s3_helix_deck_{i + 1}`,
			stage = 3,
			shape = "Block",
			position = Vec3.new(cx, cy, z),
			size = Vec3.new(16, 2.2, 17),
			upVector = localUp,
			forwardVector = Vec3.new(0, 0, 1),
			color = if i % 2 == 0 then COLOR_DECK_SLATE else COLOR_DECK_DARK,
			material = "SmoothPlastic",
		})
	end
	-- Neon Laser Hazard Bar rotating visually across center axis so players walk the walls & ceiling!
	add({
		id = "s3_center_core_hazard",
		stage = 3,
		shape = "Block",
		position = Vec3.new(0, 62, 472),
		size = Vec3.new(4.5, 4.5, 110),
		color = COLOR_HAZARD,
		material = "Neon",
		isHazard = true,
	})

	-- =========================================================
	-- STAGE 4: PHASE-FLIP MIRROR HALL (Z = 590..748)
	-- =========================================================
	-- Floor launch deck 1
	add({
		id = "s4_floor_1",
		stage = 4,
		shape = "Block",
		position = Vec3.new(0, 50, 600),
		size = Vec3.new(18, 2, 18),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	-- Mirrored Ceiling Island 1 (player walks UPSIDE DOWN under Y = 92!)
	add({
		id = "s4_ceiling_1",
		stage = 4,
		shape = "Block",
		position = Vec3.new(0, 92, 626),
		size = Vec3.new(20, 2.5, 24),
		upVector = Vec3.DOWN,
		color = COLOR_DECK_DARK,
		material = "SmoothPlastic",
	})
	-- Mirrored Ceiling Island 2 (after ceiling moving platform mp_4a)
	add({
		id = "s4_ceiling_2",
		stage = 4,
		shape = "Block",
		position = Vec3.new(0, 92, 676),
		size = Vec3.new(20, 2.5, 20),
		upVector = Vec3.DOWN,
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	-- Mid Floor Island 2
	add({
		id = "s4_floor_2",
		stage = 4,
		shape = "Block",
		position = Vec3.new(0, 50, 704),
		size = Vec3.new(20, 2.5, 20),
		color = COLOR_DECK_DARK,
		material = "SmoothPlastic",
	})
	-- Final Ceiling Sprint + Stabilizer Gate dropping cleanly onto Checkpoint 5
	add({
		id = "s4_ceiling_3",
		stage = 4,
		shape = "Block",
		position = Vec3.new(0, 90, 732),
		size = Vec3.new(18, 2.5, 20),
		upVector = Vec3.DOWN,
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	add({
		id = "s4_polarity_stabilizer_field",
		stage = 4,
		shape = "Block",
		position = Vec3.new(0, 78, 748),
		size = Vec3.new(22, 26, 3),
		color = COLOR_CYAN,
		material = "ForceField",
		transparency = 0.45,
		canCollide = false,
		stabilizesPolarity = true,
	})

	-- =========================================================
	-- STAGE 5: MAGNETIC DIPOLE ARCH (Z = 785..938)
	-- =========================================================
	add({
		id = "s5_launch_deck",
		stage = 5,
		shape = "Block",
		position = Vec3.new(0, 56, 790),
		size = Vec3.new(18, 2.5, 18),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	-- Visual North & South Magnetic Pole Spheres
	add({
		id = "s5_north_pole_orb",
		stage = 5,
		shape = "Ball",
		position = Vec3.new(-24, 72, 824),
		size = Vec3.new(14, 14, 14),
		color = COLOR_CORAL,
		material = "Neon",
	})
	add({
		id = "s5_south_pole_orb",
		stage = 5,
		shape = "Ball",
		position = Vec3.new(24, 72, 892),
		size = Vec3.new(14, 14, 14),
		color = COLOR_CYAN,
		material = "Neon",
	})
	-- Tilted Saddle Mid-Deck aligned with dipole field!
	add({
		id = "s5_saddle_deck",
		stage = 5,
		shape = "Block",
		position = Vec3.new(4, 72, 858),
		size = Vec3.new(20, 2.5, 20),
		upVector = Vec3.unit(Vec3.new(-0.35, 0.90, -0.25)),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	add({
		id = "s5_exit_deck",
		stage = 5,
		shape = "Block",
		position = Vec3.new(0, 59, 926),
		size = Vec3.new(18, 2.5, 16),
		color = COLOR_DECK_DARK,
		material = "SmoothPlastic",
	})

	-- =========================================================
	-- STAGE 6: LORENTZ VELOCITY WARP (Z = 975..1122)
	-- =========================================================
	add({
		id = "s6_runway_1",
		stage = 6,
		shape = "Block",
		position = Vec3.new(0, 60, 980),
		size = Vec3.new(16, 2.5, 22),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	-- Banked Wall-Glide Ribbon 1 (Lorentz v x B pushes fast Z-runners sideways & upward!)
	add({
		id = "s6_bank_ribbon_1",
		stage = 6,
		shape = "Block",
		position = Vec3.new(14, 68, 1028),
		size = Vec3.new(18, 2.2, 34),
		upVector = Vec3.unit(Vec3.new(-0.52, 0.85, 0)),
		color = COLOR_DECK_DARK,
		material = "SmoothPlastic",
	})
	add({
		id = "s6_bank_ribbon_2",
		stage = 6,
		shape = "Block",
		position = Vec3.new(-10, 72, 1084),
		size = Vec3.new(18, 2.2, 32),
		upVector = Vec3.unit(Vec3.new(0.45, 0.89, 0)),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})

	-- =========================================================
	-- STAGE 7: WAVE INTERFERENCE & RESONANCE POGO (Z = 1160..1305)
	-- =========================================================
	add({
		id = "s7_pogo_island_1",
		stage = 7,
		shape = "Block",
		position = Vec3.new(0, 68, 1166),
		size = Vec3.new(16, 2.5, 16),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	add({
		id = "s7_pogo_island_2",
		stage = 7,
		shape = "Block",
		position = Vec3.new(-12, 74, 1218),
		size = Vec3.new(16, 2.5, 16),
		color = COLOR_DECK_DARK,
		material = "SmoothPlastic",
	})
	add({
		id = "s7_pogo_island_3",
		stage = 7,
		shape = "Block",
		position = Vec3.new(10, 84, 1272),
		size = Vec3.new(16, 2.5, 16),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})

	-- =========================================================
	-- STAGE 8: BINARY SINGULARITY GAUNTLET (Z = 1345..1505)
	-- =========================================================
	add({
		id = "s8_gauntlet_entry",
		stage = 8,
		shape = "Block",
		position = Vec3.new(0, 105, 1352),
		size = Vec3.new(18, 2.5, 18),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	add({
		id = "s8_mid_sanctuary",
		stage = 8,
		shape = "Block",
		position = Vec3.new(0, 118, 1422),
		size = Vec3.new(18, 2.5, 18),
		color = COLOR_DECK_DARK,
		material = "SmoothPlastic",
	})
	add({
		id = "s8_final_launchpad",
		stage = 8,
		shape = "Block",
		position = Vec3.new(0, 124, 1476),
		size = Vec3.new(18, 2.5, 18),
		color = COLOR_DECK_SLATE,
		material = "SmoothPlastic",
	})
	-- Golden Victory Halo Arch before Summit Checkpoint 9
	add({
		id = "s8_victory_arch",
		stage = 8,
		shape = "Cylinder",
		position = Vec3.new(0, 146, 1500),
		size = Vec3.new(2, 30, 30),
		upVector = Vec3.new(1, 0, 0),
		color = COLOR_GOLD,
		material = "Neon",
		transparency = 0.25,
		canCollide = false,
	})

	return parts
end

CourseData.STATIC_GEOMETRY = buildStaticGeometry()

CourseData.MOVING_PLATFORMS = {
	-- Stage 1
	{
		id = "mp_1a",
		stage = 1,
		kind = "linear_oscillator",
		size = Vec3.new(14, 2, 14),
		color = COLOR_CYAN,
		origin = Vec3.new(-4, 10, 74),
		target = Vec3.new(4, 13, 96),
		frequency = 1.15,
		phase = 0,
	},
	{
		id = "mp_1b",
		stage = 1,
		kind = "pendulum_arc",
		size = Vec3.new(13, 2, 13),
		color = COLOR_CYAN,
		origin = Vec3.new(0, 44, 134),
		axis = Vec3.new(0, 0, 1),
		radius = 18,
		swingAngleRad = 0.55,
		frequency = 1.1,
		phase = 0.4,
	},
	-- Stage 2: Orbiting Moons around Planetoid Alpha & Beta (orienting radially outward!)
	{
		id = "mp_2a",
		stage = 2,
		kind = "orbital_ring",
		size = Vec3.new(12, 2, 12),
		color = COLOR_VIOLET,
		origin = Vec3.new(0, 36, 242),
		axis = Vec3.new(1, 0, 0),
		radius = 30,
		frequency = 0.55,
		phase = 0,
		orientRadiallyFromOrigin = true,
	},
	{
		id = "mp_2b",
		stage = 2,
		kind = "orbital_ring",
		size = Vec3.new(12, 2, 12),
		color = COLOR_VIOLET,
		origin = Vec3.new(0, 36, 242),
		axis = Vec3.new(1, 0, 0),
		radius = 30,
		frequency = 0.55,
		phase = math.pi,
		orientRadiallyFromOrigin = true,
	},
	{
		id = "mp_2c",
		stage = 2,
		kind = "linear_oscillator",
		size = Vec3.new(13, 2, 13),
		color = COLOR_MAGENTA,
		origin = Vec3.new(4, 44, 276),
		target = Vec3.new(10, 50, 294),
		frequency = 1.05,
		phase = 0.5,
	},
	-- Stage 3: Wall & Ceiling Gliders inside Helical Corkscrew
	{
		id = "mp_3a",
		stage = 3,
		kind = "linear_oscillator",
		size = Vec3.new(14, 2, 14),
		color = COLOR_GOLD,
		origin = Vec3.new(0, 79, 456),
		target = Vec3.new(0, 79, 480),
		frequency = 1.2,
		phase = 0,
		fixedUp = Vec3.DOWN, -- Ceiling glider!
	},
	{
		id = "mp_3b",
		stage = 3,
		kind = "linear_oscillator",
		size = Vec3.new(14, 2, 14),
		color = COLOR_GOLD,
		origin = Vec3.new(0, 46, 536),
		target = Vec3.new(0, 52, 554),
		frequency = 1.25,
		phase = 1.2,
	},
	-- Stage 4: Upside-Down Ceiling Ferry & Floor Ferry
	{
		id = "mp_4a",
		stage = 4,
		kind = "linear_oscillator",
		size = Vec3.new(15, 2, 15),
		color = COLOR_MAGENTA,
		origin = Vec3.new(0, 92, 644),
		target = Vec3.new(0, 92, 660),
		frequency = 1.2,
		phase = 0,
		fixedUp = Vec3.DOWN,
	},
	{
		id = "mp_4b",
		stage = 4,
		kind = "lissajous_3d",
		size = Vec3.new(15, 2, 15),
		color = COLOR_CYAN,
		origin = Vec3.new(0, 52, 690),
		amplitude = Vec3.new(10, 2.5, 6),
		frequency = 0.9,
		freqY = 1.8,
		freqZ = 0.9,
		phase = 0,
	},
	-- Stage 5: Dipole Lissajous & Pendulum Ferries
	{
		id = "mp_5a",
		stage = 5,
		kind = "lissajous_3d",
		size = Vec3.new(15, 2, 15),
		color = COLOR_CORAL,
		origin = Vec3.new(-6, 68, 826),
		amplitude = Vec3.new(10, 4, 10),
		frequency = 0.85,
		freqY = 1.7,
		freqZ = 0.85,
		phase = 0.3,
	},
	{
		id = "mp_5b",
		stage = 5,
		kind = "pendulum_arc",
		size = Vec3.new(15, 2, 15),
		color = COLOR_CYAN,
		origin = Vec3.new(6, 86, 896),
		axis = Vec3.new(1, 0, 0),
		radius = 22,
		swingAngleRad = 0.55,
		frequency = 1.05,
		phase = 0,
	},
	-- Stage 6: High-speed Lorentz Ferries
	{
		id = "mp_6a",
		stage = 6,
		kind = "linear_oscillator",
		size = Vec3.new(15, 2, 16),
		color = COLOR_CYAN,
		origin = Vec3.new(4, 66, 1054),
		target = Vec3.new(-4, 70, 1064),
		frequency = 1.3,
		phase = 0,
	},
	{
		id = "mp_6b",
		stage = 6,
		kind = "linear_oscillator",
		size = Vec3.new(15, 2, 16),
		color = COLOR_CYAN,
		origin = Vec3.new(-4, 69, 1106),
		target = Vec3.new(0, 68, 1122),
		frequency = 1.2,
		phase = 0.8,
	},
	-- Stage 7: Wave-Surfing Pogo Platforms
	{
		id = "mp_7a",
		stage = 7,
		kind = "linear_oscillator",
		size = Vec3.new(15, 2, 15),
		color = COLOR_EMERALD,
		origin = Vec3.new(-6, 71, 1192),
		target = Vec3.new(6, 75, 1192),
		frequency = 1.0,
		phase = 0,
	},
	{
		id = "mp_7b",
		stage = 7,
		kind = "lissajous_3d",
		size = Vec3.new(15, 2, 15),
		color = COLOR_EMERALD,
		origin = Vec3.new(0, 79, 1246),
		amplitude = Vec3.new(9, 3, 7),
		frequency = 0.85,
		freqY = 1.7,
		freqZ = 0.85,
		phase = 0.6,
	},
	{
		id = "mp_7c",
		stage = 7,
		kind = "linear_oscillator",
		size = Vec3.new(15, 2, 15),
		color = COLOR_EMERALD,
		origin = Vec3.new(4, 92, 1298),
		target = Vec3.new(0, 102, 1306),
		frequency = 1.05,
		phase = 0.2,
	},
	-- Stage 8: Singularity Orbiters (plus Binary Visual Core Markers!)
	{
		id = "mp_8a",
		stage = 8,
		kind = "orbital_ring",
		size = Vec3.new(15, 2, 15),
		color = COLOR_GOLD,
		origin = Vec3.new(0, 112, 1386),
		axis = Vec3.unit(Vec3.new(0, 1, 0.2)),
		radius = 18,
		secondaryRadius = 14,
		frequency = 0.78,
		phase = 0,
	},
	{
		id = "mp_8b",
		stage = 8,
		kind = "orbital_ring",
		size = Vec3.new(15, 2, 15),
		color = COLOR_GOLD,
		origin = Vec3.new(0, 112, 1386),
		axis = Vec3.unit(Vec3.new(0, 1, 0.2)),
		radius = 18,
		secondaryRadius = 14,
		frequency = 0.78,
		phase = math.pi,
	},
	{
		id = "mp_8c",
		stage = 8,
		kind = "lissajous_3d",
		size = Vec3.new(16, 2, 16),
		color = COLOR_MAGENTA,
		origin = Vec3.new(0, 122, 1450),
		amplitude = Vec3.new(12, 4, 10),
		frequency = 0.85,
		freqY = 1.7,
		freqZ = 0.85,
		phase = 0,
	},
} :: { MovingPlatformSpec }

CourseData.TRAMPOLINES = {
	-- Stage 1: Elastic Boost Pad (rewards dropping from s1_high_drop_perch or hitting low-G trough)
	{
		id = "tr_1a",
		stage = 1,
		kind = "elastic_boost",
		position = Vec3.new(0, 13.6, 116),
		size = Vec3.new(10, 1.2, 10),
		normal = Vec3.unit(Vec3.new(0, 0.90, 0.44)),
		tangentDirection = Vec3.new(0, 0, 1),
		baseLaunchSpeed = 98,
		maxLaunchSpeed = 165,
		restitutionGain = 0.75,
		restitutionExponent = 1.25,
		tangentBoostSpeed = 42,
	},
	-- Stage 2: Radial Vector Cannons mounted on Planetoid Alpha & Planetoid Beta!
	{
		id = "tr_2a",
		stage = 2,
		kind = "vector_cannon",
		position = Vec3.new(0, 40, 263),
		size = Vec3.new(9, 1.4, 9),
		normal = Vec3.unit(Vec3.new(0.12, 0.42, 0.90)),
		tangentDirection = Vec3.new(0.15, 0.5, 1),
		baseLaunchSpeed = 104,
		maxLaunchSpeed = 150,
		restitutionGain = 0.45,
		tangentBoostSpeed = 36,
	},
	{
		id = "tr_2b",
		stage = 2,
		kind = "vector_cannon",
		position = Vec3.new(12, 56, 339),
		size = Vec3.new(9, 1.4, 9),
		normal = Vec3.unit(Vec3.new(-0.22, 0.55, 0.80)),
		tangentDirection = Vec3.new(-0.25, 0.2, 1),
		baseLaunchSpeed = 96,
		maxLaunchSpeed = 145,
		restitutionGain = 0.45,
		tangentBoostSpeed = 44,
	},
	-- Stage 3: Wall & Ceiling Trampolines inside Helical Corkscrew
	{
		id = "tr_3a",
		stage = 3,
		kind = "elastic_boost",
		position = Vec3.new(15.6, 62, 432),
		size = Vec3.new(8.5, 1.2, 8.5),
		normal = Vec3.unit(Vec3.new(-0.82, 0.35, 0.45)),
		tangentDirection = Vec3.new(0, 0.4, 1),
		baseLaunchSpeed = 86,
		maxLaunchSpeed = 135,
		restitutionGain = 0.5,
		tangentBoostSpeed = 36,
	},
	{
		id = "tr_3b",
		stage = 3,
		kind = "vector_cannon",
		position = Vec3.new(-15.6, 62, 492),
		size = Vec3.new(8.5, 1.2, 8.5),
		normal = Vec3.unit(Vec3.new(0.75, -0.25, 0.61)),
		tangentDirection = Vec3.new(0.2, -0.3, 1),
		baseLaunchSpeed = 92,
		maxLaunchSpeed = 140,
		restitutionGain = 0.5,
		tangentBoostSpeed = 42,
	},
	-- Stage 4: Phase-Flip Trampolines (Invert Personal Gravity +G <-> -G!)
	{
		id = "tr_4a",
		stage = 4,
		kind = "phase_flip",
		position = Vec3.new(0, 51.5, 603),
		size = Vec3.new(10, 1.2, 10),
		normal = Vec3.unit(Vec3.new(0, 0.92, 0.39)),
		tangentDirection = Vec3.new(0, 0, 1),
		baseLaunchSpeed = 74,
		maxLaunchSpeed = 120,
		restitutionGain = 0.4,
		tangentBoostSpeed = 28,
		phaseDurationSec = 14,
	},
	{
		id = "tr_4b",
		stage = 4,
		kind = "phase_flip",
		position = Vec3.new(0, 90.3, 678),
		size = Vec3.new(10, 1.2, 10),
		normal = Vec3.unit(Vec3.new(0, -0.92, 0.39)),
		tangentDirection = Vec3.new(0, 0, 1),
		baseLaunchSpeed = 74,
		maxLaunchSpeed = 120,
		restitutionGain = 0.4,
		tangentBoostSpeed = 28,
		phaseDurationSec = 14,
	},
	{
		id = "tr_4c",
		stage = 4,
		kind = "phase_flip",
		position = Vec3.new(0, 51.5, 707),
		size = Vec3.new(10, 1.2, 10),
		normal = Vec3.unit(Vec3.new(0, 0.90, 0.44)),
		tangentDirection = Vec3.new(0, 0, 1),
		baseLaunchSpeed = 78,
		maxLaunchSpeed = 125,
		restitutionGain = 0.4,
		tangentBoostSpeed = 30,
		phaseDurationSec = 12,
	},
	-- Stage 5: Magnetic Dipole Field-Line Launchers
	{
		id = "tr_5a",
		stage = 5,
		kind = "vector_cannon",
		position = Vec3.new(0, 57.6, 793),
		size = Vec3.new(10, 1.2, 10),
		normal = Vec3.unit(Vec3.new(-0.15, 0.84, 0.52)),
		tangentDirection = Vec3.new(-0.15, 0.3, 1),
		baseLaunchSpeed = 94,
		maxLaunchSpeed = 145,
		restitutionGain = 0.55,
		tangentBoostSpeed = 44,
	},
	{
		id = "tr_5b",
		stage = 5,
		kind = "elastic_boost",
		position = Vec3.new(4, 73.6, 861),
		size = Vec3.new(10, 1.2, 10),
		normal = Vec3.unit(Vec3.new(-0.22, 0.86, 0.46)),
		tangentDirection = Vec3.new(0.1, 0.2, 1),
		baseLaunchSpeed = 92,
		maxLaunchSpeed = 148,
		restitutionGain = 0.65,
		tangentBoostSpeed = 42,
	},
	-- Stage 6: Lorentz High-Velocity Warp Cannons
	{
		id = "tr_6a",
		stage = 6,
		kind = "vector_cannon",
		position = Vec3.new(0, 61.6, 987),
		size = Vec3.new(10, 1.2, 10),
		normal = Vec3.unit(Vec3.new(0.18, 0.68, 0.71)),
		tangentDirection = Vec3.new(0.25, 0.15, 1),
		baseLaunchSpeed = 96,
		maxLaunchSpeed = 155,
		restitutionGain = 0.55,
		tangentBoostSpeed = 58,
	},
	{
		id = "tr_6b",
		stage = 6,
		kind = "vector_cannon",
		position = Vec3.new(13, 69.5, 1040),
		size = Vec3.new(9, 1.2, 9),
		normal = Vec3.unit(Vec3.new(-0.38, 0.74, 0.55)),
		tangentDirection = Vec3.new(-0.32, 0.15, 1),
		baseLaunchSpeed = 94,
		maxLaunchSpeed = 150,
		restitutionGain = 0.55,
		tangentBoostSpeed = 56,
	},
	{
		id = "tr_6c",
		stage = 6,
		kind = "elastic_boost",
		position = Vec3.new(-9, 73.5, 1096),
		size = Vec3.new(9, 1.2, 9),
		normal = Vec3.unit(Vec3.new(0.24, 0.78, 0.58)),
		tangentDirection = Vec3.new(0.2, 0.1, 1),
		baseLaunchSpeed = 88,
		maxLaunchSpeed = 145,
		restitutionGain = 0.6,
		tangentBoostSpeed = 48,
	},
	-- Stage 7: Emerald Resonance-Chain Pogo Pads (including mounted on Moving Platforms!)
	{
		id = "tr_7a",
		stage = 7,
		kind = "resonance_chain",
		position = Vec3.new(0, 69.6, 1168),
		size = Vec3.new(9.5, 1.2, 9.5),
		normal = Vec3.unit(Vec3.new(0, 0.88, 0.47)),
		tangentDirection = Vec3.new(0, 0, 1),
		baseLaunchSpeed = 82,
		maxLaunchSpeed = 165,
		restitutionGain = 0.55,
		tangentBoostSpeed = 34,
	},
	{
		id = "tr_7b",
		stage = 7,
		kind = "resonance_chain",
		position = Vec3.new(0, 73, 1192),
		size = Vec3.new(8.5, 1.2, 8.5),
		normal = Vec3.unit(Vec3.new(-0.12, 0.88, 0.46)),
		tangentDirection = Vec3.new(-0.2, 0, 1),
		baseLaunchSpeed = 82,
		maxLaunchSpeed = 165,
		restitutionGain = 0.55,
		tangentBoostSpeed = 34,
		mountedOnPlatformId = "mp_7a",
		localOffset = Vec3.new(0, 1.6, 0),
	},
	{
		id = "tr_7c",
		stage = 7,
		kind = "resonance_chain",
		position = Vec3.new(-12, 75.6, 1220),
		size = Vec3.new(9.5, 1.2, 9.5),
		normal = Vec3.unit(Vec3.new(0.18, 0.86, 0.48)),
		tangentDirection = Vec3.new(0.22, 0, 1),
		baseLaunchSpeed = 84,
		maxLaunchSpeed = 170,
		restitutionGain = 0.55,
		tangentBoostSpeed = 36,
	},
	{
		id = "tr_7d",
		stage = 7,
		kind = "resonance_chain",
		position = Vec3.new(0, 81, 1246),
		size = Vec3.new(8.5, 1.2, 8.5),
		normal = Vec3.unit(Vec3.new(0.15, 0.87, 0.47)),
		tangentDirection = Vec3.new(0.18, 0, 1),
		baseLaunchSpeed = 86,
		maxLaunchSpeed = 175,
		restitutionGain = 0.55,
		tangentBoostSpeed = 38,
		mountedOnPlatformId = "mp_7b",
		localOffset = Vec3.new(0, 1.6, 0),
	},
	{
		id = "tr_7e",
		stage = 7,
		kind = "resonance_chain",
		position = Vec3.new(10, 85.6, 1274),
		size = Vec3.new(9.5, 1.2, 9.5),
		normal = Vec3.unit(Vec3.new(-0.14, 0.86, 0.49)),
		tangentDirection = Vec3.new(-0.18, 0.15, 1),
		baseLaunchSpeed = 90,
		maxLaunchSpeed = 185,
		restitutionGain = 0.55,
		tangentBoostSpeed = 42,
	},
	-- Stage 8: Singularity Finale Trampolines
	{
		id = "tr_8a",
		stage = 8,
		kind = "elastic_boost",
		position = Vec3.new(0, 106.6, 1356),
		size = Vec3.new(10, 1.2, 10),
		normal = Vec3.unit(Vec3.new(0, 0.88, 0.47)),
		tangentDirection = Vec3.new(0, 0, 1),
		baseLaunchSpeed = 90,
		maxLaunchSpeed = 150,
		restitutionGain = 0.6,
		tangentBoostSpeed = 38,
	},
	{
		id = "tr_8b",
		stage = 8,
		kind = "resonance_chain",
		position = Vec3.new(0, 119.6, 1424),
		size = Vec3.new(10, 1.2, 10),
		normal = Vec3.unit(Vec3.new(0, 0.88, 0.47)),
		tangentDirection = Vec3.new(0, 0, 1),
		baseLaunchSpeed = 88,
		maxLaunchSpeed = 165,
		restitutionGain = 0.6,
		tangentBoostSpeed = 38,
	},
	{
		id = "tr_8c",
		stage = 8,
		kind = "vector_cannon",
		position = Vec3.new(0, 125.6, 1480),
		size = Vec3.new(11, 1.4, 11),
		normal = Vec3.unit(Vec3.new(0, 0.78, 0.62)),
		tangentDirection = Vec3.new(0, 0.25, 1),
		baseLaunchSpeed = 108,
		maxLaunchSpeed = 170,
		restitutionGain = 0.65,
		tangentBoostSpeed = 52,
	},
} :: { TrampolineSpec }

function CourseData.validate(): CourseValidationResult
	local errors: { string } = {}
	local totalCheckpoints = #CourseData.CHECKPOINTS
	if totalCheckpoints < 2 then
		table.insert(errors, "Expected at least 2 checkpoints")
	end

	for idx, cp in CourseData.CHECKPOINTS do
		if cp.stage ~= idx then
			table.insert(errors, `Checkpoint index {idx} has mismatched stage {cp.stage}`)
		end
		if cp.size.x <= 0 or cp.size.y <= 0 or cp.size.z <= 0 then
			table.insert(errors, `Checkpoint {idx} has invalid size`)
		end
	end

	local platformById: { [string]: boolean } = {}
	for _, mp in CourseData.MOVING_PLATFORMS do
		if platformById[mp.id] then
			table.insert(errors, `Duplicate moving platform id: {mp.id}`)
		end
		platformById[mp.id] = true
		if mp.size.x <= 0 or mp.size.y <= 0 or mp.size.z <= 0 then
			table.insert(errors, `Moving platform {mp.id} has non-positive size`)
		end
	end

	local trampById: { [string]: boolean } = {}
	for _, tr in CourseData.TRAMPOLINES do
		if trampById[tr.id] then
			table.insert(errors, `Duplicate trampoline id: {tr.id}`)
		end
		trampById[tr.id] = true
		if tr.baseLaunchSpeed <= 0 or tr.maxLaunchSpeed < tr.baseLaunchSpeed then
			table.insert(errors, `Trampoline {tr.id} has invalid launch speeds`)
		end
		if tr.mountedOnPlatformId and not platformById[tr.mountedOnPlatformId] then
			table.insert(
				errors,
				`Trampoline {tr.id} references unknown moving platform {tr.mountedOnPlatformId}`
			)
		end
	end

	local zoneById: { [string]: boolean } = {}
	for _, zone in CourseData.GRAVITY_ZONES do
		if zoneById[zone.id] then
			table.insert(errors, `Duplicate gravity zone id: {zone.id}`)
		end
		zoneById[zone.id] = true
	end

	return {
		ok = #errors == 0,
		errors = errors,
	}
end

return CourseData
