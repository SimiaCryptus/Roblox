--!strict

local Types = require("../Types")
local Board = require("../chess/Board")
local MoveGen = require("../chess/MoveGen")
local HandshakeState = require("./HandshakeState")

type Color = Types.Color
type PieceType = Types.PieceType
type Move = Types.Move
type BoardState = Types.BoardState
type GameStatus = Types.GameStatus
type DebuffId = Types.DebuffId
type PendingCapture = Types.PendingCapture
type MatchPhase = Types.MatchPhase
type MatchTelemetry = Types.MatchTelemetry
type PlayerTelemetry = Types.PlayerTelemetry
type HandshakeSession = HandshakeState.HandshakeSession

export type MatchContext = {
	handshake: HandshakeSession,
	phase: MatchPhase,
	board: BoardState,
	status: GameStatus,
	winner: Color?,
	pendingCapture: PendingCapture?,
	telemetry: MatchTelemetry,
	moveHistory: { string },
}

local MatchMachine = {}

local function newPlayerTelemetry(): PlayerTelemetry
	return {
		obbyWins = 0,
		obbyAttempts = 0,
		capturesMade = 0,
		capturesRepelled = 0,
		biggestUpsetGain = 0,
		movesPlayed = 0,
	}
end

function MatchMachine.new(isSoloBot: boolean?): MatchContext
	return {
		handshake = HandshakeState.newDefault(isSoloBot),
		phase = "Handshake",
		board = Board.newStandard(),
		status = "Ongoing",
		winner = nil,
		pendingCapture = nil,
		telemetry = {
			white = newPlayerTelemetry(),
			black = newPlayerTelemetry(),
			lastDuelSummary = nil,
		},
		moveHistory = {},
	}
end

function MatchMachine.startMatchIfReady(ctx: MatchContext, customFen: string?): (boolean, string?)
	if not HandshakeState.areBothReady(ctx.handshake) then
		return false, "Both players must agree and click Ready before starting."
	end
	ctx.board = if customFen ~= nil then Board.fromFEN(customFen) else Board.newStandard()
	ctx.phase = "ChessTurn"
	ctx.status = "Ongoing"
	ctx.winner = nil
	ctx.pendingCapture = nil
	ctx.telemetry = {
		white = newPlayerTelemetry(),
		black = newPlayerTelemetry(),
		lastDuelSummary = nil,
	}
	ctx.moveHistory = {}
	return true, nil
end

function MatchMachine.getPlayerTelemetry(ctx: MatchContext, color: Color): PlayerTelemetry
	if color == "White" then
		return ctx.telemetry.white
	end
	return ctx.telemetry.black
end

function MatchMachine.getObservedObbyWinRate(ctx: MatchContext, color: Color): number
	local stats = MatchMachine.getPlayerTelemetry(ctx, color)
	if stats.obbyAttempts == 0 then
		return 0.5
	end
	-- Smoothed Bayesian win rate with Beta(2, 2) prior so 1 win doesn't claim 100%
	return (stats.obbyWins + 2) / (stats.obbyAttempts + 4)
end

function MatchMachine.submitChessMove(
	ctx: MatchContext,
	actorColor: Color,
	fromSquare: number,
	toSquare: number,
	promotion: PieceType?,
	courseIdsForAttacker: { string },
	mirrorDebuffRoll: DebuffId?
): (boolean, string?)
	if ctx.phase ~= "ChessTurn" then
		return false, `Cannot play a chess move during phase "{ctx.phase}".`
	end
	if ctx.board.turn ~= actorColor then
		return false, `It is {ctx.board.turn}'s turn.`
	end

	local legalMove = MoveGen.findLegalMove(ctx.board, fromSquare, toSquare, promotion)
	if legalMove == nil then
		return false, "Illegal chess move."
	end

	local stats = MatchMachine.getPlayerTelemetry(ctx, actorColor)
	stats.movesPlayed += 1

	if not legalMove.isCapture then
		local notation = MoveGen.formatMoveShort(ctx.board, legalMove)
		Board.applyMoveUnchecked(ctx.board, legalMove)
		table.insert(ctx.moveHistory, notation)

		local status, winner = MoveGen.getGameStatus(ctx.board)
		ctx.status = status
		ctx.winner = winner
		if status ~= "Ongoing" then
			ctx.phase = "MatchOver"
			HandshakeState.updateRematchSuggestions(
				ctx.handshake,
				ctx.telemetry.white.obbyWins,
				ctx.telemetry.black.obbyWins
			)
		end
		return true, nil
	end

	-- Contested capture: enter ObbyDraft!
	local attackerPiece = ctx.board.squares[legalMove.from]
	local capturedSq = Board.getCapturedSquareForMove(ctx.board, legalMove)
	local defenderPiece = if capturedSq ~= nil then ctx.board.squares[capturedSq] else nil
	assert(attackerPiece ~= nil and defenderPiece ~= nil, "Capture target missing")

	local isMirror = attackerPiece.pieceType == defenderPiece.pieceType
	local available = if #courseIdsForAttacker > 0
		then courseIdsForAttacker
		else { "default_sprint" }
	local wasInCheck = MoveGen.isInCheck(ctx.board, actorColor)

	ctx.pendingCapture = {
		move = legalMove,
		attackerColor = actorColor,
		defenderColor = Types.oppositeColor(actorColor),
		attackerPiece = {
			id = attackerPiece.id,
			pieceType = attackerPiece.pieceType,
			color = attackerPiece.color,
			fatigue = attackerPiece.fatigue,
			hasMoved = attackerPiece.hasMoved,
		},
		defenderPiece = {
			id = defenderPiece.id,
			pieceType = defenderPiece.pieceType,
			color = defenderPiece.color,
			fatigue = defenderPiece.fatigue,
			hasMoved = defenderPiece.hasMoved,
		},
		wasInCheck = wasInCheck,
		isMirrorMatch = isMirror,
		rolledDebuff = if isMirror then mirrorDebuffRoll else nil,
		availableCourseIds = available,
		selectedCourseId = available[1],
	}
	ctx.phase = "ObbyDraft"
	return true, nil
end

function MatchMachine.selectDraftCourse(
	ctx: MatchContext,
	actorColor: Color,
	courseId: string
): (boolean, string?)
	if ctx.phase ~= "ObbyDraft" or ctx.pendingCapture == nil then
		return false, "Not currently drafting an obby course."
	end
	if ctx.pendingCapture.attackerColor ~= actorColor then
		return false, "Only the attacking player chooses the obby course."
	end

	local valid = false
	for _, id in ctx.pendingCapture.availableCourseIds do
		if id == courseId then
			valid = true
			break
		end
	end
	if not valid then
		return false, `Course "{courseId}" is not available for this piece class.`
	end

	ctx.pendingCapture.selectedCourseId = courseId
	ctx.phase = "ObbyRace"
	return true, nil
end

function MatchMachine.lockDraftAndBeginRace(ctx: MatchContext): (boolean, string?)
	if ctx.phase ~= "ObbyDraft" or ctx.pendingCapture == nil then
		return false, "Not in ObbyDraft."
	end
	ctx.phase = "ObbyRace"
	return true, nil
end

function MatchMachine.resolveObbyDuel(ctx: MatchContext, winnerColor: Color): (boolean, string?)
	if (ctx.phase ~= "ObbyRace" and ctx.phase ~= "ObbyDraft") or ctx.pendingCapture == nil then
		return false, "No active capture obby duel to resolve."
	end

	local pending = ctx.pendingCapture
	local attackerStats = MatchMachine.getPlayerTelemetry(ctx, pending.attackerColor)
	local defenderStats = MatchMachine.getPlayerTelemetry(ctx, pending.defenderColor)

	attackerStats.obbyAttempts += 1
	defenderStats.obbyAttempts += 1

	local attackerWon = (winnerColor == pending.attackerColor)
	if attackerWon then
		attackerStats.obbyWins += 1
		attackerStats.capturesMade += 1

		local atkVal = Types.PIECE_VALUES[pending.attackerPiece.pieceType]
		local defVal = Types.PIECE_VALUES[pending.defenderPiece.pieceType]
		local upset = math.max(0, defVal - atkVal)
		if upset > attackerStats.biggestUpsetGain then
			attackerStats.biggestUpsetGain = upset
		end

		local notation = MoveGen.formatMoveShort(ctx.board, pending.move)
		Board.applyMoveUnchecked(ctx.board, pending.move)
		table.insert(ctx.moveHistory, notation)

		ctx.telemetry.lastDuelSummary =
			`{pending.attackerColor}'s {pending.attackerPiece.pieceType} defeated {pending.defenderColor}'s {pending.defenderPiece.pieceType}!`
	else
		defenderStats.obbyWins += 1
		defenderStats.capturesRepelled += 1

		local notation = `{MoveGen.formatMoveShort(ctx.board, pending.move)}(repelled)`
		if ctx.handshake.rules.captureMode == "ArchonBlitz" then
			Board.applyArchonFailedCapture(ctx.board, pending.move)
			ctx.telemetry.lastDuelSummary =
				`{pending.defenderColor}'s {pending.defenderPiece.pieceType} counter-eliminated {pending.attackerColor}'s {pending.attackerPiece.pieceType}!`
		else
			Board.applyRepelledCapture(ctx.board, pending.move)
			ctx.telemetry.lastDuelSummary =
				`{pending.defenderColor}'s {pending.defenderPiece.pieceType} repelled {pending.attackerColor}'s {pending.attackerPiece.pieceType} (+1 Fatigue)!`
		end
		table.insert(ctx.moveHistory, notation)

		-- Section 3.2: Failing an obby when capturing out of Check leaves your King in check -> Checkmate loss!
		if pending.wasInCheck and MoveGen.isInCheck(ctx.board, pending.attackerColor) then
			ctx.pendingCapture = nil
			ctx.status = "FailedCheckEscape"
			ctx.winner = pending.defenderColor
			ctx.phase = "MatchOver"
			HandshakeState.updateRematchSuggestions(
				ctx.handshake,
				ctx.telemetry.white.obbyWins,
				ctx.telemetry.black.obbyWins
			)
			return true, nil
		end
	end

	ctx.pendingCapture = nil

	local status, winner = MoveGen.getGameStatus(ctx.board)
	ctx.status = status
	ctx.winner = winner
	if status ~= "Ongoing" then
		ctx.phase = "MatchOver"
		HandshakeState.updateRematchSuggestions(
			ctx.handshake,
			ctx.telemetry.white.obbyWins,
			ctx.telemetry.black.obbyWins
		)
	else
		ctx.phase = "ChessTurn"
	end

	return true, nil
end

function MatchMachine.resign(ctx: MatchContext, resigningColor: Color)
	if ctx.phase == "Handshake" or ctx.phase == "MatchOver" then
		return
	end
	ctx.pendingCapture = nil
	ctx.status = "Resigned"
	ctx.winner = Types.oppositeColor(resigningColor)
	ctx.phase = "MatchOver"
	HandshakeState.updateRematchSuggestions(
		ctx.handshake,
		ctx.telemetry.white.obbyWins,
		ctx.telemetry.black.obbyWins
	)
end

function MatchMachine.returnToHandshake(ctx: MatchContext)
	ctx.phase = "Handshake"
	ctx.pendingCapture = nil
end

return MatchMachine
