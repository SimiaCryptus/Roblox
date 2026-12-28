--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GyroidConfig = require(ReplicatedStorage.Shared.GyroidConfig)
local MomentumRules = require(ReplicatedStorage.Shared.MomentumRules)
local SurfaceController = require(ReplicatedStorage.Shared.SurfaceController)
local TrackGenerator = require(ReplicatedStorage.Shared.TrackGenerator)
local Types = require(ReplicatedStorage.Shared.Types)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)

local AvatarRig = require(script.AvatarRig)
local GyroidRenderer = require(script.GyroidRenderer)
local HudController = require(script.HudController)
local ManifoldCamera = require(script.ManifoldCamera)
local RemoteReplicator = require(script.RemoteReplicator)
local TrackVisuals = require(script.TrackVisuals)

type MutatorId = Types.MutatorId
type Role = Types.Role
type MatchPhase = Types.MatchPhase

local localPlayer = Players.LocalPlayer
local localId = `player_{localPlayer.UserId}`

local remotesFolder = ReplicatedStorage:WaitForChild(GyroidConfig.RemotesFolderName)
local clientMotionRemote =
	remotesFolder:WaitForChild(GyroidConfig.ClientMotionRemoteName) :: UnreliableRemoteEvent
local worldSnapshotRemote =
	remotesFolder:WaitForChild(GyroidConfig.WorldSnapshotRemoteName) :: UnreliableRemoteEvent
local gameEventRemote = remotesFolder:WaitForChild(GyroidConfig.GameEventRemoteName) :: RemoteEvent

-- Local simulation & presentation state
local currentMutatorId: MutatorId = "Standard"
local currentTrackSeed = 20261227
local currentPhase: MatchPhase = "Active"
local currentPhaseTimer = GyroidConfig.RoundDurationSeconds
local elapsedRoundTime = 0
local lastBreathingMeshStep = 0

local fieldParams = GyroidConfig.fieldParamsForMutator(currentMutatorId, 0)
local currentTrack = TrackGenerator.generateTrack(fieldParams, currentTrackSeed)

local localRole: Role = "Runner"
local localScore = 0
local localStreakCount = 0
local localMultiplier = 1.0
local localStreakTimer = 0
local localJackpot = 0
local localImmune = false
local localBoostPadCooldown = 0

local initialSpawn = if #currentTrack.spawns > 0
	then currentTrack.spawns[1]
	else Vec3.new(25, 10, -20)
local localMotion = SurfaceController.createInitialState(initialSpawn, fieldParams, Vec3.zAxis)

local renderer = GyroidRenderer.new(fieldParams)
local trackVisuals = TrackVisuals.new()
trackVisuals:rebuildTrack(currentTrack)

local localRigFolder = Instance.new("Folder")
localRigFolder.Name = "GyroidLocalRunner"
localRigFolder.Parent = Workspace
local localRig = AvatarRig.new(localRigFolder, localPlayer.DisplayName, true)
local cameraController = ManifoldCamera.new(localMotion.frame)
local remoteReplicator = RemoteReplicator.new()
local hud = HudController.new()

local leaderboardCache: { HudController.HudLeaderboardEntry } = {}

-- Input tracking (Keyboard, Mouse, Shift-Lock toggle, and Gamepad)
local jumpQueued = false

hud:bindActions(function()
	gameEventRemote:FireServer("CycleMutator")
end, function()
	jumpQueued = true
end)
local mouseLockToggled = false
local rightMouseHeld = false
local pendingMouseYaw = 0
local pendingMousePitch = 0
local gamepadLook = Vector2.zero
local gamepadMove = Vector2.zero

local function updateMouseBehavior()
	if mouseLockToggled or rightMouseHeld then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		rightMouseHeld = true
		updateMouseBehavior()
		return
	end

	if gameProcessed then
		return
	end

	if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
		jumpQueued = true
	elseif input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		mouseLockToggled = not mouseLockToggled
		updateMouseBehavior()
	elseif input.KeyCode == Enum.KeyCode.M then
		gameEventRemote:FireServer("CycleMutator")
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		rightMouseHeld = false
		updateMouseBehavior()
	end
end)

UserInputService.InputChanged:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		if mouseLockToggled or rightMouseHeld then
			pendingMouseYaw += input.Delta.X * 0.0042
			pendingMousePitch += input.Delta.Y * 0.0032
		end
	elseif input.KeyCode == Enum.KeyCode.Thumbstick1 then
		gamepadMove = Vector2.new(input.Position.X, input.Position.Y)
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		gamepadLook = Vector2.new(input.Position.X, input.Position.Y)
	end
end)

local function readMoveAxes(): (number, number, number)
	local fwd = 0
	local right = 0
	local keyYawRate = 0

	if not UserInputService:GetFocusedTextBox() then
		if
			UserInputService:IsKeyDown(Enum.KeyCode.W)
			or UserInputService:IsKeyDown(Enum.KeyCode.Up)
		then
			fwd += 1
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.S)
			or UserInputService:IsKeyDown(Enum.KeyCode.Down)
		then
			fwd -= 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then
			right += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then
			right -= 1
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.E)
			or UserInputService:IsKeyDown(Enum.KeyCode.Right)
		then
			keyYawRate += 2.2
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.Q)
			or UserInputService:IsKeyDown(Enum.KeyCode.Left)
		then
			keyYawRate -= 2.2
		end
	end

	if gamepadMove.Magnitude > 0.15 then
		fwd = math.clamp(fwd + gamepadMove.Y, -1, 1)
		right = math.clamp(right + gamepadMove.X, -1, 1)
	end
	if math.abs(gamepadLook.X) > 0.15 then
		keyYawRate += gamepadLook.X * 2.6
	end

	return fwd, right, keyYawRate
end

local function applyRoundConfiguration(
	mutatorId: MutatorId,
	trackSeed: number,
	spawnVec: Vector3?,
	assignedRole: Role?,
	roundElapsed: number?
)
	local geometryChanged = (mutatorId ~= currentMutatorId) or (trackSeed ~= currentTrackSeed)
	currentMutatorId = mutatorId
	currentTrackSeed = trackSeed
	elapsedRoundTime = roundElapsed or 0
	lastBreathingMeshStep = elapsedRoundTime
	fieldParams = GyroidConfig.fieldParamsForMutator(currentMutatorId, elapsedRoundTime)

	if geometryChanged then
		currentTrack = TrackGenerator.generateTrack(fieldParams, currentTrackSeed)
		renderer:requestAsyncRebuild(fieldParams)
		trackVisuals:rebuildTrack(currentTrack)
	end

	if assignedRole ~= nil then
		localRole = assignedRole
	end

	if spawnVec ~= nil then
		localMotion = SurfaceController.createInitialState(
			{ x = spawnVec.X, y = spawnVec.Y, z = spawnVec.Z },
			fieldParams,
			Vec3.zAxis
		)
	end

	local mutSpec = GyroidConfig.Mutators[currentMutatorId] or GyroidConfig.Mutators.Standard
	hud:showToast(
		`MANIFOLD: {string.upper(mutSpec.title)}`,
		mutSpec.subtitle,
		Color3.fromRGB(52, 232, 255),
		3.6
	)
end

gameEventRemote.OnClientEvent:Connect(function(payload: any)
	if type(payload) ~= "table" then
		return
	end

	if payload.kind == "RoundStarted" then
		currentPhase = "Active"
		currentPhaseTimer = payload.phaseTimer or GyroidConfig.RoundDurationSeconds
		localScore = 0
		localStreakCount = 0
		localMultiplier = 1.0
		localStreakTimer = 0
		localJackpot = 0
		applyRoundConfiguration(
			payload.mutatorId,
			payload.trackSeed,
			payload.spawnPos,
			payload.role,
			payload.elapsedRoundTime
		)
	elseif payload.kind == "TagOccurred" then
		trackVisuals:playTagSound()
		if payload.victimId == localId then
			localRole = "Chaser"
			localImmune = true
			localStreakCount = 0
			localMultiplier = 1.0
			localJackpot = 0
			localMotion.speedCapBonus = 0
			hud:showToast(
				`TAGGED BY {string.upper(payload.chaserName)}!`,
				`You are [IT]! Lost {payload.stolenJackpot} Jackpot — hunt a Runner!`,
				Color3.fromRGB(255, 62, 98),
				3.4
			)
		elseif payload.chaserId == localId then
			localRole = "Runner"
			localImmune = true
			SurfaceController.applyBoost(
				localMotion,
				localMotion.frame.forward,
				GyroidConfig.EscapeBurstSpeed,
				GyroidConfig.EscapeBurstDuration
			)
			hud:showToast(
				`TAGGED {string.upper(payload.victimName)}!`,
				`Stole +{payload.stolenJackpot} Jackpot & launched Escape Surge!`,
				Color3.fromRGB(255, 212, 64),
				3.4
			)
		else
			hud:showToast(
				`{payload.chaserName} TAGGED {payload.victimName}`,
				`Stole +{payload.stolenJackpot} Streak Jackpot`,
				Color3.fromRGB(165, 232, 255),
				2.2
			)
		end
	elseif payload.kind == "IntermissionStarted" then
		currentPhase = "Intermission"
		local nextSpec = GyroidConfig.Mutators[payload.nextMutatorId]
			or GyroidConfig.Mutators.Standard
		hud:showToast(
			`ROUND WINNER: {string.upper(payload.winnerName)} ({payload.winnerScore} PTS)`,
			`Next Manifold: {nextSpec.title}`,
			Color3.fromRGB(255, 212, 64),
			6.0
		)
	end
end)

worldSnapshotRemote.OnClientEvent:Connect(function(snapshot: any)
	if type(snapshot) ~= "table" then
		return
	end

	currentPhase = snapshot.phase or currentPhase
	currentPhaseTimer = snapshot.phaseTimer or currentPhaseTimer
	elapsedRoundTime = snapshot.elapsedRoundTime or elapsedRoundTime

	if snapshot.mutatorId ~= currentMutatorId or snapshot.trackSeed ~= currentTrackSeed then
		applyRoundConfiguration(snapshot.mutatorId, snapshot.trackSeed, nil, nil, elapsedRoundTime)
	end

	local inactiveMap: { [number]: boolean } = {}
	if type(snapshot.inactiveCoins) == "table" then
		for _, id in snapshot.inactiveCoins do
			inactiveMap[id] = true
		end
	end
	trackVisuals:setCoinsActive(inactiveMap)

	if type(snapshot.participants) == "table" then
		remoteReplicator:applySnapshot(snapshot.participants, localId)

		local rows: { HudController.HudLeaderboardEntry } = {}
		for _, pkt in snapshot.participants do
			table.insert(rows, {
				id = pkt.id,
				name = pkt.name,
				role = pkt.role,
				score = pkt.score,
				mult = pkt.mult,
			})
			if pkt.id == localId then
				local prevStreak = localStreakCount
				localRole = pkt.role
				localScore = pkt.score
				localStreakCount = pkt.streak or localStreakCount
				localMultiplier = pkt.mult
				localJackpot = pkt.jackpot
				localImmune = pkt.immune
				localMotion.speedCapBonus = MomentumRules.speedBonusForStreak(
					math.round(
						(localMultiplier - 1)
							/ math.max(0.01, GyroidConfig.MaxMultiplier - 1)
							* GyroidConfig.MaxStreakCoins
					)
				)
				if localStreakCount > prevStreak then
					trackVisuals:playCoinChime(localStreakCount)
				end
			end
		end

		table.sort(
			rows,
			function(
				a: HudController.HudLeaderboardEntry,
				b: HudController.HudLeaderboardEntry
			): boolean
				if a.score ~= b.score then
					return a.score > b.score
				end
				return a.id < b.id
			end
		)
		leaderboardCache = rows
	end
end)

local replicationSendAccumulator = 0
local replicationSendInterval = 1 / 25

RunService.RenderStepped:Connect(function(dt: number)
	local clampedDt = math.min(dt, 0.1)
	if currentPhase == "Active" then
		elapsedRoundTime += clampedDt
	end
	fieldParams = GyroidConfig.fieldParamsForMutator(currentMutatorId, elapsedRoundTime)

	-- Live Breathing Manifold support: smoothly rebuild canonical chunks & track projection on periodic pulse
	local mutSpec = GyroidConfig.Mutators[currentMutatorId]
	if mutSpec ~= nil and mutSpec.breathingAmplitude ~= 0 then
		if math.abs(elapsedRoundTime - lastBreathingMeshStep) >= 1.1 then
			lastBreathingMeshStep = elapsedRoundTime
			TrackGenerator.reprojectTrack(currentTrack, fieldParams)
			renderer:requestAsyncRebuild(fieldParams)
		end
	end

	local moveFwd, moveRight, keyYawRate = readMoveAxes()
	local yawDelta = pendingMouseYaw + keyYawRate * clampedDt
	local pitchDelta = pendingMousePitch - gamepadLook.Y * 1.6 * clampedDt
	pendingMouseYaw = 0
	pendingMousePitch = 0

	-- Gentle coaster auto-align toward tangent velocity when running fast without manual yaw override
	if math.abs(yawDelta) < 1e-4 and math.abs(moveRight) > 0.1 then
		yawDelta += moveRight * 1.35 * clampedDt
	end

	local fireJump = jumpQueued
	jumpQueued = false

	local roleBonus = if localRole == "Chaser" then GyroidConfig.ChaserSpeedBonus else 0
	SurfaceController.step(localMotion, {
		moveForward = moveFwd,
		moveRight = moveRight,
		jumpPressed = fireJump,
		yawDelta = yawDelta,
		dt = clampedDt,
	}, fieldParams, roleBonus)

	-- Client-side responsive prediction for boost pads & coin chimes
	if localBoostPadCooldown > 0 then
		localBoostPadCooldown = math.max(0, localBoostPadCooldown - clampedDt)
	else
		for _, pad in currentTrack.boostPads do
			local dx = (
				(pad.pos.x - localMotion.pos.x + fieldParams.torusSize * 0.5)
				% fieldParams.torusSize
			) - fieldParams.torusSize * 0.5
			local dy = (
				(pad.pos.y - localMotion.pos.y + fieldParams.torusSize * 0.5)
				% fieldParams.torusSize
			) - fieldParams.torusSize * 0.5
			local dz = (
				(pad.pos.z - localMotion.pos.z + fieldParams.torusSize * 0.5)
				% fieldParams.torusSize
			) - fieldParams.torusSize * 0.5
			if (dx * dx + dy * dy + dz * dz) <= (pad.radius * pad.radius) then
				if Vec3.dot(localMotion.frame.up, pad.up) > 0.25 then
					SurfaceController.applyBoost(
						localMotion,
						pad.forward,
						pad.boostSpeed,
						GyroidConfig.BoostDuration
					)
					localBoostPadCooldown = 0.45
					localStreakTimer = GyroidConfig.StreakTimeoutSeconds
					trackVisuals:playBoostSound()
					break
				end
			end
		end
	end

	-- Predict local coin pickup hide + rising musical chime immediately before server round-trip
	local playerCenter =
		Vec3.addScaled(localMotion.pos, localMotion.frame.up, GyroidConfig.HipHeight)
	local pickupRadSq = GyroidConfig.CoinPickupRadius * GyroidConfig.CoinPickupRadius
	for _, coin in currentTrack.coins do
		if coin.active then
			local coinCenter = Vec3.addScaled(coin.pos, coin.up, GyroidConfig.CoinHoverHeight)
			local dx = (
				(coinCenter.x - playerCenter.x + fieldParams.torusSize * 0.5)
				% fieldParams.torusSize
			) - fieldParams.torusSize * 0.5
			local dy = (
				(coinCenter.y - playerCenter.y + fieldParams.torusSize * 0.5)
				% fieldParams.torusSize
			) - fieldParams.torusSize * 0.5
			local dz = (
				(coinCenter.z - playerCenter.z + fieldParams.torusSize * 0.5)
				% fieldParams.torusSize
			) - fieldParams.torusSize * 0.5
			if (dx * dx + dy * dy + dz * dz) <= pickupRadSq then
				coin.active = false
				trackVisuals:markCoinInactive(coin.id)
				localStreakCount += 1
				localStreakTimer = GyroidConfig.StreakTimeoutSeconds
				localMultiplier = MomentumRules.multiplierForStreak(localStreakCount)
				localMotion.speedCapBonus = MomentumRules.speedBonusForStreak(localStreakCount)
				trackVisuals:playCoinChime(localStreakCount)
			end
		end
	end

	if localStreakCount > 0 then
		local decayRate = if Vec3.mag(localMotion.vel) < GyroidConfig.LowSpeedDecayThreshold
			then 1 + GyroidConfig.LowSpeedExtraDecayRate
			else 1
		localStreakTimer = math.max(0, localStreakTimer - clampedDt * decayRate)
		if localStreakTimer <= 0 then
			localStreakCount = 0
			localMultiplier = 1.0
		end
	end

	local wrappedTeleported = Vec3.magSq(localMotion.wrapOffset) > 1
	localRig:update(
		localMotion.pos,
		localMotion.frame,
		localMotion.vel,
		localMotion.grounded,
		localRole,
		localMultiplier,
		localImmune,
		clampedDt,
		wrappedTeleported
	)

	local currentSpeed = Vec3.mag(localMotion.vel)
	renderer:updateFocus(localMotion.pos, localMotion.frame.up, localMotion.grounded, fieldParams)
	trackVisuals:updateFocus(localMotion.pos, currentSpeed, fieldParams, clampedDt)
	remoteReplicator:stepVisuals(localMotion.pos, fieldParams, clampedDt)
	cameraController:step(
		localMotion.pos,
		localMotion.frame,
		localMotion.vel,
		localMotion.grounded,
		pitchDelta,
		localMotion.wrapOffset,
		fieldParams,
		clampedDt
	)

	local alertTargetRole: Role = if localRole == "Runner" then "Chaser" else "Runner"
	local nearestDist, nearestName = remoteReplicator:getNearestOpponentDistance(
		localMotion.pos,
		alertTargetRole,
		fieldParams.torusSize
	)

	hud:update({
		phase = currentPhase,
		phaseTimer = math.max(0, currentPhaseTimer),
		mutatorId = currentMutatorId,
		role = localRole,
		speed = Vec3.mag(localMotion.vel),
		score = localScore,
		streakCount = localStreakCount,
		multiplier = localMultiplier,
		streakTimer = localStreakTimer,
		jackpot = localJackpot,
		immune = localImmune,
		nearestAlertDist = nearestDist,
		nearestAlertName = nearestName,
		leaderboard = leaderboardCache,
		localId = localId,
	}, clampedDt)

	replicationSendAccumulator += clampedDt
	if replicationSendAccumulator >= replicationSendInterval then
		replicationSendAccumulator %= replicationSendInterval
		clientMotionRemote:FireServer(
			Vector3.new(localMotion.pos.x, localMotion.pos.y, localMotion.pos.z),
			Vector3.new(localMotion.vel.x, localMotion.vel.y, localMotion.vel.z),
			Vector3.new(localMotion.frame.up.x, localMotion.frame.up.y, localMotion.frame.up.z),
			Vector3.new(
				localMotion.frame.forward.x,
				localMotion.frame.forward.y,
				localMotion.frame.forward.z
			),
			localMotion.grounded
		)
	end
end)
