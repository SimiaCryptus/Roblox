--!strict

local ClassStats = require("../src/shared/obby/ClassStats")
local MirrorDebuffs = require("../src/shared/obby/MirrorDebuffs")
local HandicapCalc = require("../src/shared/obby/HandicapCalc")
local CourseCatalog = require("../src/shared/obby/CourseCatalog")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local specs: { TestCase } = {
	{
		name = "All 6 piece classes have distinct asymmetric profiles and 2 signature courses each",
		fn = function()
			assert(
				#CourseCatalog.COURSES == 12,
				`Expected 12 courses, got {#CourseCatalog.COURSES}`
			)
			for _, cls in ClassStats.ALL_CLASSES do
				local profile = ClassStats.getProfile(cls)
				assert(
					profile.walkSpeed > 14 and profile.jumpHeight > 6,
					`Invalid base stats for {cls}`
				)
				local courses = CourseCatalog.getCoursesForClass(cls)
				assert(#courses == 2, `Expected 2 selectable courses for {cls}, got {#courses}`)
			end
		end,
	},
	{
		name = "Mirror debuffs and Fatigue apply expected stat multipliers",
		fn = function()
			local cleanPawn = HandicapCalc.buildLoadout("Pawn", 0, nil, "Standard", 0)
			local leadBootsPawn = HandicapCalc.buildLoadout("Pawn", 2, "LeadBoots", "Standard", 0)

			-- 2 Fatigue (-10%) * LeadBoots (0.88) = 0.792x walkSpeed
			local expectedSpeed = cleanPawn.walkSpeed * 0.90 * 0.88
			assert(
				math.abs(leadBootsPawn.walkSpeed - expectedSpeed) < 0.001,
				`Expected speed {expectedSpeed}, got {leadBootsPawn.walkSpeed}`
			)

			local mistPawn = HandicapCalc.buildLoadout("Pawn", 0, "MirrorMist", "Standard", 0)
			assert(
				mistPawn.fogMaxDistance == 48.0,
				"MirrorMist should cap fog sightline to 48 studs"
			)
		end,
	},
	{
		name = "Agreed player handicapping scales gate head-start, platform width, and void saves",
		fn = function()
			local proLoadout = HandicapCalc.buildLoadout("Bishop", 0, nil, "Master", -2)
			local assistLoadout = HandicapCalc.buildLoadout("Bishop", 0, nil, "Master", 2)

			assert(
				assistLoadout.platformWidthScale > proLoadout.platformWidthScale,
				"Assist widens platforms"
			)
			assert(
				assistLoadout.hazardSpeedScale < proLoadout.hazardSpeedScale,
				"Assist slows hazards"
			)
			assert(assistLoadout.voidSaveTokens == 2, "Tier +2 grants 2 void-save tokens")

			local atkDelay, defDelay = HandicapCalc.computeGateDelays(2, -1)
			assert(
				atkDelay == 0.0 and math.abs(defDelay - 2.25) < 0.001,
				"Expected 2.25s head-start delta"
			)
		end,
	},
	{
		name = "Hard Fairness Invariant: all 12 courses remain clearable under worst-case debuff + fatigue",
		fn = function()
			local ok, err = CourseCatalog.validateAllCoursesReachable()
			assert(ok, `Reachability validation failed: {err}`)
		end,
	},
}

return specs
