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
	scoreVal.Parent = stats
	coinsVal.Parent = stats

	local landmarksVal = Instance.new("IntValue")
	landmarksVal.Name = "Landmarks"
	landmarksVal.Value = 0
	landmarksVal.Parent = stats
end

local function hideAndParkCharacter(character: Model)
	local function parkInstance(inst: Instance)
		if inst:IsA("BasePart") then
			inst.Anchored = true
			inst.CanCollide = false
			inst.CanTouch = false
			inst.CanQuery = false
			inst.CastShadow = false
			inst.Transparency = 1
			inst.CFrame = CFrame.new(0, 5000, 0)
		elseif inst:IsA("Decal") or inst:IsA("Texture") then
			inst.Transparency = 1
		elseif inst:IsA("ForceField") then
			inst.Visible = false
		elseif inst:IsA("Humanoid") then
			inst.EvaluateStateMachine = false
			inst.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			inst.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end

	for _, desc in character:GetDescendants() do
		parkInstance(desc)
	end
	character.DescendantAdded:Connect(parkInstance)
end

local function bootstrapPlayer(player: Player)
	setupLeaderstats(player)

	-- Roblox only clones StarterPlayerScripts into PlayerScripts upon the first LoadCharacter().
	-- Spawn once and immediately park/hide the default avatar well above FallenPartsDestroyHeight.
	player.CharacterAdded:Connect(function(character: Model)
		task.defer(function()
			hideAndParkCharacter(character)
		end)
	end)

	task.spawn(function()
		player:LoadCharacterAsync()
	end)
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

	local presenceRemote = ReplicatedStorage:FindFirstChild("PresenceSync") :: RemoteEvent?
	if presenceRemote == nil then
		local created = Instance.new("RemoteEvent")
		created.Name = "PresenceSync"
		created.Parent = ReplicatedStorage
		presenceRemote = created
	end

	for _, player in Players:GetPlayers() do
		bootstrapPlayer(player)
	end
	Players.PlayerAdded:Connect(bootstrapPlayer)

	local peerPresence = presenceRemote :: RemoteEvent
	peerPresence.OnServerEvent:Connect(
		function(
			sender: Player,
			axis: unknown,
			sliceIndex: unknown,
			s: unknown,
			y: unknown,
			facingDir: unknown
		)
			if
				(axis ~= "X" and axis ~= "Z")
				or typeof(sliceIndex) ~= "number"
				or typeof(s) ~= "number"
				or typeof(y) ~= "number"
				or typeof(facingDir) ~= "number"
			then
				return
			end
			for _, recipient in Players:GetPlayers() do
				if recipient ~= sender then
					peerPresence:FireClient(
						recipient,
						sender.UserId,
						sender.DisplayName,
						axis,
						sliceIndex,
						s,
						y,
						if facingDir >= 0 then 1 else -1
					)
				end
			end
		end
	)
	Players.PlayerRemoving:Connect(function(leaving: Player)
		peerPresence:FireAllClients(leaving.UserId, nil)
	end)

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
