--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)

export type SpeciesId = SpeciesConfig.SpeciesId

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
end

function FlightHUD.toggleSpeciesDrawer()
	if speciesDrawer then
		speciesDrawer.Visible = not speciesDrawer.Visible
	end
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
	if species.isFlyer then
		controlsLabel.Text =
			"SPACE: Flap | W/S + Cam: Pitch | A/D: Bank | SHIFT: Tuck | CTRL/C: Flare+Feet | Scroll/I/O: Zoom (1st/3rd) | Q: Poop | F: Grab/Eat | TAB: Species"
	elseif species.id == "Squirrel" then
		controlsLabel.Text =
			"WASD: Climb/Run | SPACE: Leap (onto birds!) | SHIFT: Sprint | F: Grab/Eat | V: Call | Right-Drag: Camera | TAB: Species"
	elseif species.id == "Raccoon" then
		controlsLabel.Text =
			"WASD: Walk/Climb | SPACE: Jump | SHIFT: Sprint | F: Open Dumpster / Grab / Eat | V: Call | TAB: Species"
	else
		controlsLabel.Text =
			"WASD: Sprint | Q: Enter/Exit Sewer Grate | SPACE: Hop | Scroll/I/O: Zoom | F: Grab/Eat | V: Squeak | TAB: Species"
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
