--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GummyCatalog = require(ReplicatedStorage.Shared.GummyCatalog)
local GummyCrafting = require(ReplicatedStorage.Shared.GummyCrafting)
local PlayerState = require(ReplicatedStorage.Shared.PlayerState)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DataPersistence = require(script.DataPersistence)
local FactoryBuilder = require(script.FactoryBuilder)
local GummyVisuals = require(script.GummyVisuals)

-- Build the 3D Gummy Factory world!
local factory = FactoryBuilder.build()

-- Create Remotes folder & RemoteFunctions/RemoteEvents
local remotesFolder = Instance.new("Folder")
remotesFolder.Name = Remotes.FOLDER_NAME
remotesFolder.Parent = ReplicatedStorage

local function createRemoteFunction(name: string): RemoteFunction
	local rf = Instance.new("RemoteFunction")
	rf.Name = name
	rf.Parent = remotesFolder
	return rf
end

local function createRemoteEvent(name: string): RemoteEvent
	local re = Instance.new("RemoteEvent")
	re.Name = name
	re.Parent = remotesFolder
	return re
end

local rfGetSnapshot = createRemoteFunction(Remotes.FUNCTIONS.GetSnapshot)
local rfCraftBatch = createRemoteFunction(Remotes.FUNCTIONS.CraftBatch)
local rfSellGummy = createRemoteFunction(Remotes.FUNCTIONS.SellGummy)
local rfSellAll = createRemoteFunction(Remotes.FUNCTIONS.SellAll)
local rfToggleFavorite = createRemoteFunction(Remotes.FUNCTIONS.ToggleFavorite)
local rfEatGummy = createRemoteFunction(Remotes.FUNCTIONS.EatGummy)
local rfFulfillOrder = createRemoteFunction(Remotes.FUNCTIONS.FulfillOrder)
local rfBuyUnlock = createRemoteFunction(Remotes.FUNCTIONS.BuyUnlock)
local rfBuyUpgrade = createRemoteFunction(Remotes.FUNCTIONS.BuyUpgrade)
local rfSelectLoadout = createRemoteFunction(Remotes.FUNCTIONS.SelectLoadout)
local rfPerformRebirth = createRemoteFunction(Remotes.FUNCTIONS.PerformRebirth)
local rfSetShowcase = createRemoteFunction(Remotes.FUNCTIONS.SetShowcase)

local reStateUpdated = createRemoteEvent(Remotes.EVENTS.StateUpdated)
local reGummyPopped = createRemoteEvent(Remotes.EVENTS.GummyPopped)
local reFeverStarted = createRemoteEvent(Remotes.EVENTS.FeverStarted)
local reFeverEnded = createRemoteEvent(Remotes.EVENTS.FeverEnded)
local reToastMessage = createRemoteEvent(Remotes.EVENTS.ToastMessage)
local reOpenStation = createRemoteEvent(Remotes.EVENTS.OpenStation)

local playerStates: { [Player]: PlayerState.PlayerData } = {}
local lastCraftTime: { [Player]: number } = {}
local feverActiveByPlayer: { [Player]: boolean } = {}
local autoBotTimers: { [Player]: number } = {}
local feverDropTimers: { [Player]: number } = {}
local activeConveyorModels: { Model } = {}
local MAX_CONVEYOR_GUMMIES = 24
local currentShowcaseModel: Model? = nil

local function nowSec(): number
	return os.clock()
end

local function rgbToColor3(rgb: GummyCatalog.RGB): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function makeSnapshot(data: PlayerState.PlayerData): { [string]: any }
	local t = nowSec()
	local rushRemaining = math.max(0, data.sugarRushEndsAt - t)
	local buffRemaining = 0
	local activeBuffLabel: string? = nil
	local activeBuffType: string? = nil
	if data.activeBuff and t < data.activeBuff.expiresAt then
		buffRemaining = data.activeBuff.expiresAt - t
		activeBuffLabel = data.activeBuff.label
		activeBuffType = data.activeBuff.buffType
	end

	return {
		coins = data.coins,
		sugarStars = data.sugarStars,
		totalCrafted = data.totalCrafted,
		totalEarned = data.totalEarned,
		rebirths = data.rebirths,
		orderStreak = data.orderStreak,
		sugarRushCharge = data.sugarRushCharge,
		sugarRushRemaining = rushRemaining,
		jarCapacity = PlayerState.getJarCapacity(data),
		batchSize = PlayerState.getBatchSize(data),
		selectedFlavorId = data.selectedFlavorId,
		selectedMoldId = data.selectedMoldId,
		selectedCoatingId = data.selectedCoatingId,
		unlockedFlavors = data.unlockedFlavors,
		unlockedMolds = data.unlockedMolds,
		unlockedCoatings = data.unlockedCoatings,
		upgrades = data.upgrades,
		discoveredRecipes = data.discoveredRecipes,
		inventory = data.inventory,
		orders = data.orders,
		showcaseGummy = data.showcaseGummy,
		activeBuffLabel = activeBuffLabel,
		activeBuffType = activeBuffType,
		activeBuffRemaining = buffRemaining,
	}
end

local function syncLeaderstats(player: Player, data: PlayerState.PlayerData)
	local ls = player:FindFirstChild("leaderstats")
	if not ls then
		return
	end
	local coinsVal = ls:FindFirstChild("Coins")
	if coinsVal and coinsVal:IsA("IntValue") then
		coinsVal.Value = data.coins
	end
	local starsVal = ls:FindFirstChild("Stars")
	if starsVal and starsVal:IsA("IntValue") then
		starsVal.Value = data.sugarStars
	end
	local rebirthsVal = ls:FindFirstChild("Rebirths")
	if rebirthsVal and rebirthsVal:IsA("IntValue") then
		rebirthsVal.Value = data.rebirths
	end
end

local function updateVatColor(flavorId: string)
	local flavor = GummyCatalog.getFlavor(flavorId)
	if not flavor then
		return
	end
	local col = rgbToColor3(flavor.color)
	factory.syrupLiquid.Color = col
	factory.syrupBubbles.Color = ColorSequence.new(col, Color3.fromRGB(255, 255, 255))
end

local function updateWorldShowcase(item: GummyCrafting.GummyItem?)
	if currentShowcaseModel then
		currentShowcaseModel:Destroy()
		currentShowcaseModel = nil
	end
	if not item then
		factory.showcaseLabel.Text = "Craft your first gummy to display!"
		return
	end

	local model = GummyVisuals.buildGummyModel(item, factory.showcaseAnchor, 1.55, true)
	model.Parent = factory.showcaseContainer
	currentShowcaseModel = model
	factory.showcaseLabel.Text = `{item.displayName} ({item.value} Coins)`
end

local function updateCustomerBoards(data: PlayerState.PlayerData)
	for i, lbl in factory.customerOrderLabels do
		local order = data.orders[i]
		if order then
			lbl.Text = `{order.customerName}: {order.promptText}`
		else
			lbl.Text = "Waiting for orders!"
		end
	end
end

local function spawnConveyorGummy(item: GummyCrafting.GummyItem, offsetIndex: number)
	while #activeConveyorModels >= MAX_CONVEYOR_GUMMIES do
		local oldest = table.remove(activeConveyorModels, 1)
		if oldest and oldest.Parent then
			oldest:Destroy()
		end
	end

	local jitter = Vector3.new(
		(offsetIndex - 1) * 0.65,
		0.5 + (offsetIndex % 3) * 0.45,
		(math.random() - 0.5) * 1.8
	)
	local spawnCF = factory.chuteExitCFrame
		* CFrame.new(jitter)
		* CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local model = GummyVisuals.buildGummyModel(item, spawnCF, 0.72, false)
	model.Parent = factory.root

	if model.PrimaryPart then
		-- Joyful pop out of the mold chute onto the belt!
		model.PrimaryPart.AssemblyLinearVelocity =
			Vector3.new(5 + math.random() * 3, 6 + math.random() * 3, (math.random() - 0.5) * 2)
		model.PrimaryPart.AssemblyAngularVelocity =
			Vector3.new(math.random(-4, 4), math.random(-4, 4), math.random(-4, 4))
	end

	table.insert(activeConveyorModels, model)
	Debris:AddItem(model, 9.5)
end

local function spawnGoldenFeverDrop(targetPlayer: Player)
	local state = playerStates[targetPlayer]
	if not state then
		return
	end

	local drop = Instance.new("Part")
	drop.Name = "FeverGoldenGummy"
	drop.Shape = Enum.PartType.Ball
	drop.Size = Vector3.new(2.2, 2.2, 2.2)
	drop.Color = Color3.fromRGB(255, 214, 54)
	drop.Material = Enum.Material.Neon
	drop.CFrame = CFrame.new((math.random() - 0.5) * 34, 22, (math.random() - 0.5) * 24 + 6)
	drop.CustomPhysicalProperties = PhysicalProperties.new(0.4, 0.2, 0.9, 1, 1)
	drop.Parent = factory.root

	local sparkles = Instance.new("Sparkles")
	sparkles.SparkleColor = Color3.fromRGB(255, 240, 120)
	sparkles.Parent = drop

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 218, 70)
	light.Range = 12
	light.Brightness = 2
	light.Parent = drop

	local claimed = false
	drop.Touched:Connect(function(hit: BasePart)
		if claimed then
			return
		end
		local character = hit.Parent
		if not character or not character:IsA("Model") then
			return
		end
		local player = Players:GetPlayerFromCharacter(character)
		if not player then
			return
		end
		local pData = playerStates[player]
		if not pData then
			return
		end

		claimed = true
		local bonus =
			math.floor((35 + (pData.upgrades.TurboChiller or 0) * 25) * (1 + pData.rebirths * 0.75))
		pData.coins += bonus
		pData.totalEarned += bonus
		syncLeaderstats(player, pData)
		reStateUpdated:FireClient(player, makeSnapshot(pData))
		reToastMessage:FireClient(player, `GOLDEN GUMMY CAUGHT! +{bonus} Coins!`, "gold")
		drop:Destroy()
	end)

	Debris:AddItem(drop, 12)
end

local function applyCharacterBuffVisuals(player: Player, data: PlayerState.PlayerData)
	local character = player.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not humanoid then
		return
	end

	local t = nowSec()
	local hasSpeed = PlayerState.hasBuff(data, "Speed", t)
	local hasJump = PlayerState.hasBuff(data, "Jump", t)
	local hasRainbow = PlayerState.hasBuff(data, "Rainbow", t)
	local hasAny = data.activeBuff ~= nil and t < data.activeBuff.expiresAt

	humanoid.WalkSpeed = if hasSpeed then 26 else 16
	humanoid.UseJumpPower = true
	humanoid.JumpPower = if hasJump then 72 else 50

	if rootPart and rootPart:IsA("BasePart") then
		local existingSparkle = rootPart:FindFirstChild("SugarBuffSparkles")
		if hasAny then
			if not existingSparkle then
				local sp = Instance.new("Sparkles")
				sp.Name = "SugarBuffSparkles"
				sp.SparkleColor = if hasRainbow
					then Color3.fromRGB(255, 95, 225)
					elseif hasSpeed then Color3.fromRGB(255, 110, 150)
					elseif hasJump then Color3.fromRGB(70, 210, 255)
					else Color3.fromRGB(255, 215, 70)
				sp.Parent = rootPart
			end
		elseif existingSparkle then
			existingSparkle:Destroy()
		end
	end
end

local function pushState(player: Player)
	local data = playerStates[player]
	if not data then
		return
	end
	syncLeaderstats(player, data)
	applyCharacterBuffVisuals(player, data)
	updateCustomerBoards(data)
	updateVatColor(data.selectedFlavorId)

	local botLevel = data.upgrades.AutoChef or 0
	factory.autoBotLight.Brightness = if botLevel > 0 then 2.2 else 0

	reStateUpdated:FireClient(player, makeSnapshot(data))
end

-- Sanitize grades sent from client minigame
local function parseGrades(rawGrades: any): { GummyCrafting.TimingGrade }
	local grades: { GummyCrafting.TimingGrade } = {}
	if type(rawGrades) ~= "table" then
		return { "Good", "Good", "Good" }
	end
	for i = 1, 3 do
		local g = rawGrades[i]
		if g == "Perfect" or g == "Great" or g == "Good" or g == "Miss" then
			table.insert(grades, g :: GummyCrafting.TimingGrade)
		else
			table.insert(grades, "Good" :: GummyCrafting.TimingGrade)
		end
	end
	return grades
end

-- Wire ProximityPrompts to open matching client stations
local function wirePrompt(prompt: ProximityPrompt, stationId: Remotes.StationId)
	prompt.Triggered:Connect(function(player: Player)
		reOpenStation:FireClient(player, stationId)
	end)
end

wirePrompt(factory.prompts.Craft, "Craft")
wirePrompt(factory.prompts.Orders, "Orders")
wirePrompt(factory.prompts.Upgrades, "Upgrades")
wirePrompt(factory.prompts.Jar, "Jar")
wirePrompt(factory.prompts.Codex, "Codex")

-- RemoteFunction handlers (strictly server-authoritative)
rfGetSnapshot.OnServerInvoke = function(player: Player): any
	local data = playerStates[player]
	if not data then
		return nil
	end
	return makeSnapshot(data)
end

rfSelectLoadout.OnServerInvoke = function(
	player: Player,
	flavorId: any,
	moldId: any,
	coatingId: any
): any
	local data = playerStates[player]
	if not data then
		return { ok = false, reason = "Profile loading" }
	end
	if type(flavorId) ~= "string" or type(moldId) ~= "string" or type(coatingId) ~= "string" then
		return { ok = false, reason = "Invalid selection" }
	end
	local res = PlayerState.selectLoadout(data, flavorId, moldId, coatingId)
	if res.ok then
		pushState(player)
	end
	return res
end

rfCraftBatch.OnServerInvoke = function(player: Player, rawGrades: any): any
	local data = playerStates[player]
	if not data then
		return { ok = false, reason = "Profile loading" }
	end

	local t = nowSec()
	local prev = lastCraftTime[player] or 0
	if t - prev < 0.75 then
		return { ok = false, reason = "Hold on! Let the mold chill for a moment!" }
	end
	lastCraftTime[player] = t

	local grades = parseGrades(rawGrades)
	local res = PlayerState.craftBatch(data, grades, t)
	if not res.ok then
		return res
	end

	for idx, item in res.crafted do
		spawnConveyorGummy(item, idx)
	end
	if data.showcaseGummy then
		updateWorldShowcase(data.showcaseGummy)
	end

	if res.triggeredFever then
		feverActiveByPlayer[player] = true
		factory.feverConfetti.Enabled = true
		factory.conveyorBelt.AssemblyLinearVelocity = Vector3.new(17, 0, 0)
		reFeverStarted:FireClient(player, GummyCatalog.SUGAR_RUSH_DURATION)
	end

	reGummyPopped:FireClient(player, res.crafted, res.newRecipes)
	pushState(player)
	return res
end

rfSellGummy.OnServerInvoke = function(player: Player, gummyId: any): any
	local data = playerStates[player]
	if not data or type(gummyId) ~= "number" then
		return { ok = false, reason = "Invalid request" }
	end
	local res = PlayerState.sellGummy(data, gummyId)
	if res.ok then
		pushState(player)
	end
	return res
end

rfSellAll.OnServerInvoke = function(player: Player): any
	local data = playerStates[player]
	if not data then
		return { ok = false, reason = "Profile loading" }
	end
	local res = PlayerState.sellAll(data)
	if res.ok then
		pushState(player)
	end
	return res
end

rfToggleFavorite.OnServerInvoke = function(player: Player, gummyId: any): any
	local data = playerStates[player]
	if not data or type(gummyId) ~= "number" then
		return { ok = false, reason = "Invalid request" }
	end
	local res = PlayerState.toggleFavorite(data, gummyId)
	if res.ok then
		pushState(player)
	end
	return res
end

rfSetShowcase.OnServerInvoke = function(player: Player, gummyId: any): any
	local data = playerStates[player]
	if not data or type(gummyId) ~= "number" then
		return { ok = false, reason = "Invalid request" }
	end
	local res = PlayerState.setShowcase(data, gummyId)
	if res.ok then
		updateWorldShowcase(data.showcaseGummy)
		pushState(player)
	end
	return res
end

rfEatGummy.OnServerInvoke = function(player: Player, gummyId: any): any
	local data = playerStates[player]
	if not data or type(gummyId) ~= "number" then
		return { ok = false, reason = "Invalid request" }
	end
	local t = nowSec()
	local wasFever = PlayerState.isSugarRushActive(data, t)
	local res = PlayerState.eatGummy(data, gummyId, t)
	if res.ok then
		if not wasFever and PlayerState.isSugarRushActive(data, t) then
			feverActiveByPlayer[player] = true
			factory.feverConfetti.Enabled = true
			factory.conveyorBelt.AssemblyLinearVelocity = Vector3.new(17, 0, 0)
			reFeverStarted:FireClient(player, GummyCatalog.SUGAR_RUSH_DURATION)
		end
		pushState(player)
	end
	return res
end

rfFulfillOrder.OnServerInvoke = function(player: Player, orderId: any, gummyId: any): any
	local data = playerStates[player]
	if not data or type(orderId) ~= "number" or type(gummyId) ~= "number" then
		return { ok = false, reason = "Invalid request" }
	end
	local t = nowSec()
	local wasFever = PlayerState.isSugarRushActive(data, t)
	local res = PlayerState.fulfillOrder(data, orderId, gummyId, t)
	if res.ok then
		if not wasFever and PlayerState.isSugarRushActive(data, t) then
			feverActiveByPlayer[player] = true
			factory.feverConfetti.Enabled = true
			factory.conveyorBelt.AssemblyLinearVelocity = Vector3.new(17, 0, 0)
			reFeverStarted:FireClient(player, GummyCatalog.SUGAR_RUSH_DURATION)
		end
		pushState(player)
	end
	return res
end

rfBuyUnlock.OnServerInvoke = function(player: Player, category: any, id: any): any
	local data = playerStates[player]
	if not data or type(category) ~= "string" or type(id) ~= "string" then
		return { ok = false, reason = "Invalid request" }
	end
	local res = PlayerState.buyUnlock(data, category, id)
	if res.ok then
		pushState(player)
	end
	return res
end

rfBuyUpgrade.OnServerInvoke = function(player: Player, upgradeId: any): any
	local data = playerStates[player]
	if not data or type(upgradeId) ~= "string" then
		return { ok = false, reason = "Invalid request" }
	end
	if not GummyCatalog.getUpgrade(upgradeId) then
		return { ok = false, reason = "Unknown upgrade" }
	end
	local res = PlayerState.buyUpgrade(data, upgradeId :: GummyCatalog.UpgradeId)
	if res.ok then
		pushState(player)
	end
	return res
end

rfPerformRebirth.OnServerInvoke = function(player: Player): any
	local data = playerStates[player]
	if not data then
		return { ok = false, reason = "Profile loading" }
	end
	local res = PlayerState.performRebirth(data)
	if res.ok then
		pushState(player)
		reToastMessage:FireClient(
			player,
			`REBIRTH #{data.rebirths}! Permanent +{data.rebirths * 50}% Gummy Value!`,
			"gold"
		)
	end
	return res
end

-- Player Lifecycle
local function onPlayerAdded(player: Player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local coinsVal = Instance.new("IntValue")
	coinsVal.Name = "Coins"
	coinsVal.Parent = ls

	local starsVal = Instance.new("IntValue")
	starsVal.Name = "Stars"
	starsVal.Parent = ls

	local rebirthsVal = Instance.new("IntValue")
	rebirthsVal.Name = "Rebirths"
	rebirthsVal.Parent = ls

	local data = DataPersistence.load(player)
	playerStates[player] = data
	feverActiveByPlayer[player] = false

	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		local pData = playerStates[player]
		if pData then
			applyCharacterBuffVisuals(player, pData)
		end
	end)

	if data.showcaseGummy then
		updateWorldShowcase(data.showcaseGummy)
	end
	pushState(player)
end

local function onPlayerRemoving(player: Player)
	local data = playerStates[player]
	if data then
		DataPersistence.save(player, data)
	end
	playerStates[player] = nil
	lastCraftTime[player] = nil
	feverActiveByPlayer[player] = nil
	autoBotTimers[player] = nil
	feverDropTimers[player] = nil
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, existing in Players:GetPlayers() do
	task.spawn(onPlayerAdded, existing)
end

game:BindToClose(function()
	for player, data in playerStates do
		DataPersistence.save(player, data)
	end
end)

-- Live Factory Animation Loop (whisk spin, showcase spin, auto-bot spin)
local animElapsed = 0
RunService.Heartbeat:Connect(function(dt: number)
	animElapsed += dt
	factory.whiskRotor.CFrame = CFrame.new(-16, 6.6, -7) * CFrame.Angles(0, animElapsed * 3.2, 0)
	factory.autoBotHead.CFrame = CFrame.new(2, 3.6 + math.sin(animElapsed * 2.5) * 0.25, -12)
		* CFrame.Angles(0, animElapsed * 1.4, 0)

	if currentShowcaseModel and currentShowcaseModel.PrimaryPart then
		local bobY = math.sin(animElapsed * 2.2) * 0.35
		currentShowcaseModel:PivotTo(
			factory.showcaseAnchor * CFrame.new(0, bobY, 0) * CFrame.Angles(0, animElapsed * 1.1, 0)
		)
	end
end)

-- Background Tick: Auto-Gummy Bot + Fever Drop Spawner + Buff Expiration
task.spawn(function()
	while true do
		task.wait(1)
		local t = nowSec()
		local anyFeverActive = false

		for player, data in playerStates do
			local feverNow = PlayerState.isSugarRushActive(data, t)
			if feverNow then
				anyFeverActive = true
				local fTimer = (feverDropTimers[player] or 0) + 1
				if fTimer >= 3 then
					fTimer = 0
					spawnGoldenFeverDrop(player)
				end
				feverDropTimers[player] = fTimer
			elseif feverActiveByPlayer[player] then
				feverActiveByPlayer[player] = false
				feverDropTimers[player] = 0
				reFeverEnded:FireClient(player)
				pushState(player)
			end

			-- Expire active buff cleanly
			if data.activeBuff and t >= data.activeBuff.expiresAt then
				data.activeBuff = nil
				pushState(player)
			end

			-- Auto-Gummy Bot passive crafting
			local botLevel = data.upgrades.AutoChef or 0
			if botLevel > 0 then
				local bTimer = (autoBotTimers[player] or 0) + 1
				local interval = math.max(3, 10 - botLevel)
				if bTimer >= interval then
					bTimer = 0
					local craftRes =
						PlayerState.craftBatch(data, { "Great", "Great", "Good" }, t, 1)
					if craftRes.ok and #craftRes.crafted > 0 then
						spawnConveyorGummy(craftRes.crafted[1], 1)
						if data.showcaseGummy then
							updateWorldShowcase(data.showcaseGummy)
						end
						pushState(player)
					end
				end
				autoBotTimers[player] = bTimer
			end
		end

		if not anyFeverActive and factory.feverConfetti.Enabled then
			factory.feverConfetti.Enabled = false
			factory.conveyorBelt.AssemblyLinearVelocity = Vector3.new(9, 0, 0)
		end
	end
end)
