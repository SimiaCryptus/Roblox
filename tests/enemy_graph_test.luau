--!strict

local Config = require("../src/shared/Config")
local Coordinates = require("../src/shared/math/Coordinates")
local IntersectionRules = require("../src/shared/world/IntersectionRules")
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
		orbitDirectionPreference = nil,
	}
end

local tests: { TestCase } = {
	{
		name = "5-beat flag transition switches orthogonal slice while background shells keep sliding",
		fn = function()
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}

			local flag11 = IntersectionRules.getAt(sim.worldSeed, 1, 1)
			local h1 = Coordinates.horizontalSlice(flag11.gz)
			local v1 = Coordinates.verticalSlice(flag11.gx)
			sim.player.sliceId = h1
			sim.player.s = flag11.gx
			sim.player.y = flag11.groundY + 1

			local shell = sim:spawnEntity("Shell", h1, flag11.gx - 4, flag11.groundY + 1, 1, nil)
			shell.shellMoving = true
			local prevShellS = shell.s
			local totalShellDistance = 0

			local activateInp = neutralInput()
			activateInp.interactPressed = true
			local startEvents = sim:step(activateInp, 1 / 60)
			totalShellDistance += math.abs(shell.s - prevShellS)
			prevShellS = shell.s
			assert(
				sim.player.mode == "Transitioning",
				"Expected player to enter Transitioning mode"
			)
			assert(#startEvents >= 1, "Expected FlagTransitionStarted event")

			local sawRevealMidpoint = false
			for _ = 1, 140 do
				local rig = sim:getCameraRigSnapshot()
				if rig.revealAlpha > 0.8 then
					sawRevealMidpoint = true
					assert(
						rig.fov > Config.CAMERA_FOV_2D + 10,
						"Expected widened 3D FOV during reveal"
					)
				end
				sim:step(neutralInput(), 1 / 60)
				totalShellDistance += math.abs(shell.s - prevShellS)
				prevShellS = shell.s
				if sim.player.mode == "Play2D" then
					break
				end
			end

			assert(sawRevealMidpoint, "Expected 3D reveal alpha > 0.8 during orbit")
			assert(sim.player.mode == "Play2D", "Expected transition to complete back to Play2D")
			assert(
				Coordinates.slicesEqual(sim.player.sliceId, v1),
				"Expected switch from H(1) to V(1)"
			)
			assert(
				totalShellDistance > 20,
				`Expected background shell to keep sliding during transition, traveled={totalShellDistance}`
			)
		end,
	},
	{
		name = "Frame isolation prevents orthogonal enemies/shells at identical 3D coordinates from hitting player",
		fn = function()
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}

			local flag11 = IntersectionRules.getAt(sim.worldSeed, 1, 1)
			local h1 = Coordinates.horizontalSlice(flag11.gz)
			local v1 = Coordinates.verticalSlice(flag11.gx)

			sim.player.sliceId = v1
			sim.player.s = flag11.gz
			sim.player.y = flag11.groundY + 1
			sim.player.invulnTimer = 0
			local startHealth = sim.player.health

			local orthoShell =
				sim:spawnEntity("Shell", h1, flag11.gx - 1.0, flag11.groundY + 1, 1, nil)
			orthoShell.shellMoving = true

			for _ = 1, 15 do
				sim:step(neutralInput(), 1 / 60)
			end

			assert(
				orthoShell.s > flag11.gx + 1.0,
				"Expected orthogonal shell to pass through intersection"
			)
			assert(
				sim.player.health == startHealth,
				"Orthogonal shell must NOT damage player in V(1)"
			)

			local sameSliceShell =
				sim:spawnEntity("Shell", v1, flag11.gz - 1.0, flag11.groundY + 1, 1, nil)
			sameSliceShell.shellMoving = true
			for _ = 1, 15 do
				sim:step(neutralInput(), 1 / 60)
			end
			assert(
				sim.player.health == startHealth - 1,
				"Same-slice shell MUST damage player in V(1)"
			)
		end,
	},
	{
		name = "Hunter pursues across adventure flags with telegraph, but refuses to invade Origin Hub H(0)",
		fn = function()
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}

			local flag11 = IntersectionRules.getAt(sim.worldSeed, 1, 1)
			local h1 = Coordinates.horizontalSlice(flag11.gz)
			local v1 = Coordinates.verticalSlice(flag11.gx)

			-- Player fled through (1, 1) onto V(1) heading north
			sim.player.sliceId = v1
			sim.player.s = flag11.gz + 8
			sim.player.y = flag11.groundY + 1

			local hunter = sim:spawnEntity("Hunter", h1, flag11.gx - 3, flag11.groundY + 1, 1, nil)

			local sawEmergenceEvent = false
			local sawTelegraph = false

			for _ = 1, 180 do
				local evs = sim:step(neutralInput(), 1 / 60)
				for _, ev in evs do
					if ev.kind == "EnemyEmerging" and ev.detail == "Hunter" then
						sawEmergenceEvent = true
					end
				end
				if #sim.telegraphs > 0 then
					sawTelegraph = true
				end
				if Coordinates.slicesEqual(hunter.sliceId, v1) and hunter.s > flag11.gz + 2 then
					break
				end
			end

			assert(
				Coordinates.slicesEqual(hunter.sliceId, v1),
				"Expected Hunter to switch from H(1) into V(1)"
			)
			assert(sawEmergenceEvent and sawTelegraph, "Expected 0.75s emergence telegraph")

			-- Now move player into Origin Hub H(0) at (1, 0) and place Hunter on V(1) approaching (1, 0)
			local gate10 = IntersectionRules.getAt(sim.worldSeed, 1, 0)
			sim.player.sliceId = Coordinates.horizontalSlice(0)
			sim.player.s = gate10.gx + 5
			sim.player.y = gate10.groundY + 1

			hunter.sliceId = v1
			hunter.s = 3.0
			hunter.y = gate10.groundY + 1
			hunter.flagCooldown = 0
			hunter.emergeTimer = 0

			for _ = 1, 180 do
				sim:step(neutralInput(), 1 / 60)
				assert(
					not Coordinates.isOriginHubSlice(hunter.sliceId),
					"Hunter must NEVER enter Origin Hub slice H(0) or V(0)"
				)
			end
		end,
	},
	{
		name = "Hunter routes around H(2) [1->2] topological barrier via orthogonal adventure slices",
		fn = function()
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}

			local flag12 = IntersectionRules.getAt(sim.worldSeed, 1, 2)
			local flag22 = IntersectionRules.getAt(sim.worldSeed, 2, 2)
			local h2 = Coordinates.horizontalSlice(flag22.gz)

			sim.player.sliceId = h2
			sim.player.s = flag22.gx
			sim.player.y = flag22.groundY + 1

			local hunter = sim:spawnEntity("Hunter", h2, flag12.gx + 1, flag12.groundY + 1, 1, nil)

			local usedOrthogonalSlice = false
			local reachedEastSide = false

			for _ = 1, 28 * 60 do
				sim:step(neutralInput(), 1 / 60)
				if not Coordinates.slicesEqual(hunter.sliceId, h2) then
					usedOrthogonalSlice = true
					assert(
						not Coordinates.isOriginHubSlice(hunter.sliceId),
						"Detour must stay out of Origin Hub planes"
					)
				end
				if
					Coordinates.slicesEqual(hunter.sliceId, h2)
					and math.abs(hunter.s - flag22.gx) < 3.0
				then
					reachedEastSide = true
					break
				end
			end

			assert(usedOrthogonalSlice, "Expected Hunter to pivot into orthogonal adventure slices")
			assert(
				reachedEastSide,
				`Expected Hunter to emerge at (2, 2); final slice={hunter.sliceId.axis}:{hunter.sliceId.index} s={hunter.s}`
			)
		end,
	},
	{
		name = "Wanderer and Guardian roam adventure slices while entity caps and distance culling prevent buildup",
		fn = function()
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}

			local flag11 = IntersectionRules.getAt(sim.worldSeed, 1, 1)
			local h1 = Coordinates.horizontalSlice(flag11.gz)
			local v1 = Coordinates.verticalSlice(flag11.gx)

			-- Keep player safely inside Origin Hub H(0) at X=24 (within 64-tile bubble of (1,1), safe from collision)
			sim.player.sliceId = Coordinates.horizontalSlice(0)
			sim.player.s = flag11.gx
			sim.player.y = Config.HUB_GROUND_Y + 1

			local wanderer =
				sim:spawnEntity("Wanderer", h1, flag11.gx + 2, flag11.groundY + 1, -1, nil)
			local guardian =
				sim:spawnEntity("Guardian", v1, flag11.gz + 2, flag11.groundY + 1, -1, nil)

			local wandererSlices: { [string]: boolean } =
				{ [Coordinates.sliceKey(wanderer.sliceId)] = true }
			local guardianSlices: { [string]: boolean } =
				{ [Coordinates.sliceKey(guardian.sliceId)] = true }

			for _ = 1, 20 * 60 do
				sim:step(neutralInput(), 1 / 60)
				wandererSlices[Coordinates.sliceKey(wanderer.sliceId)] = true
				guardianSlices[Coordinates.sliceKey(guardian.sliceId)] = true
			end

			local wCount = 0
			for _ in wandererSlices do
				wCount += 1
			end
			local gCount = 0
			for _ in guardianSlices do
				gCount += 1
			end

			assert(wCount >= 2, `Expected Wanderer to traverse >=2 adventure slices, got {wCount}`)
			assert(gCount >= 2, `Expected Guardian to patrol >=2 adventure slices, got {gCount}`)

			-- Now sweep player across 12 lattice spans (288 tiles!) on H(1) and verify hard entity cap & culling
			sim.player.sliceId = h1
			for spanStep = 0, 12 do
				sim.player.s = spanStep * Config.LATTICE_SPACING
				sim.player.y = 10
				sim:step(neutralInput(), 1 / 60)
				assert(
					#sim.entities <= Config.MAX_ACTIVE_ENTITIES,
					`Entity count {#sim.entities} exceeded MAX_ACTIVE_ENTITIES ({Config.MAX_ACTIVE_ENTITIES})`
				)
			end

			-- Confirm early entities at s ~ 24 were automatically despawned once player reached s = 288
			for _, ent in sim.entities do
				local eGrid = Coordinates.toGrid3D(ent.sliceId, ent.s, ent.y)
				local pGrid = Coordinates.toGrid3D(sim.player.sliceId, sim.player.s, sim.player.y)
				local dist = math.max(math.abs(eGrid.x - pGrid.x), math.abs(eGrid.z - pGrid.z))
				assert(
					dist <= Config.DESPAWN_DISTANCE_TILES,
					`Expected distant entity (dist={dist}) to be despawned`
				)
			end
		end,
	},
}

return tests
