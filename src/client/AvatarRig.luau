--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GyroidConfig = require(ReplicatedStorage.Shared.GyroidConfig)
local Types = require(ReplicatedStorage.Shared.Types)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)

type Vec3 = Types.Vec3
type TangentFrame = Types.TangentFrame
type Role = Types.Role

export type AvatarRigHandle = {
	model: Model,
	update: (
		self: AvatarRigHandle,
		surfacePos: Vec3,
		frame: TangentFrame,
		vel: Vec3,
		grounded: boolean,
		role: Role,
		multiplier: number,
		immune: boolean,
		dt: number,
		teleported: boolean?
	) -> (),
	setLabel: (self: AvatarRigHandle, displayName: string, role: Role, multiplier: number) -> (),
	destroy: (self: AvatarRigHandle) -> (),
}

local AvatarRig = {}

local RUNNER_BASE_COLOR = Color3.fromRGB(45, 228, 255)
local RUNNER_HOT_COLOR = Color3.fromRGB(255, 214, 58)
local CHASER_COLOR = Color3.fromRGB(255, 58, 92)
local BODY_DARK = Color3.fromRGB(24, 28, 44)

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
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = true
	p.Parent = parent
	return p
end

function AvatarRig.new(parent: Instance, displayName: string, isLocal: boolean): AvatarRigHandle
	local model = Instance.new("Model")
	model.Name = `RunnerRig_{displayName}`
	model.Parent = parent

	local board = makePart(
		"HoverBoard",
		Vector3.new(2.3, 0.38, 5.2),
		BODY_DARK,
		Enum.Material.SmoothPlastic,
		model
	)
	local boardGlow = makePart(
		"BoardEdge",
		Vector3.new(2.48, 0.18, 5.38),
		RUNNER_BASE_COLOR,
		Enum.Material.Neon,
		model
	)
	local torso = makePart(
		"Torso",
		Vector3.new(1.75, 2.1, 1.05),
		BODY_DARK,
		Enum.Material.SmoothPlastic,
		model
	)
	local chestCore = makePart(
		"ChestCore",
		Vector3.new(0.95, 0.95, 1.14),
		RUNNER_BASE_COLOR,
		Enum.Material.Neon,
		model
	)

	local head = makePart(
		"Head",
		Vector3.new(1.25, 1.25, 1.25),
		BODY_DARK,
		Enum.Material.SmoothPlastic,
		model
	)
	head.Shape = Enum.PartType.Ball
	local visor = makePart(
		"Visor",
		Vector3.new(1.05, 0.42, 0.65),
		RUNNER_BASE_COLOR,
		Enum.Material.Neon,
		model
	)

	-- Chaser halo ring overhead so "It" is readable at 250 studs across curved loops
	local chaserHalo =
		makePart("ChaserHalo", Vector3.new(0.22, 3.6, 3.6), CHASER_COLOR, Enum.Material.Neon, model)
	chaserHalo.Shape = Enum.PartType.Cylinder
	chaserHalo.Transparency = 1

	-- Speed ribbon trail behind the board
	local attLeft = Instance.new("Attachment")
	attLeft.Position = Vector3.new(-0.95, 0, 2.4)
	attLeft.Parent = board

	local attRight = Instance.new("Attachment")
	attRight.Position = Vector3.new(0.95, 0, 2.4)
	attRight.Parent = board

	local trail = Instance.new("Trail")
	trail.Attachment0 = attLeft
	trail.Attachment1 = attRight
	trail.Lifetime = 0.42
	trail.MinLength = 0.1
	trail.FaceCamera = true
	trail.LightEmission = 0.9
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.0),
		NumberSequenceKeypoint.new(1, 0.15),
	})
	trail.Parent = board

	-- Nameplate & multiplier badge for remote players / bots
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TagPlate"
	billboard.Adornee = head
	billboard.Size = UDim2.fromOffset(170, 44)
	billboard.StudsOffset = Vector3.new(0, 2.8, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 280
	billboard.Enabled = not isLocal
	billboard.Parent = head

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.fromRGB(14, 18, 30)
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(235, 248, 255)
	label.Text = displayName
	label.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label

	model.PrimaryPart = torso

	local currentBankAngle = 0
	local stridePhase = 0
	local prevForward: Vector3? = nil

	local handle = {} :: AvatarRigHandle
	handle.model = model

	function handle:setLabel(nameText: string, role: Role, multiplier: number)
		if role == "Chaser" then
			label.Text = `[IT] {nameText}`
			label.TextColor3 = Color3.fromRGB(255, 120, 140)
		else
			label.Text = string.format("%s  %.1fx", nameText, multiplier)
			label.TextColor3 = Color3.fromRGB(165, 245, 255)
		end
	end

	function handle:update(
		surfacePos: Vec3,
		frame: TangentFrame,
		vel: Vec3,
		grounded: boolean,
		role: Role,
		multiplier: number,
		immune: boolean,
		dt: number,
		teleported: boolean?
	)
		if teleported then
			trail.Enabled = false
		end

		local up = Vector3.new(frame.up.x, frame.up.y, frame.up.z)
		local speed = Vec3.mag(vel)
		local headingVec = if speed > 3
			then Vec3.safeUnit(Vec3.projectOnPlane(vel, frame.up), frame.forward)
			else frame.forward
		local forward = Vector3.new(headingVec.x, headingVec.y, headingVec.z)
		if forward.Magnitude < 1e-4 then
			forward = Vector3.new(frame.forward.x, frame.forward.y, frame.forward.z)
		else
			forward = forward.Unit
		end
		local right = forward:Cross(up)
		if right.Magnitude < 1e-4 then
			right = Vector3.new(frame.right.x, frame.right.y, frame.right.z)
		else
			right = right.Unit
		end

		-- Compute carving bank angle from angular turn rate around `up`
		local targetBank = 0
		if prevForward ~= nil and dt > 1e-4 and speed > 8 then
			local turnCross = prevForward:Cross(forward)
			local yawRate = turnCross:Dot(up) / dt
			targetBank = math.clamp(-yawRate * 0.14 * math.clamp(speed / 75, 0.3, 1.3), -0.58, 0.58)
		end
		prevForward = forward
		currentBankAngle += (targetBank - currentBankAngle) * math.clamp(12 * dt, 0, 1)

		stridePhase += dt * (2.5 + speed * 0.11)
		local hoverBob = if grounded then math.sin(stridePhase) * 0.16 else 0.25
		local pitchForward = if grounded then -math.clamp(speed / 120, 0, 1) * 0.18 else 0.12

		local footWorld = Vector3.new(surfacePos.x, surfacePos.y, surfacePos.z)
		local baseCF = CFrame.fromMatrix(footWorld, right, up, -forward)
		local bankedCF = baseCF * CFrame.Angles(0, 0, currentBankAngle)

		local boardCF = bankedCF * CFrame.new(0, 0.55 + hoverBob * 0.5, 0)
		board.CFrame = boardCF
		boardGlow.CFrame = boardCF

		local crouchOffset = if grounded then 0 else -0.32
		local torsoCF = bankedCF
			* CFrame.new(0, GyroidConfig.HipHeight * 0.68 + hoverBob + crouchOffset, 0)
			* CFrame.Angles(pitchForward, 0, 0)
		torso.CFrame = torsoCF
		chestCore.CFrame = torsoCF
		head.CFrame = torsoCF * CFrame.new(0, 1.72, 0)
		visor.CFrame = head.CFrame * CFrame.new(0, 0.06, -0.38)

		-- Accent colors reflect Role + Streak heat + Tag Immunity flash
		local accent: Color3
		if role == "Chaser" then
			accent = CHASER_COLOR
			chaserHalo.Transparency = 0.15
			local spinCF = head.CFrame * CFrame.new(0, 1.35, 0) * CFrame.Angles(0, 0, math.pi * 0.5)
			chaserHalo.CFrame = spinCF
		else
			local heat =
				math.clamp((multiplier - 1) / math.max(0.01, GyroidConfig.MaxMultiplier - 1), 0, 1)
			accent = RUNNER_BASE_COLOR:Lerp(RUNNER_HOT_COLOR, heat)
			chaserHalo.Transparency = 1
		end

		if immune and math.floor(os.clock() * 14) % 2 == 0 then
			accent = Color3.fromRGB(255, 255, 255)
		end

		boardGlow.Color = accent
		chestCore.Color = accent
		visor.Color = accent
		trail.Color = ColorSequence.new(accent, accent:Lerp(Color3.new(1, 1, 1), 0.35))

		if teleported then
			task.defer(function()
				if trail.Parent ~= nil then
					trail.Enabled = true
				end
			end)
		else
			trail.Enabled = speed > 10
		end
	end

	function handle:destroy()
		model:Destroy()
	end

	return handle
end

return AvatarRig
