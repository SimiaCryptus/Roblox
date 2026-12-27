--!strict

local Constants = require("./Constants")
local LocomotionRules = require("./LocomotionRules")
local Types = require("./Types")

type AttackDirection = Types.AttackDirection
type ChannelState = Types.ChannelState
type CombatActionKind = Types.CombatActionKind
type FighterSnapshot = Types.FighterSnapshot
type HitResolution = Types.HitResolution
type LimbLoadout = Types.LimbLoadout
type LimbSlot = Types.LimbSlot

local CombatResolver = {}

function CombatResolver.createChannelState(slot: LimbSlot, weaponId: string?): ChannelState
	return {
		slot = slot,
		weaponId = weaponId,
		busyUntil = 0,
		activeAction = nil,
		direction = nil,
		parryWindowStart = 0,
		parryWindowEnd = 0,
		feintableUntil = 0,
		riposteReadyUntil = 0,
		chipIntegrity = 100,
	}
end

function CombatResolver.createFighterSnapshot(
	id: string,
	loadout: LimbLoadout,
	maxHp: number,
	maxPoise: number,
	coordinationChannels: number,
	slashReduction: number?,
	hasUnreasonableSwords: boolean?
): FighterSnapshot
	local channels: { [LimbSlot]: ChannelState } = {
		RightHand = CombatResolver.createChannelState("RightHand", loadout.RightHand),
		LeftHand = CombatResolver.createChannelState("LeftHand", loadout.LeftHand),
		RightFoot = CombatResolver.createChannelState("RightFoot", loadout.RightFoot),
		LeftFoot = CombatResolver.createChannelState("LeftFoot", loadout.LeftFoot),
		Tail = CombatResolver.createChannelState("Tail", loadout.Tail),
		Mouth = CombatResolver.createChannelState("Mouth", loadout.Mouth),
	}

	return {
		id = id,
		hp = maxHp,
		maxHp = maxHp,
		poise = maxPoise,
		maxPoise = maxPoise,
		stamina = Constants.COMBAT.BASE_MAX_STAMINA,
		maxStamina = Constants.COMBAT.BASE_MAX_STAMINA,
		locomotionState = "GroundedBipedal",
		coordinationChannels = math.clamp(coordinationChannels, 1, 6),
		hasUnreasonableSwords = hasUnreasonableSwords == true,
		slashReduction = math.clamp(slashReduction or 0, 0, 0.75),
		guardDirection = nil,
		guardActive = false,
		staggeredUntil = 0,
		staminaLockedUntil = 0,
		dodgeInvulnUntil = 0,
		channels = channels,
	}
end

function CombatResolver.countBusyChannels(fighter: FighterSnapshot, now: number): number
	local busy = 0
	for _, slot in Constants.LIMB_SLOTS do
		local ch = fighter.channels[slot]
		if ch and now < ch.busyUntil then
			busy += 1
		end
	end
	return busy
end

function CombatResolver.getEffectiveParryWindow(weaponId: string?): number
	local base = Constants.COMBAT.PARRY_BASE_WINDOW
	if not weaponId then
		return base * 0.75
	end
	local def = Constants.WEAPONS[weaponId]
	if not def then
		return base
	end
	return base + def.parryWindowBonusSec
end

function CombatResolver.canStartAction(
	fighter: FighterSnapshot,
	slot: LimbSlot,
	action: CombatActionKind,
	now: number
): (boolean, string)
	if now < fighter.staggeredUntil then
		return false, "Staggered"
	end

	local channel = fighter.channels[slot]
	if not channel then
		return false, "InvalidSlot"
	end

	if action == "Feint" then
		if
			now < channel.feintableUntil
			and (channel.activeAction == "Light" or channel.activeAction == "Heavy")
		then
			if
				fighter.stamina < Constants.COMBAT.FEINT_STAMINA
				or now < fighter.staminaLockedUntil
			then
				return false, "InsufficientStamina"
			end
			return true, "OK"
		end
		return false, "NotFeintable"
	end

	if
		action ~= "Dodge"
		and action ~= "Throw"
		and action ~= "Guard"
		and channel.weaponId == nil
	then
		return false, "SlotUnarmed"
	end

	if now < channel.busyUntil and action ~= "Parry" then
		return false, "ChannelBusy"
	end

	-- Multi-channel coordination check
	local maxAllowedConcurrent = if fighter.hasUnreasonableSwords
		then 6
		else fighter.coordinationChannels
	local currentlyBusy = CombatResolver.countBusyChannels(fighter, now)
	if now >= channel.busyUntil and currentlyBusy >= maxAllowedConcurrent and action ~= "Parry" then
		return false, "CoordinationLimitReached"
	end

	local c = Constants.COMBAT
	local weaponMult = 1.0
	if channel.weaponId and Constants.WEAPONS[channel.weaponId] then
		weaponMult = Constants.WEAPONS[channel.weaponId].staminaCostMultiplier
	end

	local cost = 0
	if action == "Light" then
		cost = c.LIGHT_STAMINA * weaponMult
	elseif action == "Heavy" then
		cost = c.HEAVY_STAMINA * weaponMult
	elseif action == "Dodge" then
		cost = c.DODGE_STAMINA
	elseif action == "Throw" then
		cost = c.THROW_STAMINA
	elseif action == "Signature" then
		cost = c.SIGNATURE_STAMINA * weaponMult
	end

	if cost > 0 and (fighter.stamina < cost or now < fighter.staminaLockedUntil) then
		return false, "InsufficientStamina"
	end

	return true, "OK"
end

function CombatResolver.startAction(
	fighter: FighterSnapshot,
	slot: LimbSlot,
	action: CombatActionKind,
	direction: AttackDirection,
	now: number,
	fastFeintBonus: boolean?
): (boolean, string)
	local ok, reason = CombatResolver.canStartAction(fighter, slot, action, now)
	if not ok then
		return false, reason
	end

	local c = Constants.COMBAT
	local channel = fighter.channels[slot]
	local weaponMult = 1.0
	if channel.weaponId and Constants.WEAPONS[channel.weaponId] then
		weaponMult = Constants.WEAPONS[channel.weaponId].staminaCostMultiplier
	end

	if action == "Feint" then
		fighter.stamina = math.max(0, fighter.stamina - c.FEINT_STAMINA)
		local recovery = if fastFeintBonus then c.FEINT_RECOVERY * 0.75 else c.FEINT_RECOVERY
		channel.activeAction = "Feint"
		channel.feintableUntil = 0
		channel.busyUntil = now + recovery
		if fighter.stamina <= 0 then
			fighter.staminaLockedUntil = now + c.STAMINA_LOCKOUT_SEC
		end
		return true, "OK"
	end

	if action == "Parry" then
		local window = CombatResolver.getEffectiveParryWindow(channel.weaponId)
		channel.activeAction = "Parry"
		channel.direction = direction
		channel.parryWindowStart = now
		channel.parryWindowEnd = now + window
		channel.feintableUntil = 0
		channel.busyUntil = now + window + c.PARRY_WHIFF_RECOVERY
		fighter.guardDirection = direction
		return true, "OK"
	end

	if action == "Guard" then
		fighter.guardActive = true
		fighter.guardDirection = direction
		channel.activeAction = "Guard"
		channel.direction = direction
		return true, "OK"
	end

	if action == "Dodge" then
		fighter.stamina = math.max(0, fighter.stamina - c.DODGE_STAMINA)
		fighter.dodgeInvulnUntil = now + c.DODGE_STARTUP + c.DODGE_IFRAMES
		channel.activeAction = "Dodge"
		channel.busyUntil = now + c.DODGE_STARTUP + c.DODGE_IFRAMES + c.DODGE_RECOVERY
		if fighter.stamina <= 0 then
			fighter.staminaLockedUntil = now + c.STAMINA_LOCKOUT_SEC
		end
		return true, "OK"
	end

	if action == "Light" then
		local cost = c.LIGHT_STAMINA * weaponMult
		fighter.stamina = math.max(0, fighter.stamina - cost)
		channel.activeAction = "Light"
		channel.direction = direction
		channel.feintableUntil = now + c.LIGHT_STARTUP * c.FEINT_WINDOW_RATIO
		channel.busyUntil = now + c.LIGHT_STARTUP + c.LIGHT_ACTIVE + c.LIGHT_RECOVERY
	elseif action == "Heavy" then
		local cost = c.HEAVY_STAMINA * weaponMult
		fighter.stamina = math.max(0, fighter.stamina - cost)
		channel.activeAction = "Heavy"
		channel.direction = direction
		channel.feintableUntil = now + c.HEAVY_STARTUP * c.FEINT_WINDOW_RATIO
		channel.busyUntil = now + c.HEAVY_STARTUP + c.HEAVY_ACTIVE + c.HEAVY_RECOVERY
	elseif action == "Throw" then
		fighter.stamina = math.max(0, fighter.stamina - c.THROW_STAMINA)
		channel.activeAction = "Throw"
		channel.direction = direction
		channel.feintableUntil = 0
		channel.busyUntil = now + c.THROW_STARTUP + c.THROW_ACTIVE + c.THROW_RECOVERY
	elseif action == "Signature" then
		local cost = c.SIGNATURE_STAMINA * weaponMult
		fighter.stamina = math.max(0, fighter.stamina - cost)
		channel.activeAction = "Signature"
		channel.direction = direction
		channel.feintableUntil = 0
		channel.busyUntil = now + 0.90
	end

	if fighter.stamina <= 0 then
		fighter.staminaLockedUntil = now + c.STAMINA_LOCKOUT_SEC
	end

	return true, "OK"
end

function CombatResolver.findMatchingParryChannel(
	defender: FighterSnapshot,
	attackDir: AttackDirection,
	impactTime: number
): ChannelState?
	-- Omni-directional auto-parry during airborne/inverted spins with Unreasonable Number of Swords
	local omniParry = defender.hasUnreasonableSwords
		and (
			defender.locomotionState == "AirborneLeap"
			or defender.locomotionState == "TailHang"
			or defender.locomotionState == "HandstandWalk"
		)

	for _, slot in Constants.LIMB_SLOTS do
		local ch = defender.channels[slot]
		if ch and ch.weaponId ~= nil then
			if impactTime >= ch.parryWindowStart and impactTime <= ch.parryWindowEnd then
				if ch.direction == attackDir or omniParry then
					return ch
				end
			end
		end
	end
	return nil
end

function CombatResolver.resolveStrike(
	attacker: FighterSnapshot,
	attackerSlot: LimbSlot,
	attackAction: CombatActionKind,
	attackDir: AttackDirection,
	defender: FighterSnapshot,
	impactTime: number
): HitResolution
	local c = Constants.COMBAT
	local atkChannel = attacker.channels[attackerSlot]
	if not atkChannel or (attackAction ~= "Throw" and atkChannel.weaponId == nil) then
		return {
			outcome = "Invalid",
			hpDamageToDefender = 0,
			poiseDamageToDefender = 0,
			poiseDamageToAttacker = 0,
			chipDamageToDefenderWeapon = 0,
			defenderPoiseBroken = false,
			attackerPoiseBroken = false,
			defenderFellFromVertical = false,
			riposteGrantedToDefender = false,
		}
	end

	-- Acrobatic Dodge i-frames evade horizontal sweeps (Left / Right)
	if impactTime <= defender.dodgeInvulnUntil and attackDir ~= "Vertical" then
		return {
			outcome = "Dodged",
			hpDamageToDefender = 0,
			poiseDamageToDefender = 0,
			poiseDamageToAttacker = 0,
			chipDamageToDefenderWeapon = 0,
			defenderPoiseBroken = false,
			attackerPoiseBroken = false,
			defenderFellFromVertical = false,
			riposteGrantedToDefender = false,
		}
	end

	-- Cartwheel Blitz passive projectile/light deflection reduced damage, handled normally for melee
	local weaponDef = if atkChannel.weaponId then Constants.WEAPONS[atkChannel.weaponId] else nil

	-- Off-limb penalty for Foot/Mouth unless Unreasonable Number of Swords is unlocked
	local limbEfficiency = 1.0
	if
		(attackerSlot == "RightFoot" or attackerSlot == "LeftFoot" or attackerSlot == "Mouth")
		and not attacker.hasUnreasonableSwords
	then
		limbEfficiency = 0.85
	end

	-- Check Perfect Parry first (even throws can't bypass active blade parry except grapple throws bypass passive guard!)
	if attackAction ~= "Throw" then
		local parryChannel =
			CombatResolver.findMatchingParryChannel(defender, attackDir, impactTime)
		if parryChannel then
			defender.stamina =
				math.min(defender.maxStamina, defender.stamina + c.PARRY_STAMINA_REFUND)
			parryChannel.riposteReadyUntil = impactTime + c.RIPOSTE_WINDOW_SEC

			local defWeapon = if parryChannel.weaponId
				then Constants.WEAPONS[parryChannel.weaponId]
				else nil
			local poiseMult = if defWeapon then defWeapon.poiseBreakMultiplier else 1.0
			local atkPoiseLoss = math.floor(c.PARRY_ATTACKER_POISE_DAMAGE * poiseMult + 0.5)
			attacker.poise = math.max(0, attacker.poise - atkPoiseLoss)

			local atkBroken = attacker.poise <= 0
			if atkBroken then
				attacker.staggeredUntil = impactTime + c.STAGGER_DURATION_SEC
				attacker.poise = attacker.maxPoise
			end

			return {
				outcome = "PerfectParry",
				hpDamageToDefender = 0,
				poiseDamageToDefender = 0,
				poiseDamageToAttacker = atkPoiseLoss,
				chipDamageToDefenderWeapon = 0,
				defenderPoiseBroken = false,
				attackerPoiseBroken = atkBroken,
				defenderFellFromVertical = false,
				riposteGrantedToDefender = true,
			}
		end
	end

	-- Compute raw HP and Poise damage
	local rawDamage = if weaponDef then weaponDef.baseDamage else 10
	local rawPoise = if weaponDef then weaponDef.poiseDamage else 12

	if attackAction == "Heavy" then
		rawDamage *= c.HEAVY_DAMAGE_MULT
		rawPoise = math.max(rawPoise * 1.5, c.HEAVY_POISE_BASE)
	elseif attackAction == "Signature" then
		rawDamage *= 1.85
		rawPoise *= 1.75
	elseif attackAction == "Throw" then
		rawDamage = 8
		rawPoise = 40
	end

	-- Riposte bonus if attacker is striking inside a freshly opened Riposte Window
	if impactTime <= atkChannel.riposteReadyUntil then
		local ripMult = if weaponDef then weaponDef.riposteDamageMultiplier else 1.15
		rawDamage *= (c.RIPOSTE_BASE_MULT * ripMult / 1.15)
		atkChannel.riposteReadyUntil = 0
	end

	rawDamage *= limbEfficiency
	if weaponDef then
		rawPoise *= weaponDef.poiseBreakMultiplier
	end

	-- Check Directional Passive Guard (Heavy Cleave & Throw break passive guard!)
	local shieldEquipped = defender.channels.LeftHand.weaponId == "Shield"
	local guardMatches = defender.guardActive
		and (defender.guardDirection == attackDir or shieldEquipped)
		and impactTime >= defender.staggeredUntil

	if guardMatches and attackAction ~= "Heavy" and attackAction ~= "Throw" then
		local guardChannel = if shieldEquipped
			then defender.channels.LeftHand
			else defender.channels.RightHand
		local guardWeaponDef = if guardChannel.weaponId
			then Constants.WEAPONS[guardChannel.weaponId]
			else nil

		local chipToWeapon = 0
		local chipHpDamage = 0
		if
			weaponDef
			and weaponDef.isManufacturedSteel
			and (not guardWeaponDef or not guardWeaponDef.isManufacturedSteel)
		then
			chipToWeapon = c.SCAVENGED_CHIP_DAMAGE
			guardChannel.chipIntegrity = math.max(0, guardChannel.chipIntegrity - chipToWeapon)
			chipHpDamage = math.max(2, math.floor(rawDamage * 0.20))
		end

		local poiseLoss = c.GUARD_POISE_COST
		defender.poise = math.max(0, defender.poise - poiseLoss)
		defender.hp = math.max(0, defender.hp - chipHpDamage)

		local defBroken = defender.poise <= 0
		local fell = false
		if defBroken then
			defender.staggeredUntil = impactTime + c.STAGGER_DURATION_SEC
			defender.guardActive = false
			fell = LocomotionRules.isVerticalGripState(defender.locomotionState)
			defender.locomotionState = "Staggered"
			defender.poise = defender.maxPoise
		end

		return {
			outcome = "Guarded",
			hpDamageToDefender = chipHpDamage,
			poiseDamageToDefender = poiseLoss,
			poiseDamageToAttacker = 0,
			chipDamageToDefenderWeapon = chipToWeapon,
			defenderPoiseBroken = defBroken,
			attackerPoiseBroken = false,
			defenderFellFromVertical = fell,
			riposteGrantedToDefender = false,
		}
	end

	-- Clean Hit (or Guard-Breaking Heavy / Throw)
	local mitigatedHp = math.max(1, math.floor(rawDamage * (1 - defender.slashReduction) + 0.5))
	local finalPoise = math.max(1, math.floor(rawPoise + 0.5))

	defender.hp = math.max(0, defender.hp - mitigatedHp)
	defender.poise = math.max(0, defender.poise - finalPoise)

	local defBroken = defender.poise <= 0
	local fell = false
	if defBroken then
		defender.staggeredUntil = impactTime + c.STAGGER_DURATION_SEC
		defender.guardActive = false
		fell = LocomotionRules.isVerticalGripState(defender.locomotionState)
		defender.locomotionState = "Staggered"
		defender.poise = defender.maxPoise
	end

	return {
		outcome = "Hit",
		hpDamageToDefender = mitigatedHp,
		poiseDamageToDefender = finalPoise,
		poiseDamageToAttacker = 0,
		chipDamageToDefenderWeapon = 0,
		defenderPoiseBroken = defBroken,
		attackerPoiseBroken = false,
		defenderFellFromVertical = fell,
		riposteGrantedToDefender = false,
	}
end

return CombatResolver
