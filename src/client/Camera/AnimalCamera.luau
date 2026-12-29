--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local RatNPCAI = require(ReplicatedStorage.Shared.Simulation.RatNPCAI)

local AnimalCamera = {}

local MIN_ZOOM = 0 -- 0 = 1st person
local FIRST_PERSON_THRESHOLD = 1.4
local MAX_ZOOM = 38

local yaw = 0
local pitch = math.rad(-14)
local zoomDistance = 14
local smoothedDist = 14
local isFirstPerson = false
local hawkVisionAllowed = false
local hawkVisionToggled = false
local hawkVisionFov = RatNPCAI.HAWK_VISION_DEFAULT_FOV
local lastRigHidden = false
local rightMouseHeld = false
local uiMenuOpen = false
local prevMousePos: Vector2? = nil
local gamepadStick = Vector2.zero
local lastRig: Model? = nil

local function setRigLocalTransparency(rig: Model?, transparency: number)
	if not rig then
		return
	end
	for _, desc in rig:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.LocalTransparencyModifier = transparency
		end
	end
end

local function isHawkVisionActiveNow(): boolean
	return hawkVisionAllowed and (hawkVisionToggled or UserInputService:IsKeyDown(Enum.KeyCode.X))
end

local function applyLookDelta(dx: number, dy: number, sensitivityScale: number)
	local zoomScale = if isHawkVisionActiveNow()
		then RatNPCAI.computeHawkVisionParams(hawkVisionFov).lookSensitivityScale
		else 1.0
	local effScale = sensitivityScale * zoomScale
	yaw -= dx * 0.0055 * effScale
	pitch = math.clamp(pitch - dy * 0.005 * effScale, math.rad(-78), math.rad(78))
end

function AnimalCamera.init()
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
	end

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.UserInputType == Enum.UserInputType.MouseButton2 and not gameProcessed then
			rightMouseHeld = true
			prevMousePos = UserInputService:GetMouseLocation()
			if not uiMenuOpen then
				UserInputService.MouseBehavior = if isFirstPerson or isHawkVisionActiveNow()
					then Enum.MouseBehavior.LockCenter
					else Enum.MouseBehavior.LockCurrentPosition
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			rightMouseHeld = false
			prevMousePos = nil
			if (not isFirstPerson and not isHawkVisionActiveNow()) or uiMenuOpen then
				UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			end
		elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
			gamepadStick = Vector2.zero
		end
	end)

	UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			local curPos = Vector2.new(input.Position.X, input.Position.Y)
			local rmbPressed = rightMouseHeld
				or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
			local locked = UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
				or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition

			if
				not uiMenuOpen
				and (isFirstPerson or isHawkVisionActiveNow() or rmbPressed or locked)
			then
				local dx = input.Delta.X
				local dy = input.Delta.Y
				-- Fallback to screen-position delta on the initial drag frame before MouseBehavior locks
				if dx == 0 and dy == 0 and prevMousePos ~= nil then
					dx = curPos.X - prevMousePos.X
					dy = curPos.Y - prevMousePos.Y
				end
				applyLookDelta(dx, dy, 1.0)
			end
			prevMousePos = curPos
		elseif input.UserInputType == Enum.UserInputType.Touch and not gameProcessed then
			applyLookDelta(input.Delta.X, input.Delta.Y, 1.25)
		elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
			local pos = Vector2.new(input.Position.X, input.Position.Y)
			gamepadStick = if pos.Magnitude > 0.14 then pos else Vector2.zero
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed then
			if isHawkVisionActiveNow() then
				hawkVisionFov = math.clamp(
					hawkVisionFov - input.Position.Z * 2.5,
					RatNPCAI.HAWK_VISION_MIN_FOV,
					RatNPCAI.HAWK_VISION_MAX_FOV
				)
			else
				local step = if zoomDistance < 6 then 1.5 else 3.0
				zoomDistance =
					math.clamp(zoomDistance - input.Position.Z * step, MIN_ZOOM, MAX_ZOOM)
			end
		end
	end)
end

function AnimalCamera.getPitch(): number
	return pitch
end

function AnimalCamera.getYaw(): number
	return yaw
end

function AnimalCamera.isFirstPerson(): boolean
	return isFirstPerson
end

function AnimalCamera.setHawkVisionAllowed(allowed: boolean)
	hawkVisionAllowed = allowed
	if not allowed then
		hawkVisionToggled = false
	end
end

function AnimalCamera.toggleHawkVision(): boolean
	if not hawkVisionAllowed then
		hawkVisionToggled = false
		return false
	end
	hawkVisionToggled = not hawkVisionToggled
	return hawkVisionToggled
end

function AnimalCamera.isHawkVisionActive(): boolean
	return isHawkVisionActiveNow()
end

function AnimalCamera.getHawkMagnification(): number
	if not isHawkVisionActiveNow() then
		return 1.0
	end
	return RatNPCAI.computeHawkVisionParams(hawkVisionFov).magnification
end

function AnimalCamera.step(
	dt: number,
	targetPart: BasePart?,
	targetCFrame: CFrame,
	isFlyer: boolean,
	speed: number,
	isRat: boolean,
	menuOpen: boolean?
)
	local cam = Workspace.CurrentCamera
	if not cam or not targetPart then
		return
	end
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end

	uiMenuOpen = menuOpen == true
	local safeDt = math.clamp(dt, 1 / 240, 0.1)

	-- Arrow-key & Gamepad right-stick rotation + I/O zoom fallbacks
	if UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		yaw += 2.2 * safeDt
	elseif UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		yaw -= 2.2 * safeDt
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		pitch = math.clamp(pitch + 1.6 * safeDt, math.rad(-78), math.rad(78))
	elseif UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		pitch = math.clamp(pitch - 1.6 * safeDt, math.rad(-78), math.rad(78))
	end
	if gamepadStick.Magnitude > 0 then
		yaw -= gamepadStick.X * 2.6 * safeDt
		pitch = math.clamp(pitch + gamepadStick.Y * 2.0 * safeDt, math.rad(-78), math.rad(78))
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.I) then
		if isHawkVisionActiveNow() then
			hawkVisionFov = math.clamp(
				hawkVisionFov - 16 * safeDt,
				RatNPCAI.HAWK_VISION_MIN_FOV,
				RatNPCAI.HAWK_VISION_MAX_FOV
			)
		else
			zoomDistance = math.clamp(zoomDistance - 24 * safeDt, MIN_ZOOM, MAX_ZOOM)
		end
	elseif UserInputService:IsKeyDown(Enum.KeyCode.O) then
		if isHawkVisionActiveNow() then
			hawkVisionFov = math.clamp(
				hawkVisionFov + 16 * safeDt,
				RatNPCAI.HAWK_VISION_MIN_FOV,
				RatNPCAI.HAWK_VISION_MAX_FOV
			)
		else
			zoomDistance = math.clamp(zoomDistance + 24 * safeDt, MIN_ZOOM, MAX_ZOOM)
		end
	end

	local nowFirstPerson = zoomDistance <= FIRST_PERSON_THRESHOLD
	local hawkZoom = isHawkVisionActiveNow()
	local hideOwnRig = nowFirstPerson or hawkZoom

	-- Re-assert MouseBehavior every frame (Roblox resets MouseBehavior unless re-applied on RenderStep!)
	local rmbDown = rightMouseHeld
		or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	if not rmbDown then
		rightMouseHeld = false
	end
	if not uiMenuOpen and (nowFirstPerson or hawkZoom) then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	elseif not uiMenuOpen and rmbDown then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
	local rig = targetPart.Parent
	local rigModel: Model? = if rig and rig:IsA("Model") then rig else nil
	local rigChanged = (lastRig ~= rigModel)
	if rigChanged then
		setRigLocalTransparency(lastRig, 0)
		lastRig = rigModel
	end

	isFirstPerson = nowFirstPerson
	if hideOwnRig ~= lastRigHidden or rigChanged then
		lastRigHidden = hideOwnRig
		setRigLocalTransparency(rigModel, if hideOwnRig then 1 else 0)
	end

	local rot = CFrame.fromOrientation(pitch, yaw, 0)
	local targetPos = targetCFrame.Position

	if hawkZoom then
		local eyeOffset = Vector3.new(0, targetPart.Size.Y * 0.55, -targetPart.Size.Z * 0.42)
		local eyePos = targetCFrame:PointToWorldSpace(eyeOffset)
		local lookAtPos = eyePos + rot.LookVector * 80
		cam.CFrame = CFrame.lookAt(eyePos, lookAtPos)
		cam.Focus = CFrame.new(lookAtPos)
		local vision = RatNPCAI.computeHawkVisionParams(hawkVisionFov)
		cam.FieldOfView += (vision.fov - cam.FieldOfView) * (1 - math.exp(-14.0 * safeDt))
		return
	elseif isFirstPerson then
		local eyeOffset = Vector3.new(0, targetPart.Size.Y * 0.42, -targetPart.Size.Z * 0.32)
		local eyePos = targetCFrame:PointToWorldSpace(eyeOffset)
		local lookAtPos = eyePos + rot.LookVector * 20
		cam.CFrame = CFrame.lookAt(eyePos, lookAtPos)
		-- Keep Camera.Focus updated so Roblox rebases floating-point precision, lighting & shadows far from origin!
		cam.Focus = CFrame.new(lookAtPos)
	else
		local baseScale = if isRat then 0.65 else 1.0
		local speedPullback = if isFlyer then math.clamp(speed * 0.06, 0, 6) else 0
		local desiredDist = math.clamp(zoomDistance * baseScale + speedPullback, 2.0, MAX_ZOOM + 6)
		local heightOffset = if isRat then 1.8 else 3.8

		local pivotPos = targetPos + Vector3.new(0, heightOffset, 0)
		local lookTarget = targetPos + Vector3.new(0, heightOffset * 0.45, 0)
		local backRay = -rot.LookVector * desiredDist

		-- Prevent camera from clipping under the ground or inside buildings
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		if rigModel then
			rayParams.FilterDescendantsInstances = { rigModel }
		end
		if backRay.Magnitude > 0.1 then
			local hit = Workspace:Raycast(pivotPos, backRay, rayParams)
			if hit then
				desiredDist = math.max(1.2, (hit.Position - pivotPos).Magnitude - 0.75)
			end
		end

		-- Co-moving exponential distance smoothing: 100% immune to variable-dt world-space translation jitter!
		local distRate = if desiredDist < smoothedDist then 36.0 else 12.0
		smoothedDist += (desiredDist - smoothedDist) * (1 - math.exp(-distRate * safeDt))

		local camPos = pivotPos - rot.LookVector * smoothedDist
		cam.CFrame = CFrame.lookAt(camPos, lookTarget)
		-- Update Camera.Focus every frame so rendering precision, shadow cascades & voxel lighting travel with the player!
		cam.Focus = CFrame.new(lookTarget)
	end

	local targetFov = if isFlyer then 70 + math.clamp((speed - 25) * 0.25, 0, 22) else 70
	cam.FieldOfView += (targetFov - cam.FieldOfView) * (1 - math.exp(-6.0 * safeDt))
end

return AnimalCamera
