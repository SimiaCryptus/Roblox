--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Shared.Constants)
local EssenceCalculator = require(ReplicatedStorage.Shared.EssenceCalculator)
local LimbBudget = require(ReplicatedStorage.Shared.LimbBudget)
local Types = require(ReplicatedStorage.Shared.Types)

local NetClient = {}

export type ClientRemotes = {
	CombatAction: RemoteEvent,
	CombatFeedback: RemoteEvent,
	LocomotionSync: UnreliableRemoteEvent,
	CorpseInteract: RemoteEvent,
	LoadoutRequest: RemoteEvent,
	StudyInteract: RemoteEvent,
	ProfileSync: RemoteEvent,
	WorldStateBroadcast: RemoteEvent,
	TerminalRequest: RemoteFunction,
}

export type WorldStateSnapshot = {
	epoch: Types.WorldEpoch,
	swordOfKingsAvailable: boolean,
	swordOfKingsHolderId: string?,
	bountyTargetId: string?,
	activeTreatyCount: number,
	announcement: string?,
}

local remotes: ClientRemotes? = nil
local currentProfile: Types.PlayerProfile = EssenceCalculator.createDefaultProfile()
local currentTier: Types.EssenceTierInfo = EssenceCalculator.getTierInfo(Constants.STARTER_ESSENCE)
local currentBudget: Types.LimbBudgetSummary = LimbBudget.evaluate(currentProfile.equippedLoadout)
local currentWorldState: WorldStateSnapshot = {
	epoch = "StandardHarvest",
	swordOfKingsAvailable = false,
	swordOfKingsHolderId = nil,
	bountyTargetId = nil,
	activeTreatyCount = 0,
	announcement = nil,
}

local profileListeners: { (Types.PlayerProfile, Types.LimbBudgetSummary, Types.EssenceTierInfo) -> () } =
	{}
local worldListeners: { (WorldStateSnapshot) -> () } = {}

function NetClient.init(): ClientRemotes
	if remotes then
		return remotes
	end

	local folder = ReplicatedStorage:WaitForChild("MonkeylanderNet", 15) :: Folder
	local loaded: ClientRemotes = {
		CombatAction = folder:WaitForChild("CombatAction") :: RemoteEvent,
		CombatFeedback = folder:WaitForChild("CombatFeedback") :: RemoteEvent,
		LocomotionSync = folder:WaitForChild("LocomotionSync") :: UnreliableRemoteEvent,
		CorpseInteract = folder:WaitForChild("CorpseInteract") :: RemoteEvent,
		LoadoutRequest = folder:WaitForChild("LoadoutRequest") :: RemoteEvent,
		StudyInteract = folder:WaitForChild("StudyInteract") :: RemoteEvent,
		ProfileSync = folder:WaitForChild("ProfileSync") :: RemoteEvent,
		WorldStateBroadcast = folder:WaitForChild("WorldStateBroadcast") :: RemoteEvent,
		TerminalRequest = folder:WaitForChild("TerminalRequest") :: RemoteFunction,
	}
	remotes = loaded

	loaded.ProfileSync.OnClientEvent:Connect(
		function(
			prof: Types.PlayerProfile,
			budget: Types.LimbBudgetSummary,
			tier: Types.EssenceTierInfo
		)
			currentProfile = prof
			currentBudget = budget
			currentTier = tier
			for _, cb in profileListeners do
				task.spawn(cb, prof, budget, tier)
			end
		end
	)

	loaded.WorldStateBroadcast.OnClientEvent:Connect(function(ws: WorldStateSnapshot)
		currentWorldState = ws
		for _, cb in worldListeners do
			task.spawn(cb, ws)
		end
	end)

	return loaded
end

function NetClient.getProfile(): Types.PlayerProfile
	return currentProfile
end

function NetClient.getBudget(): Types.LimbBudgetSummary
	return currentBudget
end

function NetClient.getTier(): Types.EssenceTierInfo
	return currentTier
end

function NetClient.getWorldState(): WorldStateSnapshot
	return currentWorldState
end

function NetClient.onProfileUpdated(cb: (
	Types.PlayerProfile,
	Types.LimbBudgetSummary,
	Types.EssenceTierInfo
) -> ())
	table.insert(profileListeners, cb)
end

function NetClient.onWorldStateUpdated(cb: (WorldStateSnapshot) -> ())
	table.insert(worldListeners, cb)
end

return NetClient
