--!strict

local GravityMath = require("../src/shared/GravityMath")
local MatchRules = require("../src/shared/MatchRules")
local StateGraph = require("../src/shared/StateGraph")
local WardenBrain = require("../src/shared/WardenBrain")
local WorldGenerator = require("../src/shared/WorldGenerator")

type TestCase = {
	name: string,
	fn: () -> (),
}

local specs: { TestCase } = {
	{
		name = "WardenBrain patrols across multiple rooms and changes local Down axes",
		fn = function()
			local world = WorldGenerator.generate(3030, { targetRooms = 16, numAtriums = 2 })
			local sys = WardenBrain.createSystem(world, 2, 1)
			assert(#sys.wardens == 2, "Expected 2 Pendulum Wardens")

			local initialDown1 = sys.wardens[1].downAxis
			local sawGravityShift = false
			for _ = 1, 160 do
				WardenBrain.step(sys, 0.25, nil)
				if sys.wardens[1].downAxis ~= initialDown1 then
					sawGravityShift = true
					break
				end
			end
			assert(
				sawGravityShift,
				"Patrolling Warden should negotiate new Down axes across G_state"
			)
		end,
	},
	{
		name = "WardenBrain dispatches closest Warden by G_state graph distance on Keystone or Decoy Chime ping",
		fn = function()
			local world = WorldGenerator.generate(4040, { targetRooms = 16, numAtriums = 2 })
			local sys = WardenBrain.createSystem(world, 2, 1)
			local targetRoom = world.rooms[1]
			local targetDown = targetRoom.walkableDowns[2]

			local dispatchedId = WardenBrain.notifySoundPing(sys, targetRoom.id, targetDown)
			assert(dispatchedId ~= nil, "Expected a Warden to investigate sound ping")

			local investigator = sys.wardens[dispatchedId :: number]
			assert(
				investigator.state == "Investigate",
				"Dispatched Warden must enter Investigate state"
			)
			assert(
				#investigator.pathQueue > 0 or investigator.nextNodeKey ~= nil,
				"Investigating Warden should have active route"
			)
		end,
	},
	{
		name = "WardenBrain spots player across perpendicular Atrium planes, pursues via holonomy, and triggers Solo tag",
		fn = function()
			local world = WorldGenerator.generate(5050, { targetRooms = 16, numAtriums = 2 })
			local match =
				MatchRules.createMatch(world, { { id = "solo1", name = "Explorer" } }, "SoloHeist")
			local sys = WardenBrain.createSystem(world, 1, 2)
			local w = sys.wardens[1]

			-- Place player on an orthogonal plane of Room 1 within Atrium sightline
			local atrium = world.rooms[1]
			local wardenDown = atrium.walkableDowns[1]
			local playerDown = atrium.walkableDowns[2]
			local wKey = StateGraph.makeKey(atrium.id, wardenDown)
			w.currentNodeKey = wKey
			w.nextNodeKey = nil
			w.pathQueue = {}
			w.roomId = atrium.id
			w.downAxis = wardenDown
			w.worldPos = sys.graph.nodes[wKey].worldPos

			local pKey = StateGraph.makeKey(atrium.id, playerDown)
			local playerPos = sys.graph.nodes[pKey].worldPos
			w.forward = GravityMath.normalize(GravityMath.sub(playerPos, w.worldPos))

			local ps = match.players["solo1"]
			ps.roomId = atrium.id
			ps.downAxis = playerDown
			ps.position = playerPos
			ps.unbankedCoins = 9

			local taggedId: string? = nil
			for _ = 1, 200 do
				taggedId = WardenBrain.step(sys, 0.2, {
					playerId = "solo1",
					roomId = ps.roomId,
					downAxis = ps.downAxis,
					position = ps.position,
					visibleToWarden = { [1] = true },
				})
				assert(w.state == "Pursue", "Warden with direct Atrium LOS must switch to Pursue")
				if taggedId ~= nil then
					break
				end
			end

			assert(
				taggedId == "solo1",
				"Pursuing Warden should reach and tag stationary player via G_state"
			)
			local applied, blinkDown = MatchRules.applyWardenTagToSoloPlayer(match, "solo1")
			assert(applied, "Solo tag penalty should apply")
			assert(
				ps.heartsRemaining == 2 and ps.unbankedCoins == 0,
				"Tag must cost 1 heart and shatter unbanked coins"
			)
			assert(
				blinkDown ~= playerDown,
				"Solo blink should relocate player to an orthogonal gravity axis"
			)
		end,
	},
}

return specs
