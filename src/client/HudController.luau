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

function HudController.new(
	cameraController: EscherCamera.EscherCameraController,
	gravityController: GravityController.GravityControllerInstance
): HudControllerInstance
	local localPlayer = Players.LocalPlayer
	local connections: { RBXScriptConnection } = {}
	local screenGui: ScreenGui? = nil
	local helpVisible = true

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
		corner.CornerRadius = UDim.new(0, 6)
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

		-- Top-left Escher Status Panel
		local statusFrame = Instance.new("Frame")
		statusFrame.Name = "StatusPanel"
		statusFrame.Position = UDim2.fromOffset(16, 14)
		statusFrame.Size = UDim2.fromOffset(355, 168)
		statusFrame.BackgroundColor3 = Color3.fromRGB(26, 29, 36)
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
			16,
			true
		)
		local roleLabel = makeLabel(
			statusFrame,
			"RoleLabel",
			UDim2.fromOffset(14, 34),
			UDim2.new(1, -28, 0, 20),
			14,
			true
		)
		local coinsLabel = makeLabel(
			statusFrame,
			"CoinsLabel",
			UDim2.fromOffset(14, 58),
			UDim2.new(1, -28, 0, 22),
			15,
			true
		)
		local quotaLabel = makeLabel(
			statusFrame,
			"QuotaLabel",
			UDim2.fromOffset(14, 82),
			UDim2.new(1, -28, 0, 20),
			13,
			false
		)
		local downLabel = makeLabel(
			statusFrame,
			"DownLabel",
			UDim2.fromOffset(14, 106),
			UDim2.new(1, -28, 0, 20),
			13,
			true
		)
		local leapLabel = makeLabel(
			statusFrame,
			"LeapLabel",
			UDim2.fromOffset(14, 130),
			UDim2.new(1, -28, 0, 20),
			12,
			false
		)

		-- Center Banner for round results / alerts
		local bannerLabel = Instance.new("TextLabel")
		bannerLabel.Name = "BannerLabel"
		bannerLabel.AnchorPoint = Vector2.new(0.5, 0)
		bannerLabel.Position = UDim2.new(0.5, 0, 0, 16)
		bannerLabel.Size = UDim2.fromOffset(520, 42)
		bannerLabel.BackgroundColor3 = Color3.fromRGB(24, 27, 34)
		bannerLabel.BackgroundTransparency = 0.2
		bannerLabel.Font = Enum.Font.GothamBold
		bannerLabel.TextSize = 16
		bannerLabel.TextColor3 = Color3.fromRGB(255, 221, 128)
		bannerLabel.Text = ""
		bannerLabel.Visible = false
		bannerLabel.Parent = gui

		local bannerCorner = Instance.new("UICorner")
		bannerCorner.CornerRadius = UDim.new(0, 8)
		bannerCorner.Parent = bannerLabel

		-- Bottom-left Tactical Gadgets, Comfort Toggle & Mode Switcher Bar
		local controlsFrame = Instance.new("Frame")
		controlsFrame.Name = "ControlsPanel"
		controlsFrame.AnchorPoint = Vector2.new(0, 1)
		controlsFrame.Position = UDim2.new(0, 16, 1, -16)
		controlsFrame.Size = UDim2.fromOffset(470, 108)
		controlsFrame.BackgroundColor3 = Color3.fromRGB(26, 29, 36)
		controlsFrame.BackgroundTransparency = 0.2
		controlsFrame.Parent = gui

		local ctrlCorner = Instance.new("UICorner")
		ctrlCorner.CornerRadius = UDim.new(0, 10)
		ctrlCorner.Parent = controlsFrame

		local decoyBtn = makeButton(
			controlsFrame,
			"DecoyBtn",
			"[1] Decoy Chime (3c)",
			UDim2.fromOffset(10, 10),
			UDim2.fromOffset(142, 30),
			Color3.fromRGB(55, 102, 138)
		)
		local curtainBtn = makeButton(
			controlsFrame,
			"CurtainBtn",
			"[2] Polarity Trap (3c)",
			UDim2.fromOffset(160, 10),
			UDim2.fromOffset(148, 30),
			Color3.fromRGB(132, 82, 64)
		)
		local comfortBtn = makeButton(
			controlsFrame,
			"ComfortBtn",
			"Cam: Smooth Flow",
			UDim2.fromOffset(316, 10),
			UDim2.fromOffset(144, 30),
			Color3.fromRGB(68, 74, 88)
		)

		-- Mode / Delve Row
		local soloBtn = makeButton(
			controlsFrame,
			"SoloBtn",
			"Solo Heist",
			UDim2.fromOffset(10, 48),
			UDim2.fromOffset(84, 26),
			Color3.fromRGB(88, 76, 52)
		)
		local huntBtn = makeButton(
			controlsFrame,
			"HuntBtn",
			"Escher Hunt",
			UDim2.fromOffset(100, 48),
			UDim2.fromOffset(92, 26),
			Color3.fromRGB(58, 84, 112)
		)
		local infectBtn = makeButton(
			controlsFrame,
			"InfectBtn",
			"Infection",
			UDim2.fromOffset(198, 48),
			UDim2.fromOffset(82, 26),
			Color3.fromRGB(112, 58, 64)
		)
		local crownBtn = makeButton(
			controlsFrame,
			"CrownBtn",
			"Crown Tag",
			UDim2.fromOffset(286, 48),
			UDim2.fromOffset(84, 26),
			Color3.fromRGB(122, 96, 44)
		)
		local delveBtn = makeButton(
			controlsFrame,
			"DelveBtn",
			"Next Seed",
			UDim2.fromOffset(376, 48),
			UDim2.fromOffset(84, 26),
			Color3.fromRGB(54, 98, 78)
		)

		local hintLabel = makeLabel(
			controlsFrame,
			"HintLabel",
			UDim2.fromOffset(12, 80),
			UDim2.new(1, -24, 0, 20),
			11,
			false
		)
		hintLabel.Text =
			"RMB Drag: Orbit | WASD: Walk | Shift: Sprint | Space/Q: Jump & Claim Wall | C: Silent Crouch | H: Guide"

		-- Collapsible 20-second Escher Quick-Tutorial Card (Top-Right)
		local guideFrame = Instance.new("Frame")
		guideFrame.Name = "TutorialCard"
		guideFrame.AnchorPoint = Vector2.new(1, 0)
		guideFrame.Position = UDim2.new(1, -16, 0, 14)
		guideFrame.Size = UDim2.fromOffset(300, 142)
		guideFrame.BackgroundColor3 = Color3.fromRGB(26, 29, 36)
		guideFrame.BackgroundTransparency = 0.18
		guideFrame.Visible = helpVisible
		guideFrame.Parent = gui

		local guideCorner = Instance.new("UICorner")
		guideCorner.CornerRadius = UDim.new(0, 10)
		guideCorner.Parent = guideFrame

		local guideText = makeLabel(
			guideFrame,
			"GuideText",
			UDim2.fromOffset(12, 10),
			UDim2.new(1, -24, 1, -20),
			12,
			false
		)
		guideText.TextWrapped = true
		guideText.TextYAlignment = Enum.TextYAlignment.Top
		guideText.Text = "RELATIVITY QUICK GUIDE [H to Hide]\n"
			.. "• Walk up curved Escher stairs to make walls & ceilings your floor.\n"
			.. "• Press Q (or Space mid-air near a wall) for Gravity Leap (4s CD).\n"
			.. "• Collect Coins & bank at Sundial Shrines; 10+ unbanked coins shimmer!\n"
			.. "• Step on 2 orthogonal Vault plates or Exit Prisms once Quota fills."

		decoyBtn.Activated:Connect(function()
			sendActionRequest("UseDecoy")
		end)
		curtainBtn.Activated:Connect(function()
			sendActionRequest("UseCurtain")
		end)
		comfortBtn.Activated:Connect(function()
			local nextMode = if cameraController:getComfortMode() == "SmoothFlow"
				then "CrispSnap"
				else "SmoothFlow"
			cameraController:setComfortMode(nextMode)
			comfortBtn.Text = if nextMode == "SmoothFlow"
				then "Cam: Smooth Flow"
				else "Cam: Crisp Snap"
		end)

		soloBtn.Activated:Connect(function()
			sendActionRequest("SelectMode", "SoloHeist" :: GameMode)
		end)
		huntBtn.Activated:Connect(function()
			sendActionRequest("SelectMode", "EscherHunt" :: GameMode)
		end)
		infectBtn.Activated:Connect(function()
			sendActionRequest("SelectMode", "RelativityInfection" :: GameMode)
		end)
		crownBtn.Activated:Connect(function()
			sendActionRequest("SelectMode", "CrownAndCoin" :: GameMode)
		end)
		delveBtn.Activated:Connect(function()
			sendActionRequest("NextDelveSeed")
		end)

		table.insert(
			connections,
			UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
				if gameProcessed then
					return
				end
				if input.KeyCode == Enum.KeyCode.One then
					sendActionRequest("UseDecoy")
				elseif input.KeyCode == Enum.KeyCode.Two then
					sendActionRequest("UseCurtain")
				elseif input.KeyCode == Enum.KeyCode.H then
					helpVisible = not helpVisible
					guideFrame.Visible = helpVisible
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
