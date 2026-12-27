--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GummyCatalog = require(ReplicatedStorage.Shared.GummyCatalog)
local GummyCrafting = require(ReplicatedStorage.Shared.GummyCrafting)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local GummyHUD = require(script.GummyHUD)
local GummyMinigame = require(script.GummyMinigame)

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

local remotesFolder = ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME)

local rfGetSnapshot = remotesFolder:WaitForChild(Remotes.FUNCTIONS.GetSnapshot) :: RemoteFunction
local rfCraftBatch = remotesFolder:WaitForChild(Remotes.FUNCTIONS.CraftBatch) :: RemoteFunction
local rfSellGummy = remotesFolder:WaitForChild(Remotes.FUNCTIONS.SellGummy) :: RemoteFunction
local rfSellAll = remotesFolder:WaitForChild(Remotes.FUNCTIONS.SellAll) :: RemoteFunction
local rfToggleFavorite =
	remotesFolder:WaitForChild(Remotes.FUNCTIONS.ToggleFavorite) :: RemoteFunction
local rfEatGummy = remotesFolder:WaitForChild(Remotes.FUNCTIONS.EatGummy) :: RemoteFunction
local rfFulfillOrder = remotesFolder:WaitForChild(Remotes.FUNCTIONS.FulfillOrder) :: RemoteFunction
local rfBuyUnlock = remotesFolder:WaitForChild(Remotes.FUNCTIONS.BuyUnlock) :: RemoteFunction
local rfBuyUpgrade = remotesFolder:WaitForChild(Remotes.FUNCTIONS.BuyUpgrade) :: RemoteFunction
local rfSelectLoadout =
	remotesFolder:WaitForChild(Remotes.FUNCTIONS.SelectLoadout) :: RemoteFunction
local rfPerformRebirth =
	remotesFolder:WaitForChild(Remotes.FUNCTIONS.PerformRebirth) :: RemoteFunction
local rfSetShowcase = remotesFolder:WaitForChild(Remotes.FUNCTIONS.SetShowcase) :: RemoteFunction

local reStateUpdated = remotesFolder:WaitForChild(Remotes.EVENTS.StateUpdated) :: RemoteEvent
local reGummyPopped = remotesFolder:WaitForChild(Remotes.EVENTS.GummyPopped) :: RemoteEvent
local reFeverStarted = remotesFolder:WaitForChild(Remotes.EVENTS.FeverStarted) :: RemoteEvent
local reFeverEnded = remotesFolder:WaitForChild(Remotes.EVENTS.FeverEnded) :: RemoteEvent
local reToastMessage = remotesFolder:WaitForChild(Remotes.EVENTS.ToastMessage) :: RemoteEvent
local reOpenStation = remotesFolder:WaitForChild(Remotes.EVENTS.OpenStation) :: RemoteEvent

local latestSnapshot: GummyHUD.Snapshot? = nil
local hud: GummyHUD.HUDController
local minigame: GummyMinigame.MinigameController

local function startCraftFlow()
	local snap = latestSnapshot
	if not snap then
		return
	end
	if #snap.inventory >= snap.jarCapacity then
		hud.showToast("Gummy Jar is full! Sell or eat gummies first!", "error")
		hud.openStation("Jar")
		return
	end

	local precision = snap.upgrades.PrecisionMixer or 0
	minigame.start(
		snap.selectedFlavorId,
		snap.selectedMoldId,
		snap.selectedCoatingId,
		precision,
		function(grades: { GummyCrafting.TimingGrade })
			local res = rfCraftBatch:InvokeServer(grades)
			if type(res) == "table" and not res.ok then
				hud.showToast(tostring(res.reason or "Could not craft batch"), "error")
			end
		end
	)
end

hud = GummyHUD.create(playerGui, {
	onStartCraft = startCraftFlow,
	onSelectLoadout = function(flavorId: string, moldId: string, coatingId: string)
		local res = rfSelectLoadout:InvokeServer(flavorId, moldId, coatingId)
		if type(res) == "table" and not res.ok then
			hud.showToast(tostring(res.reason or "Cannot select item"), "error")
		end
	end,
	onSellGummy = function(gummyId: number)
		local res = rfSellGummy:InvokeServer(gummyId)
		if type(res) == "table" then
			if res.ok then
				hud.showToast(`Sold gummy for +{res.coinsDelta} Coins!`, "green")
			else
				hud.showToast(tostring(res.reason or "Could not sell"), "error")
			end
		end
	end,
	onSellAll = function()
		local res = rfSellAll:InvokeServer()
		if type(res) == "table" then
			if res.ok then
				hud.showToast(`Sold {res.soldCount} gummies for +{res.coinsDelta} Coins!`, "green")
			else
				hud.showToast(tostring(res.reason or "Nothing to sell"), "error")
			end
		end
	end,
	onToggleFavorite = function(gummyId: number)
		rfToggleFavorite:InvokeServer(gummyId)
	end,
	onEatGummy = function(gummyId: number)
		local res = rfEatGummy:InvokeServer(gummyId)
		if type(res) == "table" then
			if res.ok and type(res.buff) == "table" then
				hud.showToast(`YUM! Activated {res.buff.label}!`, "gold")
			else
				hud.showToast(tostring(res.reason or "Could not eat gummy"), "error")
			end
		end
	end,
	onSetShowcase = function(gummyId: number)
		local res = rfSetShowcase:InvokeServer(gummyId)
		if type(res) == "table" and res.ok then
			hud.showToast("Updated your Prize Showcase Dome!", "gold")
		end
	end,
	onFulfillOrder = function(orderId: number, gummyId: number)
		local res = rfFulfillOrder:InvokeServer(orderId, gummyId)
		if type(res) == "table" then
			if res.ok then
				hud.showToast(
					`ORDER SERVED! +{res.coinsDelta} Coins & +{res.starsDelta} Stars!`,
					"gold"
				)
			else
				hud.showToast(tostring(res.reason or "Order failed"), "error")
			end
		end
	end,
	onBuyUnlock = function(category: string, id: string)
		local res = rfBuyUnlock:InvokeServer(category, id)
		if type(res) == "table" then
			if res.ok then
				hud.showToast(`Unlocked new {category}! Equipped in your Mixer!`, "green")
			else
				hud.showToast(tostring(res.reason or "Not enough Coins"), "error")
			end
		end
	end,
	onBuyUpgrade = function(upgradeId: string)
		local res = rfBuyUpgrade:InvokeServer(upgradeId)
		if type(res) == "table" then
			if res.ok then
				hud.showToast("Upgrade purchased!", "green")
			else
				hud.showToast(tostring(res.reason or "Upgrade failed"), "error")
			end
		end
	end,
	onPerformRebirth = function()
		local res = rfPerformRebirth:InvokeServer()
		if type(res) == "table" and not res.ok then
			hud.showToast(tostring(res.reason or "Not ready for Rebirth"), "error")
		end
	end,
})

minigame = GummyMinigame.create(hud.screenGui)

-- Listen for server pushes
reStateUpdated.OnClientEvent:Connect(function(snapshot: GummyHUD.Snapshot)
	latestSnapshot = snapshot
	hud.updateSnapshot(snapshot)
end)

reGummyPopped.OnClientEvent:Connect(
	function(crafted: { GummyCrafting.GummyItem }, newRecipes: { GummyCatalog.SecretRecipeDef })
		minigame.showResult(crafted, newRecipes, startCraftFlow)
	end
)

reFeverStarted.OnClientEvent:Connect(function(duration: number)
	hud.setFeverBanner(true, duration)
end)

reFeverEnded.OnClientEvent:Connect(function()
	hud.setFeverBanner(false)
end)

reToastMessage.OnClientEvent:Connect(function(msg: string, style: string?)
	hud.showToast(msg, style)
end)

reOpenStation.OnClientEvent:Connect(function(stationId: Remotes.StationId)
	if not minigame.isOpen() then
		hud.openStation(stationId)
	end
end)

-- Live countdown ticker for Fever & Buff timers between server syncs
task.spawn(function()
	while true do
		task.wait(1)
		local snap = latestSnapshot
		if snap then
			local changed = false
			if snap.sugarRushRemaining > 0 then
				snap.sugarRushRemaining = math.max(0, snap.sugarRushRemaining - 1)
				changed = true
			end
			if snap.activeBuffRemaining > 0 then
				snap.activeBuffRemaining = math.max(0, snap.activeBuffRemaining - 1)
				changed = true
			end
			if changed then
				hud.updateSnapshot(snap)
			end
		end
	end
end)

-- Initial snapshot fetch
local initial = rfGetSnapshot:InvokeServer()
if type(initial) == "table" then
	latestSnapshot = initial :: GummyHUD.Snapshot
	hud.updateSnapshot(initial :: GummyHUD.Snapshot)
end

hud.showToast("Welcome to GUMMY LAB! Click MAKE GUMMIES or visit the Mixer Vat!", "gold")
