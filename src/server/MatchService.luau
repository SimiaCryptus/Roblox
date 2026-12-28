--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GravityMath = require(ReplicatedStorage.Shared.GravityMath)
local MatchRules = require(ReplicatedStorage.Shared.MatchRules)
local RobloxAdapter = require(ReplicatedStorage.Shared.RobloxAdapter)
local StateGraph = require(ReplicatedStorage.Shared.StateGraph)
local Types = require(ReplicatedStorage.Shared.Types)
local WorldBuilder = require(script.Parent.WorldBuilder)
local WorldGenerator = require(ReplicatedStorage.Shared.WorldGenerator)

type UnitAxis = Types.UnitAxis
type GameMode = Types.GameMode
type Vec3 = Types.Vec3
type GeneratedWorld = Types.GeneratedWorld
type MatchInstance = MatchRules.MatchInstance

export type WardenHooks = {
	onRoundStarted: (world: GeneratedWorld, match: MatchInstance, delveFloor: number) -> (),
	onStep: (dt: number, match: MatchInstance) -> (),
	onCleanup: () -> (),
}

export type MatchServiceInstance = {
	setWardenHooks: (self: MatchServiceInstance, hooks: WardenHooks) -> (),
	startNewRound: (
		self: MatchServiceInstance,
		overrideMode: GameMode?,
		advanceFloor: boolean
	) -> (),
	getMatch: (self: MatchServiceInstance) -> MatchInstance?,
	start: (self: MatchServiceInstance) -> (),
}

local MatchService = {}

local VALID_AXES: { [string]: boolean } = {
	PosX = true,
	NegX = true,
	PosY = true,
	NegY = true,
	PosZ = true,
	NegZ = true,
}

local VALID_MODES: { [string]: boolean } = {
	SoloHeist = true,
	EscherHunt = true,
	RelativityInfection = true,
	CrownAndCoin = true,
}

function MatchService.new(initialSeed: number): MatchServiceInstance
	local currentSeed = initialSeed
	local delveFloor = 1
	local preferredMode: GameMode? = nil
	local activeMatch: MatchInstance? = nil
	local activeWorldFolder: Folder? = nil
	local postRoundTimer = 0.0
	local lastReplicatedPingCount = 0
	local wardenHooks: WardenHooks? = nil

	-- Setup Remotes & Replicated State Folder
	local existingRemotes = ReplicatedStorage:FindFirstChild("RelativityRemotes")
	local remotesFolder: Folder
	if existingRemotes and existingRemotes:IsA("Folder") then
		remotesFolder = existingRemotes
	else
		local f = Instance.new("Folder")
		f.Name = "RelativityRemotes"
		f.Parent = ReplicatedStorage
		remotesFolder = f
	end

	local actionRemote = remotesFolder:FindFirstChild("PlayerAction") :: RemoteEvent?
	if not actionRemote then
		local re = Instance.new("RemoteEvent")
		re.Name = "PlayerAction"
		re.Parent = remotesFolder
		actionRemote = re
	end

	local pingRemote = remotesFolder:FindFirstChild("PerceptionPing") :: RemoteEvent?
	if not pingRemote then
		local re = Instance.new("RemoteEvent")
		re.Name = "PerceptionPing"
		re.Parent = remotesFolder
		pingRemote = re
	end

	local stateFolder = ReplicatedStorage:FindFirstChild("RelativityState")
	if not stateFolder then
		local sf = Instance.new("Folder")
		sf.Name = "RelativityState"
		sf.Parent = ReplicatedStorage
		stateFolder = sf
	end

	local service = {} :: any

	local function findPlayerById(pid: string): Player?
		for _, p in Players:GetPlayers() do
			if tostring(p.UserId) == pid then
				return p
			end
		end
		return nil
	end

	local function pushForcedGravity(player: Player, downAxis: UnitAxis)
		local prevSeq = player:GetAttribute("ForcedGravitySeq")
		local nextSeq = (if typeof(prevSeq) == "number" then prevSeq else 0) + 1
		player:SetAttribute("SpawnDownAxis", downAxis)
		player:SetAttribute("ForcedDownAxis", downAxis)
		player:SetAttribute("ForcedGravitySeq", nextSeq)
		player:SetAttribute("DownAxis", downAxis)
	end

	local function teleportCharacterToSurface(player: Player, surfacePos: Vec3, downAxis: UnitAxis)
		local upVec = GravityMath.scale(GravityMath.axisToVec3(downAxis), -1)
		local spawnPos = GravityMath.add(surfacePos, GravityMath.scale(upVec, 3.6))
		local orthos = GravityMath.getOrthogonalAxes(downAxis)
		local basis = GravityMath.basisFromUpAndForward(upVec, GravityMath.axisToVec3(orthos[1]))

		pushForcedGravity(player, downAxis)

		local char = player.Character
		if char then
			local root = char:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				root.CFrame = RobloxAdapter.toCFrame(spawnPos, basis)
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end

	local function findNearestRoomId(world: GeneratedWorld, pos: Vec3): (number, number)
		local bestRoomId = 1
		local bestDist = math.huge
		local cs = world.cellSize
		for _, room in world.rooms do
			for _, cell in room.worldCells do
				local center: Vec3 = { x = cell.x * cs, y = cell.y * cs, z = cell.z * cs }
				local d = GravityMath.distance(pos, center)
				if d < bestDist then
					bestDist = d
					bestRoomId = room.id
				end
			end
		end
		return bestRoomId, bestDist
	end

	local function formatCanonicalToolLabel(
		abilityId: string,
		ps: MatchRules.PlayerMatchState,
		match: MatchInstance
	): (string, string)
		if abilityId == "DecoyChime" then
			local ready = ps.unbankedCoins >= match.config.gadgetCost
			local label = if ready then "Decoy Chime [3c]" else "Decoy Chime [Need 3c]"
			local tip =
				"Costs 3 carried coins. Click to toss a resonant chime bell where you aim to lure Pendulum Wardens."
			return label, tip
		elseif abilityId == "PolaritySnare" then
			local ready = ps.unbankedCoins >= match.config.gadgetCost
			local label = if ready then "Polarity Snare [3c]" else "Polarity Snare [Need 3c]"
			local tip =
				"Costs 3 carried coins. Click to place an Escher archway snare that flips pursuing Seekers 90 degrees."
			return label, tip
		elseif abilityId == "EchoPulse" then
			local rem = math.ceil(math.max(0, ps.echoPulseReadyAt - match.elapsed))
			local label = if rem > 0 then `Echo Pulse ({rem}s)` else "Echo Pulse"
			local tip =
				"8s cooldown. Emits a cross-gravity sonar pulse revealing the nearest Runner."
			return label, tip
		else
			local rem = math.ceil(math.max(0, ps.echoPulseReadyAt - match.elapsed))
			local label = if rem > 0 then `Crown Sense ({rem}s)` else "Crown Sense"
			local tip =
				"6s cooldown. Pings the Runner holding the most unbanked coins so you can claim their bounty."
			return label, tip
		end
	end

	local function syncCanonicalAbilityTools(
		player: Player,
		ps: MatchRules.PlayerMatchState,
		match: MatchInstance
	)
		local requiredAbility = MatchRules.getCanonicalAbilityForPlayer(match.config.mode, ps.role)
		local backpack = player:FindFirstChildOfClass("Backpack")
		local char = player.Character
		if not backpack then
			return
		end

		local existingTool: Tool? = nil
		local containers: { Instance } = { backpack }
		if char then
			table.insert(containers, char)
		end

		for _, container in containers do
			for _, child in container:GetChildren() do
				if child:IsA("Tool") and child:GetAttribute("IsRelativityAbility") == true then
					if
						requiredAbility ~= nil
						and child:GetAttribute("AbilityId") == requiredAbility
						and existingTool == nil
					then
						existingTool = child
					else
						child:Destroy()
					end
				end
			end
		end

		if requiredAbility == nil then
			return
		end

		local label, tooltip = formatCanonicalToolLabel(requiredAbility, ps, match)
		if existingTool == nil then
			local tool = Instance.new("Tool")
			tool.RequiresHandle = false
			tool.CanBeDropped = false
			tool.Name = label
			tool.ToolTip = tooltip
			tool:SetAttribute("IsRelativityAbility", true)
			tool:SetAttribute("AbilityId", requiredAbility)
			tool.Parent = backpack
		else
			if existingTool.Name ~= label then
				existingTool.Name = label
			end
			if existingTool.ToolTip ~= tooltip then
				existingTool.ToolTip = tooltip
			end
		end
	end

	local function syncPlayerAttributes(player: Player, ps: MatchRules.PlayerMatchState)
		player:SetAttribute("Role", ps.role)
		player:SetAttribute("UnbankedCoins", ps.unbankedCoins)
		player:SetAttribute("BankedCoins", ps.bankedCoins)
		player:SetAttribute("TagsMade", ps.tagsMade)
		player:SetAttribute("Hearts", ps.heartsRemaining)

		local speedMult = 1.0
		if ps.role == "Crowned" then
			speedMult = 1.15
		elseif ps.role == "Seeker" then
			speedMult = 1.08
		elseif ps.role == "Caged" then
			speedMult = 0.25
		end
		player:SetAttribute("SpeedMultiplier", speedMult)

		if activeMatch then
			syncCanonicalAbilityTools(player, ps, activeMatch)
		end
	end

	local function flushNewPings(match: MatchInstance)
		local pr = pingRemote :: RemoteEvent
		while lastReplicatedPingCount < #match.pings do
			lastReplicatedPingCount += 1
			local ping = match.pings[lastReplicatedPingCount]
			pr:FireAllClients(ping)
		end
	end

	local function checkLineOfSight(
		charA: Model,
		charB: Model,
		posA: Vector3,
		posB: Vector3
	): boolean
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local exclude: { Instance } = { charA, charB }
		local fx = Workspace:FindFirstChild("PerceptionFX")
		if fx then
			table.insert(exclude, fx)
		end
		if activeWorldFolder then
			local coinsF = activeWorldFolder:FindFirstChild("Coins")
			local cagesF = activeWorldFolder:FindFirstChild("Cages")
			if coinsF then
				table.insert(exclude, coinsF)
			end
			if cagesF then
				table.insert(exclude, cagesF)
			end
		end
		rayParams.FilterDescendantsInstances = exclude
		rayParams.IgnoreWater = true

		local hit = Workspace:Raycast(posA, posB - posA, rayParams)
		return hit == nil or not hit.Instance.CanCollide
	end

	function service.setWardenHooks(_self: MatchServiceInstance, hooks: WardenHooks)
		wardenHooks = hooks
	end

	function service.getMatch(_self: MatchServiceInstance): MatchInstance?
		return activeMatch
	end

	function service.startNewRound(
		_self: MatchServiceInstance,
		overrideMode: GameMode?,
		advanceFloor: boolean
	)
		if wardenHooks then
			wardenHooks.onCleanup()
		end

		if advanceFloor then
			delveFloor += 1
		end
		currentSeed += 104729

		local targetRooms = math.clamp(14 + delveFloor * 2, 14, 24)
		local numAtriums = if delveFloor >= 3 then 3 else 2
		local world = WorldGenerator.generate(currentSeed, {
			targetRooms = targetRooms,
			numAtriums = numAtriums,
		})
		activeWorldFolder = WorldBuilder.buildWorld(world)

		local entries: { { id: string, name: string } } = {}
		for _, p in Players:GetPlayers() do
			table.insert(entries, {
				id = tostring(p.UserId),
				name = p.DisplayName,
			})
		end

		local chosenMode = if overrideMode ~= nil
			then overrideMode
			elseif preferredMode ~= nil then preferredMode
			else MatchRules.recommendModeForPlayerCount(#entries)

		-- If only 1 player is connected and no explicit multiplayer test override was clicked, use SoloHeist
		if #entries <= 1 and overrideMode == nil and preferredMode == nil then
			chosenMode = "SoloHeist"
		end

		local match = MatchRules.createMatch(world, entries, chosenMode)
		activeMatch = match
		postRoundTimer = 0.0
		lastReplicatedPingCount = 0

		for _, p in Players:GetPlayers() do
			local pid = tostring(p.UserId)
			local ps = match.players[pid]
			if ps then
				local room = world.rooms[ps.roomId] or world.rooms[1]
				local surfacePos = StateGraph.surfaceWorldPos(room, ps.downAxis, world.cellSize)
				ps.position = surfacePos
				teleportCharacterToSurface(p, surfacePos, ps.downAxis)
				syncPlayerAttributes(p, ps)
			end
		end

		local sf = stateFolder :: Folder
		sf:SetAttribute("Mode", match.config.mode)
		sf:SetAttribute("QuotaTarget", match.config.quotaTarget)
		sf:SetAttribute("TeamBanked", 0)
		sf:SetAttribute("ExitsUnlocked", false)
		sf:SetAttribute("BannerMessage", "")
		sf:SetAttribute("DelveFloor", delveFloor)
		sf:SetAttribute("Seed", currentSeed)

		if wardenHooks and match.config.mode == "SoloHeist" then
			wardenHooks.onRoundStarted(world, match, delveFloor)
		end

		print(
			`[Relativity] Started {match.config.mode} (Floor {delveFloor}, Seed {currentSeed}, {#world.rooms} rooms)`
		)
	end

	local function ensurePlayerRegistered(player: Player)
		local match = activeMatch
		if not match then
			return
		end
		local pid = tostring(player.UserId)
		if match.players[pid] == nil then
			-- Auto-upgrade SoloHeist to multiplayer mode when a 2nd player joins mid-session!
			if
				#Players:GetPlayers() >= 2
				and match.config.mode == "SoloHeist"
				and preferredMode == nil
			then
				service:startNewRound(nil, false)
				return
			end

			local room = match.world.rooms[1]
			local spawnDown: UnitAxis = room.walkableDowns[1]
			for _, candidateRoom in match.world.rooms do
				for _, wd in candidateRoom.walkableDowns do
					if wd == "NegY" then
						room = candidateRoom
						spawnDown = "NegY"
						break
					end
				end
				if spawnDown == "NegY" then
					break
				end
			end
			local surfacePos = StateGraph.surfaceWorldPos(room, spawnDown, match.world.cellSize)
			local ps: MatchRules.PlayerMatchState = {
				playerId = pid,
				displayName = player.DisplayName,
				role = "Runner",
				downAxis = spawnDown,
				roomId = room.id,
				position = surfacePos,
				unbankedCoins = 0,
				bankedCoins = 0,
				tagsMade = 0,
				rescuesMade = 0,
				heartsRemaining = if match.config.mode == "SoloHeist" then 3 else 1,
				cagedInId = nil,
				tagImmunityUntil = match.elapsed + 2.0,
				echoPulseReadyAt = 0,
			}
			match.players[pid] = ps
			table.insert(match.playerOrder, pid)
			teleportCharacterToSurface(player, surfacePos, spawnDown)
			syncPlayerAttributes(player, ps)
		end
	end

	function service.start(_self: MatchServiceInstance)
		service:startNewRound(nil, false)

		Players.PlayerAdded:Connect(function(player: Player)
			player.CharacterAdded:Connect(function()
				task.defer(function()
					ensurePlayerRegistered(player)
					local match = activeMatch
					if match then
						local ps = match.players[tostring(player.UserId)]
						if ps then
							local room = match.world.rooms[ps.roomId] or match.world.rooms[1]
							local surfacePos =
								StateGraph.surfaceWorldPos(room, ps.downAxis, match.world.cellSize)
							teleportCharacterToSurface(player, surfacePos, ps.downAxis)
							syncPlayerAttributes(player, ps)
						end
					end
				end)
			end)
			if player.Character then
				ensurePlayerRegistered(player)
			end
		end)

		for _, existingPlayer in Players:GetPlayers() do
			ensurePlayerRegistered(existingPlayer)
		end

		Players.PlayerRemoving:Connect(function(player: Player)
			local match = activeMatch
			if match then
				local pid = tostring(player.UserId)
				match.players[pid] = nil
			end
		end)

		-- Handle Client Action Requests
		local ar = actionRemote :: RemoteEvent
		ar.OnServerEvent:Connect(function(player: Player, actionName: unknown, arg: unknown)
			local match = activeMatch
			if not match or typeof(actionName) ~= "string" then
				return
			end
			local pid = tostring(player.UserId)
			local ps = match.players[pid]

			if
				actionName == "SyncDownAxis"
				and ps
				and typeof(arg) == "string"
				and VALID_AXES[arg]
			then
				if ps.role ~= "Caged" then
					ps.downAxis = arg :: UnitAxis
				end
			elseif actionName == "ActivateAbilityTool" and ps then
				local allowedAbility =
					MatchRules.getCanonicalAbilityForPlayer(match.config.mode, ps.role)
				if allowedAbility == "DecoyChime" then
					local decoyDown: UnitAxis = GravityMath.getOrthogonalAxes(ps.downAxis)[1]
					local room = match.world.rooms[ps.roomId] or match.world.rooms[1]
					local decoyPos =
						StateGraph.surfaceWorldPos(room, decoyDown, match.world.cellSize)

					-- Use aimed 3D hit point & surface normal from camera raycast when provided
					if typeof(arg) == "table" then
						local payload = arg :: { [string]: any }
						if typeof(payload.aimPos) == "Vector3" then
							local aimedVec = RobloxAdapter.fromVector3(payload.aimPos)
							if GravityMath.distance(aimedVec, ps.position) <= 75.0 then
								decoyPos = aimedVec
								local aimedRoomId, _ = findNearestRoomId(match.world, decoyPos)
								room = match.world.rooms[aimedRoomId] or room
								if typeof(payload.aimNormal) == "Vector3" then
									local inward = GravityMath.scale(
										RobloxAdapter.fromVector3(payload.aimNormal),
										-1
									)
									decoyDown = GravityMath.snapToUnitAxis(inward)
								end
							end
						end
					end

					if MatchRules.useDecoyChime(match, pid, decoyPos, room.id, decoyDown) then
						WorldBuilder.spawnDecoyBell(decoyPos, decoyDown)
						syncPlayerAttributes(player, ps)
						flushNewPings(match)
					end
				elseif allowedAbility == "PolaritySnare" then
					local curtain =
						MatchRules.deployPolarityCurtain(match, pid, ps.position, ps.roomId)
					if curtain then
						WorldBuilder.spawnPolarityCurtain(
							curtain.id,
							curtain.worldPos,
							curtain.forcedDown,
							ps.downAxis
						)
						syncPlayerAttributes(player, ps)
					end
				elseif allowedAbility == "EchoPulse" or allowedAbility == "CrownSense" then
					local ok, _ = MatchRules.useEchoPulse(match, pid)
					if ok then
						syncPlayerAttributes(player, ps)
						flushNewPings(match)
					end
				end
			elseif actionName == "SelectMode" and typeof(arg) == "string" and VALID_MODES[arg] then
				preferredMode = arg :: GameMode
				delveFloor = 1
				service:startNewRound(preferredMode, false)
			elseif actionName == "NextDelveSeed" then
				service:startNewRound(preferredMode, true)
			end
		end)

		-- Main Authoritative Server Tick
		RunService.Heartbeat:Connect(function(dt: number)
			local match = activeMatch
			if not match then
				return
			end

			local sf = stateFolder :: Folder
			if match.ended then
				postRoundTimer += dt
				sf:SetAttribute("BannerMessage", match.winnerSummary or "Round Complete!")
				if postRoundTimer >= 5.0 then
					local wonProgress = match.exitsUnlocked
					service:startNewRound(preferredMode, wonProgress)
				end
				return
			end

			MatchRules.stepTimer(match, dt)
			local rem = math.max(0, match.config.roundDuration - match.elapsed)
			sf:SetAttribute("TimeRemaining", rem)

			if match.elapsed < match.config.headStartDuration then
				local hs = math.ceil(match.config.headStartDuration - match.elapsed)
				sf:SetAttribute(
					"BannerMessage",
					`Runners Head Start: {hs}s — Negotiate a new Down!`
				)
			else
				sf:SetAttribute("BannerMessage", "")
			end

			local wf = activeWorldFolder
			local coinsFolder = if wf then wf:FindFirstChild("Coins") else nil
			local vaultsFolder = if wf then wf:FindFirstChild("Vaults") else nil
			local exitsFolder = if wf then wf:FindFirstChild("Exits") else nil
			local curtainsFolder = if wf then wf:FindFirstChild("Curtains") else nil

			-- 1. Update Player Positions, Void-Catch Safety, Pickups, Shrines, Vaults & Curtains
			for _, player in Players:GetPlayers() do
				local pid = tostring(player.UserId)
				local ps = match.players[pid]
				local char = player.Character
				local root = if char then char:FindFirstChild("HumanoidRootPart") else nil

				if ps and root and root:IsA("BasePart") then
					local pos = RobloxAdapter.fromVector3(root.Position)
					local nearestRoomId, distToCellCenter = findNearestRoomId(match.world, pos)
					ps.roomId = nearestRoomId
					ps.position = pos

					-- Void-Catch Safety: prevent falling infinitely if clipped outside labyrinth bounds
					if distToCellCenter > match.world.cellSize * 2.15 then
						local safeRoom = match.world.rooms[nearestRoomId] or match.world.rooms[1]
						local safeDown = safeRoom.walkableDowns[1]
						for _, wd in safeRoom.walkableDowns do
							if wd == "NegY" then
								safeDown = "NegY"
								break
							end
						end
						ps.downAxis = safeDown
						local safePos =
							StateGraph.surfaceWorldPos(safeRoom, safeDown, match.world.cellSize)
						ps.position = safePos
						teleportCharacterToSurface(player, safePos, safeDown)
					end

					-- Keep Caged players inside their Atrium Prism Cage
					if ps.role == "Caged" and ps.cagedInId ~= nil then
						local cage = match.world.cages[ps.cagedInId]
						if cage and GravityMath.distance(pos, cage.cagePos) > 6.5 then
							teleportCharacterToSurface(player, cage.cagePos, cage.cageDown)
						end
					end

					-- Check Polarity Curtain traps
					local flippedTo = MatchRules.tryTriggerPolarityCurtain(match, pid, pos)
					if flippedTo ~= nil then
						pushForcedGravity(player, flippedTo)
						if curtainsFolder then
							for _, cPart in curtainsFolder:GetChildren() do
								local cid = cPart:GetAttribute("CurtainId")
								if
									typeof(cid) == "number"
									and match.curtains[cid]
									and match.curtains[cid].consumed
								then
									cPart:Destroy()
								end
							end
						end
					end

					-- Runner-specific objective proximity checks
					if ps.role == "Runner" then
						-- Coins
						for _, coin in match.world.coins do
							if
								not coin.collected
								and GravityMath.distance(pos, coin.worldPos) <= 5.4
							then
								local ok, _ = MatchRules.collectCoin(match, pid, coin.id)
								if ok and coinsFolder then
									local coinInst = coinsFolder:FindFirstChild(`Coin_{coin.id}`)
									if coinInst then
										coinInst:Destroy()
									end
								end
							end
						end

						-- Sundial Shrines
						if ps.unbankedCoins > 0 then
							for _, shrine in match.world.shrines do
								if GravityMath.distance(pos, shrine.worldPos) <= 6.4 then
									MatchRules.bankAtShrine(match, pid, shrine.id)
								end
							end
						end

						-- 2-Axis Relativity Vault Plates
						for _, vault in match.world.vaults do
							if not vault.unlocked then
								for _, plate in vault.plates do
									if
										ps.downAxis == plate.downAxis
										and GravityMath.distance(pos, plate.worldPos) <= 6.2
									then
										local _, unlocked = MatchRules.stepVaultPlate(
											match,
											pid,
											vault.id,
											plate.plateIndex
										)
										if unlocked and vaultsFolder then
											local core =
												vaultsFolder:FindFirstChild(`VaultCore_{vault.id}`)
											if core and core:IsA("BasePart") then
												core.Color = Color3.fromRGB(255, 218, 92)
												core.Transparency = 0.65
											end
										end
									end
								end
							end
						end

						-- Prism Cage Orthogonal Release Plates
						for _, cage in match.world.cages do
							if
								#cage.occupantIds > 0
								and ps.downAxis == cage.releasePlateDown
								and GravityMath.distance(pos, cage.releasePlatePos) <= 6.4
							then
								local captivesToFree = table.clone(cage.occupantIds)
								local rescued, _ = MatchRules.rescuePrismCage(match, pid, cage.id)
								if rescued then
									for _, freedId in captivesToFree do
										local freedPlayer = findPlayerById(freedId)
										local freedState = match.players[freedId]
										if freedPlayer and freedState then
											teleportCharacterToSurface(
												freedPlayer,
												cage.releasePlatePos,
												cage.releasePlateDown
											)
											syncPlayerAttributes(freedPlayer, freedState)
										end
									end
								end
							end
						end

						-- Open Exit Prisms
						if match.exitsUnlocked then
							for _, exitPrism in match.world.exits do
								if
									exitPrism.open
									and ps.downAxis == exitPrism.downAxis
									and GravityMath.distance(pos, exitPrism.worldPos) <= 6.8
								then
									MatchRules.tryExtractAtPrism(match, pid, exitPrism.id)
								end
							end
						end
					end

					syncPlayerAttributes(player, ps)
				end
			end

			-- Ignite Exit Prisms visually once Quota is met
			if match.exitsUnlocked and exitsFolder then
				for _, portal in exitsFolder:GetChildren() do
					if portal:IsA("BasePart") then
						portal.Material = Enum.Material.Neon
						portal.Color = Color3.fromRGB(110, 255, 205)
						portal.Transparency = 0.15
					end
				end
			end

			-- 2. Authoritative 3D Proximity + Line-of-Sight Multiplayer Tagging
			if MatchRules.canSeekersAct(match) then
				for _, taggerPlayer in Players:GetPlayers() do
					local taggerId = tostring(taggerPlayer.UserId)
					local taggerState = match.players[taggerId]
					local taggerChar = taggerPlayer.Character
					local taggerRoot = if taggerChar
						then taggerChar:FindFirstChild("HumanoidRootPart")
						else nil

					if
						taggerState
						and (taggerState.role == "Seeker" or taggerState.role == "Crowned")
						and taggerChar
						and taggerRoot
						and taggerRoot:IsA("BasePart")
					then
						for _, targetPlayer in Players:GetPlayers() do
							if targetPlayer ~= taggerPlayer then
								local targetId = tostring(targetPlayer.UserId)
								local targetState = match.players[targetId]
								local targetChar = targetPlayer.Character
								local targetRoot = if targetChar
									then targetChar:FindFirstChild("HumanoidRootPart")
									else nil

								if
									targetState
									and targetState.role == "Runner"
									and targetChar
									and targetRoot
									and targetRoot:IsA("BasePart")
								then
									local dist = (taggerRoot.Position - targetRoot.Position).Magnitude
									if dist <= match.config.tagRadius then
										local hasLOS = checkLineOfSight(
											taggerChar,
											targetChar,
											taggerRoot.Position,
											targetRoot.Position
										)
										local tagged, outcome =
											MatchRules.attemptTag(match, taggerId, targetId, hasLOS)
										if tagged then
											if
												outcome == "Caged"
												and targetState.cagedInId ~= nil
											then
												local cage =
													match.world.cages[targetState.cagedInId]
												if cage then
													teleportCharacterToSurface(
														targetPlayer,
														cage.cagePos,
														cage.cageDown
													)
												end
											elseif outcome == "Infected" then
												pushForcedGravity(
													targetPlayer,
													targetState.downAxis
												)
											end
											syncPlayerAttributes(taggerPlayer, taggerState)
											syncPlayerAttributes(targetPlayer, targetState)
											break
										end
									end
								end
							end
						end
					end
				end
			end

			-- 3. Step Solo Mode AI Pendulum Wardens (when active)
			if wardenHooks and match.config.mode == "SoloHeist" then
				wardenHooks.onStep(dt, match)
			end

			sf:SetAttribute("TeamBanked", match.teamBankedCoins)
			sf:SetAttribute("ExitsUnlocked", match.exitsUnlocked)
			flushNewPings(match)
		end)
	end

	return service :: MatchServiceInstance
end

return MatchService
