--!strict

local GyroidConfig = require("./GyroidConfig")
local GyroidField = require("./GyroidField")
local MomentumRules = require("./MomentumRules")
local SurfaceController = require("./SurfaceController")
local TrackGenerator = require("./TrackGenerator")
local Types = require("./Types")
local Vec3 = require("./Vec3")

type Vec3 = Types.Vec3
type MutatorId = Types.MutatorId
type FieldParams = Types.FieldParams
type Role = Types.Role
type ParticipantState = Types.ParticipantState
type MatchPhase = Types.MatchPhase
type TagEventInfo = Types.TagEventInfo
type GeneratedTrack = TrackGenerator.GeneratedTrack

export type LeaderboardRow = {
	id: string,
	displayName: string,
	isBot: boolean,
	role: Role,
	score: number,
	multiplier: number,
	jackpot: number,
}

export type StepResult = {
	roundStarted: boolean,
	intermissionStarted: boolean,
	winnerName: string?,
	winnerScore: number?,
	tagEvents: { TagEventInfo },
	collectedCoinIds: { number },
	respawnedCoinIds: { number },
	breathingReprojected: boolean,
}

export type GameSession = {
	phase: MatchPhase,
	roundNumber: number,
	phaseTimer: number,
	elapsedRoundTime: number,
	mutatorIndex: number,
	mutatorId: MutatorId,
	trackSeed: number,
	fieldParams: FieldParams,
	track: GeneratedTrack,
	participants: { [string]: ParticipantState },
	participantOrder: { string },
	lastBreathingReprojectTime: number,
}

local BOT_NAMES = {
	"Helix-01",
	"Saddle-02",
	"Torus-03",
	"Vortex-04",
	"Geodesic-05",
	"Manifold-06",
	"Ribbon-07",
	"Gauss-08",
}

local TagGameState = {}

local function countHumans(session: GameSession): number
	local n = 0
	for _, id in session.participantOrder do
		local p = session.participants[id]
		if p ~= nil and not p.isBot then
			n += 1
		end
	end
	return n
end

local function spawnPositionForIndex(session: GameSession, idx: number): Vec3
	local spawns = session.track.spawns
	if #spawns == 0 then
		return Vec3.new(25 * idx, 10, -20 * idx)
	end
	return spawns[((idx - 1) % #spawns) + 1]
end

local function makeParticipant(
	id: string,
	displayName: string,
	isBot: boolean,
	spawnPos: Vec3,
	params: FieldParams,
	botSeed: number
): ParticipantState
	local forwardHint =
		Vec3.new(math.sin(botSeed * 1.7), math.cos(botSeed * 2.3), math.sin(botSeed * 0.9 + 0.5))
	return {
		id = id,
		displayName = displayName,
		isBot = isBot,
		role = "Runner",
		score = 0,
		streakCount = 0,
		multiplier = 1.0,
		streakTimer = 0,
		jackpot = 0,
		tagImmunityTimer = 0,
		boostPadCooldown = 0,
		motion = SurfaceController.createInitialState(spawnPos, params, forwardHint),
		botSeed = botSeed,
		botJumpCooldown = 1.5,
	}
end

function TagGameState.desiredChaserCount(totalParticipants: number): number
	if totalParticipants <= 1 then
		return 0
	elseif totalParticipants <= 5 then
		return 1
	else
		return 2
	end
end

function TagGameState.ensureValidRoles(session: GameSession)
	local total = #session.participantOrder
	local wantedChasers = TagGameState.desiredChaserCount(total)
	local currentChasers = 0

	for _, id in session.participantOrder do
		local p = session.participants[id]
		if p ~= nil and p.role == "Chaser" then
			currentChasers += 1
		end
	end

	if currentChasers < wantedChasers then
		-- Deterministically pick participants spaced through the roster
		for i = total, 1, -1 do
			if currentChasers >= wantedChasers then
				break
			end
			local offsetIdx = ((i + session.roundNumber) % total) + 1
			local p = session.participants[session.participantOrder[offsetIdx]]
			if p ~= nil and p.role ~= "Chaser" then
				p.role = "Chaser"
				currentChasers += 1
			end
		end
	elseif currentChasers > wantedChasers then
		for _, id in session.participantOrder do
			if currentChasers <= wantedChasers then
				break
			end
			local p = session.participants[id]
			if p ~= nil and p.role == "Chaser" then
				p.role = "Runner"
				currentChasers -= 1
			end
		end
	end
end

function TagGameState.syncBots(session: GameSession, targetTotal: number?)
	local desiredTotal = targetTotal or GyroidConfig.TargetParticipantCount
	local currentTotal = #session.participantOrder

	if currentTotal < desiredTotal then
		local botCounter = 1
		while #session.participantOrder < desiredTotal do
			local botId = `bot_{botCounter}`
			if session.participants[botId] == nil then
				local spawnPos = spawnPositionForIndex(session, #session.participantOrder + 1)
				local name = BOT_NAMES[((botCounter - 1) % #BOT_NAMES) + 1]
				local bot = makeParticipant(
					botId,
					name,
					true,
					spawnPos,
					session.fieldParams,
					botCounter * 97 + session.roundNumber * 31
				)
				session.participants[botId] = bot
				table.insert(session.participantOrder, botId)
			end
			botCounter += 1
		end
	elseif currentTotal > desiredTotal and countHumans(session) < currentTotal then
		-- Remove excess bots when human players join
		for i = #session.participantOrder, 1, -1 do
			if #session.participantOrder <= desiredTotal then
				break
			end
			local id = session.participantOrder[i]
			local p = session.participants[id]
			if p ~= nil and p.isBot then
				session.participants[id] = nil
				table.remove(session.participantOrder, i)
			end
		end
	end

	TagGameState.ensureValidRoles(session)
end

function TagGameState.newSession(
	initialMutator: MutatorId?,
	initialSeed: number?,
	targetTotal: number?
): GameSession
	local mutId: MutatorId = initialMutator or "Standard"
	local mutIdx = 1
	for i, candidate in GyroidConfig.MutatorOrder do
		if candidate == mutId then
			mutIdx = i
			break
		end
	end

	local seed = initialSeed or 20261227
	local params = GyroidConfig.fieldParamsForMutator(mutId, 0)
	local track = TrackGenerator.generateTrack(params, seed)

	local session: GameSession = {
		phase = "Active",
		roundNumber = 1,
		phaseTimer = GyroidConfig.RoundDurationSeconds,
		elapsedRoundTime = 0,
		mutatorIndex = mutIdx,
		mutatorId = mutId,
		trackSeed = seed,
		fieldParams = params,
		track = track,
		participants = {},
		participantOrder = {},
		lastBreathingReprojectTime = 0,
	}

	TagGameState.syncBots(session, targetTotal)
	return session
end

function TagGameState.addHuman(
	session: GameSession,
	playerId: string,
	displayName: string,
	targetTotal: number?
): ParticipantState
	local existing = session.participants[playerId]
	if existing ~= nil then
		return existing
	end

	local spawnPos = spawnPositionForIndex(session, #session.participantOrder + 1)
	local human = makeParticipant(
		playerId,
		displayName,
		false,
		spawnPos,
		session.fieldParams,
		#session.participantOrder * 53 + 17
	)
	session.participants[playerId] = human
	-- Insert human at the front of the roster so excess bots trim from the tail
	table.insert(session.participantOrder, 1, playerId)

	TagGameState.syncBots(session, targetTotal)
	return human
end

function TagGameState.removeHuman(session: GameSession, playerId: string, targetTotal: number?)
	if session.participants[playerId] == nil then
		return
	end
	session.participants[playerId] = nil
	for i, id in session.participantOrder do
		if id == playerId then
			table.remove(session.participantOrder, i)
			break
		end
	end
	TagGameState.syncBots(session, targetTotal)
end

function TagGameState.startRound(
	session: GameSession,
	nextMutatorId: MutatorId?,
	customSeed: number?
)
	local mutId = nextMutatorId
	if mutId == nil then
		session.mutatorIndex = (session.mutatorIndex % #GyroidConfig.MutatorOrder) + 1
		mutId = GyroidConfig.MutatorOrder[session.mutatorIndex]
	else
		for i, candidate in GyroidConfig.MutatorOrder do
			if candidate == mutId then
				session.mutatorIndex = i
				break
			end
		end
	end

	local chosenMutator = mutId :: MutatorId
	session.roundNumber += 1
	session.phase = "Active"
	session.phaseTimer = GyroidConfig.RoundDurationSeconds
	session.elapsedRoundTime = 0
	session.lastBreathingReprojectTime = 0
	session.mutatorId = chosenMutator
	session.trackSeed = customSeed or (session.trackSeed + 7919)
	session.fieldParams = GyroidConfig.fieldParamsForMutator(chosenMutator, 0)
	session.track = TrackGenerator.generateTrack(session.fieldParams, session.trackSeed)

	for idx, id in session.participantOrder do
		local p = session.participants[id]
		if p ~= nil then
			local spawnPos = spawnPositionForIndex(session, idx)
			local hint = Vec3.new(math.sin(idx * 2.1), math.cos(idx * 1.4), math.sin(idx * 0.8 + 1))
			p.role = "Runner"
			p.score = 0
			p.streakCount = 0
			p.multiplier = 1.0
			p.streakTimer = 0
			p.jackpot = 0
			p.tagImmunityTimer = 1.5
			p.boostPadCooldown = 0
			p.motion = SurfaceController.createInitialState(spawnPos, session.fieldParams, hint)
		end
	end

	TagGameState.ensureValidRoles(session)
end

function TagGameState.getLeaderboard(session: GameSession): { LeaderboardRow }
	local rows: { LeaderboardRow } = {}
	for _, id in session.participantOrder do
		local p = session.participants[id]
		if p ~= nil then
			table.insert(rows, {
				id = p.id,
				displayName = p.displayName,
				isBot = p.isBot,
				role = p.role,
				score = p.score,
				multiplier = p.multiplier,
				jackpot = p.jackpot,
			})
		end
	end
	table.sort(rows, function(a: LeaderboardRow, b: LeaderboardRow): boolean
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.id < b.id
	end)
	return rows
end

-- Validates and applies client-predicted motion for a human participant
function TagGameState.applyValidatedClientMotion(
	session: GameSession,
	playerId: string,
	rawPos: Vec3,
	rawVel: Vec3,
	rawUp: Vec3,
	rawForward: Vec3,
	grounded: boolean
)
	local p = session.participants[playerId]
	if p == nil or p.isBot then
		return
	end
	if
		not (
			Vec3.isFinite(rawPos)
			and Vec3.isFinite(rawVel)
			and Vec3.isFinite(rawUp)
			and Vec3.isFinite(rawForward)
		)
	then
		return
	end

	local params = session.fieldParams
	local wrappedPos = GyroidField.wrapPoint(rawPos, params.torusSize)
	local maxAllowedSpeed = GyroidConfig.BoostPadSpeed * params.speedScale * 1.45
	local clampedVel = Vec3.clampMag(rawVel, maxAllowedSpeed)

	-- Prevent clients from clipping deep inside solid gyroid matter (f < 0)
	local fieldVal = GyroidField.evaluate(wrappedPos, params)
	local validUp = Vec3.safeUnit(rawUp, p.motion.frame.up)
	if grounded or fieldVal < -0.22 then
		local snappedPos, snappedUp = GyroidField.projectToSurface(wrappedPos, params, validUp, 3)
		wrappedPos = snappedPos
		validUp = snappedUp
		grounded = true
	end

	local validForward =
		Vec3.safeUnit(Vec3.projectOnPlane(rawForward, validUp), p.motion.frame.forward)
	local validRight = Vec3.safeUnit(Vec3.cross(validForward, validUp), p.motion.frame.right)

	p.motion.pos = wrappedPos
	p.motion.vel = clampedVel
	p.motion.grounded = grounded
	p.motion.frame = {
		up = validUp,
		forward = validForward,
		right = validRight,
	}
end

-- Geodesic AI steering for Chaser and Runner bots
function TagGameState.computeBotInput(
	session: GameSession,
	bot: ParticipantState,
	dt: number
): Types.ControllerInput
	local torusSize = session.fieldParams.torusSize
	local botPos = bot.motion.pos
	local frame = bot.motion.frame

	if bot.botJumpCooldown > 0 then
		bot.botJumpCooldown = math.max(0, bot.botJumpCooldown - dt)
	end

	local wishWorld = frame.forward
	local shouldJump = false

	if bot.role == "Chaser" then
		-- Hunt nearest non-immune Runner (with slight priority for high-jackpot streak leaders)
		local bestScore = math.huge
		local bestDelta: Vec3? = nil
		local bestDist = math.huge

		for _, id in session.participantOrder do
			if id ~= bot.id then
				local other = session.participants[id]
				if other ~= nil and other.role == "Runner" and other.tagImmunityTimer <= 0.15 then
					local leadTarget = Vec3.addScaled(other.motion.pos, other.motion.vel, 0.28)
					local delta = GyroidField.torusDelta(botPos, leadTarget, torusSize)
					local dist = Vec3.mag(delta)
					local weighted = dist - math.min(28, other.jackpot * 0.18)
					if weighted < bestScore then
						bestScore = weighted
						bestDelta = delta
						bestDist = dist
					end
				end
			end
		end

		if bestDelta ~= nil then
			local delta = bestDelta :: Vec3
			wishWorld = delta
			-- Attempt cross-tunnel aerial shortcut if target sits overhead across an air cavity!
			if
				bot.motion.grounded
				and bot.botJumpCooldown <= 0
				and bestDist > 16
				and bestDist < 68
			then
				local dirUnit = Vec3.safeUnit(delta, frame.forward)
				if Vec3.dot(dirUnit, frame.up) > 0.44 then
					shouldJump = true
					bot.botJumpCooldown = 2.4
				end
			end
		end
	else
		-- Runner bot: follow nearest active coin ribbon / boost pad while evading nearby Chasers
		local attract = Vec3.scale(frame.forward, 0.6)

		local bestCoinDistSq = 95 * 95
		local bestCoinDelta: Vec3? = nil
		for _, coin in session.track.coins do
			if coin.active then
				local delta = GyroidField.torusDelta(botPos, coin.pos, torusSize)
				local dSq = Vec3.magSq(delta)
				if dSq < bestCoinDistSq and Vec3.dot(delta, frame.forward) > -18 then
					bestCoinDistSq = dSq
					bestCoinDelta = delta
				end
			end
		end
		if bestCoinDelta ~= nil then
			attract = Vec3.add(
				attract,
				Vec3.scale(Vec3.safeUnit(bestCoinDelta :: Vec3, frame.forward), 1.35)
			)
		end

		-- Evasion vector from nearby Chasers
		local evade = Vec3.zero
		local closestChaserDist = math.huge
		for _, id in session.participantOrder do
			if id ~= bot.id then
				local other = session.participants[id]
				if other ~= nil and other.role == "Chaser" then
					local deltaToChaser =
						GyroidField.torusDelta(botPos, other.motion.pos, torusSize)
					local dist = Vec3.mag(deltaToChaser)
					if dist < closestChaserDist then
						closestChaserDist = dist
					end
					if dist < 68 and dist > 1e-3 then
						local weight = (68 - dist) / 68
						evade = Vec3.addScaled(
							evade,
							Vec3.scale(deltaToChaser, -1 / dist),
							weight * 2.2
						)
					end
				end
			end
		end

		wishWorld = Vec3.add(attract, evade)
		if bot.motion.grounded and bot.botJumpCooldown <= 0 and closestChaserDist < 22 then
			shouldJump = true
			bot.botJumpCooldown = 2.8
		end
	end

	local tangentWish = Vec3.projectOnPlane(wishWorld, frame.up)
	if Vec3.magSq(tangentWish) < 1e-5 then
		tangentWish = frame.forward
	else
		tangentWish = Vec3.safeUnit(tangentWish, frame.forward)
	end

	local fwdDot = Vec3.dot(tangentWish, frame.forward)
	local rightDot = Vec3.dot(tangentWish, frame.right)
	local yawTurn = math.clamp(rightDot * 2.8 * dt, -3.2 * dt, 3.2 * dt)

	return {
		moveForward = math.clamp(fwdDot + 0.45, 0.25, 1.0),
		moveRight = math.clamp(rightDot * 0.65, -0.8, 0.8),
		jumpPressed = shouldJump,
		yawDelta = yawTurn,
		dt = dt,
	}
end

-- Authoritative tag proximity + solid-wall line-of-sight resolution
function TagGameState.resolveTags(session: GameSession): { TagEventInfo }
	local events: { TagEventInfo } = {}
	local params = session.fieldParams
	local tagRadiusSq = GyroidConfig.TagRadius * GyroidConfig.TagRadius

	for _, chaserId in session.participantOrder do
		local chaser = session.participants[chaserId]
		if chaser ~= nil and chaser.role == "Chaser" and chaser.tagImmunityTimer <= 0 then
			local chaserCenter =
				Vec3.addScaled(chaser.motion.pos, chaser.motion.frame.up, GyroidConfig.HipHeight)

			for _, runnerId in session.participantOrder do
				if runnerId ~= chaserId then
					local runner = session.participants[runnerId]
					if
						runner ~= nil
						and runner.role == "Runner"
						and runner.tagImmunityTimer <= 0
					then
						local runnerCenter = Vec3.addScaled(
							runner.motion.pos,
							runner.motion.frame.up,
							GyroidConfig.HipHeight
						)
						local distSq = GyroidField.torusDistanceSq(
							chaserCenter,
							runnerCenter,
							params.torusSize
						)
						if distSq <= tagRadiusSq then
							local hasLos = GyroidField.hasFieldLineOfSight(
								chaser.motion.pos,
								chaser.motion.frame.up,
								runner.motion.pos,
								runner.motion.frame.up,
								params,
								GyroidConfig.HipHeight
							)
							if hasLos then
								local stolen =
									math.floor(runner.jackpot * GyroidConfig.TagStealFraction + 0.5)
								chaser.score += GyroidConfig.TagBonusFlat + stolen
								chaser.jackpot += math.floor(stolen * 0.5)

								runner.jackpot = 0
								runner.streakCount = 0
								runner.streakTimer = 0
								MomentumRules.syncMotionBonuses(runner)

								-- Transfer "It" role + grant escape surge & tag-back immunity
								chaser.role = "Runner"
								runner.role = "Chaser"
								chaser.tagImmunityTimer = GyroidConfig.TagImmunitySeconds
								runner.tagImmunityTimer = GyroidConfig.TagImmunitySeconds

								local escapeDelta = GyroidField.torusDelta(
									runner.motion.pos,
									chaser.motion.pos,
									params.torusSize
								)
								SurfaceController.applyBoost(
									chaser.motion,
									escapeDelta,
									GyroidConfig.EscapeBurstSpeed,
									GyroidConfig.EscapeBurstDuration
								)

								table.insert(events, {
									chaserId = chaser.id,
									chaserName = chaser.displayName,
									victimId = runner.id,
									victimName = runner.displayName,
									stolenJackpot = stolen,
								})
								break
							end
						end
					end
				end
			end
		end
	end

	return events
end

function TagGameState.step(session: GameSession, dt: number): StepResult
	local result: StepResult = {
		roundStarted = false,
		intermissionStarted = false,
		winnerName = nil,
		winnerScore = nil,
		tagEvents = {},
		collectedCoinIds = {},
		respawnedCoinIds = {},
		breathingReprojected = false,
	}

	if dt <= 0 then
		return result
	end

	session.phaseTimer -= dt

	if session.phase == "Intermission" then
		if session.phaseTimer <= 0 then
			TagGameState.startRound(session, nil, nil)
			result.roundStarted = true
		end
		return result
	end

	-- Active match step
	session.elapsedRoundTime += dt
	session.fieldParams =
		GyroidConfig.fieldParamsForMutator(session.mutatorId, session.elapsedRoundTime)

	-- If running a time-varying Breathing Manifold mutator, keep track elements & grounded bots projected onto f=0
	local mutSpec = GyroidConfig.Mutators[session.mutatorId]
	if mutSpec ~= nil and mutSpec.breathingAmplitude ~= 0 then
		if session.elapsedRoundTime - session.lastBreathingReprojectTime >= 0.25 then
			session.lastBreathingReprojectTime = session.elapsedRoundTime
			TrackGenerator.reprojectTrack(session.track, session.fieldParams)
			result.breathingReprojected = true
		end
	end

	result.respawnedCoinIds = MomentumRules.stepCoinRespawns(session.track.coins, dt)

	for _, id in session.participantOrder do
		local p = session.participants[id]
		if p ~= nil then
			MomentumRules.stepParticipantTimers(p, dt)

			if p.isBot then
				local botInput = TagGameState.computeBotInput(session, p, dt)
				local roleBonus = if p.role == "Chaser" then GyroidConfig.ChaserSpeedBonus else 0
				SurfaceController.step(p.motion, botInput, session.fieldParams, roleBonus)
			end

			local picked = MomentumRules.collectNearbyCoins(
				p,
				session.track.coins,
				session.fieldParams.torusSize
			)
			for _, coinId in picked do
				table.insert(result.collectedCoinIds, coinId)
			end

			MomentumRules.checkBoostPads(p, session.track.boostPads, session.fieldParams)
		end
	end

	result.tagEvents = TagGameState.resolveTags(session)

	if session.phaseTimer <= 0 then
		session.phase = "Intermission"
		session.phaseTimer = GyroidConfig.IntermissionSeconds
		result.intermissionStarted = true
		local board = TagGameState.getLeaderboard(session)
		if #board > 0 then
			result.winnerName = board[1].displayName
			result.winnerScore = board[1].score
		end
	end

	return result
end

return TagGameState
