--!strict

local FoodConfig = require("../Config/FoodConfig")
local SpeciesConfig = require("../Config/SpeciesConfig")

export type FoodDef = FoodConfig.FoodDef
export type SpeciesDef = SpeciesConfig.SpeciesDef

export type LiftEvaluation = {
	canLift: boolean,
	totalCapacity: number,
	requiredMass: number,
	loadRatio: number, -- > 1.0 means too heavy to lift off
	massPerCarrier: number,
	speedMultiplier: number,
}

local CarryLogic = {}

function CarryLogic.evaluateCooperativeLift(item: FoodDef, carriers: { SpeciesDef }): LiftEvaluation
	local count = #carriers
	if count == 0 then
		return {
			canLift = false,
			totalCapacity = 0,
			requiredMass = item.mass,
			loadRatio = math.huge,
			massPerCarrier = item.mass,
			speedMultiplier = 0,
		}
	end

	local totalCap = 0
	for _, sp in carriers do
		totalCap += sp.carryCapacity
	end

	local loadRatio = item.mass / math.max(0.01, totalCap)
	local canLift = loadRatio <= 1.0
	local massPerCarrier = item.mass / count

	-- Speed degrades smoothly as payload approaches 100% capacity
	local speedMultiplier = if canLift
		then math.clamp(1.0 - loadRatio * 0.35, 0.55, 1.0)
		else math.clamp(0.35 / loadRatio, 0.1, 0.35)

	return {
		canLift = canLift,
		totalCapacity = totalCap,
		requiredMass = item.mass,
		loadRatio = loadRatio,
		massPerCarrier = massPerCarrier,
		speedMultiplier = speedMultiplier,
	}
end

return CarryLogic
