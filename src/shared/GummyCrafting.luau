--!strict

local GummyCatalog = require("./GummyCatalog")

export type TimingGrade = "Perfect" | "Great" | "Good" | "Miss"

export type CraftInput = {
	flavorId: string,
	moldId: string,
	coatingId: string,
	grades: { TimingGrade },
	precisionLevel: number,
	chillerLevel: number,
	rebirths: number,
	codexCount: number,
	isSugarRush: boolean,
	hasLuckBuff: boolean,
	hasValueBuff: boolean,
	nextId: number,
}

export type GummyItem = {
	id: number,
	displayName: string,
	flavorId: string,
	moldId: string,
	coatingId: string,
	rarityId: string,
	mutationId: string?,
	recipeId: string?,
	weightGrams: number,
	sizeLabel: string,
	sizeMultiplier: number,
	qualityScore: number,
	value: number,
	favorite: boolean,
	craftedAt: number,
}

export type RandomFn = () -> number

local GummyCrafting = {}

local GRADE_POINTS: { [TimingGrade]: number } = {
	Perfect = 32,
	Great = 22,
	Good = 13,
	Miss = 4,
}

function GummyCrafting.gradeFromAccuracy(
	distanceFromCenter: number,
	precisionLevel: number
): TimingGrade
	local d = math.abs(distanceFromCenter)
	local bonus = math.clamp(precisionLevel, 0, 6) * 0.015
	if d <= 0.09 + bonus then
		return "Perfect"
	elseif d <= 0.2 + bonus then
		return "Great"
	elseif d <= 0.34 + bonus then
		return "Good"
	else
		return "Miss"
	end
end

function GummyCrafting.evaluateQualityScore(
	grades: { TimingGrade },
	precisionLevel: number,
	coatingLuckBonus: number,
	isSugarRush: boolean,
	hasLuckBuff: boolean,
	rng: RandomFn
): number
	local total = 0
	local perfectStreak = 0
	local maxStreak = 0

	-- Clamp to 3 stages so clients cannot inflate score with extra grades
	local stageCount = math.min(#grades, 3)
	for i = 1, stageCount do
		local grade = grades[i]
		local pts = GRADE_POINTS[grade] or GRADE_POINTS.Miss
		total += pts
		if grade == "Perfect" then
			perfectStreak += 1
			if perfectStreak > maxStreak then
				maxStreak = perfectStreak
			end
		else
			perfectStreak = 0
		end
	end

	-- Streak bonus rewards rhythmic mastery
	if maxStreak == 2 then
		total += 10
	elseif maxStreak >= 3 then
		total += 22
	end

	total += math.clamp(precisionLevel, 0, 6) * 3.5
	total += coatingLuckBonus * 30
	if isSugarRush then
		total += 14
	end
	if hasLuckBuff then
		total += 10
	end

	-- Small playful variance (0..12) so great runs can spike Mythic/Transcendent
	total += rng() * 12

	return math.floor(total + 0.5)
end

function GummyCrafting.rarityForScore(score: number): GummyCatalog.RarityDef
	local chosen = GummyCatalog.RARITIES[1]
	for _, rarity in GummyCatalog.RARITIES do
		if score >= rarity.minScore then
			chosen = rarity
		end
	end
	return chosen
end

function GummyCrafting.rollSize(rng: RandomFn, luckFactor: number): (number, string, number)
	local roll = rng() + luckFactor * 0.08
	if roll >= 0.97 then
		return math.floor(240 + rng() * 120), "COLOSSAL", 2.35
	elseif roll >= 0.86 then
		return math.floor(110 + rng() * 65), "Jumbo", 1.55
	elseif roll >= 0.62 then
		return math.floor(55 + rng() * 35), "Plump", 1.2
	elseif roll >= 0.18 then
		return math.floor(22 + rng() * 25), "Regular", 1.0
	else
		return math.floor(9 + rng() * 11), "Mini", 0.9
	end
end

function GummyCrafting.rollMutation(
	rng: RandomFn,
	luckMultiplier: number
): GummyCatalog.MutationDef?
	-- Check rarest mutation first so lucky rolls shine
	for i = #GummyCatalog.MUTATIONS, 1, -1 do
		local mut = GummyCatalog.MUTATIONS[i]
		local effectiveChance = math.min(0.65, mut.chance * luckMultiplier)
		if rng() < effectiveChance then
			return mut
		end
	end
	return nil
end

function GummyCrafting.craftOne(
	input: CraftInput,
	nowTimestamp: number,
	rngOverride: RandomFn?
): GummyItem?
	local flavor = GummyCatalog.getFlavor(input.flavorId)
	local mold = GummyCatalog.getMold(input.moldId)
	local coating = GummyCatalog.getCoating(input.coatingId)
	if not flavor or not mold or not coating then
		return nil
	end

	local rng: RandomFn = rngOverride or function(): number
		return math.random()
	end

	local qualityScore = GummyCrafting.evaluateQualityScore(
		input.grades,
		input.precisionLevel,
		coating.luckBonus,
		input.isSugarRush,
		input.hasLuckBuff,
		rng
	)

	local rarity = GummyCrafting.rarityForScore(qualityScore)

	local luckMultiplier = 1.0 + math.clamp(input.precisionLevel, 0, 6) * 0.12 + coating.luckBonus
	if input.isSugarRush then
		luckMultiplier *= 2.5
	end
	if input.hasLuckBuff then
		luckMultiplier *= 1.35
	end

	local mutation = GummyCrafting.rollMutation(rng, luckMultiplier)
	local weightGrams, sizeLabel, sizeMultiplier = GummyCrafting.rollSize(rng, luckMultiplier - 1.0)
	local recipe = GummyCatalog.getSecretRecipe(flavor.id, mold.id, coating.id)

	local value = flavor.baseValue
		* mold.valueMultiplier
		* coating.valueMultiplier
		* rarity.valueMultiplier
		* sizeMultiplier
	if mutation then
		value *= mutation.valueMultiplier
	end
	if recipe then
		value *= recipe.bonusMultiplier
	end

	-- Progression & active bonuses
	local chillerBonus = 1.0 + math.clamp(input.chillerLevel, 0, 6) * 0.15
	local rebirthBonus = 1.0
		+ math.max(0, input.rebirths) * GummyCatalog.REBIRTH_VALUE_BONUS_PER_LEVEL
	local codexBonus = 1.0 + math.max(0, input.codexCount) * 0.05
	value = value * chillerBonus * rebirthBonus * codexBonus

	if input.isSugarRush then
		value *= 2.0
	end
	if input.hasValueBuff then
		value *= 1.35
	end

	local finalValue = math.max(1, math.floor(value + 0.5))

	local baseName = if recipe then recipe.name else `{flavor.name} {mold.name}`
	local prefixParts: { string } = {}
	if sizeLabel == "COLOSSAL" or sizeLabel == "Jumbo" then
		table.insert(prefixParts, sizeLabel)
	end
	if mutation then
		table.insert(prefixParts, mutation.name)
	end
	if not recipe and coating.id ~= "none" then
		table.insert(prefixParts, coating.name)
	end

	local displayName = if #prefixParts > 0
		then `{table.concat(prefixParts, " ")} {baseName}`
		else baseName

	return {
		id = input.nextId,
		displayName = displayName,
		flavorId = flavor.id,
		moldId = mold.id,
		coatingId = coating.id,
		rarityId = rarity.id,
		mutationId = if mutation then mutation.id else nil,
		recipeId = if recipe then recipe.id else nil,
		weightGrams = weightGrams,
		sizeLabel = sizeLabel,
		sizeMultiplier = sizeMultiplier,
		qualityScore = qualityScore,
		value = finalValue,
		favorite = false,
		craftedAt = nowTimestamp,
	}
end

return GummyCrafting
