--!strict

local Board = require("../src/shared/chess/Board")
local HandshakeState = require("../src/shared/match/HandshakeState")
local MatchMachine = require("../src/shared/match/MatchMachine")
local CourseCatalog = require("../src/shared/obby/CourseCatalog")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local specs: { TestCase } = {
	{
		name = "Pre-match handshake resets mutual Ready whenever either player edits settings",
		fn = function()
			local hs = HandshakeState.newDefault(false)
			HandshakeState.setPlayerReady(hs, "White", true)
			HandshakeState.setPlayerReady(hs, "Black", true)
			assert(HandshakeState.areBothReady(hs), "Both players should be ready")

			-- Changing handicap must unready both players so no sneaky last-second edits happen
			HandshakeState.setHandicapTier(hs, "White", 2)
			assert(
				not hs.whiteReady and not hs.blackReady,
				"Editing handicap must reset both ready flags"
			)
		end,
	},
	{
		name = "Mirror capture rolls defender debuff, enters ObbyDraft, and resolves win/repel cleanly",
		fn = function()
			local ctx = MatchMachine.new(false)
			HandshakeState.setPlayerReady(ctx.handshake, "White", true)
			HandshakeState.setPlayerReady(ctx.handshake, "Black", true)

			-- Scandinavian opening setup: White e4, Black d5 -> White exd5 (Pawn vs Pawn mirror match!)
			local started = MatchMachine.startMatchIfReady(
				ctx,
				"rnbqkbnr/ppp1pppp/8/3p4/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2"
			)
			assert(started, "Match should start once both players are ready")

			local e4 = Board.algebraicToSquare("e4") :: number
			local d5 = Board.algebraicToSquare("d5") :: number
			local pawnCourses = CourseCatalog.getCourseIdsForClass("Pawn")

			local ok =
				MatchMachine.submitChessMove(ctx, "White", e4, d5, nil, pawnCourses, "FrostSoles")
			assert(
				ok and ctx.phase == "ObbyDraft",
				"Capture should pause chess and enter ObbyDraft"
			)
			assert(ctx.pendingCapture ~= nil, "PendingCapture must exist")
			assert(ctx.pendingCapture.isMirrorMatch, "Pawn vs Pawn must flag isMirrorMatch")
			assert(
				ctx.pendingCapture.rolledDebuff == "FrostSoles",
				"Defender debuff must be recorded"
			)

			local draftOk = MatchMachine.selectDraftCourse(ctx, "White", "pawn_fading_causeway")
			assert(
				draftOk and ctx.phase == "ObbyRace",
				"Attacker course pick transitions to ObbyRace"
			)

			-- Defender (Black) wins the obby -> Classical Repel bounces White pawn back to e4!
			MatchMachine.resolveObbyDuel(ctx, "Black")
			assert(ctx.phase == "ChessTurn" and ctx.board.turn == "Black", "Turn passes to Black")
			assert(
				ctx.board.squares[e4] ~= nil and ctx.board.squares[e4].color == "White",
				"White pawn bounced back"
			)
			assert(
				ctx.board.squares[d5] ~= nil and ctx.board.squares[d5].fatigue == 1,
				"Black pawn has +1 Fatigue"
			)
		end,
	},
	{
		name = "Failing an obby when capturing out of Check triggers FailedCheckEscape defeat",
		fn = function()
			local ctx = MatchMachine.new(true)
			HandshakeState.setPlayerReady(ctx.handshake, "White", true)
			-- Black Rook on e4 checks White King on e1; White Knight on c3 attempts Nxe4
			MatchMachine.startMatchIfReady(ctx, "4k3/8/8/8/4r3/2N5/8/4K3 w - - 0 1")

			local c3 = Board.algebraicToSquare("c3") :: number
			local e4 = Board.algebraicToSquare("e4") :: number
			local knightCourses = CourseCatalog.getCourseIdsForClass("Knight")

			local ok = MatchMachine.submitChessMove(ctx, "White", c3, e4, nil, knightCourses, nil)
			assert(
				ok and ctx.pendingCapture ~= nil and ctx.pendingCapture.wasInCheck,
				"Should record wasInCheck"
			)

			MatchMachine.lockDraftAndBeginRace(ctx)
			-- White loses the obby -> King remains in check after spending turn -> Black wins!
			MatchMachine.resolveObbyDuel(ctx, "Black")
			assert(ctx.phase == "MatchOver", "Match must end when check-escape capture fails")
			assert(
				ctx.status == "FailedCheckEscape" and ctx.winner == "Black",
				"Black wins via FailedCheckEscape"
			)
		end,
	},
}

return specs
