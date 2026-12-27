--!strict

local Config = {
	-- World & Lattice Geometry (in tiles unless noted; 1 tile = TILE_SIZE studs)
	DEFAULT_WORLD_SEED = 20261227,
	TILE_SIZE = 4,
	LATTICE_SPACING = 24, -- candidate flag intersections every 24 tiles (96 studs)
	FLAG_PAD_HALF_WIDTH = 2, -- 5-tile flat safety pad centered on every flag
	FLAG_HEIGHT_TILES = 4.5,
	FLAG_INTERACT_HALF_WIDTH = 1.15,
	HUB_GROUND_Y = 3,
	MIN_GROUND_Y = 2,
	MAX_GROUND_Y = 8,
	PIT_DEATH_Y = -4,

	-- Procedural Generation Probabilities
	INTERSECTION_DENSITY = 0.72,
	EXTRA_EDGE_OPEN_CHANCE = 0.80, -- chance non-spanning-tree edges stay open (vs Barrier)
	LANDMARK_INTERVAL = 3, -- landmark beacon every N lattice steps on special coords

	-- Player Dimensions (in tiles) & Kinematics (in tiles/sec and tiles/sec^2)
	PLAYER_WIDTH = 0.72,
	PLAYER_HEIGHT = 1.32,
	PLAYER_BIG_WIDTH = 0.98,
	PLAYER_BIG_HEIGHT = 1.85,
	PLAYER_MAX_HEALTH = 3,
	MOVE_ACCEL_GROUND = 58.0,
	MOVE_DECEL_GROUND = 52.0,
	MOVE_SKID_ACCEL = 92.0,
	MOVE_ACCEL_AIR = 38.0,
	MOVE_DECEL_AIR = 14.0,
	MAX_RUN_SPEED = 11.5,

	JUMP_VELOCITY = 19.2,
	GRAVITY_UP = 44.0,
	GRAVITY_DOWN = 62.0,
	JUMP_CUT_MULTIPLIER = 0.48,
	MAX_FALL_SPEED = 26.0,
	STOMP_BOUNCE_VELOCITY = 14.5,

	-- Powerup Tuning
	POWERUP_FIREBALL_DURATION = 30.0,
	POWERUP_INVINCIBLE_DURATION = 12.0,
	POWERUP_MULTIJUMP_DURATION = 20.0,
	POWERUP_SUPERSPEED_DURATION = 18.0,
	FIREBALL_COOLDOWN = 0.26,
	FIREBALL_SPEED = 17.5,
	FIREBALL_BOUNCE_VELOCITY = 11.2,
	FIREBALL_LIFETIME = 3.2,
	MAX_ACTIVE_FIREBALLS = 3,
	SUPERSPEED_MULTIPLIER = 1.65,
	INVINCIBLE_SPEED_MULTIPLIER = 1.22,
	POWERUP_DROP_LIFETIME = 18.0,

	COYOTE_TIME = 0.11,
	JUMP_BUFFER_TIME = 0.12,
	POST_HIT_INVULN_TIME = 1.25,
	POST_TRANSITION_GRACE_TIME = 0.65,
	FLAG_REUSE_COOLDOWN = 0.45,

	-- 5-Beat Cinematic Flag Transition Timings (seconds)
	TRANSITION_ACTIVATE_TIME = 0.15,
	TRANSITION_REVEAL_TIME = 0.40,
	TRANSITION_ORBIT_TIME = 0.90,
	TRANSITION_COLLAPSE_TIME = 0.40,

	-- Camera Settings (zoomed out ~17.5 x 31 tiles with generous visibility below Mario)
	CAMERA_FOV_2D = 25,
	CAMERA_DISTANCE_2D = 158, -- studs
	CAMERA_FOV_3D = 52,
	CAMERA_DISTANCE_3D = 82, -- studs
	CAMERA_ELEVATION_3D = 24, -- studs lift during 3D reveal
	CAMERA_HEIGHT_OFFSET_TILES = 0.25, -- low anchor near ground/feet so below-Mario terrain stays in view

	-- Simulation Bubble, Pacing Caps & Enemies
	ACTIVE_LATTICE_RADIUS = 2,
	REVEAL_LATTICE_RADIUS = 2,
	SPAWN_LATTICE_RADIUS = 1, -- only spawn procedural enemies within 1 lattice step of player
	DESPAWN_DISTANCE_TILES = 64, -- cull distant undefeated enemies beyond 64 tiles to prevent buildup/lag
	MAX_ACTIVE_ENTITIES = 12, -- hard global entity cap
	MAX_ENTITIES_PER_SLICE = 4, -- hard per-slice crowding cap
	MAX_ACTIVE_HUNTERS = 1, -- keep Hunters rare, memorable apex predators
	AI_REPATH_INTERVAL = 0.45, -- seconds between graph A* recalculations per entity

	ENEMY_WIDTH = 0.80,
	ENEMY_HEIGHT = 0.85,
	GOOMBA_SPEED = 3.2,
	KOOPA_SPEED = 3.8,
	SHELL_SPEED = 15.5,
	HUNTER_SPEED = 5.6,
	WANDERER_SPEED = 4.5,
	GUARDIAN_SPEED = 4.3,
	ENEMY_FLAG_COOLDOWN = 2.2,
	FLAG_EMERGENCE_TELEGRAPH_TIME = 0.75,
}

return Config
