--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)
local CityBuilder = require(script.Parent.CityBuilder)
local AnimalModels = require(script.Parent.Models.AnimalModels)

export type SpeciesId = SpeciesConfig.SpeciesId

local SpeciesManager = {}

local playerSpecies: { [Player]: SpeciesId } = {}
local playerRigs: { [Player]: Model } = {}
local playerSpawnClock: { [Player]: number } = {}
local mountedOnBird: { [Player]: Player } = {} -- rider -> carrierBird

local function setCollisionGroupRecursive(model: Instance, groupName: string)
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CollisionGroup = groupName
		end
	end
end

function SpeciesManager.buildAnimalRig(
	player: Player,
	speciesId: SpeciesId,
	spawnPos: Vector3
): Model
	local def = SpeciesConfig.get(speciesId)
	local vis = def.visual
	local primary = Color3.fromRGB(vis.primaryColor.r, vis.primaryColor.g, vis.primaryColor.b)

	local model = Instance.new("Model")
	model.Name = `{player.Name}_{speciesId}`
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("SpeciesId", speciesId)
	model:SetAttribute("CarryMass", 0)
	model:SetAttribute("RiderMass", 0)

	-- Invisible kinematic physics/collision root hull; sculpted visual parts weld cleanly via AnimalModels
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(vis.bodySize.x, vis.bodySize.y, vis.bodySize.z)
	root.CFrame = CFrame.new(spawnPos)
	root.Color = primary
	root.Material = Enum.Material.SmoothPlastic
	root.Anchored = true
	root.Transparency = 1
	root.CustomPhysicalProperties = PhysicalProperties.new(def.mass, 0.3, 0.1, 1, 1)
	root.Parent = model

	AnimalModels.populateRigVisuals(model, root, def)

	-- Overhead nameplate
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NameTag"
	billboard.Size = UDim2.fromOffset(140, 26)
	billboard.StudsOffset = Vector3.new(0, vis.bodySize.y + 1.5, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 90
	billboard.Parent = root

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = `{player.DisplayName} [{def.displayName}]`
	label.TextColor3 = Color3.fromRGB(245, 248, 255)
	label.TextStrokeTransparency = 0.4
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = billboard

	-- Humanoid kept in PlatformStand so Roblox camera/character references stay healthy without fighting custom physics
	local hum = Instance.new("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.PlatformStand = true
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	hum.Parent = model

	model.PrimaryPart = root
	setCollisionGroupRecursive(model, vis.collisionGroup)
	model.Parent = Workspace

	return model
end

function SpeciesManager.countSpecies(speciesId: SpeciesId): number
	local count = 0
	for plr, sp in playerSpecies do
		if plr.Parent == Players and sp == speciesId then
			count += 1
		end
	end
	return count
end

function SpeciesManager.canSelectSpecies(player: Player, speciesId: SpeciesId): (boolean, string)
	if not SpeciesConfig.isValid(speciesId) then
		return false, "Unknown species"
	end
	if playerSpecies[player] == speciesId then
		return true, "Already playing this species"
	end
	local totalPlayers = math.max(1, #Players:GetPlayers())
	local maxSlots = SpeciesConfig.getMaxSlots(speciesId, totalPlayers)
	local current = SpeciesManager.countSpecies(speciesId)
	if current >= maxSlots then
		return false, `{SpeciesConfig.get(speciesId).displayName} slots full ({current}/{maxSlots})`
	end
	return true, "OK"
end

function SpeciesManager.spawnPlayerAs(
	player: Player,
	speciesId: SpeciesId,
	city: CityBuilder.CityData
): (boolean, string)
	local ok, reason = SpeciesManager.canSelectSpecies(player, speciesId)
	if not ok then
		return false, reason
	end

	SpeciesManager.dismountRider(player)

	local oldRig = playerRigs[player]
	if oldRig and oldRig.Parent then
		oldRig:Destroy()
	end

	local points = city.spawnPoints[speciesId] or { Vector3.new(0, 10, 40) }
	local spawnPos = points[math.random(1, #points)]
		+ Vector3.new(math.random(-4, 4), 0, math.random(-4, 4))

	playerSpecies[player] = speciesId
	local rig = SpeciesManager.buildAnimalRig(player, speciesId, spawnPos)
	playerRigs[player] = rig
	playerSpawnClock[player] = os.clock()
	player.Character = rig
	return true, "Spawned"
end

function SpeciesManager.isSpawnProtected(player: Player): boolean
	local t = playerSpawnClock[player]
	if not t then
		return false
	end
	return (os.clock() - t) < 2.0
end

function SpeciesManager.applyClientTransform(player: Player, cf: CFrame): boolean
	local root = SpeciesManager.getRoot(player)
	if not root then
		return false
	end
	local p = cf.Position
	-- Reject NaN/Inf or impossible vertical coordinates
	if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z or math.abs(p.Y) > 4000 then
		return false
	end
	-- Reject single-packet cross-map teleports (> 450 studs from current server root)
	if (p - root.Position).Magnitude > 450 then
		return false
	end
	root.CFrame = cf
	return true
end

function SpeciesManager.getSpecies(player: Player): SpeciesId
	return playerSpecies[player] or "Pigeon"
end

function SpeciesManager.getRig(player: Player): Model?
	return playerRigs[player]
end

function SpeciesManager.getRoot(player: Player): BasePart?
	local rig = playerRigs[player]
	if not rig or not rig.Parent then
		return nil
	end
	return rig.PrimaryPart
end

function SpeciesManager.setCarryMass(player: Player, mass: number)
	local rig = playerRigs[player]
	if rig then
		rig:SetAttribute("CarryMass", mass)
	end
end

function SpeciesManager.mountRiderOnBird(rider: Player, carrier: Player): boolean
	if rider == carrier then
		return false
	end
	local riderSp = SpeciesConfig.get(SpeciesManager.getSpecies(rider))
	local carrierSp = SpeciesConfig.get(SpeciesManager.getSpecies(carrier))
	if not riderSp.ground.canMountBirds or not carrierSp.isFlyer then
		return false
	end

	mountedOnBird[rider] = carrier
	local carrierRig = playerRigs[carrier]
	if carrierRig then
		local prev = (carrierRig:GetAttribute("RiderMass") or 0) :: number
		carrierRig:SetAttribute("RiderMass", prev + riderSp.mass)
	end
	return true
end

function SpeciesManager.dismountRider(rider: Player)
	local carrier = mountedOnBird[rider]
	if not carrier then
		return
	end
	mountedOnBird[rider] = nil
	local riderSp = SpeciesConfig.get(SpeciesManager.getSpecies(rider))
	local carrierRig = playerRigs[carrier]
	if carrierRig then
		local prev = (carrierRig:GetAttribute("RiderMass") or 0) :: number
		carrierRig:SetAttribute("RiderMass", math.max(0, prev - riderSp.mass))
	end
end

function SpeciesManager.getMountedCarrier(rider: Player): Player?
	return mountedOnBird[rider]
end

function SpeciesManager.cleanupPlayer(player: Player)
	SpeciesManager.dismountRider(player)
	for rider, carrier in mountedOnBird do
		if carrier == player then
			SpeciesManager.dismountRider(rider)
		end
	end
	local rig = playerRigs[player]
	if rig and rig.Parent then
		rig:Destroy()
	end
	playerRigs[player] = nil
	playerSpecies[player] = nil
	playerSpawnClock[player] = nil
end

function SpeciesManager.getSlotSummary(): { [string]: { count: number, max: number } }
	local total = math.max(1, #Players:GetPlayers())
	local summary: { [string]: { count: number, max: number } } = {}
	for _, id in SpeciesConfig.ORDER do
		summary[id] = {
			count = SpeciesManager.countSpecies(id),
			max = SpeciesConfig.getMaxSlots(id, total),
		}
	end
	return summary
end

return SpeciesManager
