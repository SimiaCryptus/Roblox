--!strict

local Constants = require("./Constants")
local Types = require("./Types")

type LimbBudgetSummary = Types.LimbBudgetSummary
type LocomotionState = Types.LocomotionState

local LocomotionRules = {}

export type CarryMode = "None" | "SingleHand" | "TailDrag" | "WoodenLitter"

function LocomotionRules.canEnterState(
	targetState: LocomotionState,
	budget: LimbBudgetSummary,
	currentStamina: number,
	isStaggered: boolean
): boolean
	if isStaggered and targetState ~= "Staggered" then
		return false
	end

	if budget.forcesCartwheel then
		if
			targetState == "CartwheelBlitz"
			or targetState == "GroundedBipedal"
			or targetState == "AirborneLeap"
			or targetState == "Staggered"
		then
			return true
		end
		return false
	end

	if
		targetState == "GroundedBipedal"
		or targetState == "AirborneLeap"
		or targetState == "Staggered"
	then
		return true
	elseif targetState == "QuadrupedGallop" then
		return budget.freeHands >= 1 and budget.freeFeet == 2
	elseif targetState == "HandstandWalk" then
		return budget.armedFeet == 2 and budget.freeHands == 2
	elseif targetState == "CartwheelBlitz" then
		return currentStamina > 0
	elseif targetState == "SurfaceCling" then
		return budget.canFreeClimb or budget.canBladeAnchorClimb
	elseif targetState == "WallRun" then
		return (budget.canFreeClimb or budget.canBladeAnchorClimb) and currentStamina > 5
	elseif targetState == "BladeAnchorClimb" then
		return budget.canBladeAnchorClimb and currentStamina > 0
	elseif targetState == "BrachiationSwing" then
		return budget.canBrachiate
	elseif targetState == "TailHang" then
		return budget.canTailHang
	end

	return false
end

function LocomotionRules.computeMaxAllowedSpeed(
	state: LocomotionState,
	budget: LimbBudgetSummary,
	carryMode: CarryMode,
	hasApexSwingBoost: boolean?
): number
	local loco = Constants.LOCOMOTION
	local base = budget.groundSprintSpeed

	if state == "Staggered" then
		return 4
	elseif state == "CartwheelBlitz" then
		base = loco.CARTWHEEL_SPEED
	elseif state == "QuadrupedGallop" then
		base = budget.groundSprintSpeed * 1.15
	elseif state == "HandstandWalk" then
		base = loco.BASE_SPRINT_SPEED * 0.95
	elseif state == "SurfaceCling" then
		base = if budget.canFreeClimb then budget.freeClimbSpeed else budget.bladeAnchorClimbSpeed
	elseif state == "BladeAnchorClimb" then
		base = budget.bladeAnchorClimbSpeed
	elseif state == "WallRun" then
		base = math.max(budget.freeClimbSpeed, budget.bladeAnchorClimbSpeed) * 1.25
	elseif state == "BrachiationSwing" then
		local mult = if hasApexSwingBoost
			then loco.SWING_APEX_BOOST_ACROBAT
			else loco.SWING_APEX_BOOST_BASE
		base = budget.groundSprintSpeed * mult
	elseif state == "TailHang" then
		base = 6
	elseif state == "AirborneLeap" then
		local mult = if hasApexSwingBoost
			then loco.SWING_APEX_BOOST_ACROBAT
			else loco.SWING_APEX_BOOST_BASE
		base = math.max(budget.groundSprintSpeed, loco.CARTWHEEL_SPEED) * mult
	end

	if carryMode == "SingleHand" then
		base *= loco.SINGLE_CARRY_SPEED_MULTIPLIER
	elseif carryMode == "TailDrag" then
		base *= loco.TAIL_CARRY_SPEED_MULTIPLIER
	elseif carryMode == "WoodenLitter" then
		base *= loco.LITTER_CARRY_SPEED_MULTIPLIER
	end

	return base
end

function LocomotionRules.stepStamina(
	currentStamina: number,
	maxStamina: number,
	state: LocomotionState,
	dt: number,
	now: number,
	staminaLockedUntil: number
): (number, number)
	local loco = Constants.LOCOMOTION
	local combat = Constants.COMBAT
	local nextStamina = currentStamina
	local nextLock = staminaLockedUntil

	if state == "CartwheelBlitz" then
		nextStamina -= loco.CARTWHEEL_STAMINA_DRAIN_PER_SEC * dt
	elseif state == "WallRun" then
		nextStamina -= loco.WALL_RUN_STAMINA_DRAIN_PER_SEC * dt
	else
		if now >= staminaLockedUntil then
			local isClinging = (
				state == "SurfaceCling"
				or state == "BladeAnchorClimb"
				or state == "TailHang"
				or state == "BrachiationSwing"
			)
			local regen = if isClinging
				then combat.CLING_STAMINA_REGEN
				else combat.GROUND_STAMINA_REGEN
			nextStamina += regen * dt
		end
	end

	if nextStamina <= 0 then
		nextStamina = 0
		if now >= nextLock then
			nextLock = now + combat.STAMINA_LOCKOUT_SEC
		end
	end

	nextStamina = math.clamp(nextStamina, 0, maxStamina)
	return nextStamina, nextLock
end

function LocomotionRules.isVerticalGripState(state: LocomotionState): boolean
	return state == "SurfaceCling"
		or state == "WallRun"
		or state == "BladeAnchorClimb"
		or state == "BrachiationSwing"
		or state == "TailHang"
end

function LocomotionRules.computeLeapDistance(holdDurationSec: number, tierLeapStuds: number): number
	local loco = Constants.LOCOMOTION
	if holdDurationSec < loco.CHARGE_JUMP_HOLD_SEC then
		local t = math.clamp(holdDurationSec / loco.CHARGE_JUMP_HOLD_SEC, 0, 1)
		return loco.QUICK_JUMP_STUDS + (tierLeapStuds - loco.QUICK_JUMP_STUDS) * (t * 0.35)
	end
	return tierLeapStuds
end

return LocomotionRules
