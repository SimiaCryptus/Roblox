--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Vec3 = require(ReplicatedStorage.Shared.Vec3)
type Vec3 = Vec3.Vec3

export type CameraBasis = {
	lookVector: Vec3,
	rightVector: Vec3,
	upVector: Vec3,
}

local GravityCamera = {}

local gravityAlignedMode = true
local yaw = math.pi -- Face +Z down the course initially
local pitch = -0.26
local zoomDist = 21.0

local cameraUp: Vec3 = Vec3.UP
local referenceForward: Vec3 = Vec3.new(0, 0, 1)
local isRightMouseDragging = false
local activeTouch: InputObject? = nil

local MIN_PITCH = -1.32
local MAX_PITCH = 1.25
local MIN_ZOOM = 9.0
local MAX_ZOOM = 44.0

local function toV3(v: Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

local function fromV3(v: Vector3): Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

function GravityCamera.isGravityAligned(): boolean
	return gravityAlignedMode
end

function GravityCamera.toggleMode(): boolean
	gravityAlignedMode = not gravityAlignedMode
	return gravityAlignedMode
end

function GravityCamera.resetOrientationForSpawn(spawnUp: Vec3, spawnForward: Vec3)
	cameraUp = Vec3.unitOr(spawnUp, Vec3.UP)
	local proj = Vec3.projectOnPlane(spawnForward, cameraUp)
	referenceForward = Vec3.unitOr(proj, Vec3.new(0, 0, 1))
	yaw = 0
	pitch = -0.26
end

function GravityCamera.init()
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			isRightMouseDragging = true
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		elseif input.UserInputType == Enum.UserInputType.Touch and activeTouch == nil then
			-- Allow touch orbit drag on upper/right screen regions
			if input.Position.X > 220 then
				activeTouch = input
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			isRightMouseDragging = false
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		elseif input == activeTouch then
			activeTouch = nil
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			local mouseLocked = isRightMouseDragging
				or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
			if mouseLocked then
				yaw -= input.Delta.X * 0.0055
				pitch = math.clamp(pitch - input.Delta.Y * 0.0048, MIN_PITCH, MAX_PITCH)
			end
		elseif input == activeTouch and input.UserInputType == Enum.UserInputType.Touch then
			yaw -= input.Delta.X * 0.007
			pitch = math.clamp(pitch - input.Delta.Y * 0.006, MIN_PITCH, MAX_PITCH)
		elseif not gameProcessed and input.UserInputType == Enum.UserInputType.MouseWheel then
			zoomDist = math.clamp(zoomDist - input.Position.Z * 2.4, MIN_ZOOM, MAX_ZOOM)
		end
	end)
end

function GravityCamera.step(
	dt: number,
	focusPart: BasePart?,
	targetUp: Vec3,
	excludeInstances: { Instance }
): CameraBasis
	local camera = Workspace.CurrentCamera
	if not camera or not focusPart then
		return {
			lookVector = Vec3.new(0, 0, 1),
			rightVector = Vec3.new(-1, 0, 0),
			upVector = cameraUp,
		}
	end

	-- Poll gamepad right thumbstick for camera rotation
	for _, state in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if state.KeyCode == Enum.KeyCode.Thumbstick2 then
			if math.abs(state.Position.X) > 0.14 then
				yaw -= state.Position.X * 2.6 * dt
			end
			if math.abs(state.Position.Y) > 0.14 then
				pitch = math.clamp(pitch + state.Position.Y * 2.0 * dt, MIN_PITCH, MAX_PITCH)
			end
		end
	end

	local desiredUp = if gravityAlignedMode then Vec3.unitOr(targetUp, Vec3.UP) else Vec3.UP
	local prevUp = cameraUp
	cameraUp = Vec3.slerpDirection(prevUp, desiredUp, 4.2 * dt)

	-- Parallel-transport referenceForward onto the updated cameraUp plane so yaw never jumps during 180° flips!
	local rotCos = math.clamp(Vec3.dot(prevUp, cameraUp), -1, 1)
	local rotAngle = math.acos(rotCos)
	if rotAngle > 1e-5 then
		local rotAxis = Vec3.cross(prevUp, cameraUp)
		if Vec3.magnitudeSq(rotAxis) > 1e-8 then
			referenceForward = Vec3.rotateAroundAxis(referenceForward, Vec3.unit(rotAxis), rotAngle)
		end
	end
	referenceForward = Vec3.unitOr(
		Vec3.projectOnPlane(referenceForward, cameraUp),
		Vec3.anyPerpendicularUnit(cameraUp)
	)

	-- Apply yaw around cameraUp, then pitch around rightVector
	local yawForward = Vec3.unit(Vec3.rotateAroundAxis(referenceForward, cameraUp, yaw))
	local rightVec = Vec3.unit(Vec3.cross(yawForward, cameraUp))
	local pitchedLook = Vec3.unit(Vec3.rotateAroundAxis(yawForward, rightVec, pitch))
	local orthoUp = Vec3.unit(Vec3.cross(rightVec, pitchedLook))

	local rootPos = fromV3(focusPart.Position)
	local focusPos = Vec3.add(rootPos, Vec3.scale(cameraUp, 2.0))
	local desiredCamPos = Vec3.sub(focusPos, Vec3.scale(pitchedLook, zoomDist))

	-- Occlusion check so walls/ceilings never block character sightline
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = excludeInstances
	rayParams.IgnoreWater = true

	local castVec = Vec3.sub(desiredCamPos, focusPos)
	local castMag = Vec3.magnitude(castVec)
	local finalCamPos = desiredCamPos
	if castMag > 0.1 then
		local hit = Workspace:Raycast(toV3(focusPos), toV3(castVec), rayParams)
		if hit then
			local safeDist = math.max(2.5, hit.Distance - 0.8)
			finalCamPos = Vec3.sub(focusPos, Vec3.scale(pitchedLook, safeDist))
		end
	end

	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.fromMatrix(toV3(finalCamPos), toV3(rightVec), toV3(orthoUp))
	camera.Focus = CFrame.new(toV3(focusPos))

	return {
		lookVector = yawForward,
		rightVector = rightVec,
		upVector = cameraUp,
	}
end

return GravityCamera
