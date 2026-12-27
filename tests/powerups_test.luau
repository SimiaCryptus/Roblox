--!strict

local Config = require("../src/shared/Config")
local Coordinates = require("../src/shared/math/Coordinates")
local IntersectionRules = require("../src/shared/world/IntersectionRules")
local SliceGenerator = require("../src/shared/world/SliceGenerator")
local Types = require("../src/shared/Types")
local WorldSimulation = require("../src/shared/sim/WorldSimulation")

type PlayerInput = Types.PlayerInput

export type TestCase = {
	name: string,
	fn: () -> (),
}

local function neutralInput(): PlayerInput
	return {
		moveScreenX = 0,
		jumpHeld = false,
		jumpPressed = false,
		dropHeld = false,
		interactPressed = false,
		firePressed = false,
		orbitDirectionPreference = nil,
	}
end

local tests: { TestCase } = {
	{
		name = "First levels directly adjacent to Origin Hub planes contain abundant powerups",
		fn = function()
			local seed = Config.DEFAULT_WORLD_SEED
			local h1 = Coordinates.horizontalSlice(Coordinates.latticeToTile(1))
			local v1 = Coordinates.verticalSlice(Coordinates.latticeToTile(1))

			local totalPowerups = 0
			local spanCount = 0
			for k = -2, 2 do
				local hs = SliceGenerator.generateSpan(seed, h1, k)
				local vs = SliceGenerator.generateSpan(seed, v1, k)
				if not hs.isBarrier then
					spanCount += 1
					totalPowerups += #hs.powerups
					assert(
						#hs.powerups >= 2,
						`Expected >=2 powerups on adjacent H(1) span {k}, got {#hs.powerups}`
					)
				end
				if not vs.isBarrier then
					spanCount += 1
					totalPowerups += #vs.powerups
					assert(
						#vs.powerups >= 2,
						`Expected >=2 powerups on adjacent V(1) span {k}, got {#vs.powerups}`
					)
				end
			end
			assert(
				totalPowerups >= spanCount * 2,
				"Expected abundant powerups on first adjacent levels"
			)
		end,
	},
	{
		name = "Fireball, BigSize, Invincible, MultiJump, and SuperSpeed powerups all function cleanly",
		fn = function()
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}

			local flag11 = IntersectionRules.getAt(sim.worldSeed, 1, 1)
			local h1 = Coordinates.horizontalSlice(flag11.gz)
			sim.player.sliceId = h1
			sim.player.s = flag11.gx
			sim.player.y = flag11.groundY + 1
			sim.player.facingDir = 1

			-- 1. SuperSpeed boosts max run velocity beyond base MAX_RUN_SPEED
			sim:applyPowerup("SuperSpeed")
			sim.player.s = flag11.gx - 2
			local maxVs = 0
			for _ = 1, 20 do
				local run = neutralInput()
				run.moveScreenX = 1
				sim:step(run, 1 / 60)
				maxVs = math.max(maxVs, sim.player.vs)
			end
			assert(
				maxVs > Config.MAX_RUN_SPEED * 1.35,
				`Expected SuperSpeed velocity > 1.35x base, got {maxVs}`
			)
			sim.player.s = flag11.gx
			sim.player.y = flag11.groundY + 1
			sim.player.vs = 0

			-- 2. Unlimited MultiJump permits repeated mid-air jumps
			sim:applyPowerup("MultiJump")
			sim.player.onGround = false
			sim.player.coyoteTimer = 0
			sim.player.vy = -4
			local multiJumps = 0
			for _ = 1, 4 do
				local j = neutralInput()
				j.jumpPressed = true
				j.jumpHeld = true
				local evs = sim:step(j, 1 / 60)
				for _, ev in evs do
					if ev.kind == "MultiJump" then
						multiJumps += 1
					end
				end
				sim.player.vy = -2
			end
			assert(multiJumps == 4, `Expected 4 consecutive mid-air MultiJumps, got {multiJumps}`)

			-- 3. Sacrificial BigSize eats 1 hit WITHOUT losing health or clearing other buffs;
			--    subsequent non-Big damage clears ALL persistent buffs!
			sim.player.powerups.invincibleTimer = 0
			sim:applyPowerup("Fireball")
			sim:applyPowerup("MultiJump")
			sim:applyPowerup("SuperSpeed")
			sim:applyPowerup("BigSize")
			assert(sim.player.height == Config.PLAYER_BIG_HEIGHT, "Expected BigSize height")
			local healthBefore = sim.player.health

			local goomba = sim:spawnEntity("Goomba", h1, sim.player.s + 0.2, sim.player.y, -1, nil)
			sim.player.invulnTimer = 0
			sim:step(neutralInput(), 1 / 60)
			assert(not sim.player.powerups.isBig, "Expected sacrificial BigSize to be consumed")
			assert(
				sim.player.health == healthBefore,
				"Expected BigSize hit absorption to protect hearts"
			)
			assert(
				sim.player.powerups.hasFireball
					and sim.player.powerups.hasMultiJump
					and sim.player.powerups.hasSuperSpeed,
				"Sacrificial BigSize must NOT clear other active buffs on that hit"
			)

			-- Now take a non-Big hit: must clear ALL persistent buffs and cost 1 life
			sim.player.invulnTimer = 0
			goomba.s = sim.player.s + 0.1
			goomba.y = sim.player.y
			sim:step(neutralInput(), 1 / 60)
			assert(sim.player.health == healthBefore - 1, "Expected non-Big hit to cost 1 life")
			assert(
				not sim.player.powerups.hasFireball
					and not sim.player.powerups.hasMultiJump
					and not sim.player.powerups.hasSuperSpeed,
				"Non-Big damage must clear all persistent buffs"
			)
			goomba.alive = false

			-- 4. Invincible defeats same-slice enemies on touch
			sim:applyPowerup("Invincible")
			local target = sim:spawnEntity("Goomba", h1, sim.player.s + 0.1, sim.player.y, -1, nil)
			sim:step(neutralInput(), 1 / 60)
			assert(not target.alive, "Expected Invincible contact to defeat enemy")

			-- 5. Fireball defeats interdimensional enemy AND drops a random powerup!
			sim.powerupDrops = {}
			sim.player.powerups.invincibleTimer = 0
			sim.player.s = flag11.gx - 1.5
			sim.player.y = flag11.groundY + 1
			sim.player.vs = 0
			sim.player.vy = 0
			sim.player.onGround = true
			sim.player.facingDir = 1
			sim:applyPowerup("Fireball")
			local wanderer =
				sim:spawnEntity("Wanderer", h1, flag11.gx + 1.5, flag11.groundY + 1, -1, nil)
			local fire = neutralInput()
			fire.firePressed = true
			sim:step(fire, 1 / 60)
			assert(#sim.fireballs == 1, "Expected Fireball projectile to spawn")

			local droppedPowerup = false
			for _ = 1, 30 do
				local evs = sim:step(neutralInput(), 1 / 60)
				for _, ev in evs do
					if ev.kind == "PowerupDropped" then
						droppedPowerup = true
					end
				end
				if not wanderer.alive then
					break
				end
			end
			assert(not wanderer.alive, "Expected Fireball to defeat Wanderer")
			assert(
				droppedPowerup and #sim.powerupDrops >= 1,
				"Expected defeated interdimensional enemy to drop a random powerup"
			)
		end,
	},
	{
		name = "Losing all 3 lives warps player to the closest point on an Origin Hub plane",
		fn = function()
			-- Case A: On H(1) (Z=24) at X=60 -> closer to H(0) (dist 24) than V(0) (dist 60)
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}
			local h1 = Coordinates.horizontalSlice(Coordinates.latticeToTile(1))
			sim.player.sliceId = h1
			sim.player.s = 60
			sim.player.y = 5
			sim.player.health = 1
			sim.player.invulnTimer = 0

			local hazardEnemy = sim:spawnEntity("Goomba", h1, 60.1, 5, -1, nil)
			sim:step(neutralInput(), 1 / 60)
			assert(
				Coordinates.slicesEqual(sim.player.sliceId, Coordinates.horizontalSlice(0)),
				"Expected death at (60, 24) to warp to closest origin plane H(0)"
			)
			assert(
				math.abs(sim.player.s - 60) < 1.0,
				`Expected warp to closest X=60 on H(0), got {sim.player.s}`
			)
			assert(
				sim.player.health == Config.PLAYER_MAX_HEALTH,
				"Expected full lives restored on warp"
			)
			hazardEnemy.alive = false

			-- Case B: Pure math check on V(1) (X=24) at Z=70 -> closer to V(0) (dist 24) than H(0) (dist 70)
			local destSlice, destS, destFacing =
				Coordinates.closestPointOnOriginPlane(Coordinates.verticalSlice(24), 70, 1)
			assert(
				Coordinates.slicesEqual(destSlice, Coordinates.verticalSlice(0)) and destS == 70,
				"Expected closest point from (24, 70) to be V(0) at s=70"
			)
			assert(
				Coordinates.axisForFacing(destFacing) == "Z",
				"Expected camera facing aligned with V(0)"
			)
		end,
	},
}

return tests
