--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)
local Board = require(ReplicatedStorage.Shared.chess.Board)
local MoveGen = require(ReplicatedStorage.Shared.chess.MoveGen)
local Assistant = require(ReplicatedStorage.Shared.chess.Assistant)
local HandshakeState = require(ReplicatedStorage.Shared.match.HandshakeState)
local MatchMachine = require(ReplicatedStorage.Shared.match.MatchMachine)
local MirrorDebuffs = require(ReplicatedStorage.Shared.obby.MirrorDebuffs)
local HandicapCalc = require(ReplicatedStorage.Shared.obby.HandicapCalc)
local CourseCatalog = require(ReplicatedStorage.Shared.obby.CourseCatalog)

local ArenaService = require("./ArenaService")
local ObbyRaceTracker = require("./ObbyRaceTracker")

type Color = Types.Color
type Piece = Types.Piece
type ClientActionPayload = NetProtocol.ClientActionPayload
type PlacedPiece = NetProtocol.PlacedPiece
type ServerStateSnapshot = NetProtocol.ServerStateSnapshot

local MatchService = {}

local DRAFT_DURATION_SECONDS = 6.0

function MatchService.start()
	ArenaService.buildChessPlaza()

	local remotesFolder = ReplicatedStorage:FindFirstChild(NetProtocol.REMOTES_FOLDER_NAME)
	if remotesFolder ~= nil then
		remotesFolder:Destroy()
	end
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = NetProtocol.REMOTES_FOLDER_NAME
	remotesFolder.Parent = ReplicatedStorage

	local clientActionEvent = Instance.new("RemoteEvent")
	clientActionEvent.Name = NetProtocol.CLIENT_ACTION_EVENT
	clientActionEvent.Parent = remotesFolder

	local serverStateEvent = Instance.new("RemoteEvent")
	serverStateEvent.Name = NetProtocol.SERVER_STATE_EVENT
	serverStateEvent.Parent = remotesFolder

	local raceUpdateEvent = Instance.new("RemoteEvent")
	raceUpdateEvent.Name = NetProtocol.RACE_UPDATE_EVENT
	raceUpdateEvent.Parent = remotesFolder

	local ctx = MatchMachine.new(true)
	local whitePlayer: Player? = nil
	local blackPlayer: Player? = nil
	local cancelActiveRace: (() -> ())? = nil
	local draftToken = 0
	local draftEndsAt: number? = nil
	local botActionToken = 0

	local function getPlayerColor(player: Player): Color?
		if whitePlayer == player then
			return "White"
		elseif blackPlayer == player then
			return "Black"
		end
		return nil
	end

	local function buildSnapshot(): ServerStateSnapshot
		-- Use a dense 1..N array so Roblox RemoteEvent serialization never truncates non-contiguous square indices (49..64)
		local piecesList: { PlacedPiece } = {}
		for sq = 1, 64 do
			local p = ctx.board.squares[sq]
			if p ~= nil then
				table.insert(piecesList, {
					square = sq,
					piece = {
						id = p.id,
						pieceType = p.pieceType,
						color = p.color,
						fatigue = p.fatigue,
						hasMoved = p.hasMoved,
					},
				})
			end
		end

		local inCheck: Color? = nil
		if MoveGen.isInCheck(ctx.board, "White") then
			inCheck = "White"
		elseif MoveGen.isInCheck(ctx.board, "Black") then
			inCheck = "Black"
		end

		local draftRem: number? = nil
		if ctx.phase == "ObbyDraft" and draftEndsAt ~= nil then
			draftRem = math.max(0, draftEndsAt - os.clock())
		end

		local wName = if whitePlayer ~= nil then whitePlayer.DisplayName else "Open Seat (White)"
		local bName = if ctx.handshake.rules.isSoloBot
			then `ChessBot ({ctx.handshake.rules.botSkill})`
			elseif blackPlayer ~= nil then blackPlayer.DisplayName
			else "Open Seat (Black)"

		return {
			phase = ctx.phase,
			handshake = HandshakeState.snapshot(ctx.handshake),
			fen = Board.toFEN(ctx.board),
			pieces = piecesList,
			turn = ctx.board.turn,
			legalMoves = if ctx.phase == "ChessTurn"
				then MoveGen.generateLegalMoves(ctx.board, ctx.board.turn)
				else {},
			inCheckColor = inCheck,
			status = ctx.status,
			winner = ctx.winner,
			pendingCapture = ctx.pendingCapture,
			telemetry = ctx.telemetry,
			moveHistory = ctx.moveHistory,
			whitePlayerName = wName,
			blackPlayerName = bName,
			whiteUserId = if whitePlayer ~= nil then whitePlayer.UserId else nil,
			blackUserId = if not ctx.handshake.rules.isSoloBot and blackPlayer ~= nil
				then blackPlayer.UserId
				else nil,
			draftRemainingSeconds = draftRem,
		}
	end

	local scheduleBotIfNeeded: () -> ()
	local launchActiveObbyRace: () -> ()

	local function broadcastState()
		serverStateEvent:FireAllClients(buildSnapshot())
	end

	local function beginDraftTimer()
		draftToken += 1
		local myToken = draftToken
		draftEndsAt = os.clock() + DRAFT_DURATION_SECONDS
		broadcastState()

		local pending = ctx.pendingCapture
		if pending == nil then
			return
		end

		-- If Solo Bot is the Attacker, let the bot pick a course after 1.6s so human sees the draft banner
		local isBotAttacker = (ctx.handshake.rules.isSoloBot and pending.attackerColor == "Black")
		local waitTime = if isBotAttacker then 1.6 else DRAFT_DURATION_SECONDS

		task.delay(waitTime, function()
			local curPending = ctx.pendingCapture
			if draftToken ~= myToken or ctx.phase ~= "ObbyDraft" or curPending == nil then
				return
			end
			if isBotAttacker then
				local choices = curPending.availableCourseIds
				local pick = choices[math.random(1, #choices)]
				MatchMachine.selectDraftCourse(ctx, "Black", pick)
			else
				MatchMachine.lockDraftAndBeginRace(ctx)
			end
			draftEndsAt = nil
			broadcastState()
			launchActiveObbyRace()
		end)
	end

	launchActiveObbyRace = function()
		local pending = ctx.pendingCapture
		if ctx.phase ~= "ObbyRace" or pending == nil then
			return
		end
		if cancelActiveRace ~= nil then
			cancelActiveRace()
			cancelActiveRace = nil
		end

		local course = CourseCatalog.getById(pending.selectedCourseId) or CourseCatalog.COURSES[1]
		local rules = ctx.handshake.rules
		local atkHandicap = if pending.attackerColor == "White"
			then rules.whiteConfig.handicapTier
			else rules.blackConfig.handicapTier
		local defHandicap = if pending.defenderColor == "White"
			then rules.whiteConfig.handicapTier
			else rules.blackConfig.handicapTier

		local attackerLoadout = HandicapCalc.buildLoadout(
			pending.attackerPiece.pieceType,
			pending.attackerPiece.fatigue,
			nil,
			rules.difficulty,
			atkHandicap
		)
		local defenderLoadout = HandicapCalc.buildLoadout(
			pending.defenderPiece.pieceType,
			pending.defenderPiece.fatigue,
			pending.rolledDebuff,
			rules.difficulty,
			defHandicap
		)

		local atkPlayer = if pending.attackerColor == "White"
			then whitePlayer
			else (if rules.isSoloBot then nil else blackPlayer)
		local defPlayer = if pending.defenderColor == "White"
			then whitePlayer
			else (if rules.isSoloBot then nil else blackPlayer)

		cancelActiveRace = ObbyRaceTracker.startDuel({
			course = course,
			attackerColor = pending.attackerColor,
			defenderColor = pending.defenderColor,
			attackerPlayer = atkPlayer,
			defenderPlayer = defPlayer,
			attackerLoadout = attackerLoadout,
			defenderLoadout = defenderLoadout,
			attackerHandicapTier = atkHandicap,
			defenderHandicapTier = defHandicap,
			isSoloBot = rules.isSoloBot,
			botSkill = rules.botSkill,
			onRaceEvent = function(payload)
				raceUpdateEvent:FireAllClients(payload)
			end,
			onFinished = function(winnerColor: Color)
				cancelActiveRace = nil
				MatchMachine.resolveObbyDuel(ctx, winnerColor)
				broadcastState()
				scheduleBotIfNeeded()
			end,
		})
	end

	scheduleBotIfNeeded = function()
		if
			ctx.phase ~= "ChessTurn"
			or not ctx.handshake.rules.isSoloBot
			or ctx.board.turn ~= "Black"
		then
			return
		end
		botActionToken += 1
		local myBotToken = botActionToken
		task.delay(0.95, function()
			if
				botActionToken ~= myBotToken
				or ctx.phase ~= "ChessTurn"
				or not ctx.handshake.rules.isSoloBot
				or ctx.board.turn ~= "Black"
			then
				return
			end

			local hybridCtx: Assistant.HybridEvalContext = {
				attackerObbyWinRate = MatchMachine.getObservedObbyWinRate(ctx, "Black"),
				defenderObbyWinRate = MatchMachine.getObservedObbyWinRate(ctx, "White"),
				handicapDelta = ctx.handshake.rules.blackConfig.handicapTier
					- ctx.handshake.rules.whiteConfig.handicapTier,
				captureMode = ctx.handshake.rules.captureMode,
			}

			local move = Assistant.chooseBotMove(ctx.board, ctx.handshake.rules.botSkill, hybridCtx)
			if move == nil then
				return
			end

			local moverPiece = ctx.board.squares[move.from]
			local courses = if moverPiece ~= nil
				then CourseCatalog.getCourseIdsForClass(moverPiece.pieceType)
				else {}
			local debuff = MirrorDebuffs.rollRandom()

			local ok = MatchMachine.submitChessMove(
				ctx,
				"Black",
				move.from,
				move.to,
				move.promotion,
				courses,
				debuff
			)
			if ok then
				if ctx.phase == "ObbyDraft" then
					beginDraftTimer()
				else
					broadcastState()
				end
			end
		end)
	end

	local function assignInitialSeat(player: Player)
		if whitePlayer == nil then
			whitePlayer = player
		elseif blackPlayer == nil then
			blackPlayer = player
			if ctx.phase == "Handshake" then
				HandshakeState.setSoloBot(ctx.handshake, false, nil)
			end
		end
		broadcastState()
	end

	Players.PlayerAdded:Connect(function(player: Player)
		assignInitialSeat(player)
	end)
	for _, existing in Players:GetPlayers() do
		assignInitialSeat(existing)
	end

	Players.PlayerRemoving:Connect(function(player: Player)
		if whitePlayer == player then
			whitePlayer = nil
		elseif blackPlayer == player then
			blackPlayer = nil
		end
		if ctx.phase ~= "Handshake" and ctx.phase ~= "MatchOver" then
			if cancelActiveRace ~= nil then
				cancelActiveRace()
				cancelActiveRace = nil
			end
			MatchMachine.returnToHandshake(ctx)
		end
		if blackPlayer == nil and whitePlayer ~= nil and ctx.phase == "Handshake" then
			HandshakeState.setSoloBot(ctx.handshake, true, nil)
		end
		broadcastState()
	end)

	clientActionEvent.OnServerEvent:Connect(function(player: Player, rawPayload: unknown)
		if type(rawPayload) ~= "table" then
			return
		end
		local payload = rawPayload :: ClientActionPayload
		if payload.kind == "RequestSync" then
			if getPlayerColor(player) == nil then
				assignInitialSeat(player)
			else
				serverStateEvent:FireClient(player, buildSnapshot())
			end
			return
		end

		local seatColor = getPlayerColor(player)

		if payload.kind == "ClaimSeat" and ctx.phase == "Handshake" then
			if payload.color == "White" and (whitePlayer == nil or whitePlayer == player) then
				if blackPlayer == player then
					blackPlayer = nil
				end
				whitePlayer = player
			elseif payload.color == "Black" and (blackPlayer == nil or blackPlayer == player) then
				if whitePlayer == player then
					whitePlayer = nil
				end
				blackPlayer = player
				HandshakeState.setSoloBot(ctx.handshake, false, nil)
			end
			broadcastState()
			return
		end

		if seatColor == nil then
			return
		end

		if payload.kind == "UpdateHandshake" and ctx.phase == "Handshake" then
			if payload.difficulty ~= nil then
				HandshakeState.setDifficulty(ctx.handshake, payload.difficulty)
			end
			if payload.captureMode ~= nil then
				HandshakeState.setCaptureMode(ctx.handshake, payload.captureMode)
			end
			if payload.isSoloBot ~= nil or payload.botSkill ~= nil then
				local nextSolo = if payload.isSoloBot ~= nil
					then payload.isSoloBot
					else ctx.handshake.rules.isSoloBot
				HandshakeState.setSoloBot(ctx.handshake, nextSolo, payload.botSkill)
			end
			local targetColor = payload.color or seatColor
			if payload.handicapTier ~= nil then
				HandshakeState.setHandicapTier(ctx.handshake, targetColor, payload.handicapTier)
			end
			if payload.assistantTier ~= nil then
				HandshakeState.setAssistantTier(ctx.handshake, targetColor, payload.assistantTier)
			end
			broadcastState()
		elseif payload.kind == "ApplySuggestedHandicap" and ctx.phase == "Handshake" then
			HandshakeState.applySuggestedAdjustments(ctx.handshake)
			broadcastState()
		elseif payload.kind == "SetReady" and ctx.phase == "Handshake" then
			local readyFlag = if payload.ready == nil then true else payload.ready
			HandshakeState.setPlayerReady(ctx.handshake, seatColor, readyFlag)
			if HandshakeState.areBothReady(ctx.handshake) then
				MatchMachine.startMatchIfReady(ctx, nil)
			end
			broadcastState()
			scheduleBotIfNeeded()
		elseif payload.kind == "SubmitChessMove" and ctx.phase == "ChessTurn" then
			if type(payload.from) ~= "number" or type(payload.to) ~= "number" then
				return
			end
			local piece = ctx.board.squares[payload.from]
			local courses = if piece ~= nil
				then CourseCatalog.getCourseIdsForClass(piece.pieceType)
				else {}
			local debuff = MirrorDebuffs.rollRandom()

			local ok = MatchMachine.submitChessMove(
				ctx,
				seatColor,
				payload.from,
				payload.to,
				payload.promotion,
				courses,
				debuff
			)
			if ok then
				if ctx.phase == "ObbyDraft" then
					beginDraftTimer()
				else
					broadcastState()
					scheduleBotIfNeeded()
				end
			end
		elseif payload.kind == "SelectCourse" and ctx.phase == "ObbyDraft" then
			if type(payload.courseId) ~= "string" then
				return
			end
			local ok = MatchMachine.selectDraftCourse(ctx, seatColor, payload.courseId)
			if ok then
				draftToken += 1
				draftEndsAt = nil
				broadcastState()
				launchActiveObbyRace()
			end
		elseif payload.kind == "RequestResign" then
			if cancelActiveRace ~= nil then
				cancelActiveRace()
				cancelActiveRace = nil
			end
			MatchMachine.resign(ctx, seatColor)
			broadcastState()
		elseif payload.kind == "ReturnToLobby" and ctx.phase == "MatchOver" then
			MatchMachine.returnToHandshake(ctx)
			broadcastState()
		end
	end)
end

return MatchService
