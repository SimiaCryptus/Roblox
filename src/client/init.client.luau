--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Protocol = require(ReplicatedStorage.Shared.Net.Protocol)
local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)
local WindField = require(ReplicatedStorage.Shared.Simulation.WindField)

local AnimalCamera = require(script.Camera.AnimalCamera)
local BirdController = require(script.Controllers.BirdController)
local FeedbackFX = require(script.Effects.FeedbackFX)
local FlightHUD = require(script.UI.FlightHUD)
local GroundController = require(script.Controllers.GroundController)

type SpeciesId = SpeciesConfig.SpeciesId

local localPlayer = Players.LocalPlayer
local remotesFolder = ReplicatedStorage:WaitForChild(Protocol.REMOTES_FOLDER)
local function getRemote(name: string): RemoteEvent
	return remotesFolder:WaitForChild(name) :: RemoteEvent
end

local currentSpecies: SpeciesId = "Pigeon"
local activeBird: BirdController.BirdControllerInstance? = nil
local activeGround: GroundController.GroundControllerInstance? = nil
local carryingFoodUid: string? = nil

local hunger = 100
local score = 0
local windVolumes: { WindField.WindVolume } = {}
local baseWind = { x = 6.0, y = 0.0, z = -3.0 }
local simTime = 0
local syncTransformAccum = 0
local lastSyncedPos = Vector3.new(999999, 999999, 999999)
local lastSyncedLook = Vector3.zAxis

local function flushTransformSync(force: boolean)
	local cf: CFrame? = nil
	if activeBird and activeBird.root.Parent then
		cf = activeBird.simCFrame
	elseif activeGround and activeGround.root.Parent then
		cf = activeGround.simCFrame
	end
	if not cf then
		return
	end
	local moved = (cf.Position - lastSyncedPos).Magnitude > 0.05
	local turned = cf.LookVector:Dot(lastSyncedLook) < 0.998
	if force or moved or turned then
		lastSyncedPos = cf.Position
		lastSyncedLook = cf.LookVector
		syncTransformAccum = 0
		getRemote(Protocol.EVENTS.SyncTransform):FireServer(cf)
	end
end

AnimalCamera.init()
FlightHUD.init(function(requestedSpecies: SpeciesId)
	getRemote(Protocol.EVENTS.RequestSpecies):FireServer(requestedSpecies)
end)

local function bindRig(rig: Model, speciesId: SpeciesId)
	local def = SpeciesConfig.get(speciesId)
	currentSpecies = speciesId
	carryingFoodUid = nil
	AnimalCamera.setHawkVisionAllowed(speciesId == "Hawk")
	FlightHUD.updateControlsForSpecies(def)

	if def.isFlyer then
		activeGround = nil
		activeBird = BirdController.new(rig, def, {
			onGlassBonk = function(hitPart: BasePart, pos: Vector3)
				getRemote(Protocol.EVENTS.ReportGlassBonk):FireServer(hitPart, pos)
			end,
			onPerch = function(surfaceKind)
				flushTransformSync(true)
				getRemote(Protocol.EVENTS.ReportPerch):FireServer(surfaceKind)
			end,
			onPipeGate = function(gateIndex: number)
				getRemote(Protocol.EVENTS.ReportPipeGate):FireServer(gateIndex)
			end,
			onHawkStrike = function(preyUserId: number)
				flushTransformSync(true)
				getRemote(Protocol.EVENTS.HawkStrike):FireServer(preyUserId)
			end,
			onHawkEatRat = function(ratId: number)
				flushTransformSync(true)
				getRemote(Protocol.EVENTS.HawkEatRat):FireServer(ratId)
			end,
		})
	else
		activeBird = nil
		activeGround = GroundController.new(rig, def, {
			onMountBird = function(targetUserId: number)
				flushTransformSync(true)
				getRemote(Protocol.EVENTS.MountBird):FireServer(targetUserId)
			end,
			onDismountBird = function()
				flushTransformSync(true)
				getRemote(Protocol.EVENTS.DismountBird):FireServer()
			end,
		})
	end
	flushTransformSync(true)
end

local function findNearestFood(origin: Vector3, maxDist: number): BasePart?
	local foodFolder = Workspace:FindFirstChild("WorldFood")
	if not foodFolder then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = maxDist
	for _, child in foodFolder:GetChildren() do
		if child:IsA("BasePart") then
			local d = (child.Position - origin).Magnitude
			if d < bestDist then
				bestDist = d
				best = child
			end
		end
	end
	return best
end

local function findNearestNPCRat(origin: Vector3, maxDist: number): number?
	local bestId: number? = nil
	local bestDist = maxDist
	for _, ratRoot in CollectionService:GetTagged("NPCRatRoot") do
		if ratRoot:IsA("BasePart") and ratRoot:GetAttribute("RatAlive") == true then
			local d = (ratRoot.Position - origin).Magnitude
			if d < bestDist then
				local rId = ratRoot:GetAttribute("NPCRatId")
				if typeof(rId) == "number" then
					bestDist = d
					bestId = rId
				end
			end
		end
	end
	return bestId
end

local function findNearestTotem(
	origin: Vector3,
	maxDist: number,
	preferredSpecies: SpeciesId
): (BasePart?, number)
	local totemsFolder = Workspace:FindFirstChild("SpeciesTotems")
	if not totemsFolder then
		return nil, math.huge
	end
	local bestMatch: BasePart? = nil
	local bestMatchDist = maxDist
	local bestAny: BasePart? = nil
	local bestAnyDist = maxDist

	for _, child in totemsFolder:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("IsTotem") == true then
			local d = (child.Position - origin).Magnitude
			if d < bestAnyDist then
				bestAnyDist = d
				bestAny = child
			end
			if child:GetAttribute("TotemSpecies") == preferredSpecies and d < bestMatchDist then
				bestMatchDist = d
				bestMatch = child
			end
		end
	end
	if bestMatch then
		return bestMatch, bestMatchDist
	end
	return bestAny, bestAnyDist
end

local function findNearestContainer(origin: Vector3, maxDist: number): BasePart?
	local best: BasePart? = nil
	local bestDist = maxDist
	for _, inst in CollectionService:GetTagged("LootContainer") do
		if
			inst:IsA("BasePart")
			and inst:IsDescendantOf(Workspace)
			and inst:GetAttribute("IsOpen") ~= true
		then
			local d = (inst.Position - origin).Magnitude
			if d < bestDist then
				bestDist = d
				best = inst
			end
		end
	end
	return best
end

-- Server event listeners
getRemote(Protocol.EVENTS.SpeciesAssigned).OnClientEvent:Connect(
	function(ok: boolean, speciesId: SpeciesId, msg: string)
		if not ok then
			FlightHUD.showToast(msg, 3.0)
			return
		end
		currentSpecies = speciesId
		local char = localPlayer.Character
		if char and char.PrimaryPart then
			bindRig(char, speciesId)
		end
	end
)

localPlayer.CharacterAdded:Connect(function(char: Model)
	char:WaitForChild("HumanoidRootPart")
	local spAttr = char:GetAttribute("SpeciesId")
	local spId = if typeof(spAttr) == "string" and SpeciesConfig.isValid(spAttr)
		then spAttr :: SpeciesId
		else currentSpecies
	bindRig(char, spId)
end)

if localPlayer.Character and localPlayer.Character.PrimaryPart then
	local spAttr = localPlayer.Character:GetAttribute("SpeciesId")
	local spId = if typeof(spAttr) == "string" and SpeciesConfig.isValid(spAttr)
		then spAttr :: SpeciesId
		else currentSpecies
	bindRig(localPlayer.Character, spId)
end

getRemote(Protocol.EVENTS.WorldStateUpdate).OnClientEvent:Connect(function(snapshot: any)
	if snapshot.windVolumes then
		windVolumes = snapshot.windVolumes
	end
	if snapshot.baseWind then
		baseWind = snapshot.baseWind
	end
	if typeof(snapshot.simTime) == "number" then
		simTime = snapshot.simTime
	end
	FlightHUD.updateWorldSnapshot(snapshot)
end)

getRemote(Protocol.EVENTS.AchievementUnlocked).OnClientEvent:Connect(
	function(_id: string, title: string, desc: string)
		FlightHUD.showToast(`ACHIEVEMENT UNLOCKED: {title} — {desc}`, 5.5)
	end
)

getRemote(Protocol.EVENTS.FeedbackEvent).OnClientEvent:Connect(
	function(kind: string, pos: Vector3, message: string?)
		FeedbackFX.play(kind, pos, message)
	end
)

getRemote(Protocol.EVENTS.PlayerStatusUpdate).OnClientEvent:Connect(
	function(newHunger: number, newScore: number, staminaBonus: number)
		hunger = newHunger
		score = newScore
		if staminaBonus > 0 then
			if activeBird then
				activeBird:addStamina(staminaBonus)
			elseif activeGround then
				activeGround:addStamina(staminaBonus)
			end
		end
	end
)

getRemote(Protocol.EVENTS.PredatorAttackHit).OnClientEvent:Connect(
	function(predKind: string, predPos: Vector3, knockbackVel: Vector3, staminaLoss: number)
		-- Guard against any stale packet if player already flew/climbed far away from predator!
		local localPos: Vector3? = if activeBird and activeBird.root.Parent
			then activeBird.simCFrame.Position
			elseif activeGround and activeGround.root.Parent then activeGround.simCFrame.Position
			else nil
		if localPos and (localPos - predPos).Magnitude > 16 then
			return
		end
		carryingFoodUid = nil
		if activeBird then
			activeBird:applyPredatorHit(predKind, knockbackVel, staminaLoss)
		elseif activeGround then
			activeGround:applyPredatorHit(predKind, knockbackVel, staminaLoss)
		end
		flushTransformSync(true)
	end
)

getRemote(Protocol.EVENTS.QuestUpdate).OnClientEvent:Connect(function(questData: any)
	if typeof(questData) ~= "table" then
		return
	end
	FlightHUD.setQuestState(questData)
	if questData.active == true and typeof(questData.title) == "string" then
		FlightHUD.showToast(
			`TOTEM TIP-OFF: {questData.title} — Follow the golden stash beacon!`,
			5.0
		)
	end
end)

-- Discrete key inputs
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	local code = input.KeyCode
	if
		(code == Enum.KeyCode.E or input.UserInputType == Enum.UserInputType.MouseButton1)
		and activeGround
	then
		local cam = Workspace.CurrentCamera
		local camCF = if cam then cam.CFrame else CFrame.new()
		if activeGround:tryRaccoonSwipe(camCF) then
			flushTransformSync(true)
			getRemote(Protocol.EVENTS.RaccoonSwipe):FireServer()
			return
		end
	end

	if code == Enum.KeyCode.Space then
		if activeBird then
			activeBird:queueFlap()
		elseif activeGround then
			activeGround:queueJump()
		end
	elseif code == Enum.KeyCode.Tab then
		FlightHUD.toggleSpeciesDrawer()
	elseif code == Enum.KeyCode.Z then
		if currentSpecies == "Hawk" then
			local enabled = AnimalCamera.toggleHawkVision()
			FlightHUD.showToast(
				if enabled
					then "RAPTOR VISION ON — Scroll wheel adjusts 2.2x..5.0x zoom!"
					else "Raptor Vision Off",
				2.2
			)
		end
	elseif code == Enum.KeyCode.V then
		flushTransformSync(true)
		getRemote(Protocol.EVENTS.Vocalize):FireServer()
	elseif code == Enum.KeyCode.Q then
		if activeBird then
			local pos = activeBird.simCFrame.Position - Vector3.new(0, 1.0, 0)
			local vel =
				Vector3.new(activeBird.velocity.x, activeBird.velocity.y, activeBird.velocity.z)
			getRemote(Protocol.EVENTS.DropPoop):FireServer(pos, vel)
		elseif activeGround then
			if activeGround:tryToggleSewer() then
				flushTransformSync(true)
			end
		end
	elseif code == Enum.KeyCode.B then
		if activeBird and (activeBird.mode == "Perched" or activeBird.mode == "Ground") then
			flushTransformSync(true)
			getRemote(Protocol.EVENTS.BuildNest):FireServer()
		end
	elseif code == Enum.KeyCode.F then
		local char = localPlayer.Character
		local root = if char then char.PrimaryPart else nil
		if not root then
			return
		end
		local interactOrigin = if activeBird and activeBird.root.Parent
			then activeBird.simCFrame.Position
			elseif activeGround and activeGround.root.Parent then activeGround.simCFrame.Position
			else root.Position
		flushTransformSync(true)

		-- If holding food, eat if grounded/perched, else release
		if carryingFoodUid then
			local isStill = (activeBird ~= nil and activeBird.mode ~= "Flying")
				or (activeGround ~= nil and activeGround.isGrounded)
			if isStill then
				getRemote(Protocol.EVENTS.InteractFood):FireServer("Eat", carryingFoodUid)
			else
				getRemote(Protocol.EVENTS.InteractFood):FireServer("Release", carryingFoodUid)
			end
			carryingFoodUid = nil
			return
		end

		-- Hawks can also snatch & eat a nearby Street Rat directly with [F]!
		if currentSpecies == "Hawk" then
			local ratId = findNearestNPCRat(interactOrigin, 13.5)
			if ratId ~= nil then
				getRemote(Protocol.EVENTS.HawkEatRat):FireServer(ratId)
				return
			end
		end

		-- Consult nearby Species Totem if closest (or matching species within range)
		local totem, totemDist = findNearestTotem(interactOrigin, 16, currentSpecies)
		local container = findNearestContainer(interactOrigin, 12)
		local food = findNearestFood(interactOrigin, 14.5)

		local containerDist = if container
			then (container.Position - interactOrigin).Magnitude
			else math.huge
		local foodDist = if food then (food.Position - interactOrigin).Magnitude else math.huge

		if
			totem
			and (
				totem:GetAttribute("TotemSpecies") == currentSpecies
				or (totemDist <= containerDist and totemDist <= foodDist)
			)
		then
			getRemote(Protocol.EVENTS.InteractTotem):FireServer(totem)
			return
		end

		-- Try opening nearby dumpster / picnic basket (Raccoon & Crow)
		if container then
			getRemote(Protocol.EVENTS.InteractContainer):FireServer(container)
			return
		end

		-- Otherwise grab/steal nearest food item
		if food then
			local uid = food:GetAttribute("FoodUid")
			if typeof(uid) == "string" then
				carryingFoodUid = uid
				getRemote(Protocol.EVENTS.InteractFood):FireServer("Grab", uid)
			end
		end
	end
end)

-- Deterministic Camera-priority render loop (eliminates frame-ordering jitter between movement & camera!)
RunService:BindToRenderStep(
	"UrbanWildlifeFrame",
	Enum.RenderPriority.Camera.Value + 1,
	function(dt: number)
		simTime += dt
		local cam = Workspace.CurrentCamera
		local camCF = if cam then cam.CFrame else CFrame.new()
		local def = SpeciesConfig.get(currentSpecies)

		if activeBird and activeBird.root.Parent then
			local tel = activeBird:step(
				dt,
				camCF,
				AnimalCamera.getPitch(),
				AnimalCamera.getYaw(),
				windVolumes,
				baseWind,
				simTime
			)
			AnimalCamera.step(
				dt,
				activeBird.root,
				activeBird.simCFrame,
				true,
				tel.airspeed,
				false,
				FlightHUD.isSpeciesDrawerOpen()
			)
			FlightHUD.update(
				dt,
				def.displayName,
				tel.wingModeLabel,
				tel.airspeed,
				tel.wingLoading,
				tel.stalled,
				tel.stamina / math.max(1, tel.maxStamina),
				hunger / math.max(1, def.maxHunger),
				score,
				tel.statusMessage
			)
			FlightHUD.updateWaypoints(activeBird.simCFrame.Position, currentSpecies)
			FlightHUD.updateHawkVision(
				AnimalCamera.isHawkVisionActive(),
				AnimalCamera.getHawkMagnification(),
				activeBird.simCFrame.Position
			)
			syncTransformAccum += dt
			if syncTransformAccum >= (1 / 24) then
				flushTransformSync(false)
			end
		elseif activeGround and activeGround.root.Parent then
			local tel = activeGround:step(dt, camCF)
			AnimalCamera.step(
				dt,
				activeGround.root,
				activeGround.simCFrame,
				false,
				tel.speed,
				def.id == "Rat",
				FlightHUD.isSpeciesDrawerOpen()
			)
			FlightHUD.update(
				dt,
				def.displayName,
				tel.modeLabel,
				tel.speed,
				0,
				false,
				tel.stamina / math.max(1, tel.maxStamina),
				hunger / math.max(1, def.maxHunger),
				score,
				tel.statusMessage
			)
			FlightHUD.updateWaypoints(activeGround.simCFrame.Position, currentSpecies)
			FlightHUD.updateHawkVision(false, 1.0, activeGround.simCFrame.Position)
			syncTransformAccum += dt
			if syncTransformAccum >= (1 / 24) then
				flushTransformSync(false)
			end
		end
	end
)
