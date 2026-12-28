--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Ballistics = require(ReplicatedStorage.Shared.Simulation.Ballistics)
local Protocol = require(ReplicatedStorage.Shared.Net.Protocol)
local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)
local WindField = require(ReplicatedStorage.Shared.Simulation.WindField)
local WorldConfig = require(ReplicatedStorage.Shared.Config.WorldConfig)

local CityBuilder = require(script.CityBuilder)
local NPCManager = require(script.NPCManager)
local SpeciesManager = require(script.SpeciesManager)
local WorldManager = require(script.WorldManager)

type AchievementId = WorldConfig.AchievementId
type DistrictId = WorldConfig.DistrictId
type SpeciesId = SpeciesConfig.SpeciesId

-- Disable default character auto-loading; SpeciesManager spawns custom animal rigs
Players.CharacterAutoLoads = false

-- 1. Create RemoteEvents folder
local remotesFolder = Instance.new("Folder")
remotesFolder.Name = Protocol.REMOTES_FOLDER
remotesFolder.Parent = ReplicatedStorage

local remotes: { [string]: RemoteEvent } = {}
for _, eventName in pairs(Protocol.EVENTS :: { [string]: string }) do
	local re = Instance.new("RemoteEvent")
	re.Name = eventName
	re.Parent = remotesFolder
	remotes[eventName] = re
end

-- 2. Initialize Collision Groups, 10x City, Food Economy, and NPCs
WorldManager.setupCollisionGroups()
local cityData = CityBuilder.build()
WorldManager.init(cityData)

local function broadcastFeedback(kind: string, position: Vector3, message: string?)
	remotes[Protocol.EVENTS.FeedbackEvent]:FireAllClients(kind, position, message)
end

NPCManager.init(cityData, broadcastFeedback)

-- Per-player progression / achievement state
type PlayerProgress = {
	unlocked: { [AchievementId]: boolean },
	glassBonks: number,
	lastPipeGate: number,
	pipeStreak: number,
	hunger: number,
	score: number,
}
local playerProgress: { [Player]: PlayerProgress } = {}

local function getProgress(player: Player): PlayerProgress
	local p = playerProgress[player]
	if not p then
		p = {
			unlocked = {},
			glassBonks = 0,
			lastPipeGate = 0,
			pipeStreak = 0,
			hunger = 100,
			score = 0,
		}
		playerProgress[player] = p
	end
	return p
end

local function grantAchievement(player: Player, id: AchievementId)
	local prog = getProgress(player)
	if prog.unlocked[id] then
		return
	end
	prog.unlocked[id] = true
	local def = WorldConfig.ACHIEVEMENTS[id]
	if def then
		remotes[Protocol.EVENTS.AchievementUnlocked]:FireClient(
			player,
			id,
			def.title,
			def.description
		)
	end
end

-- Active ballistic bird droppings
type ActiveDropping = {
	owner: Player,
	part: Part,
	state: Ballistics.ProjectileState,
}
local activeDroppings: { ActiveDropping } = {}
local baseWind = { x = 6.0, y = 0.0, z = -3.0 }

-- 3. Wire RemoteEvent handlers
remotes[Protocol.EVENTS.RequestSpecies].OnServerEvent:Connect(
	function(player: Player, requested: any)
		if typeof(requested) ~= "string" or not SpeciesConfig.isValid(requested) then
			return
		end
		local speciesId = requested :: SpeciesId
		WorldManager.removeCarrier(player)
		local ok, msg = SpeciesManager.spawnPlayerAs(player, speciesId, cityData)
		remotes[Protocol.EVENTS.SpeciesAssigned]:FireClient(
			player,
			ok,
			SpeciesManager.getSpecies(player),
			msg
		)
	end
)

remotes[Protocol.EVENTS.DropPoop].OnServerEvent:Connect(
	function(player: Player, origin: any, velocity: any)
		if typeof(origin) ~= "Vector3" or typeof(velocity) ~= "Vector3" then
			return
		end
		local sp = SpeciesConfig.get(SpeciesManager.getSpecies(player))
		if not sp.canDropPoop then
			return
		end

		local drop = Instance.new("Part")
		drop.Name = "Dropping"
		drop.Shape = Enum.PartType.Ball
		drop.Size = Vector3.new(0.6, 0.6, 0.6)
		drop.Color = Color3.fromRGB(246, 246, 240)
		drop.Material = Enum.Material.SmoothPlastic
		drop.Anchored = true
		drop.CanCollide = false
		drop.CFrame = CFrame.new(origin)
		drop.Parent = Workspace

		table.insert(activeDroppings, {
			owner = player,
			part = drop,
			state = {
				position = { x = origin.X, y = origin.Y, z = origin.Z },
				velocity = { x = velocity.X, y = velocity.Y, z = velocity.Z },
				age = 0,
			},
		})
	end
)

remotes[Protocol.EVENTS.Vocalize].OnServerEvent:Connect(function(player: Player)
	local root = SpeciesManager.getRoot(player)
	if not root then
		return
	end
	local sp = SpeciesConfig.get(SpeciesManager.getSpecies(player))
	local call = sp.vocalCalls[math.random(1, #sp.vocalCalls)]
	broadcastFeedback("Vocalize", root.Position, `{sp.displayName}: "{call}"`)
	-- Loud calls near humans catch their attention
	NPCManager.alertHumansNear(root.Position, 35, 6, 4, sp.id)
end)

remotes[Protocol.EVENTS.InteractFood].OnServerEvent:Connect(
	function(player: Player, action: any, foodUid: any)
		if typeof(action) ~= "string" then
			return
		end
		local root = SpeciesManager.getRoot(player)
		if not root then
			return
		end

		if action == "Release" then
			WorldManager.removeCarrier(player)
			SpeciesManager.setCarryMass(player, 0)
			return
		end

		if typeof(foodUid) ~= "string" then
			return
		end
		local item = WorldManager.getFoodByUid(foodUid)
		if not item or not item.part.Parent then
			return
		end
		if (item.part.Position - root.Position).Magnitude > 14 then
			return
		end

		if action == "Grab" then
			local ok, isCoop, massPerCarrier =
				WorldManager.attachCarrier(player, foodUid, SpeciesManager.getSpecies)
			if ok then
				SpeciesManager.setCarryMass(player, massPerCarrier)
				WorldManager.addDistrictHeat(item.district, 8)
				NPCManager.alertHumansNear(
					root.Position,
					40,
					22,
					5,
					SpeciesManager.getSpecies(player)
				)
				if item.district == "CafePlaza" or item.foodId == "Sandwich" then
					grantAchievement(player, "GrandTheftSandwich")
				end
				if isCoop then
					for _, c in item.carriers do
						grantAchievement(c, "HeistCrew")
					end
				end
			end
		elseif action == "Eat" then
			local ok, nutrition, staminaRestore = WorldManager.consumeFood(foodUid)
			if ok then
				local prog = getProgress(player)
				prog.hunger = math.min(100, prog.hunger + nutrition)
				WorldManager.removeCarrier(player)
				SpeciesManager.setCarryMass(player, 0)
				remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(
					player,
					prog.hunger,
					prog.score,
					staminaRestore
				)
				broadcastFeedback("Eat", root.Position, nil)
			end
		end
	end
)

remotes[Protocol.EVENTS.InteractContainer].OnServerEvent:Connect(
	function(player: Player, container: unknown)
		if typeof(container) ~= "Instance" then
			return
		end
		local inst = container :: Instance
		if not inst:IsA("BasePart") then
			return
		end
		local root = SpeciesManager.getRoot(player)
		if not root or (inst.Position - root.Position).Magnitude > 14 then
			return
		end
		local sp = SpeciesConfig.get(SpeciesManager.getSpecies(player))
		if not sp.ground.canOpenContainers then
			broadcastFeedback(
				"Info",
				root.Position,
				"Only Raccoons or Crows can open this container!"
			)
			return
		end
		if WorldManager.openContainer(inst) then
			broadcastFeedback(
				"ContainerOpen",
				inst.Position,
				`{sp.displayName} raided the {inst.Name}!`
			)
			NPCManager.alertHumansNear(inst.Position, 50, 25, 0, sp.id)
		end
	end
)

remotes[Protocol.EVENTS.BuildNest].OnServerEvent:Connect(function(player: Player)
	local root = SpeciesManager.getRoot(player)
	if not root then
		return
	end
	local sp = SpeciesConfig.get(SpeciesManager.getSpecies(player))
	if not sp.isFlyer then
		return
	end
	WorldManager.placeNest(root.Position - Vector3.new(0, 1.2, 0), player.Name)
	WorldManager.addDistrictHeat("CafePlaza", 5)
	broadcastFeedback("NestBuilt", root.Position, `{player.DisplayName} built a nest!`)
end)

remotes[Protocol.EVENTS.ReportGlassBonk].OnServerEvent:Connect(
	function(player: Player, hitPart: unknown, impactPos: unknown)
		if typeof(impactPos) ~= "Vector3" then
			return
		end
		local pos = impactPos :: Vector3
		local prog = getProgress(player)
		prog.glassBonks += 1
		broadcastFeedback("GlassBonk", pos, "BONK!")
		if prog.glassBonks >= 3 then
			grantAchievement(player, "GlaziersBestCustomer")
		end
		if typeof(hitPart) == "Instance" then
			local inst = hitPart :: Instance
			if inst:IsA("BasePart") then
				local teamIdx = inst:GetAttribute("GlassTeamIdx")
				if typeof(teamIdx) == "number" then
					NPCManager.notifyGlassTeamHit(teamIdx)
				end
			end
		end
	end
)

remotes[Protocol.EVENTS.ReportPerch].OnServerEvent:Connect(
	function(player: Player, surfaceKind: any)
		if surfaceKind == "Wire" then
			grantAchievement(player, "WireMaster")
		end
	end
)

remotes[Protocol.EVENTS.ReportPipeGate].OnServerEvent:Connect(
	function(player: Player, gateIndex: any)
		if typeof(gateIndex) ~= "number" then
			return
		end
		local prog = getProgress(player)
		if gateIndex == prog.lastPipeGate + 1 then
			prog.pipeStreak += 1
			prog.lastPipeGate = gateIndex
			if prog.pipeStreak >= 10 then
				grantAchievement(player, "FlappyBird")
			end
		elseif gateIndex == 1 then
			prog.pipeStreak = 1
			prog.lastPipeGate = 1
		end
	end
)

remotes[Protocol.EVENTS.MountBird].OnServerEvent:Connect(function(player: Player, targetUserId: any)
	if typeof(targetUserId) ~= "number" then
		return
	end
	local carrier = Players:GetPlayerByUserId(targetUserId)
	if not carrier then
		return
	end
	if SpeciesManager.mountRiderOnBird(player, carrier) then
		grantAchievement(player, "AirborneCavalry")
		local root = SpeciesManager.getRoot(carrier)
		if root then
			broadcastFeedback("MountBird", root.Position, "AIRBORNE SQUIRREL CAVALRY!")
		end
	end
end)

remotes[Protocol.EVENTS.DismountBird].OnServerEvent:Connect(function(player: Player)
	SpeciesManager.dismountRider(player)
end)

remotes[Protocol.EVENTS.HawkStrike].OnServerEvent:Connect(function(player: Player, preyUserId: any)
	if SpeciesManager.getSpecies(player) ~= "Hawk" or typeof(preyUserId) ~= "number" then
		return
	end
	local prey = Players:GetPlayerByUserId(preyUserId)
	if not prey or prey == player then
		return
	end
	local hawkRoot = SpeciesManager.getRoot(player)
	local preyRoot = SpeciesManager.getRoot(prey)
	if not hawkRoot or not preyRoot then
		return
	end
	if (hawkRoot.Position - preyRoot.Position).Magnitude <= 10 then
		WorldManager.removeCarrier(prey)
		SpeciesManager.setCarryMass(prey, 0)
		local prog = getProgress(player)
		prog.score += 100
		prog.hunger = math.min(100, prog.hunger + 35)
		remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(player, prog.hunger, prog.score, 25)
		broadcastFeedback(
			"HawkStrike",
			preyRoot.Position,
			`{player.DisplayName} (Hawk) swooped on {prey.DisplayName}!`
		)
	end
end)

-- 4. Player lifecycle
Players.PlayerAdded:Connect(function(player: Player)
	getProgress(player)
	-- Spawn every newcomer as a Pigeon on a safe park perch/ground
	local ok, msg = SpeciesManager.spawnPlayerAs(player, "Pigeon", cityData)
	task.defer(function()
		remotes[Protocol.EVENTS.SpeciesAssigned]:FireClient(
			player,
			ok,
			SpeciesManager.getSpecies(player),
			msg
		)
	end)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	WorldManager.removeCarrier(player)
	SpeciesManager.cleanupPlayer(player)
	playerProgress[player] = nil
end)

-- 5. Main Server Simulation Loop
local broadcastAccum = 0
local hungerAccum = 0
local simTime = 0

RunService.Heartbeat:Connect(function(dt: number)
	simTime += dt
	WorldManager.step(dt, SpeciesManager.getRoot, SpeciesManager.getSpecies)
	NPCManager.step(dt)

	-- Step ballistic droppings
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	for i = #activeDroppings, 1, -1 do
		local d = activeDroppings[i]
		local wind = WindField.sample(d.state.position, simTime, baseWind, cityData.windVolumes)
		local prevPos = Vector3.new(d.state.position.x, d.state.position.y, d.state.position.z)
		d.state = Ballistics.stepDropping(d.state, wind, dt)
		local nextPos = Vector3.new(d.state.position.x, d.state.position.y, d.state.position.z)
		d.part.CFrame = CFrame.new(nextPos)

		local hit = Workspace:Raycast(prevPos, nextPos - prevPos, rayParams)
		if hit or d.state.age > 8 then
			if hit and hit.Instance then
				local targetKind = (
					hit.Instance:GetAttribute("TargetKind") or "Ground"
				) :: Ballistics.TargetKind
				local pts, heat = Ballistics.getTargetReward(targetKind)
				local district = (
					hit.Instance:GetAttribute("District") or "MainStreet"
				) :: DistrictId
				if pts > 0 and d.owner.Parent == Players then
					local prog = getProgress(d.owner)
					prog.score += pts
					remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(
						d.owner,
						prog.hunger,
						prog.score,
						0
					)
					WorldManager.addDistrictHeat(district, heat)
					if targetKind == "MovingCar" or targetKind == "Pedestrian" then
						grantAchievement(d.owner, "PrecisionBomber")
					end
					if hit.Instance:GetAttribute("CarAlarm") == true then
						broadcastFeedback(
							"CarAlarm",
							hit.Position,
							"BEEP! BEEP! Car alarm triggered!"
						)
					else
						broadcastFeedback(
							"PoopHit",
							hit.Position,
							`+{pts} Direct hit ({targetKind})!`
						)
					end
				end
			end
			d.part:Destroy()
			table.remove(activeDroppings, i)
		end
	end

	-- Gradual hunger drain
	hungerAccum += dt
	if hungerAccum >= 3.0 then
		hungerAccum = 0
		for _, plr in Players:GetPlayers() do
			local prog = getProgress(plr)
			prog.hunger = math.max(0, prog.hunger - 1.2)
			remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(plr, prog.hunger, prog.score, 0)
		end
	end

	-- Periodic world-state snapshot (district heat, hawk slots, wind volumes)
	broadcastAccum += dt
	if broadcastAccum >= 1.0 then
		broadcastAccum = 0
		remotes[Protocol.EVENTS.WorldStateUpdate]:FireAllClients({
			citySeed = cityData.seed,
			districts = WorldManager.getDistrictSnapshot(),
			slots = SpeciesManager.getSlotSummary(),
			windVolumes = cityData.windVolumes,
			baseWind = baseWind,
			simTime = simTime,
		})
	end
end)
