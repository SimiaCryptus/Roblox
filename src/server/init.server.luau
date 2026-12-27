--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CourseData = require(ReplicatedStorage.Shared.CourseData)
local RunState = require(ReplicatedStorage.Shared.RunState)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)
local WorldBuilder = require(script.WorldBuilder)

type PlayerRunState = RunState.PlayerRunState
type CheckpointSpec = CourseData.CheckpointSpec

Players.RespawnTime = 1.0

local validation = CourseData.validate()
if not validation.ok then
	error("CourseData validation failed:\n" .. table.concat(validation.errors, "\n"))
end

local TOTAL_STAGES = #CourseData.CHECKPOINTS
local world = WorldBuilder.build()

local playerStates: { [Player]: PlayerRunState } = {}
local lastActionTick: { [Player]: number } = {}

local function formatTime(sec: number?): string
	if sec == nil then
		return "--"
	end
	return string.format("%.1fs", sec)
end

local function updateLeaderstats(player: Player, state: PlayerRunState)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		return
	end
	local stageVal = stats:FindFirstChild("Stage")
	if stageVal and stageVal:IsA("IntValue") then
		stageVal.Value = state.currentStage
	end
	local deathsVal = stats:FindFirstChild("Deaths")
	if deathsVal and deathsVal:IsA("IntValue") then
		deathsVal.Value = state.deaths
	end
	local bestVal = stats:FindFirstChild("BestTime")
	if bestVal and bestVal:IsA("StringValue") then
		bestVal.Value = formatTime(state.bestTimeSec)
	end
end

local function syncStateToClient(
	player: Player,
	state: PlayerRunState,
	eventKind: string,
	forceTeleport: boolean
)
	updateLeaderstats(player, state)
	world.stateSyncEvent:FireClient(player, {
		currentStage = state.currentStage,
		highestStageReached = state.highestStageReached,
		totalStages = state.totalStages,
		deaths = state.deaths,
		runStartTimeSec = state.runStartTimeSec,
		completedTimeSec = state.completedTimeSec,
		bestTimeSec = state.bestTimeSec,
		usedPracticeSkip = state.usedPracticeSkip,
		eventKind = eventKind,
		forceTeleport = forceTeleport,
	})
end

local function getCheckpointSpec(stageIndex: number): CheckpointSpec
	local clamped = math.clamp(stageIndex, 1, TOTAL_STAGES)
	return CourseData.CHECKPOINTS[clamped]
end

local function teleportCharacterToStage(character: Model, stageIndex: number)
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not (rootPart and rootPart:IsA("BasePart")) then
		return
	end
	local cp = getCheckpointSpec(stageIndex)
	local up = Vec3.unitOr(cp.spawnUp, Vec3.UP)
	local fwd = Vec3.unitOr(Vec3.projectOnPlane(cp.spawnForward, up), Vec3.new(0, 0, 1))
	local right = Vec3.unit(Vec3.cross(fwd, up))
	local spawnOffset = Vec3.scale(up, cp.size.y * 0.5 + 4.5)
	local spawnPos = Vec3.add(cp.position, spawnOffset)

	rootPart.AssemblyLinearVelocity = Vector3.zero
	rootPart.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(
		CFrame.fromMatrix(
			Vector3.new(spawnPos.x, spawnPos.y, spawnPos.z),
			Vector3.new(right.x, right.y, right.z),
			Vector3.new(up.x, up.y, up.z)
		)
	)
end

local function setupPlayer(player: Player)
	local now = Workspace:GetServerTimeNow()
	local state = RunState.new(TOTAL_STAGES, now)
	playerStates[player] = state

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"

	local stageVal = Instance.new("IntValue")
	stageVal.Name = "Stage"
	stageVal.Value = 1
	stageVal.Parent = leaderstats

	local deathsVal = Instance.new("IntValue")
	deathsVal.Name = "Deaths"
	deathsVal.Value = 0
	deathsVal.Parent = leaderstats

	local bestVal = Instance.new("StringValue")
	bestVal.Name = "BestTime"
	bestVal.Value = "--"
	bestVal.Parent = leaderstats

	leaderstats.Parent = player

	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid", 5)
		local rootPart = character:WaitForChild("HumanoidRootPart", 5)
		if
			not (humanoid and humanoid:IsA("Humanoid") and rootPart and rootPart:IsA("BasePart"))
		then
			return
		end

		local currentState = playerStates[player]
		if not currentState then
			return
		end

		task.defer(function()
			if character.Parent then
				teleportCharacterToStage(character, currentState.currentStage)
				syncStateToClient(player, currentState, "spawn", true)
			end
		end)

		humanoid.Died:Connect(function()
			local st = playerStates[player]
			if st then
				RunState.recordRespawn(st, true)
				syncStateToClient(player, st, "died", false)
			end
		end)
	end)

	if player.Character then
		teleportCharacterToStage(player.Character, state.currentStage)
	end
	syncStateToClient(player, state, "init", false)
end

Players.PlayerAdded:Connect(setupPlayer)
for _, existingPlayer in Players:GetPlayers() do
	setupPlayer(existingPlayer)
end

Players.PlayerRemoving:Connect(function(player)
	playerStates[player] = nil
	lastActionTick[player] = nil
end)

world.requestActionEvent.OnServerEvent:Connect(
	function(player: Player, action: unknown, payload: unknown)
		if type(action) ~= "string" then
			return
		end
		local state = playerStates[player]
		if not state then
			return
		end

		local now = Workspace:GetServerTimeNow()
		local prevTick = lastActionTick[player] or 0
		if now - prevTick < 0.12 then
			return
		end
		lastActionTick[player] = now

		if action == "respawn" or action == "hazard" then
			RunState.recordRespawn(state, action == "hazard")
			if player.Character then
				teleportCharacterToStage(player.Character, state.currentStage)
			end
			syncStateToClient(player, state, "respawn", true)
		elseif action == "warp_stage" and type(payload) == "number" then
			local targetStage = math.floor(payload)
			RunState.practiceWarpToStage(state, targetStage, now)
			if player.Character then
				teleportCharacterToStage(player.Character, state.currentStage)
			end
			syncStateToClient(player, state, "warp", true)
		elseif action == "request_sync" then
			syncStateToClient(player, state, "sync", false)
		end
	end
)

-- Authoritative Moving Platform Kinematics & Checkpoint Proximity Detection
RunService.Heartbeat:Connect(function()
	local now = Workspace:GetServerTimeNow()
	WorldBuilder.updateDynamicKinematics(world, now)

	for player, state in playerStates do
		local character = player.Character
		if not character then
			continue
		end
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not (rootPart and rootPart:IsA("BasePart") and humanoid and humanoid.Health > 0) then
			continue
		end

		local pos = rootPart.Position

		-- Check unlocked + next sequential checkpoint pad bounds
		local maxCheckStage = math.min(TOTAL_STAGES, state.highestStageReached + 1)
		for stageIdx = state.currentStage + 1, maxCheckStage do
			local cp = CourseData.CHECKPOINTS[stageIdx]
			local dx = math.abs(pos.X - cp.position.x)
			local dy = math.abs(pos.Y - cp.position.y)
			local dz = math.abs(pos.Z - cp.position.z)
			if
				dx <= (cp.size.x * 0.5 + 3.5)
				and dy <= (cp.size.y * 0.5 + 8.5)
				and dz <= (cp.size.z * 0.5 + 3.5)
			then
				local advanced, finished = RunState.reachCheckpoint(state, stageIdx, now)
				if advanced then
					local ev = if finished then "victory" else "checkpoint"
					syncStateToClient(player, state, ev, false)
				end
				break
			end
		end
	end
end)
