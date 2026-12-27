--!strict

local Constants = require("./Constants")
local Types = require("./Types")

type OfferingKind = Types.OfferingKind
type PlayerProfile = Types.PlayerProfile
type TerminalReceipt = Types.TerminalReceipt
type WorldEpoch = Types.WorldEpoch

local MerchantEconomy = {}

export type EconomyDirectorState = {
	epoch: WorldEpoch,
	deliveryTimestamps: { number },
	activeTreatyCount: number,
	swordOfKingsHolderId: string?,
	swordOfKingsAvailableInShop: boolean,
	bountyTargetId: string?,
}

function MerchantEconomy.createDirectorState(): EconomyDirectorState
	return {
		epoch = "StandardHarvest",
		deliveryTimestamps = {},
		activeTreatyCount = 0,
		swordOfKingsHolderId = nil,
		swordOfKingsAvailableInShop = false,
		bountyTargetId = nil,
	}
end

function MerchantEconomy.evaluateOffering(
	offering: OfferingKind,
	epoch: WorldEpoch,
	customCreditValue: number?,
	isBountyVictim: boolean?
): TerminalReceipt
	if offering == "Fruit" or offering == "PolishedStone" or offering == "WoodenSculpture" then
		return {
			accepted = false,
			code = "OFFERING_REJECTED",
			creditsAwarded = 0,
			bananasAwarded = 0,
			terminalMessage = "OFFERING REJECTED. AGRICULTURAL VALUE: ZERO. PLEASE DEPOSIT LIVESTOCK CARCASS.",
			triggersCultPanic = true,
		}
	end

	if epoch == "BananaWars" then
		if offering == "BananaBunch" then
			local amount = math.max(1, customCreditValue or 1)
			return {
				accepted = true,
				code = "BANANA_ACCEPTED",
				creditsAwarded = 0,
				bananasAwarded = amount,
				terminalMessage = `INVENTORY RECEIVED: {amount} BANANA BUNCH. PRODUCTION IS SATISFACTORY.`,
				triggersCultPanic = false,
			}
		end
		return {
			accepted = false,
			code = "DIRECTIVE_CHANGED",
			creditsAwarded = 0,
			bananasAwarded = 0,
			terminalMessage = "ERROR: MONKEY MEAT DIRECTIVE SUSPENDED. PRIMARY OBJECTIVE: GROW BANANAS.",
			triggersCultPanic = false,
		}
	end

	if offering == "BananaBunch" then
		return {
			accepted = false,
			code = "FRUIT_NOT_MEAT",
			creditsAwarded = 0,
			bananasAwarded = 0,
			terminalMessage = "PROPOSAL REJECTED. FRUIT IS NOT MONKEY MEAT.",
			triggersCultPanic = true,
		}
	end

	local baseCredits = customCreditValue or 1
	if not customCreditValue then
		if offering == "EliteCarcass" then
			baseCredits = 2
		elseif offering == "RoyalCarcass" then
			baseCredits = 5
		end
	end

	if isBountyVictim then
		baseCredits *= Constants.ECONOMY.BOUNTY_CREDIT_MULTIPLIER
	end

	return {
		accepted = true,
		code = "CARCASS_ACCEPTED",
		creditsAwarded = baseCredits,
		bananasAwarded = 0,
		terminalMessage = `INVENTORY RECEIVED: 1 MONKEY (VALUE: {baseCredits}). NET AGRICULTURAL OUTPUT: POSITIVE.`,
		triggersCultPanic = false,
	}
end

function MerchantEconomy.recordDelivery(
	director: EconomyDirectorState,
	profile: PlayerProfile,
	receipt: TerminalReceipt,
	now: number
)
	if not receipt.accepted then
		return
	end
	if receipt.creditsAwarded > 0 then
		profile.corpseCredits += receipt.creditsAwarded
		profile.lifetimeMonkeysSupplied += receipt.creditsAwarded
		table.insert(director.deliveryTimestamps, now)
	end
	if receipt.bananasAwarded > 0 then
		profile.bananaCredits += receipt.bananasAwarded
	end
end

function MerchantEconomy.countRecentDeliveries(director: EconomyDirectorState, now: number): number
	local cutoff = now - Constants.ECONOMY.ROLLING_WINDOW_SEC
	local kept: { number } = {}
	for _, ts in director.deliveryTimestamps do
		if ts >= cutoff then
			table.insert(kept, ts)
		end
	end
	director.deliveryTimestamps = kept
	return #kept
end

export type PeaceEvaluation = {
	recentDeliveries: number,
	quotaRatio: number,
	isPeaceCrisis: boolean,
	mintedSwordOfKings: boolean,
	statusReport: string,
}

function MerchantEconomy.evaluatePeaceState(
	director: EconomyDirectorState,
	now: number,
	topEssenceCandidateId: string?
): PeaceEvaluation
	local recent = MerchantEconomy.countRecentDeliveries(director, now)
	local quota = Constants.ECONOMY.TARGET_CARCASS_QUOTA_5MIN
	local ratio = recent / quota

	if director.epoch == "BananaWars" or director.epoch == "GrandAllianceSiege" then
		return {
			recentDeliveries = recent,
			quotaRatio = ratio,
			isPeaceCrisis = false,
			mintedSwordOfKings = false,
			statusReport = `EPOCH ACTIVE: {director.epoch}`,
		}
	end

	local crisis = (ratio < Constants.ECONOMY.PEACE_CRISIS_RATIO)
		or (director.activeTreatyCount >= 2)
	local minted = false

	if crisis then
		director.epoch = "PeaceCrisis"
		if director.swordOfKingsHolderId == nil and not director.swordOfKingsAvailableInShop then
			director.swordOfKingsAvailableInShop = true
			minted = true
		end
		if topEssenceCandidateId then
			director.bountyTargetId = topEssenceCandidateId
		end
		return {
			recentDeliveries = recent,
			quotaRatio = ratio,
			isPeaceCrisis = true,
			mintedSwordOfKings = minted,
			statusReport = "ALERT: SUPPLY CHAIN EFFICIENCY DECLINED. MARKETING INITIATIVE: THE SWORD OF KINGS AVAILABLE.",
		}
	end

	if ratio >= Constants.ECONOMY.NORMAL_THRESHOLD_RATIO then
		director.epoch = "StandardHarvest"
		director.bountyTargetId = nil
	end

	return {
		recentDeliveries = recent,
		quotaRatio = ratio,
		isPeaceCrisis = false,
		mintedSwordOfKings = false,
		statusReport = "UNEXPECTED IMPROVEMENT IN SUPPLY CHAIN EFFICIENCY. PRODUCTION SATISFACTORY.",
	}
end

export type PurchaseResult = {
	ok: boolean,
	reason: string,
	itemId: string,
	shatteredPeaceTreaties: boolean,
	triggeredGrandAllianceSiege: boolean,
}

function MerchantEconomy.purchaseItem(
	director: EconomyDirectorState,
	profile: PlayerProfile,
	buyerId: string,
	itemId: string
): PurchaseResult
	local weapon = Constants.WEAPONS[itemId]
	local gear = Constants.GEAR[itemId]

	if not weapon and not gear then
		return {
			ok = false,
			reason = "UNKNOWN_PRODUCT",
			itemId = itemId,
			shatteredPeaceTreaties = false,
			triggeredGrandAllianceSiege = false,
		}
	end

	local isBananaEra = (director.epoch == "BananaWars")

	if weapon then
		if weapon.category == "Scavenged" then
			return {
				ok = false,
				reason = "NOT_MANUFACTURED_BY_FACILITY",
				itemId = itemId,
				shatteredPeaceTreaties = false,
				triggeredGrandAllianceSiege = false,
			}
		end
		if weapon.category == "BananaEra" and not isBananaEra then
			return {
				ok = false,
				reason = "REQUIRES_BANANA_DIRECTIVE",
				itemId = itemId,
				shatteredPeaceTreaties = false,
				triggeredGrandAllianceSiege = false,
			}
		end
		if weapon.serverUnique then
			if director.swordOfKingsHolderId ~= nil or not director.swordOfKingsAvailableInShop then
				return {
					ok = false,
					reason = "UNIQUE_PRODUCT_OUT_OF_STOCK",
					itemId = itemId,
					shatteredPeaceTreaties = false,
					triggeredGrandAllianceSiege = false,
				}
			end
		end

		if isBananaEra then
			if profile.bananaCredits < weapon.priceBananas then
				return {
					ok = false,
					reason = "INSUFFICIENT_BANANAS",
					itemId = itemId,
					shatteredPeaceTreaties = false,
					triggeredGrandAllianceSiege = false,
				}
			end
			profile.bananaCredits -= weapon.priceBananas
		else
			if itemId == "MonkeyKingsSword" then
				if
					profile.corpseCredits < weapon.priceMonkeys
					and profile.lifetimeMonkeysSupplied
						< Constants.ECONOMY.SUPREME_SUPPLIER_GOAL
				then
					return {
						ok = false,
						reason = "INSUFFICIENT_MONKEY_QUOTA",
						itemId = itemId,
						shatteredPeaceTreaties = false,
						triggeredGrandAllianceSiege = false,
					}
				end
				if profile.corpseCredits >= weapon.priceMonkeys then
					profile.corpseCredits -= weapon.priceMonkeys
				end
			else
				if profile.corpseCredits < weapon.priceMonkeys then
					return {
						ok = false,
						reason = "INSUFFICIENT_MONKEYS",
						itemId = itemId,
						shatteredPeaceTreaties = false,
						triggeredGrandAllianceSiege = false,
					}
				end
				profile.corpseCredits -= weapon.priceMonkeys
			end
		end

		profile.ownedWeapons[itemId] = (profile.ownedWeapons[itemId] or 0) + 1

		local shattered = false
		local triggeredSiege = false
		if weapon.serverUnique then
			director.swordOfKingsHolderId = buyerId
			director.swordOfKingsAvailableInShop = false
			if director.activeTreatyCount > 0 then
				director.activeTreatyCount = 0
				shattered = true
			else
				shattered = true
			end
			director.epoch = "StandardHarvest"
		end

		if itemId == "MonkeyKingsSword" then
			director.epoch = "GrandAllianceSiege"
			triggeredSiege = true
		end

		return {
			ok = true,
			reason = "TRANSACTION_APPROVED",
			itemId = itemId,
			shatteredPeaceTreaties = shattered,
			triggeredGrandAllianceSiege = triggeredSiege,
		}
	end

	-- Gear purchase
	local gearDef = gear :: Types.GearDef
	if profile.ownedGear[itemId] and gearDef.slot ~= "Deployable" then
		return {
			ok = false,
			reason = "ALREADY_OWNED",
			itemId = itemId,
			shatteredPeaceTreaties = false,
			triggeredGrandAllianceSiege = false,
		}
	end

	if isBananaEra then
		if profile.bananaCredits < gearDef.priceBananas then
			return {
				ok = false,
				reason = "INSUFFICIENT_BANANAS",
				itemId = itemId,
				shatteredPeaceTreaties = false,
				triggeredGrandAllianceSiege = false,
			}
		end
		profile.bananaCredits -= gearDef.priceBananas
	else
		if profile.corpseCredits < gearDef.priceMonkeys then
			return {
				ok = false,
				reason = "INSUFFICIENT_MONKEYS",
				itemId = itemId,
				shatteredPeaceTreaties = false,
				triggeredGrandAllianceSiege = false,
			}
		end
		profile.corpseCredits -= gearDef.priceMonkeys
	end

	profile.ownedGear[itemId] = true
	if gearDef.slot == "Torso" and not profile.equippedArmor then
		profile.equippedArmor = itemId
	elseif gearDef.slot == "Head" and not profile.equippedCrown then
		profile.equippedCrown = itemId
	end

	return {
		ok = true,
		reason = "TRANSACTION_APPROVED",
		itemId = itemId,
		shatteredPeaceTreaties = false,
		triggeredGrandAllianceSiege = false,
	}
end

function MerchantEconomy.dropSwordOfKings(director: EconomyDirectorState, holderId: string): boolean
	if director.swordOfKingsHolderId == holderId then
		director.swordOfKingsHolderId = nil
		director.swordOfKingsAvailableInShop = true
		return true
	end
	return false
end

function MerchantEconomy.activateBananaDirective(
	director: EconomyDirectorState,
	literacyTier: Types.LiteracyTier
): (boolean, string)
	if literacyTier < 2 then
		return false, "ERROR: ADMINISTRATIVE TERMINAL REQUIRES LITERACY TIER 2."
	end
	director.epoch = "BananaWars"
	director.activeTreatyCount = 0
	director.bountyTargetId = nil
	return true, "NEW ADMINISTRATOR RECOGNIZED. OBJECTIVE ACCEPTED: GROW BANANAS."
end

return MerchantEconomy
