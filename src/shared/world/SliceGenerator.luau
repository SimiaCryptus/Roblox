--!strict

local Config = require("../Config")
local Coordinates = require("../math/Coordinates")
local IntersectionRules = require("./IntersectionRules")
local SeedHash = require("../math/SeedHash")
local Types = require("../Types")

type CoinMarker = Types.CoinMarker
type EnemyArchetype = Types.EnemyArchetype
type EnemySpawnSpec = Types.EnemySpawnSpec
type IntersectionSpec = Types.IntersectionSpec
type PowerupKind = Types.PowerupKind
type PowerupMarker = Types.PowerupMarker
type SliceId = Types.SliceId
type SpanArchetype = Types.SpanArchetype
type SpanData = Types.SpanData
type TileKind = Types.TileKind

local SliceGenerator = {}

local SALT_SPAN = SeedHash.stringSalt("slice_span_gen")
local SALT_ENEMY = SeedHash.stringSalt("slice_enemy_gen")
local SALT_POWERUP = SeedHash.stringSalt("slice_powerup_gen")

local ALL_POWERUPS: { PowerupKind } = {
	"Fireball",
	"BigSize",
	"Invincible",
	"MultiJump",
	"SuperSpeed",
}

local NORMAL_ARCHETYPES: { SpanArchetype } = {
	"Flat",
	"Stepped",
	"GapBridge",
	"HighLow",
}

local function setTile(
	tiles: { [number]: { [number]: TileKind } },
	s: number,
	y: number,
	kind: TileKind
)
	local col = tiles[s]
	if col == nil then
		col = {}
		tiles[s] = col
	end
	col[y] = kind
end

function SliceGenerator.getTile(span: SpanData, s: number, y: number): TileKind
	local col = span.tiles[s]
	if col == nil then
		return "Empty"
	end
	return col[y] or "Empty"
end

local function fillGroundColumn(
	tiles: { [number]: { [number]: TileKind } },
	s: number,
	topY: number,
	minY: number
)
	for y = minY, topY do
		setTile(tiles, s, y, "Ground")
	end
end

local function clearAirColumn(
	tiles: { [number]: { [number]: TileKind } },
	s: number,
	fromY: number,
	toY: number
)
	local col = tiles[s]
	if col == nil then
		return
	end
	for y = fromY, toY do
		col[y] = nil
	end
end

function SliceGenerator.spanKey(sliceId: SliceId, spanIndex: number): string
	return `{sliceId.axis}:{sliceId.index}:{spanIndex}`
end

function SliceGenerator.generateSpan(
	worldSeed: number,
	sliceId: SliceId,
	spanIndex: number
): SpanData
	local spacing = Config.LATTICE_SPACING
	local startTile = spanIndex * spacing
	local endTile = (spanIndex + 1) * spacing
	local minY = 0
	local maxY = Config.MAX_GROUND_Y + 14

	local onLattice = (sliceId.index % spacing) == 0
	local sliceLattice = math.floor((sliceId.index / spacing) + 0.5)

	local leftSpec: IntersectionSpec? = nil
	local rightSpec: IntersectionSpec? = nil

	if onLattice then
		if sliceId.axis == "X" then
			leftSpec = IntersectionRules.getAt(worldSeed, spanIndex, sliceLattice)
			rightSpec = IntersectionRules.getAt(worldSeed, spanIndex + 1, sliceLattice)
		else
			leftSpec = IntersectionRules.getAt(worldSeed, sliceLattice, spanIndex)
			rightSpec = IntersectionRules.getAt(worldSeed, sliceLattice, spanIndex + 1)
		end
	end

	local leftY = if leftSpec ~= nil then leftSpec.groundY else 3
	local rightY = if rightSpec ~= nil then rightSpec.groundY else 3

	local axisCode = if sliceId.axis == "X" then 1 else 2
	local rng = SeedHash.createStream(worldSeed, SALT_SPAN, axisCode, sliceId.index, spanIndex)

	local isOriginHub = Coordinates.isOriginHubSlice(sliceId)
	local isBarrier = onLattice
		and not isOriginHub
		and IntersectionRules.isBarrierSpan(worldSeed, sliceId.axis, sliceLattice, spanIndex)
	local archetype: SpanArchetype = "Flat"

	if isOriginHub then
		-- Origin Hub planes H(0) and V(0) are pit-free social promenades with optional HighLow pavilions
		archetype = if spanIndex % 2 == 0 then "Flat" else "HighLow"
	elseif isBarrier then
		archetype =
			IntersectionRules.getBarrierKind(worldSeed, sliceId.axis, sliceLattice, spanIndex)
	else
		local pick = rng:nextInt(1, #NORMAL_ARCHETYPES)
		archetype = NORMAL_ARCHETYPES[pick]
	end

	local tiles: { [number]: { [number]: TileKind } } = {}
	local coins: { CoinMarker } = {}
	local powerups: { PowerupMarker } = {}
	local enemySpawns: { EnemySpawnSpec } = {}

	local padHalf = Config.FLAG_PAD_HALF_WIDTH
	local innerStart = startTile + padHalf + 1
	local innerEnd = endTile - padHalf - 1
	local innerLen = math.max(1, innerEnd - innerStart + 1)

	-- Track surface ground height per tile column (nil if gap/chasm)
	local floorYByS: { [number]: number? } = {}

	-- 1. Pin flat endpoint pads so orthogonal intersections always match groundY exactly
	for s = startTile, startTile + padHalf do
		fillGroundColumn(tiles, s, leftY, minY)
		floorYByS[s] = leftY
	end
	for s = endTile - padHalf, endTile - 1 do
		fillGroundColumn(tiles, s, rightY, minY)
		floorYByS[s] = rightY
	end

	-- Baseline interpolated heights across inner span
	local function interpolatedY(s: number): number
		local t = (s - innerStart) / innerLen
		local raw = leftY + (rightY - leftY) * t
		return math.clamp(math.floor(raw + 0.5), Config.MIN_GROUND_Y, Config.MAX_GROUND_Y)
	end

	-- 2. Build inner span according to archetype
	if archetype == "Flat" then
		for s = innerStart, innerEnd do
			local gy = interpolatedY(s)
			fillGroundColumn(tiles, s, gy, minY)
			floorYByS[s] = gy
		end

		local blockCenter = math.floor((innerStart + innerEnd) * 0.5)
		local baseH = (floorYByS[blockCenter] or leftY) + 4
		for s = blockCenter - 2, blockCenter + 2 do
			local kind: TileKind = if s == blockCenter or s == blockCenter + 2
				then "Question"
				else "Brick"
			setTile(tiles, s, baseH, kind)
			table.insert(coins, {
				id = `{sliceId.axis}:{sliceId.index}:{spanIndex}:c:{s}`,
				s = s,
				y = baseH + 1.5,
			})
		end
	elseif archetype == "Stepped" then
		local mid = math.floor((innerStart + innerEnd) * 0.5)
		local peakLift = rng:nextInt(1, 2)
		for s = innerStart, innerEnd do
			local gy = interpolatedY(s)
			local distFromMid = math.abs(s - mid)
			if distFromMid <= 3 then
				gy = math.min(Config.MAX_GROUND_Y + 2, gy + peakLift)
			elseif distFromMid <= 6 then
				gy = math.min(Config.MAX_GROUND_Y + 1, gy + 1)
			end
			fillGroundColumn(tiles, s, gy, minY)
			floorYByS[s] = gy
		end

		for s = mid - 2, mid + 2 do
			local gy = floorYByS[s] or leftY
			table.insert(coins, {
				id = `{sliceId.axis}:{sliceId.index}:{spanIndex}:c:{s}`,
				s = s,
				y = gy + 1.6,
			})
		end
		setTile(tiles, mid, (floorYByS[mid] or leftY) + 4, "Question")
	elseif archetype == "GapBridge" then
		local gap1Start = innerStart + 4
		local gap1End = gap1Start + 2 -- 3-tile jumpable gap
		local gap2Start = innerEnd - 6
		local gap2End = gap2Start + 2

		for s = innerStart, innerEnd do
			local inGap = (s >= gap1Start and s <= gap1End) or (s >= gap2Start and s <= gap2End)
			if not inGap then
				local gy = interpolatedY(s)
				fillGroundColumn(tiles, s, gy, minY)
				floorYByS[s] = gy
			else
				floorYByS[s] = nil
			end
		end

		-- OneWay bridge above middle island + coin arcs over gaps
		local bridgeY = math.max(leftY, rightY) + 3
		for s = gap1End + 1, gap2Start - 1 do
			setTile(tiles, s, bridgeY, "OneWay")
		end
		table.insert(coins, {
			id = `{sliceId.axis}:{sliceId.index}:{spanIndex}:gap1`,
			s = gap1Start + 1.0,
			y = interpolatedY(gap1Start) + 2.4,
		})
		table.insert(coins, {
			id = `{sliceId.axis}:{sliceId.index}:{spanIndex}:gap2`,
			s = gap2Start + 1.0,
			y = interpolatedY(gap2Start) + 2.4,
		})
	elseif archetype == "HighLow" then
		for s = innerStart, innerEnd do
			local gy = interpolatedY(s)
			fillGroundColumn(tiles, s, gy, minY)
			floorYByS[s] = gy
		end

		local highY = math.max(leftY, rightY) + 4
		for s = innerStart + 3, innerEnd - 3 do
			local kind: TileKind = if (s - innerStart) % 4 == 0 then "Brick" else "OneWay"
			setTile(tiles, s, highY, kind)
			if (s - innerStart) % 2 == 1 then
				table.insert(coins, {
					id = `{sliceId.axis}:{sliceId.index}:{spanIndex}:hi:{s}`,
					s = s,
					y = highY + 1.5,
				})
			end
		end
	elseif archetype == "BarrierWall" then
		for s = innerStart, innerEnd do
			local gy = interpolatedY(s)
			fillGroundColumn(tiles, s, gy, minY)
			floorYByS[s] = gy
		end

		local mid = math.floor((innerStart + innerEnd) * 0.5)
		local wallTop = math.max(leftY, rightY) + 12
		for s = mid - 1, mid + 2 do
			local gy = floorYByS[s] or leftY
			for y = gy + 1, wallTop do
				setTile(tiles, s, y, "Monolith")
			end
		end
	elseif archetype == "BarrierChasm" then
		-- 12-tile wide unjumpable abyss with monolith warning lips on each side
		local mid = math.floor((innerStart + innerEnd) * 0.5)
		local chasmStart = mid - 5
		local chasmEnd = mid + 6
		for s = innerStart, innerEnd do
			if s < chasmStart or s > chasmEnd then
				local gy = interpolatedY(s)
				fillGroundColumn(tiles, s, gy, minY)
				floorYByS[s] = gy
				if s == chasmStart - 1 or s == chasmEnd + 1 then
					setTile(tiles, s, gy + 1, "Monolith")
				end
			else
				floorYByS[s] = nil
			end
		end
	end

	-- 3. Enforce clear air above both endpoint flag pads so flagpoles are never obstructed
	for s = startTile, startTile + padHalf do
		clearAirColumn(tiles, s, leftY + 1, leftY + 8)
	end
	for s = endTile - padHalf, endTile - 1 do
		clearAirColumn(tiles, s, rightY + 1, rightY + 8)
	end

	-- 4. Populate paced, reprieve-rich enemy spawns (ZERO spawns in Origin Hub slices H(0) and V(0)!)
	local enemyRng =
		SeedHash.createStream(worldSeed, SALT_ENEMY, axisCode, sliceId.index, spanIndex)
	local tierDistance = math.max(math.abs(sliceLattice), math.abs(spanIndex))

	local function tryAddEnemy(
		slotLabel: string,
		candidateS: number,
		preferredArchetype: EnemyArchetype,
		dir: number
	)
		local col = math.floor(candidateS)
		local gy = floorYByS[col]
		if gy == nil then
			return
		end
		if
			SliceGenerator.getTile({
				key = "",
				sliceId = sliceId,
				spanIndex = spanIndex,
				startTile = startTile,
				endTile = endTile,
				minY = minY,
				maxY = maxY,
				archetype = archetype,
				isBarrier = isBarrier,
				tiles = tiles,
				coins = coins,
				powerups = powerups,
				enemySpawns = enemySpawns,
				leftFlag = leftSpec,
				rightFlag = rightSpec,
			}, col, gy + 1) ~= "Empty"
		then
			return
		end

		table.insert(enemySpawns, {
			spawnId = `{sliceId.axis}:{sliceId.index}:{spanIndex}:{slotLabel}`,
			archetype = preferredArchetype,
			s = col,
			y = gy + 1,
			dir = dir,
		})
	end

	-- Deterministic Reprieve Rhythm:
	-- * Origin Hubs (H(0) and V(0)): 100% safe social zones (0 enemies)
	-- * Every 3rd adventure span + 25% additional quiet chance: Reprieve span (0 enemies, pure platforming/coins)
	local isScheduledReprieve = ((math.abs(spanIndex * 3 + sliceLattice * 5) % 3) == 1)
		or enemyRng:nextChance(0.25)

	if not isOriginHub and not isBarrier and not isScheduledReprieve then
		local s1 = enemyRng:nextInt(innerStart + 4, innerEnd - 4)
		local roll = enemyRng:nextFloat()
		local arch1: EnemyArchetype = "Goomba"

		if tierDistance <= 2 then
			-- Tier I near hub: gentle classic encounters only
			arch1 = if roll < 0.58 then "Goomba" else "LocalKoopa"
		elseif tierDistance <= 4 then
			-- Tier II mid-range: introduce DimensionalKoopa & Wanderer
			if roll < 0.14 then
				arch1 = "Wanderer"
			elseif roll < 0.38 then
				arch1 = "DimensionalKoopa"
			elseif roll < 0.68 then
				arch1 = "LocalKoopa"
			else
				arch1 = "Goomba"
			end
		else
			-- Tier III deep frontier: full ecology including rare Hunters & Guardians
			if roll < 0.12 then
				arch1 = "Hunter"
			elseif roll < 0.28 then
				arch1 = "Guardian"
			elseif roll < 0.46 then
				arch1 = "Wanderer"
			elseif roll < 0.68 then
				arch1 = "DimensionalKoopa"
			elseif roll < 0.84 then
				arch1 = "LocalKoopa"
			else
				arch1 = "Goomba"
			end
		end

		local dir1 = if enemyRng:nextChance(0.5) then 1 else -1
		tryAddEnemy("e1", s1, arch1, dir1)

		-- Rare second small enemy only on Tier II+ wide spans so levels never feel crowded
		if
			tierDistance >= 3
			and (archetype == "Flat" or archetype == "HighLow")
			and enemyRng:nextChance(0.24)
		then
			local offsetS = if s1 < (innerStart + innerEnd) * 0.5 then s1 + 6 else s1 - 6
			local clampedS2 = math.clamp(offsetS, innerStart + 3, innerEnd - 3)
			local dir2 = if enemyRng:nextChance(0.5) then 1 else -1
			tryAddEnemy("e2", clampedS2, "Goomba", dir2)
		end
	end

	-- 5. Populate Powerup pickups:
	-- First levels directly adjacent to Origin Hub planes (|sliceLattice| == 1 OR entrance spans -1/0)
	-- have ABUNDANT powerups (2-3 per span) showcasing all 5 powerups!
	if not isOriginHub and not isBarrier then
		local powerRng =
			SeedHash.createStream(worldSeed, SALT_POWERUP, axisCode, sliceId.index, spanIndex)
		local isFirstAdjacentLevel = (math.abs(sliceLattice) == 1)
			or (spanIndex == 0 or spanIndex == -1)
		local desiredCount = if isFirstAdjacentLevel
			then powerRng:nextInt(2, 3)
			elseif powerRng:nextChance(0.45) then 1
			else 0

		local slotOffsets = {
			innerStart + 3,
			math.floor((innerStart + innerEnd) * 0.5),
			innerEnd - 3,
		}
		for idx = 1, desiredCount do
			local col = slotOffsets[idx] or math.floor((innerStart + innerEnd) * 0.5)
			local gy = floorYByS[col]
			if gy ~= nil then
				local kindIndex = (
					(math.abs(spanIndex * 3 + sliceLattice * 2 + idx) + powerRng:nextInt(0, 4))
					% #ALL_POWERUPS
				) + 1
				table.insert(powerups, {
					id = `{sliceId.axis}:{sliceId.index}:{spanIndex}:pw:{idx}`,
					kind = ALL_POWERUPS[kindIndex],
					s = col,
					y = gy + 1.8,
				})
			end
		end
	end

	local leftFlag = if leftSpec ~= nil and leftSpec.exists then leftSpec else nil
	local rightFlag = if rightSpec ~= nil and rightSpec.exists then rightSpec else nil

	return {
		key = SliceGenerator.spanKey(sliceId, spanIndex),
		sliceId = sliceId,
		spanIndex = spanIndex,
		startTile = startTile,
		endTile = endTile,
		minY = minY,
		maxY = maxY,
		archetype = archetype,
		isBarrier = isBarrier,
		tiles = tiles,
		coins = coins,
		powerups = powerups,
		enemySpawns = enemySpawns,
		leftFlag = leftFlag,
		rightFlag = rightFlag,
	}
end

return SliceGenerator
