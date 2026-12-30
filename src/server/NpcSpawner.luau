--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)

local NpcSpawner = {}

export type JointEntry = {
	motor: Motor6D,
	baseC0: CFrame,
}

export type NpcRigEntry = {
	citizenId: string,
	model: Model,
	rootPart: BasePart,
	prompt: ProximityPrompt,
	nameLabel: TextLabel,
	stateLabel: TextLabel,
	leftHip: JointEntry?,
	rightHip: JointEntry?,
	leftShoulder: JointEntry?,
	rightShoulder: JointEntry?,
	walkPhase: number,
	lastActivity: Types.ActivityKind?,
	lastStatusBadge: string?,
}

export type TalkCallback = (player: Player, citizenId: string) -> ()

local function toColor3(rgb: Types.Rgb): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function weldAccessoryPart(
	parent: Instance,
	attachTo: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.Massless = true
	part.Anchored = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = attachTo.CFrame * offset
	part.Parent = parent

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = attachTo
	weld.Part1 = part
	weld.Parent = part
	return part
end

local function attachProceduralHeadgear(model: Model, citizen: Types.Citizen)
	local headInst = model:FindFirstChild("Head")
	if headInst == nil or not headInst:IsA("BasePart") then
		return
	end
	local head = headInst :: BasePart
	local hairColor = toColor3(citizen.outfit.hairColor)
	local accColor = toColor3(citizen.outfit.accessoryColor)
	local kind = citizen.outfit.accessoryKind

	local folder = Instance.new("Folder")
	folder.Name = "ProceduralProps"
	folder.Parent = model

	-- Base stylized hair tuft unless wearing full beanie/cap
	if kind == "None" or kind == "Glasses" or kind == "Headphones" then
		weldAccessoryPart(
			folder,
			head,
			"HairTop",
			Vector3.new(1.3, 0.45, 1.35),
			CFrame.new(0, 0.62, 0.02),
			hairColor,
			Enum.Material.SmoothPlastic
		)
	end

	if kind == "Cap" then
		weldAccessoryPart(
			folder,
			head,
			"CapDome",
			Vector3.new(1.35, 0.5, 1.35),
			CFrame.new(0, 0.6, 0),
			accColor,
			Enum.Material.Fabric
		)
		weldAccessoryPart(
			folder,
			head,
			"CapBrim",
			Vector3.new(1.25, 0.14, 0.75),
			CFrame.new(0, 0.42, -0.82),
			accColor,
			Enum.Material.Fabric
		)
	elseif kind == "Beanie" then
		weldAccessoryPart(
			folder,
			head,
			"Beanie",
			Vector3.new(1.38, 0.68, 1.38),
			CFrame.new(0, 0.62, 0),
			accColor,
			Enum.Material.Fabric
		)
	elseif kind == "Glasses" then
		weldAccessoryPart(
			folder,
			head,
			"GlassesFrame",
			Vector3.new(1.22, 0.26, 0.16),
			CFrame.new(0, 0.1, -0.58),
			Color3.fromRGB(32, 36, 44),
			Enum.Material.Metal
		)
	elseif kind == "Headphones" then
		weldAccessoryPart(
			folder,
			head,
			"Headband",
			Vector3.new(1.48, 0.18, 0.28),
			CFrame.new(0, 0.68, 0),
			accColor,
			Enum.Material.SmoothPlastic
		)
		weldAccessoryPart(
			folder,
			head,
			"EarL",
			Vector3.new(0.24, 0.52, 0.52),
			CFrame.new(-0.72, 0.05, 0),
			accColor,
			Enum.Material.SmoothPlastic
		)
		weldAccessoryPart(
			folder,
			head,
			"EarR",
			Vector3.new(0.24, 0.52, 0.52),
			CFrame.new(0.72, 0.05, 0),
			accColor,
			Enum.Material.SmoothPlastic
		)
	end
end

local function buildProceduralDescription(citizen: Types.Citizen): HumanoidDescription
	local desc = Instance.new("HumanoidDescription")
	local skin = toColor3(citizen.outfit.skinColor)
	local shirt = toColor3(citizen.outfit.shirtColor)
	local pants = toColor3(citizen.outfit.pantsColor)

	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.TorsoColor = shirt
	desc.LeftLegColor = pants
	desc.RightLegColor = pants

	desc.HeightScale = 0.95 + ((citizen.index % 5) * 0.03)
	desc.WidthScale = 0.94 + ((citizen.index % 4) * 0.04)
	desc.DepthScale = 0.96 + ((citizen.index % 3) * 0.03)
	return desc
end

local function buildFallbackPartModel(citizen: Types.Citizen): Model
	local model = Instance.new("Model")
	local skin = toColor3(citizen.outfit.skinColor)
	local shirt = toColor3(citizen.outfit.shirtColor)
	local pants = toColor3(citizen.outfit.pantsColor)

	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = false
	hrp.Parent = model

	local torso = Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.Size = Vector3.new(2, 2, 1)
	torso.Color = shirt
	torso.CanCollide = false
	torso.Massless = true
	torso.CFrame = hrp.CFrame
	torso.Parent = model

	local rootJoint = Instance.new("Motor6D")
	rootJoint.Name = "Root"
	rootJoint.Part0 = hrp
	rootJoint.Part1 = torso
	rootJoint.Parent = hrp

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.2, 1.2, 1.2)
	head.Color = skin
	head.CanCollide = false
	head.Massless = true
	head.CFrame = hrp.CFrame * CFrame.new(0, 1.6, 0)
	head.Parent = model

	local neck = Instance.new("Motor6D")
	neck.Name = "Neck"
	neck.Part0 = torso
	neck.Part1 = head
	neck.C0 = CFrame.new(0, 1.6, 0)
	neck.Parent = torso

	local function addLimb(
		name: string,
		motorName: string,
		size: Vector3,
		color: Color3,
		c0: CFrame,
		c1: CFrame
	)
		local limb = Instance.new("Part")
		limb.Name = name
		limb.Size = size
		limb.Color = color
		limb.CanCollide = false
		limb.Massless = true
		limb.CFrame = torso.CFrame * c0 * c1:Inverse()
		limb.Parent = model

		local motor = Instance.new("Motor6D")
		motor.Name = motorName
		motor.Part0 = torso
		motor.Part1 = limb
		motor.C0 = c0
		motor.C1 = c1
		motor.Parent = limb
	end

	addLimb(
		"LeftUpperArm",
		"LeftShoulder",
		Vector3.new(0.8, 1.9, 0.8),
		skin,
		CFrame.new(-1.45, 0.75, 0),
		CFrame.new(0, 0.75, 0)
	)
	addLimb(
		"RightUpperArm",
		"RightShoulder",
		Vector3.new(0.8, 1.9, 0.8),
		skin,
		CFrame.new(1.45, 0.75, 0),
		CFrame.new(0, 0.75, 0)
	)
	addLimb(
		"LeftUpperLeg",
		"LeftHip",
		Vector3.new(0.9, 2.0, 0.9),
		pants,
		CFrame.new(-0.52, -1.0, 0),
		CFrame.new(0, 1.0, 0)
	)
	addLimb(
		"RightUpperLeg",
		"RightHip",
		Vector3.new(0.9, 2.0, 0.9),
		pants,
		CFrame.new(0.52, -1.0, 0),
		CFrame.new(0, 1.0, 0)
	)

	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model

	model.PrimaryPart = hrp
	return model
end

local function createCharacterModel(citizen: Types.Citizen, friendDesc: HumanoidDescription?): Model
	local descToUse = if friendDesc ~= nil then friendDesc else buildProceduralDescription(citizen)
	local ok, createdModel = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(descToUse, Enum.HumanoidRigType.R15)
	end)

	local model: Model
	if ok and createdModel ~= nil then
		model = createdModel
		if friendDesc == nil then
			attachProceduralHeadgear(model, citizen)
		end
	else
		model = buildFallbackPartModel(citizen)
		attachProceduralHeadgear(model, citizen)
	end

	model.Name = citizen.id .. "_" .. citizen.displayName

	-- Configure physics so root part is deterministically CFrame-driven and limbs never block doorways
	local hrpInst = model:FindFirstChild("HumanoidRootPart")
	local rootPart: BasePart
	if hrpInst ~= nil and hrpInst:IsA("BasePart") then
		rootPart = hrpInst
	elseif model.PrimaryPart ~= nil then
		rootPart = model.PrimaryPart
	else
		local fallbackRoot = Instance.new("Part")
		fallbackRoot.Name = "HumanoidRootPart"
		fallbackRoot.Size = Vector3.new(2, 2, 1)
		fallbackRoot.Transparency = 1
		fallbackRoot.Parent = model
		rootPart = fallbackRoot
	end
	model.PrimaryPart = rootPart

	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc == rootPart then
				desc.Anchored = true
				desc.CanCollide = false
			else
				desc.Anchored = false
				desc.CanCollide = false
				desc.Massless = true
			end
		elseif desc:IsA("Humanoid") then
			desc.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			desc.EvaluateStateMachine = false
		elseif desc:IsA("Script") or desc:IsA("LocalScript") then
			desc:Destroy()
		end
	end

	return model
end

local function findJoint(model: Model, motorName: string): JointEntry?
	local found = model:FindFirstChild(motorName, true)
	if found ~= nil and found:IsA("Motor6D") then
		return {
			motor = found,
			baseC0 = found.C0,
		}
	end
	return nil
end

local function formatOverheadTitle(citizen: Types.Citizen): string
	if citizen.origin == "Friend" then
		return string.format("[FRIEND] %s", citizen.displayName)
	end
	return citizen.displayName
end

local function createOverheadAndPrompt(
	model: Model,
	rootPart: BasePart,
	citizen: Types.Citizen,
	onTalk: TalkCallback
): (ProximityPrompt, TextLabel, TextLabel)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TalkPrompt"
	prompt.ActionText = "Diagnostic Report"
	prompt.ObjectText = citizen.displayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 13
	prompt.RequiresLineOfSight = false
	prompt.Parent = rootPart

	prompt.Triggered:Connect(function(player: Player)
		onTalk(player, citizen.id)
	end)

	local headOrRoot = model:FindFirstChild("Head")
	local adornee: BasePart = if headOrRoot ~= nil and headOrRoot:IsA("BasePart")
		then headOrRoot
		else rootPart

	local bGui = Instance.new("BillboardGui")
	bGui.Name = "CitizenTag"
	bGui.Adornee = adornee
	bGui.Size = UDim2.fromOffset(170, 44)
	bGui.StudsOffset = Vector3.new(0, 2.4, 0)
	bGui.MaxDistance = 65
	bGui.AlwaysOnTop = false
	bGui.Parent = model

	local container = Instance.new("Frame")
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
	container.BackgroundTransparency = 0.22
	container.BorderSizePixel = 0
	container.Parent = bGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 7)
	corner.Parent = container

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, -10, 0.5, 0)
	nameLabel.Position = UDim2.fromOffset(5, 2)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.GothamBold
	nameLabel.Text = formatOverheadTitle(citizen)
	nameLabel.TextColor3 = if citizen.origin == "Friend"
		then Color3.fromRGB(116, 228, 255)
		else Color3.fromRGB(240, 242, 246)
	nameLabel.TextSize = 12
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = container

	local stateLabel = Instance.new("TextLabel")
	stateLabel.Size = UDim2.new(1, -10, 0.45, 0)
	stateLabel.Position = UDim2.new(0, 5, 0.5, 0)
	stateLabel.BackgroundTransparency = 1
	stateLabel.Font = Enum.Font.Code
	stateLabel.Text = citizen.activity
	stateLabel.TextColor3 = Color3.fromRGB(186, 202, 220)
	stateLabel.TextSize = 11
	stateLabel.TextTruncate = Enum.TextTruncate.AtEnd
	stateLabel.Parent = container

	return prompt, nameLabel, stateLabel
end

function NpcSpawner.createCitizensFolder(): Folder
	local existing = Workspace:FindFirstChild("ProceduralCitizens")
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ProceduralCitizens"
	folder.Parent = Workspace
	return folder
end

function NpcSpawner.spawnCitizen(
	folder: Folder,
	citizen: Types.Citizen,
	friendDesc: HumanoidDescription?,
	onTalk: TalkCallback
): NpcRigEntry
	local model = createCharacterModel(citizen, friendDesc)
	local rootPart = model.PrimaryPart :: BasePart
	rootPart.CFrame = CFrame.new(citizen.position.x, citizen.position.y + 3.0, citizen.position.z)
		* CFrame.Angles(0, math.rad(citizen.facingYawDeg), 0)
	model.Parent = folder

	local prompt, nameLabel, stateLabel = createOverheadAndPrompt(model, rootPart, citizen, onTalk)

	local entry: NpcRigEntry = {
		citizenId = citizen.id,
		model = model,
		rootPart = rootPart,
		prompt = prompt,
		nameLabel = nameLabel,
		stateLabel = stateLabel,
		leftHip = findJoint(model, "LeftHip"),
		rightHip = findJoint(model, "RightHip"),
		leftShoulder = findJoint(model, "LeftShoulder"),
		rightShoulder = findJoint(model, "RightShoulder"),
		walkPhase = (citizen.index * 1.37) % (math.pi * 2),
		lastActivity = nil,
		lastStatusBadge = nil,
	}
	return entry
end

local BADGE_BY_ACTIVITY: { [Types.ActivityKind]: { text: string, color: Color3 } } = {
	Sleeping = { text = "Zzz Sleeping", color = Color3.fromRGB(152, 174, 248) },
	WakingUp = { text = "Waking Up", color = Color3.fromRGB(246, 214, 122) },
	CommutingToWork = { text = "-> Commuting to Work", color = Color3.fromRGB(128, 218, 250) },
	Working = { text = "Working Shift", color = Color3.fromRGB(116, 232, 158) },
	SeekingToilet = { text = "Heading to WC", color = Color3.fromRGB(252, 186, 92) },
	Pooping = { text = "In Restroom (Pooping)", color = Color3.fromRGB(246, 132, 98) },
	CommutingHome = { text = "-> Heading Home", color = Color3.fromRGB(184, 212, 246) },
	RelaxingAtHome = { text = "At Home", color = Color3.fromRGB(204, 214, 224) },
}

local function setJointAngleX(joint: JointEntry?, angleRad: number)
	if joint ~= nil then
		joint.motor.C0 = joint.baseC0 * CFrame.Angles(angleRad, 0, 0)
	end
end

function NpcSpawner.updateRigPose(
	entry: NpcRigEntry,
	citizen: Types.Citizen,
	realDt: number,
	timeScale: number
)
	local act = citizen.activity
	local px = citizen.position.x
	local pz = citizen.position.z
	local yawRad = math.rad(citizen.facingYawDeg)

	local isWalking = (act == "CommutingToWork" or act == "CommutingHome" or act == "SeekingToilet")
	local isSeated = (act == "Working" or act == "Pooping" or act == "RelaxingAtHome")

	if act == "Sleeping" then
		-- Lie horizontally on the mattress facing upward
		entry.rootPart.CFrame = CFrame.new(px, 2.25, pz)
			* CFrame.Angles(0, yawRad, 0)
			* CFrame.Angles(math.rad(90), 0, 0)
		if entry.lastActivity ~= act then
			setJointAngleX(entry.leftHip, 0)
			setJointAngleX(entry.rightHip, 0)
			setJointAngleX(entry.leftShoulder, 0)
			setJointAngleX(entry.rightShoulder, 0)
		end
	elseif isSeated then
		local seatHeight = if act == "Working" then 2.55 elseif act == "Pooping" then 2.35 else 2.3
		local seatZShift = if act == "Working" then 0.3 elseif act == "Pooping" then 0.45 else 0
		entry.rootPart.CFrame = CFrame.new(px, seatHeight, pz)
			* CFrame.Angles(0, yawRad, 0)
			* CFrame.new(0, 0, seatZShift)

		if entry.lastActivity ~= act then
			setJointAngleX(entry.leftHip, math.rad(82))
			setJointAngleX(entry.rightHip, math.rad(82))
			local armPitch = if act == "Working" then math.rad(55) else math.rad(22)
			setJointAngleX(entry.leftShoulder, armPitch)
			setJointAngleX(entry.rightShoulder, armPitch)
		end
	elseif isWalking and timeScale > 0 then
		local cycleRate = math.clamp(7.0 + timeScale * 1.4, 7.0, 22.0)
		entry.walkPhase = (entry.walkPhase + realDt * cycleRate) % (math.pi * 2)
		local swing = math.sin(entry.walkPhase) * math.rad(34)
		local bob = math.abs(math.cos(entry.walkPhase)) * 0.14

		entry.rootPart.CFrame = CFrame.new(px, 3.25 + bob, pz) * CFrame.Angles(0, yawRad, 0)
		setJointAngleX(entry.leftHip, swing)
		setJointAngleX(entry.rightHip, -swing)
		setJointAngleX(entry.leftShoulder, -swing * 0.75)
		setJointAngleX(entry.rightShoulder, swing * 0.75)
	else
		entry.rootPart.CFrame = CFrame.new(px, 3.25, pz) * CFrame.Angles(0, yawRad, 0)
		if entry.lastActivity ~= act then
			setJointAngleX(entry.leftHip, 0)
			setJointAngleX(entry.rightHip, 0)
			setJointAngleX(entry.leftShoulder, 0)
			setJointAngleX(entry.rightShoulder, 0)
		end
	end

	entry.lastActivity = act

	-- Update overhead state badge only when changed
	local badgeSpec = BADGE_BY_ACTIVITY[act]
	local badgeText = if citizen.interruptReason ~= nil and act == "SeekingToilet"
		then "URGENT: Heading to WC!"
		else badgeSpec.text
	if entry.lastStatusBadge ~= badgeText then
		entry.lastStatusBadge = badgeText
		entry.stateLabel.Text = badgeText
		entry.stateLabel.TextColor3 = if citizen.interruptReason ~= nil
				and act == "SeekingToilet"
			then Color3.fromRGB(255, 106, 106)
			else badgeSpec.color
	end
end

return NpcSpawner
