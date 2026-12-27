--!strict

local AABB = require("../physics/AABB")
local Config = require("../Config")
local Coordinates = require("../math/Coordinates")
local EnemyAI = require("./EnemyAI")
local IntersectionRules = require("../world/IntersectionRules")
local NavigationGraph = require("../world/NavigationGraph")
local PlatformerPhysics = require("../physics/PlatformerPhysics")
local SeedHash = require("../math/SeedHash")
local SliceGenerator = require("../world/SliceGenerator")
local Types = require("../Types")

type EmergenceTelegraph = Types.EmergenceTelegraph
type EnemyArchetype = Types.EnemyArchetype
type EntityState = Types.EntityState
type FireballProjectile = Types.FireballProjectile
type IntersectionSpec = Types.IntersectionSpec
type PlayerInput = Types.PlayerInput
type PlayerState = Types.PlayerState
type PowerupDrop = Types.PowerupDrop
type PowerupKind = Types.PowerupKind
type SimEvent = Types.SimEvent
type SliceId = Types.SliceId
type SpanData = Types.SpanData
type TileKind = Types.TileKind
type TransitionState = Types.TransitionState
type Vec3 = Types.Vec3

export type CameraRigSnapshot = {
	pivotStuds: Vec3,
	yawRadians: number,
	fov: number,
	distanceStuds: number,
	elevationStuds: number,
	revealAlpha: number, -- 0 during pure 2D play; 0..1 during 3D transition reveal
	activeSliceId: SliceId,
	destinationSliceId: SliceId?,
}

export type WorldSim = {
	worldSeed: number,
	tickCount: number,
	elapsedTime: number,
	player: PlayerState,
	transition: TransitionState,
	spans: { [string]: SpanData },
	tileOverrides: { [string]: TileKind },
	collectedCoins: { [string]: boolean },
	collectedPowerups: { [string]: boolean },
	activeSpawnKeys: { [string]: boolean },
	defeatedSpawnKeys: { [string]: boolean },
	entities: { EntityState },
	powerupDrops: { PowerupDrop },
	fireballs: { FireballProjectile },
	telegraphs: { EmergenceTelegraph },
	nextEntityId: number,
	nextTelegraphId: number,
	nextDropId: number,
	nextFireballId: number,

	applyPowerup: (self: WorldSim, kind: PowerupKind) -> (),
	spawnPowerupDrop: (
		self: WorldSim,
		sliceId: SliceId,
		s: number,
		y: number,
		kind: PowerupKind?
	) -> PowerupDrop,

	getSpan: (self: WorldSim, sliceId: SliceId, spanIndex: number) -> SpanData,
	getTile: (self: WorldSim, sliceId: SliceId, colS: number, rowY: number) -> TileKind,
	setTileOverride: (
		self: WorldSim,
		sliceId: SliceId,
		colS: number,
		rowY: number,
		kind: TileKind
	) -> (),
	spawnEntity: (
		self: WorldSim,
		archetype: EnemyArchetype,
		sliceId: SliceId,
		s: number,
		y: number,
		dir: number,
		spawnKey: string?
	) -> EntityState,
	ensureActiveNeighborhood: (self: WorldSim) -> (),
	findOverlappingFlag: (
		self: WorldSim,
		sliceId: SliceId,
		s: number,
		y: number
	) -> IntersectionSpec?,
	startFlagTransition: (
		self: WorldSim,
		flag: IntersectionSpec,
		orbitDirectionPreference: number?
	) -> boolean,
	getCameraRigSnapshot: (self: WorldSim) -> CameraRigSnapshot,
	step: (self: WorldSim, input: PlayerInput, dt: number) -> { SimEvent },
}

local WorldSimulation = {}

local SALT_DROP = SeedHash.stringSalt("powerup_drop_roll")

local ALL_POWERUPS: { PowerupKind } = {
	"Fireball",
	"BigSize",
	"Invincible",
	"MultiJump",
	"SuperSpeed",
}

local function isInterdimensionalArchetype(archetype: EnemyArchetype): boolean
	return archetype == "DimensionalKoopa"
		or archetype == "Hunter"
		or archetype == "Wanderer"
		or archetype == "Guardian"
end

local function tileOverrideKey(sliceId: SliceId, colS: number, rowY: number): string
	return `{sliceId.axis}:{sliceId.index}:{colS}:{rowY}`
end

local function smoothstep(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c * (3 - 2 * c)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function WorldSimulation.new(worldSeed: number?): WorldSim
	local seed = worldSeed or Config.DEFAULT_WORLD_SEED
	local originSpec = IntersectionRules.getAt(seed, 0, 0)
	local startSlice = Coordinates.horizontalSlice(0)

	local initialVisited: { [string]: boolean } = {
		[Coordinates.intersectionKey(0, 0)] = true,
	}

	local player: PlayerState = {
		sliceId = startSlice,
		s = 3.0, -- Start slightly right of origin flag (0, 0) on flat ground
		y = originSpec.groundY + 1,
		vs = 0,
		vy = 0,
		width = Config.PLAYER_WIDTH,
		height = Config.PLAYER_HEIGHT,
		onGround = true,
		coyoteTimer = Config.COYOTE_TIME,
		jumpBufferTimer = 0,
		dropThroughTimer = 0,
		facingDir = 1,
		cameraFacing = 0,
		health = Config.PLAYER_MAX_HEALTH,
		maxHealth = Config.PLAYER_MAX_HEALTH,
		invulnTimer = 0,
		flagCooldownTimer = 0,
		coins = 0,
		score = 0,
		stompCombo = 0,
		mode = "Play2D",
		overlappingFlag = nil,
		lastSafeIx = 0,
		lastSafeIz = 0,
		lastSafeGroundY = originSpec.groundY,
		visitedIntersections = initialVisited,
		reachedLandmarks = {},
		powerups = {
			isBig = false,
			hasFireball = false,
			fireCooldownTimer = 0,
			invincibleTimer = 0,
			hasMultiJump = false,
			hasSuperSpeed = false,
		},
	}

	local transition: TransitionState = {
		active = false,
		phase = "None",
		elapsed = 0,
		totalDuration = Config.TRANSITION_ACTIVATE_TIME
			+ Config.TRANSITION_REVEAL_TIME
			+ Config.TRANSITION_ORBIT_TIME
			+ Config.TRANSITION_COLLAPSE_TIME,
		fromSlice = startSlice,
		toSlice = startSlice,
		fromFacing = 0,
		toFacing = 0,
		orbitDirection = 1,
		intersection = originSpec,
	}

	local sim = {
		worldSeed = seed,
		tickCount = 0,
		elapsedTime = 0,
		player = player,
		transition = transition,
		spans = {},
		tileOverrides = {},
		collectedCoins = {},
		collectedPowerups = {},
		activeSpawnKeys = {},
		defeatedSpawnKeys = {},
		entities = {},
		powerupDrops = {},
		fireballs = {},
		telegraphs = {},
		nextEntityId = 0,
		nextTelegraphId = 0,
		nextDropId = 0,
		nextFireballId = 0,
	} :: any

	function sim.applyPowerup(self: WorldSim, kind: PowerupKind)
		local p = self.player
		local pw = p.powerups
		if kind == "BigSize" then
			pw.isBig = true
			p.width = Config.PLAYER_BIG_WIDTH
			p.height = Config.PLAYER_BIG_HEIGHT
		elseif kind == "Fireball" then
			pw.hasFireball = true
		elseif kind == "Invincible" then
			pw.invincibleTimer = math.max(pw.invincibleTimer, Config.POWERUP_INVINCIBLE_DURATION)
		elseif kind == "MultiJump" then
			pw.hasMultiJump = true
		elseif kind == "SuperSpeed" then
			pw.hasSuperSpeed = true
		end
		p.score += 150
	end

	function sim.spawnPowerupDrop(
		self: WorldSim,
		sliceId: SliceId,
		s: number,
		y: number,
		kind: PowerupKind?
	): PowerupDrop
		self.nextDropId += 1
		local chosenKind = kind
		if chosenKind == nil then
			local idx = SeedHash.intRange(
				self.worldSeed,
				SALT_DROP,
				1,
				#ALL_POWERUPS,
				self.nextDropId,
				math.floor(s),
				self.tickCount
			)
			chosenKind = ALL_POWERUPS[idx]
		end
		local drop: PowerupDrop = {
			id = self.nextDropId,
			kind = chosenKind :: PowerupKind,
			sliceId = { axis = sliceId.axis, index = sliceId.index },
			s = s,
			y = y,
			vy = 9.5,
			lifetime = Config.POWERUP_DROP_LIFETIME,
		}
		table.insert(self.powerupDrops, drop)
		return drop
	end

	local function countSliceAndHunters(
		entities: { EntityState },
		sliceId: SliceId
	): (number, number, number)
		local totalAlive = 0
		local onSlice = 0
		local hunters = 0
		for _, e in entities do
			if e.alive then
				totalAlive += 1
				if Coordinates.slicesEqual(e.sliceId, sliceId) then
					onSlice += 1
				end
				if e.archetype == "Hunter" then
					hunters += 1
				end
			end
		end
		return totalAlive, onSlice, hunters
	end

	local function populateSpanEnemies(self: WorldSim, span: SpanData)
		if Coordinates.isOriginHubSlice(span.sliceId) then
			return
		end
		for _, spawnSpec in span.enemySpawns do
			local key = spawnSpec.spawnId
			if not self.activeSpawnKeys[key] and not self.defeatedSpawnKeys[key] then
				local totalAlive, onSlice, hunters =
					countSliceAndHunters(self.entities, span.sliceId)
				if totalAlive >= Config.MAX_ACTIVE_ENTITIES then
					return
				end
				if onSlice >= Config.MAX_ENTITIES_PER_SLICE then
					return
				end
				if spawnSpec.archetype == "Hunter" and hunters >= Config.MAX_ACTIVE_HUNTERS then
					continue
				end
				self.activeSpawnKeys[key] = true
				self:spawnEntity(
					spawnSpec.archetype,
					span.sliceId,
					spawnSpec.s,
					spawnSpec.y,
					spawnSpec.dir,
					key
				)
			end
		end
	end

	function sim.getSpan(self: WorldSim, sliceId: SliceId, spanIndex: number): SpanData
		local key = SliceGenerator.spanKey(sliceId, spanIndex)
		local existing = self.spans[key]
		if existing ~= nil then
			return existing
		end
		local generated = SliceGenerator.generateSpan(self.worldSeed, sliceId, spanIndex)
		self.spans[key] = generated
		return generated
	end

	function sim.getTile(self: WorldSim, sliceId: SliceId, colS: number, rowY: number): TileKind
		if rowY < 0 then
			return "Empty"
		end
		local ov = self.tileOverrides[tileOverrideKey(sliceId, colS, rowY)]
		if ov ~= nil then
			return ov
		end
		local spanIdx = Coordinates.tileToSpanIndex(colS)
		local span = self:getSpan(sliceId, spanIdx)
		return SliceGenerator.getTile(span, colS, rowY)
	end

	function sim.setTileOverride(
		self: WorldSim,
		sliceId: SliceId,
		colS: number,
		rowY: number,
		kind: TileKind
	)
		self.tileOverrides[tileOverrideKey(sliceId, colS, rowY)] = kind
	end

	function sim.spawnEntity(
		self: WorldSim,
		archetype: EnemyArchetype,
		sliceId: SliceId,
		s: number,
		y: number,
		dir: number,
		spawnKey: string?
	): EntityState
		self.nextEntityId += 1
		local height = if archetype == "Shell" then 0.68 else Config.ENEMY_HEIGHT
		local guardianLoop = nil
		if archetype == "Guardian" then
			local ix = if sliceId.axis == "X"
				then Coordinates.tileToNearestLattice(s)
				else Coordinates.tileToNearestLattice(sliceId.index)
			local iz = if sliceId.axis == "Z"
				then Coordinates.tileToNearestLattice(s)
				else Coordinates.tileToNearestLattice(sliceId.index)
			guardianLoop = NavigationGraph.buildGuardianLoop(self.worldSeed, ix, iz)
		end

		local ent: EntityState = {
			id = self.nextEntityId,
			spawnKey = spawnKey,
			archetype = archetype,
			sliceId = { axis = sliceId.axis, index = sliceId.index },
			s = s,
			y = y,
			vs = 0,
			vy = 0,
			width = Config.ENEMY_WIDTH,
			height = height,
			dir = if dir >= 0 then 1 else -1,
			onGround = false,
			alive = true,
			shellMoving = false,
			shellSafeTimer = 0,
			flagCooldown = 0,
			emergeTimer = 0,
			pendingSliceId = nil,
			pendingS = nil,
			targetIx = nil,
			targetIz = nil,
			guardianLoop = guardianLoop,
			guardianStep = 1,
			aiTimer = 0,
			cachedNextIx = nil,
			cachedNextIz = nil,
		}
		table.insert(self.entities, ent)
		return ent
	end

	function sim.ensureActiveNeighborhood(self: WorldSim)
		local p = self.player
		local centerIx = if p.sliceId.axis == "X"
			then Coordinates.tileToNearestLattice(p.s)
			else Coordinates.tileToNearestLattice(p.sliceId.index)
		local centerIz = if p.sliceId.axis == "Z"
			then Coordinates.tileToNearestLattice(p.s)
			else Coordinates.tileToNearestLattice(p.sliceId.index)

		local r = Config.ACTIVE_LATTICE_RADIUS
		local spawnR = Config.SPAWN_LATTICE_RADIUS

		-- Hydrate active slice enemy spawns first so current slice gets budget priority
		for d = -spawnR - 1, spawnR do
			local activeSpanIdx = (if p.sliceId.axis == "X" then centerIx else centerIz) + d
			local activeSpan = self:getSpan(p.sliceId, activeSpanIdx)
			populateSpanEnemies(self, activeSpan)
		end

		for dz = -r, r do
			local hSlice = Coordinates.horizontalSlice(Coordinates.latticeToTile(centerIz + dz))
			for dx = -r - 1, r do
				local span = self:getSpan(hSlice, centerIx + dx)
				if math.abs(dz) <= spawnR and math.abs(dx) <= spawnR then
					populateSpanEnemies(self, span)
				end
			end
		end
		for dx = -r, r do
			local vSlice = Coordinates.verticalSlice(Coordinates.latticeToTile(centerIx + dx))
			for dz = -r - 1, r do
				local span = self:getSpan(vSlice, centerIz + dz)
				if math.abs(dx) <= spawnR and math.abs(dz) <= spawnR then
					populateSpanEnemies(self, span)
				end
			end
		end

		-- Prune distant cached terrain spans so memory remains strictly O(1) bounded
		local maxSpanKeep = r + 2
		for key, span in self.spans do
			local spanFixedLattice = Coordinates.tileToNearestLattice(span.sliceId.index)
			local distA = if span.sliceId.axis == "X"
				then math.abs(spanFixedLattice - centerIz)
				else math.abs(spanFixedLattice - centerIx)
			local distB = if span.sliceId.axis == "X"
				then math.abs(span.spanIndex - centerIx)
				else math.abs(span.spanIndex - centerIz)
			if distA > maxSpanKeep or distB > maxSpanKeep + 1 then
				self.spans[key] = nil
			end
		end
	end

	function sim.findOverlappingFlag(
		self: WorldSim,
		sliceId: SliceId,
		s: number,
		y: number
	): IntersectionSpec?
		local spacing = Config.LATTICE_SPACING
		if (sliceId.index % spacing) ~= 0 then
			return nil
		end
		local alongLattice = Coordinates.tileToNearestLattice(s)
		local flagS = Coordinates.latticeToTile(alongLattice)
		if math.abs(s - flagS) > Config.FLAG_INTERACT_HALF_WIDTH then
			return nil
		end

		local fixedLattice = math.floor((sliceId.index / spacing) + 0.5)
		local spec = if sliceId.axis == "X"
			then IntersectionRules.getAt(self.worldSeed, alongLattice, fixedLattice)
			else IntersectionRules.getAt(self.worldSeed, fixedLattice, alongLattice)

		if not spec.exists then
			return nil
		end
		local baseTop = spec.groundY + 1
		if y < baseTop - 0.5 or y > baseTop + Config.FLAG_HEIGHT_TILES + 1.0 then
			return nil
		end
		return spec
	end

	function sim.startFlagTransition(
		self: WorldSim,
		flag: IntersectionSpec,
		orbitDirectionPreference: number?
	): boolean
		local p = self.player
		if p.mode ~= "Play2D" or p.flagCooldownTimer > 0 then
			return false
		end

		local orbitDir = if orbitDirectionPreference ~= nil
				and orbitDirectionPreference < 0
			then -1
			else 1
		local toSlice, _toS = Coordinates.switchAtIntersection(p.sliceId, flag.gx, flag.gz)
		local toFacing = Coordinates.rotateFacing(p.cameraFacing, orbitDir)

		p.mode = "Transitioning"
		p.vs = 0
		p.vy = 0
		p.overlappingFlag = flag
		p.lastSafeIx = flag.ix
		p.lastSafeIz = flag.iz
		p.lastSafeGroundY = flag.groundY
		p.visitedIntersections[Coordinates.intersectionKey(flag.ix, flag.iz)] = true

		self.transition = {
			active = true,
			phase = "Activate",
			elapsed = 0,
			totalDuration = Config.TRANSITION_ACTIVATE_TIME
				+ Config.TRANSITION_REVEAL_TIME
				+ Config.TRANSITION_ORBIT_TIME
				+ Config.TRANSITION_COLLAPSE_TIME,
			fromSlice = { axis = p.sliceId.axis, index = p.sliceId.index },
			toSlice = toSlice,
			fromFacing = p.cameraFacing,
			toFacing = toFacing,
			orbitDirection = orbitDir,
			intersection = flag,
		}

		return true
	end

	function sim.getCameraRigSnapshot(self: WorldSim): CameraRigSnapshot
		local p = self.player
		local tr = self.transition

		if not tr.active or p.mode ~= "Transitioning" then
			local worldStuds =
				Coordinates.toWorldStuds(p.sliceId, p.s, p.y + Config.CAMERA_HEIGHT_OFFSET_TILES)
			return {
				pivotStuds = worldStuds,
				yawRadians = Coordinates.facingToYawRadians(p.cameraFacing),
				fov = Config.CAMERA_FOV_2D,
				distanceStuds = Config.CAMERA_DISTANCE_2D,
				elevationStuds = 0,
				revealAlpha = 0,
				activeSliceId = p.sliceId,
				destinationSliceId = nil,
			}
		end

		local t1 = Config.TRANSITION_ACTIVATE_TIME
		local t2 = t1 + Config.TRANSITION_REVEAL_TIME
		local t3 = t2 + Config.TRANSITION_ORBIT_TIME
		local t4 = tr.totalDuration
		local e = math.clamp(tr.elapsed, 0, t4)

		local flagPivot = Coordinates.toWorldStuds(
			tr.fromSlice,
			if tr.fromSlice.axis == "X" then tr.intersection.gx else tr.intersection.gz,
			tr.intersection.groundY + 1 + Config.CAMERA_HEIGHT_OFFSET_TILES
		)
		local playerPivot =
			Coordinates.toWorldStuds(p.sliceId, p.s, p.y + Config.CAMERA_HEIGHT_OFFSET_TILES)

		local startYaw = Coordinates.facingToYawRadians(tr.fromFacing)
		local targetYaw = startYaw + tr.orbitDirection * (math.pi * 0.5)

		local yaw = startYaw
		local revealAlpha = 0
		local pivotBlend = 1

		if e < t1 then
			pivotBlend = smoothstep(e / math.max(0.001, t1))
			revealAlpha = 0
		elseif e < t2 then
			local u = smoothstep((e - t1) / math.max(0.001, Config.TRANSITION_REVEAL_TIME))
			revealAlpha = u
		elseif e < t3 then
			local u = smoothstep((e - t2) / math.max(0.001, Config.TRANSITION_ORBIT_TIME))
			revealAlpha = 1
			yaw = lerp(startYaw, targetYaw, u)
		else
			local u = smoothstep((e - t3) / math.max(0.001, Config.TRANSITION_COLLAPSE_TIME))
			revealAlpha = 1 - u
			yaw = targetYaw
		end

		return {
			pivotStuds = {
				x = lerp(playerPivot.x, flagPivot.x, pivotBlend),
				y = lerp(playerPivot.y, flagPivot.y, pivotBlend),
				z = lerp(playerPivot.z, flagPivot.z, pivotBlend),
			},
			yawRadians = yaw,
			fov = lerp(Config.CAMERA_FOV_2D, Config.CAMERA_FOV_3D, revealAlpha),
			distanceStuds = lerp(Config.CAMERA_DISTANCE_2D, Config.CAMERA_DISTANCE_3D, revealAlpha),
			elevationStuds = lerp(0, Config.CAMERA_ELEVATION_3D, revealAlpha),
			revealAlpha = revealAlpha,
			activeSliceId = tr.fromSlice,
			destinationSliceId = tr.toSlice,
		}
	end

	function sim.step(self: WorldSim, input: PlayerInput, rawDt: number): { SimEvent }
		local dt = math.clamp(rawDt, 0, 1 / 20)
		self.tickCount += 1
		self.elapsedTime += dt

		local events: { SimEvent } = {}
		local function emit(ev: SimEvent)
			table.insert(events, ev)
		end

		self:ensureActiveNeighborhood()

		local p = self.player

		local function clearAllBuffs()
			p.powerups.isBig = false
			p.powerups.hasFireball = false
			p.powerups.hasMultiJump = false
			p.powerups.hasSuperSpeed = false
			p.powerups.invincibleTimer = 0
			p.width = Config.PLAYER_WIDTH
			p.height = Config.PLAYER_HEIGHT
		end

		local function respawnPlayer()
			-- When all 3 lives are lost, warp to the closest point on an Origin Hub plane (H(0) or V(0))
			local destSlice, destS, destFacing =
				Coordinates.closestPointOnOriginPlane(p.sliceId, p.s, p.cameraFacing)
			p.sliceId = destSlice
			p.s = destS
			p.y = Config.HUB_GROUND_Y + 1
			p.vs = 0
			p.vy = 0
			p.onGround = true
			p.cameraFacing = destFacing
			p.facingDir = Coordinates.screenRightSign(destFacing)
			p.health = p.maxHealth
			p.invulnTimer = Config.POST_HIT_INVULN_TIME
			clearAllBuffs()

			local nearestLattice = Coordinates.tileToNearestLattice(destS)
			p.lastSafeIx = if destSlice.axis == "X" then nearestLattice else 0
			p.lastSafeIz = if destSlice.axis == "Z" then nearestLattice else 0
			p.lastSafeGroundY = Config.HUB_GROUND_Y

			emit({
				kind = "PlayerRespawned",
				sliceId = p.sliceId,
				s = p.s,
				y = p.y,
				detail = Coordinates.sliceDisplayName(destSlice),
			})
		end

		local function damagePlayer(reason: string)
			if p.invulnTimer > 0 or p.powerups.invincibleTimer > 0 then
				return
			end
			if p.powerups.isBig then
				-- Big-Size is sacrificial: absorbs 1 hit without losing health or clearing other buffs!
				p.powerups.isBig = false
				p.width = Config.PLAYER_WIDTH
				p.height = Config.PLAYER_HEIGHT
				p.invulnTimer = Config.POST_HIT_INVULN_TIME
				p.vy = 10.0
				p.onGround = false
				emit({
					kind = "PlayerDamaged",
					sliceId = p.sliceId,
					s = p.s,
					y = p.y,
					detail = `shrunk:{reason}`,
				})
				return
			end

			-- Without sacrificial Big-Size, damage clears all persistent buffs and costs 1 life
			clearAllBuffs()
			p.health -= 1
			p.invulnTimer = Config.POST_HIT_INVULN_TIME
			p.vy = 10.5
			p.onGround = false
			emit({
				kind = "PlayerDamaged",
				sliceId = p.sliceId,
				s = p.s,
				y = p.y,
				detail = reason,
			})
			if p.health <= 0 then
				respawnPlayer()
			end
		end

		-- Tick timed powerup & fire cooldown (Invincible is timed; other buffs persist until damage)
		local pw = p.powerups
		if pw.fireCooldownTimer > 0 then
			pw.fireCooldownTimer = math.max(0, pw.fireCooldownTimer - dt)
		end
		if pw.invincibleTimer > 0 then
			pw.invincibleTimer = math.max(0, pw.invincibleTimer - dt)
		end

		-- 1. Step Player OR 5-Beat Flag Transition Timeline
		if p.mode == "Play2D" then
			local activeSlice = p.sliceId
			local outcome = PlatformerPhysics.stepPlayer(
				p,
				input,
				dt,
				function(colS: number, rowY: number): TileKind
					return self:getTile(activeSlice, colS, rowY)
				end
			)

			if outcome.jumped then
				emit({
					kind = if outcome.usedMultiJump then "MultiJump" else "Jump",
					sliceId = p.sliceId,
					s = p.s,
					y = p.y,
					detail = nil,
				})
			end

			-- Fireball throwing when Fireball powerup is active
			if input.firePressed and pw.hasFireball and pw.fireCooldownTimer <= 0 then
				local activeCount = 0
				for _, fb in self.fireballs do
					if fb.alive then
						activeCount += 1
					end
				end
				if activeCount < Config.MAX_ACTIVE_FIREBALLS then
					pw.fireCooldownTimer = Config.FIREBALL_COOLDOWN
					self.nextFireballId += 1
					table.insert(self.fireballs, {
						id = self.nextFireballId,
						sliceId = { axis = p.sliceId.axis, index = p.sliceId.index },
						s = p.s + p.facingDir * (p.width * 0.5 + 0.35),
						y = p.y + p.height * 0.55,
						vs = p.facingDir * Config.FIREBALL_SPEED,
						vy = -2.5,
						lifetime = Config.FIREBALL_LIFETIME,
						alive = true,
					})
					emit({
						kind = "FireballThrown",
						sliceId = p.sliceId,
						s = p.s,
						y = p.y + p.height * 0.55,
						detail = nil,
					})
				end
			end

			for _, bumped in outcome.bumpedBlocks do
				if bumped.kind == "Question" then
					self:setTileOverride(p.sliceId, bumped.colS, bumped.rowY, "UsedBlock")
					p.coins += 1
					p.score += 100
					emit({
						kind = "BlockBumped",
						sliceId = p.sliceId,
						s = bumped.colS,
						y = bumped.rowY,
						detail = "Question",
					})
					-- Adventure Question blocks frequently pop out a random PowerupDrop!
					if not Coordinates.isOriginHubSlice(p.sliceId) then
						local popRoll = SeedHash.unitFloat(
							self.worldSeed,
							SALT_DROP,
							bumped.colS,
							bumped.rowY,
							p.sliceId.index
						)
						if popRoll < 0.50 then
							local drop = self:spawnPowerupDrop(
								p.sliceId,
								bumped.colS,
								bumped.rowY + 1.25,
								nil
							)
							emit({
								kind = "PowerupDropped",
								sliceId = p.sliceId,
								s = drop.s,
								y = drop.y,
								detail = drop.kind,
							})
						end
					end
				elseif bumped.kind == "Brick" then
					if pw.isBig then
						self:setTileOverride(p.sliceId, bumped.colS, bumped.rowY, "Empty")
						p.score += 50
						emit({
							kind = "BlockBroken",
							sliceId = p.sliceId,
							s = bumped.colS,
							y = bumped.rowY,
							detail = "Brick",
						})
					else
						emit({
							kind = "BlockBumped",
							sliceId = p.sliceId,
							s = bumped.colS,
							y = bumped.rowY,
							detail = "Brick",
						})
					end
				end
			end

			-- Coin & Static Powerup pickups in nearby spans on the active slice
			local pBox = PlatformerPhysics.getPlayerBox(p)
			local curSpanIdx = Coordinates.tileToSpanIndex(p.s)
			for spanOffset = -1, 1 do
				local span = self:getSpan(p.sliceId, curSpanIdx + spanOffset)
				for _, coin in span.coins do
					if not self.collectedCoins[coin.id] then
						if AABB.overlapsPointRadius(pBox, coin.s, coin.y, 0.55) then
							self.collectedCoins[coin.id] = true
							p.coins += 1
							p.score += 50
							emit({
								kind = "CoinCollected",
								sliceId = p.sliceId,
								s = coin.s,
								y = coin.y,
								detail = coin.id,
							})
						end
					end
				end
				for _, marker in span.powerups do
					if not self.collectedPowerups[marker.id] then
						if AABB.overlapsPointRadius(pBox, marker.s, marker.y, 0.72) then
							self.collectedPowerups[marker.id] = true
							self:applyPowerup(marker.kind)
							emit({
								kind = "PowerupCollected",
								sliceId = p.sliceId,
								s = marker.s,
								y = marker.y,
								detail = marker.kind,
							})
						end
					end
				end
			end

			-- Flag overlap, safe checkpointing, landmark discovery, & voluntary transition trigger
			local flag = self:findOverlappingFlag(p.sliceId, p.s, p.y)
			p.overlappingFlag = flag
			if flag ~= nil then
				local iKey = Coordinates.intersectionKey(flag.ix, flag.iz)
				p.visitedIntersections[iKey] = true
				p.lastSafeIx = flag.ix
				p.lastSafeIz = flag.iz
				p.lastSafeGroundY = flag.groundY

				if flag.isLandmark and not p.reachedLandmarks[iKey] then
					p.reachedLandmarks[iKey] = true
					p.score += 500
					emit({
						kind = "LandmarkReached",
						sliceId = p.sliceId,
						s = p.s,
						y = p.y,
						detail = flag.landmarkName or iKey,
					})
				end

				if input.interactPressed and p.flagCooldownTimer <= 0 then
					if self:startFlagTransition(flag, input.orbitDirectionPreference) then
						emit({
							kind = "FlagTransitionStarted",
							sliceId = self.transition.toSlice,
							s = if self.transition.toSlice.axis == "X" then flag.gx else flag.gz,
							y = flag.groundY + 1,
							detail = Coordinates.sliceDisplayName(self.transition.toSlice),
						})
					end
				end
			end

			if outcome.fellInPit then
				clearAllBuffs()
				p.health -= 1
				if p.health <= 0 then
					respawnPlayer()
				else
					local safeGx = Coordinates.latticeToTile(p.lastSafeIx)
					local safeGz = Coordinates.latticeToTile(p.lastSafeIz)
					p.s = if p.sliceId.axis == "X" then safeGx else safeGz
					p.y = p.lastSafeGroundY + 1
					p.vs = 0
					p.vy = 0
					p.invulnTimer = Config.POST_HIT_INVULN_TIME
					emit({
						kind = "PlayerDamaged",
						sliceId = p.sliceId,
						s = p.s,
						y = p.y,
						detail = "pit",
					})
				end
			elseif outcome.hitHazard then
				damagePlayer("hazard")
			end
		elseif p.mode == "Transitioning" then
			local tr = self.transition
			tr.elapsed += dt

			-- Smoothly align player onto exact intersection centerline during Beat 1
			local fromTargetS = if tr.fromSlice.axis == "X"
				then tr.intersection.gx
				else tr.intersection.gz
			local snapRate = math.min(1, dt * 18)
			p.s = lerp(p.s, fromTargetS, snapRate)
			p.y = lerp(p.y, tr.intersection.groundY + 1, snapRate)

			local t1 = Config.TRANSITION_ACTIVATE_TIME
			local t2 = t1 + Config.TRANSITION_REVEAL_TIME
			local t3 = t2 + Config.TRANSITION_ORBIT_TIME

			if tr.elapsed < t1 then
				tr.phase = "Activate"
			elseif tr.elapsed < t2 then
				tr.phase = "Reveal"
			elseif tr.elapsed < t3 then
				tr.phase = "Orbit"
			elseif tr.elapsed < tr.totalDuration then
				tr.phase = "Collapse"
			else
				-- Beat 5: Resume play in the orthogonal destination slice!
				local destS = if tr.toSlice.axis == "X"
					then tr.intersection.gx
					else tr.intersection.gz
				p.sliceId = { axis = tr.toSlice.axis, index = tr.toSlice.index }
				p.s = destS
				p.y = tr.intersection.groundY + 1
				p.vs = 0
				p.vy = 0
				p.onGround = true
				p.cameraFacing = tr.toFacing
				p.facingDir = Coordinates.screenRightSign(tr.toFacing)
				p.mode = "Play2D"
				p.invulnTimer = math.max(p.invulnTimer, Config.POST_TRANSITION_GRACE_TIME)
				p.flagCooldownTimer = Config.FLAG_REUSE_COOLDOWN

				tr.active = false
				tr.phase = "None"

				emit({
					kind = "FlagTransitionCompleted",
					sliceId = p.sliceId,
					s = p.s,
					y = p.y,
					detail = Coordinates.sliceDisplayName(p.sliceId),
				})
			end
		end

		-- 2. Always tick background world & all enemy slices (even while player is frozen in transition!)
		EnemyAI.stepAll({
			worldSeed = self.worldSeed,
			tickCount = self.tickCount,
			player = p,
			entities = self.entities,
			telegraphs = self.telegraphs,
			nextTelegraphId = self.nextTelegraphId,
			getTile = function(sliceId: SliceId, colS: number, rowY: number): TileKind
				return self:getTile(sliceId, colS, rowY)
			end,
			emitEvent = emit,
			addScore = function(points: number)
				p.score += points
			end,
		}, dt)

		local function rewardInterdimensionalDrop(ent: EntityState)
			if isInterdimensionalArchetype(ent.archetype) then
				local drop = self:spawnPowerupDrop(ent.sliceId, ent.s, ent.y + 0.65, nil)
				emit({
					kind = "PowerupDropped",
					sliceId = ent.sliceId,
					s = drop.s,
					y = drop.y,
					detail = drop.kind,
				})
			end
		end

		-- 2b. Step active bouncing Fireballs (frame-isolated to their sliceId)
		local fbIdx = 1
		while fbIdx <= #self.fireballs do
			local fb = self.fireballs[fbIdx]
			fb.lifetime -= dt
			if not fb.alive or fb.lifetime <= 0 then
				table.remove(self.fireballs, fbIdx)
			else
				fb.vy = math.max(-Config.MAX_FALL_SPEED, fb.vy - Config.GRAVITY_DOWN * dt)
				local fbSlice = fb.sliceId
				local step = PlatformerPhysics.stepBody(
					fb.s,
					fb.y,
					fb.vs,
					fb.vy,
					0.45,
					0.45,
					dt,
					true,
					function(colS: number, rowY: number): TileKind
						return self:getTile(fbSlice, colS, rowY)
					end
				)
				fb.s = step.s
				fb.y = step.y
				if step.onGround then
					fb.vy = Config.FIREBALL_BOUNCE_VELOCITY
				else
					fb.vy = step.vy
				end
				if step.hitWallLeft or step.hitWallRight or fb.y < Config.PIT_DEATH_Y then
					fb.alive = false
				end

				if fb.alive then
					local fbBox = AABB.fromFootCenter(fb.s, fb.y, 0.55, 0.55)
					for _, ent in self.entities do
						if
							ent.alive
							and ent.emergeTimer <= 0
							and Coordinates.slicesEqual(fb.sliceId, ent.sliceId)
						then
							local eBox = AABB.fromFootCenter(ent.s, ent.y, ent.width, ent.height)
							if AABB.overlaps(fbBox, eBox) then
								fb.alive = false
								ent.alive = false
								p.score += 150
								rewardInterdimensionalDrop(ent)
								emit({
									kind = "EnemyStomped",
									sliceId = ent.sliceId,
									s = ent.s,
									y = ent.y,
									detail = `fireball:{ent.archetype}`,
								})
								break
							end
						end
					end
				end

				if not fb.alive then
					table.remove(self.fireballs, fbIdx)
				else
					fbIdx += 1
				end
			end
		end

		-- 2c. Step dynamic PowerupDrops (pop gravity + player pickup)
		local dropIdx = 1
		local pBoxForDrops = if p.mode == "Play2D" then PlatformerPhysics.getPlayerBox(p) else nil
		while dropIdx <= #self.powerupDrops do
			local drop = self.powerupDrops[dropIdx]
			drop.lifetime -= dt
			if drop.lifetime <= 0 then
				table.remove(self.powerupDrops, dropIdx)
			else
				drop.vy =
					math.max(-Config.MAX_FALL_SPEED, drop.vy - Config.GRAVITY_DOWN * 0.65 * dt)
				local dropSlice = drop.sliceId
				local step = PlatformerPhysics.stepBody(
					drop.s,
					drop.y,
					0,
					drop.vy,
					0.75,
					0.75,
					dt,
					true,
					function(colS: number, rowY: number): TileKind
						return self:getTile(dropSlice, colS, rowY)
					end
				)
				drop.y = step.y
				drop.vy = step.vy

				local collected = false
				if
					pBoxForDrops ~= nil
					and Coordinates.slicesEqual(p.sliceId, drop.sliceId)
					and AABB.overlapsPointRadius(pBoxForDrops, drop.s, drop.y + 0.4, 0.78)
				then
					collected = true
					self:applyPowerup(drop.kind)
					emit({
						kind = "PowerupCollected",
						sliceId = drop.sliceId,
						s = drop.s,
						y = drop.y,
						detail = drop.kind,
					})
				end

				if collected or drop.y < Config.PIT_DEATH_Y then
					table.remove(self.powerupDrops, dropIdx)
				else
					dropIdx += 1
				end
			end
		end

		-- 3. Resolve Player vs Same-Slice Entities (strictly frame-isolated!)
		if p.mode == "Play2D" then
			local pBox = PlatformerPhysics.getPlayerBox(p)
			for _, ent in self.entities do
				if
					ent.alive
					and ent.emergeTimer <= 0
					and Coordinates.slicesEqual(p.sliceId, ent.sliceId)
				then
					local eBox = AABB.fromFootCenter(ent.s, ent.y, ent.width, ent.height)
					if AABB.overlaps(pBox, eBox) then
						if p.powerups.invincibleTimer > 0 then
							-- Starman Invincible instantly launches/defeats any enemy on touch!
							ent.alive = false
							p.stompCombo += 1
							p.score += 200 * p.stompCombo
							rewardInterdimensionalDrop(ent)
							emit({
								kind = "EnemyStomped",
								sliceId = ent.sliceId,
								s = ent.s,
								y = ent.y,
								detail = `invincible:{ent.archetype}`,
							})
						else
							local isStomp = p.vy <= 0 and p.y >= (ent.y + ent.height * 0.42)
							if isStomp then
								p.vy = Config.STOMP_BOUNCE_VELOCITY
								p.onGround = false
								p.stompCombo += 1
								p.score += 100 * p.stompCombo

								if
									ent.archetype == "LocalKoopa"
									or ent.archetype == "DimensionalKoopa"
								then
									if ent.archetype == "DimensionalKoopa" then
										rewardInterdimensionalDrop(ent)
									end
									ent.archetype = "Shell"
									ent.height = 0.68
									ent.shellMoving = false
									ent.vs = 0
									emit({
										kind = "EnemyStomped",
										sliceId = ent.sliceId,
										s = ent.s,
										y = ent.y,
										detail = "koopa_to_shell",
									})
								elseif ent.archetype == "Shell" then
									if ent.shellMoving then
										ent.shellMoving = false
										ent.vs = 0
									else
										ent.shellMoving = true
										ent.dir = if p.s <= ent.s then 1 else -1
										ent.shellSafeTimer = 0.18
									end
									emit({
										kind = "ShellKicked",
										sliceId = ent.sliceId,
										s = ent.s,
										y = ent.y,
										detail = nil,
									})
								else
									ent.alive = false
									rewardInterdimensionalDrop(ent)
									emit({
										kind = "EnemyStomped",
										sliceId = ent.sliceId,
										s = ent.s,
										y = ent.y,
										detail = ent.archetype,
									})
								end
							else
								if ent.archetype == "Shell" and not ent.shellMoving then
									ent.shellMoving = true
									ent.dir = if p.s <= ent.s then 1 else -1
									ent.shellSafeTimer = 0.18
									p.score += 50
									emit({
										kind = "ShellKicked",
										sliceId = ent.sliceId,
										s = ent.s,
										y = ent.y,
										detail = nil,
									})
								elseif ent.shellSafeTimer <= 0 then
									damagePlayer(ent.archetype)
								end
							end
						end
					end
				end
			end
		end

		-- 4. Compact dead entities & despawn far-away entities to prevent buildup and lag
		local pGrid = Coordinates.toGrid3D(p.sliceId, p.s, p.y)
		local eIdx = 1
		while eIdx <= #self.entities do
			local ent = self.entities[eIdx]
			if not ent.alive then
				if ent.spawnKey ~= nil then
					self.activeSpawnKeys[ent.spawnKey] = nil
					self.defeatedSpawnKeys[ent.spawnKey] = true
				end
				table.remove(self.entities, eIdx)
			else
				local eGrid = Coordinates.toGrid3D(ent.sliceId, ent.s, ent.y)
				local chebyshevTiles =
					math.max(math.abs(eGrid.x - pGrid.x), math.abs(eGrid.z - pGrid.z))
				if chebyshevTiles > Config.DESPAWN_DISTANCE_TILES then
					ent.alive = false
					if ent.spawnKey ~= nil then
						self.activeSpawnKeys[ent.spawnKey] = nil
					end
					table.remove(self.entities, eIdx)
				else
					eIdx += 1
				end
			end
		end

		return events
	end

	sim:ensureActiveNeighborhood()
	return sim :: WorldSim
end

return WorldSimulation
