--!strict

local Vec3 = require("./Vec3")
type Vec3 = Vec3.Vec3

export type TrampolineKind = "elastic_boost" | "vector_cannon" | "phase_flip" | "resonance_chain"

export type TrampolineSpec = {
	id: string,
	stage: number,
	kind: TrampolineKind,
	position: Vec3,
	size: Vec3,
	normal: Vec3, -- unit normal pointing in the primary launch direction
	tangentDirection: Vec3?, -- optional forward throw direction
	baseLaunchSpeed: number,
	maxLaunchSpeed: number,
	restitutionGain: number, -- nonlinear amplification of incoming impact speed
	restitutionExponent: number?, -- e.g. 1.25 superlinear impact response
	tangentBoostSpeed: number?,
	phaseDurationSec: number?, -- for "phase_flip": duration of inverted personal polarity
	mountedOnPlatformId: string?, -- optional moving platform attachment
	localOffset: Vec3?, -- offset from mounted platform center along platform basis
}

export type BounceContext = {
	incomingVelocity: Vec3,
	platformVelocity: Vec3,
	currentPolarity: number,
	currentComboCount: number,
	lastBounceTimeSec: number,
	lastTrampolineId: string?,
	nowSec: number,
}

export type BounceResult = {
	triggered: boolean,
	outgoingVelocity: Vec3,
	launchSpeedAlongNormal: number,
	newPolarity: number,
	phaseInvertedUntilSec: number?,
	newComboCount: number,
	comboMultiplier: number,
}

local Trampoline = {}

Trampoline.COOLDOWN_SAME_PAD_SEC = 0.22
Trampoline.RESONANCE_WINDOW_SEC = 5.0
Trampoline.MAX_RESONANCE_COMBO = 4

function Trampoline.computeResonanceMultiplier(comboCount: number): number
	local clamped = math.clamp(comboCount, 1, Trampoline.MAX_RESONANCE_COMBO)
	-- Nonlinear pogo chain curve: 1 -> 1.00x, 2 -> 1.28x, 3 -> 1.58x, 4 -> 1.90x
	if clamped <= 1 then
		return 1.0
	end
	return 1.0 + 0.27 * ((clamped - 1) ^ 1.09)
end

function Trampoline.evaluateBounce(spec: TrampolineSpec, ctx: BounceContext): BounceResult
	if
		ctx.lastTrampolineId == spec.id
		and (ctx.nowSec - ctx.lastBounceTimeSec) < Trampoline.COOLDOWN_SAME_PAD_SEC
	then
		return {
			triggered = false,
			outgoingVelocity = ctx.incomingVelocity,
			launchSpeedAlongNormal = 0,
			newPolarity = if ctx.currentPolarity < 0 then -1 else 1,
			phaseInvertedUntilSec = nil,
			newComboCount = ctx.currentComboCount,
			comboMultiplier = 1.0,
		}
	end

	local normal = Vec3.unitOr(spec.normal, Vec3.UP)
	local relVel = Vec3.sub(ctx.incomingVelocity, ctx.platformVelocity)
	local normalVel = Vec3.dot(relVel, normal)
	local impactSpeed = math.max(0, -normalVel)

	-- Supernonlinear restitution: falling faster onto the pad scales launch via power law
	local expPower = spec.restitutionExponent or 1.22
	local impactBonus = spec.restitutionGain * (impactSpeed ^ expPower)

	local newCombo = 1
	local comboMult = 1.0
	if spec.kind == "resonance_chain" then
		if
			ctx.currentComboCount >= 1
			and (ctx.nowSec - ctx.lastBounceTimeSec) <= Trampoline.RESONANCE_WINDOW_SEC
		then
			newCombo = math.min(ctx.currentComboCount + 1, Trampoline.MAX_RESONANCE_COMBO)
		else
			newCombo = 1
		end
		comboMult = Trampoline.computeResonanceMultiplier(newCombo)
	end

	local rawLaunch = (spec.baseLaunchSpeed + impactBonus) * comboMult
	local launchSpeed = math.clamp(rawLaunch, spec.baseLaunchSpeed, spec.maxLaunchSpeed * comboMult)

	-- Preserve planar momentum orthogonal to normal (slightly damped for crisp aim control)
	local planarVel = Vec3.scale(Vec3.projectOnPlane(relVel, normal), 0.72)
	local launchVec = Vec3.add(planarVel, Vec3.scale(normal, launchSpeed))

	if spec.tangentBoostSpeed and spec.tangentBoostSpeed > 0 and spec.tangentDirection then
		local tangentUnit =
			Vec3.unitOr(Vec3.projectOnPlane(spec.tangentDirection, normal), Vec3.FORWARD)
		-- Ensure tangent throw sets at least tangentBoostSpeed along tangentUnit
		local existingAlongTangent = Vec3.dot(launchVec, tangentUnit)
		if existingAlongTangent < spec.tangentBoostSpeed then
			launchVec = Vec3.add(
				launchVec,
				Vec3.scale(tangentUnit, spec.tangentBoostSpeed - existingAlongTangent)
			)
		end
	end

	-- Add partial inherited platform velocity so moving trampolines fling naturally
	local outgoing = Vec3.add(launchVec, Vec3.scale(ctx.platformVelocity, 0.55))

	local newPol = if ctx.currentPolarity < 0 then -1 else 1
	local invertedUntil: number? = nil
	if spec.kind == "phase_flip" then
		newPol = -newPol
		if newPol < 0 then
			invertedUntil = ctx.nowSec + (spec.phaseDurationSec or 10.5)
		end
	end

	return {
		triggered = true,
		outgoingVelocity = outgoing,
		launchSpeedAlongNormal = launchSpeed,
		newPolarity = newPol,
		phaseInvertedUntilSec = invertedUntil,
		newComboCount = newCombo,
		comboMultiplier = comboMult,
	}
end

return Trampoline
