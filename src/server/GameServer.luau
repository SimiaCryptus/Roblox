--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local GameServer = {}

local started = false

local function configureEnvironment()
	Players.CharacterAutoLoads = false

	-- Remove any default template Baseplate / SpawnLocation so slices float cleanly
	for _, child in Workspace:GetChildren() do
		if
			child:IsA("BasePart") and (child.Name == "Baseplate" or child.Name == "SpawnLocation")
		then
			child:Destroy()
		end
	end

	Lighting.Brightness = 2.2
	Lighting.ClockTime = 14.5
	Lighting.Ambient = Color3.fromRGB(78, 86, 108)
	Lighting.OutdoorAmbient = Color3.fromRGB(115, 128, 152)
	Lighting.GlobalShadows = true

	if Lighting:FindFirstChild("SliceAtmosphere") == nil then
		local atmo = Instance.new("Atmosphere")
		atmo.Name = "SliceAtmosphere"
		atmo.Density = 0.24
		atmo.Offset = 0.1
		atmo.Color = Color3.fromRGB(186, 206, 235)
		atmo.Decay = Color3.fromRGB(102, 118, 156)
		atmo.Glare = 0
		atmo.Haze = 1.2
		atmo.Parent = Lighting
	end
end

local function setupLeaderstats(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	stats.Parent = player

	local scoreVal = Instance.new("IntValue")
	scoreVal.Name = "Score"
	scoreVal.Value = 0
	scoreVal.Parent = stats

	local coinsVal = Instance.new("IntValue")
	coinsVal.Name = "Coins"
	coinsVal.Value = 0
	coinsVal.Parent = stats

	local landmarksVal = Instance.new("IntValue")
	landmarksVal.Name = "Landmarks"
	landmarksVal.Value = 0
	landmarksVal.Parent = stats
end

function GameServer.start()
	if started then
		return
	end
	started = true

	configureEnvironment()

	if ReplicatedStorage:GetAttribute("WorldSeed") == nil then
		ReplicatedStorage:SetAttribute("WorldSeed", Config.DEFAULT_WORLD_SEED)
	end

	local progressRemote = ReplicatedStorage:FindFirstChild("ProgressSync") :: RemoteEvent?
	if progressRemote == nil then
		local created = Instance.new("RemoteEvent")
		created.Name = "ProgressSync"
		created.Parent = ReplicatedStorage
		progressRemote = created
	end

	for _, player in Players:GetPlayers() do
		setupLeaderstats(player)
	end
	Players.PlayerAdded:Connect(setupLeaderstats)

	local syncRemote = progressRemote :: RemoteEvent
	syncRemote.OnServerEvent:Connect(
		function(player: Player, score: unknown, coins: unknown, landmarks: unknown)
			if
				typeof(score) ~= "number"
				or typeof(coins) ~= "number"
				or typeof(landmarks) ~= "number"
			then
				return
			end
			local stats = player:FindFirstChild("leaderstats")
			if stats == nil then
				return
			end
			local scoreVal = stats:FindFirstChild("Score") :: IntValue?
			local coinsVal = stats:FindFirstChild("Coins") :: IntValue?
			local landmarksVal = stats:FindFirstChild("Landmarks") :: IntValue?
			if scoreVal ~= nil then
				scoreVal.Value = math.clamp(math.floor(score), 0, 100000000)
			end
			if coinsVal ~= nil then
				coinsVal.Value = math.clamp(math.floor(coins), 0, 1000000)
			end
			if landmarksVal ~= nil then
				landmarksVal.Value = math.clamp(math.floor(landmarks), 0, 10000)
			end
		end
	)
end

return GameServer
