--!strict

local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local AnimalCamera = {}

local MIN_ZOOM = 0 -- 0 = 1st person
local FIRST_PERSON_THRESHOLD = 1.4
local MAX_ZOOM = 38

local yaw = 0
local pitch = math.rad(-14)
local zoomDistance = 14
local currentPos = Vector3.new(0, 14, 52)
local isFirstPerson = false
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

function AnimalCamera.init()
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
	end

	UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if
				isFirstPerson
				or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
				or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
			then
				yaw -= input.Delta.X * 0.0055
				pitch = math.clamp(pitch - input.Delta.Y * 0.005, math.rad(-75), math.rad(75))
			end
		elseif input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed then
			local step = if zoomDistance < 6 then 1.5 else 3.0
			zoomDistance = math.clamp(zoomDistance - input.Position.Z * step, MIN_ZOOM, MAX_ZOOM)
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

function AnimalCamera.step(
	dt: number,
	targetPart: BasePart?,
	isFlyer: boolean,
	speed: number,
	isRat: boolean
)
	local cam = Workspace.CurrentCamera
	if not cam or not targetPart then
		return
	end

	-- Arrow-key rotation & I/O zoom fallbacks (standard Roblox zoom keys)
	if UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		yaw += 2.0 * dt
	elseif UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		yaw -= 2.0 * dt
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.I) then
		zoomDistance = math.clamp(zoomDistance - 24 * dt, MIN_ZOOM, MAX_ZOOM)
	elseif UserInputService:IsKeyDown(Enum.KeyCode.O) then
		zoomDistance = math.clamp(zoomDistance + 24 * dt, MIN_ZOOM, MAX_ZOOM)
	end

	local rig = targetPart.Parent
	local rigModel: Model? = if rig and rig:IsA("Model") then rig else nil
	if lastRig ~= rigModel then
		setRigLocalTransparency(lastRig, 0)
		lastRig = rigModel
	end

	local nowFirstPerson = zoomDistance <= FIRST_PERSON_THRESHOLD
	if nowFirstPerson ~= isFirstPerson then
		isFirstPerson = nowFirstPerson
		setRigLocalTransparency(rigModel, if isFirstPerson then 1 else 0)
	elseif isFirstPerson then
		setRigLocalTransparency(rigModel, 1)
	end

	local rot = CFrame.fromOrientation(pitch, yaw, 0)

	if isFirstPerson then
		local eyeOffset = Vector3.new(0, targetPart.Size.Y * 0.42, -targetPart.Size.Z * 0.32)
		local eyePos = targetPart.CFrame:PointToWorldSpace(eyeOffset)
		currentPos = eyePos
		cam.CFrame = CFrame.lookAt(eyePos, eyePos + rot.LookVector * 20)
	else
		local baseScale = if isRat then 0.65 else 1.0
		local speedPullback = if isFlyer then math.clamp(speed * 0.06, 0, 6) else 0
		local dist = math.clamp(zoomDistance * baseScale + speedPullback, 2.0, MAX_ZOOM + 6)
		local heightOffset = if isRat then 1.8 else 3.8

		local pivotPos = targetPart.Position + Vector3.new(0, heightOffset, 0)
		local desiredPos = pivotPos - rot.LookVector * dist

		-- Prevent camera from clipping under the ground or inside buildings
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		if rigModel then
			rayParams.FilterDescendantsInstances = { rigModel }
		end
		local toCam = desiredPos - pivotPos
		if toCam.Magnitude > 0.1 then
			local hit = Workspace:Raycast(pivotPos, toCam, rayParams)
			if hit then
				desiredPos = hit.Position - toCam.Unit * 0.75
			end
		end

		currentPos = currentPos:Lerp(desiredPos, math.min(1, dt * 12))
		cam.CFrame =
			CFrame.lookAt(currentPos, targetPart.Position + Vector3.new(0, heightOffset * 0.45, 0))
	end

	local targetFov = if isFlyer then 70 + math.clamp((speed - 25) * 0.25, 0, 22) else 70
	cam.FieldOfView += (targetFov - cam.FieldOfView) * math.min(1, dt * 6)
end

return AnimalCamera
