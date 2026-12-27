--!strict

local Constants = require("./Constants")
local Types = require("./Types")

type AspectLineage = Types.AspectLineage
type EssenceTierInfo = Types.EssenceTierInfo
type LiteracyTier = Types.LiteracyTier
type PlayerProfile = Types.PlayerProfile

local EssenceCalculator = {}

function EssenceCalculator.createDefaultProfile(): PlayerProfile
	return {
		schemaVersion = Constants.SCHEMA_VERSION,
		totalEssence = Constants.STARTER_ESSENCE,
		corpseCredits = 0,
		bananaCredits = 0,
		lifetimeMonkeysSupplied = 0,
		lifetimeMonkeysConsumed = 0,
		literacyTier = 0,
		aspectPoints = {
			Martial = 0,
			Acrobatics = 0,
			Philosophy = 0,
			Royalty = 0,
		},
		unlockedTechniques = {
			[Constants.TECHNIQUES.CanopyGuillotine] = true,
		},
		ownedWeapons = {
			RustedRebar = 1,
		},
		ownedGear = {},
		equippedLoadout = {
			RightHand = "RustedRebar",
		},
		equippedArmor = nil,
		equippedCrown = nil,
		claimedKingdoms = {},
	}
end

function EssenceCalculator.getTierInfo(totalEssence: number): EssenceTierInfo
	local thresholds = Constants.ESSENCE_THRESHOLDS
	local tiers = Constants.ESSENCE_TIERS
	local chosenIndex = 1
	for i = #thresholds, 1, -1 do
		if totalEssence >= thresholds[i] then
			chosenIndex = i
			break
		end
	end
	return tiers[chosenIndex]
end

function EssenceCalculator.computeEssenceGain(
	playerEssence: number,
	victimEssence: number,
	isPlayerVictim: boolean,
	lastKilledSameVictimTimestamp: number?,
	nowTimestamp: number?
): number
	if isPlayerVictim and lastKilledSameVictimTimestamp and nowTimestamp then
		if (nowTimestamp - lastKilledSameVictimTimestamp) < Constants.SAME_VICTIM_COOLDOWN_SEC then
			return 0
		end
	end

	local clampedVictim = math.max(1, victimEssence)
	local baseYield = 5 + math.floor(0.15 * clampedVictim)
	if isPlayerVictim then
		baseYield = math.min(baseYield, Constants.MAX_PLAYER_ESSENCE_YIELD_CAP)
	end

	local diminishingFactor = 1 / (1 + 0.0025 * math.max(0, playerEssence))
	local raw = math.floor(baseYield * diminishingFactor)
	return math.max(1, raw)
end

function EssenceCalculator.computeDeathEssenceDrop(victimEssence: number): number
	if victimEssence <= Constants.STARTER_ESSENCE then
		return 0
	end
	local excess = victimEssence - Constants.STARTER_ESSENCE
	local drop = math.floor(excess * 0.20)
	return math.clamp(drop, 0, Constants.MAX_PLAYER_ESSENCE_YIELD_CAP)
end

function EssenceCalculator.computeLiteracyTier(philosophyPoints: number): LiteracyTier
	if philosophyPoints >= 60 then
		return 2
	elseif philosophyPoints >= 20 then
		return 1
	end
	return 0
end

function EssenceCalculator.recomputeDerivedUnlocks(profile: PlayerProfile): { string }
	local newlyUnlocked: { string } = {}

	local function grant(techId: string)
		if not profile.unlockedTechniques[techId] then
			profile.unlockedTechniques[techId] = true
			table.insert(newlyUnlocked, techId)
		end
	end

	-- Martial lineage unlocks
	local martial = profile.aspectPoints.Martial
	if martial >= 20 then
		grant(Constants.TECHNIQUES.ScissorRiposte)
	end
	if martial >= 45 then
		grant(Constants.TECHNIQUES.UnexpectedFifthSword)
	end
	if martial >= 70 then
		grant(Constants.TECHNIQUES.BladeAnchorClimbing)
	end
	if martial >= 100 then
		grant(Constants.TECHNIQUES.MonkeyBlender)
	end
	if martial >= 150 then
		grant(Constants.TECHNIQUES.SixfoldBananaJudgment)
	end

	-- Acrobatics lineage unlocks
	local acro = profile.aspectPoints.Acrobatics
	if acro >= 20 then
		grant(Constants.TECHNIQUES.SilentCling)
	end
	if acro >= 45 then
		grant(Constants.TECHNIQUES.ApexSwingBoost)
	end
	if acro >= 75 then
		grant(Constants.TECHNIQUES.TailCatchRecovery)
	end
	if acro >= 110 then
		grant(Constants.TECHNIQUES.ChestVaultDisengage)
	end

	-- Philosophy lineage unlocks (reachable via non-lethal study OR consumption)
	local phil = profile.aspectPoints.Philosophy
	profile.literacyTier = EssenceCalculator.computeLiteracyTier(phil)
	if phil >= 80 then
		grant(Constants.TECHNIQUES.TreatyManipulation)
	end

	return newlyUnlocked
end

export type ConsumeResult = {
	essenceGained: number,
	newTier: EssenceTierInfo,
	tierIncreased: boolean,
	newlyUnlockedTechniques: { string },
	inheritedKingdomClaim: string?,
}

function EssenceCalculator.applyConsumption(
	profile: PlayerProfile,
	victimEssence: number,
	primaryAspect: AspectLineage,
	aspectYield: number,
	directTechniques: { string }?,
	royalKingdomClaim: string?,
	isPlayerVictim: boolean,
	lastKilledSameVictimTimestamp: number?,
	nowTimestamp: number?
): ConsumeResult
	local prevTier = EssenceCalculator.getTierInfo(profile.totalEssence)
	local gain = EssenceCalculator.computeEssenceGain(
		profile.totalEssence,
		victimEssence,
		isPlayerVictim,
		lastKilledSameVictimTimestamp,
		nowTimestamp
	)

	profile.totalEssence += gain
	profile.lifetimeMonkeysConsumed += 1

	if gain > 0 then
		if primaryAspect == "Martial" then
			profile.aspectPoints.Martial += aspectYield
		elseif primaryAspect == "Acrobatics" then
			profile.aspectPoints.Acrobatics += aspectYield
		elseif primaryAspect == "Philosophy" then
			profile.aspectPoints.Philosophy += aspectYield
		elseif primaryAspect == "Royalty" then
			profile.aspectPoints.Royalty += aspectYield
		end
	end

	local newlyUnlocked = EssenceCalculator.recomputeDerivedUnlocks(profile)

	if directTechniques and gain > 0 then
		for _, techId in directTechniques do
			if not profile.unlockedTechniques[techId] then
				profile.unlockedTechniques[techId] = true
				table.insert(newlyUnlocked, techId)
			end
		end
	end

	local claimed: string? = nil
	if royalKingdomClaim and gain > 0 then
		if not profile.claimedKingdoms[royalKingdomClaim] then
			profile.claimedKingdoms[royalKingdomClaim] = true
			claimed = royalKingdomClaim
		end
	end

	local newTier = EssenceCalculator.getTierInfo(profile.totalEssence)
	return {
		essenceGained = gain,
		newTier = newTier,
		tierIncreased = newTier.tier > prevTier.tier,
		newlyUnlockedTechniques = newlyUnlocked,
		inheritedKingdomClaim = claimed,
	}
end

function EssenceCalculator.applyNonLethalStudy(
	profile: PlayerProfile,
	philosophyGain: number
): (LiteracyTier, { string })
	profile.aspectPoints.Philosophy += math.max(0, philosophyGain)
	local unlocked = EssenceCalculator.recomputeDerivedUnlocks(profile)
	return profile.literacyTier, unlocked
end

return EssenceCalculator
