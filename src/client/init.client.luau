--!strict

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

AnimalCamera.init()
FlightHUD.init(function(requestedSpecies: SpeciesId)
	getRemote(Protocol.EVENTS.RequestSpecies):FireServer(requestedSpecies)
end)

local function bindRig(rig: Model, speciesId: SpeciesId)
	local def = SpeciesConfig.get(speciesId)
	currentSpecies = speciesId
	carryingFoodUid = nil
	FlightHUD.updateControlsForSpecies(def)

	if def.isFlyer then
		activeGround = nil
		activeBird = BirdController.new(rig, def, {
			onGlassBonk = function(hitPart: BasePart, pos: Vector3)
				getRemote(Protocol.EVENTS.ReportGlassBonk):FireServer(hitPart, pos)
			end,
			onPerch = function(surfaceKind)
				getRemote(Protocol.EVENTS.ReportPerch):FireServer(surfaceKind)
			end,
			onPipeGate = function(gateIndex: number)
				getRemote(Protocol.EVENTS.ReportPipeGate):FireServer(gateIndex)
			end,
			onHawkStrike = function(preyUserId: number)
				getRemote(Protocol.EVENTS.HawkStrike):FireServer(preyUserId)
			end,
		})
	else
		activeBird = nil
		activeGround = GroundController.new(rig, def, {
			onMountBird = function(targetUserId: number)
				getRemote(Protocol.EVENTS.MountBird):FireServer(targetUserId)
			end,
			onDismountBird = function()
				getRemote(Protocol.EVENTS.DismountBird):FireServer()
			end,
		})
	end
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

local function findNearestContainer(origin: Vector3, maxDist: number): BasePart?
	local city = Workspace:FindFirstChild("City")
	if not city then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = maxDist
	for _, desc in city:GetDescendants() do
		if
			desc:IsA("BasePart")
			and desc:GetAttribute("ContainerKind") ~= nil
			and desc:GetAttribute("IsOpen") ~= true
		then
			local d = (desc.Position - origin).Magnitude
			if d < bestDist then
				bestDist = d
				best = desc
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

-- Discrete key inputs
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	local code = input.KeyCode
	if code == Enum.KeyCode.Space then
		if activeBird then
			activeBird:queueFlap()
		elseif activeGround then
			activeGround:queueJump()
		end
	elseif code == Enum.KeyCode.Tab then
		FlightHUD.toggleSpeciesDrawer()
	elseif code == Enum.KeyCode.V then
		getRemote(Protocol.EVENTS.Vocalize):FireServer()
	elseif code == Enum.KeyCode.Q then
		if activeBird then
			local pos = activeBird.root.Position - Vector3.new(0, 1.0, 0)
			local vel =
				Vector3.new(activeBird.velocity.x, activeBird.velocity.y, activeBird.velocity.z)
			getRemote(Protocol.EVENTS.DropPoop):FireServer(pos, vel)
		elseif activeGround then
			activeGround:tryToggleSewer()
		end
	elseif code == Enum.KeyCode.B then
		if activeBird and (activeBird.mode == "Perched" or activeBird.mode == "Ground") then
			getRemote(Protocol.EVENTS.BuildNest):FireServer()
		end
	elseif code == Enum.KeyCode.F then
		local char = localPlayer.Character
		local root = if char then char.PrimaryPart else nil
		if not root then
			return
		end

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

		-- Try opening nearby dumpster / picnic basket first (Raccoon & Crow)
		local container = findNearestContainer(root.Position, 12)
		if container then
			getRemote(Protocol.EVENTS.InteractContainer):FireServer(container)
			return
		end

		-- Otherwise grab nearest food item
		local food = findNearestFood(root.Position, 12)
		if food then
			local uid = food:GetAttribute("FoodUid")
			if typeof(uid) == "string" then
				carryingFoodUid = uid
				getRemote(Protocol.EVENTS.InteractFood):FireServer("Grab", uid)
			end
		end
	end
end)

-- Main client render/physics loop
RunService.RenderStepped:Connect(function(dt: number)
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
		AnimalCamera.step(dt, activeBird.root, true, tel.airspeed, false)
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
	elseif activeGround and activeGround.root.Parent then
		local tel = activeGround:step(dt, camCF)
		AnimalCamera.step(dt, activeGround.root, false, tel.speed, def.id == "Rat")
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
	end
end)
