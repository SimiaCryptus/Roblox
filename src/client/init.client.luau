--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CourseData = require(ReplicatedStorage.Shared.CourseData)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)

local GravityCamera = require(script.GravityCamera)
local GravityController = require(script.GravityController)
local GravityVisualizer = require(script.GravityVisualizer)
local HudController = require(script.HudController)

local remotesFolder = ReplicatedStorage:WaitForChild(NetProtocol.REMOTES_FOLDER)
local requestActionRemote =
	remotesFolder:WaitForChild(NetProtocol.EVENT_REQUEST_ACTION) :: RemoteEvent
local stateSyncRemote = remotesFolder:WaitForChild(NetProtocol.EVENT_STATE_SYNC) :: RemoteEvent

local inputContext = ReplicatedStorage:WaitForChild(NetProtocol.INPUT_CONTEXT_NAME) :: InputContext
local moveAction = inputContext:FindFirstChild(NetProtocol.ACTION_MOVE) :: InputAction?
local jumpAction = inputContext:WaitForChild(NetProtocol.ACTION_JUMP) :: InputAction
local respawnAction = inputContext:WaitForChild(NetProtocol.ACTION_RESPAWN) :: InputAction
local cameraAction = inputContext:WaitForChild(NetProtocol.ACTION_CAMERA_MODE) :: InputAction
local prevStageAction = inputContext:WaitForChild(NetProtocol.ACTION_PREV_STAGE) :: InputAction
local nextStageAction = inputContext:WaitForChild(NetProtocol.ACTION_NEXT_STAGE) :: InputAction

GravityCamera.init()
GravityVisualizer.init()
local hudButtons = HudController.init()
GravityController.init(requestActionRemote, moveAction)

-- Action handlers wired cleanly to InputAction.Pressed (plus UIButton Activated backup if IAS is disabled in Studio)
local lastTriggerClock: { [string]: number } = {}
local function debounced(key: string, cooldownSec: number): boolean
	local now = os.clock()
	local prev = lastTriggerClock[key] or 0
	if now - prev < cooldownSec then
		return false
	end
	lastTriggerClock[key] = now
	return true
end

local function onJump()
	GravityController.queueJump()
end

local function onRespawn()
	if debounced("respawn", 0.25) then
		requestActionRemote:FireServer("respawn")
	end
end

local function onToggleCamera()
	if debounced("camera", 0.2) then
		local aligned = GravityCamera.toggleMode()
		local label = if aligned
			then "CAMERA: 3D GRAVITY-ALIGNED HORIZON"
			else "CAMERA: WORLD HORIZON LOCKED"
		HudController.showToast(label, Color3.fromRGB(130, 220, 255), 1.8)
	end
end

local function onWarpOffset(delta: number)
	if debounced("warp", 0.22) then
		local nextStage =
			math.clamp(HudController.getCurrentStage() + delta, 1, HudController.getTotalStages())
		requestActionRemote:FireServer("warp_stage", nextStage)
	end
end

jumpAction.Pressed:Connect(onJump)
respawnAction.Pressed:Connect(onRespawn)
cameraAction.Pressed:Connect(onToggleCamera)
prevStageAction.Pressed:Connect(function()
	onWarpOffset(-1)
end)
nextStageAction.Pressed:Connect(function()
	onWarpOffset(1)
end)

-- Backup GUI button click connections so HUD buttons respond even if Workspace.PlayerScriptsUseInputActionSystem is default
hudButtons.jumpButton.Activated:Connect(onJump)
hudButtons.respawnButton.Activated:Connect(onRespawn)
hudButtons.cameraButton.Activated:Connect(onToggleCamera)
hudButtons.prevStageButton.Activated:Connect(function()
	onWarpOffset(-1)
end)
hudButtons.nextStageButton.Activated:Connect(function()
	onWarpOffset(1)
end)

stateSyncRemote.OnClientEvent:Connect(function(payload: HudController.ServerStatePayload)
	HudController.applyServerState(payload)
	if payload.forceTeleport then
		GravityController.resetLocalPhysicsForStage(payload.currentStage)
	elseif payload.eventKind == "checkpoint" or payload.eventKind == "victory" then
		local cp =
			CourseData.CHECKPOINTS[math.clamp(payload.currentStage, 1, #CourseData.CHECKPOINTS)]
		GravityVisualizer.playCheckpointEffect(cp.position, payload.eventKind == "victory")
	end
end)

-- Request initial state sync once client listeners are ready
local localPlayer = Players.LocalPlayer
if localPlayer then
	requestActionRemote:FireServer("request_sync")
end
