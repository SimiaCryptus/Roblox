--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GravityMath = require(ReplicatedStorage.Shared.GravityMath)
local RobloxAdapter = require(ReplicatedStorage.Shared.RobloxAdapter)
local StateGraph = require(ReplicatedStorage.Shared.StateGraph)
local WorldBuilder = require(script.WorldBuilder)
local WorldGenerator = require(ReplicatedStorage.Shared.WorldGenerator)

local activeWorld = WorldGenerator.generate(20261227, {
	targetRooms = 16,
	numAtriums = 2,
})
WorldBuilder.buildWorld(activeWorld)

print(
	`[Relativity Server] Built Escher labyrinth: {#activeWorld.rooms} rooms, {#activeWorld.connections} connectors, valid={activeWorld.report.valid}`
)

local function spawnPlayerInWorld(player: Player, index: number)
	local room = activeWorld.rooms[((index - 1) % #activeWorld.rooms) + 1]
	local spawnDown = room.walkableDowns[1]
	local surfacePos = StateGraph.surfaceWorldPos(room, spawnDown, activeWorld.cellSize)
	local upVec = GravityMath.scale(GravityMath.axisToVec3(spawnDown), -1)
	local spawnPos = GravityMath.add(surfacePos, GravityMath.scale(upVec, 4.2))
	local orthos = GravityMath.getOrthogonalAxes(spawnDown)
	local basis = GravityMath.basisFromUpAndForward(upVec, GravityMath.axisToVec3(orthos[1]))

	player:SetAttribute("SpawnDownAxis", spawnDown)
	player:SetAttribute("ForcedDownAxis", spawnDown)

	local character = player.Character
	if character then
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.CFrame = RobloxAdapter.toCFrame(spawnPos, basis)
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end
end

Players.PlayerAdded:Connect(function(player: Player)
	local idx = #Players:GetPlayers()
	player.CharacterAdded:Connect(function()
		task.defer(function()
			spawnPlayerInWorld(player, idx)
		end)
	end)
end)
