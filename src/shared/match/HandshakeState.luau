--!strict

local Types = require("../Types")

type Color = Types.Color
type DifficultyTier = Types.DifficultyTier
type CaptureMode = Types.CaptureMode
type AssistantTier = Types.AssistantTier
type MatchRulesConfig = Types.MatchRulesConfig
type HandshakeSnapshot = Types.HandshakeSnapshot

export type HandshakeSession = {
	rules: MatchRulesConfig,
	whiteReady: boolean,
	blackReady: boolean,
	suggestedDeltaWhite: number,
	suggestedDeltaBlack: number,
}

local HandshakeState = {}

local VALID_DIFFICULTIES: { [DifficultyTier]: boolean } = {
	Casual = true,
	Standard = true,
	Master = true,
}

local VALID_CAPTURE_MODES: { [CaptureMode]: boolean } = {
	ClassicalRepel = true,
	ArchonBlitz = true,
}

local VALID_ASSISTANTS: { [AssistantTier]: boolean } = {
	Off = true,
	Guardian = true,
	Coach = true,
	Strategist = true,
}

function HandshakeState.newDefault(isSoloBot: boolean?): HandshakeSession
	local solo = if isSoloBot == nil then true else isSoloBot
	return {
		rules = {
			difficulty = "Standard",
			captureMode = "ClassicalRepel",
			whiteConfig = {
				handicapTier = 0,
				assistantTier = "Strategist",
			},
			blackConfig = {
				handicapTier = 0,
				assistantTier = "Strategist",
			},
			isSoloBot = solo,
			botSkill = "Standard",
			turnTimeSeconds = 180,
		},
		whiteReady = false,
		blackReady = solo,
		suggestedDeltaWhite = 0,
		suggestedDeltaBlack = 0,
	}
end

local function resetReadyFlags(session: HandshakeSession)
	session.whiteReady = false
	session.blackReady = session.rules.isSoloBot
end

function HandshakeState.setDifficulty(session: HandshakeSession, difficulty: DifficultyTier)
	if VALID_DIFFICULTIES[difficulty] then
		session.rules.difficulty = difficulty
		resetReadyFlags(session)
	end
end

function HandshakeState.setCaptureMode(session: HandshakeSession, mode: CaptureMode)
	if VALID_CAPTURE_MODES[mode] then
		session.rules.captureMode = mode
		resetReadyFlags(session)
	end
end

function HandshakeState.setSoloBot(
	session: HandshakeSession,
	isSoloBot: boolean,
	botSkill: DifficultyTier?
)
	session.rules.isSoloBot = isSoloBot
	if botSkill ~= nil and VALID_DIFFICULTIES[botSkill] then
		session.rules.botSkill = botSkill
	end
	resetReadyFlags(session)
end

function HandshakeState.setHandicapTier(session: HandshakeSession, color: Color, tier: number)
	local clamped = math.clamp(math.round(tier), -3, 3)
	if color == "White" then
		session.rules.whiteConfig.handicapTier = clamped
	else
		session.rules.blackConfig.handicapTier = clamped
	end
	resetReadyFlags(session)
end

function HandshakeState.setAssistantTier(
	session: HandshakeSession,
	color: Color,
	tier: AssistantTier
)
	if not VALID_ASSISTANTS[tier] then
		return
	end
	if color == "White" then
		session.rules.whiteConfig.assistantTier = tier
	else
		session.rules.blackConfig.assistantTier = tier
	end
	resetReadyFlags(session)
end

function HandshakeState.setPlayerReady(session: HandshakeSession, color: Color, ready: boolean)
	if color == "White" then
		session.whiteReady = ready
		if session.rules.isSoloBot then
			session.blackReady = true
		end
	else
		if not session.rules.isSoloBot then
			session.blackReady = ready
		end
	end
end

function HandshakeState.areBothReady(session: HandshakeSession): boolean
	return session.whiteReady and (session.blackReady or session.rules.isSoloBot)
end

function HandshakeState.updateRematchSuggestions(
	session: HandshakeSession,
	whiteObbyWins: number,
	blackObbyWins: number
)
	local total = whiteObbyWins + blackObbyWins
	session.suggestedDeltaWhite = 0
	session.suggestedDeltaBlack = 0
	if total >= 4 then
		local whiteRate = whiteObbyWins / total
		if whiteRate <= 0.25 and session.rules.whiteConfig.handicapTier < 3 then
			session.suggestedDeltaWhite = 1
		elseif whiteRate >= 0.75 and session.rules.blackConfig.handicapTier < 3 then
			session.suggestedDeltaBlack = 1
		end
	end
	resetReadyFlags(session)
end

function HandshakeState.applySuggestedAdjustments(session: HandshakeSession)
	if session.suggestedDeltaWhite ~= 0 then
		HandshakeState.setHandicapTier(
			session,
			"White",
			session.rules.whiteConfig.handicapTier + session.suggestedDeltaWhite
		)
		session.suggestedDeltaWhite = 0
	end
	if session.suggestedDeltaBlack ~= 0 then
		HandshakeState.setHandicapTier(
			session,
			"Black",
			session.rules.blackConfig.handicapTier + session.suggestedDeltaBlack
		)
		session.suggestedDeltaBlack = 0
	end
end

function HandshakeState.snapshot(session: HandshakeSession): HandshakeSnapshot
	return {
		rules = {
			difficulty = session.rules.difficulty,
			captureMode = session.rules.captureMode,
			whiteConfig = {
				handicapTier = session.rules.whiteConfig.handicapTier,
				assistantTier = session.rules.whiteConfig.assistantTier,
			},
			blackConfig = {
				handicapTier = session.rules.blackConfig.handicapTier,
				assistantTier = session.rules.blackConfig.assistantTier,
			},
			isSoloBot = session.rules.isSoloBot,
			botSkill = session.rules.botSkill,
			turnTimeSeconds = session.rules.turnTimeSeconds,
		},
		whiteReady = session.whiteReady,
		blackReady = session.blackReady,
		suggestedDeltaWhite = session.suggestedDeltaWhite,
		suggestedDeltaBlack = session.suggestedDeltaBlack,
	}
end

return HandshakeState
