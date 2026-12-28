--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local EscherCamera = require(script.Parent.EscherCamera)
local GravityController = require(script.Parent.GravityController)
local MatchRules = require(ReplicatedStorage.Shared.MatchRules)
local RobloxAdapter = require(ReplicatedStorage.Shared.RobloxAdapter)
local Types = require(ReplicatedStorage.Shared.Types)

type UnitAxis = Types.UnitAxis
type GameMode = Types.GameMode

export type HudControllerInstance = {
	start: (self: HudControllerInstance) -> (),
	stop: (self: HudControllerInstance) -> (),
}

local HudController = {}

local AXIS_LABELS: { [UnitAxis]: string } = {
	NegY = "-Y (Ivory Floor)",
	PosY = "+Y (Vault Ceiling)",
	PosX = "+X (East Astrolabe Wall)",
	NegX = "-X (West Astrolabe Wall)",
	PosZ = "+Z (South Copper Wall)",
	NegZ = "-Z (North Copper Wall)",
}

type ModeCardInfo = {
	mode: GameMode,
	title: string,
	playersTag: string,
	description: string,
	accent: Color3,
}

local MODE_DESCRIPTIONS: { ModeCardInfo } = {
	{
		mode = "SoloHeist",
		title = "Solo Heist: The Clockwork Labyrinth",
		playersTag = "1 Player",
		description = "Stealth-parkour heist. Bank coins at Sundial Shrines and unlock 2-axis Vaults to open the Exit Prisms while evading AI Pendulum Wardens. Equips the Decoy Chime tool.",
		accent = Color3.fromRGB(218, 178, 86),
	},
	{
		mode = "CrownAndCoin",
		title = "Crown & Coin: Bounty Tag",
		playersTag = "2-4 Players",
		description = "Fast-paced duel. The Crowned Seeker moves faster, cannot collect coins, and uses Crown Sense to track and tag a Runner—passing the Crown and stealing 50% of their carried coins.",
		accent = Color3.fromRGB(232, 154, 72),
	},
	{
		mode = "EscherHunt",
		title = "Escher Hunt: Prison & Rescue Tag",
		playersTag = "4-12 Players",
		description = "Asymmetric team hide-and-seek. Tagged Runners enter an Atrium Prism Cage; teammates free them via an orthogonal wall plate. Runners equip Polarity Snare; Seekers equip Echo Pulse.",
		accent = Color3.fromRGB(110, 186, 238),
	},
	{
		mode = "RelativityInfection",
		title = "Relativity Infection",
		playersTag = "4-12 Players",
		description = "Escalating survival tag. Tagged Runners convert into Seekers and flip onto an orthogonal gravity axis while surviving Runners earn 2x-3x coin banking multipliers.",
		accent = Color3.fromRGB(228, 102, 102),
	},
}

function HudController.new(
	cameraController: EscherCamera.EscherCameraController,
	gravityController: GravityController.GravityControllerInstance
): HudControllerInstance
	local localPlayer = Players.LocalPlayer
	local connections: { RBXScriptConnection } = {}
	local screenGui: ScreenGui? = nil
	local modalOpen = false

	local controller = {} :: any

	local function sendActionRequest(actionName: string, arg: any?)
		local remotes = ReplicatedStorage:FindFirstChild("RelativityRemotes")
		if remotes then
			local actionRemote = remotes:FindFirstChild("PlayerAction")
			if actionRemote and actionRemote:IsA("RemoteEvent") then
				actionRemote:FireServer(actionName, arg)
			end
		end
	end

	local function makeLabel(
		parent: Instance,
		name: string,
		pos: UDim2,
		size: UDim2,
		textSize: number,
		bold: boolean
	): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Name = name
		lbl.BackgroundTransparency = 1
		lbl.Position = pos
		lbl.Size = size
		lbl.Font = if bold then Enum.Font.GothamBold else Enum.Font.GothamMedium
		lbl.TextSize = textSize
		lbl.TextColor3 = Color3.fromRGB(242, 236, 222)
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = ""
		lbl.Parent = parent
		return lbl
	end

	local function makeButton(
		parent: Instance,
		name: string,
		text: string,
		pos: UDim2,
		size: UDim2,
		bgColor: Color3
	): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Position = pos
		btn.Size = size
		btn.BackgroundColor3 = bgColor
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextColor3 = Color3.fromRGB(246, 242, 230)
		btn.Text = text
		btn.Parent = parent

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 7)
		corner.Parent = btn
		return btn
	end

	function controller.start(_self: HudControllerInstance)
		controller:stop()

		local playerGui = localPlayer:WaitForChild("PlayerGui")
		local gui = Instance.new("ScreenGui")
		gui.Name = "RelativityHUD"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = false
		gui.Parent = playerGui
		screenGui = gui

		-- Comfort Vignette Frame (pulses softly during Crisp Snap gravity transitions)
		local comfortVignette = Instance.new("Frame")
		comfortVignette.Name = "ComfortVignette"
		comfortVignette.Size = UDim2.fromScale(1, 1)
		comfortVignette.BackgroundTransparency = 1
		comfortVignette.Visible = false
		comfortVignette.Parent = gui

		local vignetteStroke = Instance.new("UIStroke")
		vignetteStroke.Thickness = 42
		vignetteStroke.Color = Color3.fromRGB(14, 16, 22)
		vignetteStroke.Transparency = 1
		vignetteStroke.Parent = comfortVignette

		-- Compact Top-Left Escher Status Panel
		local statusFrame = Instance.new("Frame")
		statusFrame.Name = "StatusPanel"
		statusFrame.Position = UDim2.fromOffset(16, 14)
		statusFrame.Size = UDim2.fromOffset(355, 164)
		statusFrame.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
		statusFrame.BackgroundTransparency = 0.16
		statusFrame.Parent = gui

		local statusCorner = Instance.new("UICorner")
		statusCorner.CornerRadius = UDim.new(0, 10)
		statusCorner.Parent = statusFrame

		local statusStroke = Instance.new("UIStroke")
		statusStroke.Thickness = 2
		statusStroke.Color = Color3.fromRGB(217, 177, 89)
		statusStroke.Parent = statusFrame

		local modeLabel = makeLabel(
			statusFrame,
			"ModeLabel",
			UDim2.fromOffset(14, 10),
			UDim2.new(1, -28, 0, 22),
			15,
			true
		)
		local roleLabel = makeLabel(
			statusFrame,
			"RoleLabel",
			UDim2.fromOffset(14, 34),
			UDim2.new(1, -28, 0, 20),
			13,
			true
		)
		local coinsLabel = makeLabel(
			statusFrame,
			"CoinsLabel",
			UDim2.fromOffset(14, 57),
			UDim2.new(1, -28, 0, 22),
			14,
			true
		)
		local quotaLabel = makeLabel(
			statusFrame,
			"QuotaLabel",
			UDim2.fromOffset(14, 81),
			UDim2.new(1, -28, 0, 20),
			12,
			false
		)
		local downLabel = makeLabel(
			statusFrame,
			"DownLabel",
			UDim2.fromOffset(14, 105),
			UDim2.new(1, -28, 0, 20),
			13,
			true
		)
		local leapLabel = makeLabel(
			statusFrame,
			"LeapLabel",
			UDim2.fromOffset(14, 129),
			UDim2.new(1, -28, 0, 20),
			12,
			false
		)

		-- Sleek Top-Right Trigger Pill for the Popout Game Modes & Rules Menu
		local openModesBtn = makeButton(
			gui,
			"OpenModesButton",
			"Game Modes & Rules [M]",
			UDim2.new(1, -196, 0, 14),
			UDim2.fromOffset(180, 36),
			Color3.fromRGB(34, 39, 49)
		)
		local openModesStroke = Instance.new("UIStroke")
		openModesStroke.Thickness = 1.6
		openModesStroke.Color = Color3.fromRGB(217, 177, 89)
		openModesStroke.Parent = openModesBtn

		-- Center Banner for round results / head-start alerts
		local bannerLabel = Instance.new("TextLabel")
		bannerLabel.Name = "BannerLabel"
		bannerLabel.AnchorPoint = Vector2.new(0.5, 0)
		bannerLabel.Position = UDim2.new(0.5, 0, 0, 16)
		bannerLabel.Size = UDim2.fromOffset(480, 40)
		bannerLabel.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
		bannerLabel.BackgroundTransparency = 0.18
		bannerLabel.Font = Enum.Font.GothamBold
		bannerLabel.TextSize = 15
		bannerLabel.TextColor3 = Color3.fromRGB(255, 221, 128)
		bannerLabel.Text = ""
		bannerLabel.Visible = false
		bannerLabel.Parent = gui

		local bannerCorner = Instance.new("UICorner")
		bannerCorner.CornerRadius = UDim.new(0, 8)
		bannerCorner.Parent = bannerLabel

		-- Popout Game Modes, Descriptions & Comfort Modal (Centered)
		local modalBackdrop = Instance.new("Frame")
		modalBackdrop.Name = "ModesModalBackdrop"
		modalBackdrop.Size = UDim2.fromScale(1, 1)
		modalBackdrop.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
		modalBackdrop.BackgroundTransparency = 0.42
		modalBackdrop.Visible = false
		modalBackdrop.Parent = gui

		local modalCard = Instance.new("Frame")
		modalCard.Name = "ModesModalCard"
		modalCard.AnchorPoint = Vector2.new(0.5, 0.5)
		modalCard.Position = UDim2.fromScale(0.5, 0.5)
		modalCard.Size = UDim2.fromOffset(650, 488)
		modalCard.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
		modalCard.Parent = modalBackdrop

		local modalCorner = Instance.new("UICorner")
		modalCorner.CornerRadius = UDim.new(0, 12)
		modalCorner.Parent = modalCard

		local modalStroke = Instance.new("UIStroke")
		modalStroke.Thickness = 2
		modalStroke.Color = Color3.fromRGB(217, 177, 89)
		modalStroke.Parent = modalCard

		local modalTitle = makeLabel(
			modalCard,
			"ModalTitle",
			UDim2.fromOffset(20, 14),
			UDim2.new(1, -130, 0, 26),
			18,
			true
		)
		modalTitle.Text = "RELATIVITY — GAME MODES & LABYRINTH RULES"

		local modalSubtitle = makeLabel(
			modalCard,
			"ModalSubtitle",
			UDim2.fromOffset(20, 40),
			UDim2.new(1, -40, 0, 18),
			12,
			false
		)
		modalSubtitle.TextColor3 = Color3.fromRGB(194, 188, 174)
		modalSubtitle.Text =
			"Walk curved Escher ramps or press Q / mid-air Space to claim walls. Mode-specific tools appear in your Roblox hotbar."

		local closeModalBtn = makeButton(
			modalCard,
			"CloseModalBtn",
			"Close [M]",
			UDim2.new(1, -104, 0, 14),
			UDim2.fromOffset(86, 30),
			Color3.fromRGB(72, 56, 58)
		)

		local modeActionButtons: { [GameMode]: TextButton } = {}
		local modeCardStrokes: { [GameMode]: UIStroke } = {}

		for idx, info in MODE_DESCRIPTIONS do
			local rowY = 68 + (idx - 1) * 90
			local card = Instance.new("Frame")
			card.Name = `ModeCard_{info.mode}`
			card.Position = UDim2.fromOffset(18, rowY)
			card.Size = UDim2.fromOffset(614, 80)
			card.BackgroundColor3 = Color3.fromRGB(33, 38, 48)
			card.Parent = modalCard

			local cardCorner = Instance.new("UICorner")
			cardCorner.CornerRadius = UDim.new(0, 8)
			cardCorner.Parent = card

			local cardStroke = Instance.new("UIStroke")
			cardStroke.Thickness = 1.5
			cardStroke.Color = Color3.fromRGB(68, 76, 92)
			cardStroke.Parent = card
			modeCardStrokes[info.mode] = cardStroke

			local titleLbl = makeLabel(
				card,
				"Title",
				UDim2.fromOffset(14, 8),
				UDim2.fromOffset(440, 20),
				14,
				true
			)
			titleLbl.Text = `{info.title}  •  {info.playersTag}`
			titleLbl.TextColor3 = info.accent

			local descLbl = makeLabel(
				card,
				"Description",
				UDim2.fromOffset(14, 30),
				UDim2.fromOffset(452, 44),
				12,
				false
			)
			descLbl.TextWrapped = true
			descLbl.TextYAlignment = Enum.TextYAlignment.Top
			descLbl.TextColor3 = Color3.fromRGB(224, 218, 206)
			descLbl.Text = info.description

			local switchBtn = makeButton(
				card,
				"SwitchBtn",
				"Play Mode",
				UDim2.new(1, -130, 0.5, -17),
				UDim2.fromOffset(116, 34),
				Color3.fromRGB(58, 86, 114)
			)
			modeActionButtons[info.mode] = switchBtn

			switchBtn.Activated:Connect(function()
				sendActionRequest("SelectMode", info.mode)
				modalOpen = false
				modalBackdrop.Visible = false
			end)
		end

		-- Modal Footer: New Seed & Camera Comfort Toggle
		local nextSeedBtn = makeButton(
			modalCard,
			"NextSeedBtn",
			"New Labyrinth Seed (Next Floor)",
			UDim2.fromOffset(18, 438),
			UDim2.fromOffset(240, 34),
			Color3.fromRGB(52, 98, 78)
		)

		local comfortBtn = makeButton(
			modalCard,
			"ComfortBtn",
			"Camera Transition: Smooth Flow",
			UDim2.fromOffset(270, 438),
			UDim2.fromOffset(226, 34),
			Color3.fromRGB(64, 70, 86)
		)

		local controlsHint = makeLabel(
			modalCard,
			"ControlsHint",
			UDim2.fromOffset(508, 438),
			UDim2.fromOffset(126, 34),
			11,
			false
		)
		controlsHint.TextWrapped = true
		controlsHint.TextColor3 = Color3.fromRGB(186, 180, 168)
		controlsHint.Text = "RMB: Orbit\nShift: Sprint | C: Crouch"

		local function setModalOpen(open: boolean)
			modalOpen = open
			modalBackdrop.Visible = open
		end

		openModesBtn.Activated:Connect(function()
			setModalOpen(not modalOpen)
		end)
		closeModalBtn.Activated:Connect(function()
			setModalOpen(false)
		end)
		nextSeedBtn.Activated:Connect(function()
			sendActionRequest("NextDelveSeed")
			setModalOpen(false)
		end)
		comfortBtn.Activated:Connect(function()
			local nextMode = if cameraController:getComfortMode() == "SmoothFlow"
				then "CrispSnap"
				else "SmoothFlow"
			cameraController:setComfortMode(nextMode)
			comfortBtn.Text = if nextMode == "SmoothFlow"
				then "Camera Transition: Smooth Flow"
				else "Camera Transition: Crisp Snap"
		end)

		table.insert(
			connections,
			UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
				if gameProcessed then
					return
				end
				if input.KeyCode == Enum.KeyCode.M then
					setModalOpen(not modalOpen)
				elseif input.KeyCode == Enum.KeyCode.Escape and modalOpen then
					setModalOpen(false)
				end
			end)
		)

		table.insert(
			connections,
			RunService.RenderStepped:Connect(function()
				local matchFolder = ReplicatedStorage:FindFirstChild("RelativityState")
				local modeStr = if matchFolder
					then tostring(matchFolder:GetAttribute("Mode") or "SoloHeist")
					else "SoloHeist"
				local timeLeft = if matchFolder
					then tonumber(matchFolder:GetAttribute("TimeRemaining")) or 0
					else 0
				local teamBanked = if matchFolder
					then tonumber(matchFolder:GetAttribute("TeamBanked")) or 0
					else 0
				local quota = if matchFolder
					then tonumber(matchFolder:GetAttribute("QuotaTarget")) or 50
					else 50
				local exitsOpen = if matchFolder
					then matchFolder:GetAttribute("ExitsUnlocked") == true
					else false
				local bannerMsg = if matchFolder
					then tostring(matchFolder:GetAttribute("BannerMessage") or "")
					else ""
				local delveDepth = if matchFolder
					then tonumber(matchFolder:GetAttribute("DelveFloor")) or 1
					else 1

				local mins = math.floor(math.max(0, timeLeft) / 60)
				local secs = math.floor(math.max(0, timeLeft) % 60)
				modeLabel.Text =
					string.format("%s (Floor %d)  |  %02d:%02d", modeStr, delveDepth, mins, secs)

				local role = tostring(localPlayer:GetAttribute("Role") or "Runner")
				local hearts = tonumber(localPlayer:GetAttribute("Hearts")) or 3
				if modeStr == "SoloHeist" then
					roleLabel.Text = `ROLE: {string.upper(role)}  |  CHRONOMETER HEARTS: {hearts}`
				else
					local tags = tonumber(localPlayer:GetAttribute("TagsMade")) or 0
					roleLabel.Text = `ROLE: {string.upper(role)}  |  TAGS: {tags}`
				end

				local unbanked = tonumber(localPlayer:GetAttribute("UnbankedCoins")) or 0
				local banked = tonumber(localPlayer:GetAttribute("BankedCoins")) or 0
				local mult = MatchRules.computeComboMultiplier(unbanked)
				local shimmerTag = if MatchRules.hasUnbankedShimmer(unbanked)
					then " [SHIMMER!]"
					else ""
				coinsLabel.Text = string.format(
					"BANKED: %d  |  CARRIED: %d (%.1fx)%s",
					banked,
					unbanked,
					mult,
					shimmerTag
				)
				coinsLabel.TextColor3 = if MatchRules.hasUnbankedShimmer(unbanked)
					then Color3.fromRGB(255, 205, 86)
					else Color3.fromRGB(242, 236, 222)

				if modeStr == "CrownAndCoin" then
					quotaLabel.Text = `CROWN BOUNTY TARGET: {banked} / 75 BANKED`
				elseif exitsOpen then
					quotaLabel.Text = `VAULT QUOTA: {teamBanked} / {quota} — EXIT PRISMS OPEN!`
				else
					quotaLabel.Text = `VAULT QUOTA: {teamBanked} / {quota} AT SUNDIAL SHRINES`
				end

				local downAxis = gravityController:getDownAxis()
				downLabel.Text = `LOCAL DOWN: {AXIS_LABELS[downAxis] or downAxis}`
				downLabel.TextColor3 = RobloxAdapter.axisAccentColor(downAxis)
				statusStroke.Color = RobloxAdapter.axisAccentColor(downAxis)

				local cd = gravityController:getLeapCooldown()
				if cd <= 0.05 then
					leapLabel.Text = "GRAVITY LEAP [Q / Air-Space]: READY"
				else
					leapLabel.Text = string.format("GRAVITY LEAP: %.1fs COOLDOWN", cd)
				end

				-- Highlight active mode card inside Popout Menu
				if modalOpen then
					for _, info in MODE_DESCRIPTIONS do
						local btn = modeActionButtons[info.mode]
						local stroke = modeCardStrokes[info.mode]
						local isCurrent = (modeStr == info.mode)
						if btn and stroke then
							btn.Text = if isCurrent then "ACTIVE MODE" else "Switch Mode"
							btn.BackgroundColor3 = if isCurrent
								then Color3.fromRGB(54, 108, 76)
								else Color3.fromRGB(58, 86, 114)
							stroke.Color = if isCurrent
								then info.accent
								else Color3.fromRGB(68, 76, 92)
							stroke.Thickness = if isCurrent then 2.2 else 1.2
						end
					end
				end

				if bannerMsg ~= "" then
					bannerLabel.Text = bannerMsg
					bannerLabel.Visible = true
				else
					bannerLabel.Visible = false
				end

				local pulse = cameraController:getTransitionPulse()
				if cameraController:getComfortMode() == "CrispSnap" and pulse > 0.02 then
					comfortVignette.Visible = true
					vignetteStroke.Transparency = math.clamp(1.0 - pulse * 0.65, 0.25, 1.0)
				else
					comfortVignette.Visible = false
				end
			end)
		)
	end

	function controller.stop(_self: HudControllerInstance)
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
		if screenGui then
			screenGui:Destroy()
			screenGui = nil
		end
	end

	return controller :: HudControllerInstance
end

return HudController
