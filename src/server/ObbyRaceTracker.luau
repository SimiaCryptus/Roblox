--!strict

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local HandicapCalc = require(ReplicatedStorage.Shared.obby.HandicapCalc)
local ArenaService = require("./ArenaService")

type Color = Types.Color
type DifficultyTier = Types.DifficultyTier
type CourseBlueprint = Types.CourseBlueprint
type EffectiveObbyLoadout = Types.EffectiveObbyLoadout
type RaceUpdatePayload = { [string]: any }
type LaneInstance = ArenaService.LaneInstance

export type RaceRequest = {
	course: CourseBlueprint,
	attackerColor: Color,
	defenderColor: Color,
	attackerPlayer: Player?,
	defenderPlayer: Player?,
	attackerLoadout: EffectiveObbyLoadout,
	defenderLoadout: EffectiveObbyLoadout,
	attackerHandicapTier: number,
	defenderHandicapTier: number,
	isSoloBot: boolean,
	botSkill: DifficultyTier,
	onRaceEvent: (payload: RaceUpdatePayload) -> (),
	onFinished: (winnerColor: Color) -> (),
}

type HumanRacerState = {
	player: Player,
	color: Color,
	lane: LaneInstance,
	loadout: EffectiveObbyLoadout,
	checkpointIndex: number,
	remainingVoidSaves: number,
	respawnUntil: number,
	progress: number,
}

local ObbyRaceTracker = {}

local function applyCharacterLoadout(player: Player, loadout: EffectiveObbyLoadout)
	local char = player.Character
	if char == nil then
		return
	end
	char:SetAttribute("ObbyHazardTripped", false)
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		humanoid.UseJumpPower = false
		humanoid.WalkSpeed = loadout.walkSpeed
		humanoid.JumpHeight = loadout.jumpHeight
	end
	local phys = PhysicalProperties.new(0.7, loadout.friction, 0.0, 1.0, 1.0)
	for _, desc in char:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CustomPhysicalProperties = phys
		end
	end
end

local function restoreDefaultCharacterStats(player: Player, podiumZ: number)
	local char = player.Character
	if char == nil then
		return
	end
	char:SetAttribute("ObbyHazardTripped", false)
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		humanoid.UseJumpPower = false
		humanoid.WalkSpeed = 16
		humanoid.JumpHeight = 7.2
	end
	local defaultPhys = PhysicalProperties.new(0.7, 0.3, 0.5, 1.0, 1.0)
	for _, desc in char:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CustomPhysicalProperties = defaultPhys
			desc.AssemblyLinearVelocity = Vector3.zero
		end
	end
	char:PivotTo(CFrame.lookAt(Vector3.new(0, 8.5, podiumZ), Vector3.new(0, 5, 0)))
end

local function openGate(gatePart: BasePart)
	if gatePart.Parent ~= nil then
		gatePart.CanCollide = false
		gatePart.Transparency = 0.88
		gatePart.Color = Color3.fromRGB(92, 245, 148)
	end
end

function ObbyRaceTracker.startDuel(req: RaceRequest): () -> ()
	local isBotAttacker = (req.attackerPlayer == nil)
	local isBotDefender = (req.defenderPlayer == nil)

	local arena = ArenaService.spawnDualLaneArena(
		req.course,
		req.attackerLoadout,
		req.defenderLoadout,
		isBotAttacker,
		isBotDefender
	)

	local atkDelay, defDelay =
		HandicapCalc.computeGateDelays(req.attackerHandicapTier, req.defenderHandicapTier)

	local racers: { HumanRacerState } = {}
	if req.attackerPlayer ~= nil then
		local p = req.attackerPlayer
		applyCharacterLoadout(p, req.attackerLoadout)
		if p.Character ~= nil then
			p.Character:PivotTo(arena.attackerLane.startCFrame)
		end
		table.insert(racers, {
			player = p,
			color = req.attackerColor,
			lane = arena.attackerLane,
			loadout = req.attackerLoadout,
			checkpointIndex = 1,
			remainingVoidSaves = req.attackerLoadout.voidSaveTokens,
			respawnUntil = 0,
			progress = 0,
		})
	end

	if req.defenderPlayer ~= nil then
		local p = req.defenderPlayer
		applyCharacterLoadout(p, req.defenderLoadout)
		if p.Character ~= nil then
			p.Character:PivotTo(arena.defenderLane.startCFrame)
		end
		table.insert(racers, {
			player = p,
			color = req.defenderColor,
			lane = arena.defenderLane,
			loadout = req.defenderLoadout,
			checkpointIndex = 1,
			remainingVoidSaves = req.defenderLoadout.voidSaveTokens,
			respawnUntil = 0,
			progress = 0,
		})
	end

	-- Compute AI pace-runner completion duration if Solo Bot is racing on one lane
	local botSkillMult = if req.botSkill == "Casual"
		then 1.35
		elseif req.botSkill == "Master" then 0.85
		else 1.08

	local function computeBotDuration(loadout: EffectiveObbyLoadout): number
		local speedRatio = 17.5 / math.max(10.0, loadout.walkSpeed)
		local debuffPenalty = if loadout.debuff ~= nil then 1.8 else 0.0
		local jitter = (math.random() - 0.5) * 2.0
		return math.max(
			9.0,
			req.course.botBaseTimeSeconds * botSkillMult * speedRatio + debuffPenalty + jitter
		)
	end

	local botAttackerDuration = computeBotDuration(req.attackerLoadout)
	local botDefenderDuration = computeBotDuration(req.defenderLoadout)

	local cancelled = false
	local finished = false
	local raceConn: RBXScriptConnection? = nil

	local function stopAndCleanup(winnerColor: Color?)
		if finished then
			return
		end
		finished = true
		if raceConn ~= nil then
			raceConn:Disconnect()
			raceConn = nil
		end

		if req.attackerPlayer ~= nil then
			local z = if req.attackerColor == "White" then 34 else -34
			restoreDefaultCharacterStats(req.attackerPlayer, z)
		end
		if req.defenderPlayer ~= nil then
			local z = if req.defenderColor == "White" then 34 else -34
			restoreDefaultCharacterStats(req.defenderPlayer, z)
		end

		arena.cleanup()

		if not cancelled and winnerColor ~= nil then
			req.onRaceEvent({
				kind = "RaceFinished",
				winnerColor = winnerColor,
				courseId = req.course.id,
				courseName = req.course.name,
			})
			req.onFinished(winnerColor)
		end
	end

	task.spawn(function()
		-- 3 - 2 - 1 Countdown
		for count = 3, 1, -1 do
			if cancelled or finished then
				return
			end
			req.onRaceEvent({
				kind = "RaceCountdown",
				courseId = req.course.id,
				courseName = req.course.name,
				countdownNumber = count,
				timeLimitSeconds = req.course.timeLimitSeconds,
				attackerColor = req.attackerColor,
				defenderColor = req.defenderColor,
				attackerLoadout = req.attackerLoadout,
				defenderLoadout = req.defenderLoadout,
				attackerGateDelay = atkDelay,
				defenderGateDelay = defDelay,
			})
			task.wait(0.8)
		end

		if cancelled or finished then
			return
		end

		-- Countdown 0 = GO!
		req.onRaceEvent({
			kind = "RaceCountdown",
			courseId = req.course.id,
			courseName = req.course.name,
			countdownNumber = 0,
			timeLimitSeconds = req.course.timeLimitSeconds,
			attackerColor = req.attackerColor,
			defenderColor = req.defenderColor,
			attackerLoadout = req.attackerLoadout,
			defenderLoadout = req.defenderLoadout,
			attackerGateDelay = atkDelay,
			defenderGateDelay = defDelay,
		})

		local raceStartClock = os.clock()
		local atkGateOpened = false
		local defGateOpened = false
		local lastBroadcast = 0.0
		local attackerProgress = 0.0
		local defenderProgress = 0.0

		raceConn = RunService.Heartbeat:Connect(function()
			if cancelled or finished then
				return
			end
			local now = os.clock()
			local elapsed = now - raceStartClock

			if not atkGateOpened and elapsed >= atkDelay then
				atkGateOpened = true
				openGate(arena.attackerLane.gatePart)
			end
			if not defGateOpened and elapsed >= defDelay then
				defGateOpened = true
				openGate(arena.defenderLane.gatePart)
			end

			-- Update Human Racers
			for _, racer in racers do
				local char = racer.player.Character
				local root = if char ~= nil then char:FindFirstChild("HumanoidRootPart") else nil
				if char == nil or root == nil or not root:IsA("BasePart") then
					continue
				end

				-- Re-assert movement stats periodically against tampering/resets
				local hum = char:FindFirstChildOfClass("Humanoid")
				if hum ~= nil then
					if now < racer.respawnUntil then
						hum.WalkSpeed = 0
					else
						hum.WalkSpeed = racer.loadout.walkSpeed
						hum.JumpHeight = racer.loadout.jumpHeight
					end
				end

				local pos = root.Position
				local totalSpan = math.max(1, racer.lane.startZ - racer.lane.finishZ)
				racer.progress = math.clamp((racer.lane.startZ - pos.Z) / totalSpan, 0, 1)

				-- Advance sequential checkpoint
				local nextCp = racer.checkpointIndex + 1
				if
					nextCp <= #racer.lane.checkpointZThresholds
					and pos.Z <= racer.lane.checkpointZThresholds[nextCp] + 3.5
				then
					racer.checkpointIndex = nextCp
				end

				-- Check hazard or void fall
				local hazardTripped = (char:GetAttribute("ObbyHazardTripped") == true)
				local fellInVoid = (pos.Y < racer.lane.minY - 15)
				if hazardTripped or fellInVoid then
					char:SetAttribute("ObbyHazardTripped", false)
					root.AssemblyLinearVelocity = Vector3.zero
					local cpCf = racer.lane.checkpoints[racer.checkpointIndex]

					if racer.remainingVoidSaves > 0 then
						racer.remainingVoidSaves -= 1
						char:PivotTo(cpCf)
						req.onRaceEvent({
							kind = "VoidSaveUsed",
							savedColor = racer.color,
							remainingSaves = racer.remainingVoidSaves,
						})
					else
						racer.respawnUntil = now + racer.loadout.respawnDelaySeconds
						char:PivotTo(cpCf)
					end
				end

				if racer.color == req.attackerColor then
					attackerProgress = racer.progress
				else
					defenderProgress = racer.progress
				end

				-- Check finish line!
				if pos.Z <= racer.lane.finishZ and pos.Y >= racer.lane.minY - 6 then
					stopAndCleanup(racer.color)
					return
				end
			end

			-- Update Solo AI Bot Runner(s)
			if isBotAttacker and arena.attackerLane.botModel ~= nil then
				local activeBotTime = math.max(0, elapsed - atkDelay)
				attackerProgress = math.clamp(activeBotTime / botAttackerDuration, 0, 1)
				local z = arena.attackerLane.startZ
					- attackerProgress
						* (arena.attackerLane.startZ - arena.attackerLane.finishZ)
				local bobY = arena.attackerLane.startCFrame.Position.Y
					+ math.abs(math.sin(activeBotTime * 7)) * 1.4
				arena.attackerLane.botModel:PivotTo(CFrame.new(arena.attackerLane.laneX, bobY, z))
				if attackerProgress >= 1.0 then
					stopAndCleanup(req.attackerColor)
					return
				end
			end

			if isBotDefender and arena.defenderLane.botModel ~= nil then
				local activeBotTime = math.max(0, elapsed - defDelay)
				defenderProgress = math.clamp(activeBotTime / botDefenderDuration, 0, 1)
				local z = arena.defenderLane.startZ
					- defenderProgress
						* (arena.defenderLane.startZ - arena.defenderLane.finishZ)
				local bobY = arena.defenderLane.startCFrame.Position.Y
					+ math.abs(math.sin(activeBotTime * 7)) * 1.4
				arena.defenderLane.botModel:PivotTo(CFrame.new(arena.defenderLane.laneX, bobY, z))
				if defenderProgress >= 1.0 then
					stopAndCleanup(req.defenderColor)
					return
				end
			end

			-- Timeout check
			local remaining = math.max(0, req.course.timeLimitSeconds - elapsed)
			if remaining <= 0 then
				local timeoutWinner = if defenderProgress > attackerProgress
					then req.defenderColor
					else req.attackerColor
				stopAndCleanup(timeoutWinner)
				return
			end

			-- Broadcast progress HUD update ~6x per second
			if now - lastBroadcast >= 0.16 then
				lastBroadcast = now
				req.onRaceEvent({
					kind = "RaceProgress",
					attackerColor = req.attackerColor,
					defenderColor = req.defenderColor,
					attackerProgress = attackerProgress,
					defenderProgress = defenderProgress,
					remainingSeconds = remaining,
				})
			end
		end)
	end)

	return function()
		cancelled = true
		stopAndCleanup(nil)
	end
end

return ObbyRaceTracker
