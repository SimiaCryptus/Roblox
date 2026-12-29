--!strict

local Board = require("../src/shared/chess/Board")
local MoveGen = require("../src/shared/chess/MoveGen")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local specs: { TestCase } = {
	{
		name = "Standard starting position generates 20 legal opening moves",
		fn = function()
			local board = Board.newStandard()
			local moves = MoveGen.generateLegalMoves(board)
			assert(#moves == 20, `Expected 20 legal moves, got {#moves}`)
			assert(Board.toFEN(board) == Board.STANDARD_FEN, "FEN round-trip mismatch")
		end,
	},
	{
		name = "Castling succeeds when clear and fails through check",
		fn = function()
			local clearBoard = Board.fromFEN("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
			local e1 = Board.algebraicToSquare("e1") :: number
			local g1 = Board.algebraicToSquare("g1") :: number
			local c1 = Board.algebraicToSquare("c1") :: number

			local ks = MoveGen.findLegalMove(clearBoard, e1, g1, nil)
			local qs = MoveGen.findLegalMove(clearBoard, e1, c1, nil)
			assert(ks ~= nil and ks.isCastleKingSide, "Expected White king-side castling")
			assert(qs ~= nil and qs.isCastleQueenSide, "Expected White queen-side castling")

			Board.applyMoveUnchecked(clearBoard, ks :: any)
			local f1Piece = clearBoard.squares[Board.algebraicToSquare("f1") :: number]
			assert(f1Piece ~= nil and f1Piece.pieceType == "Rook", "Rook should relocate to f1")

			-- Black rook attacks f1 -> king-side castling must be blocked
			local attackedBoard = Board.fromFEN("4kr2/8/8/8/8/8/8/R3K2R w KQ - 0 1")
			local blockedKs = MoveGen.findLegalMove(attackedBoard, e1, g1, nil)
			assert(blockedKs == nil, "Cannot castle through attacked f1 square")
		end,
	},
	{
		name = "En passant capture removes adjacent pawn and respects discovered pins",
		fn = function()
			local board = Board.fromFEN("4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 1")
			local e5 = Board.algebraicToSquare("e5") :: number
			local d6 = Board.algebraicToSquare("d6") :: number
			local d5 = Board.algebraicToSquare("d5") :: number

			local epMove = MoveGen.findLegalMove(board, e5, d6, nil)
			assert(
				epMove ~= nil and epMove.isEnPassant and epMove.isCapture,
				"Expected en passant move"
			)
			Board.applyMoveUnchecked(board, epMove :: any)
			assert(board.squares[d5] == nil, "Captured en passant pawn on d5 should be removed")
			assert(
				board.squares[d6] ~= nil and board.squares[d6].color == "White",
				"White pawn on d6"
			)

			-- Horizontal pin: White King on a5, White Pawn e5, Black Pawn d5, Black Rook h5 -> ep exposes check!
			local pinnedEp = Board.fromFEN("4k3/8/8/K2pP2r/8/8/8/8 w - d6 0 1")
			local illegalEp = MoveGen.findLegalMove(pinnedEp, e5, d6, nil)
			assert(illegalEp == nil, "Horizontal discovered-check en passant must be illegal")
		end,
	},
	{
		name = "Pawn promotion supports Queen and Knight underpromotion",
		fn = function()
			local board = Board.fromFEN("4k3/P7/8/8/8/8/8/4K3 w - - 0 1")
			local a7 = Board.algebraicToSquare("a7") :: number
			local a8 = Board.algebraicToSquare("a8") :: number

			local knightPromo = MoveGen.findLegalMove(board, a7, a8, "Knight")
			local queenPromo = MoveGen.findLegalMove(board, a7, a8, "Queen")
			assert(knightPromo ~= nil, "Expected Knight underpromotion option")
			assert(queenPromo ~= nil, "Expected Queen promotion option")

			Board.applyMoveUnchecked(board, knightPromo :: any)
			local promoted = board.squares[a8]
			assert(
				promoted ~= nil and promoted.pieceType == "Knight",
				"Pawn should promote to Knight"
			)
		end,
	},
	{
		name = "Detects Fool's Mate checkmate and classic stalemate",
		fn = function()
			local mateBoard =
				Board.fromFEN("rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3")
			local status, winner = MoveGen.getGameStatus(mateBoard)
			assert(
				status == "Checkmate" and winner == "Black",
				`Expected Black Checkmate, got {status}`
			)

			local staleBoard = Board.fromFEN("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
			local sStatus, sWinner = MoveGen.getGameStatus(staleBoard)
			assert(sStatus == "Stalemate" and sWinner == nil, `Expected Stalemate, got {sStatus}`)
		end,
	},
	{
		name = "Classical Repel applies +1 Fatigue and 1-turn repeat capture immunity",
		fn = function()
			local board = Board.fromFEN("4k3/8/8/3p4/8/2N5/8/4K3 w - - 0 1")
			local c3 = Board.algebraicToSquare("c3") :: number
			local d5 = Board.algebraicToSquare("d5") :: number

			local capMove = MoveGen.findLegalMove(board, c3, d5, nil)
			assert(capMove ~= nil and capMove.isCapture, "Knight capture should be legal")

			Board.applyRepelledCapture(board, capMove :: any)
			local survivingPawn = board.squares[d5]
			assert(
				survivingPawn ~= nil and survivingPawn.fatigue == 1,
				"Defender should gain +1 Fatigue"
			)
			assert(board.turn == "Black", "Turn passes to Black after repelled capture")

			-- Black plays a quiet King move (e8 -> d8)
			local e8 = Board.algebraicToSquare("e8") :: number
			local d8 = Board.algebraicToSquare("d8") :: number
			local blackQuiet = MoveGen.findLegalMove(board, e8, d8, nil)
			assert(blackQuiet ~= nil, "Black King quiet move should be legal")
			Board.applyMoveUnchecked(board, blackQuiet :: any)

			-- Now on White's immediate next turn, that exact Knight -> Pawn capture is on 1-turn cooldown!
			local immediateRetry = MoveGen.findLegalMove(board, c3, d5, nil)
			assert(
				immediateRetry == nil,
				"Immediate repeat capture by same piece should be blocked for 1 turn"
			)
		end,
	},
}

return specs
