--!strict

local Types = require("../Types")
local ClassStats = require("./ClassStats")
local MirrorDebuffs = require("./MirrorDebuffs")

type PieceType = Types.PieceType
type DifficultyTier = Types.DifficultyTier
type DebuffId = Types.DebuffId
type EffectiveObbyLoadout = Types.EffectiveObbyLoadout

local HandicapCalc = {}

HandicapCalc.ROBLOX_GRAVITY = 196.2
HandicapCalc.BASE_RESPAWN_DELAY = 1.10

local DIFFICULTY_PLATFORM_SCALE: { [DifficultyTier]: number } = {
	Casual = 1.25,
	Standard = 1.00,
	Master = 0.85,
}

local DIFFICULTY_HAZARD_SCALE: { [DifficultyTier]: number } = {
	Casual = 0.80,
	Standard = 1.00,
	Master = 1.20,
}

function HandicapCalc.buildLoadout(
	pieceType: PieceType,
	fatigueStacks: number,
	debuffId: DebuffId?,
	difficulty: DifficultyTier,
	handicapTier: number
): EffectiveObbyLoadout
	local base = ClassStats.getProfile(pieceType)
	local clampedFatigue = math.clamp(fatigueStacks, 0, 3)
	local clampedHandicap = math.clamp(math.round(handicapTier), -3, 3)

	-- Each Fatigue stack reduces speed and jump by 5% (max -15% at 3 stacks)
	local fatigueMult = 1.0 - (0.05 * clampedFatigue)

	-- Handicap movement assist: +3% per positive assist tier, -2% per negative challenge tier
	local handicapMoveMult = if clampedHandicap >= 0
		then (1.0 + clampedHandicap * 0.03)
		else (1.0 + clampedHandicap * 0.02)

	local speedMult = fatigueMult * handicapMoveMult
	local jumpMult = fatigueMult * handicapMoveMult
	local frictionMult = 1.0
	local extraRespawn = 0.0
	local fogMax: number? = nil
	local tremor = 0.0

	if debuffId ~= nil then
		local debuff = MirrorDebuffs.getProfile(debuffId)
		speedMult *= debuff.speedMultiplier
		jumpMult *= debuff.jumpMultiplier
		frictionMult *= debuff.frictionMultiplier
		extraRespawn += debuff.extraRespawnSeconds
		fogMax = debuff.fogMaxDistance
		tremor = debuff.cameraTremor
	end

	local baseWidthScale = DIFFICULTY_PLATFORM_SCALE[difficulty] or 1.0
	local baseHazardScale = DIFFICULTY_HAZARD_SCALE[difficulty] or 1.0

	local platformWidthScale =
		math.clamp(baseWidthScale * (1.0 + clampedHandicap * 0.10), 0.65, 1.75)
	local hazardSpeedScale =
		math.clamp(baseHazardScale * (1.0 - clampedHandicap * 0.08), 0.55, 1.50)

	local headStart = math.max(0.0, clampedHandicap * 0.75)
	local bonusSaves = math.max(0, clampedHandicap)
	local respawnDelay =
		math.max(0.35, HandicapCalc.BASE_RESPAWN_DELAY * base.respawnDelayMultiplier + extraRespawn)

	return {
		pieceType = pieceType,
		walkSpeed = base.walkSpeed * speedMult,
		jumpHeight = base.jumpHeight * jumpMult,
		friction = math.clamp(base.friction * frictionMult, 0.15, 2.0),
		airControl = base.airControl,
		hitboxScale = base.hitboxScale,
		knockbackResistance = base.knockbackResistance,
		respawnDelaySeconds = respawnDelay,
		gateHeadStartSeconds = headStart,
		platformWidthScale = platformWidthScale,
		hazardSpeedScale = hazardSpeedScale,
		voidSaveTokens = base.voidSaveTokens + bonusSaves,
		extraAirJumps = base.extraAirJumps,
		glideFallMultiplier = base.glideFallMultiplier,
		fogMaxDistance = fogMax,
		cameraTremor = tremor,
		debuff = debuffId,
		fatigueStacks = clampedFatigue,
		passiveId = base.passiveId,
		passiveName = base.passiveName,
	}
end

-- Returns (attackerGateDelaySeconds, defenderGateDelaySeconds) relative to countdown "GO!"
-- A player with a higher handicapTier opens their start gate earlier (opponent waits the net difference).
function HandicapCalc.computeGateDelays(
	attackerHandicapTier: number,
	defenderHandicapTier: number
): (number, number)
	local a = math.clamp(math.round(attackerHandicapTier), -3, 3)
	local d = math.clamp(math.round(defenderHandicapTier), -3, 3)
	local diffSeconds = (a - d) * 0.75
	if diffSeconds > 0 then
		return 0.0, diffSeconds
	elseif diffSeconds < 0 then
		return -diffSeconds, 0.0
	end
	return 0.0, 0.0
end

-- Safe maximum vertical step clearable by a loadout (with 12% player timing margin)
function HandicapCalc.estimateMaxStepHeight(loadout: EffectiveObbyLoadout): number
	local doubleHopBonus = if loadout.extraAirJumps > 0 then loadout.jumpHeight * 0.55 else 0.0
	return (loadout.jumpHeight + doubleHopBonus) * 0.88
end

-- Safe maximum horizontal edge-to-edge gap clearable on flat jumps (with 18% player timing margin)
function HandicapCalc.estimateMaxClearableGap(loadout: EffectiveObbyLoadout): number
	local g = HandicapCalc.ROBLOX_GRAVITY
	local upTime = math.sqrt((2 * loadout.jumpHeight) / g)
	local downTime = upTime / math.max(0.4, loadout.glideFallMultiplier)
	local extraHopTime = if loadout.extraAirJumps > 0 then upTime * 0.65 else 0.0
	local totalAirTime = upTime + downTime + extraHopTime
	-- Include 2.2 studs of ledge toe-to-heel humanoid footprint margin
	return (loadout.walkSpeed * totalAirTime * 0.82) + 2.2
end

return HandicapCalc
