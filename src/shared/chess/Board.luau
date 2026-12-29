--!strict

local Types = require("../Types")

type Color = Types.Color
type PieceType = Types.PieceType
type Piece = Types.Piece
type Move = Types.Move
type BoardState = Types.BoardState
type CastlingRights = Types.CastlingRights

local Board = {}

Board.STANDARD_FEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

local FILE_CHARS = { "a", "b", "c", "d", "e", "f", "g", "h" }

local FEN_TO_PIECE: { [string]: { pieceType: PieceType, color: Color } } = {
	P = { pieceType = "Pawn", color = "White" },
	N = { pieceType = "Knight", color = "White" },
	B = { pieceType = "Bishop", color = "White" },
	R = { pieceType = "Rook", color = "White" },
	Q = { pieceType = "Queen", color = "White" },
	K = { pieceType = "King", color = "White" },
	p = { pieceType = "Pawn", color = "Black" },
	n = { pieceType = "Knight", color = "Black" },
	b = { pieceType = "Bishop", color = "Black" },
	r = { pieceType = "Rook", color = "Black" },
	q = { pieceType = "Queen", color = "Black" },
	k = { pieceType = "King", color = "Black" },
}

local PIECE_TO_FEN_WHITE: { [PieceType]: string } = {
	Pawn = "P",
	Knight = "N",
	Bishop = "B",
	Rook = "R",
	Queen = "Q",
	King = "K",
}

local PIECE_TO_FEN_BLACK: { [PieceType]: string } = {
	Pawn = "p",
	Knight = "n",
	Bishop = "b",
	Rook = "r",
	Queen = "q",
	King = "k",
}

function Board.toSquare(file: number, rank: number): number
	return (rank - 1) * 8 + file
end

function Board.fromSquare(square: number): (number, number)
	local file = ((square - 1) % 8) + 1
	local rank = math.floor((square - 1) / 8) + 1
	return file, rank
end

function Board.isValidFileRank(file: number, rank: number): boolean
	return file >= 1 and file <= 8 and rank >= 1 and rank <= 8
end

function Board.squareToAlgebraic(square: number): string
	local file, rank = Board.fromSquare(square)
	return `{FILE_CHARS[file]}{rank}`
end

function Board.algebraicToSquare(coord: string): number?
	if #coord ~= 2 then
		return nil
	end
	local fileChar = string.lower(string.sub(coord, 1, 1))
	local rankNum = tonumber(string.sub(coord, 2, 2))
	if rankNum == nil or rankNum < 1 or rankNum > 8 then
		return nil
	end
	local fileIndex: number? = nil
	for i, ch in FILE_CHARS do
		if ch == fileChar then
			fileIndex = i
			break
		end
	end
	if fileIndex == nil then
		return nil
	end
	return Board.toSquare(fileIndex, rankNum)
end

function Board.pieceToChar(piece: Piece): string
	if piece.color == "White" then
		return PIECE_TO_FEN_WHITE[piece.pieceType]
	end
	return PIECE_TO_FEN_BLACK[piece.pieceType]
end

function Board.positionKey(board: BoardState): string
	local parts = table.create(70)
	for sq = 1, 64 do
		local piece = board.squares[sq]
		if piece then
			table.insert(parts, Board.pieceToChar(piece))
		else
			table.insert(parts, ".")
		end
	end
	table.insert(parts, if board.turn == "White" then "w" else "b")
	local c = board.castling
	table.insert(
		parts,
		(if c.whiteKingSide then "K" else "")
			.. (if c.whiteQueenSide then "Q" else "")
			.. (if c.blackKingSide then "k" else "")
			.. (if c.blackQueenSide then "q" else "")
	)
	table.insert(parts, if board.enPassantTarget then tostring(board.enPassantTarget) else "-")
	return table.concat(parts, "")
end

local function splitSpaces(str: string): { string }
	local out = {}
	for token in string.gmatch(str, "%S+") do
		table.insert(out, token)
	end
	return out
end

function Board.fromFEN(fen: string): BoardState
	local tokens = splitSpaces(fen)
	assert(#tokens >= 4, `Invalid FEN: "{fen}"`)

	local squares: { [number]: Piece? } = {}
	local nextId = 1
	local rank = 8
	local file = 1

	local placement = tokens[1]
	for i = 1, #placement do
		local ch = string.sub(placement, i, i)
		if ch == "/" then
			rank -= 1
			file = 1
		else
			local emptyCount = tonumber(ch)
			if emptyCount ~= nil then
				file += emptyCount
			else
				local info = FEN_TO_PIECE[ch]
				assert(info ~= nil, `Invalid FEN piece char "{ch}"`)
				local sq = Board.toSquare(file, rank)
				local isDefaultRank = (
					info.pieceType == "Pawn"
					and (
						(info.color == "White" and rank == 2)
						or (info.color == "Black" and rank == 7)
					)
				)
				squares[sq] = {
					id = nextId,
					pieceType = info.pieceType,
					color = info.color,
					fatigue = 0,
					hasMoved = not isDefaultRank,
				}
				nextId += 1
				file += 1
			end
		end
	end

	local turn: Color = if tokens[2] == "b" then "Black" else "White"
	local castleToken = tokens[3]
	local castling: CastlingRights = {
		whiteKingSide = string.find(castleToken, "K", 1, true) ~= nil,
		whiteQueenSide = string.find(castleToken, "Q", 1, true) ~= nil,
		blackKingSide = string.find(castleToken, "k", 1, true) ~= nil,
		blackQueenSide = string.find(castleToken, "q", 1, true) ~= nil,
	}

	local epToken = tokens[4]
	local epSquare: number? = if epToken ~= "-" then Board.algebraicToSquare(epToken) else nil
	local halfMove = tonumber(tokens[5] or "0") or 0
	local fullMove = tonumber(tokens[6] or "1") or 1

	local board: BoardState = {
		squares = squares,
		turn = turn,
		castling = castling,
		enPassantTarget = epSquare,
		halfMoveClock = halfMove,
		fullMoveNumber = fullMove,
		plyCount = (fullMove - 1) * 2 + (if turn == "Black" then 1 else 0),
		nextPieceId = nextId,
		positionCounts = {},
		repelBlock = nil,
	}

	local key = Board.positionKey(board)
	board.positionCounts[key] = 1
	return board
end

function Board.newStandard(): BoardState
	return Board.fromFEN(Board.STANDARD_FEN)
end

function Board.toFEN(board: BoardState): string
	local rows = {}
	for rank = 8, 1, -1 do
		local rowChars = {}
		local empty = 0
		for file = 1, 8 do
			local piece = board.squares[Board.toSquare(file, rank)]
			if piece == nil then
				empty += 1
			else
				if empty > 0 then
					table.insert(rowChars, tostring(empty))
					empty = 0
				end
				table.insert(rowChars, Board.pieceToChar(piece))
			end
		end
		if empty > 0 then
			table.insert(rowChars, tostring(empty))
		end
		table.insert(rows, table.concat(rowChars, ""))
	end

	local c = board.castling
	local castleStr = (if c.whiteKingSide then "K" else "")
		.. (if c.whiteQueenSide then "Q" else "")
		.. (if c.blackKingSide then "k" else "")
		.. (if c.blackQueenSide then "q" else "")
	if castleStr == "" then
		castleStr = "-"
	end

	local epStr = if board.enPassantTarget
		then Board.squareToAlgebraic(board.enPassantTarget)
		else "-"
	local turnStr = if board.turn == "White" then "w" else "b"

	return `{table.concat(rows, "/")} {turnStr} {castleStr} {epStr} {board.halfMoveClock} {board.fullMoveNumber}`
end

function Board.clone(board: BoardState): BoardState
	local newSquares: { [number]: Piece? } = {}
	for sq = 1, 64 do
		local p = board.squares[sq]
		if p ~= nil then
			newSquares[sq] = {
				id = p.id,
				pieceType = p.pieceType,
				color = p.color,
				fatigue = p.fatigue,
				hasMoved = p.hasMoved,
			}
		end
	end

	local newCounts = table.clone(board.positionCounts)

	local newRepel = nil
	if board.repelBlock ~= nil then
		newRepel = {
			attackerId = board.repelBlock.attackerId,
			defenderId = board.repelBlock.defenderId,
			blockedOnPly = board.repelBlock.blockedOnPly,
		}
	end

	return {
		squares = newSquares,
		turn = board.turn,
		castling = {
			whiteKingSide = board.castling.whiteKingSide,
			whiteQueenSide = board.castling.whiteQueenSide,
			blackKingSide = board.castling.blackKingSide,
			blackQueenSide = board.castling.blackQueenSide,
		},
		enPassantTarget = board.enPassantTarget,
		halfMoveClock = board.halfMoveClock,
		fullMoveNumber = board.fullMoveNumber,
		plyCount = board.plyCount,
		nextPieceId = board.nextPieceId,
		positionCounts = newCounts,
		repelBlock = newRepel,
	}
end

function Board.findKingSquare(board: BoardState, color: Color): number?
	for sq = 1, 64 do
		local p = board.squares[sq]
		if p ~= nil and p.color == color and p.pieceType == "King" then
			return sq
		end
	end
	return nil
end

function Board.getCapturedSquareForMove(board: BoardState, move: Move): number?
	if not move.isCapture then
		return nil
	end
	if move.isEnPassant then
		local toFile, toRank = Board.fromSquare(move.to)
		local movingPiece = board.squares[move.from]
		local capturedRank = if movingPiece and movingPiece.color == "White"
			then toRank - 1
			else toRank + 1
		return Board.toSquare(toFile, capturedRank)
	end
	return move.to
end

local function updateCastlingRightsOnSquareTouch(castling: CastlingRights, square: number)
	if square == 1 then
		castling.whiteQueenSide = false
	elseif square == 8 then
		castling.whiteKingSide = false
	elseif square == 5 then
		castling.whiteKingSide = false
		castling.whiteQueenSide = false
	elseif square == 57 then
		castling.blackQueenSide = false
	elseif square == 64 then
		castling.blackKingSide = false
	elseif square == 61 then
		castling.blackKingSide = false
		castling.blackQueenSide = false
	end
end

function Board.applyMoveUnchecked(board: BoardState, move: Move)
	local movingPiece = board.squares[move.from]
	assert(movingPiece ~= nil, `No piece on move.from ({move.from})`)

	local isPawnMove = movingPiece.pieceType == "Pawn"
	local capturedSquare = Board.getCapturedSquareForMove(board, move)
	if capturedSquare ~= nil then
		updateCastlingRightsOnSquareTouch(board.castling, capturedSquare)
		board.squares[capturedSquare] = nil
	end

	updateCastlingRightsOnSquareTouch(board.castling, move.from)
	updateCastlingRightsOnSquareTouch(board.castling, move.to)

	board.squares[move.from] = nil
	movingPiece.hasMoved = true
	if move.promotion ~= nil then
		movingPiece.pieceType = move.promotion
	end
	board.squares[move.to] = movingPiece

	-- Handle rook relocation during castling
	if move.isCastleKingSide then
		local rookFrom = if movingPiece.color == "White" then 8 else 64
		local rookTo = if movingPiece.color == "White" then 6 else 62
		local rook = board.squares[rookFrom]
		if rook ~= nil then
			board.squares[rookFrom] = nil
			rook.hasMoved = true
			board.squares[rookTo] = rook
		end
	elseif move.isCastleQueenSide then
		local rookFrom = if movingPiece.color == "White" then 1 else 57
		local rookTo = if movingPiece.color == "White" then 4 else 60
		local rook = board.squares[rookFrom]
		if rook ~= nil then
			board.squares[rookFrom] = nil
			rook.hasMoved = true
			board.squares[rookTo] = rook
		end
	end

	-- Update en passant target
	local _, fromRank = Board.fromSquare(move.from)
	local toFile, toRank = Board.fromSquare(move.to)
	if isPawnMove and math.abs(toRank - fromRank) == 2 then
		local midRank = math.floor((fromRank + toRank) / 2)
		board.enPassantTarget = Board.toSquare(toFile, midRank)
	else
		board.enPassantTarget = nil
	end

	if isPawnMove or move.isCapture then
		board.halfMoveClock = 0
	else
		board.halfMoveClock += 1
	end

	if board.turn == "Black" then
		board.fullMoveNumber += 1
	end
	board.plyCount += 1
	board.turn = Types.oppositeColor(board.turn)

	if board.repelBlock ~= nil and board.plyCount > board.repelBlock.blockedOnPly + 1 then
		board.repelBlock = nil
	end

	local key = Board.positionKey(board)
	board.positionCounts[key] = (board.positionCounts[key] or 0) + 1
end

function Board.applyRepelledCapture(board: BoardState, move: Move)
	local attacker = board.squares[move.from]
	local capturedSq = Board.getCapturedSquareForMove(board, move)
	local defender = if capturedSq ~= nil then board.squares[capturedSq] else nil

	assert(
		attacker ~= nil and defender ~= nil,
		"Repelled capture requires valid attacker and defender"
	)

	defender.fatigue = math.min(3, defender.fatigue + 1)
	board.enPassantTarget = nil
	board.halfMoveClock += 1
	if board.turn == "Black" then
		board.fullMoveNumber += 1
	end
	board.plyCount += 1
	board.turn = Types.oppositeColor(board.turn)

	board.repelBlock = {
		attackerId = attacker.id,
		defenderId = defender.id,
		blockedOnPly = board.plyCount,
	}

	local key = Board.positionKey(board)
	board.positionCounts[key] = (board.positionCounts[key] or 0) + 1
end

function Board.applyArchonFailedCapture(board: BoardState, move: Move)
	local attacker = board.squares[move.from]
	local capturedSq = Board.getCapturedSquareForMove(board, move)
	local defender = if capturedSq ~= nil then board.squares[capturedSq] else nil

	assert(
		attacker ~= nil and defender ~= nil,
		"Archon failed capture requires valid attacker and defender"
	)

	defender.fatigue = math.min(3, defender.fatigue + 1)
	if attacker.pieceType ~= "King" then
		updateCastlingRightsOnSquareTouch(board.castling, move.from)
		board.squares[move.from] = nil
		board.halfMoveClock = 0
	else
		board.halfMoveClock += 1
	end

	board.enPassantTarget = nil
	if board.turn == "Black" then
		board.fullMoveNumber += 1
	end
	board.plyCount += 1
	board.turn = Types.oppositeColor(board.turn)
	board.repelBlock = nil

	local key = Board.positionKey(board)
	board.positionCounts[key] = (board.positionCounts[key] or 0) + 1
end

return Board
