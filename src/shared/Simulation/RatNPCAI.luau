--!strict

local FoodConfig = require("../Config/FoodConfig")
local SpeciesConfig = require("../Config/SpeciesConfig")
local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3
export type FoodDef = FoodConfig.FoodDef
export type SpeciesId = SpeciesConfig.SpeciesId

export type RatMode = "Scurry" | "SeekFood" | "CarryingLoot" | "PanicFlee" | "Eaten"

export type RatAIState = {
	mode: RatMode,
	stealCooldown: number,
	carryTimer: number,
	panicTimer: number,
	respawnTimer: number,
	targetFoodUid: string?,
	carriedFoodUid: string?,
	carriedFoodName: string?,
}

export type FoodCandidate = {
	uid: string,
	pos: Vec3,
	foodDef: FoodDef,
	isCarried: boolean,
}

export type StepTimersResult = {
	respawned: boolean,
	dropExpiredFoodUid: string?,
}

export type HawkVisionParams = {
	fov: number,
	magnification: number,
	lookSensitivityScale: number,
}

local RatNPCAI = {}

RatNPCAI.SCURRY_SPEED = 17.5
RatNPCAI.SEEK_FOOD_SPEED = 21.5
RatNPCAI.CARRY_ESCAPE_SPEED = 20.0
RatNPCAI.PANIC_SPRINT_SPEED = 28.5

RatNPCAI.STEAL_DETECT_RADIUS = 64.0
RatNPCAI.STEAL_MAX_HEIGHT_ABOVE_RAT = 8.2
RatNPCAI.STEAL_GRAB_RADIUS = 4.4
RatNPCAI.MAX_CARRY_MASS = 0.75 -- Steals crumbs, fries, acorns, chips, hot dogs, keys, sandwiches; skips whole pizzas
RatNPCAI.STEAL_COOLDOWN = 8.5
RatNPCAI.MAX_CARRY_DURATION = 26.0
RatNPCAI.RESPAWN_DELAY = 14.0

RatNPCAI.HAWK_CATCH_RADIUS = 11.5
RatNPCAI.HAWK_EAT_RAT_POINTS = 140
RatNPCAI.HAWK_EAT_THIEF_BONUS = 55
RatNPCAI.HAWK_EAT_HUNGER = 45
RatNPCAI.HAWK_EAT_STAMINA = 30

RatNPCAI.RESTEAL_BONUS_POINTS = 65

RatNPCAI.HAWK_VISION_BASE_FOV = 70.0
RatNPCAI.HAWK_VISION_DEFAULT_FOV = 22.0
RatNPCAI.HAWK_VISION_MIN_FOV = 14.0
RatNPCAI.HAWK_VISION_MAX_FOV = 32.0
RatNPCAI.HAWK_PREY_SCAN_RADIUS = 620.0

function RatNPCAI.newState(initialStealDelay: number?): RatAIState
	return {
		mode = "Scurry",
		stealCooldown = initialStealDelay or 3.0,
		carryTimer = 0,
		panicTimer = 0,
		respawnTimer = 0,
		targetFoodUid = nil,
		carriedFoodUid = nil,
		carriedFoodName = nil,
	}
end

function RatNPCAI.canStealFood(foodDef: FoodDef): boolean
	return foodDef.mass <= RatNPCAI.MAX_CARRY_MASS
end

function RatNPCAI.pickBestStealableFood(ratPos: Vec3, candidates: { FoodCandidate }): string?
	local bestUid: string? = nil
	local bestScore = -math.huge

	for _, c in candidates do
		if not c.isCarried and RatNPCAI.canStealFood(c.foodDef) then
			local dy = c.pos.y - ratPos.y
			if dy >= -3.5 and dy <= RatNPCAI.STEAL_MAX_HEIGHT_ABOVE_RAT then
				local dx = c.pos.x - ratPos.x
				local dz = c.pos.z - ratPos.z
				local horizDist = math.sqrt(dx * dx + dz * dz)
				if horizDist <= RatNPCAI.STEAL_DETECT_RADIUS then
					-- Prefer close snacks and juicy high-point human foods!
					local utility = c.foodDef.theftPoints * 0.45 - horizDist
					if utility > bestScore then
						bestScore = utility
						bestUid = c.uid
					end
				end
			end
		end
	end

	return bestUid
end

function RatNPCAI.getMoveSpeed(state: RatAIState): number
	if state.mode == "Eaten" then
		return 0
	elseif state.mode == "PanicFlee" then
		return RatNPCAI.PANIC_SPRINT_SPEED
	elseif state.mode == "SeekFood" then
		return RatNPCAI.SEEK_FOOD_SPEED
	elseif state.mode == "CarryingLoot" then
		return RatNPCAI.CARRY_ESCAPE_SPEED
	end
	return RatNPCAI.SCURRY_SPEED
end

function RatNPCAI.onGrabbedFood(state: RatAIState, uid: string, displayName: string)
	state.mode = "CarryingLoot"
	state.targetFoodUid = nil
	state.carriedFoodUid = uid
	state.carriedFoodName = displayName
	state.carryTimer = RatNPCAI.MAX_CARRY_DURATION
end

function RatNPCAI.onFoodStolenBack(state: RatAIState)
	state.mode = "PanicFlee"
	state.panicTimer = 3.5
	state.stealCooldown = 10.5
	state.carryTimer = 0
	state.targetFoodUid = nil
	state.carriedFoodUid = nil
	state.carriedFoodName = nil
end

function RatNPCAI.onEatenByHawk(state: RatAIState): (number, string?)
	local droppedFood = state.carriedFoodUid
	local pts = RatNPCAI.HAWK_EAT_RAT_POINTS
	if droppedFood ~= nil then
		pts += RatNPCAI.HAWK_EAT_THIEF_BONUS
	end

	state.mode = "Eaten"
	state.respawnTimer = RatNPCAI.RESPAWN_DELAY
	state.carryTimer = 0
	state.panicTimer = 0
	state.targetFoodUid = nil
	state.carriedFoodUid = nil
	state.carriedFoodName = nil

	return pts, droppedFood
end

function RatNPCAI.stepTimers(state: RatAIState, dt: number): StepTimersResult
	local safeDt = math.max(0, dt)
	local respawned = false
	local dropExpiredFoodUid: string? = nil

	if state.mode == "Eaten" then
		state.respawnTimer = math.max(0, state.respawnTimer - safeDt)
		if state.respawnTimer == 0 then
			state.mode = "Scurry"
			state.stealCooldown = 4.0
			respawned = true
		end
		return {
			respawned = respawned,
			dropExpiredFoodUid = nil,
		}
	end

	if state.stealCooldown > 0 then
		state.stealCooldown = math.max(0, state.stealCooldown - safeDt)
	end

	if state.mode == "PanicFlee" then
		state.panicTimer = math.max(0, state.panicTimer - safeDt)
		if state.panicTimer == 0 then
			state.mode = "Scurry"
		end
	elseif state.mode == "CarryingLoot" then
		state.carryTimer = math.max(0, state.carryTimer - safeDt)
		if state.carryTimer == 0 then
			dropExpiredFoodUid = state.carriedFoodUid
			state.carriedFoodUid = nil
			state.carriedFoodName = nil
			state.mode = "Scurry"
			state.stealCooldown = RatNPCAI.STEAL_COOLDOWN
		end
	end

	return {
		respawned = false,
		dropExpiredFoodUid = dropExpiredFoodUid,
	}
end

function RatNPCAI.canUseHawkVision(speciesId: SpeciesId): boolean
	return speciesId == "Hawk"
end

function RatNPCAI.computeHawkVisionParams(requestedFov: number): HawkVisionParams
	local fov = math.clamp(requestedFov, RatNPCAI.HAWK_VISION_MIN_FOV, RatNPCAI.HAWK_VISION_MAX_FOV)
	local magnification = RatNPCAI.HAWK_VISION_BASE_FOV / fov
	local lookSensitivityScale = math.clamp(fov / RatNPCAI.HAWK_VISION_BASE_FOV, 0.20, 0.55)
	return {
		fov = fov,
		magnification = magnification,
		lookSensitivityScale = lookSensitivityScale,
	}
end

return RatNPCAI
