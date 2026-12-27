--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local EscherCamera = require(script.Parent.EscherCamera)
local GravityMath = require(ReplicatedStorage.Shared.GravityMath)
local RobloxAdapter = require(ReplicatedStorage.Shared.RobloxAdapter)
local Types = require(ReplicatedStorage.Shared.Types)

type UnitAxis = Types.UnitAxis
type Vec3 = Types.Vec3
type Basis3 = Types.Basis3

export type GravityControllerInstance = {
	getDownAxis: (self: GravityControllerInstance) -> UnitAxis,
	setDownAxis: (self: GravityControllerInstance, newDown: UnitAxis) -> (),
	getLeapCooldown: (self: GravityControllerInstance) -> number,
	isSprinting: (self: GravityControllerInstance) -> boolean,
	tryGravityLeap: (self: GravityControllerInstance) -> boolean,
	start: (self: GravityControllerInstance) -> (),
	stop: (self: GravityControllerInstance) -> (),
}

local GravityController = {}

local LOCAL_GRAVITY_ACCEL = 115.0
local WALK_SPEED = 20.0
local SPRINT_SPEED = 27.5
local CROUCH_SPEED = 11.5
local JUMP_IMPULSE_SPEED = 48.0
local LEAP_COOLDOWN_SECONDS = 4.0
local LEAP_CAPTURE_RANGE = 8.5
local GROUND_RAY_EXTRA = 2.0

-- Disable built-in Humanoid states that activate Roblox's C++ +Y upright gyro & Freefall pose
local DISABLED_HUMANOID_STATES: { Enum.HumanoidStateType } = {
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.GettingUp,
	Enum.HumanoidStateType.Jumping,
	Enum.HumanoidStateType.Freefall,
	Enum.HumanoidStateType.Landed,
	Enum.HumanoidStateType.Climbing,
	Enum.HumanoidStateType.Swimming,
	Enum.HumanoidStateType.Seated,
	Enum.HumanoidStateType.PlatformStanding,
	Enum.HumanoidStateType.Flying,
}

type AnimState = {
	character: Model,
	idleTrack: AnimationTrack?,
	runTrack: AnimationTrack?,
	fallTrack: AnimationTrack?,
	activeName: string,
}

local R15_FALLBACK_ANIMS = {
	idle = "rbxassetid://507766388",
	run = "rbxassetid://507767714",
	fall = "rbxassetid://507767968",
}

local R6_FALLBACK_ANIMS = {
	idle = "http://www.roblox.com/asset/?id=180435571",
	run = "http://www.roblox.com/asset/?id=180426354",
	fall = "http://www.roblox.com/asset/?id=180436148",
}

local function extractAnimId(
	animateScript: Instance?,
	folderName: string,
	fallbackId: string
): string
	if animateScript then
		local container = animateScript:FindFirstChild(folderName)
		if container then
			for _, child in container:GetChildren() do
				if child:IsA("Animation") and child.AnimationId ~= "" then
					return child.AnimationId
				end
			end
		end
	end
	return fallbackId
end

local function loadTrack(
	animator: Animator,
	animId: string,
	looped: boolean,
	priority: Enum.AnimationPriority
): AnimationTrack?
	local anim = Instance.new("Animation")
	anim.AnimationId = animId
	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if ok and track then
		track.Looped = looped
		track.Priority = priority
		return track
	end
	return nil
end

local function setupSixAxisAnimator(character: Model, humanoid: Humanoid): AnimState
	local animateScript = character:FindFirstChild("Animate")
	if animateScript and animateScript:IsA("LocalScript") then
		animateScript.Enabled = false
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		local created = Instance.new("Animator")
		created.Parent = humanoid
		animator = created
	end
	local animInst = animator :: Animator

	-- Stop any stuck Freefall / default tracks that started before our Physics state locked in
	for _, existingTrack in animInst:GetPlayingAnimationTracks() do
		existingTrack:Stop(0.05)
	end

	local defaults = if humanoid.RigType == Enum.HumanoidRigType.R6
		then R6_FALLBACK_ANIMS
		else R15_FALLBACK_ANIMS

	local idleId = extractAnimId(animateScript, "idle", defaults.idle)
	local runId =
		extractAnimId(animateScript, "run", extractAnimId(animateScript, "walk", defaults.run))
	local fallId = extractAnimId(animateScript, "fall", defaults.fall)

	return {
		character = character,
		idleTrack = loadTrack(animInst, idleId, true, Enum.AnimationPriority.Idle),
		runTrack = loadTrack(animInst, runId, true, Enum.AnimationPriority.Movement),
		fallTrack = loadTrack(animInst, fallId, true, Enum.AnimationPriority.Movement),
		activeName = "",
	}
end

local function updateSixAxisAnimations(
	animState: AnimState,
	isGrounded: boolean,
	planarSpeed: number
)
	-- Keep default Animate disabled even if added late by Character loading
	local animateScript = animState.character:FindFirstChild("Animate")
	if animateScript and animateScript:IsA("LocalScript") and animateScript.Enabled then
		animateScript.Enabled = false
		local hum = animState.character:FindFirstChildOfClass("Humanoid")
		local animator = if hum then hum:FindFirstChildOfClass("Animator") else nil
		if animator then
			for _, tr in animator:GetPlayingAnimationTracks() do
				if
					tr ~= animState.idleTrack
					and tr ~= animState.runTrack
					and tr ~= animState.fallTrack
				then
					tr:Stop(0.05)
				end
			end
		end
	end

	local desired = if not isGrounded then "fall" elseif planarSpeed > 1.2 then "run" else "idle"

	if desired ~= animState.activeName then
		animState.activeName = desired
		if desired == "run" then
			if animState.idleTrack and animState.idleTrack.IsPlaying then
				animState.idleTrack:Stop(0.12)
			end
			if animState.fallTrack and animState.fallTrack.IsPlaying then
				animState.fallTrack:Stop(0.12)
			end
			if animState.runTrack and not animState.runTrack.IsPlaying then
				animState.runTrack:Play(0.12)
			end
		elseif desired == "idle" then
			if animState.runTrack and animState.runTrack.IsPlaying then
				animState.runTrack:Stop(0.15)
			end
			if animState.fallTrack and animState.fallTrack.IsPlaying then
				animState.fallTrack:Stop(0.12)
			end
			if animState.idleTrack and not animState.idleTrack.IsPlaying then
				animState.idleTrack:Play(0.15)
			end
		else
			if animState.runTrack and animState.runTrack.IsPlaying then
				animState.runTrack:Stop(0.15)
			end
			if animState.idleTrack and animState.idleTrack.IsPlaying then
				animState.idleTrack:Stop(0.15)
			end
			if animState.fallTrack and not animState.fallTrack.IsPlaying then
				animState.fallTrack:Play(0.15)
			end
		end
	end

	if desired == "run" and animState.runTrack then
		animState.runTrack:AdjustSpeed(math.clamp(planarSpeed / 16.0, 0.55, 2.1))
	end
end

local function getAssemblyMass(character: Model): number
	local total = 0
	for _, inst in character:GetDescendants() do
		if inst:IsA("BasePart") and not inst.Massless then
			total += inst.Mass
		end
	end
	return math.max(total, 1)
end

function GravityController.new(
	cameraController: EscherCamera.EscherCameraController,
	onGravityChanged: ((UnitAxis) -> ())?
): GravityControllerInstance
	local localPlayer = Players.LocalPlayer
	local currentDown: UnitAxis = "NegY"
	local activeDownVec: Vec3 = GravityMath.axisToVec3("NegY")
	local rampHoldTimer = 0.0
	local facingForward: Vec3 = { x = 0, y = 0, z = -1 }
	local visualBasis: Basis3 = GravityMath.identityBasis()
	local lastProcessedForcedSeq = -1

	local leapCooldown = 0.0
	local jumpDebounce = 0.0
	local triggerDebounce = 0.0
	local sprinting = false
	local crouching = false
	local jumpQueued = false
	local animState: AnimState? = nil
	local configuredHumanoid: Humanoid? = nil

	local connections: { RBXScriptConnection } = {}
	local activeRigAttachments: { Instance } = {}

	local controller = {} :: any

	function controller.getDownAxis(_self: GravityControllerInstance): UnitAxis
		return currentDown
	end

	function controller.getLeapCooldown(_self: GravityControllerInstance): number
		return math.max(0, leapCooldown)
	end

	function controller.isSprinting(_self: GravityControllerInstance): boolean
		return sprinting and not crouching
	end

	function controller.setDownAxis(_self: GravityControllerInstance, newDown: UnitAxis)
		local newDownVec = GravityMath.axisToVec3(newDown)
		local newUp = GravityMath.scale(newDownVec, -1)
		local oldUp = GravityMath.scale(activeDownVec, -1)
		activeDownVec = newDownVec
		rampHoldTimer = 0.0
		if newDown == currentDown then
			cameraController:setGravityUp(newUp)
			return
		end
		facingForward = GravityMath.transportVectorAcrossUpChange(
			oldUp,
			newUp,
			facingForward,
			visualBasis.right
		)
		currentDown = newDown
		localPlayer:SetAttribute("DownAxis", newDown)
		cameraController:setGravityUp(newUp)
		if onGravityChanged then
			onGravityChanged(newDown)
		end
	end

	local function scanNearestClaimableWall(rootPart: BasePart): (UnitAxis?, Vector3?)
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local char = localPlayer.Character
		if char then
			rayParams.FilterDescendantsInstances = { char }
		end
		rayParams.IgnoreWater = true

		local bestDist = LEAP_CAPTURE_RANGE + 1
		local bestAxis: UnitAxis? = nil
		local bestHitPos: Vector3? = nil

		for _, candidateDown in GravityMath.ALL_AXES do
			if candidateDown ~= currentDown then
				local dir = RobloxAdapter.toVector3(GravityMath.axisToVec3(candidateDown))
				local result =
					Workspace:Raycast(rootPart.Position, dir * LEAP_CAPTURE_RANGE, rayParams)
				if result and result.Instance and result.Instance.CanCollide then
					local claimable = result.Instance:GetAttribute("ClaimableSurface") ~= false
					local decision = GravityMath.evaluateGravityLeap(
						currentDown,
						leapCooldown,
						LEAP_CAPTURE_RANGE,
						{
							hitDistance = result.Distance,
							surfaceNormal = RobloxAdapter.fromVector3(result.Normal),
							isClaimable = claimable,
						}
					)
					if decision.canLeap and result.Distance < bestDist then
						bestDist = result.Distance
						bestAxis = decision.targetDown
						bestHitPos = result.Position
					end
				end
			end
		end

		return bestAxis, bestHitPos
	end

	function controller.tryGravityLeap(_self: GravityControllerInstance): boolean
		if leapCooldown > 0 then
			return false
		end
		local char = localPlayer.Character
		if not char then
			return false
		end
		local rootPart = char:FindFirstChild("HumanoidRootPart")
		if not rootPart or not rootPart:IsA("BasePart") then
			return false
		end

		local targetDown, hitPos = scanNearestClaimableWall(rootPart)
		if targetDown == nil then
			return false
		end

		leapCooldown = LEAP_COOLDOWN_SECONDS
		triggerDebounce = 0.28
		controller:setDownAxis(targetDown)

		local downVec = RobloxAdapter.toVector3(GravityMath.axisToVec3(targetDown))
		if hitPos then
			rootPart.AssemblyLinearVelocity = downVec * 22
		end
		return true
	end

	local function ensurePhysicsConstraints(
		character: Model
	): (BasePart?, VectorForce?, AlignOrientation?, Humanoid?)
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not rootPart or not rootPart:IsA("BasePart") or not humanoid then
			return nil, nil, nil, nil
		end

		-- Lock Humanoid into Physics state so Roblox's C++ +Y gyro & Freefall pose never interfere!
		if configuredHumanoid ~= humanoid then
			configuredHumanoid = humanoid
			for _, st in DISABLED_HUMANOID_STATES do
				humanoid:SetStateEnabled(st, false)
			end
		end
		humanoid.AutoRotate = false
		humanoid.PlatformStand = false
		if humanoid:GetState() ~= Enum.HumanoidStateType.Physics then
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end

		if animState == nil or animState.character ~= character then
			animState = setupSixAxisAnimator(character, humanoid)
		end

		local attachment = rootPart:FindFirstChild("EscherRootAttachment")
		if not attachment or not attachment:IsA("Attachment") then
			local newAtt = Instance.new("Attachment")
			newAtt.Name = "EscherRootAttachment"
			newAtt.Parent = rootPart
			attachment = newAtt
			table.insert(activeRigAttachments, newAtt)
		end

		local vf = rootPart:FindFirstChild("EscherGravityForce")
		if not vf or not vf:IsA("VectorForce") then
			local newVf = Instance.new("VectorForce")
			newVf.Name = "EscherGravityForce"
			newVf.Attachment0 = attachment :: Attachment
			newVf.RelativeTo = Enum.ActuatorRelativeTo.World
			newVf.ApplyAtCenterOfMass = true
			newVf.Parent = rootPart
			vf = newVf
			table.insert(activeRigAttachments, newVf)
		end

		local ao = rootPart:FindFirstChild("EscherAlignOrientation")
		if not ao or not ao:IsA("AlignOrientation") then
			local newAo = Instance.new("AlignOrientation")
			newAo.Name = "EscherAlignOrientation"
			newAo.Mode = Enum.OrientationAlignmentMode.OneAttachment
			newAo.Attachment0 = attachment :: Attachment
			newAo.RigidityEnabled = true
			newAo.MaxTorque = math.huge
			newAo.Responsiveness = 200
			newAo.Parent = rootPart
			ao = newAo
			table.insert(activeRigAttachments, newAo)
		end

		return rootPart, vf :: VectorForce, ao :: AlignOrientation, humanoid
	end

	local function readMoveInput(): (number, number)
		local forwardInput = 0
		local rightInput = 0
		if
			UserInputService:IsKeyDown(Enum.KeyCode.W)
			or UserInputService:IsKeyDown(Enum.KeyCode.Up)
		then
			forwardInput += 1
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.S)
			or UserInputService:IsKeyDown(Enum.KeyCode.Down)
		then
			forwardInput -= 1
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.D)
			or UserInputService:IsKeyDown(Enum.KeyCode.Right)
		then
			rightInput += 1
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.A)
			or UserInputService:IsKeyDown(Enum.KeyCode.Left)
		then
			rightInput -= 1
		end
		return forwardInput, rightInput
	end

	function controller.start(_self: GravityControllerInstance)
		controller:stop()

		local spawnAttr = localPlayer:GetAttribute("SpawnDownAxis")
		if typeof(spawnAttr) == "string" and spawnAttr ~= "" then
			currentDown = spawnAttr :: UnitAxis
		end
		activeDownVec = GravityMath.axisToVec3(currentDown)
		local initUp = GravityMath.axisToVec3(GravityMath.upAxisForDown(currentDown))
		visualBasis = GravityMath.basisFromUpAndForward(initUp, facingForward)
		localPlayer:SetAttribute("DownAxis", currentDown)
		cameraController:setGravityUp(initUp)

		table.insert(
			connections,
			UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
				if gameProcessed then
					return
				end
				if input.KeyCode == Enum.KeyCode.Space then
					jumpQueued = true
				elseif input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.F then
					controller:tryGravityLeap()
				elseif input.KeyCode == Enum.KeyCode.LeftShift then
					sprinting = true
				elseif
					input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl
				then
					crouching = not crouching
				end
			end)
		)

		table.insert(
			connections,
			UserInputService.InputEnded:Connect(function(input: InputObject)
				if input.KeyCode == Enum.KeyCode.LeftShift then
					sprinting = false
				end
			end)
		)

		table.insert(
			connections,
			localPlayer.CharacterAdded:Connect(function()
				animState = nil
				configuredHumanoid = nil
				local attrDown = localPlayer:GetAttribute("SpawnDownAxis")
				local nextDown: UnitAxis = if typeof(attrDown) == "string"
						and attrDown ~= ""
					then attrDown :: UnitAxis
					else "NegY"
				controller:setDownAxis(nextDown)
				local upVec = GravityMath.axisToVec3(GravityMath.upAxisForDown(currentDown))
				visualBasis = GravityMath.basisFromUpAndForward(upVec, facingForward)
			end)
		)

		table.insert(
			connections,
			RunService.Heartbeat:Connect(function(dt: number)
				leapCooldown = math.max(0, leapCooldown - dt)
				jumpDebounce = math.max(0, jumpDebounce - dt)
				triggerDebounce = math.max(0, triggerDebounce - dt)
				rampHoldTimer = math.max(0, rampHoldTimer - dt)

				-- Honor server-authoritative gravity teleports / respawns via monotonic sequence counter
				local forcedSeq = localPlayer:GetAttribute("ForcedGravitySeq")
				local forcedDown = localPlayer:GetAttribute("ForcedDownAxis")
				if
					typeof(forcedSeq) == "number"
					and forcedSeq ~= lastProcessedForcedSeq
					and typeof(forcedDown) == "string"
					and forcedDown ~= ""
				then
					lastProcessedForcedSeq = forcedSeq
					controller:setDownAxis(forcedDown :: UnitAxis)
				end

				local character = localPlayer.Character
				if not character then
					return
				end
				local rootPart, gravityForce, alignOrientation, humanoid =
					ensurePhysicsConstraints(character)
				if not rootPart or not gravityForce or not alignOrientation or not humanoid then
					return
				end

				local downVec3 = GravityMath.normalize(activeDownVec)
				local upVec3 = GravityMath.scale(downVec3, -1)
				local downRbx = RobloxAdapter.toVector3(downVec3)
				local upRbx = RobloxAdapter.toVector3(upVec3)

				local rayParams = RaycastParams.new()
				rayParams.FilterType = Enum.RaycastFilterType.Exclude
				local excludeList: { Instance } = { character }
				local fx = Workspace:FindFirstChild("PerceptionFX")
				if fx then
					table.insert(excludeList, fx)
				end
				rayParams.FilterDescendantsInstances = excludeList
				rayParams.IgnoreWater = true

				local hipHeight = if humanoid.RigType == Enum.HumanoidRigType.R6
					then 2.0
					else math.max(humanoid.HipHeight, 1.8)
				local hipOffset = hipHeight + rootPart.Size.Y * 0.5
				local groundRayLen = hipOffset + GROUND_RAY_EXTRA
				local groundHit =
					Workspace:Raycast(rootPart.Position, downRbx * groundRayLen, rayParams)

				local camForward, camRight = cameraController:getMoveDirections()
				local fwdIn, rightIn = readMoveInput()
				local rawWish = camForward * fwdIn + camRight * rightIn
				local wishDir = if rawWish.Magnitude > 0.01 then rawWish.Unit else Vector3.zero

				-- Probe ahead & underfoot for curved Escher ramp treads (StepDownVector) so 45-deg halfway steps grab firmly!
				local stepProbeHit: RaycastResult? = nil
				if wishDir.Magnitude > 0.1 then
					stepProbeHit = Workspace:Raycast(
						rootPart.Position + wishDir * 1.85 + upRbx * 0.75,
						downRbx * (hipOffset + 3.1),
						rayParams
					)
				end

				local probePart = if stepProbeHit and stepProbeHit.Instance
					then stepProbeHit.Instance
					else nil
				local underPart = if groundHit and groundHit.Instance
					then groundHit.Instance
					else nil
				local rampPart: BasePart? = nil
				local rampStepVec: Vector3? = nil
				if probePart then
					local attr = probePart:GetAttribute("StepDownVector")
					if typeof(attr) == "Vector3" then
						rampPart = probePart
						rampStepVec = attr
					end
				end
				if rampPart == nil and underPart then
					local attr = underPart:GetAttribute("StepDownVector")
					if typeof(attr) == "Vector3" then
						rampPart = underPart
						rampStepVec = attr
					end
				end

				if rampPart ~= nil and rampStepVec ~= nil then
					local nextDownVec =
						GravityMath.normalize(RobloxAdapter.fromVector3(rampStepVec))
					local oldUp = GravityMath.scale(activeDownVec, -1)
					local nextUp = GravityMath.scale(nextDownVec, -1)
					if GravityMath.distance(oldUp, nextUp) > 0.005 then
						facingForward = GravityMath.transportVectorAcrossUpChange(
							oldUp,
							nextUp,
							facingForward,
							visualBasis.right
						)
						activeDownVec = nextDownVec
						cameraController:setGravityUp(nextUp)
					end
					rampHoldTimer = 0.24

					local stepTargetDown = rampPart:GetAttribute("TargetDownAxis")
					if typeof(stepTargetDown) == "string" and stepTargetDown ~= currentDown then
						currentDown = stepTargetDown :: UnitAxis
						localPlayer:SetAttribute("DownAxis", currentDown)
						if onGravityChanged then
							onGravityChanged(currentDown)
						end
					end

					downVec3 = activeDownVec
					upVec3 = nextUp
					downRbx = RobloxAdapter.toVector3(downVec3)
					upRbx = RobloxAdapter.toVector3(upVec3)
					groundHit = Workspace:Raycast(
						rootPart.Position,
						downRbx * (groundRayLen + 0.8),
						rayParams
					)
				else
					-- Off curved ramp: check discrete TargetDownAxis parts or snap cleanly back to cardinal currentDown
					local hitPart = probePart or underPart
					if triggerDebounce <= 0 and hitPart then
						local stepTargetDown = hitPart:GetAttribute("TargetDownAxis")
						if typeof(stepTargetDown) == "string" and stepTargetDown ~= currentDown then
							triggerDebounce = 0.20
							controller:setDownAxis(stepTargetDown :: UnitAxis)
						end
					end

					if rampHoldTimer <= 0 then
						local cardinalDown = GravityMath.axisToVec3(currentDown)
						if GravityMath.distance(activeDownVec, cardinalDown) > 0.005 then
							local oldUp = GravityMath.scale(activeDownVec, -1)
							local nextUp = GravityMath.scale(cardinalDown, -1)
							facingForward = GravityMath.transportVectorAcrossUpChange(
								oldUp,
								nextUp,
								facingForward,
								visualBasis.right
							)
							activeDownVec = cardinalDown
							cameraController:setGravityUp(nextUp)
						end
					end

					downVec3 = GravityMath.normalize(activeDownVec)
					upVec3 = GravityMath.scale(downVec3, -1)
					downRbx = RobloxAdapter.toVector3(downVec3)
					upRbx = RobloxAdapter.toVector3(upVec3)
					groundHit =
						Workspace:Raycast(rootPart.Position, downRbx * groundRayLen, rayParams)
				end

				local mass = getAssemblyMass(character)
				local counterDefaultGravity = Vector3.new(0, mass * Workspace.Gravity, 0)
				local customGravity = downRbx * (mass * LOCAL_GRAVITY_ACCEL)
				gravityForce.Force = counterDefaultGravity + customGravity

				-- Re-project wishDir onto active step/floor plane so forward movement hugs curved ramps!
				local camFwd2, camRight2 = cameraController:getMoveDirections()
				local rawWish2 = camFwd2 * fwdIn + camRight2 * rightIn
				local planarWish = rawWish2 - upRbx * rawWish2:Dot(upRbx)
				wishDir = if planarWish.Magnitude > 0.01 then planarWish.Unit else Vector3.zero

				local isGrounded = groundHit ~= nil and groundHit.Distance <= (hipOffset + 1.05)
				local currentVel = rootPart.AssemblyLinearVelocity
				local verticalSpeed = currentVel:Dot(upRbx)
				local verticalVel = upRbx * verticalSpeed

				-- Stand cleanly at hipOffset above local floor/wall/ceiling
				if groundHit and verticalSpeed <= 2.5 then
					local targetDist = hipOffset + 0.04
					local penetration = targetDist - groundHit.Distance
					if penetration > -0.45 and penetration < 2.5 then
						verticalVel = upRbx * math.clamp(penetration * 16.0, -10.0, 24.0)
						isGrounded = true
					end
				end

				local speedMultAttr = localPlayer:GetAttribute("SpeedMultiplier")
				local speedMult = if typeof(speedMultAttr) == "number" then speedMultAttr else 1.0
				local baseSpeed = if crouching
					then CROUCH_SPEED
					elseif sprinting then SPRINT_SPEED
					else WALK_SPEED
				local desiredPlanarVel = wishDir * (baseSpeed * speedMult)
				local currentPlanarVel = currentVel - upRbx * currentVel:Dot(upRbx)
				local accelRate = if isGrounded
					then math.clamp(dt * 16.0, 0, 1)
					else math.clamp(dt * 6.0, 0, 1)
				local nextPlanarVel = currentPlanarVel:Lerp(desiredPlanarVel, accelRate)

				if jumpQueued then
					jumpQueued = false
					if isGrounded and jumpDebounce <= 0 then
						jumpDebounce = 0.22
						verticalVel = upRbx * JUMP_IMPULSE_SPEED
						isGrounded = false
					elseif not isGrounded then
						controller:tryGravityLeap()
					end
				end

				rootPart.AssemblyLinearVelocity = nextPlanarVel + verticalVel
				rootPart.AssemblyAngularVelocity = Vector3.zero

				local planarSpeed = nextPlanarVel.Magnitude
				localPlayer:SetAttribute(
					"IsSprinting",
					sprinting and planarSpeed > 3.0 and not crouching
				)
				localPlayer:SetAttribute("IsMoving", planarSpeed > 1.0)

				if wishDir.Magnitude > 0.05 then
					facingForward = RobloxAdapter.fromVector3(wishDir)
				else
					-- Keep facing projected cleanly onto current floor plane
					local projected = GravityMath.projectOntoPlane(facingForward, upVec3)
					if GravityMath.length(projected) > 0.05 then
						facingForward = GravityMath.normalize(projected)
					end
				end

				local desiredCharBasis: Basis3 =
					GravityMath.basisFromUpAndForward(upVec3, facingForward)
				visualBasis = GravityMath.slerpBasis(
					visualBasis,
					desiredCharBasis,
					math.clamp(dt * 16.0, 0, 1)
				)

				-- Apply orientation rigidly to BOTH AlignOrientation and RootPart CFrame so ceiling/wall running is 100% locked
				local rotCF = RobloxAdapter.toCFrame({ x = 0, y = 0, z = 0 }, visualBasis)
				alignOrientation.CFrame = rotCF
				rootPart.CFrame = RobloxAdapter.toCFrame(
					RobloxAdapter.fromVector3(rootPart.Position),
					visualBasis
				)

				if animState then
					updateSixAxisAnimations(animState, isGrounded, planarSpeed)
				end
			end)
		)
	end

	function controller.stop(_self: GravityControllerInstance)
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
		for _, inst in activeRigAttachments do
			if inst.Parent then
				inst:Destroy()
			end
		end
		table.clear(activeRigAttachments)
		animState = nil
		configuredHumanoid = nil
	end

	return controller :: GravityControllerInstance
end

return GravityController
