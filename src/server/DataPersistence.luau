--!strict

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PlayerState = require(ReplicatedStorage.Shared.PlayerState)

local DataPersistence = {}

local STORE_NAME = "GummyLab_v1"

local dataStore: GlobalDataStore? = nil
local storeAvailable = false

-- Safely initialize DataStore; local unpublished Studio places gracefully use in-memory mode
if game.GameId ~= 0 or not RunService:IsStudio() then
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok and result then
		dataStore = result
		storeAvailable = true
	end
end

-- Follows Roblox RTBF best practice: fixed prefix + numeric UserId
local function keyForUser(userId: number): string
	return `User_{userId}`
end

function DataPersistence.load(player: Player): PlayerState.PlayerData
	local store = dataStore
	if not storeAvailable or not store then
		return PlayerState.createDefault()
	end

	local key = keyForUser(player.UserId)
	local ok, raw = pcall(function()
		return store:GetAsync(key)
	end)

	if ok and raw ~= nil then
		return PlayerState.deserialize(raw)
	end
	return PlayerState.createDefault()
end

function DataPersistence.save(player: Player, data: PlayerState.PlayerData): boolean
	local store = dataStore
	if not storeAvailable or not store then
		return true
	end

	local key = keyForUser(player.UserId)
	local payload = PlayerState.serialize(data)
	local userIds = { player.UserId }

	local ok, err = pcall(function()
		store:SetAsync(key, payload, userIds)
	end)
	if not ok then
		warn(`[DataPersistence] Failed saving data for {player.UserId}: {err}`)
	end
	return ok
end

return DataPersistence
