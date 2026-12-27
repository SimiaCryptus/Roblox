--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MerchantEconomy = require(ReplicatedStorage.Shared.MerchantEconomy)
local TerminalDialogue = require(ReplicatedStorage.Shared.TerminalDialogue)
local CombatService = require(script.Parent.CombatService)
local NetServer = require(script.Parent.NetServer)
local PlayerDataService = require(script.Parent.PlayerDataService)
local WorldBuilderService = require(script.Parent.WorldBuilderService)

local PeaceDirectorService = {}

local directorState = MerchantEconomy.createDirectorState()
local cultPanicUntil = 0

function PeaceDirectorService.getState(): MerchantEconomy.EconomyDirectorState
	return directorState
end

function PeaceDirectorService.isCultPanicked(): boolean
	return Workspace:GetServerTimeNow() < cultPanicUntil
end

function PeaceDirectorService.triggerCultPanic()
	cultPanicUntil = Workspace:GetServerTimeNow() + 25
end

function PeaceDirectorService.broadcastWorldState(announcement: string?)
	local net = NetServer.init()
	local banner = TerminalDialogue.getHeaderBanner(directorState.epoch, 2)
	WorldBuilderService.updateAllTerminalBanners(banner)

	local payload = {
		epoch = directorState.epoch,
		swordOfKingsAvailable = directorState.swordOfKingsAvailableInShop,
		swordOfKingsHolderId = directorState.swordOfKingsHolderId,
		bountyTargetId = directorState.bountyTargetId,
		activeTreatyCount = directorState.activeTreatyCount,
		announcement = announcement,
	}
	net.WorldStateBroadcast:FireAllClients(payload)
end

local function findTopEssencePlayerId(): string?
	local bestId: string? = nil
	local bestEss = 120
	for _, plr in Players:GetPlayers() do
		local prof = PlayerDataService.getProfile(plr)
		if prof and prof.totalEssence > bestEss then
			bestEss = prof.totalEssence
			bestId = tostring(plr.UserId)
		end
	end
	return bestId
end

function PeaceDirectorService.init()
	-- If Sword of Kings holder dies or leaves, return relic to circulation!
	local function handleHolderLoss(player: Player)
		local pid = tostring(player.UserId)
		if MerchantEconomy.dropSwordOfKings(directorState, pid) then
			local prof = PlayerDataService.getProfile(player)
			if prof then
				prof.ownedWeapons.SwordOfKings = nil
				for slot, wId in prof.equippedLoadout :: any do
					if wId == "SwordOfKings" then
						(prof.equippedLoadout :: any)[slot] = nil
					end
				end
				PlayerDataService.syncToClient(player)
			end
			PeaceDirectorService.broadcastWorldState(
				"THE SWORD OF KINGS BEARER HAS FALLEN! FARMER-7 RE-LISTED THE RELIC (12 MONKEYS)."
			)
		end
	end

	CombatService.onPlayerDied(handleHolderLoss)
	Players.PlayerRemoving:Connect(handleHolderLoss)

	Players.PlayerAdded:Connect(function(player: Player)
		task.delay(2, function()
			if player.Parent then
				local net = NetServer.init()
				net.WorldStateBroadcast:FireClient(player, {
					epoch = directorState.epoch,
					swordOfKingsAvailable = directorState.swordOfKingsAvailableInShop,
					swordOfKingsHolderId = directorState.swordOfKingsHolderId,
					bountyTargetId = directorState.bountyTargetId,
					activeTreatyCount = directorState.activeTreatyCount,
					announcement = nil,
				})
			end
		end)
	end)

	-- Periodic Peace Monitor & Diplomacy simulation every 20 seconds
	task.spawn(function()
		while true do
			task.wait(20)
			local now = Workspace:GetServerTimeNow()

			-- Kingdoms periodically sign peace treaties if left undisturbed
			if
				directorState.epoch == "StandardHarvest"
				and directorState.swordOfKingsHolderId == nil
				and math.random() < 0.28
			then
				directorState.activeTreatyCount = math.min(3, directorState.activeTreatyCount + 1)
			end

			local eval =
				MerchantEconomy.evaluatePeaceState(directorState, now, findTopEssencePlayerId())
			if eval.mintedSwordOfKings then
				PeaceDirectorService.broadcastWorldState(
					"PEACE CRISIS (-41% MEAT OUTPUT): FARMER-7 INTRODUCED 'THE SWORD OF KINGS' (12 MONKEYS)!"
				)
			else
				PeaceDirectorService.broadcastWorldState(nil)
			end
		end
	end)
end

return PeaceDirectorService
