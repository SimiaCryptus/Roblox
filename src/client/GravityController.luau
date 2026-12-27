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
local JUMP_IMPULSE_SPEED = 46.0
local LEAP_COOLDOWN_SECONDS = 4.0
local LEAP_CAPTURE_RANGE = 7.5
local GROUND_RAY_EXTRA = 1.6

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
	local facingForward: Vec3 = { x = 0, y = 0, z = -1 }
	local leapCooldown = 0.0
	local jumpDebounce = 0.0
	local triggerDebounce = 0.0
	local sprinting = false
	local crouching = false
	local jumpQueued = false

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
		if newDown == currentDown then
			return
		end
		local oldUp = GravityMath.axisToVec3(GravityMath.upAxisForDown(currentDown))
		local newUp = GravityMath.axisToVec3(GravityMath.upAxisForDown(newDown))
		facingForward = GravityMath.transportVectorAcrossUpChange(oldUp, newUp, facingForward)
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
			-- Pull gently toward claimed wall so landing feels crisp
			rootPart.AssemblyLinearVelocity = downVec * 18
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

		humanoid.PlatformStand = true
		humanoid.AutoRotate = false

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
			newAo.MaxTorque = 1e7
			newAo.Responsiveness = 38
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

		localPlayer:SetAttribute("DownAxis", currentDown)
		cameraController:setGravityUp(
			GravityMath.axisToVec3(GravityMath.upAxisForDown(currentDown))
		)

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
				local attrDown = localPlayer:GetAttribute("SpawnDownAxis")
				if typeof(attrDown) == "string" then
					currentDown = attrDown :: UnitAxis
				else
					currentDown = "NegY"
				end
				localPlayer:SetAttribute("DownAxis", currentDown)
				cameraController:setGravityUp(
					GravityMath.axisToVec3(GravityMath.upAxisForDown(currentDown))
				)
				if onGravityChanged then
					onGravityChanged(currentDown)
				end
			end)
		)

		table.insert(
			connections,
			RunService.Heartbeat:Connect(function(dt: number)
				leapCooldown = math.max(0, leapCooldown - dt)
				jumpDebounce = math.max(0, jumpDebounce - dt)
				triggerDebounce = math.max(0, triggerDebounce - dt)

				-- Honor server-authoritative gravity teleports / respawns
				local forcedDown = localPlayer:GetAttribute("ForcedDownAxis")
				if typeof(forcedDown) == "string" and forcedDown ~= "" then
					localPlayer:SetAttribute("ForcedDownAxis", "")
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

				local downVec3 = GravityMath.axisToVec3(currentDown)
				local upVec3 = GravityMath.scale(downVec3, -1)
				local downRbx = RobloxAdapter.toVector3(downVec3)
				local upRbx = RobloxAdapter.toVector3(upVec3)

				local mass = getAssemblyMass(character)
				local counterDefaultGravity = Vector3.new(0, mass * Workspace.Gravity, 0)
				local customGravity = downRbx * (mass * LOCAL_GRAVITY_ACCEL)
				gravityForce.Force = counterDefaultGravity + customGravity

				local rayParams = RaycastParams.new()
				rayParams.FilterType = Enum.RaycastFilterType.Exclude
				rayParams.FilterDescendantsInstances = { character }
				rayParams.IgnoreWater = true

				local hipOffset = humanoid.HipHeight + rootPart.Size.Y * 0.5
				local groundRayLen = hipOffset + GROUND_RAY_EXTRA
				local groundHit =
					Workspace:Raycast(rootPart.Position, downRbx * groundRayLen, rayParams)

				-- Also check forward step probe so climbing folded Escher stairs transitions smoothly
				local camForward, camRight = cameraController:getMoveDirections()
				local fwdIn, rightIn = readMoveInput()
				local rawWish = camForward * fwdIn + camRight * rightIn
				local wishDir = if rawWish.Magnitude > 0.01 then rawWish.Unit else Vector3.zero

				if triggerDebounce <= 0 then
					local stepProbeHit: RaycastResult? = nil
					if wishDir.Magnitude > 0.1 then
						stepProbeHit = Workspace:Raycast(
							rootPart.Position + wishDir * 2.2,
							downRbx * (hipOffset + 2.4) + wishDir * 2.0,
							rayParams
						)
					end
					local hitPart = if stepProbeHit and stepProbeHit.Instance
						then stepProbeHit.Instance
						elseif groundHit and groundHit.Instance then groundHit.Instance
						else nil

					if hitPart then
						local stepTargetDown = hitPart:GetAttribute("TargetDownAxis")
						if typeof(stepTargetDown) == "string" and stepTargetDown ~= currentDown then
							triggerDebounce = 0.20
							controller:setDownAxis(stepTargetDown :: UnitAxis)
							downVec3 = GravityMath.axisToVec3(currentDown)
							upVec3 = GravityMath.scale(downVec3, -1)
							downRbx = RobloxAdapter.toVector3(downVec3)
							upRbx = RobloxAdapter.toVector3(upVec3)
						end
					end
				end

				local isGrounded = groundHit ~= nil and groundHit.Distance <= (hipOffset + 0.9)
				local currentVel = rootPart.AssemblyLinearVelocity
				local verticalSpeed = currentVel:Dot(upRbx)
				local verticalVel = upRbx * verticalSpeed

				-- Maintain clean standing height above local floor so PlatformStand rig doesn't sink
				if groundHit and verticalSpeed <= 2.0 then
					local targetDist = hipOffset + 0.05
					local penetration = targetDist - groundHit.Distance
					if penetration > -0.35 and penetration < 2.2 then
						verticalVel = upRbx * math.clamp(penetration * 14.0, -8.0, 22.0)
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
					else math.clamp(dt * 5.5, 0, 1)
				local nextPlanarVel = currentPlanarVel:Lerp(desiredPlanarVel, accelRate)

				if jumpQueued then
					jumpQueued = false
					if isGrounded and jumpDebounce <= 0 then
						jumpDebounce = 0.22
						verticalVel = upRbx * JUMP_IMPULSE_SPEED
					elseif not isGrounded then
						-- Mid-air Space doubles as intuitive Gravity Leap onto a nearby wall!
						controller:tryGravityLeap()
					end
				end

				rootPart.AssemblyLinearVelocity = nextPlanarVel + verticalVel
				localPlayer:SetAttribute(
					"IsSprinting",
					sprinting and wishDir.Magnitude > 0.2 and not crouching
				)
				localPlayer:SetAttribute("IsMoving", wishDir.Magnitude > 0.2)

				if wishDir.Magnitude > 0.05 then
					facingForward = RobloxAdapter.fromVector3(wishDir)
				end
				local charBasis: Basis3 = GravityMath.basisFromUpAndForward(upVec3, facingForward)
				alignOrientation.CFrame = RobloxAdapter.toCFrame({ x = 0, y = 0, z = 0 }, charBasis)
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
	end

	return controller :: GravityControllerInstance
end

return GravityController
