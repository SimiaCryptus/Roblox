--!strict

local GyroidConfig = require("./GyroidConfig")
local GyroidField = require("./GyroidField")
local SurfaceController = require("./SurfaceController")
local Types = require("./Types")
local Vec3 = require("./Vec3")

type Vec3 = Types.Vec3
type FieldParams = Types.FieldParams
type CoinNode = Types.CoinNode
type BoostPad = Types.BoostPad
type ParticipantState = Types.ParticipantState

local MomentumRules = {}

function MomentumRules.multiplierForStreak(streakCount: number): number
	local progress = math.clamp(streakCount / math.max(1, GyroidConfig.MaxStreakCoins), 0, 1)
	local mult = 1.0 + (GyroidConfig.MaxMultiplier - 1.0) * progress
	-- Round to 2 decimal places for clean HUD & deterministic tests
	return math.floor(mult * 100 + 0.5) / 100
end

function MomentumRules.speedBonusForStreak(streakCount: number): number
	local progress = math.clamp(streakCount / math.max(1, GyroidConfig.MaxStreakCoins), 0, 1)
	return GyroidConfig.MaxStreakSpeedBonus * progress
end

function MomentumRules.syncMotionBonuses(participant: ParticipantState)
	participant.multiplier = MomentumRules.multiplierForStreak(participant.streakCount)
	participant.motion.speedCapBonus = MomentumRules.speedBonusForStreak(participant.streakCount)
end

-- Steps coin streak decay (decaying faster if the player stalls below LowSpeedDecayThreshold)
function MomentumRules.stepParticipantTimers(participant: ParticipantState, dt: number)
	if participant.tagImmunityTimer > 0 then
		participant.tagImmunityTimer = math.max(0, participant.tagImmunityTimer - dt)
	end
	if participant.boostPadCooldown > 0 then
		participant.boostPadCooldown = math.max(0, participant.boostPadCooldown - dt)
	end

	if participant.streakCount > 0 then
		local speed = Vec3.mag(participant.motion.vel)
		local decayRate = 1.0
		if speed < GyroidConfig.LowSpeedDecayThreshold then
			decayRate += GyroidConfig.LowSpeedExtraDecayRate
		end
		participant.streakTimer -= dt * decayRate
		if participant.streakTimer <= 0 then
			participant.streakCount = 0
			participant.streakTimer = 0
			participant.jackpot = 0
			MomentumRules.syncMotionBonuses(participant)
		end
	end
end

function MomentumRules.stepCoinRespawns(coins: { CoinNode }, dt: number): { number }
	local respawnedIds: { number } = {}
	for _, coin in coins do
		if not coin.active then
			coin.respawnTimer -= dt
			if coin.respawnTimer <= 0 then
				coin.active = true
				coin.respawnTimer = 0
				table.insert(respawnedIds, coin.id)
			end
		end
	end
	return respawnedIds
end

-- Checks and applies coin pickups for a participant using 3-torus minimum-image distance.
-- Returns the list of collected coin IDs on this tick.
function MomentumRules.collectNearbyCoins(
	participant: ParticipantState,
	coins: { CoinNode },
	torusSize: number
): { number }
	local collected: { number } = {}
	local playerCenter =
		Vec3.addScaled(participant.motion.pos, participant.motion.frame.up, GyroidConfig.HipHeight)
	local radiusSq = GyroidConfig.CoinPickupRadius * GyroidConfig.CoinPickupRadius

	for _, coin in coins do
		if coin.active then
			local coinCenter = Vec3.addScaled(coin.pos, coin.up, GyroidConfig.CoinHoverHeight)
			if GyroidField.torusDistanceSq(playerCenter, coinCenter, torusSize) <= radiusSq then
				coin.active = false
				coin.respawnTimer = GyroidConfig.CoinRespawnSeconds
				table.insert(collected, coin.id)

				participant.streakCount += 1
				participant.streakTimer = GyroidConfig.StreakTimeoutSeconds
				MomentumRules.syncMotionBonuses(participant)

				-- Runners score permanent coin points + build active stealable jackpot;
				-- Chasers can also grab coins for speed streak to hunt faster without passive coin score!
				if participant.role == "Runner" then
					local earned =
						math.floor(GyroidConfig.CoinBasePoints * participant.multiplier + 0.5)
					local jackpotAdd =
						math.floor(GyroidConfig.CoinJackpotShare * participant.multiplier + 0.5)
					participant.score += earned
					participant.jackpot += jackpotAdd
				end
			end
		end
	end

	return collected
end

-- Checks and triggers tangent boost pads for a participant. Returns triggered pad ID or nil.
function MomentumRules.checkBoostPads(
	participant: ParticipantState,
	boostPads: { BoostPad },
	params: FieldParams
): number?
	if participant.boostPadCooldown > 0 then
		return nil
	end

	local playerPos = participant.motion.pos
	for _, pad in boostPads do
		local rSq = pad.radius * pad.radius
		if GyroidField.torusDistanceSq(playerPos, pad.pos, params.torusSize) <= rSq then
			-- Verify player is on the same side of the manifold (normals aligned, not upside-down behind an arch)
			if Vec3.dot(participant.motion.frame.up, pad.up) > 0.25 then
				SurfaceController.applyBoost(
					participant.motion,
					pad.forward,
					pad.boostSpeed,
					GyroidConfig.BoostDuration
				)
				participant.boostPadCooldown = 0.45
				if participant.streakCount > 0 then
					participant.streakTimer = GyroidConfig.StreakTimeoutSeconds
				end
				return pad.id
			end
		end
	end

	return nil
end

return MomentumRules
