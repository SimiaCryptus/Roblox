--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Remotes")
sharedFolder:WaitForChild("Types")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local DiagnosticUi = {}
DiagnosticUi.__index = DiagnosticUi

export type Callbacks = {
	onAdminCommand: (payload: Remotes.AdminCommandPayload) -> (),
	fetchReport: (citizenId: string) -> Types.DiagnosticReport?,
	fetchOverview: () -> { Remotes.CitizenDirectoryItem },
}

type BarWidget = {
	container: Frame,
	fill: Frame,
	valueLabel: TextLabel,
}

export type DiagnosticUiController = {
	screenGui: ScreenGui,
	clockLabel: TextLabel,
	metaLabel: TextLabel,
	directoryToggleBtn: TextButton,
	speedButtons: { [string]: TextButton },
	directoryFrame: Frame,
	directoryList: ScrollingFrame,
	modalFrame: Frame,
	structuredPane: Frame,
	rawPane: Frame,
	rawTextBox: TextBox,
	structuredTabBtn: TextButton,
	rawTabBtn: TextButton,
	titleLabel: TextLabel,
	originBadge: TextLabel,
	speechQuoteLabel: TextLabel,
	identityDetailsLabel: TextLabel,
	statusBanner: Frame,
	statusTitleLabel: TextLabel,
	statusSubLabel: TextLabel,
	orderLabel: TextLabel,
	energyBar: BarWidget,
	hungerBar: BarWidget,
	bowelBar: BarWidget,
	workBar: BarWidget,
	timelineScroll: ScrollingFrame,
	planScroll: ScrollingFrame,
	activeCitizenId: string?,
	activeTab: "Structured" | "Raw",
	directoryOpen: boolean,
	lastOpenedClock: number,
	callbacks: Callbacks,
}

local BG_DARK = Color3.fromRGB(16, 20, 28)
local BG_PANEL = Color3.fromRGB(24, 30, 40)
local BG_CARD = Color3.fromRGB(31, 38, 52)
local BORDER_SUBTLE = Color3.fromRGB(58, 70, 92)
local TEXT_PRIMARY = Color3.fromRGB(240, 244, 250)
local TEXT_MUTED = Color3.fromRGB(168, 180, 200)
local ACCENT_CYAN = Color3.fromRGB(88, 204, 250)
local ACCENT_GREEN = Color3.fromRGB(82, 214, 134)
local ACCENT_AMBER = Color3.fromRGB(246, 184, 76)
local ACCENT_ORANGE = Color3.fromRGB(244, 146, 74)
local ACCENT_RED = Color3.fromRGB(242, 96, 96)

local function addCorner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

local function addStroke(inst: GuiObject, color: Color3, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
end

local function makeButton(
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2,
	bgColor: Color3,
	textColor: Color3?
): TextButton
	local btn = Instance.new("TextButton")
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bgColor
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = true
	btn.Font = Enum.Font.GothamBold
	btn.Text = text
	btn.TextColor3 = textColor or TEXT_PRIMARY
	btn.TextSize = 12
	btn.Parent = parent
	addCorner(btn, 6)
	return btn
end

local function makeProgressBar(
	parent: Instance,
	labelText: string,
	pos: UDim2,
	size: UDim2
): BarWidget
	local container = Instance.new("Frame")
	container.Size = size
	container.Position = pos
	container.BackgroundTransparency = 1
	container.Parent = parent

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(0.46, 0, 0, 15)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = labelText
	title.TextColor3 = TEXT_MUTED
	title.TextSize = 10
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Parent = container

	local valLbl = Instance.new("TextLabel")
	valLbl.Size = UDim2.new(0.54, 0, 0, 15)
	valLbl.Position = UDim2.fromScale(0.46, 0)
	valLbl.BackgroundTransparency = 1
	valLbl.Font = Enum.Font.Code
	valLbl.Text = "0%"
	valLbl.TextColor3 = TEXT_PRIMARY
	valLbl.TextSize = 10
	valLbl.TextXAlignment = Enum.TextXAlignment.Right
	valLbl.TextTruncate = Enum.TextTruncate.AtEnd
	valLbl.Parent = container

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 9)
	track.Position = UDim2.fromOffset(0, 18)
	track.BackgroundColor3 = Color3.fromRGB(14, 18, 24)
	track.BorderSizePixel = 0
	track.Parent = container
	addCorner(track, 5)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0.5, 1)
	fill.BackgroundColor3 = ACCENT_CYAN
	fill.BorderSizePixel = 0
	fill.Parent = track
	addCorner(fill, 5)

	return {
		container = container,
		fill = fill,
		valueLabel = valLbl,
	}
end

local function clearListChildren(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function DiagnosticUi.create(callbacks: Callbacks): DiagnosticUiController
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local old = playerGui:FindFirstChild("CityDiagnosticHud")
	if old ~= nil then
		old:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "CityDiagnosticHud"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.DisplayOrder = 10
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	-- 1. Top Simulation Telemetry & Control Bar
	local topBar = Instance.new("Frame")
	topBar.Name = "TopHud"
	topBar.AnchorPoint = Vector2.new(0.5, 0)
	topBar.Size = UDim2.new(0.96, 0, 0, 48)
	topBar.Position = UDim2.new(0.5, 0, 0, 8)
	topBar.BackgroundColor3 = BG_DARK
	topBar.BackgroundTransparency = 0.08
	topBar.BorderSizePixel = 0
	topBar.Parent = screenGui
	addCorner(topBar, 10)
	addStroke(topBar, BORDER_SUBTLE, 1)

	local topBarConstraint = Instance.new("UISizeConstraint")
	topBarConstraint.MaxSize = Vector2.new(790, 48)
	topBarConstraint.Parent = topBar

	local clockLabel = Instance.new("TextLabel")
	clockLabel.Size = UDim2.fromOffset(145, 24)
	clockLabel.Position = UDim2.fromOffset(12, 4)
	clockLabel.BackgroundTransparency = 1
	clockLabel.Font = Enum.Font.Code
	clockLabel.Text = "DAY 1 | 06:30"
	clockLabel.TextColor3 = ACCENT_CYAN
	clockLabel.TextSize = 15
	clockLabel.TextXAlignment = Enum.TextXAlignment.Left
	clockLabel.Parent = topBar

	local metaLabel = Instance.new("TextLabel")
	metaLabel.Size = UDim2.fromOffset(235, 16)
	metaLabel.Position = UDim2.fromOffset(12, 27)
	metaLabel.BackgroundTransparency = 1
	metaLabel.Font = Enum.Font.Gotham
	metaLabel.Text = "24 Citizens | [E] / Click NPC to Talk"
	metaLabel.TextColor3 = TEXT_MUTED
	metaLabel.TextSize = 11
	metaLabel.TextXAlignment = Enum.TextXAlignment.Left
	metaLabel.Parent = topBar

	local controlsContainer = Instance.new("Frame")
	controlsContainer.AnchorPoint = Vector2.new(1, 0.5)
	controlsContainer.Size = UDim2.fromOffset(524, 32)
	controlsContainer.Position = UDim2.new(1, -10, 0.5, 0)
	controlsContainer.BackgroundTransparency = 1
	controlsContainer.Parent = topBar

	local controlsLayout = Instance.new("UIListLayout")
	controlsLayout.FillDirection = Enum.FillDirection.Horizontal
	controlsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	controlsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	controlsLayout.Padding = UDim.new(0, 5)
	controlsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	controlsLayout.Parent = controlsContainer

	local speedButtons: { [string]: TextButton } = {}
	local speedSpecs: {
		{
			order: number,
			key: string,
			label: string,
			action: "Speed0x" | "Speed1x" | "Speed5x" | "Speed20x",
		}
	} =
		{
			{ order = 1, key = "0", label = "Pause", action = "Speed0x" },
			{ order = 2, key = "1", label = "1x", action = "Speed1x" },
			{ order = 3, key = "5", label = "5x", action = "Speed5x" },
			{ order = 4, key = "20", label = "20x", action = "Speed20x" },
		}

	for _, spec in speedSpecs do
		local w = if spec.key == "0" then 50 else 36
		local btn = makeButton(
			controlsContainer,
			spec.label,
			UDim2.fromOffset(w, 30),
			UDim2.fromOffset(0, 0),
			BG_CARD
		)
		btn.LayoutOrder = spec.order
		speedButtons[spec.key] = btn
		btn.Activated:Connect(function()
			callbacks.onAdminCommand({ action = spec.action })
		end)
	end

	local mealBtn = makeButton(
		controlsContainer,
		"Meal Rush!",
		UDim2.fromOffset(86, 30),
		UDim2.fromOffset(0, 0),
		Color3.fromRGB(134, 88, 36),
		Color3.fromRGB(255, 236, 198)
	)
	mealBtn.LayoutOrder = 5
	mealBtn.Activated:Connect(function()
		callbacks.onAdminCommand({ action = "MealRush" })
	end)

	local coffeeBtn = makeButton(
		controlsContainer,
		"Coffee Rush!",
		UDim2.fromOffset(94, 30),
		UDim2.fromOffset(0, 0),
		Color3.fromRGB(116, 64, 44),
		Color3.fromRGB(255, 226, 202)
	)
	coffeeBtn.LayoutOrder = 6
	coffeeBtn.Activated:Connect(function()
		callbacks.onAdminCommand({ action = "CoffeeRush" })
	end)

	local directoryToggleBtn = makeButton(
		controlsContainer,
		"Citizens (24)",
		UDim2.fromOffset(102, 30),
		UDim2.fromOffset(0, 0),
		Color3.fromRGB(44, 82, 128)
	)
	directoryToggleBtn.LayoutOrder = 7

	-- 2. Collapsible Citizen Directory Drawer (Left Side)
	local directoryFrame = Instance.new("Frame")
	directoryFrame.Name = "CitizenDirectory"
	directoryFrame.Size = UDim2.new(0, 326, 0.76, 0)
	directoryFrame.Position = UDim2.fromOffset(12, 66)
	directoryFrame.BackgroundColor3 = BG_DARK
	directoryFrame.BackgroundTransparency = 0.05
	directoryFrame.Visible = false
	directoryFrame.Parent = screenGui
	addCorner(directoryFrame, 10)
	addStroke(directoryFrame, BORDER_SUBTLE, 1)

	local dirSizeConstraint = Instance.new("UISizeConstraint")
	dirSizeConstraint.MaxSize = Vector2.new(326, 480)
	dirSizeConstraint.Parent = directoryFrame

	local dirHeader = Instance.new("TextLabel")
	dirHeader.Size = UDim2.new(1, -20, 0, 30)
	dirHeader.Position = UDim2.fromOffset(12, 5)
	dirHeader.BackgroundTransparency = 1
	dirHeader.Font = Enum.Font.GothamBold
	dirHeader.Text = "CITIZEN DIRECTORY (Talk / Visit)"
	dirHeader.TextColor3 = TEXT_PRIMARY
	dirHeader.TextSize = 12
	dirHeader.TextXAlignment = Enum.TextXAlignment.Left
	dirHeader.Parent = directoryFrame

	local directoryList = Instance.new("ScrollingFrame")
	directoryList.Size = UDim2.new(1, -16, 1, -42)
	directoryList.Position = UDim2.fromOffset(8, 36)
	directoryList.BackgroundTransparency = 1
	directoryList.BorderSizePixel = 0
	directoryList.ScrollBarThickness = 5
	directoryList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	directoryList.CanvasSize = UDim2.fromOffset(0, 0)
	directoryList.Parent = directoryFrame

	local dirLayout = Instance.new("UIListLayout")
	dirLayout.Padding = UDim.new(0, 5)
	dirLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dirLayout.Parent = directoryList

	-- 3. Main NPC Diagnostic Report Modal (Responsive to viewport size!)
	local modalFrame = Instance.new("Frame")
	modalFrame.Name = "DiagnosticModal"
	modalFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	modalFrame.Size = UDim2.fromScale(0.92, 0.82)
	modalFrame.Position = UDim2.fromScale(0.5, 0.53)
	modalFrame.BackgroundColor3 = BG_DARK
	modalFrame.BackgroundTransparency = 0.02
	modalFrame.Visible = false
	modalFrame.Parent = screenGui
	addCorner(modalFrame, 12)
	addStroke(modalFrame, ACCENT_CYAN, 1.5)

	local modalConstraint = Instance.new("UISizeConstraint")
	modalConstraint.MinSize = Vector2.new(540, 360)
	modalConstraint.MaxSize = Vector2.new(820, 550)
	modalConstraint.Parent = modalFrame

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -395, 0, 24)
	titleLabel.Position = UDim2.fromOffset(16, 10)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.Text = "CITIZEN DIAGNOSTIC REPORT"
	titleLabel.TextColor3 = TEXT_PRIMARY
	titleLabel.TextSize = 17
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.Parent = modalFrame

	local originBadge = Instance.new("TextLabel")
	originBadge.Size = UDim2.fromOffset(230, 20)
	originBadge.Position = UDim2.fromOffset(16, 35)
	originBadge.BackgroundColor3 = BG_CARD
	originBadge.Font = Enum.Font.Code
	originBadge.Text = "Procedural Citizen"
	originBadge.TextColor3 = ACCENT_CYAN
	originBadge.TextSize = 11
	originBadge.Parent = modalFrame
	addCorner(originBadge, 5)

	local structuredTabBtn = makeButton(
		modalFrame,
		"Structured Telemetry",
		UDim2.fromOffset(142, 28),
		UDim2.new(1, -368, 0, 12),
		Color3.fromRGB(48, 96, 148)
	)
	local rawTabBtn = makeButton(
		modalFrame,
		"Raw Text Report",
		UDim2.fromOffset(124, 28),
		UDim2.new(1, -220, 0, 12),
		BG_CARD
	)
	local closeBtn = makeButton(
		modalFrame,
		"Close [X]",
		UDim2.fromOffset(82, 28),
		UDim2.new(1, -90, 0, 12),
		Color3.fromRGB(126, 46, 52)
	)

	-- Spoken Quote Banner right below title
	local speechBanner = Instance.new("Frame")
	speechBanner.Size = UDim2.new(1, -32, 0, 34)
	speechBanner.Position = UDim2.fromOffset(16, 60)
	speechBanner.BackgroundColor3 = Color3.fromRGB(28, 42, 58)
	speechBanner.BorderSizePixel = 0
	speechBanner.Parent = modalFrame
	addCorner(speechBanner, 7)

	local speechQuoteLabel = Instance.new("TextLabel")
	speechQuoteLabel.Size = UDim2.new(1, -16, 1, -4)
	speechQuoteLabel.Position = UDim2.fromOffset(8, 2)
	speechQuoteLabel.BackgroundTransparency = 1
	speechQuoteLabel.Font = Enum.Font.GothamMedium
	speechQuoteLabel.Text = 'Citizen says: "..."'
	speechQuoteLabel.TextColor3 = Color3.fromRGB(216, 240, 255)
	speechQuoteLabel.TextSize = 11
	speechQuoteLabel.TextWrapped = true
	speechQuoteLabel.TextXAlignment = Enum.TextXAlignment.Left
	speechQuoteLabel.Parent = speechBanner

	-- Structured View Pane
	local structuredPane = Instance.new("Frame")
	structuredPane.Size = UDim2.new(1, -32, 1, -108)
	structuredPane.Position = UDim2.fromOffset(16, 100)
	structuredPane.BackgroundTransparency = 1
	structuredPane.Parent = modalFrame

	local identityCard = Instance.new("Frame")
	identityCard.Size = UDim2.new(0.49, 0, 0, 88)
	identityCard.BackgroundColor3 = BG_PANEL
	identityCard.BorderSizePixel = 0
	identityCard.Parent = structuredPane
	addCorner(identityCard, 8)

	local identityDetailsLabel = Instance.new("TextLabel")
	identityDetailsLabel.Size = UDim2.new(1, -18, 1, -12)
	identityDetailsLabel.Position = UDim2.fromOffset(9, 6)
	identityDetailsLabel.BackgroundTransparency = 1
	identityDetailsLabel.Font = Enum.Font.Code
	identityDetailsLabel.Text = ""
	identityDetailsLabel.TextColor3 = TEXT_PRIMARY
	identityDetailsLabel.TextSize = 11
	identityDetailsLabel.TextWrapped = true
	identityDetailsLabel.TextXAlignment = Enum.TextXAlignment.Left
	identityDetailsLabel.TextYAlignment = Enum.TextYAlignment.Top
	identityDetailsLabel.Parent = identityCard

	local statusBanner = Instance.new("Frame")
	statusBanner.Size = UDim2.new(0.49, 0, 0, 88)
	statusBanner.Position = UDim2.fromScale(0.51, 0)
	statusBanner.BackgroundColor3 = BG_PANEL
	statusBanner.BorderSizePixel = 0
	statusBanner.Parent = structuredPane
	addCorner(statusBanner, 8)

	local statusTitleLabel = Instance.new("TextLabel")
	statusTitleLabel.Size = UDim2.new(1, -18, 0, 20)
	statusTitleLabel.Position = UDim2.fromOffset(9, 5)
	statusTitleLabel.BackgroundTransparency = 1
	statusTitleLabel.Font = Enum.Font.GothamBold
	statusTitleLabel.Text = "ACTIVE STATUS"
	statusTitleLabel.TextColor3 = ACCENT_GREEN
	statusTitleLabel.TextSize = 13
	statusTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusTitleLabel.Parent = statusBanner

	local statusSubLabel = Instance.new("TextLabel")
	statusSubLabel.Size = UDim2.new(1, -18, 1, -30)
	statusSubLabel.Position = UDim2.fromOffset(9, 26)
	statusSubLabel.BackgroundTransparency = 1
	statusSubLabel.Font = Enum.Font.Code
	statusSubLabel.Text = ""
	statusSubLabel.TextColor3 = TEXT_PRIMARY
	statusSubLabel.TextSize = 11
	statusSubLabel.TextWrapped = true
	statusSubLabel.TextXAlignment = Enum.TextXAlignment.Left
	statusSubLabel.TextYAlignment = Enum.TextYAlignment.Top
	statusSubLabel.Parent = statusBanner

	-- 4-Bar Vitals & Routine Order Strip (Energy, Hunger, Bowel, Work Shift)
	local vitalsCard = Instance.new("Frame")
	vitalsCard.Size = UDim2.new(1, 0, 0, 70)
	vitalsCard.Position = UDim2.fromOffset(0, 94)
	vitalsCard.BackgroundColor3 = BG_PANEL
	vitalsCard.BorderSizePixel = 0
	vitalsCard.Parent = structuredPane
	addCorner(vitalsCard, 8)

	local energyBar =
		makeProgressBar(vitalsCard, "ENERGY", UDim2.new(0.015, 0, 0, 7), UDim2.new(0.225, 0, 0, 30))
	local hungerBar = makeProgressBar(
		vitalsCard,
		"HUNGER (FOOD)",
		UDim2.new(0.26, 0, 0, 7),
		UDim2.new(0.23, 0, 0, 30)
	)
	local bowelBar = makeProgressBar(
		vitalsCard,
		"BOWEL (POOP)",
		UDim2.new(0.51, 0, 0, 7),
		UDim2.new(0.23, 0, 0, 30)
	)
	local workBar = makeProgressBar(
		vitalsCard,
		"SHIFT WORK",
		UDim2.new(0.76, 0, 0, 7),
		UDim2.new(0.225, 0, 0, 30)
	)

	local orderLabel = Instance.new("TextLabel")
	orderLabel.Size = UDim2.new(1, -20, 0, 20)
	orderLabel.Position = UDim2.fromOffset(10, 44)
	orderLabel.BackgroundTransparency = 1
	orderLabel.Font = Enum.Font.Code
	orderLabel.Text = "Today's Order: WakeUp -> Eat -> Poop -> Work"
	orderLabel.TextColor3 = ACCENT_AMBER
	orderLabel.TextSize = 11
	orderLabel.TextXAlignment = Enum.TextXAlignment.Left
	orderLabel.TextTruncate = Enum.TextTruncate.AtEnd
	orderLabel.Parent = vitalsCard

	-- Bottom Split: Completed Timeline (Left) & Projected Remaining Plan (Right)
	local timelineCard = Instance.new("Frame")
	timelineCard.Size = UDim2.new(0.51, 0, 1, -172)
	timelineCard.Position = UDim2.fromOffset(0, 172)
	timelineCard.BackgroundColor3 = BG_PANEL
	timelineCard.BorderSizePixel = 0
	timelineCard.Parent = structuredPane
	addCorner(timelineCard, 8)

	local timelineHeader = Instance.new("TextLabel")
	timelineHeader.Size = UDim2.new(1, -16, 0, 22)
	timelineHeader.Position = UDim2.fromOffset(10, 4)
	timelineHeader.BackgroundTransparency = 1
	timelineHeader.Font = Enum.Font.GothamBold
	timelineHeader.Text = "TODAY'S COMPLETED & ACTIVE LOG"
	timelineHeader.TextColor3 = ACCENT_CYAN
	timelineHeader.TextSize = 11
	timelineHeader.TextXAlignment = Enum.TextXAlignment.Left
	timelineHeader.Parent = timelineCard

	local timelineScroll = Instance.new("ScrollingFrame")
	timelineScroll.Size = UDim2.new(1, -12, 1, -30)
	timelineScroll.Position = UDim2.fromOffset(6, 26)
	timelineScroll.BackgroundTransparency = 1
	timelineScroll.BorderSizePixel = 0
	timelineScroll.ScrollBarThickness = 5
	timelineScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	timelineScroll.CanvasSize = UDim2.fromOffset(0, 0)
	timelineScroll.Parent = timelineCard

	local timelineLayout = Instance.new("UIListLayout")
	timelineLayout.Padding = UDim.new(0, 4)
	timelineLayout.SortOrder = Enum.SortOrder.LayoutOrder
	timelineLayout.Parent = timelineScroll

	local planCard = Instance.new("Frame")
	planCard.Size = UDim2.new(0.475, 0, 1, -172)
	planCard.Position = UDim2.new(0.525, 0, 0, 172)
	planCard.BackgroundColor3 = BG_PANEL
	planCard.BorderSizePixel = 0
	planCard.Parent = structuredPane
	addCorner(planCard, 8)

	local planHeader = Instance.new("TextLabel")
	planHeader.Size = UDim2.new(1, -16, 0, 22)
	planHeader.Position = UDim2.fromOffset(10, 4)
	planHeader.BackgroundTransparency = 1
	planHeader.Font = Enum.Font.GothamBold
	planHeader.Text = "REMAINING DAY PLAN & PROJECTIONS"
	planHeader.TextColor3 = ACCENT_GREEN
	planHeader.TextSize = 11
	planHeader.TextXAlignment = Enum.TextXAlignment.Left
	planHeader.Parent = planCard

	local planScroll = Instance.new("ScrollingFrame")
	planScroll.Size = UDim2.new(1, -12, 1, -30)
	planScroll.Position = UDim2.fromOffset(6, 26)
	planScroll.BackgroundTransparency = 1
	planScroll.BorderSizePixel = 0
	planScroll.ScrollBarThickness = 5
	planScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	planScroll.CanvasSize = UDim2.fromOffset(0, 0)
	planScroll.Parent = planCard

	local planLayout = Instance.new("UIListLayout")
	planLayout.Padding = UDim.new(0, 5)
	planLayout.SortOrder = Enum.SortOrder.LayoutOrder
	planLayout.Parent = planScroll

	-- Raw Text Diagnostic Pane
	local rawPane = Instance.new("Frame")
	rawPane.Size = UDim2.new(1, -32, 1, -108)
	rawPane.Position = UDim2.fromOffset(16, 100)
	rawPane.BackgroundColor3 = BG_PANEL
	rawPane.Visible = false
	rawPane.Parent = modalFrame
	addCorner(rawPane, 8)

	local rawScroll = Instance.new("ScrollingFrame")
	rawScroll.Size = UDim2.new(1, -16, 1, -16)
	rawScroll.Position = UDim2.fromOffset(8, 8)
	rawScroll.BackgroundTransparency = 1
	rawScroll.BorderSizePixel = 0
	rawScroll.ScrollBarThickness = 6
	rawScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rawScroll.CanvasSize = UDim2.fromOffset(0, 0)
	rawScroll.Parent = rawPane

	local rawTextBox = Instance.new("TextBox")
	rawTextBox.Size = UDim2.new(1, -10, 0, 0)
	rawTextBox.AutomaticSize = Enum.AutomaticSize.Y
	rawTextBox.BackgroundTransparency = 1
	rawTextBox.ClearTextOnFocus = false
	rawTextBox.TextEditable = false
	rawTextBox.MultiLine = true
	rawTextBox.Font = Enum.Font.Code
	rawTextBox.Text = ""
	rawTextBox.TextColor3 = TEXT_PRIMARY
	rawTextBox.TextSize = 12
	rawTextBox.TextWrapped = true
	rawTextBox.TextXAlignment = Enum.TextXAlignment.Left
	rawTextBox.TextYAlignment = Enum.TextYAlignment.Top
	rawTextBox.Parent = rawScroll

	local controller: DiagnosticUiController = {
		screenGui = screenGui,
		clockLabel = clockLabel,
		metaLabel = metaLabel,
		directoryToggleBtn = directoryToggleBtn,
		speedButtons = speedButtons,
		directoryFrame = directoryFrame,
		directoryList = directoryList,
		modalFrame = modalFrame,
		structuredPane = structuredPane,
		rawPane = rawPane,
		rawTextBox = rawTextBox,
		structuredTabBtn = structuredTabBtn,
		rawTabBtn = rawTabBtn,
		titleLabel = titleLabel,
		originBadge = originBadge,
		speechQuoteLabel = speechQuoteLabel,
		identityDetailsLabel = identityDetailsLabel,
		statusBanner = statusBanner,
		statusTitleLabel = statusTitleLabel,
		statusSubLabel = statusSubLabel,
		orderLabel = orderLabel,
		energyBar = energyBar,
		hungerBar = hungerBar,
		bowelBar = bowelBar,
		workBar = workBar,
		timelineScroll = timelineScroll,
		planScroll = planScroll,
		activeCitizenId = nil,
		activeTab = "Structured",
		directoryOpen = false,
		lastOpenedClock = 0,
		callbacks = callbacks,
	}

	local function setTab(tab: "Structured" | "Raw")
		controller.activeTab = tab
		controller.structuredPane.Visible = (tab == "Structured")
		controller.rawPane.Visible = (tab == "Raw")
		controller.structuredTabBtn.BackgroundColor3 = if tab == "Structured"
			then Color3.fromRGB(48, 96, 148)
			else BG_CARD
		controller.rawTabBtn.BackgroundColor3 = if tab == "Raw"
			then Color3.fromRGB(48, 96, 148)
			else BG_CARD
	end

	structuredTabBtn.Activated:Connect(function()
		setTab("Structured")
	end)
	rawTabBtn.Activated:Connect(function()
		setTab("Raw")
	end)
	closeBtn.Activated:Connect(function()
		DiagnosticUi.closeReport(controller)
	end)

	directoryToggleBtn.Activated:Connect(function()
		controller.directoryOpen = not controller.directoryOpen
		controller.directoryFrame.Visible = controller.directoryOpen
		if controller.directoryOpen then
			DiagnosticUi.refreshDirectory(controller)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if
			not gameProcessed
			and (input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.X)
			and controller.modalFrame.Visible
		then
			DiagnosticUi.closeReport(controller)
		end
	end)

	return controller
end

function DiagnosticUi.updateClock(
	controller: DiagnosticUiController,
	payload: Remotes.ClockSyncPayload
)
	controller.clockLabel.Text = string.format("DAY %d | %s", payload.day, payload.clockText)
	controller.metaLabel.Text = string.format(
		"%d Citizens | %d Cars | %d Bldgs | [E]/Click Talk",
		payload.population,
		payload.carCount,
		payload.buildingCount
	)
	controller.directoryToggleBtn.Text = string.format("Citizens (%d)", payload.population)

	local activeKey = tostring(math.floor(payload.timeScale + 0.5))
	for key, btn in controller.speedButtons do
		btn.BackgroundColor3 = if key == activeKey then Color3.fromRGB(52, 118, 176) else BG_CARD
	end
end

function DiagnosticUi.renderReport(
	controller: DiagnosticUiController,
	report: Types.DiagnosticReport
)
	if controller.activeCitizenId ~= report.citizenId or not controller.modalFrame.Visible then
		controller.lastOpenedClock = os.clock()
	end
	controller.activeCitizenId = report.citizenId
	controller.modalFrame.Visible = true

	controller.titleLabel.Text = string.format(
		"%s (%s) — Day %d @ %s",
		report.displayName,
		report.citizenId,
		report.day,
		report.clockText
	)
	controller.originBadge.Text = " " .. report.originLabel .. " "
	controller.originBadge.TextColor3 = if string.find(report.originLabel, "Friend", 1, true)
			~= nil
		then ACCENT_CYAN
		else TEXT_MUTED

	controller.speechQuoteLabel.Text =
		string.format('%s: "%s"', report.displayName, report.speechSummary)

	controller.identityDetailsLabel.Text = table.concat({
		"Home : " .. report.homeSummary,
		"Job  : " .. report.jobSummary,
		"Car  : " .. report.vehicleSummary,
		"Shift: " .. report.shiftWindowText .. " | " .. report.traitsText,
	}, "\n")

	local isInterrupted = (report.interruptText ~= nil)
	controller.statusTitleLabel.Text = report.currentStatusText
	controller.statusTitleLabel.TextColor3 = if isInterrupted then ACCENT_RED else ACCENT_GREEN

	local statusLines: { string } = {
		"Location : " .. report.locationText,
		"Progress : " .. report.destinationText,
	}
	if report.interruptText ~= nil then
		table.insert(statusLines, "Reason   : " .. report.interruptText)
	elseif report.yesterdaySummary ~= nil then
		table.insert(statusLines, report.yesterdaySummary)
	end
	controller.statusSubLabel.Text = table.concat(statusLines, "\n")

	-- Vitals bars (Energy, Hunger, Bowel, Work Shift)
	local ePct = math.clamp(report.energyPercent, 0, 100)
	controller.energyBar.fill.Size = UDim2.fromScale(ePct / 100, 1)
	controller.energyBar.fill.BackgroundColor3 = if ePct > 45
		then ACCENT_GREEN
		elseif ePct > 20 then ACCENT_AMBER
		else ACCENT_RED
	controller.energyBar.valueLabel.Text = string.format("%d%%", ePct)

	local hPct = math.clamp(report.hungerPercent, 0, 100)
	controller.hungerBar.fill.Size = UDim2.fromScale(hPct / 100, 1)
	controller.hungerBar.fill.BackgroundColor3 = if hPct >= 82
		then ACCENT_RED
		elseif hPct >= 52 then ACCENT_ORANGE
		else ACCENT_GREEN
	controller.hungerBar.valueLabel.Text =
		string.format("%d%% (%dx meals)", hPct, report.mealCountToday)

	local bPct = math.clamp(report.bowelPercent, 0, 100)
	controller.bowelBar.fill.Size = UDim2.fromScale(bPct / 100, 1)
	controller.bowelBar.fill.BackgroundColor3 = if bPct >= 82
		then ACCENT_RED
		elseif bPct >= 52 then ACCENT_AMBER
		else ACCENT_CYAN
	controller.bowelBar.valueLabel.Text =
		string.format("%d%% (%dx poops)", bPct, report.poopCountToday)

	local wPct = math.clamp(report.workCompletionPercent, 0, 100)
	controller.workBar.fill.Size = UDim2.fromScale(wPct / 100, 1)
	controller.workBar.fill.BackgroundColor3 = ACCENT_CYAN
	controller.workBar.valueLabel.Text = report.workProgressText

	controller.orderLabel.Text = string.format(
		"Order Today: [%s]  |  Car Trips: %d  |  Detours: %d  |  Interrupts: %d",
		report.routineOrderText,
		report.carTripsToday,
		report.detoursToday,
		report.interruptsToday
	)

	-- Timeline entries (using plain substring search)
	clearListChildren(controller.timelineScroll)
	for idx, logLine in report.completedLogs do
		local row = Instance.new("TextLabel")
		row.LayoutOrder = idx
		row.Size = UDim2.new(1, -6, 0, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundColor3 = BG_CARD
		row.BackgroundTransparency = if idx == #report.completedLogs then 0.05 else 0.45
		row.BorderSizePixel = 0
		row.Font = Enum.Font.Code
		row.Text = " " .. logLine
		row.TextColor3 = if string.find(logLine, "[!]", 1, true) ~= nil
			then ACCENT_RED
			elseif string.find(logLine, "[~]", 1, true) ~= nil then ACCENT_AMBER
			elseif string.find(logLine, "[C]", 1, true) ~= nil then ACCENT_CYAN
			elseif string.find(logLine, "[E]", 1, true) ~= nil then ACCENT_GREEN
			elseif string.find(logLine, "[P]", 1, true) ~= nil then ACCENT_ORANGE
			else TEXT_PRIMARY
		row.TextSize = 11
		row.TextWrapped = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Parent = controller.timelineScroll
		addCorner(row, 4)

		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 4)
		pad.PaddingBottom = UDim.new(0, 4)
		pad.PaddingLeft = UDim.new(0, 4)
		pad.PaddingRight = UDim.new(0, 4)
		pad.Parent = row
	end

	-- Projected remaining plan steps
	clearListChildren(controller.planScroll)
	for idx, step in report.projectedPlan do
		local card = Instance.new("Frame")
		card.LayoutOrder = idx
		card.Size = UDim2.new(1, -6, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = BG_CARD
		card.BackgroundTransparency = 0.25
		card.BorderSizePixel = 0
		card.Parent = controller.planScroll
		addCorner(card, 5)

		local pad = Instance.new("UIPadding")
		pad.PaddingTop = UDim.new(0, 5)
		pad.PaddingBottom = UDim.new(0, 5)
		pad.PaddingLeft = UDim.new(0, 7)
		pad.PaddingRight = UDim.new(0, 7)
		pad.Parent = card

		local stepText =
			string.format("%s  |  %s\n@ %s", step.timeLabel, step.activity, step.locationName)
		if step.note ~= nil then
			stepText = stepText .. "\n(" .. step.note .. ")"
		end

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 0)
		lbl.AutomaticSize = Enum.AutomaticSize.Y
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.Code
		lbl.Text = stepText
		lbl.TextColor3 = if string.find(step.activity, "bathroom", 1, true) ~= nil
			then ACCENT_AMBER
			elseif string.find(step.activity, "meal", 1, true) ~= nil then ACCENT_GREEN
			else TEXT_PRIMARY
		lbl.TextSize = 11
		lbl.TextWrapped = true
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Parent = card
	end

	controller.rawTextBox.Text = report.formattedText
end

function DiagnosticUi.closeReport(controller: DiagnosticUiController)
	controller.modalFrame.Visible = false
	controller.activeCitizenId = nil
end

function DiagnosticUi.refreshDirectory(controller: DiagnosticUiController)
	local items = controller.callbacks.fetchOverview()
	clearListChildren(controller.directoryList)

	for idx, item in items do
		local row = Instance.new("Frame")
		row.LayoutOrder = idx
		row.Size = UDim2.new(1, -6, 0, 46)
		row.BackgroundColor3 = BG_CARD
		row.BorderSizePixel = 0
		row.Parent = controller.directoryList
		addCorner(row, 6)

		local tag = (if item.origin == "Friend" then "[F] " else "")
			.. (if item.isDriving then "[DRIVING] " elseif item.hasCar then "[CAR] " else "")
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, -118, 0, 20)
		nameLbl.Position = UDim2.fromOffset(8, 4)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.Text = tag .. item.displayName
		nameLbl.TextColor3 = if item.origin == "Friend" then ACCENT_CYAN else TEXT_PRIMARY
		nameLbl.TextSize = 12
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Parent = row

		local subLbl = Instance.new("TextLabel")
		subLbl.Size = UDim2.new(1, -118, 0, 18)
		subLbl.Position = UDim2.fromOffset(8, 24)
		subLbl.BackgroundTransparency = 1
		subLbl.Font = Enum.Font.Code
		subLbl.Text = string.format(
			"%s | Food:%d%% WC:%d%%",
			item.activity,
			item.hungerPercent,
			item.bowelPercent
		)
		subLbl.TextColor3 = if item.isInterrupted then ACCENT_RED else TEXT_MUTED
		subLbl.TextSize = 10
		subLbl.TextXAlignment = Enum.TextXAlignment.Left
		subLbl.TextTruncate = Enum.TextTruncate.AtEnd
		subLbl.Parent = row

		local inspectBtn = makeButton(
			row,
			"Talk",
			UDim2.fromOffset(48, 28),
			UDim2.new(1, -106, 0, 9),
			Color3.fromRGB(46, 86, 134)
		)
		inspectBtn.Activated:Connect(function()
			local rep = controller.callbacks.fetchReport(item.id)
			if rep ~= nil then
				DiagnosticUi.renderReport(controller, rep)
			end
		end)

		local visitBtn = makeButton(
			row,
			"Visit",
			UDim2.fromOffset(48, 28),
			UDim2.new(1, -52, 0, 9),
			Color3.fromRGB(52, 114, 86)
		)
		visitBtn.Activated:Connect(function()
			controller.callbacks.onAdminCommand({
				action = "FocusCitizen",
				citizenId = item.id,
			})
		end)
	end
end

return DiagnosticUi
