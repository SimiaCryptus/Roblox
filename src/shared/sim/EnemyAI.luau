--!strict

local AABB = require("../physics/AABB")
local Config = require("../Config")
local Coordinates = require("../math/Coordinates")
local IntersectionRules = require("../world/IntersectionRules")
local NavigationGraph = require("../world/NavigationGraph")
local PlatformerPhysics = require("../physics/PlatformerPhysics")
local SeedHash = require("../math/SeedHash")
local Types = require("../Types")

type EmergenceTelegraph = Types.EmergenceTelegraph
type EnemyArchetype = Types.EnemyArchetype
type EntityState = Types.EntityState
type IntersectionSpec = Types.IntersectionSpec
type LatticeCoord = Types.LatticeCoord
type PlayerState = Types.PlayerState
type SimEvent = Types.SimEvent
type SliceId = Types.SliceId
type TileKind = Types.TileKind

export type SimContext = {
	worldSeed: number,
	tickCount: number,
	player: PlayerState,
	entities: { EntityState },
	telegraphs: { EmergenceTelegraph },
	nextTelegraphId: number,
	getTile: (sliceId: SliceId, colS: number, rowY: number) -> TileKind,
	emitEvent: (event: SimEvent) -> (),
	addScore: (points: number) -> (),
}

local EnemyAI = {}

local SALT_AI = SeedHash.stringSalt("enemy_ai_decision")

local function signNonZero(x: number, fallback: number): number
	if x > 0 then
		return 1
	elseif x < 0 then
		return -1
	end
	return fallback
end

local function getIntersectionOnSliceAtTile(
	worldSeed: number,
	sliceId: SliceId,
	latticeIdxAlongSlice: number
): IntersectionSpec?
	local spacing = Config.LATTICE_SPACING
	if (sliceId.index % spacing) ~= 0 then
		return nil
	end
	local fixedLattice = math.floor((sliceId.index / spacing) + 0.5)
	local spec: IntersectionSpec
	if sliceId.axis == "X" then
		spec = IntersectionRules.getAt(worldSeed, latticeIdxAlongSlice, fixedLattice)
	else
		spec = IntersectionRules.getAt(worldSeed, fixedLattice, latticeIdxAlongSlice)
	end
	if spec.exists then
		return spec
	end
	return nil
end

local function getEntityNearestLattice(entity: EntityState): (number, number)
	local along = Coordinates.tileToNearestLattice(entity.s)
	local fixed = Coordinates.tileToNearestLattice(entity.sliceId.index)
	if entity.sliceId.axis == "X" then
		return along, fixed
	end
	return fixed, along
end

local function getPlayerNearestLattice(player: PlayerState): (number, number)
	local along = Coordinates.tileToNearestLattice(player.s)
	local fixed = Coordinates.tileToNearestLattice(player.sliceId.index)
	if player.sliceId.axis == "X" then
		return along, fixed
	end
	return fixed, along
end

-- Checks if any unit span strictly between s1 and s2 on sliceId is a Barrier
local function hasBarrierBetweenOnSlice(
	worldSeed: number,
	sliceId: SliceId,
	s1: number,
	s2: number
): boolean
	local spacing = Config.LATTICE_SPACING
	if (sliceId.index % spacing) ~= 0 then
		return false
	end
	local sliceLattice = math.floor((sliceId.index / spacing) + 0.5)
	local minS = math.min(s1, s2)
	local maxS = math.max(s1, s2)
	local startSpan = math.floor(minS / spacing)
	local endSpan = math.floor(maxS / spacing)
	for spanIdx = startSpan, endSpan do
		local barrierCenter = (spanIdx + 0.5) * spacing
		if barrierCenter >= minS - 1 and barrierCenter <= maxS + 1 then
			if IntersectionRules.isBarrierSpan(worldSeed, sliceId.axis, sliceLattice, spanIdx) then
				return true
			end
		end
	end
	return false
end

local function beginFlagSwitch(
	ctx: SimContext,
	entity: EntityState,
	flag: IntersectionSpec,
	newDir: number
): boolean
	local fromSlice = entity.sliceId
	local targetSlice, targetS = Coordinates.switchAtIntersection(fromSlice, flag.gx, flag.gz)

	-- Origin Hub Sanctuary Rule: enemies cannot enter the public social hub planes H(0) or V(0)
	if Coordinates.isOriginHubSlice(targetSlice) then
		entity.flagCooldown = Config.ENEMY_FLAG_COOLDOWN
		entity.dir = -entity.dir
		entity.cachedNextIx = nil
		entity.cachedNextIz = nil
		return false
	end

	entity.sliceId = targetSlice
	entity.s = targetS
	entity.y = flag.groundY + 1
	entity.vs = 0
	entity.vy = 0
	entity.dir = if newDir >= 0 then 1 else -1
	entity.emergeTimer = Config.FLAG_EMERGENCE_TELEGRAPH_TIME
	entity.flagCooldown = Config.ENEMY_FLAG_COOLDOWN + Config.FLAG_EMERGENCE_TELEGRAPH_TIME
	entity.cachedNextIx = nil
	entity.cachedNextIz = nil

	ctx.nextTelegraphId += 1
	table.insert(ctx.telegraphs, {
		id = ctx.nextTelegraphId,
		entityId = entity.id,
		archetype = entity.archetype,
		fromSliceId = fromSlice,
		targetSliceId = targetSlice,
		s = targetS,
		y = flag.groundY + 1,
		gx = flag.gx,
		gz = flag.gz,
		remaining = Config.FLAG_EMERGENCE_TELEGRAPH_TIME,
		duration = Config.FLAG_EMERGENCE_TELEGRAPH_TIME,
	})

	ctx.emitEvent({
		kind = "EnemyEmerging",
		sliceId = targetSlice,
		s = targetS,
		y = flag.groundY + 1,
		detail = entity.archetype,
	})
	return true
end

-- Computes desired travel direction (and optional flag pivot) toward a target lattice intersection
local function steerAlongGraphToward(
	ctx: SimContext,
	entity: EntityState,
	goalIx: number,
	goalIz: number,
	avoidFirstNeighborKey: string?
)
	local curIx, curIz = getEntityNearestLattice(entity)
	local flagHere = getIntersectionOnSliceAtTile(
		ctx.worldSeed,
		entity.sliceId,
		if entity.sliceId.axis == "X" then curIx else curIz
	)
	local flagS = if entity.sliceId.axis == "X"
		then Coordinates.latticeToTile(curIx)
		else Coordinates.latticeToTile(curIz)
	local distToFlag = math.abs(entity.s - flagS)

	-- Already at goal lattice node: if player is on orthogonal non-hub slice here, switch!
	if curIx == goalIx and curIz == goalIz then
		entity.cachedNextIx = nil
		entity.cachedNextIz = nil
		if not Coordinates.slicesEqual(entity.sliceId, ctx.player.sliceId) then
			local targetSlice, targetS = Coordinates.switchAtIntersection(
				entity.sliceId,
				Coordinates.latticeToTile(curIx),
				Coordinates.latticeToTile(curIz)
			)
			if
				not Coordinates.isOriginHubSlice(targetSlice)
				and flagHere ~= nil
				and distToFlag <= 0.65
			then
				if entity.flagCooldown <= 0 then
					local chaseDir = 1
					if Coordinates.slicesEqual(targetSlice, ctx.player.sliceId) then
						chaseDir = signNonZero(ctx.player.s - targetS, 1)
					end
					beginFlagSwitch(ctx, entity, flagHere, chaseDir)
				else
					entity.vs = 0
				end
				return
			end
		end
		if math.abs(flagS - entity.s) > 0.25 then
			entity.dir = signNonZero(flagS - entity.s, entity.dir)
		end
		return
	end

	-- Throttle A* pathfinding via entity.aiTimer & cached next hop to prevent CPU spikes
	local needRepath = entity.aiTimer <= 0
		or entity.cachedNextIx == nil
		or entity.cachedNextIz == nil
		or (curIx == entity.cachedNextIx and curIz == entity.cachedNextIz)

	if needRepath then
		entity.aiTimer = Config.AI_REPATH_INTERVAL
		local path = NavigationGraph.findPath(
			ctx.worldSeed,
			curIx,
			curIz,
			goalIx,
			goalIz,
			10,
			avoidFirstNeighborKey,
			true
		)
		if path == nil and avoidFirstNeighborKey ~= nil then
			path =
				NavigationGraph.findPath(ctx.worldSeed, curIx, curIz, goalIx, goalIz, 10, nil, true)
		end

		if path ~= nil and #path >= 2 then
			entity.cachedNextIx = path[2].ix
			entity.cachedNextIz = path[2].iz
		else
			entity.cachedNextIx = nil
			entity.cachedNextIz = nil
		end
	end

	if entity.cachedNextIx == nil or entity.cachedNextIz == nil then
		if math.abs(flagS - entity.s) > 0.25 then
			entity.dir = signNonZero(flagS - entity.s, entity.dir)
		end
		return
	end

	local dx = (entity.cachedNextIx :: number) - curIx
	local dz = (entity.cachedNextIz :: number) - curIz
	local neededAxis: "X" | "Z" = if dx ~= 0 then "X" else "Z"
	local neededDir = if neededAxis == "X" then signNonZero(dx, 1) else signNonZero(dz, 1)

	if entity.sliceId.axis == neededAxis then
		entity.dir = neededDir
	else
		-- Need to reach curIx/curIz flag first and switch axes!
		if flagHere ~= nil and distToFlag <= 0.65 then
			if entity.flagCooldown <= 0 then
				beginFlagSwitch(ctx, entity, flagHere, neededDir)
			end
		elseif math.abs(flagS - entity.s) > 0.15 then
			entity.dir = signNonZero(flagS - entity.s, entity.dir)
		end
	end
end

local function stepHunterAI(ctx: SimContext, entity: EntityState)
	local player = ctx.player
	local sameSlice = Coordinates.slicesEqual(entity.sliceId, player.sliceId)

	if
		sameSlice
		and not hasBarrierBetweenOnSlice(ctx.worldSeed, entity.sliceId, entity.s, player.s)
	then
		-- Direct line of pursuit along current slice
		if math.abs(player.s - entity.s) > 0.25 then
			entity.dir = signNonZero(player.s - entity.s, entity.dir)
		end
		return
	end

	-- Compute player's projected ahead intersection for shortcut interception
	local pIx, pIz = getPlayerNearestLattice(player)
	local moveSign = if math.abs(player.vs) > 0.5
		then signNonZero(player.vs, player.facingDir)
		else player.facingDir

	local goalIx = pIx
	local goalIz = pIz
	local avoidTrailingKey: string? = nil

	if not sameSlice and math.abs(player.vs) > 2.5 then
		-- Project one intersection ahead of a moving player if that flag exists & edge is open
		local candIx = if player.sliceId.axis == "X" then pIx + moveSign else pIx
		local candIz = if player.sliceId.axis == "Z" then pIz + moveSign else pIz
		local spanIdx = if player.sliceId.axis == "X"
			then (if moveSign > 0 then pIx else pIx - 1)
			else (if moveSign > 0 then pIz else pIz - 1)
		local pSliceLattice = if player.sliceId.axis == "X" then pIz else pIx

		if
			NavigationGraph.isUnitSpanOpen(
				ctx.worldSeed,
				player.sliceId.axis,
				pSliceLattice,
				spanIdx
			) and IntersectionRules.getAt(ctx.worldSeed, candIx, candIz).exists
		then
			local eIx, eIz = getEntityNearestLattice(entity)
			if not (eIx == candIx and eIz == candIz) and not (eIx == pIx and eIz == pIz) then
				goalIx = candIx
				goalIz = candIz
				avoidTrailingKey = Coordinates.intersectionKey(pIx, pIz)
			end
		end
	end

	steerAlongGraphToward(ctx, entity, goalIx, goalIz, avoidTrailingKey)
end

local function stepWandererAI(ctx: SimContext, entity: EntityState)
	local curIx, curIz = getEntityNearestLattice(entity)

	if
		entity.targetIx == nil
		or entity.targetIz == nil
		or (curIx == entity.targetIx and curIz == entity.targetIz)
	then
		local flagS = if entity.sliceId.axis == "X"
			then Coordinates.latticeToTile(curIx)
			else Coordinates.latticeToTile(curIz)
		if entity.targetIx == nil or math.abs(entity.s - flagS) <= 0.6 then
			local neighbors = NavigationGraph.getNeighbors(ctx.worldSeed, curIx, curIz)
			local orthogonalNeighbors: { NavigationGraph.GraphEdge } = {}
			local validNeighbors: { NavigationGraph.GraphEdge } = {}
			for _, edge in neighbors do
				local onOriginHub = (edge.axis == "X" and curIz == 0)
					or (edge.axis == "Z" and curIx == 0)
				if not onOriginHub then
					table.insert(validNeighbors, edge)
					if edge.axis ~= entity.sliceId.axis and edge.toIx ~= 0 and edge.toIz ~= 0 then
						table.insert(orthogonalNeighbors, edge)
					end
				end
			end
			local pool = if #orthogonalNeighbors > 0 then orthogonalNeighbors else validNeighbors
			if #pool > 0 then
				local pick = SeedHash.intRange(
					ctx.worldSeed,
					SALT_AI,
					1,
					#pool,
					entity.id,
					ctx.tickCount,
					curIx * 31 + curIz
				)
				entity.targetIx = pool[pick].toIx
				entity.targetIz = pool[pick].toIz
			end
		end
	end

	if entity.targetIx ~= nil and entity.targetIz ~= nil then
		steerAlongGraphToward(ctx, entity, entity.targetIx, entity.targetIz, nil)
	end
end

local function stepGuardianAI(ctx: SimContext, entity: EntityState)
	local loop = entity.guardianLoop
	if loop == nil or #loop < 2 then
		local curIx, curIz = getEntityNearestLattice(entity)
		loop = NavigationGraph.buildGuardianLoop(ctx.worldSeed, curIx, curIz)
		entity.guardianLoop = loop
		entity.guardianStep = 1
	end

	local validLoop = loop :: { LatticeCoord }
	if #validLoop < 2 then
		return
	end

	local target = validLoop[entity.guardianStep]
	local curIx, curIz = getEntityNearestLattice(entity)
	if curIx == target.ix and curIz == target.iz then
		local flagS = if entity.sliceId.axis == "X"
			then Coordinates.latticeToTile(curIx)
			else Coordinates.latticeToTile(curIz)
		if math.abs(entity.s - flagS) <= 0.55 then
			entity.guardianStep = (entity.guardianStep % #validLoop) + 1
			target = validLoop[entity.guardianStep]
		end
	end

	steerAlongGraphToward(ctx, entity, target.ix, target.iz, nil)
end

local function stepDimensionalKoopaAI(ctx: SimContext, entity: EntityState)
	if entity.flagCooldown > 0 then
		return
	end
	local curIx, curIz = getEntityNearestLattice(entity)
	local alongLattice = if entity.sliceId.axis == "X" then curIx else curIz
	local flagS = Coordinates.latticeToTile(alongLattice)
	if math.abs(entity.s - flagS) <= 0.45 then
		local flag = getIntersectionOnSliceAtTile(ctx.worldSeed, entity.sliceId, alongLattice)
		if flag ~= nil then
			local roll =
				SeedHash.unitFloat(ctx.worldSeed, SALT_AI, entity.id, ctx.tickCount, alongLattice)
			if roll < 0.55 then
				local newDir = if roll < 0.275 then 1 else -1
				beginFlagSwitch(ctx, entity, flag, newDir)
			else
				entity.flagCooldown = Config.ENEMY_FLAG_COOLDOWN
			end
		end
	end
end

local function desiredSpeedForArchetype(entity: EntityState): number
	local arch: EnemyArchetype = entity.archetype
	if arch == "Goomba" then
		return Config.GOOMBA_SPEED
	elseif arch == "LocalKoopa" or arch == "DimensionalKoopa" then
		return Config.KOOPA_SPEED
	elseif arch == "Shell" then
		return if entity.shellMoving then Config.SHELL_SPEED else 0
	elseif arch == "Hunter" then
		return Config.HUNTER_SPEED
	elseif arch == "Wanderer" then
		return Config.WANDERER_SPEED
	elseif arch == "Guardian" then
		return Config.GUARDIAN_SPEED
	end
	return Config.GOOMBA_SPEED
end

function EnemyAI.stepAll(ctx: SimContext, dt: number)
	-- 1. Advance active emergence telegraphs
	local tIdx = 1
	while tIdx <= #ctx.telegraphs do
		local tel = ctx.telegraphs[tIdx]
		tel.remaining -= dt
		if tel.remaining <= 0 then
			table.remove(ctx.telegraphs, tIdx)
		else
			tIdx += 1
		end
	end

	-- 2. Advance every active entity within its authoritative slice
	for _, entity in ctx.entities do
		if entity.alive then
			if entity.flagCooldown > 0 then
				entity.flagCooldown = math.max(0, entity.flagCooldown - dt)
			end
			if entity.shellSafeTimer > 0 then
				entity.shellSafeTimer = math.max(0, entity.shellSafeTimer - dt)
			end
			if entity.aiTimer > 0 then
				entity.aiTimer = math.max(0, entity.aiTimer - dt)
			end

			if entity.emergeTimer > 0 then
				entity.emergeTimer = math.max(0, entity.emergeTimer - dt)
			else
				-- High-level navigation policy
				if entity.archetype == "Hunter" then
					stepHunterAI(ctx, entity)
				elseif entity.archetype == "Wanderer" then
					stepWandererAI(ctx, entity)
				elseif entity.archetype == "Guardian" then
					stepGuardianAI(ctx, entity)
				elseif entity.archetype == "DimensionalKoopa" then
					stepDimensionalKoopaAI(ctx, entity)
				end

				-- Re-check emergeTimer in case AI just triggered a flag switch
				if entity.emergeTimer <= 0 then
					local sliceForTile = entity.sliceId
					local getSliceTile = function(colS: number, rowY: number): TileKind
						return ctx.getTile(sliceForTile, colS, rowY)
					end

					-- Ledge turn for cautious Koopas (allow walking down 1-tile steps, turn at true pits)
					if
						(entity.archetype == "LocalKoopa" or entity.archetype == "DimensionalKoopa")
						and entity.onGround
					then
						local probeS = entity.s + entity.dir * (entity.width * 0.5 + 0.22)
						if
							not PlatformerPhysics.hasFloorWithinDrop(
								probeS,
								entity.y,
								1,
								getSliceTile
							)
						then
							entity.dir = -entity.dir
						end
					end

					-- Gap jump for agile graph traversers (Hunter, Wanderer, Guardian)
					local isAgile = entity.archetype == "Hunter"
						or entity.archetype == "Wanderer"
						or entity.archetype == "Guardian"

					if isAgile and entity.onGround then
						local probeS = entity.s + entity.dir * (entity.width * 0.5 + 0.35)
						if
							not PlatformerPhysics.hasFloorWithinDrop(
								probeS,
								entity.y,
								2,
								getSliceTile
							)
						then
							entity.vy = 20.5
							entity.onGround = false
						end
					end

					local speed = desiredSpeedForArchetype(entity)
					if isAgile and not entity.onGround and entity.vy > -6 then
						speed = math.max(speed, 5.6)
					end
					entity.vs = entity.dir * speed
					local grav = if isAgile and entity.vy > 0
						then Config.GRAVITY_UP
						else Config.GRAVITY_DOWN
					entity.vy = math.max(-Config.MAX_FALL_SPEED, entity.vy - grav * dt)

					local step = PlatformerPhysics.stepBody(
						entity.s,
						entity.y,
						entity.vs,
						entity.vy,
						entity.width,
						entity.height,
						dt,
						true,
						getSliceTile
					)

					entity.s = step.s
					entity.y = step.y
					entity.vy = step.vy
					entity.onGround = step.onGround

					if step.hitWallLeft or step.hitWallRight then
						if
							entity.archetype == "Hunter"
							or entity.archetype == "Wanderer"
							or entity.archetype == "Guardian"
						then
							-- Hop up stepped terrain; reverse only if already airborne against tall wall
							if step.onGround then
								entity.vy = 14.8
								entity.onGround = false
							end
						else
							entity.dir = if step.hitWallRight then -1 else 1
						end
					end

					if entity.y < Config.PIT_DEATH_Y then
						entity.alive = false
					end
				end
			end
		end
	end

	-- 3. Resolve moving Shell vs same-slice enemy collisions
	for _, shell in ctx.entities do
		if
			shell.alive
			and shell.archetype == "Shell"
			and shell.shellMoving
			and shell.emergeTimer <= 0
		then
			local shellBox = AABB.fromFootCenter(shell.s, shell.y, shell.width, shell.height)
			for _, target in ctx.entities do
				if
					target.alive
					and target.id ~= shell.id
					and target.emergeTimer <= 0
					and Coordinates.slicesEqual(shell.sliceId, target.sliceId)
				then
					local targetBox =
						AABB.fromFootCenter(target.s, target.y, target.width, target.height)
					if AABB.overlaps(shellBox, targetBox) then
						target.alive = false
						ctx.addScore(200)
						ctx.emitEvent({
							kind = "EnemyStomped",
							sliceId = target.sliceId,
							s = target.s,
							y = target.y,
							detail = `shell_hit:{target.archetype}`,
						})
					end
				end
			end
		end
	end
end

return EnemyAI
