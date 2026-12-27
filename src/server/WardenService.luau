--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GravityMath = require(ReplicatedStorage.Shared.GravityMath)
local MatchRules = require(ReplicatedStorage.Shared.MatchRules)
local MatchService = require(script.Parent.MatchService)
local RobloxAdapter = require(ReplicatedStorage.Shared.RobloxAdapter)
local StateGraph = require(ReplicatedStorage.Shared.StateGraph)
local Types = require(ReplicatedStorage.Shared.Types)
local WardenBrain = require(ReplicatedStorage.Shared.WardenBrain)

type UnitAxis = Types.UnitAxis
type Vec3 = Types.Vec3
type GeneratedWorld = Types.GeneratedWorld
type MatchInstance = MatchRules.MatchInstance

local WardenService = {}

type WardenRig = {
	model: Model,
	torso: Part,
	eyeVisor: Part,
	pendulumBob: Part,
	crownRing: Part,
}

local function buildWardenRig(wardenId: number, parent: Instance): WardenRig
	local model = Instance.new("Model")
	model.Name = `PendulumWarden_{wardenId}`

	local torso = Instance.new("Part")
	torso.Name = "HumanoidRootPart"
	torso.Anchored = true
	torso.CanCollide = false
	torso.Size = Vector3.new(2.8, 5.4, 2.2)
	torso.Material = Enum.Material.Metal
	torso.Color = Color3.fromRGB(72, 64, 56)
	torso.Parent = model
	model.PrimaryPart = torso

	local eyeVisor = Instance.new("Part")
	eyeVisor.Name = "EyeVisor"
	eyeVisor.Anchored = true
	eyeVisor.CanCollide = false
	eyeVisor.Size = Vector3.new(2.1, 0.65, 0.45)
	eyeVisor.Material = Enum.Material.Neon
	eyeVisor.Color = Color3.fromRGB(245, 178, 72)
	eyeVisor.Parent = model

	local spot = Instance.new("SpotLight")
	spot.Name = "Searchlight"
	spot.Face = Enum.NormalId.Front
	spot.Angle = 72
	spot.Range = 60
	spot.Brightness = 2.4
	spot.Color = Color3.fromRGB(255, 180, 90)
	spot.Parent = eyeVisor

	local pendulumBob = Instance.new("Part")
	pendulumBob.Name = "PendulumCore"
	pendulumBob.Anchored = true
	pendulumBob.CanCollide = false
	pendulumBob.Shape = Enum.PartType.Ball
	pendulumBob.Size = Vector3.new(1.55, 1.55, 1.55)
	pendulumBob.Material = Enum.Material.Neon
	pendulumBob.Color = Color3.fromRGB(255, 128, 64)
	pendulumBob.Parent = model

	local crownRing = Instance.new("Part")
	crownRing.Name = "AstrolabeCrown"
	crownRing.Anchored = true
	crownRing.CanCollide = false
	crownRing.Size = Vector3.new(3.4, 0.45, 3.4)
	crownRing.Material = Enum.Material.Metal
	crownRing.Color = Color3.fromRGB(218, 178, 88)
	crownRing.Parent = model

	model:SetAttribute("DownAxis", "NegY")
	model:SetAttribute("AlertState", "Patrol")
	model.Parent = parent

	return {
		model = model,
		torso = torso,
		eyeVisor = eyeVisor,
		pendulumBob = pendulumBob,
		crownRing = crownRing,
	}
end

local function alertColorForState(state: WardenBrain.WardenAlertState): Color3
	if state == "Pursue" then
		return Color3.fromRGB(255, 64, 64)
	elseif state == "Investigate" then
		return Color3.fromRGB(110, 232, 255)
	else
		return Color3.fromRGB(245, 184, 78)
	end
end

function WardenService.createHooks(): MatchService.WardenHooks
	local activeSystem: WardenBrain.WardenSystem? = nil
	local rigs: { [number]: WardenRig } = {}
	local processedPingIndex = 0
	local clock = 0.0

	local function cleanup()
		activeSystem = nil
		processedPingIndex = 0
		for _, rig in rigs do
			if rig.model.Parent then
				rig.model:Destroy()
			end
		end
		table.clear(rigs)
	end

	local function checkWardenLOS(
		wardenModel: Model,
		fromPos: Vector3,
		playerChar: Model,
		toPos: Vector3
	): boolean
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local exclude: { Instance } = { wardenModel, playerChar }
		local fx = Workspace:FindFirstChild("PerceptionFX")
		if fx then
			table.insert(exclude, fx)
		end
		local worldFolder = Workspace:FindFirstChild("EscherWorld")
		if worldFolder then
			local coins = worldFolder:FindFirstChild("Coins")
			local wardens = worldFolder:FindFirstChild("Wardens")
			if coins then
				table.insert(exclude, coins)
			end
			if wardens then
				table.insert(exclude, wardens)
			end
		end
		rayParams.FilterDescendantsInstances = exclude
		rayParams.IgnoreWater = true

		local hit = Workspace:Raycast(fromPos, toPos - fromPos, rayParams)
		return hit == nil or not hit.Instance.CanCollide
	end

	local function teleportSoloPlayerAfterTag(player: Player, surfacePos: Vec3, downAxis: UnitAxis)
		local upVec = GravityMath.scale(GravityMath.axisToVec3(downAxis), -1)
		local spawnPos = GravityMath.add(surfacePos, GravityMath.scale(upVec, 3.6))
		local orthos = GravityMath.getOrthogonalAxes(downAxis)
		local basis = GravityMath.basisFromUpAndForward(upVec, GravityMath.axisToVec3(orthos[1]))

		local prevSeq = player:GetAttribute("ForcedGravitySeq")
		local nextSeq = (if typeof(prevSeq) == "number" then prevSeq else 0) + 1
		player:SetAttribute("SpawnDownAxis", downAxis)
		player:SetAttribute("ForcedDownAxis", downAxis)
		player:SetAttribute("ForcedGravitySeq", nextSeq)
		player:SetAttribute("DownAxis", downAxis)

		local char = player.Character
		if char then
			local root = char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				root.CFrame = RobloxAdapter.toCFrame(spawnPos, basis)
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end

	return {
		onRoundStarted = function(world: GeneratedWorld, match: MatchInstance, delveFloor: number)
			cleanup()
			local avoidRoomId = 1
			if #match.playerOrder > 0 then
				local firstPs = match.players[match.playerOrder[1]]
				if firstPs then
					avoidRoomId = firstPs.roomId
				end
			end

			local wardenCount = WardenBrain.recommendedWardenCount(delveFloor)
			local sys = WardenBrain.createSystem(world, wardenCount, avoidRoomId)
			activeSystem = sys
			processedPingIndex = #match.pings

			local worldFolder = Workspace:FindFirstChild("EscherWorld")
			local wardensFolder = if worldFolder then worldFolder:FindFirstChild("Wardens") else nil
			if wardensFolder then
				for _, w in sys.wardens do
					rigs[w.id] = buildWardenRig(w.id, wardensFolder)
				end
			end
		end,

		onStep = function(dt: number, match: MatchInstance)
			local sys = activeSystem
			if not sys or match.ended then
				return
			end
			clock += dt

			-- Forward any new sound pings (Keystone, Shrine, Vault, Decoy Chime) to WardenBrain!
			while processedPingIndex < #match.pings do
				processedPingIndex += 1
				local ping = match.pings[processedPingIndex]
				if
					ping.kind == "KeystonePing"
					or ping.kind == "ShrineBankPing"
					or ping.kind == "VaultUnlockPing"
					or ping.kind == "DecoyChime"
				then
					WardenBrain.notifySoundPing(sys, ping.roomId, ping.downAxis)
				end
			end

			-- Observe primary Solo player
			local observation: WardenBrain.PlayerObservation? = nil
			local soloPlayer: Player? = Players:GetPlayers()[1]
			if soloPlayer then
				local pid = tostring(soloPlayer.UserId)
				local ps = match.players[pid]
				local char = soloPlayer.Character
				local root = if char then char:FindFirstChild("HumanoidRootPart") else nil

				if ps and ps.role == "Runner" and char and root and root:IsA("BasePart") then
					local visMap: { [number]: boolean } = {}
					for _, w in sys.wardens do
						local rig = rigs[w.id]
						if rig then
							local upVec = GravityMath.scale(GravityMath.axisToVec3(w.downAxis), -1)
							local eyePos = RobloxAdapter.toVector3(
								GravityMath.add(w.worldPos, GravityMath.scale(upVec, 3.8))
							)
							visMap[w.id] = checkWardenLOS(rig.model, eyePos, char, root.Position)
						end
					end

					observation = {
						playerId = pid,
						roomId = ps.roomId,
						downAxis = ps.downAxis,
						position = ps.position,
						visibleToWarden = visMap,
					}
				end
			end

			local taggedPlayerId = WardenBrain.step(sys, dt, observation)
			if taggedPlayerId ~= nil and soloPlayer ~= nil then
				local applied, newDown =
					MatchRules.applyWardenTagToSoloPlayer(match, taggedPlayerId)
				if applied then
					WardenBrain.escalateAllWardens(sys)
					local ps = match.players[taggedPlayerId]
					if ps and not match.ended then
						local room = match.world.rooms[ps.roomId] or match.world.rooms[1]
						local newSurface =
							StateGraph.surfaceWorldPos(room, newDown, match.world.cellSize)
						ps.position = newSurface
						teleportSoloPlayerAfterTag(soloPlayer, newSurface, newDown)
					end
				end
			end

			-- Update 3D Clockwork Rig poses & animated pendulum/astrolabe parts
			for _, w in sys.wardens do
				local rig = rigs[w.id]
				if rig and rig.model.Parent then
					local upVec = GravityMath.scale(GravityMath.axisToVec3(w.downAxis), -1)
					local torsoPos = GravityMath.add(w.worldPos, GravityMath.scale(upVec, 3.0))
					local basis = GravityMath.basisFromUpAndForward(upVec, w.forward)
					local baseCF = RobloxAdapter.toCFrame(torsoPos, basis)

					rig.torso.CFrame = baseCF
					rig.eyeVisor.CFrame = baseCF * CFrame.new(0, 1.6, -1.05)

					local swing = math.sin(clock * 4.5 + w.id) * 0.45
					rig.pendulumBob.CFrame = baseCF * CFrame.new(swing, -0.4, -0.8)
					rig.crownRing.CFrame = baseCF
						* CFrame.new(0, 3.1, 0)
						* CFrame.Angles(0, clock * 1.8, 0)

					local alertColor = alertColorForState(w.state)
					rig.eyeVisor.Color = alertColor
					rig.pendulumBob.Color = alertColor
					local spot = rig.eyeVisor:FindFirstChild("Searchlight")
					if spot and spot:IsA("SpotLight") then
						spot.Color = alertColor
					end

					rig.model:SetAttribute("DownAxis", w.downAxis)
					rig.model:SetAttribute("AlertState", w.state)
				end
			end
		end,

		onCleanup = cleanup,
	}
end

return WardenService
