--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local FriendPool = {}

local harvestedUsers: { [number]: boolean } = {}
local knownFriendsById: { [number]: Types.FriendIdentity } = {}
local descriptionCache: { [number]: HumanoidDescription } = {}

function FriendPool.harvestFriendsForUserId(
	userId: number,
	maxFriends: number?
): { Types.FriendIdentity }
	if userId <= 0 or harvestedUsers[userId] then
		return {}
	end
	harvestedUsers[userId] = true

	local cap = if maxFriends ~= nil then maxFriends else 48
	local discovered: { Types.FriendIdentity } = {}

	local ok, pagesOrErr = pcall(function()
		return Players:GetFriendsAsync(userId)
	end)
	if not ok or pagesOrErr == nil then
		return discovered
	end

	local pages = pagesOrErr
	local pagesRead = 0
	while #discovered < cap and pagesRead < 2 do
		pagesRead += 1
		local pageOk, currentPage = pcall(function()
			return pages:GetCurrentPage()
		end)
		if not pageOk or type(currentPage) ~= "table" then
			break
		end

		for _, entry in currentPage :: { any } do
			if type(entry) == "table" and type(entry.Id) == "number" and entry.Id > 0 then
				local fId: number = entry.Id
				if knownFriendsById[fId] == nil then
					local username = if type(entry.Username) == "string"
							and #entry.Username > 0
						then entry.Username
						else string.format("Friend_%d", fId)
					local displayName = if type(entry.DisplayName) == "string"
							and #entry.DisplayName > 0
						then entry.DisplayName
						else username
					local identity: Types.FriendIdentity = {
						userId = fId,
						username = username,
						displayName = displayName,
					}
					knownFriendsById[fId] = identity
					table.insert(discovered, identity)
					if #discovered >= cap then
						break
					end
				end
			end
		end

		if pages.IsFinished or #discovered >= cap then
			break
		end
		local advOk = pcall(function()
			pages:AdvanceToNextPageAsync()
		end)
		if not advOk then
			break
		end
	end

	return discovered
end

function FriendPool.getFriendDescription(userId: number): HumanoidDescription?
	local cached = descriptionCache[userId]
	if cached ~= nil then
		return cached
	end
	local ok, desc = pcall(function()
		return Players:GetHumanoidDescriptionFromUserIdAsync(userId)
	end)
	if ok and desc ~= nil then
		descriptionCache[userId] = desc
		return desc
	end
	return nil
end

return FriendPool
