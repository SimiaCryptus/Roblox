--!strict

local Constants = require("./Constants")
local Types = require("./Types")

type LimbLoadout = Types.LimbLoadout
type LimbBudgetSummary = Types.LimbBudgetSummary
type LimbSlot = Types.LimbSlot
type StanceId = Types.StanceId

local LimbBudget = {}

function LimbBudget.isWeaponAllowedInSlot(weaponId: string, slot: LimbSlot): boolean
	local def = Constants.WEAPONS[weaponId]
	if not def then
		return false
	end
	for _, allowed in def.allowedSlots do
		if allowed == slot then
			return true
		end
	end
	return false
end

function LimbBudget.sanitizeLoadout(
	loadout: LimbLoadout,
	ownedWeapons: { [string]: number }?
): LimbLoadout
	local usedCounts: { [string]: number } = {}
	local clean: LimbLoadout = {}

	local function tryEquip(slot: LimbSlot, weaponId: string?)
		if not weaponId then
			return
		end
		if not LimbBudget.isWeaponAllowedInSlot(weaponId, slot) then
			return
		end
		if ownedWeapons then
			local available = ownedWeapons[weaponId] or 0
			local used = usedCounts[weaponId] or 0
			if used >= available then
				return
			end
			usedCounts[weaponId] = used + 1
		end
		if slot == "RightHand" then
			clean.RightHand = weaponId
		elseif slot == "LeftHand" then
			clean.LeftHand = weaponId
		elseif slot == "RightFoot" then
			clean.RightFoot = weaponId
		elseif slot == "LeftFoot" then
			clean.LeftFoot = weaponId
		elseif slot == "Tail" then
			clean.Tail = weaponId
		elseif slot == "Mouth" then
			clean.Mouth = weaponId
		end
	end

	tryEquip("RightHand", loadout.RightHand)
	tryEquip("LeftHand", loadout.LeftHand)
	tryEquip("RightFoot", loadout.RightFoot)
	tryEquip("LeftFoot", loadout.LeftFoot)
	tryEquip("Tail", loadout.Tail)
	tryEquip("Mouth", loadout.Mouth)

	return clean
end

function LimbBudget.getWeaponInSlot(loadout: LimbLoadout, slot: LimbSlot): string?
	if slot == "RightHand" then
		return loadout.RightHand
	elseif slot == "LeftHand" then
		return loadout.LeftHand
	elseif slot == "RightFoot" then
		return loadout.RightFoot
	elseif slot == "LeftFoot" then
		return loadout.LeftFoot
	elseif slot == "Tail" then
		return loadout.Tail
	elseif slot == "Mouth" then
		return loadout.Mouth
	end
	return nil
end

function LimbBudget.classifyStance(
	armedHands: number,
	armedFeet: number,
	tailArmed: boolean,
	mouthArmed: boolean
): (StanceId, string)
	local armedLimbs = armedHands + armedFeet
	local totalWeapons = armedLimbs + (if tailArmed then 1 else 0) + (if mouthArmed then 1 else 0)

	if totalWeapons == 0 then
		return "UnarmedPrimate", Constants.TECHNIQUES.CanopyGuillotine
	end
	if armedLimbs == 4 and tailArmed and mouthArmed then
		return "HexWielder", Constants.TECHNIQUES.SixfoldBananaJudgment
	end
	if armedLimbs == 4 then
		return "QuadWielder", Constants.TECHNIQUES.MonkeyBlender
	end
	if tailArmed and armedLimbs >= 1 and armedLimbs <= 2 and not mouthArmed then
		return "TailbladeDuelist", Constants.TECHNIQUES.UnexpectedFifthSword
	end
	if armedLimbs == 2 and not tailArmed and not mouthArmed then
		return "DualWielder", Constants.TECHNIQUES.ScissorRiposte
	end
	if totalWeapons == 1 then
		return "SingleBladeAcrobat", Constants.TECHNIQUES.CanopyGuillotine
	end
	return "TriBladeHybrid", Constants.TECHNIQUES.MonkeyBlender
end

function LimbBudget.evaluate(
	loadout: LimbLoadout,
	unlockedTechniques: { [string]: boolean }?,
	agilityBonusSpeed: number?,
	coordinationTier: number?,
	armorClimbPenalty: number?
): LimbBudgetSummary
	local techniques = unlockedTechniques or {}
	local agiBonus = agilityBonusSpeed or 0
	local coord = coordinationTier or 1
	local armorPenalty = math.clamp(armorClimbPenalty or 0, 0, 0.5)

	local armedHands = (if loadout.RightHand then 1 else 0) + (if loadout.LeftHand then 1 else 0)
	local armedFeet = (if loadout.RightFoot then 1 else 0) + (if loadout.LeftFoot then 1 else 0)
	local armedLimbs = armedHands + armedFeet
	local freeHands = 2 - armedHands
	local freeFeet = 2 - armedFeet
	local freeLimbs = 4 - armedLimbs
	local tailArmed = loadout.Tail ~= nil
	local mouthArmed = loadout.Mouth ~= nil
	local totalWeapons = armedLimbs + (if tailArmed then 1 else 0) + (if mouthArmed then 1 else 0)

	local hookCount = 0
	local hookPairBonus = false
	for _, slot in Constants.LIMB_SLOTS do
		local wId = LimbBudget.getWeaponInSlot(loadout, slot)
		if wId then
			local def = Constants.WEAPONS[wId]
			if def and def.isHookCapable then
				hookCount += 1
			end
			if wId == "CurvedHookBlades" then
				hookPairBonus = true
			end
		end
	end
	local hasHookCapableWeapon = hookCount >= 2

	local stanceId, signatureMoveId =
		LimbBudget.classifyStance(armedHands, armedFeet, tailArmed, mouthArmed)

	local forcesCartwheel = (armedLimbs == 4 and mouthArmed)

	local loco = Constants.LOCOMOTION
	local groundSprintSpeed = loco.BASE_SPRINT_SPEED
			* (1 - loco.ARMED_FOOT_SPEED_PENALTY * armedFeet)
		+ agiBonus
	if forcesCartwheel then
		groundSprintSpeed = loco.CARTWHEEL_SPEED + agiBonus * 0.5
	end

	local canFreeClimb = (freeLimbs >= 2) and not forcesCartwheel
	local freeClimbSpeed = 0
	if canFreeClimb then
		local tailFree = if tailArmed then 0 else 1
		freeClimbSpeed = (
			loco.BASE_FREE_CLIMB_SPEED * (freeLimbs / 4) + (loco.TAIL_CLIMB_BONUS * tailFree)
		) * (1 - armorPenalty)
	end

	local hasBladeAnchorTech = techniques[Constants.TECHNIQUES.BladeAnchorClimbing] == true
	local canBladeAnchorClimb = hasBladeAnchorTech
		and armedLimbs >= 3
		and hasHookCapableWeapon
		and not forcesCartwheel

	local bladeAnchorClimbSpeed = 0
	if canBladeAnchorClimb then
		local hookMult = if hookPairBonus then 1.25 else 1.0
		bladeAnchorClimbSpeed = (
			loco.BASE_BLADE_ANCHOR_SPEED + loco.COORD_TIER_ANCHOR_BONUS * coord
		)
			* hookMult
			* (1 - armorPenalty)
	end

	local canTailHang = (not tailArmed) and not forcesCartwheel
	local canBrachiate = not forcesCartwheel
		and (freeHands >= 1 or not tailArmed or (canBladeAnchorClimb and hookPairBonus))

	local canCarryCorpseLitter = (freeHands >= 2) and not forcesCartwheel
	local canCarrySingleCorpse = (not forcesCartwheel) and (freeHands >= 1 or not tailArmed)
	local tailDragCorpseOnly = (freeHands == 0) and not tailArmed and not forcesCartwheel

	return {
		armedHands = armedHands,
		armedFeet = armedFeet,
		armedLimbs = armedLimbs,
		freeHands = freeHands,
		freeFeet = freeFeet,
		freeLimbs = freeLimbs,
		tailArmed = tailArmed,
		mouthArmed = mouthArmed,
		totalWeapons = totalWeapons,
		hasHookCapableWeapon = hasHookCapableWeapon,
		stanceId = stanceId,
		signatureMoveId = signatureMoveId,
		groundSprintSpeed = groundSprintSpeed,
		freeClimbSpeed = freeClimbSpeed,
		bladeAnchorClimbSpeed = bladeAnchorClimbSpeed,
		canFreeClimb = canFreeClimb,
		canBladeAnchorClimb = canBladeAnchorClimb,
		canBrachiate = canBrachiate,
		canTailHang = canTailHang,
		forcesCartwheel = forcesCartwheel,
		canCarrySingleCorpse = canCarrySingleCorpse,
		canCarryCorpseLitter = canCarryCorpseLitter,
		tailDragCorpseOnly = tailDragCorpseOnly,
	}
end

return LimbBudget
