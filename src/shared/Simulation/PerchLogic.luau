--!strict

local SpeciesConfig = require("../Config/SpeciesConfig")
local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3
export type SpeciesDef = SpeciesConfig.SpeciesDef

export type SurfaceKind = "Wire" | "Branch" | "Ledge" | "Ground"
export type LandingOutcome = "Perch" | "Walk" | "Bounce" | "Crash"

export type LandingEvaluation = {
	outcome: LandingOutcome,
	reason: string,
	speedRatio: number,
}

local PerchLogic = {}

-- Generous surface tolerances when flaring/landing so wire & branch perching feels crisp and intuitive
local SURFACE_TOLERANCE: { [SurfaceKind]: number } = {
	Wire = 1.05,
	Branch = 1.15,
	Ledge = 1.25,
	Ground = 1.40,
}

function PerchLogic.evaluateLanding(
	species: SpeciesDef,
	velocity: Vec3,
	feetExtended: boolean,
	surfaceKind: SurfaceKind,
	hasDeterrentSpikes: boolean
): LandingEvaluation
	local aero = species.aero
	if aero == nil then
		return {
			outcome = "Walk",
			reason = "Ground species",
			speedRatio = 0,
		}
	end

	if hasDeterrentSpikes then
		return {
			outcome = "Bounce",
			reason = "Anti-bird spikes block landing",
			speedRatio = 1.5,
		}
	end

	local isTreeBranch = (surfaceKind == "Branch")
	local speciesBranchMult = if isTreeBranch then aero.treePerchSpeedMultiplier else 1.0
	local tolerance = (SURFACE_TOLERANCE[surfaceKind] or 1.0) * speciesBranchMult
	local speed = Vec3.magnitude(velocity)
	local downwardSpeed = math.max(0, -velocity.y)
	local maxSafeSpeed = aero.safePerchSpeed * tolerance
	local maxSafeDown = aero.safePerchVerticalSpeed * tolerance
	local effectiveBonkThreshold = aero.bonkSpeedThreshold * math.max(1.0, speciesBranchMult)
	local speedRatio = speed / math.max(1, maxSafeSpeed)

	-- Ground landing is forgiving so beginners can walk and forage
	if surfaceKind == "Ground" then
		if speed <= maxSafeSpeed and downwardSpeed <= maxSafeDown then
			return {
				outcome = "Walk",
				reason = "Clean ground touchdown",
				speedRatio = speedRatio,
			}
		end
		if speed >= aero.bonkSpeedThreshold * 1.15 then
			return {
				outcome = "Crash",
				reason = "Hit ground too fast",
				speedRatio = speedRatio,
			}
		end
		return {
			outcome = "Bounce",
			reason = "Skidded on landing—flare to slow down",
			speedRatio = speedRatio,
		}
	end

	-- Crows reflexively extend talons onto tree branches even without holding Flare & Land!
	local effectiveFeet = feetExtended or (isTreeBranch and aero.autoTreeBranchGrip)

	-- Wires, branches, and ledges require extending feet and managing approach velocity
	if not effectiveFeet then
		if speed >= effectiveBonkThreshold then
			return {
				outcome = "Crash",
				reason = "Feet tucked—crashed into perch",
				speedRatio = speedRatio,
			}
		end
		return {
			outcome = "Bounce",
			reason = "Extend feet (E/Ctrl) before gripping a perch",
			speedRatio = speedRatio,
		}
	end

	if speed <= maxSafeSpeed and downwardSpeed <= maxSafeDown then
		return {
			outcome = "Perch",
			reason = `Clean perch on {surfaceKind}`,
			speedRatio = speedRatio,
		}
	end

	if speed >= effectiveBonkThreshold then
		return {
			outcome = "Crash",
			reason = `Too fast for {surfaceKind}—flare earlier`,
			speedRatio = speedRatio,
		}
	end

	return {
		outcome = "Bounce",
		reason = `Overshot {surfaceKind}—reduce horizontal speed`,
		speedRatio = speedRatio,
	}
end

function PerchLogic.getTakeoffImpulse(species: SpeciesDef, lookForward: Vec3): Vec3
	local horiz = Vec3.unit(Vec3.horizontal(lookForward))
	if Vec3.magnitudeSq(horiz) < 1e-4 then
		horiz = Vec3.FORWARD
	end
	-- Brisk forward-biased launch above stall speed along a gentle ~24 deg climb angle
	local forwardSpeed = species.ground.jumpSpeed * 1.30
	local upwardSpeed = species.ground.jumpSpeed * 0.60
	return Vec3.add(Vec3.scale(horiz, forwardSpeed), Vec3.new(0, upwardSpeed, 0))
end

return PerchLogic
