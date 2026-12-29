--!strict

local Types = require("./Types")

type Color = Types.Color
type PieceType = Types.PieceType
type Piece = Types.Piece
type Move = Types.Move
type GameStatus = Types.GameStatus
type DifficultyTier = Types.DifficultyTier
type CaptureMode = Types.CaptureMode
type AssistantTier = Types.AssistantTier
type EffectiveObbyLoadout = Types.EffectiveObbyLoadout
type HandshakeSnapshot = Types.HandshakeSnapshot
type PendingCapture = Types.PendingCapture
type MatchPhase = Types.MatchPhase
type MatchTelemetry = Types.MatchTelemetry

export type ClientActionPayload = {
	kind: "RequestSync"
		| "UpdateHandshake"
		| "SetReady"
		| "ApplySuggestedHandicap"
		| "SubmitChessMove"
		| "SelectCourse"
		| "RequestResign"
		| "ReturnToLobby"
		| "ClaimSeat",
	difficulty: DifficultyTier?,
	captureMode: CaptureMode?,
	isSoloBot: boolean?,
	botSkill: DifficultyTier?,
	color: Color?,
	handicapTier: number?,
	assistantTier: AssistantTier?,
	ready: boolean?,
	from: number?,
	to: number?,
	promotion: PieceType?,
	courseId: string?,
}

export type PlacedPiece = {
	square: number,
	piece: Piece,
}

export type ServerStateSnapshot = {
	phase: MatchPhase,
	handshake: HandshakeSnapshot,
	fen: string,
	pieces: { PlacedPiece },
	turn: Color,
	legalMoves: { Move },
	inCheckColor: Color?,
	status: GameStatus,
	winner: Color?,
	pendingCapture: PendingCapture?,
	telemetry: MatchTelemetry,
	moveHistory: { string },
	whitePlayerName: string,
	blackPlayerName: string,
	whiteUserId: number?,
	blackUserId: number?,
	draftRemainingSeconds: number?,
}

export type RaceUpdatePayload = {
	kind: "RaceCountdown" | "RaceProgress" | "VoidSaveUsed" | "RaceFinished",
	courseId: string?,
	courseName: string?,
	countdownNumber: number?,
	timeLimitSeconds: number?,
	attackerColor: Color?,
	defenderColor: Color?,
	attackerLoadout: EffectiveObbyLoadout?,
	defenderLoadout: EffectiveObbyLoadout?,
	attackerGateDelay: number?,
	defenderGateDelay: number?,
	attackerProgress: number?,
	defenderProgress: number?,
	remainingSeconds: number?,
	winnerColor: Color?,
	savedColor: Color?,
	remainingSaves: number?,
}

local NetProtocol = {
	REMOTES_FOLDER_NAME = "ObbyChessRemotes",
	CLIENT_ACTION_EVENT = "ClientAction",
	SERVER_STATE_EVENT = "ServerState",
	RACE_UPDATE_EVENT = "RaceUpdate",

	BOARD_CENTER = { x = 0, y = 4.5, z = 0 },
	TILE_SIZE = 5.5,
	ARENA_ORIGIN = { x = 0, y = 260, z = 0 },
	LANE_HALF_SEPARATION = 20,
}

function NetProtocol.squareToWorldPosition(
	square: number,
	yOffset: number?
): (number, number, number)
	local file = ((square - 1) % 8) + 1
	local rank = math.floor((square - 1) / 8) + 1
	local x = NetProtocol.BOARD_CENTER.x + (file - 4.5) * NetProtocol.TILE_SIZE
	-- Rank 1 is at +Z (White side), Rank 8 is at -Z (Black side)
	local z = NetProtocol.BOARD_CENTER.z + (4.5 - rank) * NetProtocol.TILE_SIZE
	local y = NetProtocol.BOARD_CENTER.y + (yOffset or 0)
	return x, y, z
end

return NetProtocol
