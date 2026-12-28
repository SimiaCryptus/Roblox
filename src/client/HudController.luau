--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GyroidConfig = require(ReplicatedStorage.Shared.GyroidConfig)
local Types = require(ReplicatedStorage.Shared.Types)

type Role = Types.Role
type MutatorId = Types.MutatorId
type MatchPhase = Types.MatchPhase

export type HudLeaderboardEntry = {
	id: string,
	name: string,
	role: Role,
	score: number,
	mult: number,
}

export type HudUpdateState = {
	phase: MatchPhase,
	phaseTimer: number,
	mutatorId: MutatorId,
	role: Role,
	speed: number,
	score: number,
	streakCount: number,
	multiplier: number,
	streakTimer: number,
	jackpot: number,
	immune: boolean,
	nearestAlertDist: number?,
	nearestAlertName: string?,
	leaderboard: { HudLeaderboardEntry },
	localId: string,
}

export type HudControllerHandle = {
	update: (self: HudControllerHandle, state: HudUpdateState, dt: number) -> (),
	showToast: (
		self: HudControllerHandle,
		headline: string,
		subline: string,
		accentColor: Color3,
		duration: number?
	) -> (),
	bindActions: (self: HudControllerHandle, onCycleMutator: () -> (), onJump: () -> ()) -> (),
	destroy: (self: HudControllerHandle) -> (),
}

local PANEL_BG = Color3.fromRGB(13, 17, 30)
local TEXT_MAIN = Color3.fromRGB(238, 247, 255)
local TEXT_DIM = Color3.fromRGB(152, 172, 204)
local CYAN_ACCENT = Color3.fromRGB(52, 232, 255)
local GOLD_ACCENT = Color3.fromRGB(255, 212, 64)
local CRIMSON_ACCENT = Color3.fromRGB(255, 62, 98)

local HudController = {}

local function stylePanel(frame: Frame, radius: number, strokeColor: Color3): UIStroke
	frame.BackgroundColor3 = PANEL_BG
	frame.BackgroundTransparency = 0.22
	frame.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.6
	stroke.Color = strokeColor
	stroke.Transparency = 0.25
	stroke.Parent = frame
	return stroke
end

local function makeLabel(
	name: string,
	size: UDim2,
	pos: UDim2,
	font: Enum.Font,
	color: Color3,
	alignX: Enum.TextXAlignment,
	parent: Instance
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = 1
	lbl.Font = font
	lbl.TextColor3 = color
	lbl.TextScaled = true
	lbl.TextXAlignment = alignX
	lbl.Parent = parent
	return lbl
end

local function formatClock(seconds: number): string
	local clamped = math.max(0, math.ceil(seconds))
	local mins = clamped // 60
	local secs = clamped % 60
	return string.format("%02d:%02d", mins, secs)
end

function HudController.new(): HudControllerHandle
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "GyroidRushHud"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.Parent = playerGui

	-- 1. Top-Center Match & Role Header
	local topPanel = Instance.new("Frame")
	topPanel.Name = "TopHeader"
	topPanel.AnchorPoint = Vector2.new(0.5, 0)
	topPanel.Position = UDim2.new(0.5, 0, 0, 14)
	topPanel.Size = UDim2.fromOffset(440, 82)
	topPanel.Parent = screenGui
	local topStroke = stylePanel(topPanel, 14, CYAN_ACCENT)

	local timerLabel = makeLabel(
		"Timer",
		UDim2.fromScale(0.28, 0.48),
		UDim2.fromScale(0.04, 0.08),
		Enum.Font.GothamBlack,
		TEXT_MAIN,
		Enum.TextXAlignment.Left,
		topPanel
	)
	local mutatorLabel = makeLabel(
		"Mutator",
		UDim2.fromScale(0.64, 0.36),
		UDim2.fromScale(0.33, 0.12),
		Enum.Font.GothamBold,
		GOLD_ACCENT,
		Enum.TextXAlignment.Right,
		topPanel
	)
	local roleBanner = makeLabel(
		"RoleBanner",
		UDim2.fromScale(0.92, 0.36),
		UDim2.fromScale(0.04, 0.56),
		Enum.Font.GothamBlack,
		CYAN_ACCENT,
		Enum.TextXAlignment.Center,
		topPanel
	)

	-- 2. Bottom-Left Kinetic Speedometer & Streak Multiplier Panel
	local speedPanel = Instance.new("Frame")
	speedPanel.Name = "MomentumPanel"
	speedPanel.AnchorPoint = Vector2.new(0, 1)
	speedPanel.Position = UDim2.new(0, 20, 1, -20)
	speedPanel.Size = UDim2.fromOffset(330, 134)
	speedPanel.Parent = screenGui
	local speedStroke = stylePanel(speedPanel, 14, CYAN_ACCENT)

	local speedValueLabel = makeLabel(
		"SpeedValue",
		UDim2.fromScale(0.55, 0.38),
		UDim2.fromScale(0.05, 0.08),
		Enum.Font.GothamBlack,
		TEXT_MAIN,
		Enum.TextXAlignment.Left,
		speedPanel
	)
	local multValueLabel = makeLabel(
		"MultiplierValue",
		UDim2.fromScale(0.38, 0.36),
		UDim2.fromScale(0.57, 0.09),
		Enum.Font.GothamBlack,
		GOLD_ACCENT,
		Enum.TextXAlignment.Right,
		speedPanel
	)

	-- Speed Bar
	local speedBarBg = Instance.new("Frame")
	speedBarBg.Size = UDim2.new(0.90, 0, 0, 10)
	speedBarBg.Position = UDim2.fromScale(0.05, 0.50)
	speedBarBg.BackgroundColor3 = Color3.fromRGB(30, 38, 62)
	speedBarBg.BorderSizePixel = 0
	speedBarBg.Parent = speedPanel
	local sbCorner = Instance.new("UICorner")
	sbCorner.CornerRadius = UDim.new(1, 0)
	sbCorner.Parent = speedBarBg

	local speedBarFill = Instance.new("Frame")
	speedBarFill.Size = UDim2.fromScale(0.2, 1)
	speedBarFill.BackgroundColor3 = CYAN_ACCENT
	speedBarFill.BorderSizePixel = 0
	speedBarFill.Parent = speedBarBg
	local sbfCorner = Instance.new("UICorner")
	sbfCorner.CornerRadius = UDim.new(1, 0)
	sbfCorner.Parent = speedBarFill

	-- Streak Combo Decay Bar
	local streakBarBg = Instance.new("Frame")
	streakBarBg.Size = UDim2.new(0.90, 0, 0, 7)
	streakBarBg.Position = UDim2.fromScale(0.05, 0.63)
	streakBarBg.BackgroundColor3 = Color3.fromRGB(30, 38, 62)
	streakBarBg.BorderSizePixel = 0
	streakBarBg.Parent = speedPanel
	local stbCorner = Instance.new("UICorner")
	stbCorner.CornerRadius = UDim.new(1, 0)
	stbCorner.Parent = streakBarBg

	local streakBarFill = Instance.new("Frame")
	streakBarFill.Size = UDim2.fromScale(0, 1)
	streakBarFill.BackgroundColor3 = GOLD_ACCENT
	streakBarFill.BorderSizePixel = 0
	streakBarFill.Parent = streakBarBg
	local stbfCorner = Instance.new("UICorner")
	stbfCorner.CornerRadius = UDim.new(1, 0)
	stbfCorner.Parent = streakBarFill

	local jackpotLabel = makeLabel(
		"JackpotInfo",
		UDim2.fromScale(0.90, 0.22),
		UDim2.fromScale(0.05, 0.74),
		Enum.Font.GothamBold,
		TEXT_DIM,
		Enum.TextXAlignment.Left,
		speedPanel
	)

	-- 3. Bottom-Center Euclidean Manifold Proximity Radar
	local radarPanel = Instance.new("Frame")
	radarPanel.Name = "ProximityRadar"
	radarPanel.AnchorPoint = Vector2.new(0.5, 1)
	radarPanel.Position = UDim2.new(0.5, 0, 1, -20)
	radarPanel.Size = UDim2.fromOffset(320, 48)
	radarPanel.Parent = screenGui
	local radarStroke = stylePanel(radarPanel, 12, TEXT_DIM)

	local radarLabel = makeLabel(
		"RadarText",
		UDim2.fromScale(0.92, 0.70),
		UDim2.fromScale(0.04, 0.15),
		Enum.Font.GothamBold,
		TEXT_MAIN,
		Enum.TextXAlignment.Center,
		radarPanel
	)

	-- 4. Top-Right Live Scoreboard
	local boardPanel = Instance.new("Frame")
	boardPanel.Name = "Scoreboard"
	boardPanel.AnchorPoint = Vector2.new(1, 0)
	boardPanel.Position = UDim2.new(1, -18, 0, 14)
	boardPanel.Size = UDim2.fromOffset(250, 198)
	boardPanel.Parent = screenGui
	stylePanel(boardPanel, 12, Color3.fromRGB(70, 92, 138))

	makeLabel(
		"BoardTitle",
		UDim2.new(0.90, 0, 0, 22),
		UDim2.new(0.05, 0, 0, 8),
		Enum.Font.GothamBlack,
		TEXT_DIM,
		Enum.TextXAlignment.Left,
		boardPanel
	).Text =
		"TORUS STANDINGS"

	local rowLabels: { TextLabel } = {}
	for i = 1, 6 do
		local row = makeLabel(
			`Row_{i}`,
			UDim2.new(0.90, 0, 0, 23),
			UDim2.new(0.05, 0, 0, 34 + (i - 1) * 26),
			Enum.Font.GothamBold,
			TEXT_MAIN,
			Enum.TextXAlignment.Left,
			boardPanel
		)
		row.Text = ""
		table.insert(rowLabels, row)
	end

	-- 5. Bottom-Right Controls Legend
	local controlsPanel = Instance.new("Frame")
	controlsPanel.Name = "ControlsHint"
	controlsPanel.AnchorPoint = Vector2.new(1, 1)
	controlsPanel.Position = UDim2.new(1, -18, 1, -20)
	controlsPanel.Size = UDim2.fromOffset(290, 56)
	controlsPanel.Parent = screenGui
	stylePanel(controlsPanel, 10, Color3.fromRGB(55, 72, 108))

	local controlsLabel = makeLabel(
		"ControlsText",
		UDim2.fromScale(0.92, 0.78),
		UDim2.fromScale(0.04, 0.11),
		Enum.Font.GothamMedium,
		TEXT_DIM,
		Enum.TextXAlignment.Right,
		controlsPanel
	)
	controlsLabel.Text =
		"WASD: Run  |  Space: Field Jump\nRMB / Shift / Q-E: Steer  |  M: Next Mutator"

	-- Clickable Mutator Switch Pill (Studio & Solo servers) + Touch Jump Button
	local mutatorBtn = Instance.new("TextButton")
	mutatorBtn.Name = "CycleMutatorButton"
	mutatorBtn.AnchorPoint = Vector2.new(1, 1)
	mutatorBtn.Position = UDim2.new(1, -18, 1, -84)
	mutatorBtn.Size = UDim2.fromOffset(176, 34)
	mutatorBtn.BackgroundColor3 = PANEL_BG
	mutatorBtn.BackgroundTransparency = 0.18
	mutatorBtn.BorderSizePixel = 0
	mutatorBtn.Font = Enum.Font.GothamBold
	mutatorBtn.TextSize = 13
	mutatorBtn.TextColor3 = GOLD_ACCENT
	mutatorBtn.Text = "NEXT MUTATOR [M]"
	mutatorBtn.Visible = RunService:IsStudio()
	mutatorBtn.Parent = screenGui
	local mutBtnCorner = Instance.new("UICorner")
	mutBtnCorner.CornerRadius = UDim.new(0, 8)
	mutBtnCorner.Parent = mutatorBtn
	local mutBtnStroke = Instance.new("UIStroke")
	mutBtnStroke.Thickness = 1.4
	mutBtnStroke.Color = GOLD_ACCENT
	mutBtnStroke.Transparency = 0.3
	mutBtnStroke.Parent = mutatorBtn

	local touchJumpBtn = Instance.new("TextButton")
	touchJumpBtn.Name = "TouchJumpButton"
	touchJumpBtn.AnchorPoint = Vector2.new(1, 1)
	touchJumpBtn.Position = UDim2.new(1, -28, 1, -132)
	touchJumpBtn.Size = UDim2.fromOffset(88, 88)
	touchJumpBtn.BackgroundColor3 = PANEL_BG
	touchJumpBtn.BackgroundTransparency = 0.2
	touchJumpBtn.BorderSizePixel = 0
	touchJumpBtn.Font = Enum.Font.GothamBlack
	touchJumpBtn.TextSize = 16
	touchJumpBtn.TextColor3 = CYAN_ACCENT
	touchJumpBtn.Text = "JUMP"
	touchJumpBtn.Visible = UserInputService.TouchEnabled
	touchJumpBtn.Parent = screenGui
	local tjCorner = Instance.new("UICorner")
	tjCorner.CornerRadius = UDim.new(1, 0)
	tjCorner.Parent = touchJumpBtn
	local tjStroke = Instance.new("UIStroke")
	tjStroke.Thickness = 2
	tjStroke.Color = CYAN_ACCENT
	tjStroke.Parent = touchJumpBtn

	-- 6. Center Event Toast Banner (Tag steals, Mutator shifts, Podium)
	local toastPanel = Instance.new("Frame")
	toastPanel.Name = "ToastBanner"
	toastPanel.AnchorPoint = Vector2.new(0.5, 0)
	toastPanel.Position = UDim2.new(0.5, 0, 0, 108)
	toastPanel.Size = UDim2.fromOffset(480, 68)
	toastPanel.Visible = false
	toastPanel.Parent = screenGui
	local toastStroke = stylePanel(toastPanel, 12, GOLD_ACCENT)

	local toastHeadline = makeLabel(
		"Headline",
		UDim2.fromScale(0.92, 0.48),
		UDim2.fromScale(0.04, 0.08),
		Enum.Font.GothamBlack,
		GOLD_ACCENT,
		Enum.TextXAlignment.Center,
		toastPanel
	)
	local toastSubline = makeLabel(
		"Subline",
		UDim2.fromScale(0.92, 0.34),
		UDim2.fromScale(0.04, 0.56),
		Enum.Font.GothamBold,
		TEXT_MAIN,
		Enum.TextXAlignment.Center,
		toastPanel
	)

	local toastRemaining = 0
	local cycleCallback: (() -> ())? = nil
	local jumpCallback: (() -> ())? = nil

	mutatorBtn.Activated:Connect(function()
		if cycleCallback ~= nil then
			cycleCallback()
		end
	end)

	touchJumpBtn.Activated:Connect(function()
		if jumpCallback ~= nil then
			jumpCallback()
		end
	end)

	local handle = {} :: HudControllerHandle

	function handle:bindActions(onCycleMutator: () -> (), onJump: () -> ())
		cycleCallback = onCycleMutator
		jumpCallback = onJump
	end

	function handle:showToast(
		headline: string,
		subline: string,
		accentColor: Color3,
		duration: number?
	)
		toastHeadline.Text = headline
		toastHeadline.TextColor3 = accentColor
		toastSubline.Text = subline
		toastStroke.Color = accentColor
		toastPanel.Visible = true
		toastRemaining = duration or 3.2
	end

	function handle:update(state: HudUpdateState, dt: number)
		if toastRemaining > 0 then
			toastRemaining -= dt
			if toastRemaining <= 0 then
				toastPanel.Visible = false
			end
		end

		local mutSpec = GyroidConfig.Mutators[state.mutatorId] or GyroidConfig.Mutators.Standard
		timerLabel.Text = formatClock(state.phaseTimer)
		mutatorLabel.Text = string.upper(mutSpec.title)

		if state.phase == "Intermission" then
			roleBanner.Text = "INTERMISSION — NEXT MANIFOLD LOADING"
			roleBanner.TextColor3 = GOLD_ACCENT
			topStroke.Color = GOLD_ACCENT
		elseif state.role == "Chaser" then
			roleBanner.Text = if state.immune
				then "YOU ARE [IT] — IMMUNITY COOLDOWN"
				else "YOU ARE [IT] — INTERCEPT & STEAL STREAKS!"
			roleBanner.TextColor3 = CRIMSON_ACCENT
			topStroke.Color = CRIMSON_ACCENT
			speedStroke.Color = CRIMSON_ACCENT
		else
			roleBanner.Text = if state.immune
				then "ESCAPE SURGE — TAG IMMUNE!"
				else "RUNNER — CHAIN COINS & EVADE [IT]"
			roleBanner.TextColor3 = CYAN_ACCENT
			topStroke.Color = CYAN_ACCENT
			speedStroke.Color = CYAN_ACCENT
		end

		speedValueLabel.Text = string.format("%d STUDS/S", math.floor(state.speed + 0.5))
		multValueLabel.Text = string.format("%.2fx", state.multiplier)
		multValueLabel.TextColor3 = if state.streakCount >= 10 then GOLD_ACCENT else CYAN_ACCENT

		local speedRatio = math.clamp(state.speed / GyroidConfig.BoostPadSpeed, 0.03, 1)
		speedBarFill.Size = UDim2.fromScale(speedRatio, 1)
		speedBarFill.BackgroundColor3 = if state.speed > 86 then GOLD_ACCENT else CYAN_ACCENT

		local streakRatio = if state.streakCount > 0
			then math.clamp(state.streakTimer / GyroidConfig.StreakTimeoutSeconds, 0, 1)
			else 0
		streakBarFill.Size = UDim2.fromScale(streakRatio, 1)

		jackpotLabel.Text = string.format(
			"SCORE: %d   |   STREAK: %d   |   JACKPOT: %d",
			state.score,
			state.streakCount,
			state.jackpot
		)

		-- 3D Toroidal Proximity Radar (creates tension when an opponent is 12 studs away across a fold!)
		if state.nearestAlertDist ~= nil and state.nearestAlertName ~= nil then
			local d = math.floor((state.nearestAlertDist :: number) + 0.5)
			if state.role == "Runner" then
				radarLabel.Text = string.format(
					"3D CHASER RADAR: %s — %d studs",
					state.nearestAlertName :: string,
					d
				)
				local danger = d < 36
				radarStroke.Color = if danger then CRIMSON_ACCENT else TEXT_DIM
				radarLabel.TextColor3 = if danger then CRIMSON_ACCENT else TEXT_MAIN
			else
				radarLabel.Text = string.format(
					"NEAREST RUNNER: %s — %d studs",
					state.nearestAlertName :: string,
					d
				)
				radarStroke.Color = if d < 36 then GOLD_ACCENT else CRIMSON_ACCENT
				radarLabel.TextColor3 = TEXT_MAIN
			end
		else
			radarLabel.Text = "SCANNING TORUS MANIFOLD..."
			radarStroke.Color = TEXT_DIM
			radarLabel.TextColor3 = TEXT_DIM
		end

		for i = 1, #rowLabels do
			local entry = state.leaderboard[i]
			local lbl = rowLabels[i]
			if entry == nil then
				lbl.Text = ""
			else
				local tagPrefix = if entry.role == "Chaser" then "[IT] " else ""
				local youMarker = if entry.id == state.localId then " <" else ""
				lbl.Text = string.format(
					"#%d %s%s — %d (%.1fx)%s",
					i,
					tagPrefix,
					entry.name,
					entry.score,
					entry.mult,
					youMarker
				)
				if entry.id == state.localId then
					lbl.TextColor3 = GOLD_ACCENT
				elseif entry.role == "Chaser" then
					lbl.TextColor3 = CRIMSON_ACCENT
				else
					lbl.TextColor3 = TEXT_MAIN
				end
			end
		end
	end

	function handle:destroy()
		screenGui:Destroy()
	end

	return handle
end

return HudController
