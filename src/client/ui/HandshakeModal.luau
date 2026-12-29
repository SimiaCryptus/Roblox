--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)

type Color = Types.Color
type DifficultyTier = Types.DifficultyTier
type CaptureMode = Types.CaptureMode
type AssistantTier = Types.AssistantTier
type ClientActionPayload = NetProtocol.ClientActionPayload
type ServerStateSnapshot = NetProtocol.ServerStateSnapshot

local HandshakeModal = {}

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
	btn.AutoButtonColor = true
	btn.Parent = parent
	addCorner(btn, 7)
	return btn
end

local function formatHandicapLabel(tier: number): string
	if tier == 0 then
		return "0 (Even Lanes)"
	elseif tier > 0 then
		return `+{tier} Assist (+{string.format("%.2f", tier * 0.75)}s Gate, +{tier * 10}% Width, +{tier} Save)`
	else
		return `{tier} Challenge ({tier * 10}% Tighter Platforms)`
	end
end

function HandshakeModal.new(parentGui: ScreenGui, sendAction: (ClientActionPayload) -> ())
	local panel = Instance.new("Frame")
	panel.Name = "HandshakePanel"
	panel.Size = UDim2.fromOffset(660, 470)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.52)
	panel.BackgroundColor3 = Color3.fromRGB(20, 24, 36)
	panel.BackgroundTransparency = 0.06
	panel.Parent = parentGui
	addCorner(panel, 14)

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(214, 174, 86)
	stroke.Thickness = 2
	stroke.Parent = panel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -32, 0, 34)
	title.Position = UDim2.fromOffset(16, 12)
	title.BackgroundTransparency = 1
	title.Text = "OBBY CHESS — Match Setup & Agreed Handicapping"
	title.TextColor3 = Color3.fromRGB(255, 224, 128)
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 20
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = panel

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, -32, 0, 20)
	subtitle.Position = UDim2.fromOffset(16, 44)
	subtitle.BackgroundTransparency = 1
	subtitle.Text =
		"Captures trigger class-chosen obby races! Changing any rule resets Ready for mutual agreement."
	subtitle.TextColor3 = Color3.fromRGB(178, 188, 210)
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextSize = 12
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.Parent = panel

	-- Mode & Global Rules Row
	local modeBtn = makeButton(
		panel,
		"Mode: Solo vs AI Bot",
		UDim2.fromOffset(195, 34),
		UDim2.fromOffset(16, 74),
		Color3.fromRGB(52, 92, 168)
	)
	local diffBtn = makeButton(
		panel,
		"Obby Difficulty: Standard",
		UDim2.fromOffset(205, 34),
		UDim2.fromOffset(222, 74),
		Color3.fromRGB(56, 68, 96)
	)
	local captureModeBtn = makeButton(
		panel,
		"Fail Rule: Classical Repel",
		UDim2.fromOffset(205, 34),
		UDim2.fromOffset(438, 74),
		Color3.fromRGB(56, 68, 96)
	)

	-- Suggestion Banner (hidden unless rematch imbalance detected)
	local suggestBtn = makeButton(
		panel,
		"Apply Suggested Handicap (+1 Assist)",
		UDim2.new(1, -32, 0, 30),
		UDim2.fromOffset(16, 116),
		Color3.fromRGB(168, 112, 38)
	)
	suggestBtn.Visible = false

	-- Player Cards (White & Black)
	local function buildSideCard(sideColor: Color, xOffset: number)
		local card = Instance.new("Frame")
		card.Name = `{sideColor}Card`
		card.Size = UDim2.fromOffset(306, 232)
		card.Position = UDim2.fromOffset(xOffset, 154)
		card.BackgroundColor3 = Color3.fromRGB(30, 36, 52)
		card.Parent = panel
		addCorner(card, 10)

		local header = Instance.new("TextLabel")
		header.Size = UDim2.new(1, -20, 0, 26)
		header.Position = UDim2.fromOffset(10, 8)
		header.BackgroundTransparency = 1
		header.Font = Enum.Font.GothamBold
		header.TextSize = 15
		header.TextColor3 = if sideColor == "White"
			then Color3.fromRGB(246, 242, 226)
			else Color3.fromRGB(255, 162, 168)
		header.TextXAlignment = Enum.TextXAlignment.Left
		header.Text = `{sideColor}`
		header.Parent = card

		local seatBtn = makeButton(
			card,
			`Sit {sideColor}`,
			UDim2.fromOffset(86, 26),
			UDim2.fromOffset(210, 8),
			Color3.fromRGB(64, 78, 112)
		)

		local hcLabel = Instance.new("TextLabel")
		hcLabel.Size = UDim2.new(1, -20, 0, 34)
		hcLabel.Position = UDim2.fromOffset(10, 42)
		hcLabel.BackgroundTransparency = 1
		hcLabel.Font = Enum.Font.GothamMedium
		hcLabel.TextSize = 12
		hcLabel.TextWrapped = true
		hcLabel.TextColor3 = Color3.fromRGB(205, 218, 240)
		hcLabel.TextXAlignment = Enum.TextXAlignment.Left
		hcLabel.Text = "Obby Handicap: 0 (Even Lanes)"
		hcLabel.Parent = card

		local minusBtn = makeButton(
			card,
			"- Harder",
			UDim2.fromOffset(136, 30),
			UDim2.fromOffset(10, 80),
			Color3.fromRGB(88, 56, 68)
		)
		local plusBtn = makeButton(
			card,
			"+ Assist",
			UDim2.fromOffset(136, 30),
			UDim2.fromOffset(160, 80),
			Color3.fromRGB(48, 108, 86)
		)

		local astBtn = makeButton(
			card,
			"Chess Assistant: Strategist",
			UDim2.fromOffset(286, 34),
			UDim2.fromOffset(10, 122),
			Color3.fromRGB(62, 76, 116)
		)

		local botSkillBtn = makeButton(
			card,
			"AI Bot Skill: Standard",
			UDim2.fromOffset(286, 30),
			UDim2.fromOffset(10, 164),
			Color3.fromRGB(72, 62, 112)
		)
		botSkillBtn.Visible = (sideColor == "Black")

		local readyStatus = Instance.new("TextLabel")
		readyStatus.Size = UDim2.new(1, -20, 0, 22)
		readyStatus.Position = UDim2.fromOffset(10, 202)
		readyStatus.BackgroundTransparency = 1
		readyStatus.Font = Enum.Font.GothamBold
		readyStatus.TextSize = 13
		readyStatus.TextColor3 = Color3.fromRGB(160, 170, 190)
		readyStatus.Text = "Waiting for agreement..."
		readyStatus.Parent = card

		return {
			card = card,
			header = header,
			seatBtn = seatBtn,
			hcLabel = hcLabel,
			minusBtn = minusBtn,
			plusBtn = plusBtn,
			astBtn = astBtn,
			botSkillBtn = botSkillBtn,
			readyStatus = readyStatus,
		}
	end

	local whiteUi = buildSideCard("White", 16)
	local blackUi = buildSideCard("Black", 338)

	local readyBtn = makeButton(
		panel,
		"AGREE & READY TO START",
		UDim2.new(1, -32, 0, 48),
		UDim2.fromOffset(16, 402),
		Color3.fromRGB(46, 164, 102)
	)
	readyBtn.TextSize = 16

	local latestState: ServerStateSnapshot? = nil
	local myColor: Color? = "White"

	local DIFF_CYCLE: { DifficultyTier } = { "Casual", "Standard", "Master" }
	local AST_CYCLE: { AssistantTier } = { "Off", "Guardian", "Coach", "Strategist" }

	local function nextInCycle<T>(list: { T }, current: T): T
		for i, item in list do
			if item == current then
				return list[(i % #list) + 1]
			end
		end
		return list[1]
	end

	modeBtn.Activated:Connect(function()
		if latestState == nil then
			return
		end
		sendAction({
			kind = "UpdateHandshake",
			isSoloBot = not latestState.handshake.rules.isSoloBot,
		})
	end)

	diffBtn.Activated:Connect(function()
		if latestState == nil then
			return
		end
		sendAction({
			kind = "UpdateHandshake",
			difficulty = nextInCycle(DIFF_CYCLE, latestState.handshake.rules.difficulty),
		})
	end)

	captureModeBtn.Activated:Connect(function()
		if latestState == nil then
			return
		end
		local nextMode: CaptureMode = if latestState.handshake.rules.captureMode
				== "ClassicalRepel"
			then "ArchonBlitz"
			else "ClassicalRepel"
		sendAction({
			kind = "UpdateHandshake",
			captureMode = nextMode,
		})
	end)

	suggestBtn.Activated:Connect(function()
		sendAction({ kind = "ApplySuggestedHandicap" })
	end)

	local function bindSideControls(side: Color, ui: typeof(whiteUi))
		ui.seatBtn.Activated:Connect(function()
			sendAction({ kind = "ClaimSeat", color = side })
		end)
		ui.minusBtn.Activated:Connect(function()
			if latestState == nil then
				return
			end
			local cur = if side == "White"
				then latestState.handshake.rules.whiteConfig.handicapTier
				else latestState.handshake.rules.blackConfig.handicapTier
			sendAction({
				kind = "UpdateHandshake",
				color = side,
				handicapTier = cur - 1,
			})
		end)
		ui.plusBtn.Activated:Connect(function()
			if latestState == nil then
				return
			end
			local cur = if side == "White"
				then latestState.handshake.rules.whiteConfig.handicapTier
				else latestState.handshake.rules.blackConfig.handicapTier
			sendAction({
				kind = "UpdateHandshake",
				color = side,
				handicapTier = cur + 1,
			})
		end)
		ui.astBtn.Activated:Connect(function()
			if latestState == nil then
				return
			end
			local cur = if side == "White"
				then latestState.handshake.rules.whiteConfig.assistantTier
				else latestState.handshake.rules.blackConfig.assistantTier
			sendAction({
				kind = "UpdateHandshake",
				color = side,
				assistantTier = nextInCycle(AST_CYCLE, cur),
			})
		end)
	end

	bindSideControls("White", whiteUi)
	bindSideControls("Black", blackUi)

	blackUi.botSkillBtn.Activated:Connect(function()
		if latestState == nil then
			return
		end
		sendAction({
			kind = "UpdateHandshake",
			botSkill = nextInCycle(DIFF_CYCLE, latestState.handshake.rules.botSkill),
		})
	end)

	readyBtn.Activated:Connect(function()
		if latestState == nil or myColor == nil then
			return
		end
		local currentlyReady = if myColor == "White"
			then latestState.handshake.whiteReady
			else latestState.handshake.blackReady
		sendAction({
			kind = "SetReady",
			ready = not currentlyReady,
		})
	end)

	local self = {}

	function self.render(state: ServerStateSnapshot, localSeatColor: Color?)
		latestState = state
		myColor = localSeatColor
		panel.Visible = (state.phase == "Handshake")
		if not panel.Visible then
			return
		end

		local hs = state.handshake
		local rules = hs.rules
		modeBtn.Text = if rules.isSoloBot then "Mode: Solo vs AI Bot" else "Mode: 1v1 PvP"
		diffBtn.Text = `Obby Difficulty: {rules.difficulty}`
		captureModeBtn.Text = if rules.captureMode == "ClassicalRepel"
			then "Fail Rule: Classical Repel"
			else "Fail Rule: Archon Knockout"

		if hs.suggestedDeltaWhite > 0 or hs.suggestedDeltaBlack > 0 then
			local who = if hs.suggestedDeltaWhite > 0 then "White" else "Black"
			suggestBtn.Text =
				`Suggested Balance from Last Match: Grant {who} +1 Obby Assist (Click to Apply)`
			suggestBtn.Visible = true
		else
			suggestBtn.Visible = false
		end

		whiteUi.header.Text = `WHITE — {state.whitePlayerName}`
		whiteUi.hcLabel.Text =
			`Obby Handicap: {formatHandicapLabel(rules.whiteConfig.handicapTier)}`
		whiteUi.astBtn.Text = `Chess Assistant: {rules.whiteConfig.assistantTier}`
		whiteUi.readyStatus.Text = if hs.whiteReady then "READY LOCKED" else "Not Ready"
		whiteUi.readyStatus.TextColor3 = if hs.whiteReady
			then Color3.fromRGB(98, 238, 148)
			else Color3.fromRGB(172, 180, 198)

		blackUi.header.Text = `BLACK — {state.blackPlayerName}`
		blackUi.hcLabel.Text =
			`Obby Handicap: {formatHandicapLabel(rules.blackConfig.handicapTier)}`
		blackUi.astBtn.Text = `Chess Assistant: {rules.blackConfig.assistantTier}`
		blackUi.botSkillBtn.Visible = rules.isSoloBot
		blackUi.botSkillBtn.Text = `AI Bot Skill: {rules.botSkill}`
		blackUi.seatBtn.Visible = not rules.isSoloBot
		blackUi.readyStatus.Text = if hs.blackReady then "READY LOCKED" else "Not Ready"
		blackUi.readyStatus.TextColor3 = if hs.blackReady
			then Color3.fromRGB(98, 238, 148)
			else Color3.fromRGB(172, 180, 198)

		if localSeatColor == nil then
			readyBtn.Text = "CLAIM A SEAT TO PLAY"
			readyBtn.BackgroundColor3 = Color3.fromRGB(88, 96, 118)
		else
			local iAmReady = if localSeatColor == "White" then hs.whiteReady else hs.blackReady
			readyBtn.Text = if iAmReady
				then "LOCKED IN! (Waiting for Opponent — Click to Unready)"
				else (if rules.isSoloBot
					then "START SOLO OBBY CHESS MATCH"
					else "AGREE & LOCK IN READY")
			readyBtn.BackgroundColor3 = if iAmReady
				then Color3.fromRGB(186, 134, 48)
				else Color3.fromRGB(46, 164, 102)
		end
	end

	return self
end

return HandshakeModal
