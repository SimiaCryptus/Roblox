--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetServer = {}

export type NetRegistry = {
	Folder: Folder,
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

local registry: NetRegistry? = nil
local rateBuckets: { [number]: { [string]: { count: number, windowStart: number } } } = {}

local function ensureRemoteEvent(parent: Folder, name: string): RemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local ev = Instance.new("RemoteEvent")
	ev.Name = name
	ev.Parent = parent
	return ev
end

local function ensureUnreliableRemoteEvent(parent: Folder, name: string): UnreliableRemoteEvent
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("UnreliableRemoteEvent") then
		return existing
	end
	local ev = Instance.new("UnreliableRemoteEvent")
	ev.Name = name
	ev.Parent = parent
	return ev
end

local function ensureRemoteFunction(parent: Folder, name: string): RemoteFunction
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("RemoteFunction") then
		return existing
	end
	local fn = Instance.new("RemoteFunction")
	fn.Name = name
	fn.Parent = parent
	return fn
end

function NetServer.init(): NetRegistry
	if registry then
		return registry
	end

	local existingFolder = ReplicatedStorage:FindFirstChild("MonkeylanderNet")
	local folder: Folder
	if existingFolder and existingFolder:IsA("Folder") then
		folder = existingFolder
	else
		folder = Instance.new("Folder")
		folder.Name = "MonkeylanderNet"
		folder.Parent = ReplicatedStorage
	end

	local created: NetRegistry = {
		Folder = folder,
		CombatAction = ensureRemoteEvent(folder, "CombatAction"),
		CombatFeedback = ensureRemoteEvent(folder, "CombatFeedback"),
		LocomotionSync = ensureUnreliableRemoteEvent(folder, "LocomotionSync"),
		CorpseInteract = ensureRemoteEvent(folder, "CorpseInteract"),
		LoadoutRequest = ensureRemoteEvent(folder, "LoadoutRequest"),
		StudyInteract = ensureRemoteEvent(folder, "StudyInteract"),
		ProfileSync = ensureRemoteEvent(folder, "ProfileSync"),
		WorldStateBroadcast = ensureRemoteEvent(folder, "WorldStateBroadcast"),
		TerminalRequest = ensureRemoteFunction(folder, "TerminalRequest"),
	}

	registry = created
	return created
end

function NetServer.checkRateLimit(
	player: Player,
	channelName: string,
	maxPerSecond: number
): boolean
	local userId = player.UserId
	local now = os.clock()
	local userBuckets = rateBuckets[userId]
	if not userBuckets then
		userBuckets = {}
		rateBuckets[userId] = userBuckets
	end

	local bucket = userBuckets[channelName]
	if not bucket or (now - bucket.windowStart) >= 1.0 then
		userBuckets[channelName] = {
			count = 1,
			windowStart = now,
		}
		return true
	end

	if bucket.count >= maxPerSecond then
		return false
	end

	bucket.count += 1
	return true
end

function NetServer.cleanupPlayer(player: Player)
	rateBuckets[player.UserId] = nil
end

return NetServer
