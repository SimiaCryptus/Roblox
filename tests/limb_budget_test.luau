--!strict

local Constants = require("../src/shared/Constants")
local LimbBudget = require("../src/shared/LimbBudget")
local LocomotionRules = require("../src/shared/LocomotionRules")

type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "Single-Blade Acrobat has maximum climb and carry capability",
		fn = function()
			local summary = LimbBudget.evaluate({
				RightHand = "ShortSword",
			})
			assert(summary.stanceId == "SingleBladeAcrobat", `Got {summary.stanceId}`)
			assert(summary.freeLimbs == 3, "Expected 3 free limbs")
			assert(summary.canFreeClimb == true, "Should free climb")
			assert(summary.freeClimbSpeed > 18, "Expected fast free climb with tail")
			assert(summary.canBrachiate == true, "Should brachiate")
			assert(summary.canTailHang == true, "Should tail hang")
			assert(summary.canCarrySingleCorpse == true, "Should carry corpse")
		end,
	},
	{
		name = "Dual-Wielder classifies properly and keeps tail hang & climb",
		fn = function()
			local summary = LimbBudget.evaluate({
				RightHand = "LongSword",
				LeftHand = "ShortSword",
			})
			assert(summary.stanceId == "DualWielder", `Got {summary.stanceId}`)
			assert(summary.canFreeClimb == true, "Two free feet allow climbing")
			assert(summary.canTailHang == true, "Free tail allows hanging")
			assert(summary.tailDragCorpseOnly == true, "With 0 free hands, drags corpse by tail")
		end,
	},
	{
		name = "Tailblade Duelist unlocks Unexpected Fifth Sword signature and loses tail hang",
		fn = function()
			local summary = LimbBudget.evaluate({
				RightHand = "BalancedDuelingSword",
				Tail = "ShortSword",
			})
			assert(summary.stanceId == "TailbladeDuelist", `Got {summary.stanceId}`)
			assert(
				summary.signatureMoveId == Constants.TECHNIQUES.UnexpectedFifthSword,
				"Expected UnexpectedFifthSword"
			)
			assert(summary.canTailHang == false, "Armed tail cannot tail-hang")
			assert(summary.canBrachiate == true, "Free left hand still brachiates")
		end,
	},
	{
		name = "Quad-Wielder loses free climb until BladeAnchorClimbing is unlocked",
		fn = function()
			local loadout = {
				RightHand = "CurvedHookBlades",
				LeftHand = "CurvedHookBlades",
				RightFoot = "ShortSword",
				LeftFoot = "ShortSword",
			}
			local locked = LimbBudget.evaluate(loadout, {})
			assert(locked.stanceId == "QuadWielder", `Got {locked.stanceId}`)
			assert(locked.canFreeClimb == false, "Quad-wielder cannot free climb")
			assert(locked.freeClimbSpeed == 0, "Expected 0 free climb speed")
			assert(locked.canBladeAnchorClimb == false, "Blade-anchor not unlocked yet")

			local unlocked = LimbBudget.evaluate(loadout, {
				[Constants.TECHNIQUES.BladeAnchorClimbing] = true,
			}, 0, 4)
			assert(unlocked.canBladeAnchorClimb == true, "Blade-anchor should unlock")
			assert(unlocked.bladeAnchorClimbSpeed > 25, "Hook blades should boost anchor climb")
		end,
	},
	{
		name = "Hex-Wielder forces CartwheelBlitz locomotion and forbids corpse carrying",
		fn = function()
			local hex = LimbBudget.evaluate({
				RightHand = "ShortSword",
				LeftHand = "ShortSword",
				RightFoot = "ShortSword",
				LeftFoot = "ShortSword",
				Tail = "ShortSword",
				Mouth = "ShortSword",
			})
			assert(hex.stanceId == "HexWielder", `Got {hex.stanceId}`)
			assert(
				hex.signatureMoveId == Constants.TECHNIQUES.SixfoldBananaJudgment,
				"Expected SixfoldBananaJudgment"
			)
			assert(hex.forcesCartwheel == true, "Should force cartwheels")
			assert(hex.canCarrySingleCorpse == false, "Cannot carry corpse with 6 blades")
			assert(
				LocomotionRules.canEnterState("SurfaceCling", hex, 100, false) == false,
				"Hex-wielder cannot wall cling"
			)
			assert(
				LocomotionRules.canEnterState("CartwheelBlitz", hex, 100, false) == true,
				"Hex-wielder enters CartwheelBlitz"
			)
		end,
	},
	{
		name = "Loadout sanitizer enforces slot restrictions and owned weapon quantities",
		fn = function()
			local clean = LimbBudget.sanitizeLoadout({
				RightHand = "ShortSword",
				LeftHand = "ShortSword", -- Only owns 1 ShortSword!
				Tail = "Spear", -- Spear not allowed in Tail!
			}, {
				ShortSword = 1,
				Spear = 2,
			})
			assert(clean.RightHand == "ShortSword", "First ShortSword equipped")
			assert(clean.LeftHand == nil, "Second ShortSword stripped due to ownership count 1")
			assert(clean.Tail == nil, "Spear stripped from Tail slot")
		end,
	},
}

return tests
