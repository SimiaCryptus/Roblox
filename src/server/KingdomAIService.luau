--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Constants = require(ReplicatedStorage.Shared.Constants)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatService = require(script.Parent.CombatService)
local PeaceDirectorService = require(script.Parent.PeaceDirectorService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local WorldBuilderService = require(script.Parent.WorldBuilderService)

type AttackDirection = Types.AttackDirection
type LimbSlot = Types.LimbSlot

local KingdomAIService = {}

type ActiveNPC = {
	spawnInfo: WorldBuilderService.NPCSpawnPoint,
	model: Model,
	record: CombatService.EntityRecord,
	nextDecisionAt: number,
}

local activeNpcs: { [string]: ActiveNPC } = {}
local DIRECTIONS: { AttackDirection } = { "Left", "Right", "Vertical" }

local function buildNpcRigModel(displayName: string, spawnPos: Vector3, isBoss: boolean): Model
	local model = Instance.new("Model")
	model.Name = displayName

	local function addLimb(name: string, size: Vector3, offset: Vector3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = CFrame.new(spawnPos + offset)
		p.CanCollide = (name == "HumanoidRootPart" or name == "UpperTorso")
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local hrp = addLimb("HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.new(0, 3, 0))
	hrp.Transparency = 1
	model.PrimaryPart = hrp

	local lowerTorso = addLimb("LowerTorso", Vector3.new(1.8, 0.8, 1.0), Vector3.new(0, 2.3, 0))
	local upperTorso = addLimb("UpperTorso", Vector3.new(2.0, 1.4, 1.1), Vector3.new(0, 3.4, 0))
	local head = addLimb("Head", Vector3.new(1.3, 1.3, 1.3), Vector3.new(0, 4.75, 0))

	local rightHand = addLimb("RightHand", Vector3.new(0.8, 1.9, 0.8), Vector3.new(1.45, 3.1, 0))
	local leftHand = addLimb("LeftHand", Vector3.new(0.8, 1.9, 0.8), Vector3.new(-1.45, 3.1, 0))
	local rightFoot = addLimb("RightFoot", Vector3.new(0.85, 1.9, 0.85), Vector3.new(0.55, 1.0, 0))
	local leftFoot = addLimb("LeftFoot", Vector3.new(0.85, 1.9, 0.85), Vector3.new(-0.55, 1.0, 0))

	local function motor(p0: BasePart, p1: BasePart, c0: CFrame, jointName: string)
		local m = Instance.new("Motor6D")
		m.Name = jointName
		m.Part0 = p0
		m.Part1 = p1
		m.C0 = c0
		m.Parent = p0
	end

	motor(hrp, lowerTorso, CFrame.new(0, -0.7, 0), "Root")
	motor(lowerTorso, upperTorso, CFrame.new(0, 1.1, 0), "Waist")
	motor(upperTorso, head, CFrame.new(0, 1.35, 0), "Neck")
	motor(upperTorso, rightHand, CFrame.new(1.45, -0.3, 0), "RightShoulder")
	motor(upperTorso, leftHand, CFrame.new(-1.45, -0.3, 0), "LeftShoulder")
	motor(lowerTorso, rightFoot, CFrame.new(0.55, -1.3, 0), "RightHip")
	motor(lowerTorso, leftFoot, CFrame.new(-0.55, -1.3, 0), "LeftHip")

	local hum = Instance.new("Humanoid")
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.WalkSpeed = if isBoss then 24 else 20
	hum.JumpPower = 55
	hum.Parent = model

	-- Overhead Nameplate & HP/Poise HUD
	local bb = Instance.new("BillboardGui")
	bb.Name = "NPCStatusBillboard"
	bb.Size = UDim2.fromOffset(if isBoss then 240 else 170, 44)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.MaxDistance = if isBoss then 180 else 95
	bb.Parent = head

	local title = Instance.new("TextLabel")
	title.Name = "TitleLabel"
	title.Size = UDim2.fromScale(1, 0.55)
	title.BackgroundTransparency = 1
	title.Text = displayName
	title.TextColor3 = if isBoss
		then Color3.fromRGB(255, 200, 75)
		else Color3.fromRGB(235, 230, 215)
	title.Font = Enum.Font.RobotoMono
	title.TextScaled = true
	title.Parent = bb

	local hpBack = Instance.new("Frame")
	hpBack.Size = UDim2.fromScale(0.9, 0.24)
	hpBack.Position = UDim2.fromScale(0.05, 0.62)
	hpBack.BackgroundColor3 = Color3.fromRGB(30, 24, 24)
	hpBack.BorderSizePixel = 0
	hpBack.Parent = bb

	local hpFill = Instance.new("Frame")
	hpFill.Name = "HPFill"
	hpFill.Size = UDim2.fromScale(1, 1)
	hpFill.BackgroundColor3 = if isBoss
		then Color3.fromRGB(235, 85, 55)
		else Color3.fromRGB(205, 70, 60)
	hpFill.BorderSizePixel = 0
	hpFill.Parent = hpBack

	model:GetAttributeChangedSignal("HP"):Connect(function()
		local hp = (model:GetAttribute("HP") :: number?) or 0
		local maxHp = math.max(1, (model:GetAttribute("MaxHP") :: number?) or 100)
		hpFill.Size = UDim2.fromScale(math.clamp(hp / maxHp, 0, 1), 1)
	end)

	CollectionService:AddTag(model, Constants.TAGS.NPCWarrior)
	return model
end

local function getEquippedWeaponSlots(loadout: Types.LimbLoadout): { LimbSlot }
	local slots: { LimbSlot } = {}
	for _, slot in Constants.LIMB_SLOTS do
		if (loadout :: any)[slot] ~= nil then
			table.insert(slots, slot)
		end
	end
	return slots
end

local function spawnAtPoint(spawnInfo: WorldBuilderService.NPCSpawnPoint)
	local arch = Constants.NPC_ARCHETYPES[spawnInfo.archetypeId]
	if not arch then
		return
	end

	local folder = Workspace:FindFirstChild("Facility07")
	local model = buildNpcRigModel(arch.displayName, spawnInfo.position, arch.isBoss)
	model.Parent = folder or Workspace

	-- Special aerial rafters suspension for THE FOURTH HAND!
	if spawnInfo.archetypeId == "TheFourthHand" and model.PrimaryPart then
		local alignPos = Instance.new("AlignPosition")
		alignPos.Name = "RaftersHoverAnchor"
		alignPos.Mode = Enum.PositionAlignmentMode.OneAttachment
		local att = Instance.new("Attachment")
		att.Parent = model.PrimaryPart
		alignPos.Attachment0 = att
		alignPos.Position = spawnInfo.position
		alignPos.MaxForce = 45000
		alignPos.Responsiveness = 14
		alignPos.Parent = model.PrimaryPart

		local alignOri = Instance.new("AlignOrientation")
		alignOri.Name = "InvertedRaftersPose"
		alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
		alignOri.Attachment0 = att
		-- Inverted suspension beneath the processing plant rafters!
		alignOri.CFrame = CFrame.Angles(0, 0, math.rad(180))
		alignOri.MaxTorque = 35000
		alignOri.Responsiveness = 16
		alignOri.Parent = model.PrimaryPart
	end

	local rec = CombatService.registerNPC(model, spawnInfo.archetypeId, function(_deadRec, _killer)
		activeNpcs[spawnInfo.id] = nil
		if model.Parent then
			model:Destroy()
		end
		task.delay(spawnInfo.respawnSec, function()
			spawnAtPoint(spawnInfo)
		end)
	end)

	activeNpcs[spawnInfo.id] = {
		spawnInfo = spawnInfo,
		model = model,
		record = rec,
		nextDecisionAt = 0,
	}
end

local function findClosestTargetPlayer(
	npc: ActiveNPC,
	aggroRadius: number
): (Player?, BasePart?, number)
	local npcRoot = npc.model.PrimaryPart
	if not npcRoot then
		return nil, nil, math.huge
	end
	local arch = Constants.NPC_ARCHETYPES[npc.spawnInfo.archetypeId]
	local director = PeaceDirectorService.getState()

	local bestPlr: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDist = aggroRadius

	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local pRoot = char and char:FindFirstChild("HumanoidRootPart")
		local prof = PlayerDataService.getProfile(plr)
		if pRoot and pRoot:IsA("BasePart") and prof then
			-- Friendly claimed kingdom guards do not attack their own sovereign unless Grand Alliance Siege!
			local isClaimedAlly = arch
				and arch.kingdom ~= nil
				and prof.claimedKingdoms[tostring(arch.kingdom)] == true
				and not arch.isBoss
				and director.epoch ~= "GrandAllianceSiege"

			-- Enclave Scholars are peaceful unless attacked or during Grand Alliance Siege
			local isPeacefulScholar = (npc.spawnInfo.archetypeId == "EnclaveScholar")
				and (npc.record.snapshot.hp >= npc.record.snapshot.maxHp)
				and director.epoch ~= "GrandAllianceSiege"

			if not isClaimedAlly and not isPeacefulScholar then
				local d = (pRoot.Position - npcRoot.Position).Magnitude
				if d < bestDist then
					bestDist = d
					bestPlr = plr
					bestRoot = pRoot
				end
			end
		end
	end
	return bestPlr, bestRoot, bestDist
end

function KingdomAIService.init()
	for _, sp in WorldBuilderService.getNPCSpawns() do
		spawnAtPoint(sp)
	end

	-- 8 Hz Tactical AI Loop
	task.spawn(function()
		while true do
			task.wait(0.125)
			local now = Workspace:GetServerTimeNow()
			local director = PeaceDirectorService.getState()
			local isSiege = (director.epoch == "GrandAllianceSiege")
			local cultPanicked = PeaceDirectorService.isCultPanicked()

			for _, npc in activeNpcs do
				local root = npc.model.PrimaryPart
				local hum = npc.model:FindFirstChildOfClass("Humanoid")
				local arch = Constants.NPC_ARCHETYPES[npc.spawnInfo.archetypeId]
				if root and hum and arch and npc.record.snapshot.hp > 0 then
					local aggroRange = if isSiege
						then 240
						elseif cultPanicked and arch.kingdom == "OrderOfTheConveyor" then 140
						elseif arch.isBoss then 85
						else 52

					local targetPlr, targetRoot, dist = findClosestTargetPlayer(npc, aggroRange)

					if targetPlr and targetRoot then
						if npc.spawnInfo.archetypeId == "TheFourthHand" then
							-- Aerial inverted stalking through the Rafters Abyss!
							local hover = root:FindFirstChild("RaftersHoverAnchor")
							local pose = root:FindFirstChild("InvertedRaftersPose")
							if hover and hover:IsA("AlignPosition") then
								local clampedTarget = Vector3.new(
									math.clamp(targetRoot.Position.X, -65, 65),
									math.clamp(targetRoot.Position.Y + 3.5, 95, 138),
									math.clamp(targetRoot.Position.Z, -65, 65)
								)
								hover.Position = clampedTarget
							end
							if pose and pose:IsA("AlignOrientation") then
								pose.CFrame = CFrame.lookAt(root.Position, targetRoot.Position)
									* CFrame.Angles(0, 0, math.rad(180))
							end
						else
							-- Ground/branch pursuit + athletic leap if target is above!
							hum:MoveTo(targetRoot.Position)
							if
								targetRoot.Position.Y > root.Position.Y + 7
								and math.random() < 0.25
							then
								hum.Jump = true
								root.AssemblyLinearVelocity = (targetRoot.Position - root.Position).Unit
										* 38
									+ Vector3.new(0, 32, 0)
							end
						end

						-- Swordfighting Combat Decisions
						if dist <= 13 and now >= npc.nextDecisionAt then
							local slots = getEquippedWeaponSlots(arch.loadout)
							if #slots > 0 then
								local chosenSlot = slots[math.random(1, #slots)]
								local chosenDir = DIRECTIONS[math.random(1, #DIRECTIONS)]
								local roll = math.random()

								if roll < 0.24 then
									CombatService.executeEntityAttack(
										npc.record,
										chosenSlot,
										"Parry",
										chosenDir,
										nil
									)
									npc.nextDecisionAt = now + 0.35
								elseif
									roll < 0.44
									and #arch.techniques > 0
									and npc.record.snapshot.stamina >= 40
								then
									CombatService.executeEntityAttack(
										npc.record,
										chosenSlot,
										"Signature",
										"Vertical",
										nil
									)
									npc.nextDecisionAt = now + 1.15
								elseif roll < 0.68 then
									CombatService.executeEntityAttack(
										npc.record,
										chosenSlot,
										"Light",
										chosenDir,
										nil
									)
									-- Multi-limb bosses immediately chain a second limb!
									if arch.isBoss and #slots >= 2 then
										local secondSlot =
											slots[(math.random(1, #slots - 1) % #slots) + 1]
										CombatService.executeEntityAttack(
											npc.record,
											secondSlot,
											"Light",
											DIRECTIONS[math.random(1, #DIRECTIONS)],
											nil
										)
									end
									npc.nextDecisionAt = now + (if arch.isBoss then 0.48 else 0.72)
								else
									CombatService.executeEntityAttack(
										npc.record,
										chosenSlot,
										"Heavy",
										chosenDir,
										nil
									)
									npc.nextDecisionAt = now + 0.95
								end
							end
						end
					else
						-- Return to patrol post
						if (root.Position - npc.spawnInfo.position).Magnitude > 22 then
							if npc.spawnInfo.archetypeId == "TheFourthHand" then
								local hover = root:FindFirstChild("RaftersHoverAnchor")
								if hover and hover:IsA("AlignPosition") then
									hover.Position = npc.spawnInfo.position
								end
							else
								hum:MoveTo(npc.spawnInfo.position)
							end
						end
					end
				end
			end
		end
	end)
end

return KingdomAIService
