--!strict

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AttentionLogic = require(ReplicatedStorage.Shared.Simulation.AttentionLogic)
local CarryLogic = require(ReplicatedStorage.Shared.Simulation.CarryLogic)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)
local WorldConfig = require(ReplicatedStorage.Shared.Config.WorldConfig)
local CityBuilder = require(script.Parent.CityBuilder)
local PropModels = require(script.Parent.Models.PropModels)

export type DistrictId = WorldConfig.DistrictId
export type FoodId = FoodConfig.FoodId
export type SpeciesId = SpeciesConfig.SpeciesId

export type ActiveFood = {
	id: string,
	foodId: FoodId,
	part: Part,
	portionsLeft: number,
	district: DistrictId,
	carriers: { Player },
	isHumanFood: boolean,
	theftClaimed: boolean,
	questOwnerUserId: number?,
	npcRatCarrierId: number?,
	npcRatCarrierRoot: BasePart?,
}

export type SpawnFoodOpts = {
	isHumanFood: boolean?,
	questOwnerUserId: number?,
}

local WorldManager = {}

local activeFoods: { [string]: ActiveFood } = {}
local districts: { [DistrictId]: AttentionLogic.DistrictAttention } = {}
local foodCounter = 0
local cityData: CityBuilder.CityData? = nil
local foodFolder: Folder? = nil
local nestFolder: Folder? = nil

function WorldManager.setupCollisionGroups()
	local groups = {
		"SmallBird",
		"LargeBird",
		"SquirrelHull",
		"LargeAnimal",
		"RatHull",
		"GlassPane",
		"SewerGrate",
		"FoliageZone",
		"HumanNPC",
		"FoodProp",
	}
	for _, g in groups do
		if not PhysicsService:IsCollisionGroupRegistered(g) then
			PhysicsService:RegisterCollisionGroup(g)
		end
	end

	-- Rats slip straight through storm drains & sewer grates; larger animals and birds cannot
	PhysicsService:CollisionGroupSetCollidable("RatHull", "SewerGrate", false)
	PhysicsService:CollisionGroupSetCollidable("SmallBird", "SewerGrate", true)
	PhysicsService:CollisionGroupSetCollidable("LargeBird", "SewerGrate", true)
	PhysicsService:CollisionGroupSetCollidable("SquirrelHull", "SewerGrate", true)
	PhysicsService:CollisionGroupSetCollidable("LargeAnimal", "SewerGrate", true)

	-- Tree branch foliage is a Squirrel and Small Bird (Pigeon, Crow) only sanctuary!
	-- Hawks, Raccoons, Humans, and terrestrial predators are blocked by dense canopy.
	PhysicsService:CollisionGroupSetCollidable("SmallBird", "FoliageZone", false)
	PhysicsService:CollisionGroupSetCollidable("SquirrelHull", "FoliageZone", false)
	PhysicsService:CollisionGroupSetCollidable("LargeBird", "FoliageZone", true)
	PhysicsService:CollisionGroupSetCollidable("LargeAnimal", "FoliageZone", true)
	PhysicsService:CollisionGroupSetCollidable("RatHull", "FoliageZone", true)
	PhysicsService:CollisionGroupSetCollidable("HumanNPC", "FoliageZone", true)

	-- Animals don't violently launch food props on brush
	PhysicsService:CollisionGroupSetCollidable("SmallBird", "FoodProp", false)
	PhysicsService:CollisionGroupSetCollidable("LargeBird", "FoodProp", false)
	PhysicsService:CollisionGroupSetCollidable("SquirrelHull", "FoodProp", false)
	PhysicsService:CollisionGroupSetCollidable("LargeAnimal", "FoodProp", false)
	PhysicsService:CollisionGroupSetCollidable("RatHull", "FoodProp", false)
end

function WorldManager.init(data: CityBuilder.CityData)
	cityData = data
	for _, districtId in WorldConfig.DISTRICTS do
		districts[districtId] = AttentionLogic.newDistrict(districtId)
	end

	local existingFood = Workspace:FindFirstChild("WorldFood")
	if existingFood then
		existingFood:Destroy()
	end
	local ff = Instance.new("Folder")
	ff.Name = "WorldFood"
	ff.Parent = Workspace
	foodFolder = ff

	local existingNests = Workspace:FindFirstChild("PlayerNests")
	if existingNests then
		existingNests:Destroy()
	end
	local nf = Instance.new("Folder")
	nf.Name = "PlayerNests"
	nf.Parent = Workspace
	nestFolder = nf

	for _, spawn in data.foodSpawns do
		WorldManager.spawnFood(spawn.kind :: FoodId, spawn.position, spawn.district)
	end
end

function WorldManager.spawnFood(
	foodId: FoodId,
	position: Vector3,
	district: DistrictId,
	opts: SpawnFoodOpts?
): ActiveFood?
	local def = FoodConfig.get(foodId)
	if not def or not foodFolder then
		return nil
	end

	foodCounter += 1
	local uid = `Food_{foodCounter}`

	local isHumanFood = if opts and opts.isHumanFood ~= nil
		then opts.isHumanFood
		else (
			district == "CafePlaza"
			or foodId == "Sandwich"
			or foodId == "HotDog"
			or foodId == "WholePizza"
			or foodId == "BagOfChips"
			or foodId == "ShinyKey"
		)
	local questOwner = if opts then opts.questOwnerUserId else nil

	local part = Instance.new("Part")
	part.Name = uid
	part.Size = Vector3.new(def.size.x, def.size.y, def.size.z)
	part.CFrame = CFrame.new(position)
	part.Color = Color3.fromRGB(def.color.r, def.color.g, def.color.b)
	part.Material = if def.isShiny then Enum.Material.Metal else Enum.Material.SmoothPlastic
	part.Reflectance = if def.isShiny then 0.55 else 0
	part.Anchored = false
	part.CanCollide = true
	part.Transparency = 1
	part.CollisionGroup = "FoodProp"
	part:SetAttribute("FoodUid", uid)
	part:SetAttribute("FoodId", foodId)
	part:SetAttribute("District", district)
	part:SetAttribute("Portions", def.portions)
	part:SetAttribute("IsHumanFood", isHumanFood)
	PropModels.decorateFood(part, foodId)
	if questOwner ~= nil then
		PropModels.addQuestStashGlow(part, questOwner)
	end
	part.Parent = foodFolder

	local entry: ActiveFood = {
		id = uid,
		foodId = foodId,
		part = part,
		portionsLeft = def.portions,
		district = district,
		carriers = {},
		isHumanFood = isHumanFood,
		theftClaimed = false,
		questOwnerUserId = questOwner,
		npcRatCarrierId = nil,
		npcRatCarrierRoot = nil,
	}
	activeFoods[uid] = entry
	return entry
end

function WorldManager.claimFoodForNPCRat(uid: string, ratId: number, ratRoot: BasePart): boolean
	local item = activeFoods[uid]
	if not item or not item.part.Parent or #item.carriers > 0 or item.npcRatCarrierId ~= nil then
		return false
	end
	item.npcRatCarrierId = ratId
	item.npcRatCarrierRoot = ratRoot
	item.part:SetAttribute("CarriedByNPCRat", ratId)
	return true
end

function WorldManager.releaseFoodFromNPCRat(uid: string, dropPosition: Vector3?)
	local item = activeFoods[uid]
	if not item then
		return
	end
	item.npcRatCarrierId = nil
	item.npcRatCarrierRoot = nil
	item.part:SetAttribute("CarriedByNPCRat", nil)
	if item.part.Parent then
		item.part.Anchored = false
		if dropPosition then
			item.part.CFrame = CFrame.new(dropPosition)
		end
	end
end

function WorldManager.takeFoodFromNPCRat(uid: string): number?
	local item = activeFoods[uid]
	if not item or item.npcRatCarrierId == nil then
		return nil
	end
	local ratId = item.npcRatCarrierId
	item.npcRatCarrierId = nil
	item.npcRatCarrierRoot = nil
	if item.part.Parent then
		item.part:SetAttribute("CarriedByNPCRat", nil)
		item.part.Anchored = false
	end
	return ratId
end

function WorldManager.getFoodByUid(uid: string): ActiveFood?
	return activeFoods[uid]
end

function WorldManager.getAllFoods(): { [string]: ActiveFood }
	return activeFoods
end

function WorldManager.removeCarrier(player: Player)
	for _, item in activeFoods do
		for idx, carrier in item.carriers do
			if carrier == player then
				table.remove(item.carriers, idx)
				break
			end
		end
	end
end

function WorldManager.attachCarrier(
	player: Player,
	uid: string,
	getPlayerSpecies: (Player) -> SpeciesId
): (boolean, boolean, number)
	local item = activeFoods[uid]
	if not item or not item.part.Parent then
		return false, false, 0
	end
	local def = FoodConfig.get(item.foodId)
	if #item.carriers >= def.maxCarriers then
		return false, false, 0
	end
	for _, c in item.carriers do
		if c == player then
			return true, #item.carriers >= 2, def.mass / #item.carriers
		end
	end

	WorldManager.removeCarrier(player)
	table.insert(item.carriers, player)

	local specs: { SpeciesConfig.SpeciesDef } = {}
	for _, c in item.carriers do
		table.insert(specs, SpeciesConfig.get(getPlayerSpecies(c)))
	end
	local eval = CarryLogic.evaluateCooperativeLift(def, specs)
	local isCooperative = #item.carriers >= 2 and eval.canLift
	return true, isCooperative, eval.massPerCarrier
end

function WorldManager.consumeFood(uid: string): (boolean, number, number)
	local item = activeFoods[uid]
	if not item then
		return false, 0, 0
	end
	local def = FoodConfig.get(item.foodId)
	if not def.isEdible then
		return false, 0, 0
	end
	item.portionsLeft -= 1
	item.part:SetAttribute("Portions", item.portionsLeft)
	if item.portionsLeft <= 0 then
		item.part:Destroy()
		activeFoods[uid] = nil
	else
		PropModels.updateFoodPortions(item.part, item.portionsLeft)
	end
	return true, def.nutrition, def.staminaRestore
end

function WorldManager.openContainer(container: BasePart): boolean
	if container:GetAttribute("IsOpen") == true then
		return false
	end
	container:SetAttribute("IsOpen", true)
	if container:GetAttribute("ContainerKind") == "Dumpster" then
		container.Color = Color3.fromRGB(92, 134, 96)
	end
	PropModels.decorateOpenedContainer(container)

	local district = (container:GetAttribute("District") or "AlleyYard") :: DistrictId
	local kind = container:GetAttribute("ContainerKind")
	local basePos = container.Position + Vector3.new(0, container.Size.Y / 2 + 2.5, 0)

	if kind == "Dumpster" then
		WorldManager.spawnFood("WholePizza", basePos + Vector3.new(2, 0, 0), district)
		WorldManager.spawnFood("Sandwich", basePos + Vector3.new(-2, 0, 1), district)
		WorldManager.spawnFood("FrenchFry", basePos + Vector3.new(0, 0, -2), district)
	else
		WorldManager.spawnFood("Sandwich", basePos + Vector3.new(1.5, 0, 0), district)
		WorldManager.spawnFood("BagOfChips", basePos + Vector3.new(-1.5, 0, 0), district)
	end

	WorldManager.addDistrictHeat(district, 16)
	return true
end

function WorldManager.placeNest(position: Vector3, ownerName: string)
	if not nestFolder then
		return
	end
	PropModels.buildNest(nestFolder, position, ownerName)
end

function WorldManager.addDistrictHeat(district: DistrictId, delta: number)
	local state = districts[district]
	if not state then
		return
	end
	local prevDeterrents = state.deterrentsActive
	AttentionLogic.addDistrictHeat(state, delta)
	if state.deterrentsActive ~= prevDeterrents then
		WorldManager.syncDeterrents(district, state.deterrentsActive)
	end
end

function WorldManager.syncDeterrents(district: DistrictId, active: boolean)
	if not cityData then
		return
	end
	local list = cityData.deterrentGroups[district]
	if not list then
		return
	end
	for _, spike in list do
		spike.Transparency = if active then 0 else 1
		spike.CanCollide = active
		spike:SetAttribute("Active", active)
	end
end

function WorldManager.step(
	dt: number,
	getPlayerRoot: (Player) -> BasePart?,
	getPlayerSpecies: (Player) -> SpeciesId
)
	-- Decay district heat
	for districtId, state in districts do
		local prev = state.deterrentsActive
		AttentionLogic.decayDistrictHeat(state, dt)
		if state.deterrentsActive ~= prev then
			WorldManager.syncDeterrents(districtId, state.deterrentsActive)
		end
	end

	-- Move carried food items smoothly between their carriers
	for uid, item in activeFoods do
		if not item.part.Parent then
			activeFoods[uid] = nil
			continue
		end
		if #item.carriers > 0 then
			local sumPos = Vector3.zero
			local validCarriers = 0
			local specs: { SpeciesConfig.SpeciesDef } = {}
			for i = #item.carriers, 1, -1 do
				local plr = item.carriers[i]
				local root = getPlayerRoot(plr)
				if root and root.Parent then
					sumPos += root.Position
					validCarriers += 1
					table.insert(specs, SpeciesConfig.get(getPlayerSpecies(plr)))
				else
					table.remove(item.carriers, i)
				end
			end

			if validCarriers > 0 then
				local def = FoodConfig.get(item.foodId)
				local eval = CarryLogic.evaluateCooperativeLift(def, specs)
				local avgPos = sumPos / validCarriers
				local targetY = if eval.canLift
					then avgPos.Y - 1.6
					else math.min(avgPos.Y - 1.2, 2.0)
				local targetPos = Vector3.new(avgPos.X, targetY, avgPos.Z)
				item.part.Anchored = true
				item.part.CFrame =
					item.part.CFrame:Lerp(CFrame.new(targetPos), math.min(1, dt * 12))
			else
				item.part.Anchored = false
			end
		elseif item.npcRatCarrierRoot ~= nil then
			local ratRoot = item.npcRatCarrierRoot
			if ratRoot and ratRoot.Parent and ratRoot:GetAttribute("RatAlive") == true then
				-- Hold stolen food visibly right in front of the fleeing NPC Rat's jaws!
				local mouthCF = ratRoot.CFrame * CFrame.new(0, 0.52, -1.22)
				item.part.Anchored = true
				item.part.CFrame = item.part.CFrame:Lerp(mouthCF, math.min(1, dt * 20))
			else
				item.npcRatCarrierId = nil
				item.npcRatCarrierRoot = nil
				item.part:SetAttribute("CarriedByNPCRat", nil)
				item.part.Anchored = false
			end
		else
			item.part.Anchored = false
		end
	end

	-- Respawn food if world runs low
	if cityData then
		local count = 0
		for _ in activeFoods do
			count += 1
		end
		if count < 36 then
			local spawn = cityData.foodSpawns[math.random(1, #cityData.foodSpawns)]
			WorldManager.spawnFood(
				spawn.kind :: FoodId,
				spawn.position + Vector3.new(0, 1.5, 0),
				spawn.district
			)
		end
	end
end

function WorldManager.getDistrictSnapshot(): {
	[string]: { score: number, tier: number, label: string, deterrents: boolean },
}
	local snap: { [string]: { score: number, tier: number, label: string, deterrents: boolean } } =
		{}
	for id, st in districts do
		snap[id] = {
			score = math.floor(st.score + 0.5),
			tier = st.tier,
			label = st.tierLabel,
			deterrents = st.deterrentsActive,
		}
	end
	return snap
end

return WorldManager
