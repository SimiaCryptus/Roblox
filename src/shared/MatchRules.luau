--!strict

local GravityMath = require("./GravityMath")
local Types = require("./Types")

type UnitAxis = Types.UnitAxis
type Vec3 = Types.Vec3
type GameMode = Types.GameMode
type PlayerRole = Types.PlayerRole
type GeneratedWorld = Types.GeneratedWorld

export type PingKind =
	"KeystonePing"
	| "ShrineBankPing"
	| "VaultUnlockPing"
	| "DecoyChime"
	| "PolarityFlip"
	| "EchoPulse"
	| "TagEvent"
	| "CageRescue"

export type PerceptionPing = {
	kind: PingKind,
	worldPos: Vec3,
	roomId: number,
	downAxis: UnitAxis,
	sourcePlayerId: string?,
	createdAt: number,
}

export type PolarityCurtain = {
	id: number,
	worldPos: Vec3,
	roomId: number,
	forcedDown: UnitAxis,
	ownerId: string,
	consumed: boolean,
}

export type PlayerMatchState = {
	playerId: string,
	displayName: string,
	role: PlayerRole,
	downAxis: UnitAxis,
	roomId: number,
	position: Vec3,
	unbankedCoins: number,
	bankedCoins: number,
	tagsMade: number,
	rescuesMade: number,
	heartsRemaining: number,
	cagedInId: number?,
	tagImmunityUntil: number,
	echoPulseReadyAt: number,
}

export type MatchConfig = {
	mode: GameMode,
	roundDuration: number,
	headStartDuration: number,
	quotaTarget: number,
	crownWinTarget: number,
	tagRadius: number,
	gadgetCost: number,
	soloVaultWindow: number,
	groupVaultWindow: number,
}

export type MatchInstance = {
	config: MatchConfig,
	world: GeneratedWorld,
	elapsed: number,
	started: boolean,
	ended: boolean,
	winnerSummary: string?,
	teamBankedCoins: number,
	exitsUnlocked: boolean,
	players: { [string]: PlayerMatchState },
	playerOrder: { string },
	pings: { PerceptionPing },
	curtains: { PolarityCurtain },
}

local MatchRules = {}

MatchRules.SHIMMER_THRESHOLD = 10
MatchRules.DEFAULT_TAG_RADIUS = 5.5
MatchRules.GADGET_COIN_COST = 3

function MatchRules.recommendModeForPlayerCount(playerCount: number): GameMode
	if playerCount <= 1 then
		return "SoloHeist"
	elseif playerCount <= 3 then
		return "CrownAndCoin"
	else
		return "EscherHunt"
	end
end

function MatchRules.defaultConfigForMode(mode: GameMode, playerCount: number): MatchConfig
	local runners = math.max(1, playerCount - 1)
	local quota = if mode == "SoloHeist" then 45 else math.max(50, runners * 30)
	local duration = if mode == "SoloHeist"
		then 240
		elseif mode == "CrownAndCoin" then 210
		elseif mode == "RelativityInfection" then 210
		else 270
	local headStart = if mode == "EscherHunt" or mode == "RelativityInfection" then 15 else 0

	return {
		mode = mode,
		roundDuration = duration,
		headStartDuration = headStart,
		quotaTarget = quota,
		crownWinTarget = 75,
		tagRadius = MatchRules.DEFAULT_TAG_RADIUS,
		gadgetCost = MatchRules.GADGET_COIN_COST,
		soloVaultWindow = 12.0,
		groupVaultWindow = 4.5,
	}
end

function MatchRules.computeComboMultiplier(unbankedCoins: number): number
	local tiers = math.floor(math.max(0, unbankedCoins) / 5)
	return 1.0 + tiers * 0.10
end

function MatchRules.hasUnbankedShimmer(unbankedCoins: number): boolean
	return unbankedCoins >= MatchRules.SHIMMER_THRESHOLD
end

function MatchRules.computeInfectionSurvivalMultiplier(match: MatchInstance): number
	if match.config.mode ~= "RelativityInfection" then
		return 1.0
	end
	local seekerCount = 0
	for _, pid in match.playerOrder do
		local ps = match.players[pid]
		if ps and ps.role == "Seeker" then
			seekerCount += 1
		end
	end
	if seekerCount >= 4 then
		return 3.0
	elseif seekerCount >= 2 then
		return 2.0
	end
	return 1.0
end

function MatchRules.canRoleCollectCoins(role: PlayerRole): boolean
	return role == "Runner"
end

function MatchRules.createMatch(
	world: GeneratedWorld,
	playerEntries: { { id: string, name: string } },
	overrideMode: GameMode?
): MatchInstance
	local count = math.max(1, #playerEntries)
	local mode = if overrideMode ~= nil
		then overrideMode
		else MatchRules.recommendModeForPlayerCount(count)
	local config = MatchRules.defaultConfigForMode(mode, count)

	local players: { [string]: PlayerMatchState } = {}
	local order: { string } = {}

	local seekerCount = 0
	if mode == "EscherHunt" then
		seekerCount = if #playerEntries >= 8 then 2 elseif #playerEntries >= 2 then 1 else 0
	elseif mode == "RelativityInfection" then
		seekerCount = if #playerEntries >= 2 then 1 else 0
	end

	-- Prefer starting players on standard NegY floor so walking/leaping onto walls & ceilings feels intentional
	local negYRooms: { Types.PlacedRoom } = {}
	for _, r in world.rooms do
		for _, wd in r.walkableDowns do
			if wd == "NegY" then
				table.insert(negYRooms, r)
				break
			end
		end
	end

	for idx, entry in playerEntries do
		local room = if #negYRooms > 0
			then negYRooms[((idx - 1) % #negYRooms) + 1]
			else world.rooms[((idx - 1) % #world.rooms) + 1]
		local spawnDown: UnitAxis = room.walkableDowns[1]
		for _, wd in room.walkableDowns do
			if wd == "NegY" then
				spawnDown = "NegY"
				break
			end
		end
		local role: PlayerRole = "Runner"

		if mode == "CrownAndCoin" and idx == 1 and #playerEntries >= 2 then
			role = "Crowned"
		elseif (mode == "EscherHunt" or mode == "RelativityInfection") and idx <= seekerCount then
			role = "Seeker"
		end

		players[entry.id] = {
			playerId = entry.id,
			displayName = entry.name,
			role = role,
			downAxis = spawnDown,
			roomId = room.id,
			position = {
				x = room.originCell.x * world.cellSize,
				y = room.originCell.y * world.cellSize,
				z = room.originCell.z * world.cellSize,
			},
			unbankedCoins = 0,
			bankedCoins = 0,
			tagsMade = 0,
			rescuesMade = 0,
			heartsRemaining = if mode == "SoloHeist" then 3 else 1,
			cagedInId = nil,
			tagImmunityUntil = 0,
			echoPulseReadyAt = 0,
		}
		table.insert(order, entry.id)
	end

	return {
		config = config,
		world = world,
		elapsed = 0,
		started = true,
		ended = false,
		winnerSummary = nil,
		teamBankedCoins = 0,
		exitsUnlocked = false,
		players = players,
		playerOrder = order,
		pings = {},
		curtains = {},
	}
end

local function emitPing(
	match: MatchInstance,
	kind: PingKind,
	worldPos: Vec3,
	roomId: number,
	downAxis: UnitAxis,
	sourcePlayerId: string?
)
	table.insert(match.pings, {
		kind = kind,
		worldPos = worldPos,
		roomId = roomId,
		downAxis = downAxis,
		sourcePlayerId = sourcePlayerId,
		createdAt = match.elapsed,
	})
end

local function checkQuotaUnlock(match: MatchInstance)
	if not match.exitsUnlocked and match.teamBankedCoins >= match.config.quotaTarget then
		match.exitsUnlocked = true
		for _, exitPrism in match.world.exits do
			exitPrism.open = true
		end
	end
end

function MatchRules.collectCoin(
	match: MatchInstance,
	playerId: string,
	coinId: number
): (boolean, number)
	if match.ended then
		return false, 0
	end
	local ps = match.players[playerId]
	local coin = match.world.coins[coinId]
	if not ps or not coin or coin.collected then
		return false, 0
	end
	if not MatchRules.canRoleCollectCoins(ps.role) then
		return false, 0
	end

	coin.collected = true
	ps.unbankedCoins += coin.value

	if coin.kind == "Keystone" then
		emitPing(match, "KeystonePing", coin.worldPos, coin.roomId, coin.downAxis, playerId)
	end
	return true, coin.value
end

function MatchRules.bankAtShrine(
	match: MatchInstance,
	playerId: string,
	shrineId: number
): (boolean, number)
	if match.ended then
		return false, 0
	end
	local ps = match.players[playerId]
	local shrine = match.world.shrines[shrineId]
	if not ps or not shrine or ps.unbankedCoins <= 0 then
		return false, 0
	end
	if not MatchRules.canRoleCollectCoins(ps.role) then
		return false, 0
	end

	local combo = MatchRules.computeComboMultiplier(ps.unbankedCoins)
	local survival = MatchRules.computeInfectionSurvivalMultiplier(match)
	local bankedGain = math.floor(ps.unbankedCoins * combo * survival + 0.5)

	ps.unbankedCoins = 0
	ps.bankedCoins += bankedGain
	match.teamBankedCoins += bankedGain

	emitPing(match, "ShrineBankPing", shrine.worldPos, shrine.roomId, shrine.downAxis, playerId)
	checkQuotaUnlock(match)

	if match.config.mode == "CrownAndCoin" and ps.bankedCoins >= match.config.crownWinTarget then
		match.ended = true
		match.winnerSummary =
			`{ps.displayName} won Crown & Coin with {ps.bankedCoins} banked coins!`
	end

	return true, bankedGain
end

function MatchRules.stepVaultPlate(
	match: MatchInstance,
	playerId: string,
	vaultId: number,
	plateIndex: number
): (boolean, boolean)
	if match.ended then
		return false, false
	end
	local ps = match.players[playerId]
	local vault = match.world.vaults[vaultId]
	if not ps or not vault or vault.unlocked then
		return false, false
	end
	if not MatchRules.canRoleCollectCoins(ps.role) then
		return false, false
	end

	local plate = vault.plates[plateIndex]
	if not plate or ps.downAxis ~= plate.downAxis then
		return false, false
	end

	plate.activatedAt = match.elapsed
	plate.activatedBy = playerId

	local window = if match.config.mode == "SoloHeist" or #match.playerOrder <= 1
		then match.config.soloVaultWindow
		else match.config.groupVaultWindow

	local allActive = true
	for _, p in vault.plates do
		if p.activatedAt == nil or (match.elapsed - p.activatedAt) > window then
			allActive = false
			break
		end
	end

	if allActive then
		vault.unlocked = true
		ps.unbankedCoins += vault.rewardValue
		emitPing(match, "VaultUnlockPing", vault.worldPos, vault.roomId, ps.downAxis, playerId)
		return true, true
	end

	return true, false
end

function MatchRules.getCanonicalAbilityForPlayer(mode: GameMode, role: PlayerRole): string?
	if role == "Caged" or role == "Escaped" then
		return nil
	end
	if mode == "SoloHeist" then
		return if role == "Runner" then "DecoyChime" else nil
	elseif mode == "EscherHunt" or mode == "RelativityInfection" then
		if role == "Runner" then
			return "PolaritySnare"
		elseif role == "Seeker" then
			return "EchoPulse"
		end
		return nil
	elseif mode == "CrownAndCoin" then
		return if role == "Crowned" then "CrownSense" else nil
	end
	return nil
end

function MatchRules.useEchoPulse(match: MatchInstance, seekerId: string): (boolean, Vec3?)
	if match.ended then
		return false, nil
	end
	local seeker = match.players[seekerId]
	if not seeker or (seeker.role ~= "Seeker" and seeker.role ~= "Crowned") then
		return false, nil
	end
	if match.elapsed < seeker.echoPulseReadyAt then
		return false, nil
	end

	local bestTarget: PlayerMatchState? = nil
	local bestScore = -math.huge

	for _, pid in match.playerOrder do
		if pid ~= seekerId then
			local candidate = match.players[pid]
			if candidate and candidate.role == "Runner" then
				local dist = GravityMath.distance(seeker.position, candidate.position)
				-- CrownSense prioritizes richest unbanked Runner; EchoPulse prioritizes closest Runner
				local score = if match.config.mode == "CrownAndCoin"
					then (candidate.unbankedCoins * 25.0 - dist * 0.1)
					else (-dist + candidate.unbankedCoins * 1.5)
				if score > bestScore then
					bestScore = score
					bestTarget = candidate
				end
			end
		end
	end

	local cooldown = if match.config.mode == "CrownAndCoin" then 6.0 else 8.0
	seeker.echoPulseReadyAt = match.elapsed + cooldown

	if bestTarget ~= nil then
		emitPing(
			match,
			"EchoPulse",
			bestTarget.position,
			bestTarget.roomId,
			bestTarget.downAxis,
			seekerId
		)
		return true, bestTarget.position
	end

	-- Even if no runner found (e.g. testing solo), emit local pulse at seeker
	emitPing(match, "EchoPulse", seeker.position, seeker.roomId, seeker.downAxis, seekerId)
	return true, seeker.position
end

-- Runner Gadget 1: Spend 3 unbanked coins to toss a Decoy Chime onto an aimed or orthogonal plane
function MatchRules.useDecoyChime(
	match: MatchInstance,
	playerId: string,
	targetPos: Vec3,
	targetRoomId: number,
	targetDown: UnitAxis
): boolean
	local ps = match.players[playerId]
	if not ps or ps.role ~= "Runner" or ps.unbankedCoins < match.config.gadgetCost then
		return false
	end
	ps.unbankedCoins -= match.config.gadgetCost
	emitPing(match, "DecoyChime", targetPos, targetRoomId, targetDown, playerId)
	return true
end

-- Runner Gadget 2: Spend 3 unbanked coins to hang a Polarity Curtain doorway trap that flips the next entrant 90 deg
function MatchRules.deployPolarityCurtain(
	match: MatchInstance,
	playerId: string,
	doorPos: Vec3,
	roomId: number
): PolarityCurtain?
	local ps = match.players[playerId]
	if not ps or ps.role ~= "Runner" or ps.unbankedCoins < match.config.gadgetCost then
		return nil
	end
	ps.unbankedCoins -= match.config.gadgetCost
	local orthos = GravityMath.getOrthogonalAxes(ps.downAxis)
	local curtain: PolarityCurtain = {
		id = #match.curtains + 1,
		worldPos = doorPos,
		roomId = roomId,
		forcedDown = orthos[1],
		ownerId = playerId,
		consumed = false,
	}
	table.insert(match.curtains, curtain)
	return curtain
end

function MatchRules.tryTriggerPolarityCurtain(
	match: MatchInstance,
	entrantId: string,
	entrantPos: Vec3
): UnitAxis?
	local ps = match.players[entrantId]
	for _, curtain in match.curtains do
		if not curtain.consumed and curtain.ownerId ~= entrantId then
			if GravityMath.distance(entrantPos, curtain.worldPos) <= 6.0 then
				curtain.consumed = true
				if ps then
					ps.downAxis = curtain.forcedDown
				end
				emitPing(
					match,
					"PolarityFlip",
					curtain.worldPos,
					curtain.roomId,
					curtain.forcedDown,
					entrantId
				)
				return curtain.forcedDown
			end
		end
	end
	return nil
end

-- Group Tag & Rescue Resolution + Crown Passing
function MatchRules.canSeekersAct(match: MatchInstance): boolean
	return not match.ended and match.elapsed >= match.config.headStartDuration
end

function MatchRules.attemptTag(
	match: MatchInstance,
	taggerId: string,
	targetId: string,
	hasLineOfSight: boolean
): (boolean, string)
	if not MatchRules.canSeekersAct(match) or not hasLineOfSight then
		return false, "InactiveOrBlocked"
	end
	local tagger = match.players[taggerId]
	local target = match.players[targetId]
	if not tagger or not target or taggerId == targetId then
		return false, "InvalidPlayers"
	end
	if match.elapsed < target.tagImmunityUntil then
		return false, "Immune"
	end
	local dist = GravityMath.distance(tagger.position, target.position)
	if dist > match.config.tagRadius then
		return false, "OutOfRange"
	end

	local mode = match.config.mode
	if mode == "CrownAndCoin" then
		if tagger.role ~= "Crowned" or target.role ~= "Runner" then
			return false, "InvalidRoles"
		end
		-- Pass the Seeker Crown and steal 50% of target's unbanked coins!
		local stolen = math.floor(target.unbankedCoins * 0.5)
		target.unbankedCoins -= stolen
		tagger.unbankedCoins += stolen
		tagger.role = "Runner"
		tagger.tagImmunityUntil = match.elapsed + 2.5

		target.role = "Crowned"
		target.tagImmunityUntil = match.elapsed + 2.5
		tagger.tagsMade += 1
		emitPing(match, "TagEvent", target.position, target.roomId, target.downAxis, taggerId)
		return true, "CrownPassed"
	elseif mode == "RelativityInfection" then
		if tagger.role ~= "Seeker" or target.role ~= "Runner" then
			return false, "InvalidRoles"
		end
		target.unbankedCoins = 0
		target.role = "Seeker"
		-- Respawn converted Seeker on an orthogonal gravity axis!
		local orthos = GravityMath.getOrthogonalAxes(target.downAxis)
		target.downAxis = orthos[1]
		tagger.tagsMade += 1
		emitPing(match, "TagEvent", target.position, target.roomId, target.downAxis, taggerId)

		-- Check if any Runners remain
		local remainingRunners = 0
		for _, pid in match.playerOrder do
			local p = match.players[pid]
			if p and p.role == "Runner" then
				remainingRunners += 1
			end
		end
		if remainingRunners == 0 then
			match.ended = true
			match.winnerSummary = "All Runners converted! Seekers claim the Escher Labyrinth!"
		end
		return true, "Infected"
	elseif mode == "EscherHunt" then
		if tagger.role ~= "Seeker" or target.role ~= "Runner" then
			return false, "InvalidRoles"
		end
		target.unbankedCoins = math.floor(target.unbankedCoins * 0.5)
		target.role = "Caged"
		tagger.tagsMade += 1

		local cage =
			match.world.cages[((tagger.tagsMade - 1) % math.max(1, #match.world.cages)) + 1]
		if cage then
			target.cagedInId = cage.id
			target.roomId = cage.roomId
			target.downAxis = cage.cageDown
			target.position = cage.cagePos
			table.insert(cage.occupantIds, target.playerId)
		end
		emitPing(match, "TagEvent", target.position, target.roomId, target.downAxis, taggerId)

		-- Check if all Runners are simultaneously caged
		local freeRunners = 0
		for _, pid in match.playerOrder do
			local p = match.players[pid]
			if p and (p.role == "Runner" or p.role == "Escaped") then
				freeRunners += 1
			end
		end
		if freeRunners == 0 then
			match.ended = true
			match.winnerSummary = "Seekers caged every Runner!"
		end
		return true, "Caged"
	end

	return false, "UnsupportedMode"
end

function MatchRules.rescuePrismCage(
	match: MatchInstance,
	rescuerId: string,
	cageId: number
): (boolean, number)
	if match.ended then
		return false, 0
	end
	local rescuer = match.players[rescuerId]
	local cage = match.world.cages[cageId]
	if not rescuer or not cage or rescuer.role ~= "Runner" then
		return false, 0
	end
	-- Rescuer must stand on the orthogonal release plate's gravity plane!
	if rescuer.downAxis ~= cage.releasePlateDown then
		return false, 0
	end
	if #cage.occupantIds == 0 then
		return false, 0
	end

	local freedCount = 0
	for _, occId in cage.occupantIds do
		local captive = match.players[occId]
		if captive and captive.role == "Caged" then
			captive.role = "Runner"
			captive.cagedInId = nil
			captive.downAxis = cage.releasePlateDown
			captive.position = cage.releasePlatePos
			captive.tagImmunityUntil = match.elapsed + 3.0
			freedCount += 1
		end
	end
	table.clear(cage.occupantIds)

	if freedCount > 0 then
		rescuer.rescuesMade += freedCount
		emitPing(
			match,
			"CageRescue",
			cage.releasePlatePos,
			cage.roomId,
			cage.releasePlateDown,
			rescuerId
		)
		return true, freedCount
	end
	return false, 0
end

-- Solo Mode Warden Tag penalty: shatters unbanked coins, costs 1 Chronometer Heart, blinks to orthogonal node
function MatchRules.applyWardenTagToSoloPlayer(
	match: MatchInstance,
	playerId: string
): (boolean, UnitAxis)
	local ps = match.players[playerId]
	if not ps or match.ended or match.elapsed < ps.tagImmunityUntil then
		return false, if ps then ps.downAxis else "NegY"
	end

	ps.unbankedCoins = 0
	ps.heartsRemaining -= 1
	ps.tagImmunityUntil = match.elapsed + 3.0

	local distantRoom = match.world.rooms[#match.world.rooms]
	if distantRoom.id == ps.roomId and #match.world.rooms > 1 then
		distantRoom = match.world.rooms[1]
	end
	local newDown = distantRoom.walkableDowns[1]
	for _, d in distantRoom.walkableDowns do
		if d ~= ps.downAxis then
			newDown = d
			break
		end
	end
	ps.roomId = distantRoom.id
	ps.downAxis = newDown

	if ps.heartsRemaining <= 0 then
		match.ended = true
		match.winnerSummary = "The Pendulum Wardens shattered your Chronometer!"
	end
	return true, newDown
end

function MatchRules.tryExtractAtPrism(
	match: MatchInstance,
	playerId: string,
	exitId: number
): boolean
	if match.ended or not match.exitsUnlocked then
		return false
	end
	local ps = match.players[playerId]
	local exitPrism = match.world.exits[exitId]
	if not ps or not exitPrism or not exitPrism.open or ps.role ~= "Runner" then
		return false
	end
	if ps.downAxis ~= exitPrism.downAxis then
		return false
	end

	-- Auto-bank any carried coins upon extraction!
	if ps.unbankedCoins > 0 then
		local gain =
			math.floor(ps.unbankedCoins * MatchRules.computeComboMultiplier(ps.unbankedCoins) + 0.5)
		ps.bankedCoins += gain
		match.teamBankedCoins += gain
		ps.unbankedCoins = 0
	end

	ps.role = "Escaped"
	if match.config.mode == "SoloHeist" then
		match.ended = true
		match.winnerSummary = `Escaped the Clockwork Labyrinth with {ps.bankedCoins} coins!`
	else
		local activeRunners = 0
		for _, pid in match.playerOrder do
			local p = match.players[pid]
			if p and p.role == "Runner" then
				activeRunners += 1
			end
		end
		if activeRunners == 0 then
			match.ended = true
			match.winnerSummary =
				`Runners escaped through the Exit Prisms ({match.teamBankedCoins} coins banked)!`
		end
	end
	return true
end

function MatchRules.stepTimer(match: MatchInstance, dt: number)
	if match.ended or not match.started then
		return
	end
	match.elapsed += dt
	if match.elapsed >= match.config.roundDuration then
		match.ended = true
		local mode = match.config.mode
		if mode == "SoloHeist" then
			match.winnerSummary = "Time expired before reaching an open Exit Prism!"
		elseif mode == "CrownAndCoin" then
			local bestName = "Nobody"
			local bestCoins = -1
			for _, pid in match.playerOrder do
				local p = match.players[pid]
				if p and p.bankedCoins > bestCoins then
					bestCoins = p.bankedCoins
					bestName = p.displayName
				end
			end
			match.winnerSummary = `{bestName} won Crown & Coin ({bestCoins} banked coins)!`
		else
			match.winnerSummary =
				`Runners survived the labyrinth ({match.teamBankedCoins} coins banked)!`
		end
	end
end

return MatchRules
