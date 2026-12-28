--!strict

local WorldConfig = require("../Config/WorldConfig")

export type DistrictId = WorldConfig.DistrictId

export type HumanMind = {
	awareness: number, -- 0..100
	irritation: number, -- 0..100
	fear: number, -- 0..100
	lastOffenderSpecies: string?,
}

export type DistrictAttention = {
	district: DistrictId,
	score: number, -- 0..100
	tier: number, -- 0..5
	tierLabel: string,
	deterrentsActive: boolean,
	animalControlActive: boolean,
}

local AttentionLogic = {}

function AttentionLogic.newHumanMind(): HumanMind
	return {
		awareness = 0,
		irritation = 0,
		fear = 0,
		lastOffenderSpecies = nil,
	}
end

function AttentionLogic.applyStimulus(
	mind: HumanMind,
	awarenessDelta: number,
	irritationDelta: number,
	fearDelta: number,
	speciesId: string?
)
	mind.awareness = math.clamp(mind.awareness + awarenessDelta, 0, 100)
	mind.irritation = math.clamp(mind.irritation + irritationDelta, 0, 100)
	mind.fear = math.clamp(mind.fear + fearDelta, 0, 100)
	if speciesId ~= nil then
		mind.lastOffenderSpecies = speciesId
	end
end

function AttentionLogic.decayHumanMind(mind: HumanMind, dt: number)
	mind.awareness = math.max(0, mind.awareness - 6 * dt)
	mind.irritation = math.max(0, mind.irritation - 4 * dt)
	mind.fear = math.max(0, mind.fear - 10 * dt)
end

function AttentionLogic.getHumanAction(
	mind: HumanMind
): "Oblivious" | "Watch" | "Shoo" | "Chase" | "Flee"
	if mind.fear >= 65 then
		return "Flee"
	end
	if mind.irritation >= 60 then
		return "Chase"
	end
	if mind.irritation >= 25 then
		return "Shoo"
	end
	if mind.awareness >= 20 then
		return "Watch"
	end
	return "Oblivious"
end

function AttentionLogic.computeTier(score: number): (number, string)
	local clamped = math.clamp(score, 0, 100)
	local bestTier = 0
	local bestLabel = "Oblivious"
	for _, entry in WorldConfig.ATTENTION_TIERS do
		if clamped >= entry.minScore then
			bestTier = entry.tier
			bestLabel = entry.label
		end
	end
	return bestTier, bestLabel
end

function AttentionLogic.newDistrict(district: DistrictId): DistrictAttention
	return {
		district = district,
		score = 0,
		tier = 0,
		tierLabel = "Oblivious",
		deterrentsActive = false,
		animalControlActive = false,
	}
end

function AttentionLogic.addDistrictHeat(state: DistrictAttention, delta: number)
	state.score = math.clamp(state.score + delta, 0, 100)
	local tier, label = AttentionLogic.computeTier(state.score)
	state.tier = tier
	state.tierLabel = label
	state.animalControlActive = tier >= 3
	state.deterrentsActive = tier >= 4
end

function AttentionLogic.decayDistrictHeat(state: DistrictAttention, dt: number)
	local decayRate = if state.tier >= 4 then 1.2 else 2.0
	AttentionLogic.addDistrictHeat(state, -decayRate * dt)
end

return AttentionLogic
