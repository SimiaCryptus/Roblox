--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CarSpawner = require(script.CarSpawner)
local CityBuilder = require(script.CityBuilder)
local FriendPool = require(script.FriendPool)
local NpcSpawner = require(script.NpcSpawner)

local Diagnostics = require(ReplicatedStorage.Shared.Diagnostics)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Simulation = require(ReplicatedStorage.Shared.Simulation)
local TimeUtil = require(ReplicatedStorage.Shared.TimeUtil)
local Types = require(ReplicatedStorage.Shared.Types)

-- 1. Create Remotes Folder in ReplicatedStorage
local existingRemotes = ReplicatedStorage:FindFirstChild(Remotes.FOLDER_NAME)
if existingRemotes ~= nil then
	existingRemotes:Destroy()
end

local remotesFolder = Instance.new("Folder")
remotesFolder.Name = Remotes.FOLDER_NAME
remotesFolder.Parent = ReplicatedStorage

local getCitizenReportFn = Instance.new("RemoteFunction")
getCitizenReportFn.Name = Remotes.GET_CITIZEN_REPORT
getCitizenReportFn.Parent = remotesFolder

local getCityOverviewFn = Instance.new("RemoteFunction")
getCityOverviewFn.Name = Remotes.GET_CITY_OVERVIEW
getCityOverviewFn.Parent = remotesFolder

local openCitizenReportEvent = Instance.new("RemoteEvent")
openCitizenReportEvent.Name = Remotes.OPEN_CITIZEN_REPORT
openCitizenReportEvent.Parent = remotesFolder

local talkToCitizenEvent = Instance.new("RemoteEvent")
talkToCitizenEvent.Name = Remotes.TALK_TO_CITIZEN
talkToCitizenEvent.Parent = remotesFolder

local clockSyncEvent = Instance.new("RemoteEvent")
clockSyncEvent.Name = Remotes.CLOCK_SYNC
clockSyncEvent.Parent = remotesFolder

local adminCommandEvent = Instance.new("RemoteEvent")
adminCommandEvent.Name = Remotes.ADMIN_COMMAND
adminCommandEvent.Parent = remotesFolder

-- 2. Initialize 5x5 Multi-Story Procedural City, Citizens & Commuter Cars
local citySeed = (os.time() % 900000) + 100000
local initialFriends: { Types.FriendIdentity } = {}
if game.CreatorId > 0 and game.CreatorType == Enum.CreatorType.User then
	initialFriends = FriendPool.harvestFriendsForUserId(game.CreatorId, 48)
end

local sim = Simulation.new({
	seed = citySeed,
	population = 44,
	startMinuteOfDay = 390, -- 06:30 AM
	friends = initialFriends,
})

local cityVisuals = CityBuilder.build(sim.city)
local citizensFolder = NpcSpawner.createCitizensFolder()
local carsFolder = CarSpawner.createCarsFolder()
local rigsById: { [string]: NpcSpawner.NpcRigEntry } = {}
local carsVisualsById: { [string]: CarSpawner.CarVisualEntry } = {}
local spawnGenById: { [string]: number } = {}

local timeScale = 1.0

local function onPlayerTalkToCitizen(player: Player, citizenId: string)
	local report = Diagnostics.buildReport(sim, citizenId)
	if report == nil then
		return
	end

	local rig = rigsById[citizenId]
	if rig ~= nil then
		NpcSpawner.showSpeechBubble(rig, report.speechSummary)
	end

	openCitizenReportEvent:FireClient(player, report)
end

talkToCitizenEvent.OnServerEvent:Connect(function(player: Player, citizenIdArg: unknown)
	if type(citizenIdArg) == "string" then
		onPlayerTalkToCitizen(player, citizenIdArg)
	end
end)

-- Spawn all 3D commuter cars immediately
for _, car in sim.cars do
	local carEntry = CarSpawner.spawnCar(carsFolder, car, onPlayerTalkToCitizen)
	carsVisualsById[car.id] = carEntry
	CarSpawner.updateCarVisual(carEntry, car, sim.minuteOfDay)
end

local function spawnOrReplaceRigAsync(citizen: Types.Citizen)
	local nextGen = (spawnGenById[citizen.id] or 0) + 1
	spawnGenById[citizen.id] = nextGen

	task.spawn(function()
		local friendDesc: HumanoidDescription? = nil
		if citizen.origin == "Friend" and citizen.friendUserId ~= nil then
			friendDesc = FriendPool.getFriendDescription(citizen.friendUserId)
		end

		if spawnGenById[citizen.id] ~= nextGen then
			return
		end

		local entry =
			NpcSpawner.spawnCitizen(citizensFolder, citizen, friendDesc, onPlayerTalkToCitizen)
		if spawnGenById[citizen.id] ~= nextGen then
			entry.model:Destroy()
			return
		end

		local oldRig = rigsById[citizen.id]
		if oldRig ~= nil then
			oldRig.model:Destroy()
		end
		rigsById[citizen.id] = entry
		NpcSpawner.updateRigPose(entry, citizen, 0, timeScale)
	end)
end

for _, citizen in sim.citizens do
	spawnOrReplaceRigAsync(citizen)
end

-- 3. Harvest Joining Players' Friends & Upgrade Procedural NPC Slots Live
local function harvestAndHydrateForPlayer(player: Player)
	task.spawn(function()
		local userId = player.UserId
		if userId <= 0 and game.CreatorId > 0 and game.CreatorType == Enum.CreatorType.User then
			userId = game.CreatorId
		end
		if userId <= 0 then
			return
		end

		local friends = FriendPool.harvestFriendsForUserId(userId, 48)
		if #friends == 0 then
			return
		end

		local upgradedCitizens = Simulation.applyFriends(sim, friends)
		for _, citizen in upgradedCitizens do
			spawnOrReplaceRigAsync(citizen)
			if citizen.carId ~= nil then
				local carVis = carsVisualsById[citizen.carId]
				local carData = sim.carsById[citizen.carId]
				if carVis ~= nil and carData ~= nil then
					carVis.tagLabel.Text = string.format("%s • %s", carData.id, carData.ownerName)
				end
			end
		end
	end)
end

Players.PlayerAdded:Connect(harvestAndHydrateForPlayer)
for _, player in Players:GetPlayers() do
	harvestAndHydrateForPlayer(player)
end

-- 4. Wire RemoteFunctions & Admin/Debug Controls
local function countFriendCitizens(): number
	local total = 0
	for _, c in sim.citizens do
		if c.origin == "Friend" then
			total += 1
		end
	end
	return total
end

local function buildClockPayload(): Remotes.ClockSyncPayload
	return {
		day = sim.day,
		minuteOfDay = sim.minuteOfDay,
		clockText = TimeUtil.formatClock(sim.minuteOfDay),
		timeScale = timeScale,
		seed = sim.seed,
		population = #sim.citizens,
		friendCount = countFriendCitizens(),
		carCount = #sim.cars,
		buildingCount = #sim.city.buildings,
	}
end

getCitizenReportFn.OnServerInvoke = function(
	_player: Player,
	citizenIdArg: unknown
): Types.DiagnosticReport?
	if type(citizenIdArg) ~= "string" then
		return nil
	end
	return Diagnostics.buildReport(sim, citizenIdArg)
end

getCityOverviewFn.OnServerInvoke = function(_player: Player): { Remotes.CitizenDirectoryItem }
	local list: { Remotes.CitizenDirectoryItem } = {}
	for _, c in sim.citizens do
		local item: Remotes.CitizenDirectoryItem = {
			id = c.id,
			displayName = c.displayName,
			origin = c.origin,
			jobTitle = c.jobTitle,
			activity = c.activity,
			hasCar = c.hasCar,
			isDriving = c.isDriving,
			hungerPercent = math.clamp(math.floor(c.needs.hunger + 0.5), 0, 100),
			bowelPercent = math.clamp(math.floor(c.needs.bowel + 0.5), 0, 100),
			energyPercent = math.clamp(100 - math.floor(c.needs.fatigue + 0.5), 0, 100),
			isInterrupted = c.interruptReason ~= nil,
		}
		table.insert(list, item)
	end
	return list
end

local function canUseSimControls(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	return game.CreatorId == 0
end

adminCommandEvent.OnServerEvent:Connect(function(player: Player, payloadArg: unknown)
	if type(payloadArg) ~= "table" then
		return
	end
	local payload = payloadArg :: { [string]: unknown }
	local action = payload.action
	if type(action) ~= "string" then
		return
	end

	if action == "FocusCitizen" then
		local citizenId = payload.citizenId
		if type(citizenId) == "string" then
			local citizen = sim.citizensById[citizenId]
			local character = player.Character
			if citizen ~= nil and character ~= nil then
				local hrp = character:FindFirstChild("HumanoidRootPart")
				if hrp ~= nil and hrp:IsA("BasePart") then
					local yawRad = math.rad(citizen.facingYawDeg)
					local targetPos = Vector3.new(
						citizen.position.x,
						citizen.position.y + 3.5,
						citizen.position.z
					)
					local standDist = if citizen.isDriving then 9 else 6
					local offset =
						Vector3.new(math.sin(yawRad) * -standDist, 0, math.cos(yawRad) * -standDist)
					hrp.CFrame = CFrame.lookAt(targetPos + offset, targetPos)
				end
				onPlayerTalkToCitizen(player, citizen.id)
			end
		end
		return
	end

	if not canUseSimControls(player) then
		return
	end

	if action == "Speed0x" then
		timeScale = 0
	elseif action == "Speed1x" then
		timeScale = 1
	elseif action == "Speed5x" then
		timeScale = 5
	elseif action == "Speed20x" then
		timeScale = 20
	elseif action == "MealRush" then
		Simulation.triggerMealRush(sim, 38)
	elseif action == "CoffeeRush" then
		Simulation.triggerCoffeeRush(sim, 34)
	end
	clockSyncEvent:FireAllClients(buildClockPayload())
end)

-- 5. Authoritative Heartbeat Loop
local syncAccumulator = 0

RunService.Heartbeat:Connect(function(realDt: number)
	local clampedDt = math.min(realDt, 0.25)
	if timeScale > 0 then
		Simulation.step(sim, clampedDt * timeScale)
	end

	for _, car in sim.cars do
		local carVis = carsVisualsById[car.id]
		if carVis ~= nil then
			CarSpawner.updateCarVisual(carVis, car, sim.minuteOfDay)
		end
	end

	for _, citizen in sim.citizens do
		local rig = rigsById[citizen.id]
		if rig ~= nil then
			NpcSpawner.updateRigPose(rig, citizen, clampedDt, timeScale)
		end
	end

	local clockText = TimeUtil.formatClock(sim.minuteOfDay)
	CityBuilder.updateDynamicVisuals(sim.city, cityVisuals, sim.day, sim.minuteOfDay, clockText)

	syncAccumulator += clampedDt
	if syncAccumulator >= 0.5 then
		syncAccumulator = 0
		clockSyncEvent:FireAllClients(buildClockPayload())
	end
end)

print(
	string.format(
		"[CitySim] Initialized 5x5 city seed=%d with %d buildings, %d stations, %d citizens, %d cars",
		sim.seed,
		#sim.city.buildings,
		#sim.city.stations,
		#sim.citizens,
		#sim.cars
	)
)
