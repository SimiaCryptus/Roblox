--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(ReplicatedStorage.Shared.Constants)
local EssenceCalculator = require(ReplicatedStorage.Shared.EssenceCalculator)
local LimbBudget = require(ReplicatedStorage.Shared.LimbBudget)
local Types = require(ReplicatedStorage.Shared.Types)

type LimbLoadout = Types.LimbLoadout
type LimbSlot = Types.LimbSlot

local RigService = {}

local FUR_COLOR = Color3.fromRGB(108, 74, 48)
local MUZZLE_COLOR = Color3.fromRGB(184, 142, 108)

local SLOT_PART_CANDIDATES: { [LimbSlot]: { string } } = {
	RightHand = { "RightHand", "Right Arm" },
	LeftHand = { "LeftHand", "Left Arm" },
	RightFoot = { "RightFoot", "Right Leg" },
	LeftFoot = { "LeftFoot", "Left Leg" },
	Tail = { "TailTip", "LowerTorso", "Torso" },
	Mouth = { "Head" },
}

local function findLimbPart(character: Model, slot: LimbSlot): BasePart?
	local names = SLOT_PART_CANDIDATES[slot]
	if not names then
		return nil
	end
	for _, partName in names do
		local found = character:FindFirstChild(partName, true)
		if found and found:IsA("BasePart") then
			return found
		end
	end
	return character.PrimaryPart
end

local function makePart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function weldParts(part0: BasePart, part1: BasePart, c0: CFrame, name: string): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.Parent = part0
	return m
end

function RigService.buildWeaponModel(weaponId: string): Model
	local model = Instance.new("Model")
	model.Name = `Weapon_{weaponId}`

	local handle = makePart(
		"Handle",
		Vector3.new(0.25, 1.1, 0.25),
		Color3.fromRGB(72, 52, 38),
		Enum.Material.Wood,
		model
	)
	model.PrimaryPart = handle

	if weaponId == "RustedRebar" then
		handle.Color = Color3.fromRGB(115, 68, 42)
		handle.Material = Enum.Material.CorrodedMetal
		local blade = makePart(
			"Blade",
			Vector3.new(0.22, 3.2, 0.22),
			Color3.fromRGB(132, 76, 46),
			Enum.Material.CorrodedMetal,
			model
		)
		weldParts(handle, blade, CFrame.new(0, 2.0, 0), "BladeWeld")
	elseif weaponId == "AluminumVentBlade" then
		local blade = makePart(
			"Blade",
			Vector3.new(0.12, 3.6, 0.45),
			Color3.fromRGB(195, 205, 212),
			Enum.Material.DiamondPlate,
			model
		)
		weldParts(handle, blade, CFrame.new(0, 2.2, 0), "BladeWeld")
	elseif weaponId == "Spear" then
		handle.Size = Vector3.new(0.24, 5.8, 0.24)
		local tip = makePart(
			"Blade",
			Vector3.new(0.18, 2.2, 0.42),
			Color3.fromRGB(210, 216, 224),
			Enum.Material.Metal,
			model
		)
		weldParts(handle, tip, CFrame.new(0, 3.8, 0), "BladeWeld")
	elseif weaponId == "Shield" then
		local plate = makePart(
			"ShieldPlate",
			Vector3.new(0.25, 2.8, 2.4),
			Color3.fromRGB(125, 134, 145),
			Enum.Material.Metal,
			model
		)
		weldParts(handle, plate, CFrame.new(-0.25, 0, 0), "PlateWeld")
	elseif weaponId == "CurvedHookBlades" then
		local guard = makePart(
			"Guard",
			Vector3.new(0.3, 0.2, 0.9),
			Color3.fromRGB(80, 86, 95),
			Enum.Material.Metal,
			model
		)
		weldParts(handle, guard, CFrame.new(0, 0.6, 0), "GuardWeld")
		local blade = makePart(
			"Blade",
			Vector3.new(0.14, 3.6, 0.38),
			Color3.fromRGB(200, 212, 225),
			Enum.Material.Metal,
			model
		)
		weldParts(handle, blade, CFrame.new(0, 2.35, 0), "BladeWeld")
		local hook = makePart(
			"HookProng",
			Vector3.new(0.14, 0.4, 1.0),
			Color3.fromRGB(200, 212, 225),
			Enum.Material.Metal,
			model
		)
		weldParts(blade, hook, CFrame.new(0, 1.65, 0.45), "HookWeld")
	elseif weaponId == "SwordOfKings" or weaponId == "MonkeyKingsSword" then
		local isMythic = (weaponId == "MonkeyKingsSword")
		local bladeLen = if isMythic then 6.8 else 5.2
		local guard = makePart(
			"GoldGuard",
			Vector3.new(0.38, 0.32, if isMythic then 2.2 else 1.6),
			Color3.fromRGB(245, 198, 66),
			Enum.Material.Neon,
			model
		)
		weldParts(handle, guard, CFrame.new(0, 0.65, 0), "GuardWeld")
		local blade = makePart(
			"Blade",
			Vector3.new(0.18, bladeLen, if isMythic then 0.72 else 0.52),
			Color3.fromRGB(238, 242, 250),
			Enum.Material.Metal,
			model
		)
		weldParts(handle, blade, CFrame.new(0, 0.65 + bladeLen * 0.5, 0), "BladeWeld")
		local inlay = makePart(
			"GoldInlay",
			Vector3.new(0.20, bladeLen * 0.75, 0.16),
			Color3.fromRGB(255, 206, 72),
			Enum.Material.Neon,
			model
		)
		weldParts(blade, inlay, CFrame.new(0, -0.2, 0), "InlayWeld")
	elseif weaponId == "IndustrialBananaPeeler" then
		local head = makePart(
			"RotaryHousing",
			Vector3.new(0.45, 1.2, 0.9),
			Color3.fromRGB(235, 195, 45),
			Enum.Material.Metal,
			model
		)
		weldParts(handle, head, CFrame.new(0, 1.2, 0), "HousingWeld")
		local twin1 = makePart(
			"PeelerBladeA",
			Vector3.new(0.12, 3.4, 0.32),
			Color3.fromRGB(225, 232, 240),
			Enum.Material.Metal,
			model
		)
		local twin2 = makePart(
			"PeelerBladeB",
			Vector3.new(0.12, 3.4, 0.32),
			Color3.fromRGB(225, 232, 240),
			Enum.Material.Metal,
			model
		)
		weldParts(head, twin1, CFrame.new(0, 2.0, 0.28), "TwinAWeld")
		weldParts(head, twin2, CFrame.new(0, 2.0, -0.28), "TwinBWeld")
	else
		-- ShortSword, LongSword, BalancedDuelingSword
		local isLong = (weaponId == "LongSword")
		local isDuel = (weaponId == "BalancedDuelingSword")
		local bladeLen = if isLong then 4.8 elseif isDuel then 4.4 else 3.4
		local guardColor = if isDuel
			then Color3.fromRGB(205, 170, 90)
			else Color3.fromRGB(95, 102, 112)
		local guard = makePart(
			"Guard",
			Vector3.new(0.3, 0.22, if isDuel then 1.3 else 1.05),
			guardColor,
			Enum.Material.Metal,
			model
		)
		weldParts(handle, guard, CFrame.new(0, 0.6, 0), "GuardWeld")
		local blade = makePart(
			"Blade",
			Vector3.new(0.15, bladeLen, if isLong then 0.52 else 0.38),
			Color3.fromRGB(214, 222, 232),
			Enum.Material.Metal,
			model
		)
		weldParts(handle, blade, CFrame.new(0, 0.6 + bladeLen * 0.5, 0), "BladeWeld")
	end

	return model
end

function RigService.ensurePrimateAnatomy(character: Model, furTint: Color3?)
	if character:FindFirstChild("PrimateAnatomyFolder") then
		return
	end

	local fur = furTint or FUR_COLOR
	local folder = Instance.new("Folder")
	folder.Name = "PrimateAnatomyFolder"
	folder.Parent = character

	-- Tint organic body parts warm primate brown while preserving clothing/armor readability
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name ~= "HumanoidRootPart" then
			desc.Color = fur
		elseif desc:IsA("BodyColors") then
			desc.HeadColor3 = fur
			desc.TorsoColor3 = fur
			desc.LeftArmColor3 = fur
			desc.RightArmColor3 = fur
			desc.LeftLegColor3 = fur
			desc.RightLegColor3 = fur
		end
	end

	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		local muzzle = makePart(
			"PrimateMuzzle",
			Vector3.new(0.85, 0.55, 0.55),
			MUZZLE_COLOR,
			Enum.Material.SmoothPlastic,
			folder
		)
		weldParts(head, muzzle, CFrame.new(0, -0.18, -0.45), "MuzzleJoint")

		local earL = makePart(
			"LeftMonkeyEar",
			Vector3.new(0.22, 0.52, 0.45),
			MUZZLE_COLOR,
			Enum.Material.SmoothPlastic,
			folder
		)
		local earR = makePart(
			"RightMonkeyEar",
			Vector3.new(0.22, 0.52, 0.45),
			MUZZLE_COLOR,
			Enum.Material.SmoothPlastic,
			folder
		)
		weldParts(head, earL, CFrame.new(-0.65, 0.05, 0), "EarLJoint")
		weldParts(head, earR, CFrame.new(0.65, 0.05, 0), "EarRJoint")
	end

	-- Articulated 3-segment Prehensile Tail
	local lowerTorso = character:FindFirstChild("LowerTorso") or character:FindFirstChild("Torso")
	if lowerTorso and lowerTorso:IsA("BasePart") then
		local seg1 = makePart(
			"TailBase",
			Vector3.new(0.32, 0.32, 1.5),
			fur,
			Enum.Material.SmoothPlastic,
			folder
		)
		local seg2 = makePart(
			"TailMid",
			Vector3.new(0.27, 0.27, 1.5),
			fur,
			Enum.Material.SmoothPlastic,
			folder
		)
		local seg3 = makePart(
			"TailTip",
			Vector3.new(0.24, 0.24, 1.4),
			MUZZLE_COLOR,
			Enum.Material.SmoothPlastic,
			folder
		)
		-- Also expose TailTip directly findable under character hierarchy
		weldParts(
			lowerTorso,
			seg1,
			CFrame.new(0, -0.2, 0.95) * CFrame.Angles(math.rad(25), 0, 0),
			"TailJoint1"
		)
		weldParts(
			seg1,
			seg2,
			CFrame.new(0, 0, 1.35) * CFrame.Angles(math.rad(28), 0, 0),
			"TailJoint2"
		)
		weldParts(
			seg2,
			seg3,
			CFrame.new(0, 0, 1.30) * CFrame.Angles(math.rad(22), 0, 0),
			"TailJoint3"
		)

		local tailSocket = Instance.new("Attachment")
		tailSocket.Name = "TailTipSocket"
		tailSocket.Position = Vector3.new(0, 0, 0.65)
		tailSocket.Parent = seg3
	end
end

local function slotGripOffset(slot: LimbSlot): CFrame
	if slot == "RightHand" or slot == "LeftHand" then
		return CFrame.new(0, -0.35, -0.45) * CFrame.Angles(math.rad(-90), 0, 0)
	elseif slot == "RightFoot" or slot == "LeftFoot" then
		return CFrame.new(0, -0.35, -0.65) * CFrame.Angles(math.rad(-100), 0, 0)
	elseif slot == "Tail" then
		return CFrame.new(0, 0, 0.65) * CFrame.Angles(math.rad(-90), 0, math.rad(15))
	elseif slot == "Mouth" then
		return CFrame.new(0, -0.22, -0.85) * CFrame.Angles(0, 0, math.rad(90))
	end
	return CFrame.identity
end

function RigService.applyLoadoutAndScale(
	character: Model,
	loadout: LimbLoadout,
	totalEssence: number,
	armorId: string?,
	crownId: string?,
	unlockedTechniques: { [string]: boolean }?
)
	RigService.ensurePrimateAnatomy(character)

	local existingEquip = character:FindFirstChild("EquippedPrimateGear")
	if existingEquip then
		existingEquip:Destroy()
	end

	local equipFolder = Instance.new("Folder")
	equipFolder.Name = "EquippedPrimateGear"
	equipFolder.Parent = character

	local tierInfo = EssenceCalculator.getTierInfo(totalEssence)
	local hum = character:FindFirstChildOfClass("Humanoid")
	if hum then
		-- Apply scale smoothly on R15 scale values when present
		for _, scaleValueName in
			{ "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" }
		do
			local nv = hum:FindFirstChild(scaleValueName)
			if nv and nv:IsA("NumberValue") then
				nv.Value = tierInfo.scaleMultiplier
			end
		end
	end

	-- Mount all 6 limb weapon channels
	for _, slot in Constants.LIMB_SLOTS do
		local weaponId = LimbBudget.getWeaponInSlot(loadout, slot)
		if weaponId and Constants.WEAPONS[weaponId] then
			local hostPart = findLimbPart(character, slot)
			if hostPart then
				local weaponModel = RigService.buildWeaponModel(weaponId)
				weaponModel.Name = `Slot_{slot}_{weaponId}`
				weaponModel.Parent = equipFolder
				if weaponModel.PrimaryPart then
					weldParts(
						hostPart,
						weaponModel.PrimaryPart,
						slotGripOffset(slot),
						`{slot}GripMotor`
					)
				end
			end
		end
	end

	-- Mount Reinforced Steel Armor
	if armorId == "ReinforcedArmor" then
		local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
		if torso and torso:IsA("BasePart") then
			local chest = makePart(
				"ReinforcedChestplate",
				Vector3.new(2.15, 1.85, 1.25),
				Color3.fromRGB(115, 124, 136),
				Enum.Material.Metal,
				equipFolder
			)
			weldParts(torso, chest, CFrame.identity, "ArmorWeld")
		end
	end

	-- Mount Ceremonial Copper-Wire Crown
	if crownId == "CeremonialCrown" then
		local head = character:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			local crown = makePart(
				"CeremonialCrownRing",
				Vector3.new(1.35, 0.45, 1.35),
				Color3.fromRGB(224, 152, 62),
				Enum.Material.Metal,
				equipFolder
			)
			weldParts(head, crown, CFrame.new(0, 0.72, 0), "CrownWeld")
		end
	end

	-- Stamp live attributes onto character for client HUD, IK, and lock-on readability
	local armorPenalty = if armorId and Constants.GEAR[armorId]
		then Constants.GEAR[armorId].climbSpeedPenalty
		else 0
	local budget = LimbBudget.evaluate(
		loadout,
		unlockedTechniques,
		0,
		tierInfo.coordinationChannels,
		armorPenalty
	)

	character:SetAttribute("Essence", totalEssence)
	character:SetAttribute("EssenceTier", tierInfo.tier)
	character:SetAttribute("ScaleMultiplier", tierInfo.scaleMultiplier)
	character:SetAttribute("StanceId", budget.stanceId)
	character:SetAttribute("SignatureMoveId", budget.signatureMoveId)
	character:SetAttribute("ForcesCartwheel", budget.forcesCartwheel)
	character:SetAttribute("CanFreeClimb", budget.canFreeClimb)
	character:SetAttribute("CanBladeAnchorClimb", budget.canBladeAnchorClimb)
	character:SetAttribute("CanBrachiate", budget.canBrachiate)
	character:SetAttribute("CanTailHang", budget.canTailHang)
end

return RigService
