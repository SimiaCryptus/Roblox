--!strict

export type Color = "White" | "Black"

export type PieceType = "Pawn" | "Knight" | "Bishop" | "Rook" | "Queen" | "King"

export type Piece = {
	id: number,
	pieceType: PieceType,
	color: Color,
	fatigue: number,
	hasMoved: boolean,
}

export type Move = {
	from: number,
	to: number,
	promotion: PieceType?,
	isCapture: boolean,
	isEnPassant: boolean,
	isCastleKingSide: boolean,
	isCastleQueenSide: boolean,
}

export type CastlingRights = {
	whiteKingSide: boolean,
	whiteQueenSide: boolean,
	blackKingSide: boolean,
	blackQueenSide: boolean,
}

export type RepelBlock = {
	attackerId: number,
	defenderId: number,
	blockedOnPly: number,
}

export type BoardState = {
	squares: { [number]: Piece? },
	turn: Color,
	castling: CastlingRights,
	enPassantTarget: number?,
	halfMoveClock: number,
	fullMoveNumber: number,
	plyCount: number,
	nextPieceId: number,
	positionCounts: { [string]: number },
	repelBlock: RepelBlock?,
}

export type GameStatus =
	"Ongoing"
	| "Checkmate"
	| "Stalemate"
	| "DrawFiftyMove"
	| "DrawRepetition"
	| "DrawInsufficientMaterial"
	| "KingCaptured"
	| "FailedCheckEscape"
	| "Resigned"

export type DifficultyTier = "Casual" | "Standard" | "Master"

export type CaptureMode = "ClassicalRepel" | "ArchonBlitz"

export type AssistantTier = "Off" | "Guardian" | "Coach" | "Strategist"

export type PassiveId =
	"QuickRecovery"
	| "LVault"
	| "FeatherGlide"
	| "UnstoppableMass"
	| "RoyalPoise"
	| "SecondWind"

export type DebuffId =
	"LeadBoots"
	| "HeavyAnkles"
	| "FrostSoles"
	| "RespawnTax"
	| "MirrorMist"
	| "TremorStep"

export type ClassProfile = {
	pieceType: PieceType,
	archetype: string,
	materialValue: number,
	walkSpeed: number,
	jumpHeight: number,
	airControl: number,
	friction: number,
	hitboxScale: number,
	knockbackResistance: number,
	respawnDelayMultiplier: number,
	extraAirJumps: number,
	glideFallMultiplier: number,
	voidSaveTokens: number,
	passiveId: PassiveId,
	passiveName: string,
	passiveDescription: string,
	signatureCategory: string,
}

export type DebuffProfile = {
	id: DebuffId,
	name: string,
	description: string,
	speedMultiplier: number,
	jumpMultiplier: number,
	frictionMultiplier: number,
	extraRespawnSeconds: number,
	fogMaxDistance: number?,
	cameraTremor: number,
}

export type EffectiveObbyLoadout = {
	pieceType: PieceType,
	walkSpeed: number,
	jumpHeight: number,
	friction: number,
	airControl: number,
	hitboxScale: number,
	knockbackResistance: number,
	respawnDelaySeconds: number,
	gateHeadStartSeconds: number,
	platformWidthScale: number,
	hazardSpeedScale: number,
	voidSaveTokens: number,
	extraAirJumps: number,
	glideFallMultiplier: number,
	fogMaxDistance: number?,
	cameraTremor: number,
	debuff: DebuffId?,
	fatigueStacks: number,
	passiveId: PassiveId,
	passiveName: string,
}

export type CourseSegmentKind =
	"SprintHurdles"
	| "DisappearingTiles"
	| "VerticalPillars"
	| "WrapJump"
	| "DiagonalBeams"
	| "SweeperLasers"
	| "ConveyorHeadwind"
	| "SwingingHammers"
	| "FallingGrid"

export type CourseSegment = {
	kind: CourseSegmentKind,
	length: number,
	width: number,
	heightDelta: number,
	maxGapDistance: number,
	maxStepHeight: number,
	hasLowBypass: boolean,
	hazardSpeed: number,
}

export type CourseBlueprint = {
	id: string,
	name: string,
	ownerClass: PieceType,
	category: string,
	description: string,
	accentColor: { number },
	timeLimitSeconds: number,
	botBaseTimeSeconds: number,
	segments: { CourseSegment },
}

export type PlayerHandicapConfig = {
	handicapTier: number,
	assistantTier: AssistantTier,
}

export type MatchRulesConfig = {
	difficulty: DifficultyTier,
	captureMode: CaptureMode,
	whiteConfig: PlayerHandicapConfig,
	blackConfig: PlayerHandicapConfig,
	isSoloBot: boolean,
	botSkill: DifficultyTier,
	turnTimeSeconds: number,
}

export type HandshakeSnapshot = {
	rules: MatchRulesConfig,
	whiteReady: boolean,
	blackReady: boolean,
	suggestedDeltaWhite: number,
	suggestedDeltaBlack: number,
}

export type AssistantWarning = {
	severity: "Caution" | "Danger" | "Critical",
	tag: string,
	message: string,
	punishFrom: number?,
	punishTo: number?,
}

export type AssistantSuggestion = {
	move: Move,
	score: number,
	tag: string,
	explanation: string,
	obbyWinProbability: number?,
	expectedMaterialGain: number?,
}

export type PendingCapture = {
	move: Move,
	attackerColor: Color,
	defenderColor: Color,
	attackerPiece: Piece,
	defenderPiece: Piece,
	wasInCheck: boolean,
	isMirrorMatch: boolean,
	rolledDebuff: DebuffId?,
	availableCourseIds: { string },
	selectedCourseId: string,
}

export type MatchPhase = "Handshake" | "ChessTurn" | "ObbyDraft" | "ObbyRace" | "MatchOver"

export type PlayerTelemetry = {
	obbyWins: number,
	obbyAttempts: number,
	capturesMade: number,
	capturesRepelled: number,
	biggestUpsetGain: number,
	movesPlayed: number,
}

export type MatchTelemetry = {
	white: PlayerTelemetry,
	black: PlayerTelemetry,
	lastDuelSummary: string?,
}

local Types = {}

Types.PIECE_VALUES = {
	Pawn = 100,
	Knight = 320,
	Bishop = 330,
	Rook = 500,
	Queen = 900,
	King = 20000,
} :: { [PieceType]: number }

function Types.oppositeColor(color: Color): Color
	if color == "White" then
		return "Black"
	end
	return "White"
end

return Types
