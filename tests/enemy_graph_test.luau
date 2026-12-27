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

			local origin = IntersectionRules.getAt(sim.worldSeed, 0, 0)
			sim.player.sliceId = Coordinates.horizontalSlice(0)
			sim.player.s = 0
			sim.player.y = origin.groundY + 1

			-- Spawn a fast-moving Koopa Shell on H(0) sliding across the screen
			local shell = sim:spawnEntity(
				"Shell",
				Coordinates.horizontalSlice(0),
				-4,
				origin.groundY + 1,
				1,
				nil
			)
			shell.shellMoving = true
			local prevShellS = shell.s
			local totalShellDistance = 0

			-- Trigger voluntary flag interaction at (0, 0)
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
				Coordinates.slicesEqual(sim.player.sliceId, Coordinates.verticalSlice(0)),
				"Expected player slice to switch from H(0) to V(0)"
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

			local origin = IntersectionRules.getAt(sim.worldSeed, 0, 0)
			-- Put player in V(0) standing directly on intersection (0, y, 0) with zero invulnerability
			sim.player.sliceId = Coordinates.verticalSlice(0)
			sim.player.s = 0
			sim.player.y = origin.groundY + 1
			sim.player.invulnTimer = 0
			local startHealth = sim.player.health

			-- Put a lethal sliding Shell in H(0) passing directly through (0, y, 0)
			local orthoShell = sim:spawnEntity(
				"Shell",
				Coordinates.horizontalSlice(0),
				-1.0,
				origin.groundY + 1,
				1,
				nil
			)
			orthoShell.shellMoving = true

			for _ = 1, 15 do
				sim:step(neutralInput(), 1 / 60)
			end

			assert(
				orthoShell.s > 1.0,
				"Expected orthogonal shell to pass completely through (0, y, 0)"
			)
			assert(
				sim.player.health == startHealth,
				"Orthogonal shell must NOT damage player in V(0)"
			)

			-- Confirm same-slice shell DOES damage player when sharing V(0)
			local sameSliceShell = sim:spawnEntity(
				"Shell",
				Coordinates.verticalSlice(0),
				-1.0,
				origin.groundY + 1,
				1,
				nil
			)
			sameSliceShell.shellMoving = true
			for _ = 1, 15 do
				sim:step(neutralInput(), 1 / 60)
			end
			assert(
				sim.player.health == startHealth - 1,
				"Same-slice shell MUST damage player in V(0)"
			)
		end,
	},
	{
		name = "Hunter pursues player across flags and emits emergence telegraph into player's slice",
		fn = function()
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}

			local origin = IntersectionRules.getAt(sim.worldSeed, 0, 0)
			-- Player already fled through (0, 0) onto V(0) at s = 8
			sim.player.sliceId = Coordinates.verticalSlice(0)
			sim.player.s = 8
			sim.player.y = origin.groundY + 1

			-- Hunter starts on H(0) at s = -3 approaching intersection (0, 0)
			local hunter = sim:spawnEntity(
				"Hunter",
				Coordinates.horizontalSlice(0),
				-3,
				origin.groundY + 1,
				1,
				nil
			)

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
				if
					Coordinates.slicesEqual(hunter.sliceId, Coordinates.verticalSlice(0))
					and hunter.s > 2
				then
					break
				end
			end

			assert(
				Coordinates.slicesEqual(hunter.sliceId, Coordinates.verticalSlice(0)),
				"Expected Hunter to switch from H(0) into V(0) at flag (0, 0)"
			)
			assert(
				sawEmergenceEvent and sawTelegraph,
				"Expected 0.75s flag emergence telegraph when Hunter enters slice"
			)
			assert(
				hunter.s > 1.5,
				`Expected Hunter to pursue north along V(0) after emerging, s={hunter.s}`
			)
		end,
	},
	{
		name = "Hunter routes around H(0) [1->2] topological barrier via orthogonal slices to reach player at (2, 0)",
		fn = function()
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}

			local flag10 = IntersectionRules.getAt(sim.worldSeed, 1, 0)
			local flag20 = IntersectionRules.getAt(sim.worldSeed, 2, 0)

			-- Place player on H(0) beyond the monolith barrier at (2, 0) (gx = 48)
			sim.player.sliceId = Coordinates.horizontalSlice(0)
			sim.player.s = flag20.gx
			sim.player.y = flag20.groundY + 1

			-- Place Hunter on H(0) just before the barrier at (1, 0) (gx = 24)
			local hunter = sim:spawnEntity(
				"Hunter",
				Coordinates.horizontalSlice(0),
				flag10.gx + 1,
				flag10.groundY + 1,
				1,
				nil
			)

			local usedOrthogonalSlice = false
			local reachedEastSide = false

			-- Give Hunter up to 28 simulated seconds to run the ~72-tile detour + 3 flag emergences
			for _ = 1, 28 * 60 do
				sim:step(neutralInput(), 1 / 60)
				if hunter.sliceId.axis == "Z" or hunter.sliceId.index ~= 0 then
					usedOrthogonalSlice = true
				end
				if
					Coordinates.slicesEqual(hunter.sliceId, Coordinates.horizontalSlice(0))
					and math.abs(hunter.s - flag20.gx) < 3.0
				then
					reachedEastSide = true
					break
				end
			end

			assert(
				usedOrthogonalSlice,
				"Expected Hunter to pivot into orthogonal slices to bypass H(0) monolith"
			)
			assert(
				reachedEastSide,
				`Expected Hunter to emerge at (2, 0) on far side of barrier; final slice={hunter.sliceId.axis}:{hunter.sliceId.index} s={hunter.s}`
			)
		end,
	},
	{
		name = "Wanderer and Guardian autonomously traverse flags across orthogonal slices",
		fn = function()
			local sim = WorldSimulation.new(Config.DEFAULT_WORLD_SEED)
			sim.entities = {}

			local origin = IntersectionRules.getAt(sim.worldSeed, 0, 0)
			-- Move player far away so player doesn't collide with them
			sim.player.sliceId = Coordinates.horizontalSlice(Coordinates.latticeToTile(-2))
			sim.player.s = Coordinates.latticeToTile(-2)

			local wanderer = sim:spawnEntity(
				"Wanderer",
				Coordinates.horizontalSlice(0),
				2,
				origin.groundY + 1,
				-1,
				nil
			)
			local guardian = sim:spawnEntity(
				"Guardian",
				Coordinates.verticalSlice(0),
				2,
				origin.groundY + 1,
				-1,
				nil
			)

			local wandererSlices: { [string]: boolean } = {
				[Coordinates.sliceKey(wanderer.sliceId)] = true,
			}
			local guardianSlices: { [string]: boolean } = {
				[Coordinates.sliceKey(guardian.sliceId)] = true,
			}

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

			assert(
				wanderer.alive and wCount >= 2,
				`Expected Wanderer to traverse >=2 slices, got {wCount}`
			)
			assert(
				guardian.alive and gCount >= 2,
				`Expected Guardian to patrol >=2 slices, got {gCount}`
			)
		end,
	},
}

return tests
