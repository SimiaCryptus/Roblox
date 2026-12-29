--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local RatNPCAI = require(ReplicatedStorage.Shared.Simulation.RatNPCAI)
local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)
local TheftLogic = require(ReplicatedStorage.Shared.Simulation.TheftLogic)

export type SpeciesId = SpeciesConfig.SpeciesId

export type QuestSnapshot = {
	active: boolean,
	title: string?,
	rumorText: string?,
	targetPos: Vector3?,
	totalItems: number?,
	remaining: number?,
	bonus: number?,
}

local FlightHUD = {}

local speedLabel: TextLabel? = nil
local modeLabel: TextLabel? = nil
local stallBar: Frame? = nil
local stallText: TextLabel? = nil
local staminaFill: Frame? = nil
local hungerFill: Frame? = nil
local statusBanner: TextLabel? = nil
local scoreLabel: TextLabel? = nil
local districtLabel: TextLabel? = nil
local controlsLabel: TextLabel? = nil
local speciesDrawer: Frame? = nil
local speciesButtons: { [SpeciesId]: TextButton } = {}
local toastLabel: TextLabel? = nil
local toastTimer = 0

local questTitleLabel: TextLabel? = nil
local questSubLabel: TextLabel? = nil
local activeQuest: QuestSnapshot = { active = false }

local totemBeaconPart: Part? = nil
local totemBeaconBB: BillboardGui? = nil
local totemBeaconText: TextLabel? = nil

local stashBeaconPart: Part? = nil
local stashPillarPart: Part? = nil
local stashBeaconBB: BillboardGui? = nil
local stashBeaconText: TextLabel? = nil

local hawkScopeFrame: Frame? = nil
local hawkScopeHeader: TextLabel? = nil
local hawkScopeWasActive = false

local function makeBeaconAnchor(
	name: string,
	sizeX: number,
	sizeY: number,
	bgColor: Color3
): (Part, BillboardGui, TextLabel)
	local anchor = Instance.new("Part")
	anchor.Name = name
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Parent = Workspace

	local bb = Instance.new("BillboardGui")
	bb.Name = `{name}_Gui`
	bb.Size = UDim2.fromOffset(sizeX, sizeY)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 2400
	bb.Enabled = false
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = bgColor
	lbl.BackgroundTransparency = 0.2
	lbl.BorderSizePixel = 0
	lbl.TextColor3 = Color3.fromRGB(255, 244, 186)
	lbl.TextStrokeTransparency = 0.35
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextWrapped = true
	lbl.Parent = bb

	local crn = Instance.new("UICorner")
	crn.CornerRadius = UDim.new(0, 7)
	crn.Parent = lbl

	return anchor, bb, lbl
end

function FlightHUD.init(onSelectSpecies: (SpeciesId) -> ())
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "UrbanWildlifeHUD"
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	-- Bottom-left Telemetry Panel
	local panel = Instance.new("Frame")
	panel.Name = "TelemetryPanel"
	panel.Size = UDim2.fromOffset(270, 155)
	panel.Position = UDim2.new(0, 16, 1, -172)
	panel.BackgroundColor3 = Color3.fromRGB(18, 22, 28)
	panel.BackgroundTransparency = 0.22
	panel.BorderSizePixel = 0
	panel.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = panel

	local mLabel = Instance.new("TextLabel")
	mLabel.Size = UDim2.new(1, -20, 0, 24)
	mLabel.Position = UDim2.fromOffset(10, 8)
	mLabel.BackgroundTransparency = 1
	mLabel.Text = "PIGEON  |  GROUND"
	mLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
	mLabel.Font = Enum.Font.GothamBold
	mLabel.TextSize = 15
	mLabel.TextXAlignment = Enum.TextXAlignment.Left
	mLabel.Parent = panel
	modeLabel = mLabel

	local sLabel = Instance.new("TextLabel")
	sLabel.Size = UDim2.new(1, -20, 0, 22)
	sLabel.Position = UDim2.fromOffset(10, 32)
	sLabel.BackgroundTransparency = 1
	sLabel.Text = "AIRSPEED: 0 st/s  |  LOAD: 0.0G"
	sLabel.TextColor3 = Color3.fromRGB(180, 212, 240)
	sLabel.Font = Enum.Font.Code
	sLabel.TextSize = 13
	sLabel.TextXAlignment = Enum.TextXAlignment.Left
	sLabel.Parent = panel
	speedLabel = sLabel

	-- Stamina bar
	local stamBg = Instance.new("Frame")
	stamBg.Size = UDim2.new(1, -20, 0, 12)
	stamBg.Position = UDim2.fromOffset(10, 62)
	stamBg.BackgroundColor3 = Color3.fromRGB(40, 46, 56)
	stamBg.BorderSizePixel = 0
	stamBg.Parent = panel
	local stamFill = Instance.new("Frame")
	stamFill.Size = UDim2.fromScale(1, 1)
	stamFill.BackgroundColor3 = Color3.fromRGB(76, 198, 124)
	stamFill.BorderSizePixel = 0
	stamFill.Parent = stamBg
	staminaFill = stamFill

	-- Hunger bar
	local hungBg = Instance.new("Frame")
	hungBg.Size = UDim2.new(1, -20, 0, 12)
	hungBg.Position = UDim2.fromOffset(10, 82)
	hungBg.BackgroundColor3 = Color3.fromRGB(40, 46, 56)
	hungBg.BorderSizePixel = 0
	hungBg.Parent = panel
	local hungFill = Instance.new("Frame")
	hungFill.Size = UDim2.fromScale(1, 1)
	hungFill.BackgroundColor3 = Color3.fromRGB(236, 168, 56)
	hungFill.BorderSizePixel = 0
	hungFill.Parent = hungBg
	hungerFill = hungFill

	-- Stall warning indicator
	local sBar = Instance.new("Frame")
	sBar.Size = UDim2.new(1, -20, 0, 24)
	sBar.Position = UDim2.fromOffset(10, 104)
	sBar.BackgroundColor3 = Color3.fromRGB(196, 46, 46)
	sBar.Visible = false
	sBar.BorderSizePixel = 0
	sBar.Parent = panel
	stallBar = sBar

	local sTxt = Instance.new("TextLabel")
	sTxt.Size = UDim2.fromScale(1, 1)
	sTxt.BackgroundTransparency = 1
	sTxt.Text = "STALL WARNING - NOSE DOWN / FLAP!"
	sTxt.TextColor3 = Color3.fromRGB(255, 255, 255)
	sTxt.Font = Enum.Font.GothamBold
	sTxt.TextSize = 12
	sTxt.Parent = sBar
	stallText = sTxt

	local scLabel = Instance.new("TextLabel")
	scLabel.Size = UDim2.new(1, -20, 0, 20)
	scLabel.Position = UDim2.fromOffset(10, 130)
	scLabel.BackgroundTransparency = 1
	scLabel.Text = "SCORE: 0"
	scLabel.TextColor3 = Color3.fromRGB(246, 224, 128)
	scLabel.Font = Enum.Font.GothamBold
	scLabel.TextSize = 13
	scLabel.TextXAlignment = Enum.TextXAlignment.Left
	scLabel.Parent = panel
	scoreLabel = scLabel

	-- Top-center Status & Controls Banner
	local status = Instance.new("TextLabel")
	status.Size = UDim2.new(0.5, 0, 0, 32)
	status.Position = UDim2.new(0.25, 0, 0, 14)
	status.BackgroundTransparency = 1
	status.Text = ""
	status.TextColor3 = Color3.fromRGB(255, 246, 210)
	status.TextStrokeTransparency = 0.4
	status.Font = Enum.Font.GothamBold
	status.TextSize = 18
	status.Parent = gui
	statusBanner = status

	local ctrl = Instance.new("TextLabel")
	ctrl.Size = UDim2.new(0.7, 0, 0, 24)
	ctrl.Position = UDim2.new(0.15, 0, 1, -30)
	ctrl.BackgroundColor3 = Color3.fromRGB(16, 20, 26)
	ctrl.BackgroundTransparency = 0.35
	ctrl.Text =
		"SPACE: Flap | W/S: Pitch | A/D: Bank | SHIFT: Tuck | CTRL/C: Flare+Feet | Q: Poop | F: Grab/Eat | B: Nest | V: Call | TAB: Species"
	ctrl.TextColor3 = Color3.fromRGB(220, 228, 238)
	ctrl.Font = Enum.Font.Gotham
	ctrl.TextSize = 12
	ctrl.Parent = gui
	controlsLabel = ctrl

	-- Top-right District Attention + City Seed + Species Picker Button
	local distLbl = Instance.new("TextLabel")
	distLbl.Size = UDim2.fromOffset(290, 28)
	distLbl.Position = UDim2.new(1, -306, 0, 14)
	distLbl.BackgroundColor3 = Color3.fromRGB(18, 22, 28)
	distLbl.BackgroundTransparency = 0.25
	distLbl.Text = "Human Attention: Oblivious"
	distLbl.TextColor3 = Color3.fromRGB(235, 240, 245)
	distLbl.Font = Enum.Font.GothamBold
	distLbl.TextSize = 12
	distLbl.Parent = gui
	districtLabel = distLbl

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Size = UDim2.fromOffset(150, 32)
	toggleBtn.Position = UDim2.new(1, -166, 0, 48)
	toggleBtn.BackgroundColor3 = Color3.fromRGB(48, 92, 142)
	toggleBtn.Text = "Species [TAB]"
	toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	toggleBtn.Font = Enum.Font.GothamBold
	toggleBtn.TextSize = 14
	toggleBtn.Parent = gui

	-- Species Selector Drawer
	local drawer = Instance.new("Frame")
	drawer.Name = "SpeciesDrawer"
	drawer.Size = UDim2.fromOffset(240, 290)
	drawer.Position = UDim2.new(1, -256, 0, 88)
	drawer.BackgroundColor3 = Color3.fromRGB(18, 22, 28)
	drawer.BackgroundTransparency = 0.14
	drawer.Visible = false
	drawer.Parent = gui
	speciesDrawer = drawer

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.Parent = drawer

	for _, id in SpeciesConfig.ORDER do
		local def = SpeciesConfig.get(id)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, -12, 0, 40)
		btn.BackgroundColor3 = Color3.fromRGB(36, 44, 56)
		btn.Text = `{def.displayName} ({def.roleLabel})`
		btn.TextColor3 = Color3.fromRGB(240, 244, 252)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 13
		btn.Parent = drawer
		btn.MouseButton1Click:Connect(function()
			onSelectSpecies(id)
			drawer.Visible = false
		end)
		speciesButtons[id] = btn
	end

	toggleBtn.MouseButton1Click:Connect(function()
		drawer.Visible = not drawer.Visible
	end)

	-- Top-left Food Theft Goal & Totem Quest Card
	local qCard = Instance.new("Frame")
	qCard.Name = "QuestGoalCard"
	qCard.Size = UDim2.fromOffset(350, 68)
	qCard.Position = UDim2.fromOffset(16, 14)
	qCard.BackgroundColor3 = Color3.fromRGB(18, 22, 28)
	qCard.BackgroundTransparency = 0.2
	qCard.BorderSizePixel = 0
	qCard.Parent = gui

	local qCorner = Instance.new("UICorner")
	qCorner.CornerRadius = UDim.new(0, 10)
	qCorner.Parent = qCard

	local qTitle = Instance.new("TextLabel")
	qTitle.Size = UDim2.new(1, -20, 0, 22)
	qTitle.Position = UDim2.fromOffset(10, 6)
	qTitle.BackgroundTransparency = 1
	qTitle.Text = "GOAL: STEAL HUMAN FOOD FOR POINTS!"
	qTitle.TextColor3 = Color3.fromRGB(255, 220, 96)
	qTitle.Font = Enum.Font.GothamBold
	qTitle.TextSize = 13
	qTitle.TextXAlignment = Enum.TextXAlignment.Left
	qTitle.Parent = qCard
	questTitleLabel = qTitle

	local qSub = Instance.new("TextLabel")
	qSub.Size = UDim2.new(1, -20, 0, 36)
	qSub.Position = UDim2.fromOffset(10, 28)
	qSub.BackgroundTransparency = 1
	qSub.Text = "Consult your Species Totem [Press F] for a big food stash tip-off!"
	qSub.TextColor3 = Color3.fromRGB(198, 224, 248)
	qSub.Font = Enum.Font.Gotham
	qSub.TextSize = 12
	qSub.TextWrapped = true
	qSub.TextXAlignment = Enum.TextXAlignment.Left
	qSub.TextYAlignment = Enum.TextYAlignment.Top
	qSub.Parent = qCard
	questSubLabel = qSub

	-- 3D World Waypoint Beacons (Nearest Species Totem & Active Stash Tip-Off)
	local tPart, tBB, tTxt =
		makeBeaconAnchor("ClientTotemBeacon", 215, 44, Color3.fromRGB(18, 24, 34))
	totemBeaconPart = tPart
	totemBeaconBB = tBB
	totemBeaconText = tTxt

	local stPart, stBB, stTxt =
		makeBeaconAnchor("ClientStashBeacon", 240, 48, Color3.fromRGB(46, 34, 12))
	stashBeaconPart = stPart
	stashBeaconBB = stBB
	stashBeaconText = stTxt

	local pillar = Instance.new("Part")
	pillar.Name = "ClientStashLightPillar"
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Size = Vector3.new(110, 3.2, 3.2)
	pillar.Color = Color3.fromRGB(255, 214, 78)
	pillar.Material = Enum.Material.Neon
	pillar.Anchored = true
	pillar.CanCollide = false
	pillar.CanQuery = false
	pillar.CanTouch = false
	pillar.Transparency = 1
	pillar.Parent = Workspace
	stashPillarPart = pillar

	-- Achievement Toast Banner
	local toast = Instance.new("TextLabel")
	toast.Size = UDim2.fromOffset(420, 56)
	toast.Position = UDim2.new(0.5, -210, 0, 58)
	toast.BackgroundColor3 = Color3.fromRGB(28, 36, 48)
	toast.BackgroundTransparency = 0.1
	toast.TextColor3 = Color3.fromRGB(255, 224, 96)
	toast.Font = Enum.Font.GothamBold
	toast.TextSize = 15
	toast.TextWrapped = true
	toast.Visible = false
	toast.Parent = gui
	toastLabel = toast

	-- Hawk Raptor Vision Scope Overlay (center fovea reticle + magnification readout)
	local scopeRoot = Instance.new("Frame")
	scopeRoot.Name = "HawkRaptorVisionOverlay"
	scopeRoot.Size = UDim2.fromScale(1, 1)
	scopeRoot.BackgroundTransparency = 1
	scopeRoot.Visible = false
	scopeRoot.Parent = gui
	hawkScopeFrame = scopeRoot

	-- Crisp golden-amber crosshair & foveal brackets
	local reticleRing = Instance.new("Frame")
	reticleRing.Size = UDim2.fromOffset(88, 88)
	reticleRing.Position = UDim2.new(0.5, -44, 0.5, -44)
	reticleRing.BackgroundTransparency = 1
	reticleRing.Parent = scopeRoot

	local ringCorner = Instance.new("UICorner")
	ringCorner.CornerRadius = UDim.new(1, 0)
	ringCorner.Parent = reticleRing

	local ringStroke = Instance.new("UIStroke")
	ringStroke.Color = Color3.fromRGB(255, 206, 86)
	ringStroke.Thickness = 2
	ringStroke.Transparency = 0.2
	ringStroke.Parent = reticleRing

	local centerDot = Instance.new("Frame")
	centerDot.Size = UDim2.fromOffset(6, 6)
	centerDot.Position = UDim2.new(0.5, -3, 0.5, -3)
	centerDot.BackgroundColor3 = Color3.fromRGB(255, 116, 52)
	centerDot.BorderSizePixel = 0
	centerDot.Parent = scopeRoot
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = centerDot

	for _, barSpec in
		{
			{ sx = 24, sy = 2, px = -64, py = -1 },
			{ sx = 24, sy = 2, px = 40, py = -1 },
			{ sx = 2, sy = 24, px = -1, py = -64 },
			{ sx = 2, sy = 24, px = -1, py = 40 },
		}
	do
		local tickBar = Instance.new("Frame")
		tickBar.Size = UDim2.fromOffset(barSpec.sx, barSpec.sy)
		tickBar.Position = UDim2.new(0.5, barSpec.px, 0.5, barSpec.py)
		tickBar.BackgroundColor3 = Color3.fromRGB(255, 214, 96)
		tickBar.BackgroundTransparency = 0.2
		tickBar.BorderSizePixel = 0
		tickBar.Parent = scopeRoot
	end

	local scopeBanner = Instance.new("TextLabel")
	scopeBanner.Size = UDim2.fromOffset(410, 30)
	scopeBanner.Position = UDim2.new(0.5, -205, 0.5, 56)
	scopeBanner.BackgroundColor3 = Color3.fromRGB(22, 18, 12)
	scopeBanner.BackgroundTransparency = 0.28
	scopeBanner.BorderSizePixel = 0
	scopeBanner.Text = "RAPTOR VISION [3.2x] — Scroll: Zoom | Swoop onto Street Rats!"
	scopeBanner.TextColor3 = Color3.fromRGB(255, 218, 98)
	scopeBanner.Font = Enum.Font.GothamBold
	scopeBanner.TextSize = 13
	scopeBanner.Parent = scopeRoot
	local sbCorner = Instance.new("UICorner")
	sbCorner.CornerRadius = UDim.new(0, 7)
	sbCorner.Parent = scopeBanner
	hawkScopeHeader = scopeBanner
end

function FlightHUD.toggleSpeciesDrawer()
	if speciesDrawer then
		speciesDrawer.Visible = not speciesDrawer.Visible
	end
end

function FlightHUD.isSpeciesDrawerOpen(): boolean
	return speciesDrawer ~= nil and speciesDrawer.Visible
end

function FlightHUD.showToast(text: string, duration: number?)
	if toastLabel then
		toastLabel.Text = text
		toastLabel.Visible = true
		toastTimer = duration or 4.5
	end
end

function FlightHUD.updateControlsForSpecies(species: SpeciesConfig.SpeciesDef)
	if not controlsLabel then
		return
	end
	if species.id == "Hawk" then
		controlsLabel.Text =
			"SPACE: Flap | Z (or Hold X): Raptor Zoom Vision (Scroll 2x-5x!) | Swoop/F: Eat Rats & Steal Food | E/CTRL/C: Flare & Land | SHIFT: Stoop Dive | TAB: Species"
	elseif species.id == "Crow" then
		controlsLabel.Text =
			"SPACE: Flap | TREE MASTER: Auto-Grip Canopy Branches & Huge E/CTRL/C Catch! | SHIFT: Tuck | Q: Poop | F: Steal Food / Raid / Totem | TAB: Species"
	elseif species.isFlyer then
		controlsLabel.Text =
			"SPACE: Flap | W/S+Cam: Pitch | A/D: Bank | E/CTRL/C: Flare & Land | SHIFT: Tuck | Q: Poop | F: Steal Food (Chase Thief Rats!) / Totem | TAB: Species"
	elseif species.id == "Squirrel" then
		controlsLabel.Text =
			"WASD: Auto-Grab Trees/Branches/Wires | SPACE: Leap | SHIFT: Sprint | F: Steal Food (Chase Thief Rats!) / Tree Nook Totem | V: Call | TAB: Species"
	elseif species.id == "Raccoon" then
		controlsLabel.Text =
			"WASD: Walk/Climb | E/Click: Fight Cats/Dogs & Smack Thief Rats! | F: Steal Food / Dumpster Totem | SPACE: Jump | SHIFT: Sprint | TAB: Species"
	else
		controlsLabel.Text =
			"WASD: Sprint | Q: Enter/Exit Sewer Grate | SPACE: Hop | F: Steal Food (Chase Thief Rats!) / Sewer Altar Totem | V: Squeak | TAB: Species"
	end
end

function FlightHUD.setQuestState(snapshot: QuestSnapshot)
	activeQuest = snapshot
end

function FlightHUD.updateHawkVision(active: boolean, magnification: number, playerPos: Vector3)
	if hawkScopeFrame then
		hawkScopeFrame.Visible = active
	end
	if not active then
		if hawkScopeWasActive then
			hawkScopeWasActive = false
			for _, ratRoot in CollectionService:GetTagged("NPCRatRoot") do
				local ratModel = ratRoot.Parent
				if ratModel then
					local hl = ratModel:FindFirstChild("HawkPreyHighlight")
					if hl and hl:IsA("Highlight") then
						hl.Enabled = false
					end
				end
				local lockGui = ratRoot:FindFirstChild("HawkPreyLockGui")
				if lockGui and lockGui:IsA("BillboardGui") then
					lockGui.Enabled = false
				end
			end
		end
		return
	end

	hawkScopeWasActive = true
	local visiblePreyCount = 0
	for _, ratRoot in CollectionService:GetTagged("NPCRatRoot") do
		if ratRoot:IsA("BasePart") then
			local alive = ratRoot:GetAttribute("RatAlive") == true
			local dist = (ratRoot.Position - playerPos).Magnitude
			local inScan = alive and dist <= RatNPCAI.HAWK_PREY_SCAN_RADIUS
			local ratModel = ratRoot.Parent

			if ratModel and ratModel:IsA("Model") then
				local hlInst = ratModel:FindFirstChild("HawkPreyHighlight")
				local hl: Highlight
				if hlInst and hlInst:IsA("Highlight") then
					hl = hlInst
				else
					hl = Instance.new("Highlight")
					hl.Name = "HawkPreyHighlight"
					hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
					hl.FillTransparency = 0.3
					hl.OutlineTransparency = 0
					hl.Parent = ratModel
				end
				local hasLoot = ratRoot:GetAttribute("CarryingLoot") == true
				hl.FillColor = if hasLoot
					then Color3.fromRGB(255, 196, 48)
					else Color3.fromRGB(255, 92, 38)
				hl.OutlineColor = Color3.fromRGB(255, 242, 138)
				hl.Enabled = inScan
			end

			local lockInst = ratRoot:FindFirstChild("HawkPreyLockGui")
			local lockBB: BillboardGui
			local lockLbl: TextLabel
			if lockInst and lockInst:IsA("BillboardGui") then
				lockBB = lockInst
				lockLbl = lockBB:FindFirstChild("LockText") :: TextLabel
			else
				lockBB = Instance.new("BillboardGui")
				lockBB.Name = "HawkPreyLockGui"
				lockBB.Size = UDim2.fromOffset(195, 36)
				lockBB.StudsOffset = Vector3.new(0, 3.2, 0)
				lockBB.AlwaysOnTop = true
				lockBB.MaxDistance = RatNPCAI.HAWK_PREY_SCAN_RADIUS
				lockBB.Parent = ratRoot

				local txt = Instance.new("TextLabel")
				txt.Name = "LockText"
				txt.Size = UDim2.fromScale(1, 1)
				txt.BackgroundColor3 = Color3.fromRGB(32, 16, 10)
				txt.BackgroundTransparency = 0.22
				txt.BorderSizePixel = 0
				txt.Font = Enum.Font.GothamBold
				txt.TextSize = 12
				txt.TextStrokeTransparency = 0.3
				txt.Parent = lockBB

				local crn = Instance.new("UICorner")
				crn.CornerRadius = UDim.new(0, 6)
				crn.Parent = txt
				lockLbl = txt
			end

			lockBB.Enabled = inScan
			if inScan and lockLbl then
				visiblePreyCount += 1
				local distInt = math.floor(dist + 0.5)
				local hasLoot = ratRoot:GetAttribute("CarryingLoot") == true
				local lootName = ratRoot:GetAttribute("LootName")
				if hasLoot and typeof(lootName) == "string" and #lootName > 0 then
					lockLbl.Text = `THIEF RAT [{lootName}] — {distInt} st`
					lockLbl.TextColor3 = Color3.fromRGB(255, 226, 86)
				else
					lockLbl.Text = `RAT PREY — {distInt} st`
					lockLbl.TextColor3 = Color3.fromRGB(255, 148, 92)
				end
			end
		end
	end

	if hawkScopeHeader then
		hawkScopeHeader.Text = string.format(
			"RAPTOR VISION [%.1fx]  |  %d Rats Spotted  |  Scroll: Zoom  |  Z: Exit",
			magnification,
			visiblePreyCount
		)
	end
end

function FlightHUD.updateWaypoints(playerPos: Vector3, speciesId: SpeciesId)
	local totemDef = TheftLogic.getTotemDef(speciesId)
	local tint =
		Color3.fromRGB(totemDef.beaconColor.r, totemDef.beaconColor.g, totemDef.beaconColor.b)

	if activeQuest.active and activeQuest.targetPos then
		local tPos = activeQuest.targetPos
		local dist = math.floor((tPos - playerPos).Magnitude + 0.5)
		local total = activeQuest.totalItems or 1
		local rem = activeQuest.remaining or 1
		local stolen = math.max(0, total - rem)
		local title = activeQuest.title or "Food Stash"

		if questTitleLabel then
			questTitleLabel.Text = `STASH TIP: {title} ({stolen}/{total}) — {dist} st`
			questTitleLabel.TextColor3 = Color3.fromRGB(255, 224, 88)
		end
		if questSubLabel then
			questSubLabel.Text = activeQuest.rumorText
				or "Follow the golden beacon and steal the stash!"
			questSubLabel.TextColor3 = Color3.fromRGB(255, 242, 196)
		end

		if totemBeaconBB then
			totemBeaconBB.Enabled = false
		end
		if stashBeaconPart and stashBeaconBB and stashBeaconText then
			stashBeaconPart.CFrame = CFrame.new(tPos + Vector3.new(0, 9.5, 0))
			stashBeaconText.Text = `STASH: {title}\n{rem} left to steal  |  {dist} st`
			stashBeaconText.TextColor3 = Color3.fromRGB(255, 232, 102)
			stashBeaconBB.Enabled = true
		end
		if stashPillarPart then
			stashPillarPart.CFrame = CFrame.new(tPos + Vector3.new(0, 55, 0))
				* CFrame.Angles(0, 0, math.rad(90))
			stashPillarPart.Transparency = 0.78
		end
		return
	end

	-- No active stash quest: guide player toward their nearest matching Species Totem!
	if stashBeaconBB then
		stashBeaconBB.Enabled = false
	end
	if stashPillarPart then
		stashPillarPart.Transparency = 1
	end

	local totemsFolder = Workspace:FindFirstChild("SpeciesTotems")
	local nearestTotem: BasePart? = nil
	local nearestDist = math.huge
	if totemsFolder then
		for _, child in totemsFolder:GetChildren() do
			if child:IsA("BasePart") and child:GetAttribute("TotemSpecies") == speciesId then
				local d = (child.Position - playerPos).Magnitude
				if d < nearestDist then
					nearestDist = d
					nearestTotem = child
				end
			end
		end
	end

	if questTitleLabel then
		questTitleLabel.Text = "GOAL: STEAL HUMAN FOOD (3x NEAR HUMANS!)"
		questTitleLabel.TextColor3 = Color3.fromRGB(255, 220, 96)
	end

	if nearestTotem then
		local distInt = math.floor(nearestDist + 0.5)
		if questSubLabel then
			questSubLabel.Text =
				`{speciesId} Totem: {totemDef.totemName} ({distInt} st) — Press [F] there for a stash tip-off!`
			questSubLabel.TextColor3 = tint
		end
		if totemBeaconPart and totemBeaconBB and totemBeaconText then
			totemBeaconPart.CFrame = CFrame.new(nearestTotem.Position + Vector3.new(0, 7.2, 0))
			totemBeaconText.Text = `{totemDef.totemName} [F]\n{speciesId} Totem  |  {distInt} st`
			totemBeaconText.TextColor3 = tint
			-- Hide redundant far beacon when right on top of the totem's own nameplate (< 55 st)
			totemBeaconBB.Enabled = nearestDist > 55
		end
	else
		if questSubLabel then
			questSubLabel.Text =
				`Snatch human snacks or find a {totemDef.totemName} [F] for a big stash tip-off!`
			questSubLabel.TextColor3 = tint
		end
		if totemBeaconBB then
			totemBeaconBB.Enabled = false
		end
	end
end

function FlightHUD.update(
	dt: number,
	speciesName: string,
	modeText: string,
	speed: number,
	wingLoad: number,
	stalled: boolean,
	staminaFrac: number,
	hungerFrac: number,
	score: number,
	statusMsg: string
)
	if modeLabel then
		modeLabel.Text = `{string.upper(speciesName)}  |  {modeText}`
	end
	if speedLabel then
		speedLabel.Text = string.format("SPEED: %.1f st/s  |  LOAD: %.1fG", speed, wingLoad)
	end
	if staminaFill then
		staminaFill.Size = UDim2.fromScale(math.clamp(staminaFrac, 0, 1), 1)
	end
	if hungerFill then
		hungerFill.Size = UDim2.fromScale(math.clamp(hungerFrac, 0, 1), 1)
	end
	if stallBar and stallText then
		stallBar.Visible = stalled
	end
	if scoreLabel then
		scoreLabel.Text = `SCORE: {score}`
	end
	if statusBanner then
		statusBanner.Text = statusMsg
	end
	if toastTimer > 0 then
		toastTimer = math.max(0, toastTimer - dt)
		if toastTimer == 0 and toastLabel then
			toastLabel.Visible = false
		end
	end
end

function FlightHUD.updateWorldSnapshot(snapshot: any)
	if not snapshot then
		return
	end
	if snapshot.districts and districtLabel then
		local topLabel = "Oblivious"
		local topTier = 0
		for _, info in snapshot.districts do
			if info.tier > topTier then
				topTier = info.tier
				topLabel = `{info.label} (T{info.tier})`
			end
		end
		local seedPrefix = if typeof(snapshot.citySeed) == "number"
			then `Seed #{snapshot.citySeed}  |  `
			else ""
		districtLabel.Text = `{seedPrefix}Attention: {topLabel}`
	end
	if snapshot.slots then
		for id, btn in speciesButtons do
			local info = snapshot.slots[id]
			local def = SpeciesConfig.get(id)
			if info and def.maxSimultaneousCap then
				btn.Text = `{def.displayName} [{info.count}/{info.max}]`
			end
		end
	end
end

return FlightHUD
