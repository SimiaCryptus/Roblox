--!strict

local SpeciesConfig = require("../Config/SpeciesConfig")
local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3
export type SpeciesDef = SpeciesConfig.SpeciesDef
export type PredatorKind = "Cat" | "Dog"

export type PredatorCombatState = {
	kind: PredatorKind,
	hp: number,
	maxHp: number,
	aggroRange: number,
	maxPreyAltitude: number,
	chaseSpeed: number,
	attackRange: number,
	maxVerticalReach: number,
	stunTimer: number,
	retreatTimer: number,
	retreatFrom: Vec3,
	pounceCooldown: number,
	pounceTimer: number,
}

export type SwipeResult = {
	hit: boolean,
	defeated: boolean,
	damage: number,
	knockbackDir: Vec3,
}

local CombatLogic = {}

CombatLogic.RACCOON_SWIPE_RANGE = 12.5
CombatLogic.RACCOON_SWIPE_DAMAGE = 35
CombatLogic.RACCOON_SWIPE_COOLDOWN = 0.55

function CombatLogic.newPredatorState(kind: PredatorKind): PredatorCombatState
	if kind == "Cat" then
		return {
			kind = "Cat",
			hp = 60,
			maxHp = 60,
			aggroRange = 68,
			maxPreyAltitude = 24,
			chaseSpeed = 35,
			attackRange = 5.2,
			maxVerticalReach = 4.4,
			stunTimer = 0,
			retreatTimer = 0,
			retreatFrom = Vec3.ZERO,
			pounceCooldown = 0,
			pounceTimer = 0,
		}
	else
		return {
			kind = "Dog",
			hp = 90,
			maxHp = 90,
			aggroRange = 80,
			maxPreyAltitude = 9.5,
			chaseSpeed = 42,
			attackRange = 5.6,
			maxVerticalReach = 3.8,
			stunTimer = 0,
			retreatTimer = 0,
			retreatFrom = Vec3.ZERO,
			pounceCooldown = 0,
			pounceTimer = 0,
		}
	end
end

function CombatLogic.stepTimers(state: PredatorCombatState, dt: number)
	local safeDt = math.max(0, dt)
	if state.stunTimer > 0 then
		state.stunTimer = math.max(0, state.stunTimer - safeDt)
	end
	if state.pounceCooldown > 0 then
		state.pounceCooldown = math.max(0, state.pounceCooldown - safeDt)
	end
	if state.pounceTimer > 0 then
		state.pounceTimer = math.max(0, state.pounceTimer - safeDt)
	end
	if state.retreatTimer > 0 then
		state.retreatTimer = math.max(0, state.retreatTimer - safeDt)
		if state.retreatTimer == 0 then
			state.hp = state.maxHp
		end
	end
end

function CombatLogic.canAttack(state: PredatorCombatState): boolean
	return state.stunTimer <= 0 and state.retreatTimer <= 0 and state.pounceCooldown <= 0
end

function CombatLogic.isWithinAttackReach(
	state: PredatorCombatState,
	predatorActualPos: Vec3,
	preyPos: Vec3
): boolean
	local dx = preyPos.x - predatorActualPos.x
	local dz = preyPos.z - predatorActualPos.z
	local horizDist = math.sqrt(dx * dx + dz * dz)
	local vertDist = math.abs(preyPos.y - predatorActualPos.y)
	return horizDist <= state.attackRange and vertDist <= state.maxVerticalReach
end

function CombatLogic.computePredatorKnockback(
	kind: PredatorKind,
	predatorPos: Vec3,
	preyPos: Vec3
): (Vec3, number, number)
	local away = Vec3.horizontal(Vec3.sub(preyPos, predatorPos))
	local dir = if Vec3.magnitudeSq(away) > 1e-4 then Vec3.unit(away) else Vec3.FORWARD

	if kind == "Cat" then
		-- Sharp ambush pounce knockback
		local vel = Vec3.add(Vec3.scale(dir, 36), Vec3.new(0, 20, 0))
		return vel, 18, 24
	else
		-- Heavy dog lunge knockback
		local vel = Vec3.add(Vec3.scale(dir, 44), Vec3.new(0, 24, 0))
		return vel, 24, 30
	end
end

function CombatLogic.applyRaccoonSwipe(
	attackerSpecies: SpeciesDef,
	attackerPos: Vec3,
	predatorPos: Vec3,
	predState: PredatorCombatState
): SwipeResult
	if not attackerSpecies.ground.canFightPredators then
		return {
			hit = false,
			defeated = false,
			damage = 0,
			knockbackDir = Vec3.ZERO,
		}
	end

	local dist = Vec3.distance(attackerPos, predatorPos)
	if dist > CombatLogic.RACCOON_SWIPE_RANGE then
		return {
			hit = false,
			defeated = false,
			damage = 0,
			knockbackDir = Vec3.ZERO,
		}
	end

	local away = Vec3.horizontal(Vec3.sub(predatorPos, attackerPos))
	local kbDir = if Vec3.magnitudeSq(away) > 1e-4 then Vec3.unit(away) else Vec3.FORWARD

	predState.hp = math.max(0, predState.hp - CombatLogic.RACCOON_SWIPE_DAMAGE)
	predState.stunTimer = 0.85
	predState.pounceCooldown = 1.8

	local defeated = false
	if predState.hp <= 0 then
		defeated = true
		predState.stunTimer = 0.25
		predState.retreatTimer = 8.5
		predState.retreatFrom = attackerPos
	end

	return {
		hit = true,
		defeated = defeated,
		damage = CombatLogic.RACCOON_SWIPE_DAMAGE,
		knockbackDir = kbDir,
	}
end

return CombatLogic
