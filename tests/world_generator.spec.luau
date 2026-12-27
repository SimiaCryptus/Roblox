--!strict

local GravityMath = require("../src/shared/GravityMath")
local MatchRules = require("../src/shared/MatchRules")
local RoomArchetypes = require("../src/shared/RoomArchetypes")
local StateGraph = require("../src/shared/StateGraph")
local WorldGenerator = require("../src/shared/WorldGenerator")

type TestCase = {
	name: string,
	fn: () -> (),
}

local specs: { TestCase } = {
	{
		name = "All RoomArchetypes have valid outward-facing orthogonal sockets",
		fn = function()
			for _, arch in RoomArchetypes.CATALOG do
				local cellSet: { [string]: boolean } = {}
				for _, c in arch.cells do
					cellSet[GravityMath.int3Key(c)] = true
				end
				local downSet: { [string]: boolean } = {}
				for _, d in arch.walkableDowns do
					downSet[d] = true
				end

				for _, sock in arch.sockets do
					local ck = GravityMath.int3Key(sock.cellOffset)
					assert(
						cellSet[ck],
						`{arch.id}.{sock.id}: cellOffset {ck} not in archetype cells`
					)

					local neighbor = GravityMath.addInt3(
						sock.cellOffset,
						GravityMath.axisToInt3(sock.exitNormal)
					)
					local nk = GravityMath.int3Key(neighbor)
					assert(
						not cellSet[nk],
						`{arch.id}.{sock.id}: socket exits into interior cell {nk}`
					)

					assert(
						GravityMath.areOrthogonalAxes(sock.exitNormal, sock.localDown),
						`{arch.id}.{sock.id}: exitNormal {sock.exitNormal} must be orthogonal to localDown {sock.localDown}`
					)
					assert(
						downSet[sock.localDown],
						`{arch.id}.{sock.id}: socket localDown {sock.localDown} missing from walkableDowns`
					)
				end
			end
		end,
	},
	{
		name = "WorldGenerator is 100% deterministic for identical seeds",
		fn = function()
			local w1 = WorldGenerator.generate(1337, { targetRooms = 16, numAtriums = 2 })
			local w2 = WorldGenerator.generate(1337, { targetRooms = 16, numAtriums = 2 })
			assert(#w1.rooms == #w2.rooms, "Room count mismatch")
			assert(#w1.connections == #w2.connections, "Connection count mismatch")
			assert(#w1.coins == #w2.coins, "Coin count mismatch")
			for i = 1, #w1.rooms do
				assert(
					w1.rooms[i].archetypeId == w2.rooms[i].archetypeId,
					`Archetype mismatch at room {i}`
				)
				assert(
					w1.rooms[i].rotationIndex == w2.rooms[i].rotationIndex,
					`Rotation mismatch at room {i}`
				)
			end
		end,
	},
	{
		name = "WorldGenerator satisfies all 5 Escher connectivity invariants across 200 seeds",
		fn = function()
			for seed = 1, 200 do
				local targetRooms = 14 + (seed % 8)
				local numAtriums = if seed % 5 == 0 then 3 else 2
				local world = WorldGenerator.generate(seed * 97 + 11, {
					targetRooms = targetRooms,
					numAtriums = numAtriums,
				})
				local rep = world.report
				if not rep.valid then
					local reasons = table.concat(rep.failureReasons, "; ")
					error(`Seed {seed} failed invariants: {reasons}`)
				end
				assert(rep.noCellOverlap, `Seed {seed}: cell overlap`)
				assert(rep.maxCoplanarRun <= 2, `Seed {seed}: maxCoplanarRun={rep.maxCoplanarRun}`)
				assert(rep.atriumHolonomyOk, `Seed {seed}: missing Atrium holonomy loop`)
				assert(
					rep.allSixAxesPresent and rep.minAxisShare >= 0.10,
					`Seed {seed}: 6-axis parity failed`
				)
				assert(rep.multiAxisHubsOk, `Seed {seed}: multi-axis hub failed`)
				assert(rep.stronglyConnected, `Seed {seed}: G_state not strongly connected`)
				assert(rep.minOutDegree >= 2, `Seed {seed}: minOutDegree={rep.minOutDegree} < 2`)
				assert(#world.shrines >= 2, `Seed {seed}: expected >= 2 Sundial Shrines`)
				assert(#world.vaults >= 2, `Seed {seed}: expected >= 2 Relativity Vaults`)
				assert(#world.exits >= 2, `Seed {seed}: expected >= 2 Exit Prisms`)
			end
		end,
	},
	{
		name = "StateGraph shortestPath routes between perpendicular surfaces of the same Atrium",
		fn = function()
			local world = WorldGenerator.generate(2026, { targetRooms = 16, numAtriums = 2 })
			local graph = StateGraph.build(world.rooms, world.connections, world.cellSize)
			local atrium = world.rooms[1]
			assert(atrium.category == "Atrium", "Room 1 should be Atrium")
			local startKey = StateGraph.makeKey(atrium.id, atrium.walkableDowns[1])
			local goalKey = StateGraph.makeKey(atrium.id, atrium.walkableDowns[3])
			local path, cost = StateGraph.shortestPath(graph, startKey, goalKey)
			assert(
				#path >= 2 and cost < math.huge,
				"Expected valid shortest path across orthogonal Atrium planes"
			)
			assert(path[1] == startKey and path[#path] == goalKey, "Path endpoints mismatch")
		end,
	},
	{
		name = "Multi-cell Atrium surface positions sit flush on outer walls and initial player spawns on NegY",
		fn = function()
			local world =
				WorldGenerator.generate(20261227 + 104729, { targetRooms = 16, numAtriums = 2 })
			local atrium = world.rooms[1]
			local minB, maxB = StateGraph.roomBoundsWorld(atrium, world.cellSize)
			local posCeiling = StateGraph.surfaceWorldPos(atrium, "PosY", world.cellSize)
			local posFloor = StateGraph.surfaceWorldPos(atrium, "NegY", world.cellSize)
			assert(
				math.abs(posCeiling.y - (maxB.y - 1.5)) < 1e-4,
				"PosY ceiling surface must sit 1.5 studs inside top AABB"
			)
			assert(
				math.abs(posFloor.y - (minB.y + 1.5)) < 1e-4,
				"NegY floor surface must sit 1.5 studs inside bottom AABB"
			)

			local match =
				MatchRules.createMatch(world, { { id = "p1", name = "Player1" } }, "SoloHeist")
			assert(
				match.players["p1"].downAxis == "NegY",
				"Initial Solo spawn should start grounded on NegY floor"
			)
		end,
	},
}

return specs
