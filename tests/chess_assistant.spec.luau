--!strict

local Board = require("../src/shared/chess/Board")
local MoveGen = require("../src/shared/chess/MoveGen")
local Assistant = require("../src/shared/chess/Assistant")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local specs: { TestCase } = {
	{
		name = "Guardian warns when walking Queen onto a Pawn-defended square",
		fn = function()
			local board = Board.fromFEN("4k3/8/3p4/8/4Q3/8/8/4K3 w - - 0 1")
			local e4 = Board.algebraicToSquare("e4") :: number
			local e5 = Board.algebraicToSquare("e5") :: number
			local blunder = MoveGen.findLegalMove(board, e4, e5, nil)
			assert(blunder ~= nil, "Qe5 should be a legal move")

			local warning = Assistant.inspectCandidateMove(board, blunder :: any, "Guardian", nil)
			assert(warning ~= nil, "Guardian must warn about hanging Queen on e5")
			assert(
				warning.tag == "HangingPiece",
				`Expected HangingPiece warning, got {warning.tag}`
			)
		end,
	},
	{
		name = "Guardian fires Critical MateThreat warning when allowing mate-in-1",
		fn = function()
			-- White King on g1 trapped behind pawns f2/g2/h2, Black Rook on e8 ready for Re1# if White moves Rook off a1
			local board = Board.fromFEN("4r1k1/8/8/8/8/8/5PPP/R5K1 w - - 0 1")
			local a1 = Board.algebraicToSquare("a1") :: number
			local a4 = Board.algebraicToSquare("a4") :: number
			local fatalMove = MoveGen.findLegalMove(board, a1, a4, nil)
			assert(fatalMove ~= nil, "Ra4 should be legal")

			local warning = Assistant.inspectCandidateMove(board, fatalMove :: any, "Guardian", nil)
			assert(
				warning ~= nil and warning.tag == "MateThreat",
				"Expected Critical MateThreat alert"
			)
			assert(warning.severity == "Critical", "Expected Critical severity")
		end,
	},
	{
		name = "Strategist warns about risky obby capture out of Check when quiet escape exists",
		fn = function()
			-- Black Rook on e4 checks White King on e1; White Knight on c3 could capture Re4, OR King can step to d1/f1
			local board = Board.fromFEN("4k3/8/8/8/4r3/2N5/8/4K3 w - - 0 1")
			local c3 = Board.algebraicToSquare("c3") :: number
			local e4 = Board.algebraicToSquare("e4") :: number
			local riskyCapture = MoveGen.findLegalMove(board, c3, e4, nil)
			assert(riskyCapture ~= nil, "Nxe4 should be legal")

			local warning =
				Assistant.inspectCandidateMove(board, riskyCapture :: any, "Strategist", nil)
			assert(
				warning ~= nil and warning.tag == "RiskyCheckCapture",
				"Strategist should warn that losing an obby while in Check loses the match"
			)
		end,
	},
	{
		name = "Strategist boosts capture odds for mirror-match debuffs and defender fatigue",
		fn = function()
			local knightA = {
				id = 1,
				pieceType = "Knight" :: "Knight",
				color = "White" :: "White",
				fatigue = 0,
				hasMoved = true,
			}
			local freshBishop = {
				id = 2,
				pieceType = "Bishop" :: "Bishop",
				color = "Black" :: "Black",
				fatigue = 0,
				hasMoved = true,
			}
			local mirrorKnight = {
				id = 3,
				pieceType = "Knight" :: "Knight",
				color = "Black" :: "Black",
				fatigue = 0,
				hasMoved = true,
			}
			local tiredRook = {
				id = 4,
				pieceType = "Rook" :: "Rook",
				color = "Black" :: "Black",
				fatigue = 3,
				hasMoved = true,
			}

			local pBase = Assistant.estimateCaptureWinProbability(knightA, freshBishop, nil)
			local pMirror = Assistant.estimateCaptureWinProbability(knightA, mirrorKnight, nil)
			local pTiredRook = Assistant.estimateCaptureWinProbability(knightA, tiredRook, nil)

			assert(
				pMirror > pBase,
				"Mirror-match debuff should give higher win odds than neutral matchup"
			)
			assert(
				pTiredRook > 0.75,
				`Knight vs 3-Fatigue Rook on Vertical Vaults should exceed 75%, got {pTiredRook}`
			)
		end,
	},
	{
		name = "Tactical Coach finds mate-in-1 as top suggestion",
		fn = function()
			local board = Board.fromFEN("6k1/5ppp/8/8/8/8/5PPP/4R1K1 w - - 0 1")
			local suggestions = Assistant.getSuggestions(board, "Coach", 3, nil)
			assert(#suggestions >= 1, "Expected coach suggestions")
			local top = suggestions[1]
			assert(top.tag == "Checkmate", `Expected top move to be Checkmate, got {top.tag}`)
		end,
	},
}

return specs
