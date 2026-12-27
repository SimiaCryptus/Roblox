--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GravityMath = require(ReplicatedStorage.Shared.GravityMath)
local RobloxAdapter = require(ReplicatedStorage.Shared.RobloxAdapter)
local Types = require(ReplicatedStorage.Shared.Types)

type Basis3 = Types.Basis3
type Vec3 = Types.Vec3
type ComfortMode = Types.ComfortMode

export type EscherCameraController = {
	setGravityUp: (self: EscherCameraController, newUp: Vec3) -> (),
	setComfortMode: (self: EscherCameraController, mode: ComfortMode) -> (),
	getComfortMode: (self: EscherCameraController) -> ComfortMode,
	getTransitionPulse: (self: EscherCameraController) -> number,
	getMoveDirections: (self: EscherCameraController) -> (Vector3, Vector3),
	getCameraCFrame: (self: EscherCameraController) -> CFrame,
	start: (self: EscherCameraController) -> (),
	stop: (self: EscherCameraController) -> (),
}

local EscherCamera = {}

local MOUSE_SENSITIVITY = 0.0042
local PITCH_LIMIT = math.rad(76)
local CAMERA_DISTANCE = 13.5
local SHOULDER_HEIGHT = 2.4

function EscherCamera.new(): EscherCameraController
	local localPlayer = Players.LocalPlayer
	local referenceBasis: Basis3 = GravityMath.identityBasis()
	local fromBasis: Basis3 = GravityMath.identityBasis()
	local targetBasis: Basis3 = GravityMath.identityBasis()
	local transitionElapsed = 1.0
	local transitionDuration = 0.30
	local activeTransitionSpan = 0.30
	local isContinuousRampStep = false
	local comfortMode: ComfortMode = "SmoothFlow"

	local yaw = 0.0
	local pitch = -0.26
	local zoomDistance = CAMERA_DISTANCE
	local rightMouseDown = false
	local connections: { RBXScriptConnection } = {}

	local function currentInterpolatedBasis(): Basis3
		if transitionElapsed >= activeTransitionSpan then
			return targetBasis
		end
		local rawT = math.clamp(transitionElapsed / math.max(activeTransitionSpan, 0.01), 0, 1)
		-- Use immediate ease-out for small curved ramp steps so camera never lags behind walking
		local eased = if isContinuousRampStep
			then (1 - (1 - rawT) * (1 - rawT))
			else (rawT * rawT * (3 - 2 * rawT))
		return GravityMath.slerpBasis(fromBasis, targetBasis, eased)
	end

	local function buildLocalYawBasis(base: Basis3): Basis3
		local cy = math.cos(yaw)
		local sy = math.sin(yaw)
		-- Rotate right & back around base.up by yaw
		local right =
			GravityMath.add(GravityMath.scale(base.right, cy), GravityMath.scale(base.back, -sy))
		local back =
			GravityMath.add(GravityMath.scale(base.right, sy), GravityMath.scale(base.back, cy))
		return {
			right = GravityMath.normalize(right),
			up = base.up,
			back = GravityMath.normalize(back),
		}
	end

	local controller = {} :: any

	function controller.setComfortMode(_self: EscherCameraController, mode: ComfortMode)
		comfortMode = mode
		transitionDuration = if mode == "SmoothFlow" then 0.30 else 0.12
	end

	function controller.getComfortMode(_self: EscherCameraController): ComfortMode
		return comfortMode
	end

	function controller.getTransitionPulse(_self: EscherCameraController): number
		if isContinuousRampStep or transitionElapsed >= activeTransitionSpan then
			return 0.0
		end
		local alpha = math.clamp(transitionElapsed / math.max(activeTransitionSpan, 0.01), 0, 1)
		return math.sin(alpha * math.pi)
	end

	function controller.setGravityUp(_self: EscherCameraController, newUpRaw: Vec3)
		local newUp = GravityMath.normalize(newUpRaw)
		if GravityMath.distance(newUp, targetBasis.up) < 0.008 then
			return
		end
		local live = currentInterpolatedBasis()
		local cosDelta = math.clamp(GravityMath.dot(live.up, newUp), -1, 1)
		-- Small incremental steps (< 32 deg) glide quickly along curved Escher ramps
		isContinuousRampStep = cosDelta > 0.84
		activeTransitionSpan = if isContinuousRampStep then 0.10 else transitionDuration
		fromBasis = live
		targetBasis = GravityMath.transportBasis(targetBasis, newUp)
		referenceBasis = targetBasis
		transitionElapsed = 0.0
	end

	function controller.getMoveDirections(_self: EscherCameraController): (Vector3, Vector3)
		local base = currentInterpolatedBasis()
		local yawBasis = buildLocalYawBasis(base)
		local forward = RobloxAdapter.toVector3(GravityMath.scale(yawBasis.back, -1))
		local right = RobloxAdapter.toVector3(yawBasis.right)
		return forward, right
	end

	function controller.getCameraCFrame(_self: EscherCameraController): CFrame
		local camera = Workspace.CurrentCamera
		if camera then
			return camera.CFrame
		end
		return CFrame.identity
	end

	function controller.start(_self: EscherCameraController)
		controller:stop()

		table.insert(
			connections,
			UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
				if gameProcessed then
					return
				end
				if input.UserInputType == Enum.UserInputType.MouseButton2 then
					rightMouseDown = true
					UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
				end
			end)
		)

		table.insert(
			connections,
			UserInputService.InputEnded:Connect(function(input: InputObject)
				if input.UserInputType == Enum.UserInputType.MouseButton2 then
					rightMouseDown = false
					UserInputService.MouseBehavior = Enum.MouseBehavior.Default
				end
			end)
		)

		table.insert(
			connections,
			UserInputService.InputChanged:Connect(
				function(input: InputObject, gameProcessed: boolean)
					if input.UserInputType == Enum.UserInputType.MouseMovement then
						if
							rightMouseDown
							or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
							or UserInputService.MouseBehavior
								== Enum.MouseBehavior.LockCurrentPosition
						then
							yaw -= input.Delta.X * MOUSE_SENSITIVITY
							pitch = math.clamp(
								pitch - input.Delta.Y * MOUSE_SENSITIVITY,
								-PITCH_LIMIT,
								PITCH_LIMIT
							)
						end
					elseif
						input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed
					then
						zoomDistance = math.clamp(zoomDistance - input.Position.Z * 1.5, 6.0, 22.0)
					end
				end
			)
		)

		RunService:BindToRenderStep(
			"EscherCameraStep",
			Enum.RenderPriority.Camera.Value + 1,
			function(dt: number)
				local camera = Workspace.CurrentCamera
				if not camera then
					return
				end
				local character = localPlayer.Character
				if not character then
					return
				end
				local rootPart = character:FindFirstChild("HumanoidRootPart")
				if not rootPart or not rootPart:IsA("BasePart") then
					return
				end

				camera.CameraType = Enum.CameraType.Scriptable
				if transitionElapsed < activeTransitionSpan then
					transitionElapsed = math.min(activeTransitionSpan, transitionElapsed + dt)
				else
					referenceBasis = targetBasis
				end

				local base = if transitionElapsed < activeTransitionSpan
					then currentInterpolatedBasis()
					else referenceBasis
				local yawBasis = buildLocalYawBasis(base)

				-- Apply pitch around yawBasis.right
				local cp = math.cos(pitch)
				local sp = math.sin(pitch)
				local pitchedUp = GravityMath.add(
					GravityMath.scale(yawBasis.up, cp),
					GravityMath.scale(yawBasis.back, sp)
				)
				local pitchedBack = GravityMath.add(
					GravityMath.scale(yawBasis.up, -sp),
					GravityMath.scale(yawBasis.back, cp)
				)

				local camBasis: Basis3 = {
					right = yawBasis.right,
					up = GravityMath.normalize(pitchedUp),
					back = GravityMath.normalize(pitchedBack),
				}

				local upVec3 = RobloxAdapter.toVector3(base.up)
				local focusPos = rootPart.Position + upVec3 * SHOULDER_HEIGHT
				local lookBackVec = RobloxAdapter.toVector3(camBasis.back)
				local desiredPos = focusPos + lookBackVec * zoomDistance

				local rayParams = RaycastParams.new()
				rayParams.FilterType = Enum.RaycastFilterType.Exclude
				rayParams.FilterDescendantsInstances = { character }
				rayParams.IgnoreWater = true

				local rayResult = Workspace:Raycast(focusPos, desiredPos - focusPos, rayParams)
				local finalPos = desiredPos
				if rayResult then
					local safeDist = math.max(1.8, (rayResult.Position - focusPos).Magnitude - 0.65)
					finalPos = focusPos + lookBackVec * safeDist
				end

				camera.FieldOfView = if comfortMode == "SmoothFlow"
					then 70.0 + 2.5 * controller:getTransitionPulse()
					else 70.0
				camera.CFrame =
					RobloxAdapter.toCFrame(RobloxAdapter.fromVector3(finalPos), camBasis)
			end
		)
	end

	function controller.stop(_self: EscherCameraController)
		pcall(function()
			RunService:UnbindFromRenderStep("EscherCameraStep")
		end)
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
	end

	return controller :: EscherCameraController
end

return EscherCamera
