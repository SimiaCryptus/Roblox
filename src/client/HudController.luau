--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local CourseData = require(ReplicatedStorage.Shared.CourseData)
local GravityField = require(ReplicatedStorage.Shared.GravityField)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)

export type TelemetrySnapshot = {
	sample: GravityField.GravitySample,
	phaseRemainingSec: number?,
	resonanceCombo: number,
	resonanceMultiplier: number,
	cameraAligned: boolean,
	speedStudsPerSec: number,
}

export type ServerStatePayload = {
	currentStage: number,
	highestStageReached: number,
	totalStages: number,
	deaths: number,
	runStartTimeSec: number,
	completedTimeSec: number?,
	bestTimeSec: number?,
	usedPracticeSkip: boolean,
	eventKind: string,
	forceTeleport: boolean,
}

export type ActionButtons = {
	jumpButton: TextButton,
	respawnButton: TextButton,
	cameraButton: TextButton,
	prevStageButton: TextButton,
	nextStageButton: TextButton,
}

local HudController = {}

local stageTitleLabel: TextLabel? = nil
local stageSubtitleLabel: TextLabel? = nil
local timerLabel: TextLabel? = nil
local progressSegments: { Frame } = {}

local modeValueLabel: TextLabel? = nil
local gForceLabel: TextLabel? = nil
local gForceFill: Frame? = nil
local polarityBadge: TextLabel? = nil
local comboBadge: TextLabel? = nil
local toastLabel: TextLabel? = nil
local toastExpireTime = 0

local actionButtons: ActionButtons? = nil

local latestServerState: ServerStatePayload = {
	currentStage = 1,
	highestStageReached = 1,
	totalStages = #CourseData.CHECKPOINTS,
	deaths = 0,
	runStartTimeSec = 0,
	completedTimeSec = nil,
	bestTimeSec = nil,
	usedPracticeSkip = false,
	eventKind = "init",
	forceTeleport = false,
}

local function addCorner(parent: GuiObject, radiusPx: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radiusPx)
	c.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = 0.25
	s.Parent = parent
end

local function formatElapsed(sec: number): string
	local mins = math.floor(sec / 60)
	local rem = sec - mins * 60
	return string.format("%02d:%04.1f", mins, rem)
end

local function refreshButtonCaptions(cameraAligned: boolean)
	local btns = actionButtons
	if not btns then
		return
	end

	local pref = UserInputService.PreferredInput
	local camState = if cameraAligned then "GRAV CAM" else "WORLD CAM"

	if pref == Enum.PreferredInput.Touch then
		btns.jumpButton.Text = "JUMP"
		btns.respawnButton.Text = "RESET"
		btns.cameraButton.Text = camState
		btns.prevStageButton.Text = "< STAGE"
		btns.nextStageButton.Text = "STAGE >"
		btns.jumpButton.Visible = true
	elseif pref == Enum.PreferredInput.Gamepad then
		btns.jumpButton.Text = "[A] JUMP"
		btns.respawnButton.Text = "[Y] RESET"
		btns.cameraButton.Text = `[X] {camState}`
		btns.prevStageButton.Text = "[D-L] PREV"
		btns.nextStageButton.Text = "[D-R] NEXT"
		btns.jumpButton.Visible = false
	else
		btns.jumpButton.Text = "[SPACE] JUMP"
		btns.respawnButton.Text = "[R] RESET"
		btns.cameraButton.Text = `[C] {camState}`
		btns.prevStageButton.Text = "[ [ ] PREV"
		btns.nextStageButton.Text = "[ ] ] NEXT"
		btns.jumpButton.Visible = false
	end
end

local function bindButtonsToInputContext(btns: ActionButtons)
	local ctx = ReplicatedStorage:WaitForChild(NetProtocol.INPUT_CONTEXT_NAME, 8)
	if not (ctx and ctx:IsA("InputContext")) then
		return
	end

	local function attachUiBinding(actionName: string, button: TextButton)
		local action = ctx:FindFirstChild(actionName)
		if action and action:IsA("InputAction") then
			local existing = action:FindFirstChild("TouchUiBinding")
			if existing then
				existing:Destroy()
			end
			local uiBinding = Instance.new("InputBinding")
			uiBinding.Name = "TouchUiBinding"
			uiBinding.UIButton = button
			uiBinding.Parent = action
		end
	end

	attachUiBinding(NetProtocol.ACTION_JUMP, btns.jumpButton)
	attachUiBinding(NetProtocol.ACTION_RESPAWN, btns.respawnButton)
	attachUiBinding(NetProtocol.ACTION_CAMERA_MODE, btns.cameraButton)
	attachUiBinding(NetProtocol.ACTION_PREV_STAGE, btns.prevStageButton)
	attachUiBinding(NetProtocol.ACTION_NEXT_STAGE, btns.nextStageButton)
end

function HudController.showToast(message: string, color: Color3, durationSec: number)
	local lbl = toastLabel
	if lbl then
		lbl.Text = message
		lbl.TextColor3 = color
		lbl.Visible = true
		toastExpireTime = os.clock() + durationSec
	end
end

function HudController.init(): ActionButtons
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local old = playerGui:FindFirstChild("SingularityDriftHud")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SingularityDriftHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- 1. Top Stage Header Card
	local topCard = Instance.new("Frame")
	topCard.Name = "StageHeader"
	topCard.AnchorPoint = Vector2.new(0.5, 0)
	topCard.Position = UDim2.new(0.5, 0, 0, 10)
	topCard.Size = UDim2.fromOffset(540, 82)
	topCard.BackgroundColor3 = Color3.fromRGB(14, 18, 32)
	topCard.BackgroundTransparency = 0.18
	addCorner(topCard, 12)
	addStroke(topCard, Color3.fromRGB(70, 165, 255), 1.5)
	topCard.Parent = gui

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -24, 0, 26)
	title.Position = UDim2.fromOffset(12, 6)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 18
	title.TextColor3 = Color3.fromRGB(90, 230, 255)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "STAGE 1: THE BREATHING WELL"
	title.Parent = topCard
	stageTitleLabel = title

	local timer = Instance.new("TextLabel")
	timer.Size = UDim2.fromOffset(210, 26)
	timer.Position = UDim2.new(1, -222, 0, 6)
	timer.BackgroundTransparency = 1
	timer.Font = Enum.Font.Code
	timer.TextSize = 15
	timer.TextColor3 = Color3.fromRGB(220, 232, 255)
	timer.TextXAlignment = Enum.TextXAlignment.Right
	timer.Text = "00:00.0 | Deaths: 0"
	timer.Parent = topCard
	timerLabel = timer

	local subtitle = Instance.new("TextLabel")
	subtitle.Size = UDim2.new(1, -24, 0, 22)
	subtitle.Position = UDim2.fromOffset(12, 32)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.GothamMedium
	subtitle.TextSize = 13
	subtitle.TextColor3 = Color3.fromRGB(190, 205, 235)
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextTruncate = Enum.TextTruncate.AtEnd
	subtitle.Text = CourseData.CHECKPOINTS[1].subtitle
	subtitle.Parent = topCard
	stageSubtitleLabel = subtitle

	-- Progress bar segments across all checkpoints
	local barContainer = Instance.new("Frame")
	barContainer.Size = UDim2.new(1, -24, 0, 10)
	barContainer.Position = UDim2.fromOffset(12, 62)
	barContainer.BackgroundTransparency = 1
	barContainer.Parent = topCard

	local totalSegs = #CourseData.CHECKPOINTS
	progressSegments = {}
	for i = 1, totalSegs do
		local seg = Instance.new("Frame")
		local widthScale = 1 / totalSegs
		seg.Size = UDim2.new(widthScale, -4, 1, 0)
		seg.Position = UDim2.fromScale((i - 1) * widthScale, 0)
		seg.BackgroundColor3 = if i == 1
			then Color3.fromRGB(0, 230, 255)
			else Color3.fromRGB(40, 50, 75)
		addCorner(seg, 4)
		seg.Parent = barContainer
		table.insert(progressSegments, seg)
	end

	-- 2. Center Toast Banner
	local toast = Instance.new("TextLabel")
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 102)
	toast.Size = UDim2.fromOffset(460, 36)
	toast.BackgroundColor3 = Color3.fromRGB(14, 20, 36)
	toast.BackgroundTransparency = 0.15
	toast.Font = Enum.Font.GothamBlack
	toast.TextSize = 17
	toast.TextColor3 = Color3.fromRGB(80, 245, 255)
	toast.Visible = false
	addCorner(toast, 10)
	addStroke(toast, Color3.fromRGB(120, 220, 255), 1.5)
	toast.Parent = gui
	toastLabel = toast

	-- 3. Bottom-Left Nonlinear Gravity Telemetry Panel
	local telemetry = Instance.new("Frame")
	telemetry.Name = "GravityTelemetry"
	telemetry.AnchorPoint = Vector2.new(0, 1)
	telemetry.Position = UDim2.new(0, 14, 1, -14)
	telemetry.Size = UDim2.fromOffset(290, 124)
	telemetry.BackgroundColor3 = Color3.fromRGB(14, 18, 32)
	telemetry.BackgroundTransparency = 0.18
	addCorner(telemetry, 12)
	addStroke(telemetry, Color3.fromRGB(80, 145, 235), 1.5)
	telemetry.Parent = gui

	local modeLbl = Instance.new("TextLabel")
	modeLbl.Size = UDim2.new(1, -20, 0, 22)
	modeLbl.Position = UDim2.fromOffset(10, 8)
	modeLbl.BackgroundTransparency = 1
	modeLbl.Font = Enum.Font.GothamBold
	modeLbl.TextSize = 13
	modeLbl.TextColor3 = Color3.fromRGB(150, 210, 255)
	modeLbl.TextXAlignment = Enum.TextXAlignment.Left
	modeLbl.Text = "FIELD: 1.0G STANDARD"
	modeLbl.Parent = telemetry
	modeValueLabel = modeLbl

	local gLbl = Instance.new("TextLabel")
	gLbl.Size = UDim2.new(1, -20, 0, 24)
	gLbl.Position = UDim2.fromOffset(10, 30)
	gLbl.BackgroundTransparency = 1
	gLbl.Font = Enum.Font.Code
	gLbl.TextSize = 17
	gLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	gLbl.TextXAlignment = Enum.TextXAlignment.Left
	gLbl.Text = "MAGNITUDE: 1.00 G  |  0 st/s"
	gLbl.Parent = telemetry
	gForceLabel = gLbl

	local gBarBg = Instance.new("Frame")
	gBarBg.Size = UDim2.new(1, -20, 0, 12)
	gBarBg.Position = UDim2.fromOffset(10, 58)
	gBarBg.BackgroundColor3 = Color3.fromRGB(30, 38, 60)
	addCorner(gBarBg, 6)
	gBarBg.Parent = telemetry

	local gFill = Instance.new("Frame")
	gFill.Size = UDim2.fromScale(0.4, 1)
	gFill.BackgroundColor3 = Color3.fromRGB(0, 225, 255)
	addCorner(gFill, 6)
	gFill.Parent = gBarBg
	gForceFill = gFill

	local polLbl = Instance.new("TextLabel")
	polLbl.Size = UDim2.fromOffset(152, 26)
	polLbl.Position = UDim2.fromOffset(10, 82)
	polLbl.BackgroundColor3 = Color3.fromRGB(24, 38, 64)
	polLbl.Font = Enum.Font.GothamBold
	polLbl.TextSize = 12
	polLbl.TextColor3 = Color3.fromRGB(90, 235, 255)
	polLbl.Text = "POLARITY: +G"
	addCorner(polLbl, 6)
	polLbl.Parent = telemetry
	polarityBadge = polLbl

	local cmbLbl = Instance.new("TextLabel")
	cmbLbl.Size = UDim2.fromOffset(112, 26)
	cmbLbl.Position = UDim2.fromOffset(168, 82)
	cmbLbl.BackgroundColor3 = Color3.fromRGB(18, 56, 44)
	cmbLbl.Font = Enum.Font.GothamBlack
	cmbLbl.TextSize = 12
	cmbLbl.TextColor3 = Color3.fromRGB(60, 255, 165)
	cmbLbl.Text = "COMBO x1"
	cmbLbl.Visible = false
	addCorner(cmbLbl, 6)
	cmbLbl.Parent = telemetry
	comboBadge = cmbLbl

	-- 4. Bottom-Right Cross-Platform Controls Panel
	local controls = Instance.new("Frame")
	controls.Name = "ActionControls"
	controls.AnchorPoint = Vector2.new(1, 1)
	controls.Position = UDim2.new(1, -14, 1, -14)
	controls.Size = UDim2.fromOffset(290, 128)
	controls.BackgroundTransparency = 1
	controls.Parent = gui

	local function makeActionBtn(name: string, pos: UDim2, size: UDim2, accent: Color3): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Position = pos
		btn.Size = size
		btn.BackgroundColor3 = Color3.fromRGB(18, 24, 42)
		btn.BackgroundTransparency = 0.14
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 13
		btn.TextColor3 = accent
		btn.AutoButtonColor = true
		addCorner(btn, 8)
		addStroke(btn, accent, 1.4)
		btn.Parent = controls
		return btn
	end

	local jumpBtn = makeActionBtn(
		"JumpBtn",
		UDim2.fromOffset(170, 0),
		UDim2.fromOffset(120, 44),
		Color3.fromRGB(70, 245, 175)
	)
	local respawnBtn = makeActionBtn(
		"RespawnBtn",
		UDim2.fromOffset(0, 50),
		UDim2.fromOffset(140, 36),
		Color3.fromRGB(255, 130, 110)
	)
	local camBtn = makeActionBtn(
		"CameraBtn",
		UDim2.fromOffset(148, 50),
		UDim2.fromOffset(142, 36),
		Color3.fromRGB(110, 215, 255)
	)
	local prevBtn = makeActionBtn(
		"PrevStageBtn",
		UDim2.fromOffset(0, 92),
		UDim2.fromOffset(140, 34),
		Color3.fromRGB(190, 180, 255)
	)
	local nextBtn = makeActionBtn(
		"NextStageBtn",
		UDim2.fromOffset(148, 92),
		UDim2.fromOffset(142, 34),
		Color3.fromRGB(255, 200, 90)
	)

	local btns: ActionButtons = {
		jumpButton = jumpBtn,
		respawnButton = respawnBtn,
		cameraButton = camBtn,
		prevStageButton = prevBtn,
		nextStageButton = nextBtn,
	}
	actionButtons = btns

	gui.Parent = playerGui

	bindButtonsToInputContext(btns)
	refreshButtonCaptions(true)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		refreshButtonCaptions(true)
	end)

	return btns
end

function HudController.applyServerState(payload: ServerStatePayload)
	latestServerState = payload
	local idx = math.clamp(payload.currentStage, 1, #CourseData.CHECKPOINTS)
	local cp = CourseData.CHECKPOINTS[idx]

	if stageTitleLabel then
		stageTitleLabel.Text = cp.title
		stageTitleLabel.TextColor3 =
			Color3.new(cp.accentColor.r, cp.accentColor.g, cp.accentColor.b)
	end
	if stageSubtitleLabel then
		stageSubtitleLabel.Text = cp.subtitle
	end

	for i, seg in progressSegments do
		if i < payload.currentStage then
			seg.BackgroundColor3 = Color3.fromRGB(45, 210, 145)
		elseif i == payload.currentStage then
			seg.BackgroundColor3 = Color3.fromRGB(0, 235, 255)
		elseif i <= payload.highestStageReached then
			seg.BackgroundColor3 = Color3.fromRGB(95, 115, 165)
		else
			seg.BackgroundColor3 = Color3.fromRGB(38, 46, 70)
		end
	end

	if payload.eventKind == "checkpoint" then
		HudController.showToast(
			`CHECKPOINT REACHED — {cp.title}`,
			Color3.fromRGB(80, 245, 255),
			3.0
		)
	elseif payload.eventKind == "victory" then
		local runStr = if payload.completedTimeSec
			then formatElapsed(payload.completedTimeSec)
			else "--"
		local tag = if payload.usedPracticeSkip then " (Practice)" else " — NEW RUN COMPLETE!"
		HudController.showToast(
			`SINGULARITY CONQUERED IN {runStr}{tag}`,
			Color3.fromRGB(255, 205, 55),
			6.0
		)
	elseif payload.eventKind == "warp" then
		local note = if payload.currentStage == 1
			then "FRESH SPEEDRUN STARTED!"
			else `PRACTICE WARP -> STAGE {payload.currentStage}`
		HudController.showToast(note, Color3.fromRGB(210, 165, 255), 2.2)
	end
end

function HudController.getCurrentStage(): number
	return latestServerState.currentStage
end

function HudController.getTotalStages(): number
	return latestServerState.totalStages
end

function HudController.step(nowServerSec: number, snapshot: TelemetrySnapshot)
	if toastLabel and toastLabel.Visible and os.clock() >= toastExpireTime then
		toastLabel.Visible = false
	end

	if timerLabel then
		local elapsed = if latestServerState.completedTimeSec ~= nil
			then latestServerState.completedTimeSec
			else math.max(0, nowServerSec - latestServerState.runStartTimeSec)
		local skipMark = if latestServerState.usedPracticeSkip then " [P]" else ""
		timerLabel.Text = `{formatElapsed(elapsed)}{skipMark} | Deaths: {latestServerState.deaths}`
	end

	local sample = snapshot.sample
	if modeValueLabel then
		modeValueLabel.Text = `FIELD: {sample.modeLabel}`
	end
	if gForceLabel then
		gForceLabel.Text = string.format(
			"MAGNITUDE: %.2f G  |  %d st/s",
			sample.gMultiple,
			math.floor(snapshot.speedStudsPerSec + 0.5)
		)
	end
	if gForceFill then
		local fillRatio = math.clamp(sample.gMultiple / 2.4, 0.05, 1.0)
		gForceFill.Size = UDim2.fromScale(fillRatio, 1)
		if sample.polarity < 0 then
			gForceFill.BackgroundColor3 = Color3.fromRGB(240, 65, 255)
		elseif sample.gMultiple < 0.58 then
			gForceFill.BackgroundColor3 = Color3.fromRGB(50, 245, 255)
		elseif sample.gMultiple < 1.35 then
			gForceFill.BackgroundColor3 = Color3.fromRGB(65, 165, 255)
		else
			gForceFill.BackgroundColor3 = Color3.fromRGB(255, 145, 45)
		end
	end

	if polarityBadge then
		if sample.polarity < 0 then
			local rem = if snapshot.phaseRemainingSec
				then string.format(" (%.1fs)", math.max(0, snapshot.phaseRemainingSec))
				else ""
			polarityBadge.Text = `PHASE INVERTED -G{rem}`
			polarityBadge.BackgroundColor3 = Color3.fromRGB(88, 22, 108)
			polarityBadge.TextColor3 = Color3.fromRGB(255, 145, 255)
		else
			polarityBadge.Text = "POLARITY: +G NORMAL"
			polarityBadge.BackgroundColor3 = Color3.fromRGB(22, 38, 64)
			polarityBadge.TextColor3 = Color3.fromRGB(95, 230, 255)
		end
	end

	if comboBadge then
		if snapshot.resonanceCombo >= 2 then
			comboBadge.Visible = true
			comboBadge.Text = string.format(
				"COMBO x%d (%.2fx)",
				snapshot.resonanceCombo,
				snapshot.resonanceMultiplier
			)
		else
			comboBadge.Visible = false
		end
	end

	refreshButtonCaptions(snapshot.cameraAligned)
end

return HudController
