--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CourseData = require(ReplicatedStorage.Shared.CourseData)
local GravityField = require(ReplicatedStorage.Shared.GravityField)
local MovingPlatform = require(ReplicatedStorage.Shared.MovingPlatform)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)
local Trampoline = require(ReplicatedStorage.Shared.Trampoline)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)

local GravityCamera = require(script.Parent.GravityCamera)
local GravityVisualizer = require(script.Parent.GravityVisualizer)
local HudController = require(script.Parent.HudController)

type Vec3 = Vec3.Vec3

local GravityController = {}

local BASE_MOVE_SPEED = 24
local BASE_JUMP_SPEED = 58
local COYOTE_TIME_SEC = 0.15
local JUMP_BUFFER_SEC = 0.15
local UP_ROTATE_SPEED_RAD = 5.4

type CharacterRig = {
	character: Model,
	humanoid: Humanoid,
	rootPart: BasePart,
	vectorForce: VectorForce,
	controllerManager: ControllerManager,
	groundController: GroundController,
	airController: AirController,
	groundSensor: ControllerPartSensor,
	groundOffset: number,
	idleTrack: AnimationTrack?,
	runTrack: AnimationTrack?,
	fallTrack: AnimationTrack?,
	activeAnimName: string,
}

local activeRig: CharacterRig? = nil
local smoothUp: Vec3 = Vec3.UP
local facingDir: Vec3 = Vec3.new(0, 0, 1)

local polarity = 1
local phaseInvertedUntilSec: number? = nil
local resonanceCombo = 0
local lastBounceTimeSec = -100
local lastTrampolineId: string? = nil

local coyoteTimer = 0
local jumpBufferTimer = 0
local bounceLockoutTimer = 0
local hazardCooldownTimer = 0

local moveActionRef: InputAction? = nil
local requestActionRemote: RemoteEvent? = nil

-- Cached course parts for client-rate smooth kinematic updates & trampoline lookup
local movingPartsById: { [string]: BasePart } = {}
local trampPartsById: { [string]: BasePart } = {}
local trampSpecById: { [string]: Trampoline.TrampolineSpec } = {}

for _, spec in CourseData.TRAMPOLINES do
	trampSpecById[spec.id] = spec
end

local function toV3(v: Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

local function fromV3(v: Vector3): Vec3
	return { x = v.X, y = v.Y, z = v.Z }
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

local function refreshCoursePartCaches()
	local course = Workspace:FindFirstChild(NetProtocol.COURSE_FOLDER)
	if not course then
		return
	end
	local movingFolder = course:FindFirstChild(NetProtocol.FOLDER_MOVING)
	if movingFolder then
		for _, child in movingFolder:GetChildren() do
			if child:IsA("BasePart") then
				local id = child:GetAttribute(NetProtocol.ATTR_MOVING_PLATFORM_ID)
				if type(id) == "string" then
					movingPartsById[id] = child
				end
			end
		end
	end
	local trampsFolder = course:FindFirstChild(NetProtocol.FOLDER_TRAMPOLINES)
	if trampsFolder then
		for _, child in trampsFolder:GetChildren() do
			if child:IsA("BasePart") then
				local id = child:GetAttribute(NetProtocol.ATTR_TRAMPOLINE_ID)
				if type(id) == "string" then
					trampPartsById[id] = child
				end
			end
		end
	end
end

local function stepClientPlatformKinematics(
	nowSec: number
): { [string]: MovingPlatform.PlatformPose }
	if next(movingPartsById) == nil then
		refreshCoursePartCaches()
	end

	local poses: { [string]: MovingPlatform.PlatformPose } = {}
	for _, spec in CourseData.MOVING_PLATFORMS do
		local pose = MovingPlatform.evaluate(spec, nowSec)
		poses[spec.id] = pose
		local part = movingPartsById[spec.id]
		if part and part.Parent then
			part.CFrame =
				CFrame.fromMatrix(toV3(pose.position), toV3(pose.rightVector), toV3(pose.upVector))
			part.AssemblyLinearVelocity = toV3(pose.linearVelocity)
			part.AssemblyAngularVelocity = toV3(pose.angularVelocity)
		end
	end

	for _, tr in CourseData.TRAMPOLINES do
		if tr.mountedOnPlatformId then
			local part = trampPartsById[tr.id]
			local hostPose = poses[tr.mountedOnPlatformId]
			if part and part.Parent and hostPose then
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

	return poses
end

local function loadAnimTrack(
	animator: Animator,
	assetId: string,
	priority: Enum.AnimationPriority,
	looped: boolean
): AnimationTrack?
	local ok, track = pcall(function(): AnimationTrack
		local anim = Instance.new("Animation")
		anim.AnimationId = assetId
		local loaded = animator:LoadAnimation(anim)
		loaded.Priority = priority
		loaded.Looped = looped
		return loaded
	end)
	if ok then
		return track
	end
	return nil
end

local function updateRigAnimations(rig: CharacterRig, isGrounded: boolean, planarSpeed: number)
	local desired = if not isGrounded then "fall" elseif planarSpeed > 1.8 then "run" else "idle"

	if rig.activeAnimName ~= desired then
		rig.activeAnimName = desired
		if rig.idleTrack then
			if desired == "idle" then
				rig.idleTrack:Play(0.16)
			else
				rig.idleTrack:Stop(0.16)
			end
		end
		if rig.runTrack then
			if desired == "run" then
				rig.runTrack:Play(0.14)
			else
				rig.runTrack:Stop(0.14)
			end
		end
		if rig.fallTrack then
			if desired == "fall" then
				rig.fallTrack:Play(0.18)
			else
				rig.fallTrack:Stop(0.18)
			end
		end
	end

	if desired == "run" and rig.runTrack then
		rig.runTrack:AdjustSpeed(math.clamp(planarSpeed / 18, 0.65, 1.8))
	end
end

local function readInput2D(): (number, number)
	-- 1. Prefer InputAction Direction2D state when active
	local moveAct = moveActionRef
	if moveAct then
		local ok, state = pcall(function()
			return moveAct:GetState()
		end)
		if ok and typeof(state) == "Vector2" then
			local v2 = state :: Vector2
			if v2.Magnitude > 0.06 then
				local clamped = if v2.Magnitude > 1 then v2.Unit else v2
				return clamped.X, clamped.Y
			end
		end
	end

	-- 2. Direct keyboard & gamepad fallback (ensures immediate controls regardless of Workspace IAS setting)
	if not UserInputService:GetFocusedTextBox() then
		local x = 0
		local y = 0
		if
			UserInputService:IsKeyDown(Enum.KeyCode.D)
			or UserInputService:IsKeyDown(Enum.KeyCode.Right)
		then
			x += 1
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.A)
			or UserInputService:IsKeyDown(Enum.KeyCode.Left)
		then
			x -= 1
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.W)
			or UserInputService:IsKeyDown(Enum.KeyCode.Up)
		then
			y += 1
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.S)
			or UserInputService:IsKeyDown(Enum.KeyCode.Down)
		then
			y -= 1
		end
		if x ~= 0 or y ~= 0 then
			local len = math.sqrt(x * x + y * y)
			return x / len, y / len
		end
	end

	for _, gp in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if gp.KeyCode == Enum.KeyCode.Thumbstick1 then
			if gp.Position.Magnitude > 0.14 then
				local p = gp.Position
				local scale = math.min(1, p.Magnitude)
				local u = p.Unit
				return u.X * scale, u.Y * scale
			end
		end
	end

	return 0, 0
end

local function buildCharacterRig(character: Model)
	local humObj = character:WaitForChild("Humanoid", 8)
	local rootObj = character:WaitForChild("HumanoidRootPart", 8)
	if not (humObj and humObj:IsA("Humanoid") and rootObj and rootObj:IsA("BasePart")) then
		return
	end

	local humanoid = humObj
	local rootPart = rootObj

	-- Compute standing offset before disabling default state machine
	local hipHeight = if humanoid.HipHeight > 0.2 then humanoid.HipHeight else 2.0
	local groundOffset = hipHeight + rootPart.Size.Y * 0.5

	humanoid.EvaluateStateMachine = false

	-- Disable default Animate LocalScript if present so our custom track switcher doesn't fight it
	local defaultAnimate = character:FindFirstChild("Animate")
	if defaultAnimate and defaultAnimate:IsA("LocalScript") then
		defaultAnimate.Enabled = false
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "NonlinearGravityAttachment"
	attachment.Parent = rootPart

	local vf = Instance.new("VectorForce")
	vf.Name = "NonlinearGravityForce"
	vf.Attachment0 = attachment
	vf.ApplyAtCenterOfMass = true
	vf.RelativeTo = Enum.ActuatorRelativeTo.World
	vf.Force = Vector3.zero
	vf.Parent = rootPart

	local cm = Instance.new("ControllerManager")
	cm.Name = "GravityControllerManager"
	cm.RootPart = rootPart
	cm.BaseMoveSpeed = BASE_MOVE_SPEED
	cm.BaseTurnSpeed = 10.5
	cm.UpDirection = Vector3.yAxis
	cm.FacingDirection = rootPart.CFrame.LookVector

	local sensor = Instance.new("ControllerPartSensor")
	sensor.Name = "GravityFloorSensor"
	sensor.SensorMode = Enum.SensorMode.Floor
	sensor.UpdateType = Enum.SensorUpdateType.Manual
	sensor.Parent = cm
	cm.GroundSensor = sensor

	local gc = Instance.new("GroundController")
	gc.Name = "GravityGroundController"
	gc.GroundOffset = groundOffset
	gc.BalanceRigidityEnabled = false
	gc.BalanceMaxTorque = 95000
	gc.BalanceSpeed = 30
	gc.StandForce = 95000
	gc.StandSpeed = 26
	gc.AccelerationTime = 0.08
	gc.DecelerationTime = 0.08
	gc.AccelerationLean = 0
	gc.Friction = 2.2
	gc.FrictionWeight = 2.2
	gc.Parent = cm

	local ac = Instance.new("AirController")
	ac.Name = "GravityAirController"
	ac.BalanceRigidityEnabled = false
	ac.BalanceMaxTorque = 75000
	ac.BalanceSpeed = 24
	ac.MoveMaxForce = 18000
	ac.TurnMaxTorque = 55000
	ac.MaintainLinearMomentum = true
	ac.MaintainAngularMomentum = false
	ac.Parent = cm

	cm.ActiveController = ac
	cm.Parent = character

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		local newAnimator = Instance.new("Animator")
		newAnimator.Parent = humanoid
		animator = newAnimator
	end

	local idleTrack: AnimationTrack? = nil
	local runTrack: AnimationTrack? = nil
	local fallTrack: AnimationTrack? = nil
	if animator and humanoid.RigType == Enum.HumanoidRigType.R15 then
		idleTrack =
			loadAnimTrack(animator, "rbxassetid://507766388", Enum.AnimationPriority.Core, true)
		runTrack =
			loadAnimTrack(animator, "rbxassetid://913376220", Enum.AnimationPriority.Movement, true)
		fallTrack =
			loadAnimTrack(animator, "rbxassetid://507767968", Enum.AnimationPriority.Movement, true)
	end

	smoothUp = Vec3.UP
	facingDir = fromV3(rootPart.CFrame.LookVector)
	polarity = 1
	phaseInvertedUntilSec = nil
	resonanceCombo = 0
	coyoteTimer = 0
	jumpBufferTimer = 0
	bounceLockoutTimer = 0

	activeRig = {
		character = character,
		humanoid = humanoid,
		rootPart = rootPart,
		vectorForce = vf,
		controllerManager = cm,
		groundController = gc,
		airController = ac,
		groundSensor = sensor,
		groundOffset = groundOffset,
		idleTrack = idleTrack,
		runTrack = runTrack,
		fallTrack = fallTrack,
		activeAnimName = "",
	}
end

function GravityController.queueJump()
	jumpBufferTimer = JUMP_BUFFER_SEC
end

function GravityController.resetLocalPhysicsForStage(stageIndex: number)
	polarity = 1
	phaseInvertedUntilSec = nil
	resonanceCombo = 0
	lastTrampolineId = nil
	coyoteTimer = 0
	jumpBufferTimer = 0

	local cp = CourseData.CHECKPOINTS[math.clamp(stageIndex, 1, #CourseData.CHECKPOINTS)]
	smoothUp = Vec3.unitOr(cp.spawnUp, Vec3.UP)
	facingDir = Vec3.unitOr(cp.spawnForward, Vec3.new(0, 0, 1))
	GravityCamera.resetOrientationForSpawn(smoothUp, facingDir)
end

local function trampolineAccentColor(kind: Trampoline.TrampolineKind): Color3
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

function GravityController.init(reqRemote: RemoteEvent, moveAction: InputAction?)
	requestActionRemote = reqRemote
	moveActionRef = moveAction
	refreshCoursePartCaches()

	local localPlayer = Players.LocalPlayer
	localPlayer.CharacterAdded:Connect(buildCharacterRig)
	if localPlayer.Character then
		task.spawn(buildCharacterRig, localPlayer.Character)
	end

	-- Bridge mobile default thumbstick jump button into our jump buffer too
	UserInputService.JumpRequest:Connect(function()
		jumpBufferTimer = JUMP_BUFFER_SEC
	end)

	local latestSample: GravityField.GravitySample =
		GravityField.evaluate(CourseData.GRAVITY_ZONES, Vec3.ZERO, Vec3.ZERO, 0, 1)
	local latestCamBasis: GravityCamera.CameraBasis = {
		lookVector = Vec3.new(0, 0, 1),
		rightVector = Vec3.new(-1, 0, 0),
		upVector = Vec3.UP,
	}

	RunService.PreSimulation:Connect(function(dtSim: number)
		local dt = math.clamp(dtSim, 1 / 240, 0.05)
		local nowSec = Workspace:GetServerTimeNow()

		local platformPoses = stepClientPlatformKinematics(nowSec)

		if phaseInvertedUntilSec ~= nil and nowSec >= phaseInvertedUntilSec then
			polarity = 1
			phaseInvertedUntilSec = nil
		end
		if
			resonanceCombo > 0
			and (nowSec - lastBounceTimeSec) > Trampoline.RESONANCE_WINDOW_SEC
		then
			resonanceCombo = 0
		end

		coyoteTimer = math.max(0, coyoteTimer - dt)
		jumpBufferTimer = math.max(0, jumpBufferTimer - dt)
		bounceLockoutTimer = math.max(0, bounceLockoutTimer - dt)
		hazardCooldownTimer = math.max(0, hazardCooldownTimer - dt)

		local rig = activeRig
		if
			not (rig and rig.character.Parent and rig.rootPart.Parent and rig.humanoid.Health > 0)
		then
			return
		end

		local rootPart = rig.rootPart
		local pos = fromV3(rootPart.Position)
		local vel = fromV3(rootPart.AssemblyLinearVelocity)

		-- Void out-of-bounds respawn guard
		if
			(
				pos.y < CourseData.VOID_RESPAWN_MIN_Y
				or pos.y > CourseData.VOID_RESPAWN_MAX_Y
				or math.abs(pos.x) > CourseData.VOID_RESPAWN_MAX_X
			) and hazardCooldownTimer <= 0
		then
			hazardCooldownTimer = 0.8
			local req = requestActionRemote
			if req then
				req:FireServer("hazard")
			end
			return
		end

		-- 1. Sample 3D Supernonlinear Gravity Field g(x, v, t, polarity)
		local sample = GravityField.evaluate(CourseData.GRAVITY_ZONES, pos, vel, nowSec, polarity)
		latestSample = sample

		-- Apply exact VectorForce canceling default Workspace.Gravity and injecting nonlinear acceleration!
		local mass = rootPart.AssemblyMass
		local netForce = Vector3.new(
			sample.acceleration.x * mass,
			(sample.acceleration.y + Workspace.Gravity) * mass,
			sample.acceleration.z * mass
		)
		rig.vectorForce.Force = netForce

		-- 2. Smoothly rotate character UpDirection to match -unit(g)
		smoothUp = Vec3.slerpDirection(smoothUp, sample.upDirection, UP_ROTATE_SPEED_RAD * dt)
		rig.controllerManager.UpDirection = toV3(smoothUp)

		-- 3. Check overlapping trampolines, hazards, and phase-stabilizers from ANY 3D angle!
		local excludeList: { Instance } = { rig.character }
		local vfxIgnore = GravityVisualizer.getIgnoreFolder()
		if vfxIgnore then
			table.insert(excludeList, vfxIgnore)
		end

		local overlapParams = OverlapParams.new()
		overlapParams.FilterType = Enum.RaycastFilterType.Exclude
		overlapParams.FilterDescendantsInstances = excludeList

		local nearbyParts = Workspace:GetPartBoundsInBox(
			rootPart.CFrame,
			rootPart.Size + Vector3.new(1.6, 2.6, 1.6),
			overlapParams
		)

		local bouncedThisStep = false
		for _, touched in nearbyParts do
			if touched:GetAttribute(NetProtocol.ATTR_IS_HAZARD) == true then
				local req = requestActionRemote
				if hazardCooldownTimer <= 0 and req then
					hazardCooldownTimer = 0.7
					req:FireServer("hazard")
				end
				return
			end

			if
				touched:GetAttribute(NetProtocol.ATTR_STABILIZES_POLARITY) == true
				and polarity < 0
			then
				polarity = 1
				phaseInvertedUntilSec = nil
				HudController.showToast(
					"POLARITY STABILIZED (+G)",
					Color3.fromRGB(80, 240, 255),
					1.6
				)
			end

			local trampId = touched:GetAttribute(NetProtocol.ATTR_TRAMPOLINE_ID)
			if type(trampId) == "string" and not bouncedThisStep then
				local spec = trampSpecById[trampId]
				if spec then
					local platVel = Vec3.ZERO
					if spec.mountedOnPlatformId and platformPoses[spec.mountedOnPlatformId] then
						platVel = platformPoses[spec.mountedOnPlatformId].linearVelocity
					end

					local bounceRes = Trampoline.evaluateBounce(spec, {
						incomingVelocity = vel,
						platformVelocity = platVel,
						currentPolarity = polarity,
						currentComboCount = resonanceCombo,
						lastBounceTimeSec = lastBounceTimeSec,
						lastTrampolineId = lastTrampolineId,
						nowSec = nowSec,
					})

					if bounceRes.triggered then
						bouncedThisStep = true
						bounceLockoutTimer = 0.16
						coyoteTimer = 0
						jumpBufferTimer = 0

						polarity = bounceRes.newPolarity
						phaseInvertedUntilSec = bounceRes.phaseInvertedUntilSec
						resonanceCombo = bounceRes.newComboCount
						lastBounceTimeSec = nowSec
						lastTrampolineId = spec.id

						rig.groundSensor.SensedPart = nil
						rig.controllerManager.ActiveController = rig.airController
						rootPart.AssemblyLinearVelocity = toV3(bounceRes.outgoingVelocity)
						vel = bounceRes.outgoingVelocity

						local pitchScale = 0.92 + 0.16 * bounceRes.newComboCount
						GravityVisualizer.playBounceEffect(
							fromV3(touched.Position),
							spec.normal,
							trampolineAccentColor(spec.kind),
							pitchScale,
							spec.kind == "phase_flip"
						)
					end
				end
			end
		end

		-- 4. Ground Spherecast along -smoothUp for ControllerPartSensor
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = excludeList
		rayParams.IgnoreWater = true

		local sphereRadius = 1.0
		local castLength = (rig.groundOffset - sphereRadius) + 1.15
		local castDir = Vec3.scale(smoothUp, -castLength)
		local groundHit = if bounceLockoutTimer <= 0
			then Workspace:Spherecast(rootPart.Position, sphereRadius, toV3(castDir), rayParams)
			else nil

		local velAlongUp = Vec3.dot(vel, smoothUp)
		local isGrounded = false

		if
			groundHit
			and groundHit.Instance
			and groundHit.Instance.CanCollide
			and velAlongUp < 16
		then
			local surfNormal = fromV3(groundHit.Normal)
			if Vec3.dot(surfNormal, smoothUp) > 0.32 then
				isGrounded = true
				coyoteTimer = COYOTE_TIME_SEC
				rig.groundSensor.SensedPart = groundHit.Instance
				rig.groundSensor.HitNormal = groundHit.Normal
				rig.groundSensor.HitFrame = CFrame.new(groundHit.Position)
				rig.controllerManager.ActiveController = rig.groundController
			end
		end

		if not isGrounded then
			rig.groundSensor.SensedPart = nil
			rig.controllerManager.ActiveController = rig.airController
		end

		-- 5. Tangent-plane player movement relative to 3D Gravity Camera
		local inX, inY = readInput2D()
		local moveVec: Vec3 = Vec3.ZERO

		if math.abs(inX) > 1e-3 or math.abs(inY) > 1e-3 then
			local camFwd = Vec3.unitOr(
				Vec3.projectOnPlane(latestCamBasis.lookVector, smoothUp),
				Vec3.anyPerpendicularUnit(smoothUp)
			)
			local camRight = Vec3.unit(Vec3.cross(camFwd, smoothUp))
			local rawMove = Vec3.add(Vec3.scale(camRight, inX), Vec3.scale(camFwd, inY))
			local mag = math.min(1, Vec3.magnitude(rawMove))
			moveVec = Vec3.scale(Vec3.unitOr(rawMove, camFwd), mag)
		else
			-- Fallback for native mobile virtual thumbstick via Humanoid.MoveDirection
			local humMove = fromV3(rig.humanoid.MoveDirection)
			local proj = Vec3.projectOnPlane(humMove, smoothUp)
			if Vec3.magnitudeSq(proj) > 0.01 then
				local mag = math.min(1, Vec3.magnitude(humMove))
				moveVec = Vec3.scale(Vec3.unit(proj), mag)
			end
		end

		if Vec3.magnitudeSq(moveVec) > 0.005 then
			facingDir = Vec3.unit(moveVec)
		else
			facingDir = Vec3.unitOr(
				Vec3.projectOnPlane(facingDir, smoothUp),
				Vec3.anyPerpendicularUnit(smoothUp)
			)
		end

		rig.controllerManager.MovingDirection = toV3(moveVec)
		rig.controllerManager.FacingDirection = toV3(facingDir)

		-- 6. Gravity-Aligned Jump (with Coyote Time & Input Buffering!)
		if jumpBufferTimer > 0 and coyoteTimer > 0 and bounceLockoutTimer <= 0 then
			jumpBufferTimer = 0
			coyoteTimer = 0
			bounceLockoutTimer = 0.14
			isGrounded = false

			local platBoost = 0
			local sensed = rig.groundSensor.SensedPart
			if sensed then
				platBoost =
					math.max(0, Vec3.dot(fromV3(sensed.AssemblyLinearVelocity), smoothUp) * 0.45)
			end

			rig.groundSensor.SensedPart = nil
			rig.controllerManager.ActiveController = rig.airController

			local planarVel = Vec3.projectOnPlane(vel, smoothUp)
			local jumpVel = Vec3.add(planarVel, Vec3.scale(smoothUp, BASE_JUMP_SPEED + platBoost))
			rootPart.AssemblyLinearVelocity = toV3(jumpVel)
			vel = jumpVel
		end

		-- 7. Update locomotion animations
		local planarSpeed = Vec3.magnitude(Vec3.projectOnPlane(vel, smoothUp))
		updateRigAnimations(rig, isGrounded, planarSpeed)
	end)

	-- Camera, 3D Field Streamlines, and HUD render loop
	RunService.RenderStepped:Connect(function(dtRender: number)
		local dt = math.clamp(dtRender, 1 / 240, 0.05)
		local nowSec = Workspace:GetServerTimeNow()

		local rig = activeRig
		local excludeList: { Instance } = {}
		if rig and rig.character.Parent then
			table.insert(excludeList, rig.character)
		end
		local vfxIgnore = GravityVisualizer.getIgnoreFolder()
		if vfxIgnore then
			table.insert(excludeList, vfxIgnore)
		end

		local rootPart = if rig and rig.rootPart.Parent then rig.rootPart else nil
		latestCamBasis = GravityCamera.step(dt, rootPart, smoothUp, excludeList)

		local pos = if rootPart then fromV3(rootPart.Position) else Vec3.ZERO
		local vel = if rootPart then fromV3(rootPart.AssemblyLinearVelocity) else Vec3.ZERO

		GravityVisualizer.step(dt, pos, vel, latestSample, latestCamBasis.rightVector, nowSec)

		local phaseRem: number? = nil
		if phaseInvertedUntilSec ~= nil then
			phaseRem = math.max(0, phaseInvertedUntilSec - nowSec)
		end

		HudController.step(nowSec, {
			sample = latestSample,
			phaseRemainingSec = phaseRem,
			resonanceCombo = resonanceCombo,
			resonanceMultiplier = Trampoline.computeResonanceMultiplier(
				math.max(1, resonanceCombo)
			),
			cameraAligned = GravityCamera.isGravityAligned(),
			speedStudsPerSec = Vec3.magnitude(vel),
		})
	end)
end

return GravityController
