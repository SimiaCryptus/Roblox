--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CourseData = require(ReplicatedStorage.Shared.CourseData)
local MovingPlatform = require(ReplicatedStorage.Shared.MovingPlatform)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)
local Trampoline = require(ReplicatedStorage.Shared.Trampoline)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)

type Vec3 = Vec3.Vec3
type RgbColor = CourseData.RgbColor

export type BuiltWorld = {
	courseFolder: Folder,
	movingPlatformParts: { [string]: BasePart },
	trampolineParts: { [string]: BasePart },
	binaryCoreA: BasePart,
	binaryCoreB: BasePart,
	requestActionEvent: RemoteEvent,
	stateSyncEvent: RemoteEvent,
}

local WorldBuilder = {}

local function toV3(v: Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

local function toColor3(c: RgbColor): Color3
	return Color3.new(c.r, c.g, c.b)
end

local function cframeFromPosUpForward(pos: Vec3, upRaw: Vec3?, forwardRaw: Vec3?): CFrame
	local up = Vec3.unitOr(upRaw or Vec3.UP, Vec3.UP)
	local fwdCandidate = forwardRaw or Vec3.new(0, 0, 1)
	local projectedFwd = Vec3.projectOnPlane(fwdCandidate, up)
	local fwd = if Vec3.magnitudeSq(projectedFwd) > 1e-5
		then Vec3.unit(projectedFwd)
		else Vec3.anyPerpendicularUnit(up)
	local right = Vec3.unit(Vec3.cross(fwd, up))
	return CFrame.fromMatrix(toV3(pos), toV3(right), toV3(up))
end

local function trampolineColor(kind: Trampoline.TrampolineKind): Color3
	if kind == "elastic_boost" then
		return Color3.fromRGB(0, 235, 255)
	elseif kind == "vector_cannon" then
		return Color3.fromRGB(255, 185, 35)
	elseif kind == "phase_flip" then
		return Color3.fromRGB(240, 60, 255)
	else
		return Color3.fromRGB(40, 250, 155)
	end
end

local function trampolineLabel(kind: Trampoline.TrampolineKind): string
	if kind == "elastic_boost" then
		return "HYPER BOUNCE"
	elseif kind == "vector_cannon" then
		return "VECTOR CANNON >>>"
	elseif kind == "phase_flip" then
		return "PHASE FLIP (-G)"
	else
		return "RESONANCE COMBO"
	end
end

local function materialFromName(name: string): Enum.Material
	if name == "Neon" then
		return Enum.Material.Neon
	elseif name == "Glass" then
		return Enum.Material.Glass
	elseif name == "ForceField" then
		return Enum.Material.ForceField
	elseif name == "Metal" then
		return Enum.Material.Metal
	end
	return Enum.Material.SmoothPlastic
end

local function configureCosmicLighting()
	Lighting.ClockTime = 0
	Lighting.Brightness = 1.6
	Lighting.Ambient = Color3.fromRGB(38, 44, 72)
	Lighting.OutdoorAmbient = Color3.fromRGB(52, 60, 96)
	Lighting.EnvironmentDiffuseScale = 0.75
	Lighting.EnvironmentSpecularScale = 0.9

	for _, child in Lighting:GetChildren() do
		if
			child:IsA("Sky")
			or child:IsA("Atmosphere")
			or child:IsA("BloomEffect")
			or child:IsA("ColorCorrectionEffect")
		then
			child:Destroy()
		end
	end

	local sky = Instance.new("Sky")
	sky.StarCount = 5000
	sky.CelestialBodiesShown = false
	sky.Parent = Lighting

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.22
	atmosphere.Offset = 0.1
	atmosphere.Color = Color3.fromRGB(18, 24, 52)
	atmosphere.Decay = Color3.fromRGB(10, 12, 28)
	atmosphere.Glare = 0.15
	atmosphere.Haze = 1.2
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.75
	bloom.Size = 28
	bloom.Threshold = 0.88
	bloom.Parent = Lighting

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Contrast = 0.08
	cc.Saturation = 0.16
	cc.Parent = Lighting
end

local function addOutlineBox(part: BasePart, color: Color3, lineThickness: number)
	local box = Instance.new("SelectionBox")
	box.Adornee = part
	box.Color3 = color
	box.LineThickness = lineThickness
	box.SurfaceColor3 = color
	box.SurfaceTransparency = 0.9
	box.Parent = part
end

local function setupInputActions()
	local existing = ReplicatedStorage:FindFirstChild(NetProtocol.INPUT_CONTEXT_NAME)
	if existing then
		existing:Destroy()
	end

	local ctx = Instance.new("InputContext")
	ctx.Name = NetProtocol.INPUT_CONTEXT_NAME
	ctx.Enabled = true
	ctx.Priority = 100
	ctx.Sink = false

	local function createBoolAction(
		actionName: string,
		displayName: string,
		keyCode: Enum.KeyCode,
		gamepadCode: Enum.KeyCode
	)
		local action = Instance.new("InputAction")
		action.Name = actionName
		action.DisplayName = displayName
		action.Enabled = true
		action.Parent = ctx

		local kbBinding = Instance.new("InputBinding")
		kbBinding.Name = "KeyboardBinding"
		kbBinding.KeyCode = keyCode
		kbBinding.Parent = action

		local gpBinding = Instance.new("InputBinding")
		gpBinding.Name = "GamepadBinding"
		gpBinding.KeyCode = gamepadCode
		gpBinding.Parent = action
	end

	local moveAction = Instance.new("InputAction")
	moveAction.Name = NetProtocol.ACTION_MOVE
	moveAction.DisplayName = "Move"
	moveAction.Type = Enum.InputActionType.Direction2D
	moveAction.Enabled = true
	moveAction.Parent = ctx

	local wasdBinding = Instance.new("InputBinding")
	wasdBinding.Name = "WASDBinding"
	wasdBinding.Up = Enum.KeyCode.W
	wasdBinding.Down = Enum.KeyCode.S
	wasdBinding.Left = Enum.KeyCode.A
	wasdBinding.Right = Enum.KeyCode.D
	wasdBinding.Parent = moveAction

	local arrowBinding = Instance.new("InputBinding")
	arrowBinding.Name = "ArrowBinding"
	arrowBinding.Up = Enum.KeyCode.Up
	arrowBinding.Down = Enum.KeyCode.Down
	arrowBinding.Left = Enum.KeyCode.Left
	arrowBinding.Right = Enum.KeyCode.Right
	arrowBinding.Parent = moveAction

	local stickBinding = Instance.new("InputBinding")
	stickBinding.Name = "ThumbstickBinding"
	stickBinding.KeyCode = Enum.KeyCode.Thumbstick1
	stickBinding.Parent = moveAction

	createBoolAction(
		NetProtocol.ACTION_JUMP,
		"Gravity Jump",
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonA
	)
	createBoolAction(
		NetProtocol.ACTION_RESPAWN,
		"Checkpoint Reset",
		Enum.KeyCode.R,
		Enum.KeyCode.ButtonY
	)
	createBoolAction(
		NetProtocol.ACTION_CAMERA_MODE,
		"Toggle Horizon Lock",
		Enum.KeyCode.C,
		Enum.KeyCode.ButtonX
	)
	createBoolAction(
		NetProtocol.ACTION_PREV_STAGE,
		"Previous Stage",
		Enum.KeyCode.LeftBracket,
		Enum.KeyCode.DPadLeft
	)
	createBoolAction(
		NetProtocol.ACTION_NEXT_STAGE,
		"Next Stage",
		Enum.KeyCode.RightBracket,
		Enum.KeyCode.DPadRight
	)

	ctx.Parent = ReplicatedStorage
end

local function setupRemotes(): (RemoteEvent, RemoteEvent)
	local existing = ReplicatedStorage:FindFirstChild(NetProtocol.REMOTES_FOLDER)
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = NetProtocol.REMOTES_FOLDER

	local req = Instance.new("RemoteEvent")
	req.Name = NetProtocol.EVENT_REQUEST_ACTION
	req.Parent = folder

	local sync = Instance.new("RemoteEvent")
	sync.Name = NetProtocol.EVENT_STATE_SYNC
	sync.Parent = folder

	folder.Parent = ReplicatedStorage
	return req, sync
end

function WorldBuilder.updateDynamicKinematics(world: BuiltWorld, nowSec: number)
	local platformPoses: { [string]: MovingPlatform.PlatformPose } = {}

	for _, spec in CourseData.MOVING_PLATFORMS do
		local part = world.movingPlatformParts[spec.id]
		if part then
			local pose = MovingPlatform.evaluate(spec, nowSec)
			platformPoses[spec.id] = pose
			part.CFrame =
				CFrame.fromMatrix(toV3(pose.position), toV3(pose.rightVector), toV3(pose.upVector))
			part.AssemblyLinearVelocity = toV3(pose.linearVelocity)
			part.AssemblyAngularVelocity = toV3(pose.angularVelocity)
		end
	end

	for _, tr in CourseData.TRAMPOLINES do
		if tr.mountedOnPlatformId then
			local part = world.trampolineParts[tr.id]
			local hostPose = platformPoses[tr.mountedOnPlatformId]
			if part and hostPose then
				local offset = tr.localOffset or Vec3.new(0, 1.6, 0)
				local hostForward = Vec3.unit(Vec3.cross(hostPose.upVector, hostPose.rightVector))
				local worldPos = Vec3.add(
					hostPose.position,
					Vec3.add(
						Vec3.add(
							Vec3.scale(hostPose.rightVector, offset.x),
							Vec3.scale(hostPose.upVector, offset.y)
						),
						Vec3.scale(hostForward, offset.z)
					)
				)
				part.CFrame = cframeFromPosUpForward(worldPos, tr.normal, tr.tangentDirection)
				part.AssemblyLinearVelocity = toV3(hostPose.linearVelocity)
			end
		end
	end

	-- Animate Stage 8 Binary Singularity Visual Cores in exact sync with GravityField!
	local angle = 0.72 * nowSec
	local orbitR = 26
	world.binaryCoreA.Position = Vector3.new(
		orbitR * math.cos(angle),
		122 + 10 * math.sin(angle * 1.5),
		1422 + orbitR * 0.65 * math.sin(angle)
	)
	world.binaryCoreB.Position = Vector3.new(
		-orbitR * math.cos(angle),
		122 - 10 * math.sin(angle * 1.5),
		1422 - orbitR * 0.65 * math.sin(angle)
	)
end

function WorldBuilder.build(): BuiltWorld
	configureCosmicLighting()

	-- Remove default template Baseplate / SpawnLocation if present
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end
	local oldCourse = Workspace:FindFirstChild(NetProtocol.COURSE_FOLDER)
	if oldCourse then
		oldCourse:Destroy()
	end

	local requestActionEvent, stateSyncEvent = setupRemotes()
	setupInputActions()

	local courseFolder = Instance.new("Folder")
	courseFolder.Name = NetProtocol.COURSE_FOLDER

	local checkpointsFolder = Instance.new("Folder")
	checkpointsFolder.Name = NetProtocol.FOLDER_CHECKPOINTS
	checkpointsFolder.Parent = courseFolder

	local staticFolder = Instance.new("Folder")
	staticFolder.Name = NetProtocol.FOLDER_STATIC
	staticFolder.Parent = courseFolder

	local movingFolder = Instance.new("Folder")
	movingFolder.Name = NetProtocol.FOLDER_MOVING
	movingFolder.Parent = courseFolder

	local trampolinesFolder = Instance.new("Folder")
	trampolinesFolder.Name = NetProtocol.FOLDER_TRAMPOLINES
	trampolinesFolder.Parent = courseFolder

	local decorFolder = Instance.new("Folder")
	decorFolder.Name = NetProtocol.FOLDER_DECOR
	decorFolder.Parent = courseFolder

	-- 1. Build Checkpoints
	for _, cp in CourseData.CHECKPOINTS do
		local pad: BasePart
		if cp.stage == 1 then
			local spawnLoc = Instance.new("SpawnLocation")
			spawnLoc.Neutral = true
			spawnLoc.Duration = 0
			spawnLoc.Enabled = true
			pad = spawnLoc
		else
			pad = Instance.new("Part")
		end

		pad.Name = `Checkpoint_{cp.stage}`
		pad.Anchored = true
		pad.CanCollide = true
		pad.Material = Enum.Material.SmoothPlastic
		pad.Color = Color3.fromRGB(24, 30, 46)
		pad.Size = toV3(cp.size)
		pad.CFrame = cframeFromPosUpForward(cp.position, cp.spawnUp, cp.spawnForward)
		pad:SetAttribute(NetProtocol.ATTR_CHECKPOINT_STAGE, cp.stage)
		pad:SetAttribute(NetProtocol.ATTR_STABILIZES_POLARITY, true)

		local accent = toColor3(cp.accentColor)
		addOutlineBox(pad, accent, 0.1)

		local light = Instance.new("PointLight")
		light.Color = accent
		light.Range = 28
		light.Brightness = 2.2
		light.Parent = pad

		local billboard = Instance.new("BillboardGui")
		billboard.Name = "StageBeacon"
		billboard.Size = UDim2.fromOffset(260, 70)
		billboard.StudsOffset = Vector3.new(0, 8.5, 0)
		billboard.MaxDistance = 260
		billboard.AlwaysOnTop = false

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = accent
		label.TextStrokeTransparency = 0.25
		label.TextScaled = true
		label.Text = cp.title
		label.Parent = billboard
		billboard.Parent = pad

		pad.Parent = checkpointsFolder
	end

	-- 2. Build Static Course Geometry
	for _, spec in CourseData.STATIC_GEOMETRY do
		local part = Instance.new("Part")
		part.Name = spec.id
		part.Anchored = true
		part.CanCollide = if spec.canCollide == nil then true else spec.canCollide
		part.Material = materialFromName(spec.material)
		part.Color = toColor3(spec.color)
		part.Transparency = spec.transparency or 0
		part.Size = toV3(spec.size)

		if spec.shape == "Ball" then
			part.Shape = Enum.PartType.Ball
		elseif spec.shape == "Cylinder" then
			part.Shape = Enum.PartType.Cylinder
		else
			part.Shape = Enum.PartType.Block
		end

		part.CFrame = cframeFromPosUpForward(spec.position, spec.upVector, spec.forwardVector)

		if spec.isHazard then
			part:SetAttribute(NetProtocol.ATTR_IS_HAZARD, true)
		end
		if spec.stabilizesPolarity then
			part:SetAttribute(NetProtocol.ATTR_STABILIZES_POLARITY, true)
		end

		if spec.shape == "Block" and not spec.isHazard and part.CanCollide then
			addOutlineBox(part, Color3.fromRGB(70, 120, 185), 0.05)
		end

		part.Parent = staticFolder
	end

	-- 3. Build Helical Tunnel Neon Guide Rings & Stage Sightline Beacons
	for i = 0, 5 do
		local ring = Instance.new("Part")
		ring.Name = `HelixGuideRing_{i + 1}`
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.Material = Enum.Material.Neon
		ring.Color = Color3.fromRGB(255, 190, 55)
		ring.Transparency = 0.68
		ring.Size = Vector3.new(0.8, 42, 42)
		ring.CFrame = CFrame.new(0, 62, 405 + i * 27) * CFrame.Angles(0, math.pi * 0.5, 0)
		ring.Parent = decorFolder
	end

	-- 4. Build Moving Platforms
	local movingPlatformParts: { [string]: BasePart } = {}
	for _, spec in CourseData.MOVING_PLATFORMS do
		local part = Instance.new("Part")
		part.Name = spec.id
		part.Anchored = true
		part.CanCollide = true
		part.Material = Enum.Material.SmoothPlastic
		part.Color = Color3.fromRGB(30, 38, 58)
		part.Size = toV3(spec.size)
		part:SetAttribute(NetProtocol.ATTR_MOVING_PLATFORM_ID, spec.id)

		local accent = toColor3(spec.color)
		addOutlineBox(part, accent, 0.09)

		local light = Instance.new("PointLight")
		light.Color = accent
		light.Range = 18
		light.Brightness = 1.5
		light.Parent = part

		part.Parent = movingFolder
		movingPlatformParts[spec.id] = part
	end

	-- 5. Build Nonlinear Trampolines
	local trampolineParts: { [string]: BasePart } = {}
	for _, spec in CourseData.TRAMPOLINES do
		local part = Instance.new("Part")
		part.Name = spec.id
		part.Anchored = true
		part.CanCollide = true
		part.Material = Enum.Material.Neon
		local accent = trampolineColor(spec.kind)
		part.Color = accent
		part.Size = toV3(spec.size)
		part.CFrame = cframeFromPosUpForward(spec.position, spec.normal, spec.tangentDirection)
		part:SetAttribute(NetProtocol.ATTR_TRAMPOLINE_ID, spec.id)

		addOutlineBox(part, Color3.new(1, 1, 1), 0.07)

		local surfaceGui = Instance.new("SurfaceGui")
		surfaceGui.Face = Enum.NormalId.Top
		surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		surfaceGui.PixelsPerStud = 32

		local title = Instance.new("TextLabel")
		title.Size = UDim2.fromScale(1, 1)
		title.BackgroundTransparency = 0.35
		title.BackgroundColor3 = Color3.fromRGB(12, 16, 28)
		title.Font = Enum.Font.GothamBlack
		title.TextColor3 = accent
		title.TextScaled = true
		title.Text = trampolineLabel(spec.kind)
		title.Parent = surfaceGui
		surfaceGui.Parent = part

		local light = Instance.new("PointLight")
		light.Color = accent
		light.Range = 22
		light.Brightness = 2.4
		light.Parent = part

		part.Parent = trampolinesFolder
		trampolineParts[spec.id] = part
	end

	-- 6. Build Stage 8 Binary Singularity Visual Cores
	local function makeSingularityCore(name: string, color: Color3): BasePart
		local orb = Instance.new("Part")
		orb.Name = name
		orb.Shape = Enum.PartType.Ball
		orb.Anchored = true
		orb.CanCollide = false
		orb.CanQuery = false
		orb.CanTouch = false
		orb.Material = Enum.Material.Neon
		orb.Color = color
		orb.Size = Vector3.new(13, 13, 13)

		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = 42
		light.Brightness = 3.2
		light.Parent = orb

		orb.Parent = decorFolder
		return orb
	end

	local binaryCoreA = makeSingularityCore("SingularityCoreAlpha", Color3.fromRGB(255, 175, 45))
	local binaryCoreB = makeSingularityCore("SingularityCoreBeta", Color3.fromRGB(185, 65, 255))

	courseFolder.Parent = Workspace

	local world: BuiltWorld = {
		courseFolder = courseFolder,
		movingPlatformParts = movingPlatformParts,
		trampolineParts = trampolineParts,
		binaryCoreA = binaryCoreA,
		binaryCoreB = binaryCoreB,
		requestActionEvent = requestActionEvent,
		stateSyncEvent = stateSyncEvent,
	}

	WorldBuilder.updateDynamicKinematics(world, Workspace:GetServerTimeNow())
	return world
end

return WorldBuilder
