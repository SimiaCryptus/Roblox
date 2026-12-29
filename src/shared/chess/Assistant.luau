--!strict

local Types = require("../Types")
local Board = require("./Board")
local MoveGen = require("./MoveGen")
local MoveExplainer = require("./MoveExplainer")

type Color = Types.Color
type Piece = Types.Piece
type PieceType = Types.PieceType
type Move = Types.Move
type BoardState = Types.BoardState
type AssistantTier = Types.AssistantTier
type DifficultyTier = Types.DifficultyTier
type CaptureMode = Types.CaptureMode
type AssistantWarning = Types.AssistantWarning
type AssistantSuggestion = Types.AssistantSuggestion

export type HybridEvalContext = {
	attackerObbyWinRate: number?,
	defenderObbyWinRate: number?,
	handicapDelta: number?,
	captureMode: CaptureMode?,
}

local Assistant = {}

-- Compact rank/file bonus helpers for fast positional evaluation (from White's perspective, rank 1..8)
local CENTER_FILE_BONUS = { -12, -4, 6, 14, 14, 6, -4, -12 }
local CENTER_RANK_BONUS = { -14, -4, 8, 14, 14, 10, 0, -12 }

-- Asymmetric class matchup advantage when `attacker` picks their home signature obby against `defender`
local CLASS_TERRAIN_EDGE: { [PieceType]: { [PieceType]: number } } = {
	Pawn = { Pawn = 0.00, Knight = -0.04, Bishop = 0.01, Rook = 0.06, Queen = -0.08, King = 0.06 },
	Knight = { Pawn = 0.06, Knight = 0.00, Bishop = 0.05, Rook = 0.14, Queen = -0.03, King = 0.12 },
	Bishop = { Pawn = 0.05, Knight = 0.03, Bishop = 0.00, Rook = 0.11, Queen = -0.04, King = 0.09 },
	Rook = { Pawn = 0.09, Knight = 0.08, Bishop = 0.10, Rook = 0.00, Queen = -0.02, King = 0.08 },
	Queen = { Pawn = 0.12, Knight = 0.07, Bishop = 0.08, Rook = 0.09, Queen = 0.00, King = 0.12 },
	King = { Pawn = -0.02, Knight = -0.05, Bishop = -0.04, Rook = 0.02, Queen = -0.10, King = 0.00 },
}

function Assistant.estimateCaptureWinProbability(
	attacker: Piece,
	defender: Piece,
	ctx: HybridEvalContext?
): number
	-- Base 50% + 7% home-turf draft advantage because the attacker chooses the obby course
	local prob = 0.57
	local edgeRow = CLASS_TERRAIN_EDGE[attacker.pieceType]
	if edgeRow ~= nil then
		prob += (edgeRow[defender.pieceType] or 0)
	end

	-- Mirror-match rule: defending same-type piece suffers a random debuff
	if attacker.pieceType == defender.pieceType then
		prob += 0.09
	end

	-- Fatigue stacks reduce stats by 5% per stack
	prob += (defender.fatigue - attacker.fatigue) * 0.055

	if ctx ~= nil then
		local atkRate = ctx.attackerObbyWinRate or 0.5
		local defRate = ctx.defenderObbyWinRate or 0.5
		prob += (atkRate - defRate) * 0.35
		prob += (ctx.handicapDelta or 0) * 0.055
	end

	return math.clamp(prob, 0.12, 0.92)
end

local function piecePositionalScore(piece: Piece, sq: number): number
	local file, rank = Board.fromSquare(sq)
	local relRank = if piece.color == "White" then rank else (9 - rank)
	local base = Types.PIECE_VALUES[piece.pieceType]
	local bonus = 0

	if piece.pieceType == "Pawn" then
		bonus = (relRank - 2) * 11 + math.max(0, CENTER_FILE_BONUS[file])
		if relRank == 7 then
			bonus += 35
		end
	elseif piece.pieceType == "Knight" then
		bonus = CENTER_FILE_BONUS[file] + CENTER_RANK_BONUS[relRank]
	elseif piece.pieceType == "Bishop" then
		bonus = math.floor((CENTER_FILE_BONUS[file] + CENTER_RANK_BONUS[relRank]) * 0.7)
	elseif piece.pieceType == "Rook" then
		if relRank == 7 then
			bonus += 24
		end
		if file == 4 or file == 5 then
			bonus += 8
		end
	elseif piece.pieceType == "Queen" then
		bonus = math.floor((CENTER_FILE_BONUS[file] + CENTER_RANK_BONUS[relRank]) * 0.35)
	elseif piece.pieceType == "King" then
		if relRank == 1 and (file == 7 or file == 3) then
			bonus += 26
		elseif relRank > 2 then
			bonus -= 22
		end
	end

	-- Fatigued pieces are slightly easier targets in future obbies
	bonus -= piece.fatigue * 14
	return base + bonus
end

function Assistant.evaluateBoard(board: BoardState, perspective: Color): number
	local score = 0
	for sq = 1, 64 do
		local p = board.squares[sq]
		if p ~= nil then
			local val = piecePositionalScore(p, sq)
			if p.color == perspective then
				score += val
			else
				score -= val
			end
		end
	end
	return score
end

local function moveOrderingScore(board: BoardState, move: Move): number
	local score = 0
	if move.isCapture then
		local attacker = board.squares[move.from]
		local capSq = Board.getCapturedSquareForMove(board, move)
		local victim = if capSq ~= nil then board.squares[capSq] else nil
		local atkVal = if attacker then Types.PIECE_VALUES[attacker.pieceType] else 100
		local vicVal = if victim then Types.PIECE_VALUES[victim.pieceType] else 100
		score += 10000 + (vicVal * 10 - atkVal)
	end
	if move.promotion ~= nil then
		score += 8000 + Types.PIECE_VALUES[move.promotion]
	end
	if move.isCastleKingSide or move.isCastleQueenSide then
		score += 400
	end
	return score
end

local function sortMovesForSearch(board: BoardState, moves: { Move })
	table.sort(moves, function(a: Move, b: Move): boolean
		return moveOrderingScore(board, a) > moveOrderingScore(board, b)
	end)
end

local function negamax(board: BoardState, depth: number, alpha: number, beta: number): number
	local whiteKing = Board.findKingSquare(board, "White")
	local blackKing = Board.findKingSquare(board, "Black")
	if whiteKing == nil then
		return if board.turn == "White" then -19000 - depth * 100 else 19000 + depth * 100
	end
	if blackKing == nil then
		return if board.turn == "Black" then -19000 - depth * 100 else 19000 + depth * 100
	end

	if depth <= 0 then
		return Assistant.evaluateBoard(board, board.turn)
	end

	local legal = MoveGen.generateLegalMoves(board, board.turn)
	if #legal == 0 then
		if MoveGen.isInCheck(board, board.turn) then
			return -18000 - depth * 100
		end
		return 0
	end

	sortMovesForSearch(board, legal)

	local best = -1000000
	local curAlpha = alpha
	for _, move in legal do
		local nextBoard = Board.clone(board)
		Board.applyMoveUnchecked(nextBoard, move)
		local val = -negamax(nextBoard, depth - 1, -beta, -curAlpha)
		if val > best then
			best = val
		end
		if val > curAlpha then
			curAlpha = val
		end
		if curAlpha >= beta then
			break
		end
	end
	return best
end

local function findLeastValuableAttackerMove(
	board: BoardState,
	attackerColor: Color,
	targetSquare: number
): (Move?, Piece?)
	local replies = MoveGen.generateLegalMoves(board, attackerColor)
	local bestMove: Move? = nil
	local bestPiece: Piece? = nil
	local bestValue = 999999

	for _, reply in replies do
		if reply.isCapture then
			local capSq = Board.getCapturedSquareForMove(board, reply)
			if capSq == targetSquare then
				local p = board.squares[reply.from]
				if p ~= nil and Types.PIECE_VALUES[p.pieceType] < bestValue then
					bestValue = Types.PIECE_VALUES[p.pieceType]
					bestMove = reply
					bestPiece = p
				end
			end
		end
	end

	return bestMove, bestPiece
end

function Assistant.inspectCandidateMove(
	board: BoardState,
	move: Move,
	tier: AssistantTier,
	ctx: HybridEvalContext?
): AssistantWarning?
	if tier == "Off" then
		return nil
	end

	local moverColor = board.turn
	local enemyColor = Types.oppositeColor(moverColor)
	local movingPiece = board.squares[move.from]
	if movingPiece == nil then
		return nil
	end

	-- Hybrid warning: capturing out of check when a safe non-capture escape exists
	if tier == "Strategist" and move.isCapture and MoveGen.isInCheck(board, moverColor) then
		local allLegal = MoveGen.generateLegalMoves(board, moverColor)
		local hasQuietEscape = false
		for _, m in allLegal do
			if not m.isCapture then
				hasQuietEscape = true
				break
			end
		end
		if hasQuietEscape then
			return {
				severity = "Danger",
				tag = "RiskyCheckCapture",
				message = "High-stakes gamble! Capturing out of Check requires winning the obby—if you lose the race, you lose the game. A safe non-capture King escape is available.",
				punishFrom = nil,
				punishTo = nil,
			}
		end
	end

	local afterBoard = Board.clone(board)
	Board.applyMoveUnchecked(afterBoard, move)

	-- 1. Check if this move allows immediate Checkmate-in-1
	local enemyReplies = MoveGen.generateLegalMoves(afterBoard, enemyColor)
	for _, reply in enemyReplies do
		local afterReply = Board.clone(afterBoard)
		Board.applyMoveUnchecked(afterReply, reply)
		local status, winner = MoveGen.getGameStatus(afterReply)
		if status == "Checkmate" and winner == enemyColor then
			return {
				severity = "Critical",
				tag = "MateThreat",
				message = `Blunder alert! Playing {MoveGen.formatMoveShort(board, move)} allows immediate Checkmate ({MoveGen.formatMoveShort(
					afterBoard,
					reply
				)}).`,
				punishFrom = reply.from,
				punishTo = reply.to,
			}
		end
	end

	-- 2. Check if any valuable friendly piece (>= Knight/Bishop, or moved piece) is left hanging or losing badly
	local worstLoss = 0
	local worstVictim: Piece? = nil
	local worstVictimSq: number? = nil
	local worstPunishMove: Move? = nil
	local worstAttacker: Piece? = nil

	for sq = 1, 64 do
		local friendly = afterBoard.squares[sq]
		if friendly ~= nil and friendly.color == moverColor and friendly.pieceType ~= "King" then
			local friendlyVal = Types.PIECE_VALUES[friendly.pieceType]
			local punishMove, enemyAttacker =
				findLeastValuableAttackerMove(afterBoard, enemyColor, sq)
			if punishMove ~= nil and enemyAttacker ~= nil then
				local isDefended = MoveGen.isSquareAttacked(afterBoard, sq, moverColor)
				local enemyVal = Types.PIECE_VALUES[enemyAttacker.pieceType]
				local expectedLoss = 0
				if not isDefended then
					expectedLoss = friendlyVal
				elseif friendlyVal - enemyVal >= 170 then
					expectedLoss = friendlyVal - enemyVal
				end

				-- Ignore sacrifices where our capture already won >= the threatened piece
				if sq == move.to and move.isCapture then
					local origCapSq = Board.getCapturedSquareForMove(board, move)
					local capturedOrig = if origCapSq ~= nil then board.squares[origCapSq] else nil
					if capturedOrig ~= nil then
						expectedLoss -= Types.PIECE_VALUES[capturedOrig.pieceType]
					end
				end

				if expectedLoss >= 180 and expectedLoss > worstLoss then
					worstLoss = expectedLoss
					worstVictim = friendly
					worstVictimSq = sq
					worstPunishMove = punishMove
					worstAttacker = enemyAttacker
				end
			end
		end
	end

	if
		worstVictim ~= nil
		and worstVictimSq ~= nil
		and worstPunishMove ~= nil
		and worstAttacker ~= nil
	then
		local severity: "Caution" | "Danger" = if worstLoss >= 450 then "Danger" else "Caution"
		local sqName = Board.squareToAlgebraic(worstVictimSq)
		return {
			severity = severity,
			tag = "HangingPiece",
			message = `Heads up! After {MoveGen.formatMoveShort(board, move)}, their {worstAttacker.pieceType} can attack your {worstVictim.pieceType} on {sqName}.`,
			punishFrom = worstPunishMove.from,
			punishTo = worstPunishMove.to,
		}
	end

	-- 3. Strategist warning when initiating a terrible expected-value capture in ArchonBlitz mode
	if
		tier == "Strategist"
		and move.isCapture
		and ctx ~= nil
		and ctx.captureMode == "ArchonBlitz"
	then
		local capSq = Board.getCapturedSquareForMove(board, move)
		local defender = if capSq ~= nil then board.squares[capSq] else nil
		if defender ~= nil then
			local pWin = Assistant.estimateCaptureWinProbability(movingPiece, defender, ctx)
			local atkVal = Types.PIECE_VALUES[movingPiece.pieceType]
			local defVal = Types.PIECE_VALUES[defender.pieceType]
			local ev = pWin * defVal - (1 - pWin) * atkVal
			if ev < -120 then
				return {
					severity = "Caution",
					tag = "NegativeObbyEV",
					message = `Risky Archon trade! Risking your {movingPiece.pieceType} against a {defender.pieceType} has negative expected value ({math.round(
						pWin * 100
					)}% win odds).`,
					punishFrom = nil,
					punishTo = nil,
				}
			end
		end
	end

	return nil
end

function Assistant.getSuggestions(
	board: BoardState,
	tier: AssistantTier,
	maxCount: number?,
	ctx: HybridEvalContext?
): { AssistantSuggestion }
	if tier == "Off" or tier == "Guardian" then
		return {}
	end

	local limit = maxCount or 3
	local legal = MoveGen.generateLegalMoves(board, board.turn)
	if #legal == 0 then
		return {}
	end

	local isStrategist = (tier == "Strategist")
	type ScoredEntry = {
		move: Move,
		afterBoard: BoardState,
		score: number,
		obbyProb: number?,
		expectedGain: number?,
	}
	local scored: { ScoredEntry } = {}

	for _, move in legal do
		local nextBoard = Board.clone(board)
		Board.applyMoveUnchecked(nextBoard, move)
		-- Depth-2 reply search (3 plies total) gives fast tactical awareness (<5ms)
		local score = -negamax(nextBoard, 2, -1000000, 1000000)

		local obbyProb: number? = nil
		local expectedGain: number? = nil

		if move.isCapture then
			local attacker = board.squares[move.from]
			local capSq = Board.getCapturedSquareForMove(board, move)
			local defender = if capSq ~= nil then board.squares[capSq] else nil
			if attacker ~= nil and defender ~= nil then
				local pWin = Assistant.estimateCaptureWinProbability(attacker, defender, ctx)
				obbyProb = pWin
				local defVal = Types.PIECE_VALUES[defender.pieceType]
				local atkVal = Types.PIECE_VALUES[attacker.pieceType]
				local failCost = if ctx ~= nil and ctx.captureMode == "ArchonBlitz"
					then atkVal
					else 35
				expectedGain = pWin * defVal - (1 - pWin) * failCost

				if isStrategist then
					-- Adjust deterministic capture evaluation by actual obby win probability
					score -= math.round((1 - pWin) * (defVal + failCost))
				end
			end
		end

		table.insert(scored, {
			move = move,
			afterBoard = nextBoard,
			score = score,
			obbyProb = obbyProb,
			expectedGain = expectedGain,
		})
	end

	table.sort(scored, function(a: ScoredEntry, b: ScoredEntry): boolean
		return a.score > b.score
	end)

	local out: { AssistantSuggestion } = {}
	for i = 1, math.min(limit, #scored) do
		local entry = scored[i]
		local tag, explanation = MoveExplainer.explainSuggestion(
			board,
			entry.move,
			entry.afterBoard,
			entry.obbyProb,
			isStrategist
		)
		table.insert(out, {
			move = entry.move,
			score = entry.score,
			tag = tag,
			explanation = explanation,
			obbyWinProbability = entry.obbyProb,
			expectedMaterialGain = entry.expectedGain,
		})
	end

	return out
end

function Assistant.chooseBotMove(
	board: BoardState,
	skill: DifficultyTier,
	ctx: HybridEvalContext?,
	randInt: ((number, number) -> number)?
): Move?
	local legal = MoveGen.generateLegalMoves(board, board.turn)
	if #legal == 0 then
		return nil
	end

	local suggestions = Assistant.getSuggestions(board, "Strategist", #legal, ctx)
	if #suggestions == 0 then
		return legal[1]
	end

	local picker = randInt or math.random

	if skill == "Master" then
		return suggestions[1].move
	elseif skill == "Standard" then
		local topPool = math.min(2, #suggestions)
		if topPool == 2 and (suggestions[1].score - suggestions[2].score) <= 45 then
			local pick = picker(1, 2)
			return suggestions[pick].move
		end
		return suggestions[1].move
	else
		-- Casual bot occasionally plays among top 4 natural moves unless #1 is Checkmate
		if suggestions[1].tag == "Checkmate" then
			return suggestions[1].move
		end
		local topPool = math.min(4, #suggestions)
		local pick = picker(1, topPool)
		return suggestions[pick].move
	end
end

return Assistant
