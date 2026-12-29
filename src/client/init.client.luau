--!strict

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)
local Board = require(ReplicatedStorage.Shared.chess.Board)
local Assistant = require(ReplicatedStorage.Shared.chess.Assistant)

local BoardView = require(script.BoardView)
local ObbyController = require(script.ObbyController)
local HandshakeModal = require(script.ui.HandshakeModal)
local ChessHud = require(script.ui.ChessHud)
local ObbyHud = require(script.ui.ObbyHud)

type Color = Types.Color
type PieceType = Types.PieceType
type Move = Types.Move
type BoardState = Types.BoardState
type AssistantTier = Types.AssistantTier
type ClientActionPayload = NetProtocol.ClientActionPayload
type ServerStateSnapshot = NetProtocol.ServerStateSnapshot
type RaceUpdatePayload = NetProtocol.RaceUpdatePayload

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotesFolder = ReplicatedStorage:WaitForChild(NetProtocol.REMOTES_FOLDER_NAME)
local clientActionEvent = remotesFolder:WaitForChild(NetProtocol.CLIENT_ACTION_EVENT) :: RemoteEvent
local serverStateEvent = remotesFolder:WaitForChild(NetProtocol.SERVER_STATE_EVENT) :: RemoteEvent
local raceUpdateEvent = remotesFolder:WaitForChild(NetProtocol.RACE_UPDATE_EVENT) :: RemoteEvent

local function sendAction(payload: ClientActionPayload)
	clientActionEvent:FireServer(payload)
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "ObbyChessGui"
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = playerGui

local latestState: ServerStateSnapshot? = nil
local localBoard: BoardState = Board.newStandard()
local localSquaresMap: { [number]: Types.Piece? } = {}
local selectedSquare: number? = nil

local function getLocalSeatColor(state: ServerStateSnapshot): Color?
	if state.whiteUserId == localPlayer.UserId then
		return "White"
	elseif state.blackUserId == localPlayer.UserId then
		return "Black"
	end
	return nil
end

local function getLocalAssistantTier(state: ServerStateSnapshot, seatColor: Color?): AssistantTier
	if seatColor == "Black" then
		return state.handshake.rules.blackConfig.assistantTier
	end
	return state.handshake.rules.whiteConfig.assistantTier
end

local function buildHybridContext(
	state: ServerStateSnapshot,
	moverColor: Color
): Assistant.HybridEvalContext
	local atkStats = if moverColor == "White" then state.telemetry.white else state.telemetry.black
	local defStats = if moverColor == "White" then state.telemetry.black else state.telemetry.white

	local atkRate = if atkStats.obbyAttempts > 0
		then (atkStats.obbyWins + 2) / (atkStats.obbyAttempts + 4)
		else 0.5
	local defRate = if defStats.obbyAttempts > 0
		then (defStats.obbyWins + 2) / (defStats.obbyAttempts + 4)
		else 0.5

	local rules = state.handshake.rules
	local hcDelta = if moverColor == "White"
		then (rules.whiteConfig.handicapTier - rules.blackConfig.handicapTier)
		else (rules.blackConfig.handicapTier - rules.whiteConfig.handicapTier)

	return {
		attackerObbyWinRate = atkRate,
		defenderObbyWinRate = defRate,
		handicapDelta = hcDelta,
		captureMode = rules.captureMode,
	}
end

local onSquareClickedBridge: (square: number) -> () = function(_square: number) end
local onRequestAdviceBridge: () -> () = function() end
local onPickSuggestionBridge: (move: Move) -> () = function(_move: Move) end

local boardView = BoardView.new(function(sq: number)
	onSquareClickedBridge(sq)
end)
local obbyController = ObbyController.new()
local handshakeModal = HandshakeModal.new(screenGui, sendAction)

local chessHud = ChessHud.new(screenGui, {
	onToggleCamera = function(): boolean
		return boardView.toggleBoardCamera()
	end,
	onResign = function()
		sendAction({ kind = "RequestResign" })
	end,
	onReturnToLobby = function()
		sendAction({ kind = "ReturnToLobby" })
	end,
	onRequestAdvice = function()
		onRequestAdviceBridge()
	end,
	onPickSuggestion = function(move: Move)
		onPickSuggestionBridge(move)
	end,
})

local function getMovesFromSquare(state: ServerStateSnapshot, sq: number): { Move }
	local out: { Move } = {}
	for _, m in state.legalMoves do
		if m.from == sq then
			table.insert(out, m)
		end
	end
	return out
end

local function commitMoveWithOptionalPromo(move: Move)
	selectedSquare = nil
	boardView.showSelectionAndMoves(nil, {})
	boardView.setArrows({})

	if move.promotion ~= nil then
		chessHud.promptPromotion(function(chosenPromo: PieceType)
			sendAction({
				kind = "SubmitChessMove",
				from = move.from,
				to = move.to,
				promotion = chosenPromo,
			})
		end)
	else
		sendAction({
			kind = "SubmitChessMove",
			from = move.from,
			to = move.to,
			promotion = nil,
		})
	end
end

local function attemptExecuteCandidateMove(state: ServerStateSnapshot, move: Move)
	local myColor = getLocalSeatColor(state)
	local tier = getLocalAssistantTier(state, myColor)
	local hybridCtx = buildHybridContext(state, state.turn)

	local warning = Assistant.inspectCandidateMove(localBoard, move, tier, hybridCtx)
	if warning ~= nil then
		if warning.punishFrom ~= nil and warning.punishTo ~= nil then
			boardView.setArrows({
				{
					from = warning.punishFrom,
					to = warning.punishTo,
					color = Color3.fromRGB(255, 76, 86),
				},
			})
		end
		chessHud.promptWarning(warning, function()
			commitMoveWithOptionalPromo(move)
		end, function()
			boardView.setArrows({})
		end)
		return
	end

	commitMoveWithOptionalPromo(move)
end

onSquareClickedBridge = function(square: number)
	local state = latestState
	if state == nil or state.phase ~= "ChessTurn" then
		return
	end
	local myColor = getLocalSeatColor(state)
	if myColor == nil or state.turn ~= myColor then
		return
	end

	if selectedSquare ~= nil then
		for _, m in state.legalMoves do
			if m.from == selectedSquare and m.to == square then
				if m.promotion == nil or m.promotion == "Queen" then
					attemptExecuteCandidateMove(state, m)
					return
				end
			end
		end
	end

	local clickedPiece = localSquaresMap[square]
	if clickedPiece ~= nil and clickedPiece.color == myColor then
		selectedSquare = square
		local moves = getMovesFromSquare(state, square)
		boardView.showSelectionAndMoves(square, moves)
	else
		selectedSquare = nil
		boardView.showSelectionAndMoves(nil, {})
	end
end

onRequestAdviceBridge = function()
	local state = latestState
	if state == nil or state.phase ~= "ChessTurn" then
		return
	end
	local myColor = getLocalSeatColor(state)
	local tier = getLocalAssistantTier(state, myColor)
	local suggestions =
		Assistant.getSuggestions(localBoard, tier, 3, buildHybridContext(state, state.turn))
	chessHud.displaySuggestions(localBoard, suggestions)
	boardView.showSuggestionArrows(suggestions)
end

onPickSuggestionBridge = function(move: Move)
	local state = latestState
	if state == nil or state.phase ~= "ChessTurn" then
		return
	end
	local myColor = getLocalSeatColor(state)
	if myColor == state.turn then
		selectedSquare = move.from
		boardView.showSelectionAndMoves(move.from, getMovesFromSquare(state, move.from))
		attemptExecuteCandidateMove(state, move)
	end
end

local obbyHud = ObbyHud.new(screenGui, function(courseId: string)
	sendAction({
		kind = "SelectCourse",
		courseId = courseId,
	})
end)

-- Optional `C` hotkey to toggle between Tactical Board Camera and Free Plaza Walk Camera
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if
		input.KeyCode == Enum.KeyCode.C
		and latestState ~= nil
		and latestState.phase ~= "ObbyRace"
	then
		boardView.toggleBoardCamera()
	end
end)

serverStateEvent.OnClientEvent:Connect(function(rawState: unknown)
	if type(rawState) ~= "table" then
		return
	end
	local state = rawState :: ServerStateSnapshot
	latestState = state

	-- Reconstruct localBoard from FEN + dense pieces array (immune to RemoteEvent sparse array truncation)
	local parsed = Board.fromFEN(state.fen)
	local rebuiltSquares: { [number]: Types.Piece? } = {}
	for _, entry in state.pieces do
		local serverPiece: Types.Piece = {
			id = entry.piece.id,
			pieceType = entry.piece.pieceType,
			color = entry.piece.color,
			fatigue = entry.piece.fatigue,
			hasMoved = entry.piece.hasMoved,
		}
		rebuiltSquares[entry.square] = serverPiece
	end
	parsed.squares = rebuiltSquares
	localSquaresMap = rebuiltSquares
	localBoard = parsed

	local myColor = getLocalSeatColor(state)
	if myColor ~= nil then
		boardView.setPerspective(myColor)
	end

	local inObby = (state.phase == "ObbyRace")
	boardView.setObbyMode(inObby)
	if not inObby then
		obbyController.deactivate()
	end

	local checkKingSq: number? = nil
	if state.inCheckColor ~= nil then
		checkKingSq = Board.findKingSquare(localBoard, state.inCheckColor)
	end

	selectedSquare = nil
	boardView.syncPieces(localSquaresMap, checkKingSq)
	boardView.showSelectionAndMoves(nil, {})
	boardView.setArrows({})
	chessHud.clearSuggestions()

	handshakeModal.render(state, myColor)
	chessHud.render(state, myColor)
	obbyHud.renderDraft(state, myColor)
end)

raceUpdateEvent.OnClientEvent:Connect(function(rawPayload: unknown)
	if type(rawPayload) ~= "table" then
		return
	end
	local ev = rawPayload :: RaceUpdatePayload
	local myColor = if latestState ~= nil then getLocalSeatColor(latestState) else nil
	local myLoadout = obbyHud.handleRaceEvent(ev, myColor)
	if myLoadout ~= nil then
		obbyController.activateLoadout(myLoadout)
	elseif ev.kind == "RaceFinished" then
		obbyController.deactivate()
	end
end)

sendAction({ kind = "RequestSync" })
print("[ObbyChess Client] Ready.")
