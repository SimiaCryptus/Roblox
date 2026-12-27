--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Constants = require(ReplicatedStorage.Shared.Constants)
local LimbBudget = require(ReplicatedStorage.Shared.LimbBudget)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatController = require(script.Parent.CombatController)
local LocomotionController = require(script.Parent.LocomotionController)
local NetClient = require(script.Parent.NetClient)

type LimbSlot = Types.LimbSlot

local HUDController = {}

local localPlayer = Players.LocalPlayer

local function makeLabel(
	parent: Instance,
	text: string,
	size: UDim2,
	pos: UDim2,
	color: Color3,
	alignX: Enum.TextXAlignment?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Size = size
	lbl.Position = pos
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.RobotoMono
	lbl.TextColor3 = color
	lbl.TextScaled = true
	lbl.TextXAlignment = alignX or Enum.TextXAlignment.Left
	lbl.Text = text
	lbl.Parent = parent
	return lbl
end

local function makeBar(
	parent: Instance,
	pos: UDim2,
	fillColor: Color3,
	labelPrefix: string
): (Frame, TextLabel)
	local bg = Instance.new("Frame")
	bg.Size = UDim2.new(1, -16, 0, 18)
	bg.Position = pos
	bg.BackgroundColor3 = Color3.fromRGB(24, 26, 30)
	bg.BorderSizePixel = 0
	bg.Parent = parent

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = fillColor
	fill.BorderSizePixel = 0
	fill.Parent = bg

	local txt = makeLabel(
		bg,
		labelPrefix,
		UDim2.new(1, -8, 1, 0),
		UDim2.fromOffset(6, 0),
		Color3.fromRGB(245, 245, 245),
		Enum.TextXAlignment.Left
	)
	return fill, txt
end

function HUDController.init()
	local remotes = NetClient.init()
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "MonkeylanderHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.Parent = playerGui

	-- =========================================================================
	-- 1. TOP WORLD EPOCH & ANNOUNCEMENT BANNER
	-- =========================================================================
	local topBanner = Instance.new("Frame")
	topBanner.Size = UDim2.fromOffset(560, 34)
	topBanner.Position = UDim2.new(0.5, -280, 0, 8)
	topBanner.BackgroundColor3 = Color3.fromRGB(16, 20, 22)
	topBanner.BackgroundTransparency = 0.2
	topBanner.BorderSizePixel = 1
	topBanner.BorderColor3 = Color3.fromRGB(215, 165, 55)
	topBanner.Parent = screenGui

	local epochLabel = makeLabel(
		topBanner,
		"FACILITY 07 // DIRECTIVE: MONKEY MEAT PRODUCTION",
		UDim2.new(1, -16, 1, -6),
		UDim2.fromOffset(8, 3),
		Color3.fromRGB(255, 204, 82),
		Enum.TextXAlignment.Center
	)

	local toastLabel = makeLabel(
		screenGui,
		"",
		UDim2.fromOffset(660, 32),
		UDim2.new(0.5, -330, 0, 48),
		Color3.fromRGB(145, 255, 175),
		Enum.TextXAlignment.Center
	)

	local toastToken = 0
	local function showToast(msg: string, tint: Color3?)
		toastToken += 1
		local myToken = toastToken
		toastLabel.Text = msg
		toastLabel.TextColor3 = tint or Color3.fromRGB(145, 255, 175)
		task.delay(4.5, function()
			if toastToken == myToken then
				toastLabel.Text = ""
			end
		end)
	end

	-- =========================================================================
	-- 2. CENTER 3-WAY DIRECTIONAL SWORD RETICLE
	-- =========================================================================
	local reticle = Instance.new("Frame")
	reticle.Size = UDim2.fromOffset(110, 110)
	reticle.Position = UDim2.new(0.5, -55, 0.5, -35)
	reticle.BackgroundTransparency = 1
	reticle.Parent = screenGui

	local arcLeft = Instance.new("Frame")
	arcLeft.Size = UDim2.fromOffset(8, 36)
	arcLeft.Position = UDim2.fromOffset(12, 37)
	arcLeft.BorderSizePixel = 0
	arcLeft.Parent = reticle

	local arcRight = Instance.new("Frame")
	arcRight.Size = UDim2.fromOffset(8, 36)
	arcRight.Position = UDim2.fromOffset(90, 37)
	arcRight.BorderSizePixel = 0
	arcRight.Parent = reticle

	local arcVert = Instance.new("Frame")
	arcVert.Size = UDim2.fromOffset(36, 8)
	arcVert.Position = UDim2.fromOffset(37, 10)
	arcVert.BorderSizePixel = 0
	arcVert.Parent = reticle

	local function refreshDirectionReticle(dir: Types.AttackDirection)
		local activeCol = Color3.fromRGB(255, 208, 72)
		local idleCol = Color3.fromRGB(90, 96, 105)
		arcLeft.BackgroundColor3 = if dir == "Left" then activeCol else idleCol
		arcRight.BackgroundColor3 = if dir == "Right" then activeCol else idleCol
		arcVert.BackgroundColor3 = if dir == "Vertical" then activeCol else idleCol
		arcLeft.BackgroundTransparency = if dir == "Left" then 0.05 else 0.55
		arcRight.BackgroundTransparency = if dir == "Right" then 0.05 else 0.55
		arcVert.BackgroundTransparency = if dir == "Vertical" then 0.05 else 0.55
	end
	refreshDirectionReticle(CombatController.getDirection())
	CombatController.onDirectionChanged(refreshDirectionReticle)

	-- =========================================================================
	-- 3. BOTTOM-LEFT VITALS, ESSENCE TIER, LEDGER & STANCE PANEL
	-- =========================================================================
	local vitalsCard = Instance.new("Frame")
	vitalsCard.Size = UDim2.fromOffset(330, 162)
	vitalsCard.Position = UDim2.new(0, 14, 1, -176)
	vitalsCard.BackgroundColor3 = Color3.fromRGB(16, 19, 22)
	vitalsCard.BackgroundTransparency = 0.16
	vitalsCard.BorderSizePixel = 1
	vitalsCard.BorderColor3 = Color3.fromRGB(95, 110, 98)
	vitalsCard.Parent = screenGui

	local tierHeader = makeLabel(
		vitalsCard,
		"TIER 1: FLU SURVIVOR (10 ESSENCE)",
		UDim2.new(1, -16, 0, 20),
		UDim2.fromOffset(8, 6),
		Color3.fromRGB(145, 240, 175)
	)
	local stanceHeader = makeLabel(
		vitalsCard,
		"STANCE: SingleBladeAcrobat | GroundedBipedal",
		UDim2.new(1, -16, 0, 18),
		UDim2.fromOffset(8, 26),
		Color3.fromRGB(235, 210, 140)
	)
	local ledgerHeader = makeLabel(
		vitalsCard,
		"CORPSES: 0🐒 | SUPPLIED: 0/1000 | LIT: T0",
		UDim2.new(1, -16, 0, 18),
		UDim2.fromOffset(8, 45),
		Color3.fromRGB(210, 218, 225)
	)

	local hpFill, hpText =
		makeBar(vitalsCard, UDim2.fromOffset(8, 70), Color3.fromRGB(205, 62, 56), "HP")
	local poiseFill, poiseText =
		makeBar(vitalsCard, UDim2.fromOffset(8, 94), Color3.fromRGB(228, 175, 58), "POISE")
	local stamFill, stamText =
		makeBar(vitalsCard, UDim2.fromOffset(8, 118), Color3.fromRGB(72, 178, 124), "STAMINA")

	local loadoutToggleBtn = Instance.new("TextButton")
	loadoutToggleBtn.Size = UDim2.new(1, -16, 0, 20)
	loadoutToggleBtn.Position = UDim2.fromOffset(8, 139)
	loadoutToggleBtn.BackgroundColor3 = Color3.fromRGB(48, 62, 54)
	loadoutToggleBtn.BorderSizePixel = 0
	loadoutToggleBtn.Font = Enum.Font.RobotoMono
	loadoutToggleBtn.TextColor3 = Color3.fromRGB(235, 245, 235)
	loadoutToggleBtn.TextScaled = true
	loadoutToggleBtn.Text = "[L] 6-LIMB SWORD LOADOUT & ASPECTS"
	loadoutToggleBtn.Parent = vitalsCard

	-- =========================================================================
	-- 4. INTERACTIVE 6-SLOT LIMB LOADOUT DRAWER ([L])
	-- =========================================================================
	local drawer = Instance.new("Frame")
	drawer.Size = UDim2.fromOffset(440, 340)
	drawer.Position = UDim2.new(0, 356, 1, -354)
	drawer.BackgroundColor3 = Color3.fromRGB(15, 18, 22)
	drawer.BackgroundTransparency = 0.08
	drawer.BorderSizePixel = 1
	drawer.BorderColor3 = Color3.fromRGB(215, 170, 68)
	drawer.Visible = false
	drawer.Parent = screenGui

	makeLabel(
		drawer,
		"6-SLOT PRIMATE LIMB ALLOCATION (CLICK TO CYCLE OWNED BLADES)",
		UDim2.new(1, -16, 0, 22),
		UDim2.fromOffset(8, 6),
		Color3.fromRGB(255, 208, 86)
	)

	local budgetSummaryLbl = makeLabel(
		drawer,
		"",
		UDim2.new(1, -16, 0, 38),
		UDim2.fromOffset(8, 30),
		Color3.fromRGB(185, 225, 195)
	)

	local slotButtons: { [LimbSlot]: TextButton } = {} :: any
	for idx, slot in Constants.LIMB_SLOTS do
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.47, 0, 0, 34)
		local col = (idx - 1) % 2
		local row = math.floor((idx - 1) / 2)
		btn.Position = UDim2.new(0.02 + col * 0.49, 0, 0, 74 + row * 40)
		btn.BackgroundColor3 = Color3.fromRGB(32, 38, 44)
		btn.BorderSizePixel = 1
		btn.BorderColor3 = Color3.fromRGB(85, 98, 108)
		btn.Font = Enum.Font.RobotoMono
		btn.TextColor3 = Color3.fromRGB(240, 240, 240)
		btn.TextScaled = true
		btn.Parent = drawer
		slotButtons[slot] = btn

		btn.Activated:Connect(function()
			local prof = NetClient.getProfile()
			-- Build cycle list of owned weapons compatible with this limb slot + Empty (Unarmed)
			local options: { string } = { "" }
			for weaponId, count in prof.ownedWeapons do
				if count > 0 and LimbBudget.isWeaponAllowedInSlot(weaponId, slot) then
					table.insert(options, weaponId)
				end
			end
			table.sort(options)

			local current = LimbBudget.getWeaponInSlot(prof.equippedLoadout, slot) or ""
			local nextChoice = ""
			for i, opt in options do
				if opt == current then
					nextChoice = options[(i % #options) + 1]
					break
				end
			end

			remotes.LoadoutRequest:FireServer({
				kind = "EquipSlot",
				slot = slot,
				weaponId = if nextChoice == "" then nil else nextChoice,
			})
		end)
	end

	local armorBtn = Instance.new("TextButton")
	armorBtn.Size = UDim2.new(0.31, 0, 0, 28)
	armorBtn.Position = UDim2.new(0.02, 0, 0, 198)
	armorBtn.BackgroundColor3 = Color3.fromRGB(38, 46, 54)
	armorBtn.Font = Enum.Font.RobotoMono
	armorBtn.TextColor3 = Color3.new(1, 1, 1)
	armorBtn.TextScaled = true
	armorBtn.Text = "ARMOR: NONE"
	armorBtn.Parent = drawer
	armorBtn.Activated:Connect(function()
		remotes.LoadoutRequest:FireServer({ kind = "ToggleGear", gearId = "ReinforcedArmor" })
	end)

	local crownBtn = Instance.new("TextButton")
	crownBtn.Size = UDim2.new(0.31, 0, 0, 28)
	crownBtn.Position = UDim2.new(0.345, 0, 0, 198)
	crownBtn.BackgroundColor3 = Color3.fromRGB(54, 46, 30)
	crownBtn.Font = Enum.Font.RobotoMono
	crownBtn.TextColor3 = Color3.new(1, 1, 1)
	crownBtn.TextScaled = true
	crownBtn.Text = "CROWN: NONE"
	crownBtn.Parent = drawer
	crownBtn.Activated:Connect(function()
		remotes.LoadoutRequest:FireServer({ kind = "ToggleGear", gearId = "CeremonialCrown" })
	end)

	local sheatheBtn = Instance.new("TextButton")
	sheatheBtn.Size = UDim2.new(0.31, 0, 0, 28)
	sheatheBtn.Position = UDim2.new(0.67, 0, 0, 198)
	sheatheBtn.BackgroundColor3 = Color3.fromRGB(85, 42, 38)
	sheatheBtn.Font = Enum.Font.RobotoMono
	sheatheBtn.TextColor3 = Color3.new(1, 1, 1)
	sheatheBtn.TextScaled = true
	sheatheBtn.Text = "SHEATHE ALL"
	sheatheBtn.Parent = drawer
	sheatheBtn.Activated:Connect(function()
		remotes.LoadoutRequest:FireServer({ kind = "SheatheAll" })
	end)

	local aspectsLbl = makeLabel(
		drawer,
		"",
		UDim2.new(1, -16, 0, 96),
		UDim2.fromOffset(8, 234),
		Color3.fromRGB(210, 222, 235)
	)

	-- =========================================================================
	-- 5. COMPACT CONTROLS GUIDE CARD (BOTTOM-RIGHT, TOGGLE [H])
	-- =========================================================================
	local helpCard = Instance.new("Frame")
	helpCard.Size = UDim2.fromOffset(275, 168)
	helpCard.Position = UDim2.new(1, -289, 1, -182)
	helpCard.BackgroundColor3 = Color3.fromRGB(16, 19, 22)
	helpCard.BackgroundTransparency = 0.22
	helpCard.BorderSizePixel = 1
	helpCard.BorderColor3 = Color3.fromRGB(78, 88, 96)
	helpCard.Parent = screenGui

	makeLabel(
		helpCard,
		"PRIMATE CONTROLS [H TO HIDE]\n"
			.. "• LMB: Slash | R / Shift+LMB: Cleave\n"
			.. "• RMB Tap: 160ms Parry | Hold: Guard\n"
			.. "• Q: Feint | Z: Signature | T: Throw\n"
			.. "• Hold Space: Essence Leap | Ctrl: Vault\n"
			.. "• Walk into Walls: Climb | Shift: WallRun\n"
			.. "• C: Swing Branch | X: Tail-Hang | V: Handstand\n"
			.. "• F: Eat Corpse | G: Carry/Throw Corpse\n"
			.. "• L: 6-Limb Loadout | Y/MMB: Lock-On",
		UDim2.new(1, -12, 1, -10),
		UDim2.fromOffset(6, 5),
		Color3.fromRGB(205, 215, 220)
	)

	local function refreshLoadoutDrawer()
		local prof = NetClient.getProfile()
		local budget = NetClient.getBudget()
		local tier = NetClient.getTier()

		tierHeader.Text =
			`TIER {tier.tier}: {string.upper(tier.title)} ({prof.totalEssence} ESSENCE | {string.format(
				"%.2fx",
				tier.scaleMultiplier
			)})`
		ledgerHeader.Text =
			`MONKEYS: {prof.corpseCredits}🐒 | BANANAS: {prof.bananaCredits}🍌 | SUPPLIED: {prof.lifetimeMonkeysSupplied}/1000 | LIT: T{prof.literacyTier}`

		local climbDesc = if budget.forcesCartwheel
			then "CARTWHEEL BLITZ ONLY (30 STUDS/S)"
			elseif
				budget.canFreeClimb
			then `FREE CLIMB ({math.floor(budget.freeClimbSpeed)} STUDS/S)`
			elseif budget.canBladeAnchorClimb then `BLADE-ANCHOR ({math.floor(
				budget.bladeAnchorClimbSpeed
			)} STUDS/S)`
			else "NO CLIMB (NEED FREE LIMBS OR BLADE-ANCHOR)"

		budgetSummaryLbl.Text =
			`STANCE: {budget.stanceId} | SIG [Z]: {budget.signatureMoveId}\nLOCOMOTION: {climbDesc}`

		for _, slot in Constants.LIMB_SLOTS do
			local wId = LimbBudget.getWeaponInSlot(prof.equippedLoadout, slot)
			local wName = if wId and Constants.WEAPONS[wId]
				then Constants.WEAPONS[wId].displayName
				else "[FREE GRIP]"
			slotButtons[slot].Text = `{slot}:\n{wName}`
			slotButtons[slot].BackgroundColor3 = if wId
				then Color3.fromRGB(58, 46, 32)
				else Color3.fromRGB(28, 46, 36)
		end

		armorBtn.Text = if prof.equippedArmor
			then "ARMOR: EQUIPPED"
			elseif prof.ownedGear.ReinforcedArmor then "ARMOR: OFF"
			else "ARMOR: UNOWNED"
		crownBtn.Text = if prof.equippedCrown
			then "CROWN: EQUIPPED"
			elseif prof.ownedGear.CeremonialCrown then "CROWN: OFF"
			else "CROWN: UNOWNED"

		local techList: { string } = {}
		for techId, active in prof.unlockedTechniques do
			if active then
				table.insert(techList, techId)
			end
		end
		table.sort(techList)
		aspectsLbl.Text = `ASPECTS — Martial:{prof.aspectPoints.Martial} | Acro:{prof.aspectPoints.Acrobatics} | Phil:{prof.aspectPoints.Philosophy} | Royal:{prof.aspectPoints.Royalty}\n`
			.. `TECHNIQUES: {table.concat(techList, ", ")}`
	end

	loadoutToggleBtn.Activated:Connect(function()
		drawer.Visible = not drawer.Visible
		refreshLoadoutDrawer()
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.L then
			drawer.Visible = not drawer.Visible
			refreshLoadoutDrawer()
		elseif input.KeyCode == Enum.KeyCode.H then
			helpCard.Visible = not helpCard.Visible
		end
	end)

	NetClient.onProfileUpdated(function()
		refreshLoadoutDrawer()
	end)

	NetClient.onWorldStateUpdated(function(ws)
		if ws.epoch == "PeaceCrisis" then
			epochLabel.Text = "⚠ PEACE CRISIS (-41% OUTPUT) // SWORD OF KINGS AT TERMINAL!"
			epochLabel.TextColor3 = Color3.fromRGB(255, 130, 75)
		elseif ws.epoch == "GrandAllianceSiege" then
			epochLabel.Text = "⚔ GRAND ALLIANCE SIEGE // ALL SEVEN KINGDOMS UNITE!"
			epochLabel.TextColor3 = Color3.fromRGB(255, 85, 85)
		elseif ws.epoch == "BananaWars" then
			epochLabel.Text = "🍌 THE BANANA WARS // PRIMARY OBJECTIVE: GROW BANANAS"
			epochLabel.TextColor3 = Color3.fromRGB(255, 230, 70)
		else
			epochLabel.Text = "FACILITY 07 // DIRECTIVE: MONKEY MEAT PRODUCTION"
			epochLabel.TextColor3 = Color3.fromRGB(255, 204, 82)
		end
		if ws.announcement then
			showToast(ws.announcement, Color3.fromRGB(255, 218, 92))
		end
	end)

	remotes.CombatFeedback.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if payload.kind == "Banner" and type(payload.text) == "string" then
			showToast(payload.text, Color3.fromRGB(255, 205, 110))
		elseif payload.kind == "EssenceAbsorbed" and type(payload.text) == "string" then
			showToast(payload.text, Color3.fromRGB(130, 255, 175))
		elseif payload.kind == "ConsumeChannelStart" then
			showToast(
				`CONSUMING {payload.victimName}... (HOLD STILL 2.5S)`,
				Color3.fromRGB(180, 245, 150)
			)
		elseif payload.kind == "TerminalReceipt" and type(payload.text) == "string" then
			local col = if payload.accepted
				then Color3.fromRGB(135, 255, 165)
				else Color3.fromRGB(255, 105, 95)
			showToast(payload.text, col)
		end
	end)

	refreshLoadoutDrawer()

	RunService.RenderStepped:Connect(function()
		local char = localPlayer.Character
		if not char then
			return
		end
		local hp = (char:GetAttribute("HP") :: number?) or 100
		local maxHp = math.max(1, (char:GetAttribute("MaxHP") :: number?) or 100)
		local poise = (char:GetAttribute("Poise") :: number?) or 100
		local maxPoise = math.max(1, (char:GetAttribute("MaxPoise") :: number?) or 100)
		local stam = (char:GetAttribute("Stamina") :: number?) or 100
		local maxStam = math.max(1, (char:GetAttribute("MaxStamina") :: number?) or 100)

		hpFill.Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1)
		hpText.Text = `HP: {math.floor(hp)} / {maxHp}`

		poiseFill.Size = UDim2.fromScale(math.clamp(poise / maxPoise, 0, 1), 1)
		poiseText.Text = `POISE: {math.floor(poise)} / {maxPoise}`

		stamFill.Size = UDim2.fromScale(math.clamp(stam / maxStam, 0, 1), 1)
		stamText.Text = `STAMINA: {math.floor(stam)} / {maxStam}`

		local budget = NetClient.getBudget()
		local locoState = LocomotionController.getState()
		local carryTag = if localPlayer:GetAttribute("CarryingCorpse") == true
			then " [CARRYING BODY]"
			else ""
		stanceHeader.Text = `{budget.stanceId} | {locoState}{carryTag}`
	end)
end

return HUDController
