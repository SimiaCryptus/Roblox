--!strict

local Types = require("../Types")
local Board = require("./Board")
local MoveGen = require("./MoveGen")

type PieceType = Types.PieceType
type Move = Types.Move
type BoardState = Types.BoardState

local MoveExplainer = {}

local CLASS_COURSE_LABEL: { [PieceType]: string } = {
	Pawn = "Sprint Hurdles",
	Knight = "Vertical Vaults",
	Bishop = "Diagonal Tightropes",
	Rook = "Crusher Gauntlet",
	Queen = "Grand Medley",
	King = "Royal Fortress",
}

local function isCenterSquare(sq: number): boolean
	local file, rank = Board.fromSquare(sq)
	return file >= 3 and file <= 6 and rank >= 3 and rank <= 6
end

local function countValuableTargetsFromMove(afterBoard: BoardState, movedTo: number): number
	local mover = afterBoard.squares[movedTo]
	if mover == nil then
		return 0
	end
	local pseudo = MoveGen.generatePseudoLegalMoves(afterBoard, mover.color)
	local valuableTargets = 0
	local seenSquares: { [number]: boolean } = {}
	for _, m in pseudo do
		if m.from == movedTo and m.isCapture and not seenSquares[m.to] then
			seenSquares[m.to] = true
			local target = afterBoard.squares[m.to]
			if target ~= nil and Types.PIECE_VALUES[target.pieceType] >= 320 then
				valuableTargets += 1
			end
		end
	end
	return valuableTargets
end

function MoveExplainer.explainSuggestion(
	board: BoardState,
	move: Move,
	afterBoard: BoardState,
	obbyWinProb: number?,
	isStrategist: boolean
): (string, string)
	local mover = board.squares[move.from]
	if mover == nil then
		return "SolidPositional", "Solid positional move."
	end

	local status, winner = MoveGen.getGameStatus(afterBoard)
	if status == "Checkmate" and winner == mover.color then
		return "Checkmate", "Checkmate! Wins the game immediately on the board."
	end

	local wasInCheck = MoveGen.isInCheck(board, mover.color)
	if wasInCheck and not move.isCapture then
		return "EscapeCheck",
			`Safely resolves Check with {MoveGen.formatMoveShort(board, move)} without risking an obby.`
	end

	if move.isCastleKingSide or move.isCastleQueenSide then
		return "CastleSafety", "Castles your King to safety and brings your Rook toward the center."
	end

	if move.promotion ~= nil and not move.isCapture then
		return "Promotion", `Promotes your Pawn into a powerful {move.promotion}!`
	end

	if move.isCapture then
		local capturedSq = Board.getCapturedSquareForMove(board, move)
		local defender = if capturedSq ~= nil then board.squares[capturedSq] else nil
		if defender ~= nil then
			local pct = math.round((obbyWinProb or 0.57) * 100)
			local atkVal = Types.PIECE_VALUES[mover.pieceType]
			local defVal = Types.PIECE_VALUES[defender.pieceType]
			local arenaLabel = CLASS_COURSE_LABEL[mover.pieceType]

			if isStrategist then
				if defVal >= atkVal + 180 then
					return "HighValueUpsetCapture",
						`High-value challenge! Your {mover.pieceType} attacks their {defender.pieceType} on {arenaLabel} (~{pct}% obby win odds).`
				elseif mover.pieceType == defender.pieceType then
					return "MirrorDebuffTrade",
						`Mirror match ({mover.pieceType} vs {defender.pieceType}): Defender gets a random debuff (~{pct}% obby win odds)!`
				elseif defender.fatigue > 0 then
					return "FatiguedTarget",
						`Pressures their fatigued {defender.pieceType} ({defender.fatigue} Fatigue stack{if defender.fatigue
								> 1
							then "s"
							else ""}, ~{pct}% obby odds).`
				else
					return "ClassAdvantageCapture",
						`Challenges {defender.pieceType} on your {mover.pieceType}'s {arenaLabel} (~{pct}% obby odds).`
				end
			else
				if defVal > atkVal then
					return "MaterialGain",
						`Captures a higher-value {defender.pieceType} with your {mover.pieceType}.`
				end
				return "TradeCapture",
					`Contests their {defender.pieceType} on {Board.squareToAlgebraic(move.to)}.`
			end
		end
	end

	if countValuableTargetsFromMove(afterBoard, move.to) >= 2 then
		return "ForkAttack",
			`Double attack! Your {mover.pieceType} threatens two valuable pieces from {Board.squareToAlgebraic(
				move.to
			)}.`
	end

	if MoveGen.isInCheck(afterBoard, Types.oppositeColor(mover.color)) then
		return "CheckPressure",
			`Checks the enemy King with {mover.pieceType} on {Board.squareToAlgebraic(move.to)}, forcing a defensive reply.`
	end

	if
		not mover.hasMoved
		and (mover.pieceType == "Knight" or mover.pieceType == "Bishop")
		and isCenterSquare(move.to)
	then
		return "CenterDevelopment",
			`Develops your {mover.pieceType} to {Board.squareToAlgebraic(move.to)} to fight for the center.`
	end

	if mover.pieceType == "Pawn" and isCenterSquare(move.to) then
		return "CenterControl",
			`Claims central space on {Board.squareToAlgebraic(move.to)} and opens lines for your pieces.`
	end

	return "SolidPositional",
		`Improves {mover.pieceType} positioning on {Board.squareToAlgebraic(move.to)} while keeping pieces coordinated.`
end

return MoveExplainer
