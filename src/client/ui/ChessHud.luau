--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)
local MoveGen = require(ReplicatedStorage.Shared.chess.MoveGen)

type Color = Types.Color
type PieceType = Types.PieceType
type Move = Types.Move
type BoardState = Types.BoardState
type AssistantWarning = Types.AssistantWarning
type AssistantSuggestion = Types.AssistantSuggestion
type ServerStateSnapshot = NetProtocol.ServerStateSnapshot

local ChessHud = {}

local function addCorner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

local function makeButton(
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2,
	bgColor: Color3
): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bgColor
	btn.TextColor3 = Color3.fromRGB(244, 246, 252)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.Text = text
	btn.Parent = parent
	addCorner(btn, 7)
	return btn
end

function ChessHud.new(
	parentGui: ScreenGui,
	callbacks: {
		onToggleCamera: () -> boolean,
		onResign: () -> (),
		onReturnToLobby: () -> (),
		onRequestAdvice: () -> (),
		onPickSuggestion: (move: Move) -> (),
	}
)
	-- Top Status Bar
	local topBar = Instance.new("Frame")
	topBar.Name = "ChessTopBar"
	topBar.Size = UDim2.fromOffset(720, 62)
	topBar.AnchorPoint = Vector2.new(0.5, 0)
	topBar.Position = UDim2.new(0.5, 0, 0, 14)
	topBar.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
	topBar.BackgroundTransparency = 0.08
	topBar.Visible = false
	topBar.Parent = parentGui
	addCorner(topBar, 12)

	local turnLabel = Instance.new("TextLabel")
	turnLabel.Size = UDim2.fromOffset(430, 26)
	turnLabel.Position = UDim2.fromOffset(16, 8)
	turnLabel.BackgroundTransparency = 1
	turnLabel.Font = Enum.Font.GothamBlack
	turnLabel.TextSize = 17
	turnLabel.TextColor3 = Color3.fromRGB(255, 230, 142)
	turnLabel.TextXAlignment = Enum.TextXAlignment.Left
	turnLabel.Text = "WHITE'S TURN"
	turnLabel.Parent = topBar

	local duelSummaryLabel = Instance.new("TextLabel")
	duelSummaryLabel.Size = UDim2.fromOffset(440, 20)
	duelSummaryLabel.Position = UDim2.fromOffset(16, 34)
	duelSummaryLabel.BackgroundTransparency = 1
	duelSummaryLabel.Font = Enum.Font.GothamMedium
	duelSummaryLabel.TextSize = 12
	duelSummaryLabel.TextColor3 = Color3.fromRGB(175, 208, 245)
	duelSummaryLabel.TextXAlignment = Enum.TextXAlignment.Left
	duelSummaryLabel.Text = "Click any piece to view legal moves. Captures start an obby duel!"
	duelSummaryLabel.Parent = topBar

	local camBtn = makeButton(
		topBar,
		"Cam: Board View",
		UDim2.fromOffset(132, 36),
		UDim2.fromOffset(470, 13),
		Color3.fromRGB(54, 72, 108)
	)
	local resignBtn = makeButton(
		topBar,
		"Resign",
		UDim2.fromOffset(92, 36),
		UDim2.fromOffset(612, 13),
		Color3.fromRGB(128, 48, 58)
	)

	camBtn.Activated:Connect(function()
		local isBoard = callbacks.onToggleCamera()
		camBtn.Text = if isBoard then "Cam: Board View" else "Cam: Free Plaza"
	end)
	resignBtn.Activated:Connect(function()
		callbacks.onResign()
	end)

	-- Right-Side Chess Assistant Coach Panel
	local coachPanel = Instance.new("Frame")
	coachPanel.Name = "AssistantCoachPanel"
	coachPanel.Size = UDim2.fromOffset(310, 310)
	coachPanel.AnchorPoint = Vector2.new(1, 0)
	coachPanel.Position = UDim2.new(1, -16, 0, 90)
	coachPanel.BackgroundColor3 = Color3.fromRGB(22, 27, 40)
	coachPanel.BackgroundTransparency = 0.08
	coachPanel.Visible = false
	coachPanel.Parent = parentGui
	addCorner(coachPanel, 12)

	local coachHeader = Instance.new("TextLabel")
	coachHeader.Size = UDim2.new(1, -20, 0, 26)
	coachHeader.Position = UDim2.fromOffset(10, 8)
	coachHeader.BackgroundTransparency = 1
	coachHeader.Font = Enum.Font.GothamBlack
	coachHeader.TextSize = 14
	coachHeader.TextColor3 = Color3.fromRGB(126, 224, 172)
	coachHeader.TextXAlignment = Enum.TextXAlignment.Left
	coachHeader.Text = "CHESS ASSISTANT (Strategist)"
	coachHeader.Parent = coachPanel

	local askBtn = makeButton(
		coachPanel,
		"Show Move Advice & Board Arrows",
		UDim2.new(1, -20, 0, 32),
		UDim2.fromOffset(10, 38),
		Color3.fromRGB(44, 118, 92)
	)
	askBtn.Activated:Connect(function()
		callbacks.onRequestAdvice()
	end)

	local cardsContainer = Instance.new("Frame")
	cardsContainer.Size = UDim2.new(1, -20, 0, 224)
	cardsContainer.Position = UDim2.fromOffset(10, 78)
	cardsContainer.BackgroundTransparency = 1
	cardsContainer.Parent = coachPanel

	-- Guardian Warning Intercept Popup
	local warningModal = Instance.new("Frame")
	warningModal.Name = "GuardianWarningModal"
	warningModal.Size = UDim2.fromOffset(480, 155)
	warningModal.AnchorPoint = Vector2.new(0.5, 1)
	warningModal.Position = UDim2.new(0.5, 0, 1, -24)
	warningModal.BackgroundColor3 = Color3.fromRGB(42, 22, 28)
	warningModal.Visible = false
	warningModal.Parent = parentGui
	addCorner(warningModal, 12)

	local warnStroke = Instance.new("UIStroke")
	warnStroke.Color = Color3.fromRGB(255, 98, 98)
	warnStroke.Thickness = 2
	warnStroke.Parent = warningModal

	local warnTitle = Instance.new("TextLabel")
	warnTitle.Size = UDim2.new(1, -24, 0, 24)
	warnTitle.Position = UDim2.fromOffset(12, 10)
	warnTitle.BackgroundTransparency = 1
	warnTitle.Font = Enum.Font.GothamBlack
	warnTitle.TextSize = 15
	warnTitle.TextColor3 = Color3.fromRGB(255, 134, 112)
	warnTitle.TextXAlignment = Enum.TextXAlignment.Left
	warnTitle.Text = "CHESS ASSISTANT WARNING"
	warnTitle.Parent = warningModal

	local warnBody = Instance.new("TextLabel")
	warnBody.Size = UDim2.new(1, -24, 0, 62)
	warnBody.Position = UDim2.fromOffset(12, 36)
	warnBody.BackgroundTransparency = 1
	warnBody.Font = Enum.Font.GothamMedium
	warnBody.TextSize = 13
	warnBody.TextWrapped = true
	warnBody.TextColor3 = Color3.fromRGB(244, 236, 236)
	warnBody.TextXAlignment = Enum.TextXAlignment.Left
	warnBody.TextYAlignment = Enum.TextYAlignment.Top
	warnBody.Parent = warningModal

	local cancelWarnBtn = makeButton(
		warningModal,
		"Cancel Move (Safe)",
		UDim2.fromOffset(220, 36),
		UDim2.fromOffset(12, 106),
		Color3.fromRGB(46, 152, 98)
	)
	local confirmWarnBtn = makeButton(
		warningModal,
		"Play Anyway",
		UDim2.fromOffset(220, 36),
		UDim2.fromOffset(248, 106),
		Color3.fromRGB(178, 86, 52)
	)

	local pendingConfirmFn: (() -> ())? = nil
	local pendingCancelFn: (() -> ())? = nil

	cancelWarnBtn.Activated:Connect(function()
		warningModal.Visible = false
		if pendingCancelFn ~= nil then
			pendingCancelFn()
		end
	end)
	confirmWarnBtn.Activated:Connect(function()
		warningModal.Visible = false
		if pendingConfirmFn ~= nil then
			pendingConfirmFn()
		end
	end)

	-- Pawn Promotion Picker Bar
	local promoBar = Instance.new("Frame")
	promoBar.Name = "PromotionPicker"
	promoBar.Size = UDim2.fromOffset(390, 74)
	promoBar.AnchorPoint = Vector2.new(0.5, 1)
	promoBar.Position = UDim2.new(0.5, 0, 1, -28)
	promoBar.BackgroundColor3 = Color3.fromRGB(24, 30, 46)
	promoBar.Visible = false
	promoBar.Parent = parentGui
	addCorner(promoBar, 10)

	local promoChooseCallback: ((PieceType) -> ())? = nil
	local promoPieces: { PieceType } = { "Queen", "Knight", "Rook", "Bishop" }
	for idx, pt in promoPieces do
		local b = makeButton(
			promoBar,
			pt,
			UDim2.fromOffset(86, 46),
			UDim2.fromOffset(10 + (idx - 1) * 94, 14),
			Color3.fromRGB(62, 94, 162)
		)
		b.Activated:Connect(function()
			promoBar.Visible = false
			if promoChooseCallback ~= nil then
				promoChooseCallback(pt)
			end
		end)
	end

	-- Match Over Summary Modal
	local overModal = Instance.new("Frame")
	overModal.Name = "MatchOverModal"
	overModal.Size = UDim2.fromOffset(500, 280)
	overModal.AnchorPoint = Vector2.new(0.5, 0.5)
	overModal.Position = UDim2.fromScale(0.5, 0.5)
	overModal.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
	overModal.Visible = false
	overModal.Parent = parentGui
	addCorner(overModal, 14)

	local overTitle = Instance.new("TextLabel")
	overTitle.Size = UDim2.new(1, -32, 0, 38)
	overTitle.Position = UDim2.fromOffset(16, 16)
	overTitle.BackgroundTransparency = 1
	overTitle.Font = Enum.Font.GothamBlack
	overTitle.TextSize = 24
	overTitle.TextColor3 = Color3.fromRGB(255, 222, 112)
	overTitle.Parent = overModal

	local overStats = Instance.new("TextLabel")
	overStats.Size = UDim2.new(1, -32, 0, 145)
	overStats.Position = UDim2.fromOffset(16, 62)
	overStats.BackgroundTransparency = 1
	overStats.Font = Enum.Font.GothamMedium
	overStats.TextSize = 14
	overStats.TextWrapped = true
	overStats.TextColor3 = Color3.fromRGB(214, 224, 242)
	overStats.Parent = overModal

	local rematchBtn = makeButton(
		overModal,
		"Return to Setup & Rematch",
		UDim2.new(1, -32, 0, 46),
		UDim2.fromOffset(16, 218),
		Color3.fromRGB(48, 158, 102)
	)
	rematchBtn.TextSize = 16
	rematchBtn.Activated:Connect(function()
		callbacks.onReturnToLobby()
	end)

	local self = {}

	function self.render(state: ServerStateSnapshot, localColor: Color?)
		local isChessPhase = (state.phase == "ChessTurn")
		topBar.Visible = isChessPhase

		local myTier = if localColor == "Black"
			then state.handshake.rules.blackConfig.assistantTier
			else state.handshake.rules.whiteConfig.assistantTier
		coachPanel.Visible = isChessPhase and (myTier == "Coach" or myTier == "Strategist")
		coachHeader.Text = `CHESS ASSISTANT ({myTier})`

		if isChessPhase then
			local checkTag = if state.inCheckColor ~= nil
				then ` — {string.upper(state.inCheckColor)} IN CHECK!`
				else ""
			local youTag = if localColor == state.turn then " (Your Move)" else ""
			turnLabel.Text = `{string.upper(state.turn)}'S TURN{youTag}{checkTag}`
			turnLabel.TextColor3 = if state.inCheckColor ~= nil
				then Color3.fromRGB(255, 104, 104)
				else Color3.fromRGB(255, 228, 138)

			duelSummaryLabel.Text = state.telemetry.lastDuelSummary
				or "Click a piece to inspect legal moves. Attacking an enemy piece starts a class obby!"
		else
			warningModal.Visible = false
			promoBar.Visible = false
		end

		-- Match Over Screen
		overModal.Visible = (state.phase == "MatchOver")
		if overModal.Visible then
			local winHeader = if state.winner ~= nil
				then `{string.upper(state.winner)} WINS! ({state.status})`
				else `DRAW! ({state.status})`
			overTitle.Text = winHeader

			local w = state.telemetry.white
			local b = state.telemetry.black
			local wRate = if w.obbyAttempts > 0
				then math.round((w.obbyWins / w.obbyAttempts) * 100)
				else 0
			local bRate = if b.obbyAttempts > 0
				then math.round((b.obbyWins / b.obbyAttempts) * 100)
				else 0

			overStats.Text = `White ({state.whitePlayerName}): {w.obbyWins}/{w.obbyAttempts} Obbies Won ({wRate}%) | {w.capturesMade} Captures | {w.capturesRepelled} Repels\n\n`
				.. `Black ({state.blackPlayerName}): {b.obbyWins}/{b.obbyAttempts} Obbies Won ({bRate}%) | {b.capturesMade} Captures | {b.capturesRepelled} Repels\n\n`
				.. `Total Chess Plies Played: {#state.moveHistory}`
		end
	end

	function self.displaySuggestions(board: BoardState, suggestions: { AssistantSuggestion })
		cardsContainer:ClearAllChildren()
		for i, s in suggestions do
			local card = Instance.new("TextButton")
			card.Size = UDim2.new(1, 0, 0, 68)
			card.Position = UDim2.fromOffset(0, (i - 1) * 74)
			card.BackgroundColor3 = Color3.fromRGB(34, 42, 62)
			card.Text = ""
			card.Parent = cardsContainer
			addCorner(card, 8)

			local moveTitle = Instance.new("TextLabel")
			moveTitle.Size = UDim2.new(1, -14, 0, 20)
			moveTitle.Position = UDim2.fromOffset(8, 5)
			moveTitle.BackgroundTransparency = 1
			moveTitle.Font = Enum.Font.GothamBold
			moveTitle.TextSize = 13
			moveTitle.TextXAlignment = Enum.TextXAlignment.Left
			moveTitle.TextColor3 = if i == 1
				then Color3.fromRGB(108, 244, 162)
				else Color3.fromRGB(152, 206, 255)
			local oddsSuffix = if s.obbyWinProbability ~= nil
				then `  •  ~{math.round(s.obbyWinProbability * 100)}% Obby Odds`
				else ""
			moveTitle.Text = `#{i}  {MoveGen.formatMoveShort(board, s.move)}{oddsSuffix}`
			moveTitle.Parent = card

			local desc = Instance.new("TextLabel")
			desc.Size = UDim2.new(1, -14, 0, 38)
			desc.Position = UDim2.fromOffset(8, 26)
			desc.BackgroundTransparency = 1
			desc.Font = Enum.Font.Gotham
			desc.TextSize = 11
			desc.TextWrapped = true
			desc.TextXAlignment = Enum.TextXAlignment.Left
			desc.TextYAlignment = Enum.TextYAlignment.Top
			desc.TextColor3 = Color3.fromRGB(210, 218, 236)
			desc.Text = s.explanation
			desc.Parent = card

			card.Activated:Connect(function()
				callbacks.onPickSuggestion(s.move)
			end)
		end
	end

	function self.clearSuggestions()
		cardsContainer:ClearAllChildren()
	end

	function self.promptWarning(
		warning: AssistantWarning,
		onPlayAnyway: () -> (),
		onCancel: () -> ()
	)
		warnTitle.Text = `CHESS ASSISTANT ({string.upper(warning.severity)}): {warning.tag}`
		warnBody.Text = warning.message
		pendingConfirmFn = onPlayAnyway
		pendingCancelFn = onCancel
		warningModal.Visible = true
	end

	function self.promptPromotion(onChosen: (PieceType) -> ())
		promoChooseCallback = onChosen
		promoBar.Visible = true
	end

	return self
end

return ChessHud
