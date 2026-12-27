--!strict

local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GummyCatalog = require(ReplicatedStorage.Shared.GummyCatalog)
local GummyCrafting = require(ReplicatedStorage.Shared.GummyCrafting)
local OrderSystem = require(ReplicatedStorage.Shared.OrderSystem)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

export type Snapshot = {
	coins: number,
	sugarStars: number,
	totalCrafted: number,
	totalEarned: number,
	rebirths: number,
	orderStreak: number,
	sugarRushCharge: number,
	sugarRushRemaining: number,
	jarCapacity: number,
	batchSize: number,
	selectedFlavorId: string,
	selectedMoldId: string,
	selectedCoatingId: string,
	unlockedFlavors: { [string]: boolean },
	unlockedMolds: { [string]: boolean },
	unlockedCoatings: { [string]: boolean },
	upgrades: { [string]: number },
	discoveredRecipes: { [string]: boolean },
	inventory: { GummyCrafting.GummyItem },
	orders: { OrderSystem.CustomerOrder },
	showcaseGummy: GummyCrafting.GummyItem?,
	activeBuffLabel: string?,
	activeBuffType: string?,
	activeBuffRemaining: number,
}

export type HUDActions = {
	onStartCraft: () -> (),
	onSelectLoadout: (flavorId: string, moldId: string, coatingId: string) -> (),
	onSellGummy: (gummyId: number) -> (),
	onSellAll: () -> (),
	onToggleFavorite: (gummyId: number) -> (),
	onEatGummy: (gummyId: number) -> (),
	onSetShowcase: (gummyId: number) -> (),
	onFulfillOrder: (orderId: number, gummyId: number) -> (),
	onBuyUnlock: (category: string, id: string) -> (),
	onBuyUpgrade: (upgradeId: string) -> (),
	onPerformRebirth: () -> (),
}

export type HUDController = {
	screenGui: ScreenGui,
	updateSnapshot: (snapshot: Snapshot) -> (),
	openStation: (stationId: Remotes.StationId) -> (),
	closeModal: () -> (),
	showToast: (text: string, style: string?) -> (),
	setFeverBanner: (active: boolean, duration: number?) -> (),
}

local GummyHUD = {}

local function rgbToColor3(rgb: GummyCatalog.RGB): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function formatNumber(n: number): string
	if n >= 1000000 then
		return string.format("%.2fM", n / 1000000)
	elseif n >= 10000 then
		return string.format("%.1fK", n / 1000)
	end
	return tostring(math.floor(n))
end

local function makePill(
	parent: Instance,
	name: string,
	width: number,
	accent: Color3,
	initialText: string
): (Frame, TextLabel)
	local pill = Instance.new("Frame")
	pill.Name = name
	pill.Size = UDim2.fromOffset(width, 42)
	pill.BackgroundColor3 = Color3.fromRGB(28, 18, 48)
	pill.BackgroundTransparency = 0.08
	pill.Parent = parent
	Instance.new("UICorner", pill).CornerRadius = UDim.new(0, 14)

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = 2.5
	stroke.Parent = pill

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -16, 1, 0)
	label.Position = UDim2.fromOffset(8, 0)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.Text = initialText
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextSize = 18
	label.Parent = pill

	return pill, label
end

function GummyHUD.create(playerGui: PlayerGui, actions: HUDActions): HUDController
	local existing = playerGui:FindFirstChild("GummyLabHUD")
	if existing then
		existing:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "GummyLabHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	-- TOP BAR: Stats & Sugar Rush Meter
	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, -24, 0, 52)
	topBar.Position = UDim2.fromOffset(12, 10)
	topBar.BackgroundTransparency = 1
	topBar.Parent = screenGui

	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topLayout.Padding = UDim.new(0, 10)
	topLayout.Parent = topBar

	local _, coinsLabel =
		makePill(topBar, "CoinsPill", 155, Color3.fromRGB(255, 212, 62), "Coins: 0")
	local _, starsLabel =
		makePill(topBar, "StarsPill", 145, Color3.fromRGB(165, 118, 255), "Stars: 0")
	local _, jarLabel = makePill(topBar, "JarPill", 140, Color3.fromRGB(92, 224, 255), "Jar: 0/20")

	-- Sugar Rush Fever Meter
	local rushFrame = Instance.new("Frame")
	rushFrame.Name = "SugarRushBar"
	rushFrame.Size = UDim2.fromOffset(230, 42)
	rushFrame.BackgroundColor3 = Color3.fromRGB(28, 18, 48)
	rushFrame.Parent = topBar
	Instance.new("UICorner", rushFrame).CornerRadius = UDim.new(0, 14)
	local rushStroke = Instance.new("UIStroke")
	rushStroke.Color = Color3.fromRGB(255, 96, 198)
	rushStroke.Thickness = 2.5
	rushStroke.Parent = rushFrame

	local rushFill = Instance.new("Frame")
	rushFill.Size = UDim2.fromScale(0, 1)
	rushFill.BackgroundColor3 = Color3.fromRGB(255, 86, 178)
	rushFill.BorderSizePixel = 0
	rushFill.Parent = rushFrame
	Instance.new("UICorner", rushFill).CornerRadius = UDim.new(0, 12)
	local rushGrad = Instance.new("UIGradient")
	rushGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 86, 168)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 210, 64)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(82, 232, 255)),
	})
	rushGrad.Parent = rushFill

	local rushLabel = Instance.new("TextLabel")
	rushLabel.Size = UDim2.fromScale(1, 1)
	rushLabel.BackgroundTransparency = 1
	rushLabel.Font = Enum.Font.FredokaOne
	rushLabel.Text = "SUGAR RUSH: 0%"
	rushLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	rushLabel.TextStrokeTransparency = 0.3
	rushLabel.TextSize = 16
	rushLabel.ZIndex = 3
	rushLabel.Parent = rushFrame

	-- Active Eat Buff Pill (hidden when no buff)
	local buffPill, buffLabel =
		makePill(screenGui, "BuffPill", 260, Color3.fromRGB(98, 245, 162), "")
	buffPill.AnchorPoint = Vector2.new(0.5, 0)
	buffPill.Position = UDim2.new(0.5, 0, 0, 66)
	buffPill.Visible = false

	-- Fever Celebration Banner
	local feverBanner = Instance.new("TextLabel")
	feverBanner.Name = "FeverBanner"
	feverBanner.Size = UDim2.fromOffset(480, 44)
	feverBanner.AnchorPoint = Vector2.new(0.5, 0)
	feverBanner.Position = UDim2.new(0.5, 0, 0, 68)
	feverBanner.BackgroundColor3 = Color3.fromRGB(255, 76, 164)
	feverBanner.Font = Enum.Font.FredokaOne
	feverBanner.Text = "SUGAR RUSH FEVER! 2X COINS + GOLDEN GUMMY RAIN!"
	feverBanner.TextColor3 = Color3.fromRGB(255, 248, 175)
	feverBanner.TextScaled = true
	feverBanner.Visible = false
	feverBanner.ZIndex = 12
	feverBanner.Parent = screenGui
	Instance.new("UICorner", feverBanner).CornerRadius = UDim.new(0, 14)

	-- Toast Notification Stack
	local toastContainer = Instance.new("Frame")
	toastContainer.Name = "ToastStack"
	toastContainer.Size = UDim2.fromOffset(420, 160)
	toastContainer.AnchorPoint = Vector2.new(0.5, 0)
	toastContainer.Position = UDim2.new(0.5, 0, 0, 118)
	toastContainer.BackgroundTransparency = 1
	toastContainer.ZIndex = 50
	toastContainer.Parent = screenGui

	local toastLayout = Instance.new("UIListLayout")
	toastLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	toastLayout.Padding = UDim.new(0, 6)
	toastLayout.Parent = toastContainer

	-- BOTTOM ACTION DOCK
	local dock = Instance.new("Frame")
	dock.Name = "ActionDock"
	dock.Size = UDim2.new(1, -24, 0, 68)
	dock.AnchorPoint = Vector2.new(0.5, 1)
	dock.Position = UDim2.new(0.5, 0, 1, -14)
	dock.BackgroundTransparency = 1
	dock.Parent = screenGui

	local dockLayout = Instance.new("UIListLayout")
	dockLayout.FillDirection = Enum.FillDirection.Horizontal
	dockLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dockLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dockLayout.Padding = UDim.new(0, 10)
	dockLayout.Parent = dock

	local function makeDockButton(
		label: string,
		color: Color3,
		width: number,
		station: Remotes.StationId
	): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = `Dock_{station}`
		btn.Size = UDim2.fromOffset(width, 56)
		btn.BackgroundColor3 = color
		btn.Font = Enum.Font.FredokaOne
		btn.Text = label
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 20
		btn.AutoButtonColor = true
		btn.Parent = dock
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 16)
		local st = Instance.new("UIStroke")
		st.Color = Color3.fromRGB(255, 255, 255)
		st.Thickness = 2.5
		st.Transparency = 0.25
		st.Parent = btn
		return btn
	end

	local btnCraft = makeDockButton("MAKE GUMMIES!", Color3.fromRGB(255, 72, 156), 195, "Craft")
	local btnJar = makeDockButton("GUMMY JAR", Color3.fromRGB(58, 174, 245), 140, "Jar")
	local btnOrders = makeDockButton("ORDERS", Color3.fromRGB(76, 206, 132), 130, "Orders")
	local btnUpgrades = makeDockButton("UPGRADES", Color3.fromRGB(146, 88, 255), 140, "Upgrades")
	local btnCodex = makeDockButton("CODEX", Color3.fromRGB(245, 166, 46), 120, "Codex")

	-- MODAL WINDOW (Shared sleek container for Craft, Jar, Orders, Upgrades, Codex)
	local modal = Instance.new("Frame")
	modal.Name = "StationModal"
	modal.Size = UDim2.fromOffset(680, 470)
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.BackgroundColor3 = Color3.fromRGB(28, 18, 50)
	modal.BackgroundTransparency = 0.04
	modal.Visible = false
	modal.ZIndex = 20
	modal.Parent = screenGui
	Instance.new("UICorner", modal).CornerRadius = UDim.new(0, 22)
	local modalStroke = Instance.new("UIStroke")
	modalStroke.Color = Color3.fromRGB(255, 114, 194)
	modalStroke.Thickness = 3.5
	modalStroke.Parent = modal

	local modalTitle = Instance.new("TextLabel")
	modalTitle.Size = UDim2.new(1, -90, 0, 44)
	modalTitle.Position = UDim2.fromOffset(20, 12)
	modalTitle.BackgroundTransparency = 1
	modalTitle.Font = Enum.Font.FredokaOne
	modalTitle.TextXAlignment = Enum.TextXAlignment.Left
	modalTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	modalTitle.TextSize = 28
	modalTitle.ZIndex = 21
	modalTitle.Parent = modal

	local modalClose = Instance.new("TextButton")
	modalClose.Size = UDim2.fromOffset(40, 40)
	modalClose.Position = UDim2.new(1, -54, 0, 14)
	modalClose.BackgroundColor3 = Color3.fromRGB(235, 76, 118)
	modalClose.Font = Enum.Font.FredokaOne
	modalClose.Text = "X"
	modalClose.TextColor3 = Color3.fromRGB(255, 255, 255)
	modalClose.TextSize = 22
	modalClose.ZIndex = 22
	modalClose.Parent = modal
	Instance.new("UICorner", modalClose).CornerRadius = UDim.new(0, 12)

	local modalBody = Instance.new("ScrollingFrame")
	modalBody.Name = "ModalBody"
	modalBody.Size = UDim2.new(1, -32, 1, -76)
	modalBody.Position = UDim2.fromOffset(16, 62)
	modalBody.BackgroundTransparency = 1
	modalBody.ScrollBarThickness = 8
	modalBody.CanvasSize = UDim2.fromOffset(0, 0)
	modalBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
	modalBody.ZIndex = 21
	modalBody.Parent = modal

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Parent = modalBody

	local currentSnapshot: Snapshot? = nil
	local currentStation: Remotes.StationId? = nil
	local currentShopTab = "Equipment"

	local function clearBody()
		for _, child in modalBody:GetChildren() do
			if not child:IsA("UIListLayout") then
				child:Destroy()
			end
		end
	end

	local function addSectionHeader(text: string, order: number)
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.new(1, -8, 0, 26)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.FredokaOne
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = text
		lbl.TextColor3 = Color3.fromRGB(165, 232, 255)
		lbl.TextSize = 19
		lbl.LayoutOrder = order
		lbl.ZIndex = 22
		lbl.Parent = modalBody
	end

	local function renderCraft(snap: Snapshot)
		modalTitle.Text = `GUMMY MIXER LAB (Batch Size: x{snap.batchSize})`
		modalStroke.Color = Color3.fromRGB(255, 86, 166)

		-- Secret recipe live preview!
		local secret = GummyCatalog.getSecretRecipe(
			snap.selectedFlavorId,
			snap.selectedMoldId,
			snap.selectedCoatingId
		)
		local preview = Instance.new("Frame")
		preview.Size = UDim2.new(1, -8, 0, 82)
		preview.BackgroundColor3 = Color3.fromRGB(46, 28, 82)
		preview.LayoutOrder = 1
		preview.ZIndex = 22
		preview.Parent = modalBody
		Instance.new("UICorner", preview).CornerRadius = UDim.new(0, 16)

		local prevText = Instance.new("TextLabel")
		prevText.Size = UDim2.new(1, -210, 1, -12)
		prevText.Position = UDim2.fromOffset(14, 6)
		prevText.BackgroundTransparency = 1
		prevText.Font = Enum.Font.GothamBold
		prevText.TextXAlignment = Enum.TextXAlignment.Left
		prevText.TextWrapped = true
		prevText.TextSize = 15
		prevText.ZIndex = 23
		prevText.Parent = preview

		local flavor = GummyCatalog.getFlavor(snap.selectedFlavorId) or GummyCatalog.FLAVORS[1]
		local mold = GummyCatalog.getMold(snap.selectedMoldId) or GummyCatalog.MOLDS[1]
		local coating = GummyCatalog.getCoating(snap.selectedCoatingId) or GummyCatalog.COATINGS[1]

		if secret then
			if snap.discoveredRecipes[secret.id] then
				prevText.Text =
					`RECIPE: {secret.name} ({secret.bonusMultiplier}x Bonus!)\n{flavor.name} + {mold.name} + {coating.name}`
				prevText.TextColor3 = Color3.fromRGB(122, 248, 178)
			else
				prevText.Text =
					`SECRET RECIPE DETECTED! Craft now to discover!\n{flavor.name} + {mold.name} + {coating.name}`
				prevText.TextColor3 = Color3.fromRGB(255, 224, 86)
			end
		else
			prevText.Text =
				`Selected: {flavor.name} {mold.name}\nCoating: {coating.name}  |  Eat Buff: {flavor.buffLabel}`
			prevText.TextColor3 = Color3.fromRGB(240, 235, 255)
		end

		local cookBtn = Instance.new("TextButton")
		cookBtn.Size = UDim2.fromOffset(180, 56)
		cookBtn.Position = UDim2.new(1, -194, 0.5, -28)
		cookBtn.BackgroundColor3 = Color3.fromRGB(255, 72, 156)
		cookBtn.Font = Enum.Font.FredokaOne
		cookBtn.Text = "START MIXING!"
		cookBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		cookBtn.TextSize = 22
		cookBtn.ZIndex = 23
		cookBtn.Parent = preview
		Instance.new("UICorner", cookBtn).CornerRadius = UDim.new(0, 14)
		cookBtn.Activated:Connect(function()
			modal.Visible = false
			actions.onStartCraft()
		end)

		local function addChoiceGrid(
			title: string,
			orderStart: number,
			items: {
				{
					id: string,
					name: string,
					color: Color3,
					unlocked: boolean,
					selected: boolean,
				}
			},
			onPick: (id: string) -> ()
		)
			addSectionHeader(title, orderStart)
			local gridHost = Instance.new("Frame")
			gridHost.Size = UDim2.new(1, -8, 0, 0)
			gridHost.AutomaticSize = Enum.AutomaticSize.Y
			gridHost.BackgroundTransparency = 1
			gridHost.LayoutOrder = orderStart + 1
			gridHost.ZIndex = 22
			gridHost.Parent = modalBody

			local grid = Instance.new("UIGridLayout")
			grid.CellSize = UDim2.fromOffset(148, 44)
			grid.CellPadding = UDim2.fromOffset(8, 8)
			grid.Parent = gridHost

			for _, entry in items do
				local b = Instance.new("TextButton")
				b.BackgroundColor3 = if entry.selected
					then entry.color
					elseif entry.unlocked then Color3.fromRGB(48, 34, 82)
					else Color3.fromRGB(32, 24, 52)
				b.Font = Enum.Font.GothamBold
				b.Text = if entry.unlocked then entry.name else `Locked: {entry.name}`
				b.TextColor3 = if entry.unlocked
					then Color3.fromRGB(255, 255, 255)
					else Color3.fromRGB(145, 135, 165)
				b.TextScaled = true
				b.ZIndex = 23
				b.Parent = gridHost
				Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
				if entry.selected then
					local s = Instance.new("UIStroke")
					s.Color = Color3.fromRGB(255, 255, 255)
					s.Thickness = 2.5
					s.Parent = b
				end
				b.Activated:Connect(function()
					if entry.unlocked then
						onPick(entry.id)
					end
				end)
			end
		end

		local flavorChoices = {}
		for _, f in GummyCatalog.FLAVORS do
			table.insert(flavorChoices, {
				id = f.id,
				name = f.name,
				color = rgbToColor3(f.color),
				unlocked = snap.unlockedFlavors[f.id] == true,
				selected = snap.selectedFlavorId == f.id,
			})
		end
		addChoiceGrid("1. CHOOSE FLAVOR", 10, flavorChoices, function(id: string)
			actions.onSelectLoadout(id, snap.selectedMoldId, snap.selectedCoatingId)
		end)

		local moldChoices = {}
		for _, m in GummyCatalog.MOLDS do
			table.insert(moldChoices, {
				id = m.id,
				name = m.name,
				color = Color3.fromRGB(78, 178, 255),
				unlocked = snap.unlockedMolds[m.id] == true,
				selected = snap.selectedMoldId == m.id,
			})
		end
		addChoiceGrid("2. CHOOSE MOLD SHAPE", 20, moldChoices, function(id: string)
			actions.onSelectLoadout(snap.selectedFlavorId, id, snap.selectedCoatingId)
		end)

		local coatingChoices = {}
		for _, c in GummyCatalog.COATINGS do
			table.insert(coatingChoices, {
				id = c.id,
				name = c.name,
				color = Color3.fromRGB(185, 108, 255),
				unlocked = snap.unlockedCoatings[c.id] == true,
				selected = snap.selectedCoatingId == c.id,
			})
		end
		addChoiceGrid("3. CHOOSE COATING", 30, coatingChoices, function(id: string)
			actions.onSelectLoadout(snap.selectedFlavorId, snap.selectedMoldId, id)
		end)
	end

	local function renderJar(snap: Snapshot)
		modalTitle.Text = `GUMMY JAR ({#snap.inventory} / {snap.jarCapacity})`
		modalStroke.Color = Color3.fromRGB(82, 206, 255)

		local topRow = Instance.new("Frame")
		topRow.Size = UDim2.new(1, -8, 0, 48)
		topRow.BackgroundTransparency = 1
		topRow.LayoutOrder = 1
		topRow.ZIndex = 22
		topRow.Parent = modalBody

		local sellAllBtn = Instance.new("TextButton")
		sellAllBtn.Size = UDim2.fromOffset(250, 44)
		sellAllBtn.BackgroundColor3 = Color3.fromRGB(74, 208, 128)
		sellAllBtn.Font = Enum.Font.FredokaOne
		sellAllBtn.Text = "SELL ALL UNFAVORITED"
		sellAllBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		sellAllBtn.TextSize = 19
		sellAllBtn.ZIndex = 23
		sellAllBtn.Parent = topRow
		Instance.new("UICorner", sellAllBtn).CornerRadius = UDim.new(0, 12)
		sellAllBtn.Activated:Connect(function()
			actions.onSellAll()
		end)

		local hint = Instance.new("TextLabel")
		hint.Size = UDim2.new(1, -264, 1, 0)
		hint.Position = UDim2.fromOffset(262, 0)
		hint.BackgroundTransparency = 1
		hint.Font = Enum.Font.GothamBold
		hint.Text = "Tip: EAT gummies for speed/jump/luck buffs, or DISPLAY your best!"
		hint.TextColor3 = Color3.fromRGB(210, 210, 240)
		hint.TextWrapped = true
		hint.TextXAlignment = Enum.TextXAlignment.Left
		hint.TextSize = 13
		hint.ZIndex = 22
		hint.Parent = topRow

		if #snap.inventory == 0 then
			local empty = Instance.new("TextLabel")
			empty.Size = UDim2.new(1, -8, 0, 80)
			empty.BackgroundTransparency = 1
			empty.Font = Enum.Font.FredokaOne
			empty.Text = "Your Gummy Jar is empty! Click MAKE GUMMIES to cook a fresh batch!"
			empty.TextColor3 = Color3.fromRGB(200, 190, 230)
			empty.TextSize = 20
			empty.LayoutOrder = 2
			empty.ZIndex = 22
			empty.Parent = modalBody
			return
		end

		-- Show newest/highest gummies cleanly
		for i = #snap.inventory, 1, -1 do
			local item = snap.inventory[i]
			local rarity = GummyCatalog.getRarity(item.rarityId) or GummyCatalog.RARITIES[1]
			local flavor = GummyCatalog.getFlavor(item.flavorId) or GummyCatalog.FLAVORS[1]
			local rarityColor = rgbToColor3(rarity.color)

			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 68)
			row.BackgroundColor3 = Color3.fromRGB(40, 26, 70)
			row.LayoutOrder = (#snap.inventory - i) + 2
			row.ZIndex = 22
			row.Parent = modalBody
			Instance.new("UICorner", row).CornerRadius = UDim.new(0, 14)
			local st = Instance.new("UIStroke")
			st.Color = rarityColor
			st.Thickness = 2
			st.Parent = row

			local swatch = Instance.new("Frame")
			swatch.Size = UDim2.fromOffset(44, 44)
			swatch.Position = UDim2.fromOffset(12, 12)
			swatch.BackgroundColor3 = rgbToColor3(flavor.color)
			swatch.ZIndex = 23
			swatch.Parent = row
			Instance.new("UICorner", swatch).CornerRadius = UDim.new(1, 0)

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Size = UDim2.new(1, -345, 0, 26)
			nameLbl.Position = UDim2.fromOffset(66, 8)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = Enum.Font.FredokaOne
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.Text = if item.favorite then `★ {item.displayName}` else item.displayName
			nameLbl.TextColor3 = rarityColor
			nameLbl.TextScaled = true
			nameLbl.ZIndex = 23
			nameLbl.Parent = row

			local subLbl = Instance.new("TextLabel")
			subLbl.Size = UDim2.new(1, -345, 0, 22)
			subLbl.Position = UDim2.fromOffset(66, 38)
			subLbl.BackgroundTransparency = 1
			subLbl.Font = Enum.Font.GothamBold
			subLbl.TextXAlignment = Enum.TextXAlignment.Left
			subLbl.Text =
				`{rarity.name} • {item.sizeLabel} ({item.weightGrams}g) • {item.value} Coins`
			subLbl.TextColor3 = Color3.fromRGB(230, 228, 250)
			subLbl.TextSize = 13
			subLbl.ZIndex = 23
			subLbl.Parent = row

			local function miniBtn(
				text: string,
				xOffset: number,
				width: number,
				col: Color3,
				cb: () -> ()
			)
				local b = Instance.new("TextButton")
				b.Size = UDim2.fromOffset(width, 36)
				b.Position = UDim2.new(1, xOffset, 0.5, -18)
				b.BackgroundColor3 = col
				b.Font = Enum.Font.FredokaOne
				b.Text = text
				b.TextColor3 = Color3.fromRGB(255, 255, 255)
				b.TextSize = 14
				b.ZIndex = 24
				b.Parent = row
				Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
				b.Activated:Connect(function()
					cb()
				end)
			end

			miniBtn("SELL", -268, 62, Color3.fromRGB(70, 200, 120), function()
				actions.onSellGummy(item.id)
			end)
			miniBtn("EAT", -200, 56, Color3.fromRGB(255, 118, 84), function()
				actions.onEatGummy(item.id)
			end)
			miniBtn("SHOW", -138, 66, Color3.fromRGB(142, 92, 255), function()
				actions.onSetShowcase(item.id)
			end)
			miniBtn(
				if item.favorite then "★" else "☆",
				-66,
				54,
				Color3.fromRGB(245, 186, 46),
				function()
					actions.onToggleFavorite(item.id)
				end
			)
		end
	end

	local function renderOrders(snap: Snapshot)
		modalTitle.Text = `CUSTOMER ORDERS (Streak: x{snap.orderStreak})`
		modalStroke.Color = Color3.fromRGB(84, 228, 146)

		for idx, order in snap.orders do
			-- Find best matching gummy in jar (prefer non-favorite, highest value)
			local matchItem: GummyCrafting.GummyItem? = nil
			for _, item in snap.inventory do
				if not item.favorite and OrderSystem.matchesOrder(order, item) then
					if not matchItem or item.value > matchItem.value then
						matchItem = item
					end
				end
			end

			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 96)
			card.BackgroundColor3 = Color3.fromRGB(40, 28, 72)
			card.LayoutOrder = idx
			card.ZIndex = 22
			card.Parent = modalBody
			Instance.new("UICorner", card).CornerRadius = UDim.new(0, 16)
			local st = Instance.new("UIStroke")
			st.Color = rgbToColor3(order.customerColor)
			st.Thickness = 2.5
			st.Parent = card

			local custLbl = Instance.new("TextLabel")
			custLbl.Size = UDim2.new(1, -200, 0, 28)
			custLbl.Position = UDim2.fromOffset(16, 10)
			custLbl.BackgroundTransparency = 1
			custLbl.Font = Enum.Font.FredokaOne
			custLbl.TextXAlignment = Enum.TextXAlignment.Left
			custLbl.Text =
				`{order.customerName}  •  {order.bonusMultiplier}x Coins + {order.starReward} Stars`
			custLbl.TextColor3 = rgbToColor3(order.customerColor)
			custLbl.TextSize = 18
			custLbl.ZIndex = 23
			custLbl.Parent = card

			local reqLbl = Instance.new("TextLabel")
			reqLbl.Size = UDim2.new(1, -200, 0, 44)
			reqLbl.Position = UDim2.fromOffset(16, 42)
			reqLbl.BackgroundTransparency = 1
			reqLbl.Font = Enum.Font.GothamBold
			reqLbl.TextXAlignment = Enum.TextXAlignment.Left
			reqLbl.TextWrapped = true
			reqLbl.Text = `"{order.promptText}"`
			reqLbl.TextColor3 = Color3.fromRGB(245, 240, 255)
			reqLbl.TextSize = 15
			reqLbl.ZIndex = 23
			reqLbl.Parent = card

			local serveBtn = Instance.new("TextButton")
			serveBtn.Size = UDim2.fromOffset(168, 56)
			serveBtn.Position = UDim2.new(1, -182, 0.5, -28)
			serveBtn.Font = Enum.Font.FredokaOne
			serveBtn.TextSize = 18
			serveBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
			serveBtn.ZIndex = 24
			serveBtn.Parent = card
			Instance.new("UICorner", serveBtn).CornerRadius = UDim.new(0, 14)

			if matchItem then
				local chosen = matchItem
				local payoutCoins, payoutStars =
					OrderSystem.calculatePayout(order, chosen, snap.orderStreak + 1)
				serveBtn.BackgroundColor3 = Color3.fromRGB(68, 212, 128)
				serveBtn.Text = `SERVE!\n+{payoutCoins}c +{payoutStars}★`
				serveBtn.Activated:Connect(function()
					actions.onFulfillOrder(order.id, chosen.id)
				end)
			else
				serveBtn.BackgroundColor3 = Color3.fromRGB(76, 62, 108)
				serveBtn.Text = "NEED MATCH"
			end
		end
	end

	local renderCurrent: () -> ()

	local function renderUpgrades(snap: Snapshot)
		modalTitle.Text = "UPGRADES, UNLOCKS & REBIRTH"
		modalStroke.Color = Color3.fromRGB(168, 108, 255)

		-- Category tabs
		local tabBar = Instance.new("Frame")
		tabBar.Size = UDim2.new(1, -8, 0, 40)
		tabBar.BackgroundTransparency = 1
		tabBar.LayoutOrder = 1
		tabBar.ZIndex = 22
		tabBar.Parent = modalBody
		local tabLayout = Instance.new("UIListLayout")
		tabLayout.FillDirection = Enum.FillDirection.Horizontal
		tabLayout.Padding = UDim.new(0, 8)
		tabLayout.Parent = tabBar

		local tabs = { "Equipment", "Flavors", "Molds", "Coatings", "Rebirth" }
		for _, tabName in tabs do
			local tb = Instance.new("TextButton")
			tb.Size = UDim2.fromOffset(118, 36)
			tb.BackgroundColor3 = if currentShopTab == tabName
				then Color3.fromRGB(162, 96, 255)
				else Color3.fromRGB(48, 34, 82)
			tb.Font = Enum.Font.FredokaOne
			tb.Text = tabName
			tb.TextColor3 = Color3.fromRGB(255, 255, 255)
			tb.TextSize = 16
			tb.ZIndex = 23
			tb.Parent = tabBar
			Instance.new("UICorner", tb).CornerRadius = UDim.new(0, 10)
			tb.Activated:Connect(function()
				currentShopTab = tabName
				renderCurrent()
			end)
		end

		local function addShopRow(
			orderIdx: number,
			title: string,
			desc: string,
			btnText: string,
			canAfford: boolean,
			owned: boolean,
			accent: Color3,
			onClick: () -> ()
		)
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 72)
			row.BackgroundColor3 = Color3.fromRGB(40, 28, 72)
			row.LayoutOrder = orderIdx
			row.ZIndex = 22
			row.Parent = modalBody
			Instance.new("UICorner", row).CornerRadius = UDim.new(0, 14)
			local st = Instance.new("UIStroke")
			st.Color = accent
			st.Thickness = 2
			st.Parent = row

			local tLbl = Instance.new("TextLabel")
			tLbl.Size = UDim2.new(1, -185, 0, 28)
			tLbl.Position = UDim2.fromOffset(14, 8)
			tLbl.BackgroundTransparency = 1
			tLbl.Font = Enum.Font.FredokaOne
			tLbl.TextXAlignment = Enum.TextXAlignment.Left
			tLbl.Text = title
			tLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
			tLbl.TextSize = 19
			tLbl.ZIndex = 23
			tLbl.Parent = row

			local dLbl = Instance.new("TextLabel")
			dLbl.Size = UDim2.new(1, -185, 0, 28)
			dLbl.Position = UDim2.fromOffset(14, 38)
			dLbl.BackgroundTransparency = 1
			dLbl.Font = Enum.Font.GothamBold
			dLbl.TextXAlignment = Enum.TextXAlignment.Left
			dLbl.Text = desc
			dLbl.TextColor3 = Color3.fromRGB(210, 206, 238)
			dLbl.TextSize = 13
			dLbl.ZIndex = 23
			dLbl.Parent = row

			local btn = Instance.new("TextButton")
			btn.Size = UDim2.fromOffset(156, 46)
			btn.Position = UDim2.new(1, -168, 0.5, -23)
			btn.BackgroundColor3 = if owned
				then Color3.fromRGB(72, 168, 120)
				elseif canAfford then Color3.fromRGB(255, 184, 46)
				else Color3.fromRGB(82, 68, 114)
			btn.Font = Enum.Font.FredokaOne
			btn.Text = btnText
			btn.TextColor3 = Color3.fromRGB(255, 255, 255)
			btn.TextSize = 17
			btn.ZIndex = 24
			btn.Parent = row
			Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 12)
			btn.Activated:Connect(function()
				if not owned and canAfford then
					onClick()
				end
			end)
		end

		if currentShopTab == "Equipment" then
			for i, upg in GummyCatalog.UPGRADES do
				local lvl = snap.upgrades[upg.id] or 0
				local cost = GummyCatalog.getUpgradeCost(upg.id, lvl)
				local maxed = cost == nil
				addShopRow(
					i + 1,
					`{upg.name} (Lv {lvl}/{upg.maxLevel})`,
					upg.description,
					if maxed then "MAXED!" else `{formatNumber(cost :: number)} Coins`,
					not maxed and snap.coins >= (cost :: number),
					maxed,
					Color3.fromRGB(165, 112, 255),
					function()
						actions.onBuyUpgrade(upg.id)
					end
				)
			end
		elseif currentShopTab == "Flavors" then
			for i, f in GummyCatalog.FLAVORS do
				local owned = snap.unlockedFlavors[f.id] == true
				addShopRow(
					i + 1,
					`{f.name} (Base {f.baseValue}c)`,
					`{f.description}  •  Eat Buff: {f.buffLabel}`,
					if owned then "UNLOCKED" else `{formatNumber(f.unlockCost)} Coins`,
					snap.coins >= f.unlockCost,
					owned,
					rgbToColor3(f.color),
					function()
						actions.onBuyUnlock("Flavor", f.id)
					end
				)
			end
		elseif currentShopTab == "Molds" then
			for i, m in GummyCatalog.MOLDS do
				local owned = snap.unlockedMolds[m.id] == true
				addShopRow(
					i + 1,
					`{m.name} ({m.valueMultiplier}x Value)`,
					m.description,
					if owned then "UNLOCKED" else `{formatNumber(m.unlockCost)} Coins`,
					snap.coins >= m.unlockCost,
					owned,
					Color3.fromRGB(78, 198, 255),
					function()
						actions.onBuyUnlock("Mold", m.id)
					end
				)
			end
		elseif currentShopTab == "Coatings" then
			for i, c in GummyCatalog.COATINGS do
				local owned = snap.unlockedCoatings[c.id] == true
				addShopRow(
					i + 1,
					`{c.name} ({c.valueMultiplier}x Value)`,
					`{c.description} (+{math.floor(c.luckBonus * 100)}% Luck)`,
					if owned then "UNLOCKED" else `{formatNumber(c.unlockCost)} Coins`,
					snap.coins >= c.unlockCost,
					owned,
					rgbToColor3(c.particleColor),
					function()
						actions.onBuyUnlock("Coating", c.id)
					end
				)
			end
		else
			local cost = GummyCatalog.getRebirthCost(snap.rebirths)
			addShopRow(
				2,
				`MASTER CONFECTIONER REBIRTH #{snap.rebirths + 1}`,
				`Permanent +50% Gummy Value forever & +25 Sugar Stars! Keeps Codex & Showcase!`,
				`{formatNumber(cost)} Coins`,
				snap.coins >= cost,
				false,
				Color3.fromRGB(255, 206, 62),
				actions.onPerformRebirth
			)
		end
	end

	local function renderCodex(snap: Snapshot)
		local found = 0
		for _, r in GummyCatalog.SECRET_RECIPES do
			if snap.discoveredRecipes[r.id] then
				found += 1
			end
		end
		modalTitle.Text =
			`SECRET RECIPE CODEX ({found}/{#GummyCatalog.SECRET_RECIPES}  •  +{found * 5}% Value!)`
		modalStroke.Color = Color3.fromRGB(255, 196, 62)

		for idx, recipe in GummyCatalog.SECRET_RECIPES do
			local discovered = snap.discoveredRecipes[recipe.id] == true
			local flavor = GummyCatalog.getFlavor(recipe.flavorId) or GummyCatalog.FLAVORS[1]
			local mold = GummyCatalog.getMold(recipe.moldId) or GummyCatalog.MOLDS[1]
			local coating = GummyCatalog.getCoating(recipe.coatingId) or GummyCatalog.COATINGS[1]

			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 66)
			row.BackgroundColor3 = if discovered
				then Color3.fromRGB(48, 32, 84)
				else Color3.fromRGB(30, 22, 52)
			row.LayoutOrder = idx
			row.ZIndex = 22
			row.Parent = modalBody
			Instance.new("UICorner", row).CornerRadius = UDim.new(0, 14)

			local st = Instance.new("UIStroke")
			st.Color = if discovered then rgbToColor3(flavor.color) else Color3.fromRGB(84, 72, 118)
			st.Thickness = 2
			st.Parent = row

			local title = Instance.new("TextLabel")
			title.Size = UDim2.new(1, -24, 0, 26)
			title.Position = UDim2.fromOffset(14, 8)
			title.BackgroundTransparency = 1
			title.Font = Enum.Font.FredokaOne
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.Text = if discovered
				then `{recipe.name} ({recipe.bonusMultiplier}x Bonus)`
				else `??? Undiscovered Secret Recipe #{idx}`
			title.TextColor3 = if discovered
				then Color3.fromRGB(255, 224, 96)
				else Color3.fromRGB(165, 155, 195)
			title.TextSize = 18
			title.ZIndex = 23
			title.Parent = row

			local detail = Instance.new("TextLabel")
			detail.Size = UDim2.new(1, -24, 0, 24)
			detail.Position = UDim2.fromOffset(14, 36)
			detail.BackgroundTransparency = 1
			detail.Font = Enum.Font.GothamBold
			detail.TextXAlignment = Enum.TextXAlignment.Left
			detail.Text = if discovered
				then `{flavor.name} + {mold.name} + {coating.name}  —  "{recipe.tagline}"`
				else `Hint: Try {flavor.name} + {mold.name} + ???`
			detail.TextColor3 = Color3.fromRGB(220, 218, 242)
			detail.TextSize = 13
			detail.ZIndex = 23
			detail.Parent = row
		end
	end

	renderCurrent = function()
		local snap = currentSnapshot
		if not currentStation or not snap then
			return
		end
		clearBody()
		if currentStation == "Craft" then
			renderCraft(snap)
		elseif currentStation == "Jar" then
			renderJar(snap)
		elseif currentStation == "Orders" then
			renderOrders(snap)
		elseif currentStation == "Upgrades" then
			renderUpgrades(snap)
		elseif currentStation == "Codex" then
			renderCodex(snap)
		end
	end

	local function openStation(stationId: Remotes.StationId)
		currentStation = stationId
		modal.Visible = true
		renderCurrent()
	end

	local function closeModal()
		modal.Visible = false
		currentStation = nil
	end

	modalClose.Activated:Connect(function()
		closeModal()
	end)
	btnCraft.Activated:Connect(function()
		openStation("Craft")
	end)
	btnJar.Activated:Connect(function()
		openStation("Jar")
	end)
	btnOrders.Activated:Connect(function()
		openStation("Orders")
	end)
	btnUpgrades.Activated:Connect(function()
		openStation("Upgrades")
	end)
	btnCodex.Activated:Connect(function()
		openStation("Codex")
	end)

	local function updateSnapshot(snap: Snapshot)
		currentSnapshot = snap
		coinsLabel.Text = `Coins: {formatNumber(snap.coins)}`
		starsLabel.Text = `Stars: {formatNumber(snap.sugarStars)}`
		jarLabel.Text = `Jar: {#snap.inventory}/{snap.jarCapacity}`

		-- Count ready orders to badge the Orders button
		local readyOrders = 0
		for _, order in snap.orders do
			for _, item in snap.inventory do
				if not item.favorite and OrderSystem.matchesOrder(order, item) then
					readyOrders += 1
					break
				end
			end
		end
		btnOrders.Text = if readyOrders > 0 then `ORDERS ({readyOrders}!)` else "ORDERS"

		if snap.sugarRushRemaining > 0 then
			rushFill.Size = UDim2.fromScale(1, 1)
			rushLabel.Text = `FEVER 2X! ({math.ceil(snap.sugarRushRemaining)}s)`
			feverBanner.Visible = true
		else
			local pct = math.clamp(snap.sugarRushCharge / GummyCatalog.SUGAR_RUSH_MAX, 0, 1)
			TweenService:Create(rushFill, TweenInfo.new(0.25, Enum.EasingStyle.Quad), {
				Size = UDim2.fromScale(pct, 1),
			}):Play()
			rushLabel.Text = `SUGAR RUSH: {math.floor(pct * 100)}%`
			feverBanner.Visible = false
		end

		if snap.activeBuffLabel and snap.activeBuffRemaining > 0 then
			buffPill.Visible = not feverBanner.Visible
			buffLabel.Text = `BUFF: {snap.activeBuffLabel} ({math.ceil(snap.activeBuffRemaining)}s)`
		else
			buffPill.Visible = false
		end

		if modal.Visible then
			renderCurrent()
		end
	end

	local function showToast(text: string, style: string?)
		local toast = Instance.new("TextLabel")
		toast.Size = UDim2.new(1, 0, 0, 36)
		toast.BackgroundColor3 = if style == "gold"
			then Color3.fromRGB(245, 178, 36)
			elseif style == "error" then Color3.fromRGB(224, 68, 96)
			elseif style == "green" then Color3.fromRGB(56, 198, 124)
			else Color3.fromRGB(132, 78, 245)
		toast.Font = Enum.Font.FredokaOne
		toast.Text = text
		toast.TextColor3 = Color3.fromRGB(255, 255, 255)
		toast.TextSize = 18
		toast.ZIndex = 51
		toast.Parent = toastContainer
		Instance.new("UICorner", toast).CornerRadius = UDim.new(0, 12)

		task.delay(2.8, function()
			if toast.Parent then
				local tween = TweenService:Create(toast, TweenInfo.new(0.35), {
					BackgroundTransparency = 1,
					TextTransparency = 1,
				})
				tween:Play()
				tween.Completed:Wait()
				toast:Destroy()
			end
		end)
	end

	local function setFeverBanner(active: boolean, _duration: number?)
		feverBanner.Visible = active
		if active then
			showToast("SUGAR RUSH FEVER! 2X COINS & GOLDEN GUMMIES RAINING!", "gold")
		else
			showToast("Sugar Rush Fever cooled down — keep crafting to recharge!", "info")
		end
	end

	return {
		screenGui = screenGui,
		updateSnapshot = updateSnapshot,
		openStation = openStation,
		closeModal = closeModal,
		showToast = showToast,
		setFeverBanner = setFeverBanner,
	}
end

return GummyHUD
