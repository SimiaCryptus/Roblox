--!strict

local CombatResolver = require("../src/shared/CombatResolver")

type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "Directional Perfect Parry within 160ms negates damage, refunds stamina, and damages attacker poise",
		fn = function()
			local atk = CombatResolver.createFighterSnapshot(
				"atk",
				{ RightHand = "LongSword" },
				135,
				100,
				2
			)
			local def = CombatResolver.createFighterSnapshot(
				"def",
				{ RightHand = "ShortSword" },
				135,
				100,
				2
			)
			def.stamina = 50

			assert(CombatResolver.startAction(def, "RightHand", "Parry", "Left", 10.00))
			local res = CombatResolver.resolveStrike(atk, "RightHand", "Light", "Left", def, 10.12)

			assert(res.outcome == "PerfectParry", `Expected PerfectParry, got {res.outcome}`)
			assert(res.hpDamageToDefender == 0, "Zero HP damage on parry")
			assert(res.poiseDamageToAttacker >= 45, "Attacker suffers poise damage")
			assert(def.stamina == 65, "Parry refunds 15 stamina")
			assert(res.riposteGrantedToDefender == true, "Opens riposte window")
		end,
	},
	{
		name = "Mismatched direction or expired window fails Perfect Parry; Balanced Dueling Sword extends window to 195ms",
		fn = function()
			local atk = CombatResolver.createFighterSnapshot(
				"atk",
				{ RightHand = "ShortSword" },
				100,
				100,
				1
			)
			local defShort = CombatResolver.createFighterSnapshot(
				"defShort",
				{ RightHand = "ShortSword" },
				100,
				100,
				1
			)
			local defDuel = CombatResolver.createFighterSnapshot(
				"defDuel",
				{ RightHand = "BalancedDuelingSword" },
				100,
				100,
				1
			)

			-- Mismatched vector (Parry Left vs Vertical strike)
			CombatResolver.startAction(defShort, "RightHand", "Parry", "Left", 5.0)
			local mismatch =
				CombatResolver.resolveStrike(atk, "RightHand", "Light", "Vertical", defShort, 5.05)
			assert(mismatch.outcome == "Hit", "Wrong direction should not parry")

			-- 180ms late impact fails 160ms ShortSword parry, but succeeds on 195ms BalancedDuelingSword!
			CombatResolver.startAction(defShort, "RightHand", "Parry", "Right", 20.0)
			CombatResolver.startAction(defDuel, "RightHand", "Parry", "Right", 20.0)

			local shortLate =
				CombatResolver.resolveStrike(atk, "RightHand", "Light", "Right", defShort, 20.18)
			local duelLate =
				CombatResolver.resolveStrike(atk, "RightHand", "Light", "Right", defDuel, 20.18)

			assert(shortLate.outcome == "Hit", "180ms exceeds 160ms base parry window")
			assert(
				duelLate.outcome == "PerfectParry",
				"180ms fits inside 195ms dueling saber window"
			)
		end,
	},
	{
		name = "Multi-channel coordination allows overlapping limb actions at high Essence",
		fn = function()
			local tier1 = CombatResolver.createFighterSnapshot(
				"t1",
				{ RightHand = "ShortSword", LeftHand = "ShortSword" },
				100,
				85,
				1
			)
			assert(CombatResolver.startAction(tier1, "RightHand", "Heavy", "Vertical", 1.0))
			local okT1, reasonT1 =
				CombatResolver.startAction(tier1, "LeftHand", "Light", "Left", 1.05)
			assert(
				not okT1 and reasonT1 == "CoordinationLimitReached",
				"Tier 1 limited to 1 channel"
			)

			local fourthHand = CombatResolver.createFighterSnapshot("boss", {
				RightHand = "CurvedHookBlades",
				LeftHand = "CurvedHookBlades",
				RightFoot = "CurvedHookBlades",
				LeftFoot = "CurvedHookBlades",
			}, 325, 190, 4, 0, true)
			assert(CombatResolver.startAction(fourthHand, "RightHand", "Heavy", "Vertical", 2.0))
			assert(CombatResolver.startAction(fourthHand, "LeftFoot", "Light", "Left", 2.05))
			assert(CombatResolver.startAction(fourthHand, "RightFoot", "Parry", "Right", 2.08))
		end,
	},
	{
		name = "Scavenged rebar suffers chip damage against factory steel; Poise break knocks climber off wall",
		fn = function()
			local knight = CombatResolver.createFighterSnapshot(
				"knight",
				{ RightHand = "LongSword" },
				180,
				125,
				2
			)
			local survivor = CombatResolver.createFighterSnapshot(
				"surv",
				{ RightHand = "RustedRebar" },
				100,
				15, -- Low remaining poise on a wall
				1
			)
			survivor.locomotionState = "SurfaceCling"
			CombatResolver.startAction(survivor, "RightHand", "Guard", "Left", 3.0)

			local res =
				CombatResolver.resolveStrike(knight, "RightHand", "Light", "Left", survivor, 3.1)
			assert(res.outcome == "Guarded", "Passive guard blocked clean slash")
			assert(
				res.chipDamageToDefenderWeapon > 0,
				"Rebar took chip damage from manufactured steel"
			)
			assert(res.defenderPoiseBroken == true, "Poise broke from guard impact")
			assert(res.defenderFellFromVertical == true, "Climber lost wall grip on poise break")
		end,
	},
}

return tests
