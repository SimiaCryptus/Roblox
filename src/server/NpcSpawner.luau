--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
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
	headOrRoot: BasePart,
	prompt: ProximityPrompt,
	nameLabel: TextLabel,
	stateLabel: TextLabel,
	speechGui: BillboardGui,
	speechLabel: TextLabel,
	speechToken: number,
	leftHip: JointEntry?,
	rightHip: JointEntry?,
	leftShoulder: JointEntry?,
	rightShoulder: JointEntry?,
	walkPhase: number,
	eatPhase: number,
	lastActivity: Types.ActivityKind?,
	lastDriving: boolean?,
	lastStatusBadge: string?,
	lastAppliedPos: Vector3?,
	lastAppliedYaw: number?,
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
	model:SetAttribute("CitizenId", citizen.id)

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
			desc.CanQuery = true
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

local function createInteractionAndOverhead(
	model: Model,
	rootPart: BasePart,
	citizen: Types.Citizen,
	onTalk: TalkCallback
): (
	BasePart,
	ProximityPrompt,
	TextLabel,
	TextLabel,
	BillboardGui,
	TextLabel
)
	local headInst = model:FindFirstChild("Head")
	local headOrRoot: BasePart = if headInst ~= nil and headInst:IsA("BasePart")
		then headInst
		else rootPart

	local promptAttachment = Instance.new("Attachment")
	promptAttachment.Name = "TalkPromptAttachment"
	promptAttachment.Position = Vector3.new(0, 0.8, 0)
	promptAttachment.Parent = rootPart

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TalkPrompt"
	prompt.ActionText = "Talk / Diagnostic"
	prompt.ObjectText = citizen.displayName
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.ClickablePrompt = true
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt:SetAttribute("CitizenId", citizen.id)
	prompt.Parent = promptAttachment

	prompt.Triggered:Connect(function(player: Player)
		onTalk(player, citizen.id)
	end)

	local clickDetector = Instance.new("ClickDetector")
	clickDetector.Name = "TalkClickDetector"
	clickDetector.MaxActivationDistance = 26
	clickDetector.Parent = model

	clickDetector.MouseClick:Connect(function(player: Player)
		onTalk(player, citizen.id)
	end)

	local bGui = Instance.new("BillboardGui")
	bGui.Name = "CitizenTag"
	bGui.Adornee = headOrRoot
	bGui.Size = UDim2.fromOffset(180, 44)
	bGui.StudsOffset = Vector3.new(0, 2.3, 0)
	bGui.MaxDistance = 72
	bGui.AlwaysOnTop = false
	bGui.Parent = model

	local container = Instance.new("Frame")
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
	container.BackgroundTransparency = 0.2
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

	local speechGui = Instance.new("BillboardGui")
	speechGui.Name = "SpeechBubbleGui"
	speechGui.Adornee = headOrRoot
	speechGui.Size = UDim2.fromOffset(304, 88)
	speechGui.StudsOffset = Vector3.new(0, 4.9, 0)
	speechGui.MaxDistance = 80
	speechGui.AlwaysOnTop = true
	speechGui.Enabled = false
	speechGui.Parent = model

	local speechCard = Instance.new("Frame")
	speechCard.Size = UDim2.fromScale(1, 1)
	speechCard.BackgroundColor3 = Color3.fromRGB(248, 250, 255)
	speechCard.BorderSizePixel = 0
	speechCard.Parent = speechGui

	local speechCorner = Instance.new("UICorner")
	speechCorner.CornerRadius = UDim.new(0, 10)
	speechCorner.Parent = speechCard

	local speechStroke = Instance.new("UIStroke")
	speechStroke.Color = Color3.fromRGB(58, 128, 198)
	speechStroke.Thickness = 2
	speechStroke.Parent = speechCard

	local speechLabel = Instance.new("TextLabel")
	speechLabel.Size = UDim2.new(1, -16, 1, -12)
	speechLabel.Position = UDim2.fromOffset(8, 6)
	speechLabel.BackgroundTransparency = 1
	speechLabel.Font = Enum.Font.GothamMedium
	speechLabel.Text = ""
	speechLabel.TextColor3 = Color3.fromRGB(20, 24, 34)
	speechLabel.TextSize = 12
	speechLabel.TextWrapped = true
	speechLabel.TextXAlignment = Enum.TextXAlignment.Left
	speechLabel.TextYAlignment = Enum.TextYAlignment.Center
	speechLabel.Parent = speechCard

	return headOrRoot, prompt, nameLabel, stateLabel, speechGui, speechLabel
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
	rootPart.CFrame = CFrame.new(citizen.position.x, citizen.position.y + 3.3, citizen.position.z)
		* CFrame.Angles(0, math.rad(citizen.facingYawDeg), 0)
	model.Parent = folder

	local headOrRoot, prompt, nameLabel, stateLabel, speechGui, speechLabel =
		createInteractionAndOverhead(model, rootPart, citizen, onTalk)

	local entry: NpcRigEntry = {
		citizenId = citizen.id,
		model = model,
		rootPart = rootPart,
		headOrRoot = headOrRoot,
		prompt = prompt,
		nameLabel = nameLabel,
		stateLabel = stateLabel,
		speechGui = speechGui,
		speechLabel = speechLabel,
		speechToken = 0,
		leftHip = findJoint(model, "LeftHip"),
		rightHip = findJoint(model, "RightHip"),
		leftShoulder = findJoint(model, "LeftShoulder"),
		rightShoulder = findJoint(model, "RightShoulder"),
		walkPhase = (citizen.index * 1.37) % (math.pi * 2),
		eatPhase = 0,
		lastActivity = nil,
		lastDriving = nil,
		lastStatusBadge = nil,
		lastAppliedPos = nil,
		lastAppliedYaw = nil,
	}
	return entry
end

function NpcSpawner.showSpeechBubble(entry: NpcRigEntry, speechText: string)
	entry.speechToken += 1
	local currentToken = entry.speechToken
	entry.speechLabel.Text = string.format('"%s"', speechText)
	entry.speechGui.Enabled = true

	pcall(function()
		TextChatService:DisplayBubble(entry.headOrRoot, speechText)
	end)

	task.delay(8.0, function()
		if entry.speechToken == currentToken and entry.speechGui.Parent ~= nil then
			entry.speechGui.Enabled = false
		end
	end)
end

local BADGE_BY_ACTIVITY: { [Types.ActivityKind]: { text: string, color: Color3 } } = {
	Sleeping = { text = "Zzz Sleeping", color = Color3.fromRGB(152, 174, 248) },
	WakingUp = { text = "Waking Up", color = Color3.fromRGB(246, 214, 122) },
	CommutingToWork = { text = "-> Commuting to Work", color = Color3.fromRGB(128, 218, 250) },
	Working = { text = "Working Shift", color = Color3.fromRGB(116, 232, 158) },
	SeekingFood = { text = "Heading to Eat", color = Color3.fromRGB(252, 206, 108) },
	Eating = { text = "Eating Meal", color = Color3.fromRGB(248, 172, 86) },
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

local function shouldUpdateTransform(
	entry: NpcRigEntry,
	pos: Vector3,
	yawDeg: number,
	act: Types.ActivityKind,
	isDriving: boolean
): boolean
	if
		entry.lastActivity ~= act
		or entry.lastDriving ~= isDriving
		or entry.lastAppliedPos == nil
		or entry.lastAppliedYaw == nil
	then
		return true
	end
	if (entry.lastAppliedPos - pos).Magnitude > 0.005 then
		return true
	end
	if math.abs(entry.lastAppliedYaw - yawDeg) > 0.1 then
		return true
	end
	return false
end

function NpcSpawner.updateRigPose(
	entry: NpcRigEntry,
	citizen: Types.Citizen,
	realDt: number,
	timeScale: number
)
	local act = citizen.activity
	local isDriving = citizen.isDriving
	local px = citizen.position.x
	local py = citizen.position.y
	local pz = citizen.position.z
	local yawDeg = citizen.facingYawDeg
	local yawRad = math.rad(yawDeg)

	if isDriving then
		-- Seated inside the left driver's seat of their moving car, hands on steering wheel!
		local basePos = Vector3.new(px, py + 2.15, pz)
		if shouldUpdateTransform(entry, basePos, yawDeg, act, true) then
			entry.rootPart.CFrame = CFrame.new(basePos)
				* CFrame.Angles(0, yawRad, 0)
				* CFrame.new(-0.85, 0, 0.15)
			entry.lastAppliedPos = basePos
			entry.lastAppliedYaw = yawDeg
			setJointAngleX(entry.leftHip, math.rad(80))
			setJointAngleX(entry.rightHip, math.rad(80))
			setJointAngleX(entry.leftShoulder, math.rad(68))
			setJointAngleX(entry.rightShoulder, math.rad(68))
		end
	else
		local isWalking = (
			act == "CommutingToWork"
			or act == "CommutingHome"
			or act == "SeekingToilet"
			or act == "SeekingFood"
		)
		local isSeated = (
			act == "Working"
			or act == "Eating"
			or act == "Pooping"
			or act == "RelaxingAtHome"
		)

		if act == "Sleeping" then
			local targetPos = Vector3.new(px, py + 2.35, pz)
			if shouldUpdateTransform(entry, targetPos, yawDeg, act, false) then
				entry.rootPart.CFrame = CFrame.new(targetPos)
					* CFrame.Angles(0, yawRad, 0)
					* CFrame.Angles(math.rad(90), 0, 0)
				entry.lastAppliedPos = targetPos
				entry.lastAppliedYaw = yawDeg
				setJointAngleX(entry.leftHip, 0)
				setJointAngleX(entry.rightHip, 0)
				setJointAngleX(entry.leftShoulder, 0)
				setJointAngleX(entry.rightShoulder, 0)
			end
		elseif isSeated then
			local seatHeight = if act == "Working"
				then py + 2.6
				elseif act == "Eating" then py + 2.58
				elseif act == "Pooping" then py + 2.4
				else py + 2.35
			local seatZShift = if act == "Working" or act == "Eating"
				then 0.35
				elseif act == "Pooping" then 0.45
				else 0
			local targetPos = Vector3.new(px, seatHeight, pz)
			if shouldUpdateTransform(entry, targetPos, yawDeg, act, false) then
				entry.rootPart.CFrame = CFrame.new(targetPos)
					* CFrame.Angles(0, yawRad, 0)
					* CFrame.new(0, 0, seatZShift)
				entry.lastAppliedPos = targetPos
				entry.lastAppliedYaw = yawDeg
				setJointAngleX(entry.leftHip, math.rad(82))
				setJointAngleX(entry.rightHip, math.rad(82))
				local armPitch = if act == "Working"
					then math.rad(55)
					elseif act == "Eating" then math.rad(48)
					else math.rad(22)
				setJointAngleX(entry.leftShoulder, armPitch)
				setJointAngleX(entry.rightShoulder, armPitch)
			end
			if act == "Eating" and timeScale > 0 then
				entry.eatPhase = (entry.eatPhase + realDt * 4.5) % (math.pi * 2)
				local biteMotion = math.rad(52) + math.sin(entry.eatPhase) * math.rad(18)
				setJointAngleX(entry.rightShoulder, biteMotion)
			end
		elseif isWalking and timeScale > 0 then
			local cycleRate = math.clamp(7.0 + timeScale * 1.4, 7.0, 22.0)
			entry.walkPhase = (entry.walkPhase + realDt * cycleRate) % (math.pi * 2)
			local swing = math.sin(entry.walkPhase) * math.rad(34)
			local bob = math.abs(math.cos(entry.walkPhase)) * 0.14
			local targetPos = Vector3.new(px, py + 3.35 + bob, pz)

			entry.rootPart.CFrame = CFrame.new(targetPos) * CFrame.Angles(0, yawRad, 0)
			entry.lastAppliedPos = targetPos
			entry.lastAppliedYaw = yawDeg
			setJointAngleX(entry.leftHip, swing)
			setJointAngleX(entry.rightHip, -swing)
			setJointAngleX(entry.leftShoulder, -swing * 0.75)
			setJointAngleX(entry.rightShoulder, swing * 0.75)
		else
			local targetPos = Vector3.new(px, py + 3.35, pz)
			if shouldUpdateTransform(entry, targetPos, yawDeg, act, false) then
				entry.rootPart.CFrame = CFrame.new(targetPos) * CFrame.Angles(0, yawRad, 0)
				entry.lastAppliedPos = targetPos
				entry.lastAppliedYaw = yawDeg
				setJointAngleX(entry.leftHip, 0)
				setJointAngleX(entry.rightHip, 0)
				setJointAngleX(entry.leftShoulder, 0)
				setJointAngleX(entry.rightShoulder, 0)
			end
		end
	end

	entry.lastActivity = act
	entry.lastDriving = isDriving

	local badgeSpec = BADGE_BY_ACTIVITY[act]
	local badgeText: string
	if isDriving then
		badgeText = string.format("Driving %s", citizen.carId or "Car")
	elseif citizen.interruptReason ~= nil and act == "SeekingToilet" then
		badgeText = "URGENT: Heading to WC!"
	elseif citizen.interruptReason ~= nil and act == "SeekingFood" then
		badgeText = "STARVING: Getting Food!"
	else
		badgeText = badgeSpec.text
	end

	if entry.lastStatusBadge ~= badgeText then
		entry.lastStatusBadge = badgeText
		entry.stateLabel.Text = badgeText
		entry.stateLabel.TextColor3 = if citizen.interruptReason ~= nil
				and (act == "SeekingToilet" or act == "SeekingFood")
			then Color3.fromRGB(255, 110, 110)
			elseif isDriving then Color3.fromRGB(116, 236, 255)
			else badgeSpec.color
	end
end

return NpcSpawner
