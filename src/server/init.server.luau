--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Ballistics = require(ReplicatedStorage.Shared.Simulation.Ballistics)
local CityLayout = require(ReplicatedStorage.Shared.Simulation.CityLayout)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local Protocol = require(ReplicatedStorage.Shared.Net.Protocol)
local RatNPCAI = require(ReplicatedStorage.Shared.Simulation.RatNPCAI)
local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)
local TheftLogic = require(ReplicatedStorage.Shared.Simulation.TheftLogic)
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

-- Per-player progression / achievement / totem stash state
type ActiveStashQuest = {
	title: string,
	rumorText: string,
	targetPos: Vector3,
	uids: { [string]: boolean },
	totalItems: number,
	remaining: number,
	completionBonus: number,
}

type PlayerProgress = {
	unlocked: { [AchievementId]: boolean },
	glassBonks: number,
	lastPipeGate: number,
	pipeStreak: number,
	hunger: number,
	score: number,
	questNonce: number,
	activeStash: ActiveStashQuest?,
}
local playerProgress: { [Player]: PlayerProgress } = {}

local function getProgress(player: Player): PlayerProgress
	local existing = playerProgress[player]
	if existing then
		return existing
	end
	local created: PlayerProgress = {
		unlocked = {},
		glassBonks = 0,
		lastPipeGate = 0,
		pipeStreak = 0,
		hunger = 100,
		score = 0,
		questNonce = 0,
		activeStash = nil,
	}
	playerProgress[player] = created
	return created
end

local function syncQuestHUD(player: Player)
	local prog = getProgress(player)
	local q = prog.activeStash
	if q then
		remotes[Protocol.EVENTS.QuestUpdate]:FireClient(player, {
			active = true,
			title = q.title,
			rumorText = q.rumorText,
			targetPos = q.targetPos,
			totalItems = q.totalItems,
			remaining = q.remaining,
			bonus = q.completionBonus,
		})
	else
		remotes[Protocol.EVENTS.QuestUpdate]:FireClient(player, {
			active = false,
		})
	end
end

NPCManager.init(
	cityData,
	broadcastFeedback,
	function(
		victim: Player,
		predKind: "Cat" | "Dog",
		predPos: Vector3,
		knockbackVel: Vector3,
		hungerLoss: number,
		staminaLoss: number
	)
		if victim.Parent ~= Players then
			return
		end
		local victimRoot = SpeciesManager.getRoot(victim)
		if not victimRoot or (victimRoot.Position - predPos).Magnitude > 14 then
			return
		end
		local prog = getProgress(victim)
		prog.hunger = math.max(5, prog.hunger - hungerLoss)
		remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(victim, prog.hunger, prog.score, 0)
		remotes[Protocol.EVENTS.PredatorAttackHit]:FireClient(
			victim,
			predKind,
			predPos,
			knockbackVel,
			staminaLoss
		)
	end
)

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

local function districtAtWorldXZ(x: number, z: number): DistrictId
	local gx, gz = CityLayout.worldToChunk(x, z)
	local kind = CityLayout.getInfiniteBlockKind(cityData.seed, gx, gz)
	if kind == "GrandPark" then
		return "CentralPark"
	elseif kind == "CafeQuarter" then
		return "CafePlaza"
	elseif kind == "IndustrialAlley" then
		return "AlleyYard"
	elseif kind == "GlazingShowroom" then
		return "GlassDistrict"
	end
	return "MainStreet"
end

local function awardFoodTheftIfUnclaimed(
	player: Player,
	item: WorldManager.ActiveFood,
	rootPos: Vector3
)
	if item.theftClaimed then
		return
	end
	item.theftClaimed = true

	local prog = getProgress(player)
	local def = FoodConfig.get(item.foodId)
	local sp = SpeciesConfig.get(SpeciesManager.getSpecies(player))
	local humanDist = NPCManager.getNearestHumanDistance(item.part.Position)
	local stash = prog.activeStash
	local inActiveStash = stash ~= nil and stash.uids[item.id] == true
	local isStashItem = inActiveStash or (item.questOwnerUserId == player.UserId)

	local res =
		TheftLogic.computeTheftScore(def, humanDist, item.isHumanFood, isStashItem, sp.id == "Crow")
	prog.score += res.points
	WorldManager.addDistrictHeat(item.district, if res.isHotHumanTheft then 14 else 6)
	if res.isHotHumanTheft then
		NPCManager.alertHumansNear(item.part.Position, 46, 30, 8, sp.id)
	end
	broadcastFeedback("FoodTheft", item.part.Position, res.headline)

	if isStashItem then
		grantAchievement(player, "InsiderTrading")
	end

	if stash and inActiveStash then
		stash.uids[item.id] = nil
		stash.remaining = math.max(0, stash.remaining - 1)
		if stash.remaining <= 0 then
			prog.score += stash.completionBonus
			local bonusPts = stash.completionBonus
			local doneTitle = stash.title
			prog.activeStash = nil
			broadcastFeedback(
				"QuestComplete",
				rootPos,
				`STASH RAID COMPLETE! +{bonusPts} Bonus ({doneTitle})!`
			)
		end
		syncQuestHUD(player)
	end

	if prog.score >= 1000 then
		grantAchievement(player, "PublicEnemy")
	end
	remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(player, prog.hunger, prog.score, 0)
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
remotes[Protocol.EVENTS.SyncTransform].OnServerEvent:Connect(function(player: Player, cf: unknown)
	if typeof(cf) ~= "CFrame" then
		return
	end
	SpeciesManager.applyClientTransform(player, cf)
end)

remotes[Protocol.EVENTS.RequestSpecies].OnServerEvent:Connect(
	function(player: Player, requested: any)
		if typeof(requested) ~= "string" or not SpeciesConfig.isValid(requested) then
			return
		end
		local speciesId = requested :: SpeciesId
		WorldManager.removeCarrier(player)
		local prog = getProgress(player)
		prog.activeStash = nil
		local ok, msg = SpeciesManager.spawnPlayerAs(player, speciesId, cityData)
		remotes[Protocol.EVENTS.SpeciesAssigned]:FireClient(
			player,
			ok,
			SpeciesManager.getSpecies(player),
			msg
		)
		syncQuestHUD(player)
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
	-- Loud calls right up close can startle humans into dropping their snack!
	NPCManager.alertHumansNear(root.Position, 35, 18, 10, sp.id)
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
		if (item.part.Position - root.Position).Magnitude > 16 then
			return
		end

		local function checkRatReStealBonus()
			local stolenRatId = WorldManager.takeFoodFromNPCRat(foodUid)
			if stolenRatId ~= nil then
				NPCManager.onRatLootStolenByPlayer(stolenRatId, root.Position)
				local prog = getProgress(player)
				prog.score += RatNPCAI.RESTEAL_BONUS_POINTS
				grantAchievement(player, "HonorAmongThieves")
				if prog.score >= 1000 then
					grantAchievement(player, "PublicEnemy")
				end
				remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(
					player,
					prog.hunger,
					prog.score,
					12
				)
				broadcastFeedback(
					"FoodTheft",
					root.Position,
					`+{RatNPCAI.RESTEAL_BONUS_POINTS} RE-STOLEN FROM RAT THIEF!`
				)
			end
		end

		if action == "Grab" then
			checkRatReStealBonus()
			local ok, isCoop, massPerCarrier =
				WorldManager.attachCarrier(player, foodUid, SpeciesManager.getSpecies)
			if ok then
				SpeciesManager.setCarryMass(player, massPerCarrier)
				awardFoodTheftIfUnclaimed(player, item, root.Position)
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
			checkRatReStealBonus()
			local foodDef = FoodConfig.get(item.foodId)
			if foodDef.isEdible then
				awardFoodTheftIfUnclaimed(player, item, root.Position)
			end
			local ok, nutrition, staminaRestore = WorldManager.consumeFood(foodUid)
			if ok then
				local prog = getProgress(player)
				local eatBonus = TheftLogic.computeEatBonus(foodDef)
				prog.hunger = math.min(100, prog.hunger + nutrition)
				prog.score += eatBonus
				if prog.score >= 1000 then
					grantAchievement(player, "PublicEnemy")
				end
				WorldManager.removeCarrier(player)
				SpeciesManager.setCarryMass(player, 0)
				remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(
					player,
					prog.hunger,
					prog.score,
					staminaRestore
				)
				broadcastFeedback(
					"Eat",
					root.Position,
					`+{eatBonus} Devoured {foodDef.displayName}!`
				)
			end
		end
	end
)

remotes[Protocol.EVENTS.InteractTotem].OnServerEvent:Connect(
	function(player: Player, totemInst: unknown)
		if typeof(totemInst) ~= "Instance" then
			return
		end
		local inst = totemInst :: Instance
		if not inst:IsA("BasePart") or inst:GetAttribute("IsTotem") ~= true then
			return
		end
		local root = SpeciesManager.getRoot(player)
		if not root or (inst.Position - root.Position).Magnitude > 18 then
			return
		end

		local totemSpAttr = inst:GetAttribute("TotemSpecies")
		if typeof(totemSpAttr) ~= "string" or not SpeciesConfig.isValid(totemSpAttr) then
			return
		end
		local totemSpecies = totemSpAttr :: SpeciesId
		local playerSpecies = SpeciesManager.getSpecies(player)

		local canUse, msg = TheftLogic.canUseTotem(playerSpecies, totemSpecies)
		if not canUse then
			remotes[Protocol.EVENTS.FeedbackEvent]:FireClient(
				player,
				"TotemDenied",
				inst.Position,
				msg
			)
			return
		end

		local prog = getProgress(player)
		prog.questNonce += 1
		local offer = TheftLogic.generateStashOffer(playerSpecies, {
			x = inst.Position.X,
			y = inst.Position.Y,
			z = inst.Position.Z,
		}, prog.questNonce)

		local gY =
			CityLayout.getInfiniteGroundY(cityData.seed, offer.targetPos.x, offer.targetPos.z)
		local targetDistrict = districtAtWorldXZ(offer.targetPos.x, offer.targetPos.z)
		local centerPos = Vector3.new(offer.targetPos.x, gY + 1.8, offer.targetPos.z)

		local uids: { [string]: boolean } = {}
		local spawnedCount = 0
		for i, foodId in offer.items do
			local ang = (i - 1) * (math.pi * 2 / math.max(1, #offer.items))
			local rad = 3.2
			local itemPos = centerPos + Vector3.new(math.cos(ang) * rad, 0, math.sin(ang) * rad)
			local spawned = WorldManager.spawnFood(foodId, itemPos, targetDistrict, {
				isHumanFood = true,
				questOwnerUserId = player.UserId,
			})
			if spawned then
				uids[spawned.id] = true
				spawnedCount += 1
			end
		end

		if spawnedCount > 0 then
			prog.activeStash = {
				title = offer.title,
				rumorText = offer.rumorText,
				targetPos = centerPos,
				uids = uids,
				totalItems = spawnedCount,
				remaining = spawnedCount,
				completionBonus = offer.completionBonus,
			}
			syncQuestHUD(player)
			local totemDef = TheftLogic.getTotemDef(playerSpecies)
			remotes[Protocol.EVENTS.FeedbackEvent]:FireClient(
				player,
				"TotemTipOff",
				inst.Position,
				`{totemDef.totemName}: "{offer.rumorText}"`
			)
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

remotes[Protocol.EVENTS.HawkEatRat].OnServerEvent:Connect(function(player: Player, ratId: unknown)
	if SpeciesManager.getSpecies(player) ~= "Hawk" or typeof(ratId) ~= "number" then
		return
	end
	local hawkRoot = SpeciesManager.getRoot(player)
	if not hawkRoot then
		return
	end
	local ok, pts, droppedLootName = NPCManager.tryHawkEatRat(ratId, hawkRoot.Position)
	if ok then
		local prog = getProgress(player)
		prog.score += pts
		prog.hunger = math.min(100, prog.hunger + RatNPCAI.HAWK_EAT_HUNGER)
		grantAchievement(player, "RaptorStrike")
		if prog.score >= 1000 then
			grantAchievement(player, "PublicEnemy")
		end
		remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(
			player,
			prog.hunger,
			prog.score,
			RatNPCAI.HAWK_EAT_STAMINA
		)
		local msg = if droppedLootName ~= nil
			then `+{pts} HAWK CAUGHT THIEF RAT! (Dropped stolen {droppedLootName}!)`
			else `+{pts} HAWK CAUGHT STREET RAT!`
		broadcastFeedback("HawkStrike", hawkRoot.Position, msg)
	end
end)

remotes[Protocol.EVENTS.RaccoonSwipe].OnServerEvent:Connect(function(player: Player)
	local sp = SpeciesConfig.get(SpeciesManager.getSpecies(player))
	if not sp.ground.canFightPredators then
		return
	end
	local root = SpeciesManager.getRoot(player)
	if not root then
		return
	end

	local hits, anyDefeated = NPCManager.handleRaccoonSwipe(player, root.Position)
	if hits == 0 then
		broadcastFeedback("RaccoonSwipe", root.Position, "Raccoon: HISSS-SWIPE!")
	else
		local prog = getProgress(player)
		prog.score += hits * 25 + (if anyDefeated then 60 else 0)
		remotes[Protocol.EVENTS.PlayerStatusUpdate]:FireClient(player, prog.hunger, prog.score, 10)
		if anyDefeated then
			grantAchievement(player, "TrashPandaBrawler")
		end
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
		remotes[Protocol.EVENTS.WorldStateUpdate]:FireClient(player, {
			citySeed = cityData.seed,
			districts = WorldManager.getDistrictSnapshot(),
			slots = SpeciesManager.getSlotSummary(),
			windVolumes = cityData.windVolumes,
			baseWind = baseWind,
			simTime = os.clock(),
		})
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
local streamAccum = 0
local simTime = 0
local lastBroadcastWindEpoch = -1

RunService.Heartbeat:Connect(function(dt: number)
	simTime += dt

	-- Stream unending procedural city chunks smoothly (at most 1 off-tree chunk every 0.16s!)
	streamAccum += dt
	if streamAccum >= 0.16 then
		streamAccum = 0
		local playerPositions: { Vector3 } = {}
		for _, plr in Players:GetPlayers() do
			local root = SpeciesManager.getRoot(plr)
			if root then
				table.insert(playerPositions, root.Position)
			end
		end
		CityBuilder.stepStreaming(playerPositions, function(chunkKey: string, chunkPlan)
			for _, fs in chunkPlan.foodSpawns do
				WorldManager.spawnFood(
					fs.kind :: FoodConfig.FoodId,
					Vector3.new(fs.x, fs.y, fs.z),
					fs.district
				)
			end
			NPCManager.spawnChunkNPCs(chunkKey, chunkPlan)
		end, function(chunkKey: string)
			NPCManager.despawnChunkNPCs(chunkKey)
		end)
	end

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

	-- Periodic world-state snapshot (only resend windVolumes table when chunk epoch actually changes!)
	broadcastAccum += dt
	if broadcastAccum >= 1.0 then
		broadcastAccum = 0
		local curEpoch = (cityData.root:GetAttribute("StreamedChunkEpoch") or 0) :: number
		local includeWinds = (curEpoch ~= lastBroadcastWindEpoch)
		lastBroadcastWindEpoch = curEpoch
		remotes[Protocol.EVENTS.WorldStateUpdate]:FireAllClients({
			citySeed = cityData.seed,
			districts = WorldManager.getDistrictSnapshot(),
			slots = SpeciesManager.getSlotSummary(),
			windVolumes = if includeWinds then cityData.windVolumes else nil,
			baseWind = baseWind,
			simTime = simTime,
		})
	end
end)
