--!strict

local Types = require("../Types")
local Board = require("./Board")

type Color = Types.Color
type PieceType = Types.PieceType
type Move = Types.Move
type BoardState = Types.BoardState
type GameStatus = Types.GameStatus

local MoveGen = {}

local KNIGHT_OFFSETS = {
	{ -2, -1 },
	{ -2, 1 },
	{ -1, -2 },
	{ -1, 2 },
	{ 1, -2 },
	{ 1, 2 },
	{ 2, -1 },
	{ 2, 1 },
}

local KING_OFFSETS = {
	{ -1, -1 },
	{ -1, 0 },
	{ -1, 1 },
	{ 0, -1 },
	{ 0, 1 },
	{ 1, -1 },
	{ 1, 0 },
	{ 1, 1 },
}

local ORTHO_DIRS = {
	{ 1, 0 },
	{ -1, 0 },
	{ 0, 1 },
	{ 0, -1 },
}

local DIAG_DIRS = {
	{ 1, 1 },
	{ 1, -1 },
	{ -1, 1 },
	{ -1, -1 },
}

local PROMOTION_PIECES: { PieceType } = { "Queen", "Rook", "Bishop", "Knight" }

local function makeMoveRecord(
	from: number,
	to: number,
	isCapture: boolean,
	promotion: PieceType?,
	isEnPassant: boolean?,
	isCastleKingSide: boolean?,
	isCastleQueenSide: boolean?
): Move
	return {
		from = from,
		to = to,
		promotion = promotion,
		isCapture = isCapture,
		isEnPassant = isEnPassant or false,
		isCastleKingSide = isCastleKingSide or false,
		isCastleQueenSide = isCastleQueenSide or false,
	}
end

function MoveGen.isSquareAttacked(board: BoardState, square: number, byColor: Color): boolean
	local file, rank = Board.fromSquare(square)

	-- 1. Pawn attacks (a pawn of `byColor` sitting behind `square` attacking into `square`)
	local pawnSourceRank = if byColor == "White" then rank - 1 else rank + 1
	if pawnSourceRank >= 1 and pawnSourceRank <= 8 then
		for _, df in { -1, 1 } do
			local pf = file + df
			if pf >= 1 and pf <= 8 then
				local p = board.squares[Board.toSquare(pf, pawnSourceRank)]
				if p ~= nil and p.color == byColor and p.pieceType == "Pawn" then
					return true
				end
			end
		end
	end

	-- 2. Knight attacks
	for _, offset in KNIGHT_OFFSETS do
		local nf = file + offset[1]
		local nr = rank + offset[2]
		if Board.isValidFileRank(nf, nr) then
			local p = board.squares[Board.toSquare(nf, nr)]
			if p ~= nil and p.color == byColor and p.pieceType == "Knight" then
				return true
			end
		end
	end

	-- 3. King attacks
	for _, offset in KING_OFFSETS do
		local kf = file + offset[1]
		local kr = rank + offset[2]
		if Board.isValidFileRank(kf, kr) then
			local p = board.squares[Board.toSquare(kf, kr)]
			if p ~= nil and p.color == byColor and p.pieceType == "King" then
				return true
			end
		end
	end

	-- 4. Orthogonal rays (Rook / Queen)
	for _, dir in ORTHO_DIRS do
		local rf = file + dir[1]
		local rr = rank + dir[2]
		while Board.isValidFileRank(rf, rr) do
			local p = board.squares[Board.toSquare(rf, rr)]
			if p ~= nil then
				if p.color == byColor and (p.pieceType == "Rook" or p.pieceType == "Queen") then
					return true
				end
				break
			end
			rf += dir[1]
			rr += dir[2]
		end
	end

	-- 5. Diagonal rays (Bishop / Queen)
	for _, dir in DIAG_DIRS do
		local df = file + dir[1]
		local dr = rank + dir[2]
		while Board.isValidFileRank(df, dr) do
			local p = board.squares[Board.toSquare(df, dr)]
			if p ~= nil then
				if p.color == byColor and (p.pieceType == "Bishop" or p.pieceType == "Queen") then
					return true
				end
				break
			end
			df += dir[1]
			dr += dir[2]
		end
	end

	return false
end

function MoveGen.isInCheck(board: BoardState, color: Color): boolean
	local kingSq = Board.findKingSquare(board, color)
	if kingSq == nil then
		return false
	end
	return MoveGen.isSquareAttacked(board, kingSq, Types.oppositeColor(color))
end

local function addPawnMoves(board: BoardState, sq: number, color: Color, moves: { Move })
	local file, rank = Board.fromSquare(sq)
	local dir = if color == "White" then 1 else -1
	local startRank = if color == "White" then 2 else 7
	local promoRank = if color == "White" then 8 else 1

	local nextRank = rank + dir
	if nextRank >= 1 and nextRank <= 8 then
		-- Single step forward
		local oneStepSq = Board.toSquare(file, nextRank)
		if board.squares[oneStepSq] == nil then
			if nextRank == promoRank then
				for _, promo in PROMOTION_PIECES do
					table.insert(moves, makeMoveRecord(sq, oneStepSq, false, promo))
				end
			else
				table.insert(moves, makeMoveRecord(sq, oneStepSq, false, nil))
				-- Double step forward
				if rank == startRank then
					local twoStepSq = Board.toSquare(file, rank + 2 * dir)
					if board.squares[twoStepSq] == nil then
						table.insert(moves, makeMoveRecord(sq, twoStepSq, false, nil))
					end
				end
			end
		end

		-- Diagonal captures & en passant
		for _, df in { -1, 1 } do
			local cf = file + df
			if cf >= 1 and cf <= 8 then
				local targetSq = Board.toSquare(cf, nextRank)
				local occupant = board.squares[targetSq]
				if occupant ~= nil and occupant.color ~= color then
					if nextRank == promoRank then
						for _, promo in PROMOTION_PIECES do
							table.insert(moves, makeMoveRecord(sq, targetSq, true, promo))
						end
					else
						table.insert(moves, makeMoveRecord(sq, targetSq, true, nil))
					end
				elseif board.enPassantTarget == targetSq then
					local epPawnSq = Board.toSquare(cf, rank)
					local epPawn = board.squares[epPawnSq]
					if epPawn ~= nil and epPawn.color ~= color and epPawn.pieceType == "Pawn" then
						table.insert(moves, makeMoveRecord(sq, targetSq, true, nil, true))
					end
				end
			end
		end
	end
end

local function addSlidingMoves(
	board: BoardState,
	sq: number,
	color: Color,
	dirs: { { number } },
	moves: { Move }
)
	local file, rank = Board.fromSquare(sq)
	for _, dir in dirs do
		local tf = file + dir[1]
		local tr = rank + dir[2]
		while Board.isValidFileRank(tf, tr) do
			local targetSq = Board.toSquare(tf, tr)
			local occupant = board.squares[targetSq]
			if occupant == nil then
				table.insert(moves, makeMoveRecord(sq, targetSq, false, nil))
			else
				if occupant.color ~= color then
					table.insert(moves, makeMoveRecord(sq, targetSq, true, nil))
				end
				break
			end
			tf += dir[1]
			tr += dir[2]
		end
	end
end

local function addStepMoves(
	board: BoardState,
	sq: number,
	color: Color,
	offsets: { { number } },
	moves: { Move }
)
	local file, rank = Board.fromSquare(sq)
	for _, offset in offsets do
		local tf = file + offset[1]
		local tr = rank + offset[2]
		if Board.isValidFileRank(tf, tr) then
			local targetSq = Board.toSquare(tf, tr)
			local occupant = board.squares[targetSq]
			if occupant == nil then
				table.insert(moves, makeMoveRecord(sq, targetSq, false, nil))
			elseif occupant.color ~= color then
				table.insert(moves, makeMoveRecord(sq, targetSq, true, nil))
			end
		end
	end
end

local function addCastlingMoves(board: BoardState, sq: number, color: Color, moves: { Move })
	local enemy = Types.oppositeColor(color)
	if color == "White" and sq == 5 then
		if board.castling.whiteKingSide then
			local rook = board.squares[8]
			if
				rook ~= nil
				and rook.color == "White"
				and rook.pieceType == "Rook"
				and board.squares[6] == nil
				and board.squares[7] == nil
				and not MoveGen.isSquareAttacked(board, 5, enemy)
				and not MoveGen.isSquareAttacked(board, 6, enemy)
				and not MoveGen.isSquareAttacked(board, 7, enemy)
			then
				table.insert(moves, makeMoveRecord(5, 7, false, nil, false, true, false))
			end
		end
		if board.castling.whiteQueenSide then
			local rook = board.squares[1]
			if
				rook ~= nil
				and rook.color == "White"
				and rook.pieceType == "Rook"
				and board.squares[2] == nil
				and board.squares[3] == nil
				and board.squares[4] == nil
				and not MoveGen.isSquareAttacked(board, 5, enemy)
				and not MoveGen.isSquareAttacked(board, 4, enemy)
				and not MoveGen.isSquareAttacked(board, 3, enemy)
			then
				table.insert(moves, makeMoveRecord(5, 3, false, nil, false, false, true))
			end
		end
	elseif color == "Black" and sq == 61 then
		if board.castling.blackKingSide then
			local rook = board.squares[64]
			if
				rook ~= nil
				and rook.color == "Black"
				and rook.pieceType == "Rook"
				and board.squares[62] == nil
				and board.squares[63] == nil
				and not MoveGen.isSquareAttacked(board, 61, enemy)
				and not MoveGen.isSquareAttacked(board, 62, enemy)
				and not MoveGen.isSquareAttacked(board, 63, enemy)
			then
				table.insert(moves, makeMoveRecord(61, 63, false, nil, false, true, false))
			end
		end
		if board.castling.blackQueenSide then
			local rook = board.squares[57]
			if
				rook ~= nil
				and rook.color == "Black"
				and rook.pieceType == "Rook"
				and board.squares[58] == nil
				and board.squares[59] == nil
				and board.squares[60] == nil
				and not MoveGen.isSquareAttacked(board, 61, enemy)
				and not MoveGen.isSquareAttacked(board, 60, enemy)
				and not MoveGen.isSquareAttacked(board, 59, enemy)
			then
				table.insert(moves, makeMoveRecord(61, 59, false, nil, false, false, true))
			end
		end
	end
end

function MoveGen.generatePseudoLegalMoves(board: BoardState, color: Color?): { Move }
	local side = color or board.turn
	local moves: { Move } = {}

	for sq = 1, 64 do
		local piece = board.squares[sq]
		if piece ~= nil and piece.color == side then
			local pt = piece.pieceType
			if pt == "Pawn" then
				addPawnMoves(board, sq, side, moves)
			elseif pt == "Knight" then
				addStepMoves(board, sq, side, KNIGHT_OFFSETS, moves)
			elseif pt == "Bishop" then
				addSlidingMoves(board, sq, side, DIAG_DIRS, moves)
			elseif pt == "Rook" then
				addSlidingMoves(board, sq, side, ORTHO_DIRS, moves)
			elseif pt == "Queen" then
				addSlidingMoves(board, sq, side, ORTHO_DIRS, moves)
				addSlidingMoves(board, sq, side, DIAG_DIRS, moves)
			elseif pt == "King" then
				addStepMoves(board, sq, side, KING_OFFSETS, moves)
				addCastlingMoves(board, sq, side, moves)
			end
		end
	end

	return moves
end

local function isBlockedByRepelImmunity(board: BoardState, move: Move): boolean
	local block = board.repelBlock
	if block == nil or not move.isCapture then
		return false
	end
	if board.plyCount > block.blockedOnPly + 1 then
		return false
	end
	local attacker = board.squares[move.from]
	local capturedSq = Board.getCapturedSquareForMove(board, move)
	local defender = if capturedSq ~= nil then board.squares[capturedSq] else nil
	if attacker == nil or defender == nil then
		return false
	end
	return attacker.id == block.attackerId and defender.id == block.defenderId
end

function MoveGen.generateLegalMoves(board: BoardState, color: Color?): { Move }
	local side = color or board.turn
	local pseudo = MoveGen.generatePseudoLegalMoves(board, side)
	local legalAll: { Move } = {}
	local legalRespectingRepel: { Move } = {}

	for _, move in pseudo do
		local copy = Board.clone(board)
		copy.turn = side
		Board.applyMoveUnchecked(copy, move)
		if not MoveGen.isInCheck(copy, side) then
			table.insert(legalAll, move)
			if not isBlockedByRepelImmunity(board, move) then
				table.insert(legalRespectingRepel, move)
			end
		end
	end

	-- Never allow 1-turn repel immunity to artificially trap a King that has no other legal move
	if #legalRespectingRepel == 0 and #legalAll > 0 then
		return legalAll
	end
	return legalRespectingRepel
end

function MoveGen.findLegalMove(
	board: BoardState,
	from: number,
	to: number,
	promotion: PieceType?
): Move?
	local legal = MoveGen.generateLegalMoves(board)
	for _, move in legal do
		if move.from == from and move.to == to then
			if move.promotion == nil then
				return move
			elseif move.promotion == (promotion or "Queen") then
				return move
			end
		end
	end
	return nil
end

local function hasInsufficientMaterial(board: BoardState): boolean
	local minorCount = 0
	for sq = 1, 64 do
		local p = board.squares[sq]
		if p ~= nil and p.pieceType ~= "King" then
			if p.pieceType == "Pawn" or p.pieceType == "Rook" or p.pieceType == "Queen" then
				return false
			end
			minorCount += 1
			if minorCount > 1 then
				return false
			end
		end
	end
	return true
end

function MoveGen.getGameStatus(board: BoardState): (GameStatus, Color?)
	local whiteKing = Board.findKingSquare(board, "White")
	local blackKing = Board.findKingSquare(board, "Black")
	if whiteKing == nil then
		return "KingCaptured", "Black"
	end
	if blackKing == nil then
		return "KingCaptured", "White"
	end

	local legal = MoveGen.generateLegalMoves(board, board.turn)
	if #legal == 0 then
		if MoveGen.isInCheck(board, board.turn) then
			return "Checkmate", Types.oppositeColor(board.turn)
		end
		return "Stalemate", nil
	end

	if board.halfMoveClock >= 100 then
		return "DrawFiftyMove", nil
	end

	local key = Board.positionKey(board)
	if (board.positionCounts[key] or 0) >= 3 then
		return "DrawRepetition", nil
	end

	if hasInsufficientMaterial(board) then
		return "DrawInsufficientMaterial", nil
	end

	return "Ongoing", nil
end

function MoveGen.formatMoveShort(board: BoardState, move: Move): string
	if move.isCastleKingSide then
		return "O-O"
	elseif move.isCastleQueenSide then
		return "O-O-O"
	end
	local piece = board.squares[move.from]
	local prefix = ""
	if piece ~= nil and piece.pieceType ~= "Pawn" then
		local charMap: { [PieceType]: string } = {
			Pawn = "",
			Knight = "N",
			Bishop = "B",
			Rook = "R",
			Queen = "Q",
			King = "K",
		}
		prefix = charMap[piece.pieceType]
	elseif piece ~= nil and move.isCapture then
		prefix = string.sub(Board.squareToAlgebraic(move.from), 1, 1)
	end
	local sep = if move.isCapture then "x" else ""
	local promo = if move.promotion ~= nil then `={string.sub(move.promotion, 1, 1)}` else ""
	return `{prefix}{sep}{Board.squareToAlgebraic(move.to)}{promo}`
end

return MoveGen
