--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GyroidConfig = require(ReplicatedStorage.Shared.GyroidConfig)
local SnapshotCodec = require(ReplicatedStorage.Shared.SnapshotCodec)
local TagGameState = require(ReplicatedStorage.Shared.TagGameState)
local Types = require(ReplicatedStorage.Shared.Types)

-- Remove any default Baseplate or SpawnLocation if opened in a template Studio place
for _, childName in { "Baseplate", "SpawnLocation" } do
	local found = Workspace:FindFirstChild(childName)
	if found ~= nil then
		found:Destroy()
	end
end

local function suppressDefaultCharacter(player: Player)
	local function cleanupCharacter(character: Model)
		task.defer(function()
			if character.Parent ~= nil then
				character:Destroy()
			end
		end)
	end

	player.CharacterAdded:Connect(cleanupCharacter)
	if player.Character ~= nil then
		cleanupCharacter(player.Character)
	end
end

local remotesFolder = Instance.new("Folder")
remotesFolder.Name = GyroidConfig.RemotesFolderName
remotesFolder.Parent = ReplicatedStorage

local clientMotionRemote = Instance.new("UnreliableRemoteEvent")
clientMotionRemote.Name = GyroidConfig.ClientMotionRemoteName
clientMotionRemote.Parent = remotesFolder

local worldSnapshotRemote = Instance.new("UnreliableRemoteEvent")
worldSnapshotRemote.Name = GyroidConfig.WorldSnapshotRemoteName
worldSnapshotRemote.Parent = remotesFolder

local gameEventRemote = Instance.new("RemoteEvent")
gameEventRemote.Name = GyroidConfig.GameEventRemoteName
gameEventRemote.Parent = remotesFolder

local session = TagGameState.newSession("Standard", 20261227, GyroidConfig.TargetParticipantCount)

local function playerIdKey(player: Player): string
	return `player_{player.UserId}`
end

local function toVector3(v: Types.Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

local function fromVector3(v: Vector3): Types.Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

local function buildRoundInitPayload(forPlayerId: string?)
	local spawnPos = { x = 0, y = 0, z = 0 }
	local role: Types.Role = "Runner"
	if forPlayerId ~= nil then
		local p = session.participants[forPlayerId]
		if p ~= nil then
			spawnPos = p.motion.pos
			role = p.role
		end
	end
	return {
		kind = "RoundStarted",
		roundNumber = session.roundNumber,
		mutatorId = session.mutatorId,
		trackSeed = session.trackSeed,
		elapsedRoundTime = session.elapsedRoundTime,
		phaseTimer = session.phaseTimer,
		spawnPos = toVector3(spawnPos),
		role = role,
	}
end

local function broadcastRoundStart()
	for _, player in Players:GetPlayers() do
		local pid = playerIdKey(player)
		gameEventRemote:FireClient(player, buildRoundInitPayload(pid))
	end
end

local function onPlayerAdded(player: Player)
	suppressDefaultCharacter(player)
	local pid = playerIdKey(player)
	TagGameState.addHuman(session, pid, player.DisplayName, GyroidConfig.TargetParticipantCount)
	gameEventRemote:FireClient(player, buildRoundInitPayload(pid))
end

local function onPlayerRemoving(player: Player)
	local pid = playerIdKey(player)
	TagGameState.removeHuman(session, pid, GyroidConfig.TargetParticipantCount)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, existing in Players:GetPlayers() do
	onPlayerAdded(existing)
end

clientMotionRemote.OnServerEvent:Connect(
	function(
		player: Player,
		pos: unknown,
		vel: unknown,
		up: unknown,
		fwd: unknown,
		grounded: unknown
	)
		if
			typeof(pos) ~= "Vector3"
			or typeof(vel) ~= "Vector3"
			or typeof(up) ~= "Vector3"
			or typeof(fwd) ~= "Vector3"
			or typeof(grounded) ~= "boolean"
		then
			return
		end

		local pid = playerIdKey(player)
		TagGameState.applyValidatedClientMotion(
			session,
			pid,
			fromVector3(pos),
			fromVector3(vel),
			fromVector3(up),
			fromVector3(fwd),
			grounded
		)
	end
)

-- Allow mutator cycling in Studio or solo servers via [M] keybind
local lastCycleClock = 0
gameEventRemote.OnServerEvent:Connect(function(_player: Player, action: unknown)
	if action == "CycleMutator" then
		local canCycle = RunService:IsStudio() or #Players:GetPlayers() <= 1
		local now = os.clock()
		if canCycle and (now - lastCycleClock) > 0.75 then
			lastCycleClock = now
			TagGameState.startRound(session, nil, nil)
			broadcastRoundStart()
		end
	end
end)

local snapshotAccumulator = 0
local snapshotInterval = 1 / GyroidConfig.ReplicationHz

RunService.Heartbeat:Connect(function(dt: number)
	local stepRes = TagGameState.step(session, math.min(dt, 0.1))

	if stepRes.roundStarted then
		broadcastRoundStart()
	end

	for _, tagInfo in stepRes.tagEvents do
		gameEventRemote:FireAllClients({
			kind = "TagOccurred",
			chaserId = tagInfo.chaserId,
			chaserName = tagInfo.chaserName,
			victimId = tagInfo.victimId,
			victimName = tagInfo.victimName,
			stolenJackpot = tagInfo.stolenJackpot,
		})
	end

	if stepRes.intermissionStarted then
		local nextMutIdx = (session.mutatorIndex % #GyroidConfig.MutatorOrder) + 1
		local nextMutId = GyroidConfig.MutatorOrder[nextMutIdx]
		gameEventRemote:FireAllClients({
			kind = "IntermissionStarted",
			winnerName = stepRes.winnerName or "Nobody",
			winnerScore = stepRes.winnerScore or 0,
			nextMutatorId = nextMutId,
		})
	end

	snapshotAccumulator += dt
	if snapshotAccumulator >= snapshotInterval then
		snapshotAccumulator %= snapshotInterval

		local inactiveCoins: { [number]: boolean } = {}
		for _, coin in session.track.coins do
			if not coin.active then
				inactiveCoins[coin.id] = true
			end
		end

		local packets: { SnapshotCodec.CodecParticipant } = {}
		for _, id in session.participantOrder do
			local p = session.participants[id]
			if p ~= nil then
				table.insert(packets, {
					id = p.id,
					name = p.displayName,
					isBot = p.isBot,
					role = p.role,
					score = p.score,
					streak = p.streakCount,
					mult = p.multiplier,
					jackpot = p.jackpot,
					immune = p.tagImmunityTimer > 0,
					grounded = p.motion.grounded,
					pos = p.motion.pos,
					vel = p.motion.vel,
					up = p.motion.frame.up,
					fwd = p.motion.frame.forward,
				})
			end
		end

		local packedBuffer = SnapshotCodec.encode({
			phase = session.phase,
			mutatorId = session.mutatorId,
			phaseTimer = session.phaseTimer,
			elapsedRoundTime = session.elapsedRoundTime,
			trackSeed = session.trackSeed,
			totalCoins = #session.track.coins,
			inactiveCoins = inactiveCoins,
			participants = packets,
		})

		worldSnapshotRemote:FireAllClients(packedBuffer)
	end
end)
