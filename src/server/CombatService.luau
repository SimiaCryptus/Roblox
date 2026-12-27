--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CombatResolver = require(ReplicatedStorage.Shared.CombatResolver)
local Constants = require(ReplicatedStorage.Shared.Constants)
local EssenceCalculator = require(ReplicatedStorage.Shared.EssenceCalculator)
local LimbBudget = require(ReplicatedStorage.Shared.LimbBudget)
local LocomotionRules = require(ReplicatedStorage.Shared.LocomotionRules)
local Types = require(ReplicatedStorage.Shared.Types)
local CorpseService = require(script.Parent.CorpseService)
local NetServer = require(script.Parent.NetServer)
local PlayerDataService = require(script.Parent.PlayerDataService)
local RigService = require(script.Parent.RigService)

type AttackDirection = Types.AttackDirection
type CombatActionKind = Types.CombatActionKind
type FighterSnapshot = Types.FighterSnapshot
type LimbSlot = Types.LimbSlot
type LocomotionState = Types.LocomotionState

local CombatService = {}

export type EntityRecord = {
	id: string,
	model: Model,
	player: Player?,
	npcArchetypeId: string?,
	snapshot: FighterSnapshot,
	scaleMultiplier: number,
	lastHitTakenAt: number,
	positionHistory: { { t: number, pos: Vector3 } },
	onNpcDeath: ((EntityRecord, Player?) -> ())?,
}

local entitiesByModel: { [Model]: EntityRecord } = {}
local entitiesByPlayer: { [Player]: EntityRecord } = {}
local onPlayerDiedCallbacks: { (Player) -> () } = {}

local function getRoot(model: Model): BasePart?
	local hrp = model:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return model.PrimaryPart
end

local function stampCombatAttributes(record: EntityRecord)
	local m = record.model
	local s = record.snapshot
	if not m.Parent then
		return
	end
	m:SetAttribute("HP", s.hp)
	m:SetAttribute("MaxHP", s.maxHp)
	m:SetAttribute("Poise", math.floor(s.poise))
	m:SetAttribute("MaxPoise", s.maxPoise)
	m:SetAttribute("Stamina", math.floor(s.stamina))
	m:SetAttribute("MaxStamina", s.maxStamina)
	m:SetAttribute("LocomotionState", s.locomotionState)
	m:SetAttribute("GuardDirection", s.guardDirection or "")
	m:SetAttribute("GuardActive", s.guardActive)

	local hum = m:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		hum.MaxHealth = s.maxHp
		hum.Health = math.clamp(s.hp, 1, s.maxHp)
	end
end

function CombatService.onPlayerDied(cb: (Player) -> ())
	table.insert(onPlayerDiedCallbacks, cb)
end

function CombatService.registerNPC(
	model: Model,
	archetypeId: string,
	onDeath: (EntityRecord, Player?) -> ()
): EntityRecord
	local arch = Constants.NPC_ARCHETYPES[archetypeId]
	local tier = EssenceCalculator.getTierInfo(arch.essence)
	local armorBonusPoise = if arch.armorId and Constants.GEAR[arch.armorId]
		then Constants.GEAR[arch.armorId].bonusPoise
		else 0
	local slashRed = if arch.armorId and Constants.GEAR[arch.armorId]
		then Constants.GEAR[arch.armorId].slashDamageReduction
		else 0
	local hasUnreasonable = false
	local techSet: { [string]: boolean } = {}
	for _, t in arch.techniques do
		techSet[t] = true
		if t == Constants.TECHNIQUES.UnreasonableNumberOfSwords then
			hasUnreasonable = true
		end
	end

	local snap = CombatResolver.createFighterSnapshot(
		`NPC_{model.Name}`,
		arch.loadout,
		tier.maxHp,
		tier.basePoise + armorBonusPoise,
		tier.coordinationChannels,
		slashRed,
		hasUnreasonable
	)

	RigService.applyLoadoutAndScale(
		model,
		arch.loadout,
		arch.essence,
		arch.armorId,
		arch.crownId,
		techSet
	)

	local rec: EntityRecord = {
		id = snap.id,
		model = model,
		player = nil,
		npcArchetypeId = archetypeId,
		snapshot = snap,
		scaleMultiplier = tier.scaleMultiplier,
		lastHitTakenAt = 0,
		positionHistory = {},
		onNpcDeath = onDeath,
	}
	entitiesByModel[model] = rec
	stampCombatAttributes(rec)
	return rec
end

function CombatService.unregisterModel(model: Model)
	entitiesByModel[model] = nil
end

function CombatService.getRecordByModel(model: Model): EntityRecord?
	return entitiesByModel[model]
end

function CombatService.refreshPlayerFighter(player: Player)
	local char = player.Character
	local profile = PlayerDataService.getProfile(player)
	if not char or not profile then
		return
	end

	local tier = EssenceCalculator.getTierInfo(profile.totalEssence)
	local armorBonusPoise = if profile.equippedArmor and Constants.GEAR[profile.equippedArmor]
		then Constants.GEAR[profile.equippedArmor].bonusPoise
		else 0
	local crownBonusPoise = if profile.equippedCrown and Constants.GEAR[profile.equippedCrown]
		then Constants.GEAR[profile.equippedCrown].bonusPoise
		else 0
	local slashRed = (
		if profile.equippedArmor and Constants.GEAR[profile.equippedArmor]
			then Constants.GEAR[profile.equippedArmor].slashDamageReduction
			else 0
	)
		+ (
			if profile.equippedCrown and Constants.GEAR[profile.equippedCrown]
				then Constants.GEAR[profile.equippedCrown].slashDamageReduction
				else 0
		)

	local maxHp = tier.maxHp
	local maxPoise = tier.basePoise + armorBonusPoise + crownBonusPoise
	local hasUnreasonable = profile.unlockedTechniques[Constants.TECHNIQUES.UnreasonableNumberOfSwords]
		== true

	local prev = entitiesByPlayer[player]
	local prevHpRatio = if prev and prev.snapshot.maxHp > 0
		then math.clamp(prev.snapshot.hp / prev.snapshot.maxHp, 0.2, 1)
		else 1

	local snap = CombatResolver.createFighterSnapshot(
		`Player_{player.UserId}`,
		profile.equippedLoadout,
		maxHp,
		maxPoise,
		tier.coordinationChannels,
		slashRed,
		hasUnreasonable
	)
	snap.hp = math.max(1, math.floor(maxHp * prevHpRatio))

	RigService.applyLoadoutAndScale(
		char,
		profile.equippedLoadout,
		profile.totalEssence,
		profile.equippedArmor,
		profile.equippedCrown,
		profile.unlockedTechniques
	)

	local rec: EntityRecord = {
		id = snap.id,
		model = char,
		player = player,
		npcArchetypeId = nil,
		snapshot = snap,
		scaleMultiplier = tier.scaleMultiplier,
		lastHitTakenAt = 0,
		positionHistory = {},
		onNpcDeath = nil,
	}
	entitiesByModel[char] = rec
	entitiesByPlayer[player] = rec
	stampCombatAttributes(rec)
end

local function getRewoundPosition(rec: EntityRecord, targetTime: number): Vector3?
	local root = getRoot(rec.model)
	if not root then
		return nil
	end
	local hist = rec.positionHistory
	if #hist == 0 then
		return root.Position
	end
	local bestPos = root.Position
	local bestDiff = math.huge
	for i = #hist, 1, -1 do
		local diff = math.abs(hist[i].t - targetTime)
		if diff < bestDiff then
			bestDiff = diff
			bestPos = hist[i].pos
		end
	end
	return bestPos
end

local function handleEntityDefeat(victim: EntityRecord, killerPlayer: Player?)
	local root = getRoot(victim.model)
	local deathPos = if root then root.Position else Vector3.new(0, 5, 0)

	if victim.player then
		local plr = victim.player
		CorpseService.dropCarriedCorpse(plr)
		local profile = PlayerDataService.getProfile(plr)
		local dropEssence = 15
		local primaryAspect: Types.AspectLineage = "Martial"
		if profile then
			dropEssence =
				math.max(15, EssenceCalculator.computeDeathEssenceDrop(profile.totalEssence))
			profile.totalEssence = math.max(
				Constants.STARTER_ESSENCE,
				profile.totalEssence - math.floor(dropEssence * 0.5)
			)
			-- Determine dominant aspect lineage of slain player
			local bestPts = -1
			for _, lin in { "Martial", "Acrobatics", "Philosophy", "Royalty" } do
				local pts = (profile.aspectPoints :: any)[lin] :: number
				if pts > bestPts then
					bestPts = pts
					primaryAspect = lin :: Types.AspectLineage
				end
			end
			PlayerDataService.syncToClient(plr)
		end

		CorpseService.spawnCarcass(
			deathPos,
			plr.DisplayName,
			plr.UserId,
			dropEssence * 4,
			primaryAspect,
			15,
			if dropEssence >= 40 then 3 else 1,
			nil,
			nil
		)

		for _, cb in onPlayerDiedCallbacks do
			task.spawn(cb, plr)
		end

		local hum = victim.model:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.Health = 0
		end
		entitiesByModel[victim.model] = nil
		entitiesByPlayer[plr] = nil
	elseif victim.npcArchetypeId then
		local arch = Constants.NPC_ARCHETYPES[victim.npcArchetypeId]
		if arch then
			CorpseService.spawnCarcass(
				deathPos,
				arch.displayName,
				nil,
				arch.essence,
				arch.primaryAspect,
				arch.aspectYield,
				arch.corpseCreditValue,
				arch.techniques,
				if arch.isBoss and arch.kingdom then tostring(arch.kingdom) else nil
			)
		end
		entitiesByModel[victim.model] = nil
		if victim.onNpcDeath then
			victim.onNpcDeath(victim, killerPlayer)
		end
	end
end

function CombatService.executeEntityAttack(
	attacker: EntityRecord,
	slot: LimbSlot,
	action: CombatActionKind,
	direction: AttackDirection,
	clientRewindTime: number?
)
	local net = NetServer.init()
	local now = Workspace:GetServerTimeNow()
	local atkRoot = getRoot(attacker.model)
	if not atkRoot then
		return
	end

	local fastFeint = false
	if attacker.player then
		local prof = PlayerDataService.getProfile(attacker.player)
		if prof and prof.aspectPoints.Martial >= 15 then
			fastFeint = true
		end
	end

	local ok =
		CombatResolver.startAction(attacker.snapshot, slot, action, direction, now, fastFeint)
	if not ok then
		return
	end
	stampCombatAttributes(attacker)

	-- Broadcast swing telegraph to nearby clients for snappy multi-limb animations & audio
	for _, plr in Players:GetPlayers() do
		local pRoot = getRoot(plr.Character or attacker.model)
		if pRoot and (pRoot.Position - atkRoot.Position).Magnitude <= 220 then
			net.CombatFeedback:FireClient(plr, {
				kind = "SwingTelegraph",
				attackerModel = attacker.model,
				slot = slot,
				action = action,
				direction = direction,
			})
		end
	end

	if action == "Parry" or action == "Guard" or action == "Feint" or action == "Dodge" then
		return
	end

	local channel = attacker.snapshot.channels[slot]
	local weaponDef = if channel and channel.weaponId
		then Constants.WEAPONS[channel.weaponId]
		else nil
	local baseReach = if weaponDef then weaponDef.reachStuds else 5.0
	local effectiveReach = baseReach * attacker.scaleMultiplier + 3.2

	local startup = if action == "Heavy"
		then Constants.COMBAT.HEAVY_STARTUP
		elseif action == "Throw" then Constants.COMBAT.THROW_STARTUP
		elseif action == "Signature" then 0.20
		else Constants.COMBAT.LIGHT_STARTUP

	local hitCount = if action == "Signature" then 3 else 1
	for strikeIdx = 1, hitCount do
		task.delay(startup + (strikeIdx - 1) * 0.18, function()
			if not entitiesByModel[attacker.model] then
				return
			end
			-- If feinted before active window, abort strike!
			local liveCh = attacker.snapshot.channels[slot]
			if not liveCh or liveCh.activeAction == "Feint" then
				return
			end

			local strikeNow = Workspace:GetServerTimeNow()
			local rewindTarget = strikeNow
			if clientRewindTime then
				local clampedLag =
					math.clamp(strikeNow - clientRewindTime, 0, Constants.COMBAT.MAX_REWIND_SEC)
				rewindTarget = strikeNow - clampedLag
			end

			local currentAtkRoot = getRoot(attacker.model)
			if not currentAtkRoot then
				return
			end

			local isOmniSignature = (action == "Signature")
			for targetModel, defender in entitiesByModel do
				if targetModel ~= attacker.model and defender.snapshot.hp > 0 then
					-- NPCs from the same kingdom don't friendly-fire each other
					local sameNpcFaction = (attacker.player == nil and defender.player == nil)
					if not sameNpcFaction then
						local defPos = getRewoundPosition(defender, rewindTarget)
						if defPos then
							local delta = defPos - currentAtkRoot.Position
							local dist = delta.Magnitude
							local facingDot = if dist > 0.1
								then currentAtkRoot.CFrame.LookVector:Dot(delta.Unit)
								else 1
							local inArc = isOmniSignature
								or slot == "Tail"
								or attacker.snapshot.hasUnreasonableSwords
								or facingDot >= -0.15

							if dist <= effectiveReach and inArc then
								local res = CombatResolver.resolveStrike(
									attacker.snapshot,
									slot,
									action,
									direction,
									defender.snapshot,
									strikeNow
								)
								defender.lastHitTakenAt = strikeNow
								stampCombatAttributes(defender)
								stampCombatAttributes(attacker)

								-- Knockback impulse on Throw or Poise Break
								local defRoot = getRoot(defender.model)
								if defRoot and (action == "Throw" or res.defenderPoiseBroken) then
									local pushDir = if dist > 0.1
										then delta.Unit
										else currentAtkRoot.CFrame.LookVector
									local mag = if action == "Throw"
										then Constants.COMBAT.THROW_IMPULSE_STUDS
										else 18
									defRoot.AssemblyLinearVelocity = pushDir * mag
										+ Vector3.new(0, 10, 0)
								end

								for _, plr in Players:GetPlayers() do
									net.CombatFeedback:FireClient(plr, {
										kind = "HitConfirm",
										attackerModel = attacker.model,
										defenderModel = defender.model,
										outcome = res.outcome,
										damage = res.hpDamageToDefender,
										poiseBroken = res.defenderPoiseBroken
											or res.attackerPoiseBroken,
										fellFromVertical = res.defenderFellFromVertical,
										position = defPos,
									})
								end

								if defender.snapshot.hp <= 0 then
									handleEntityDefeat(defender, attacker.player)
								end
							end
						end
					end
				end
			end
		end)
	end
end

function CombatService.init()
	local net = NetServer.init()

	-- Setup player characters on spawn & profile updates
	local function hookPlayer(player: Player)
		player.CharacterAdded:Connect(function(char: Model)
			char:WaitForChild("HumanoidRootPart", 10)
			local hum = char:WaitForChild("Humanoid", 10)
			task.wait(0.1)
			CombatService.refreshPlayerFighter(player)

			if hum and hum:IsA("Humanoid") then
				hum.Died:Connect(function()
					local rec = entitiesByPlayer[player]
					if rec then
						handleEntityDefeat(rec, nil)
					end
				end)
			end
		end)
	end

	for _, p in Players:GetPlayers() do
		hookPlayer(p)
	end
	Players.PlayerAdded:Connect(hookPlayer)

	PlayerDataService.onProfileChanged(function(player: Player, _profile)
		if player.Character then
			CombatService.refreshPlayerFighter(player)
		end
	end)

	-- Client CombatAction handler
	net.CombatAction.OnServerEvent:Connect(function(player: Player, payload: any)
		if not NetServer.checkRateLimit(player, "CombatAction", 22) then
			return
		end
		if type(payload) ~= "table" then
			return
		end
		local rec = entitiesByPlayer[player]
		if not rec or rec.snapshot.hp <= 0 then
			return
		end

		local slot = payload.slot
		local action = payload.action
		local dir = payload.direction
		if type(slot) ~= "string" or type(action) ~= "string" or type(dir) ~= "string" then
			return
		end

		if action == "ReleaseGuard" then
			rec.snapshot.guardActive = false
			rec.snapshot.guardDirection = nil
			stampCombatAttributes(rec)
			return
		end

		local clientTs = if type(payload.clientTimestamp) == "number"
			then payload.clientTimestamp
			else nil
		CombatService.executeEntityAttack(
			rec,
			slot :: LimbSlot,
			action :: CombatActionKind,
			dir :: AttackDirection,
			clientTs
		)
	end)

	-- Client LocomotionSync + kinematic speed-envelope check
	net.LocomotionSync.OnServerEvent:Connect(function(player: Player, payload: any)
		if not NetServer.checkRateLimit(player, "LocomotionSync", 30) then
			return
		end
		if type(payload) ~= "table" or type(payload.state) ~= "string" then
			return
		end
		local rec = entitiesByPlayer[player]
		local prof = PlayerDataService.getProfile(player)
		if not rec or not prof then
			return
		end

		local tier = EssenceCalculator.getTierInfo(prof.totalEssence)
		local budget = LimbBudget.evaluate(
			prof.equippedLoadout,
			prof.unlockedTechniques,
			math.floor(prof.aspectPoints.Acrobatics * 0.05),
			tier.coordinationChannels,
			0
		)
		local now = Workspace:GetServerTimeNow()
		local isStaggered = now < rec.snapshot.staggeredUntil
		local requestedState = payload.state :: LocomotionState

		if
			LocomotionRules.canEnterState(requestedState, budget, rec.snapshot.stamina, isStaggered)
		then
			rec.snapshot.locomotionState = requestedState
		end
	end)

	-- Electric fence player shock check + 20 Hz stamina/poise/rewind history tick
	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < 0.05 then
			return
		end
		local stepDt = accum
		accum = 0
		local now = Workspace:GetServerTimeNow()

		for _, rec in entitiesByModel do
			local root = getRoot(rec.model)
			if root then
				table.insert(rec.positionHistory, { t = now, pos = root.Position })
				while #rec.positionHistory > 12 do
					table.remove(rec.positionHistory, 1)
				end

				-- Stamina step
				local nextStam, nextLock = LocomotionRules.stepStamina(
					rec.snapshot.stamina,
					rec.snapshot.maxStamina,
					rec.snapshot.locomotionState,
					stepDt,
					now,
					rec.snapshot.staminaLockedUntil
				)
				rec.snapshot.stamina = nextStam
				rec.snapshot.staminaLockedUntil = nextLock

				-- Poise regeneration after 1.5s delay
				if
					(now - rec.lastHitTakenAt) >= Constants.COMBAT.POISE_REGEN_DELAY_SEC
					and rec.snapshot.poise < rec.snapshot.maxPoise
				then
					rec.snapshot.poise = math.min(
						rec.snapshot.maxPoise,
						rec.snapshot.poise + Constants.COMBAT.POISE_REGEN_PER_SEC * stepDt
					)
				end

				if
					rec.snapshot.locomotionState == "Staggered"
					and now >= rec.snapshot.staggeredUntil
				then
					rec.snapshot.locomotionState = "GroundedBipedal"
				end

				-- Electric fence proximity shock if fence is active
				for _, fence in CollectionService:GetTagged(Constants.TAGS.ShortableElectricFence) do
					if fence:IsA("BasePart") then
						local shortedUntil = (fence:GetAttribute("ShortedUntil") :: number?) or 0
						if now >= shortedUntil then
							local localPt = fence.CFrame:PointToObjectSpace(root.Position)
							local half = fence.Size * 0.5 + Vector3.new(2.2, 2.2, 2.2)
							if
								math.abs(localPt.X) <= half.X
								and math.abs(localPt.Y) <= half.Y
								and math.abs(localPt.Z) <= half.Z
								and (now - rec.lastHitTakenAt) > 0.8
							then
								rec.lastHitTakenAt = now
								rec.snapshot.hp = math.max(
									0,
									rec.snapshot.hp
										- Constants.LOCOMOTION.ELECTRIC_FENCE_SHOCK_DAMAGE
								)
								root.AssemblyLinearVelocity = -root.CFrame.LookVector * 36
									+ Vector3.new(0, 18, 0)
								if rec.snapshot.hp <= 0 then
									handleEntityDefeat(rec, nil)
								end
							end
						end
					end
				end

				stampCombatAttributes(rec)
			end
		end
	end)
end

return CombatService
