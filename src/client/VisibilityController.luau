--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Coordinates = require(ReplicatedStorage.Shared.math.Coordinates)
local Types = require(ReplicatedStorage.Shared.Types)
local WorldSimulation = require(ReplicatedStorage.Shared.sim.WorldSimulation)

type SliceId = Types.SliceId
type TransitionPhase = Types.TransitionPhase
type WorldSim = WorldSimulation.WorldSim

local VisibilityController = {}

local function smoothstep(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c * (3 - 2 * c)
end

-- Computes opacity in [0, 1] (0 = invisible, 1 = solid) for any sliceId.
-- During normal 2D gameplay, ONLY the player's active slice is visible (1.0).
-- During the 5-beat 3D flag transition:
--   Beat 1 (Activate): fromSlice = 1, toSlice = 0, others = 0
--   Beat 2 (Reveal):   fromSlice = 1, toSlice = 0->1, neighbors = 0->depthAlpha
--   Beat 3 (Orbit):    fromSlice = 1, toSlice = 1, neighbors = depthAlpha
--   Beat 4 (Collapse): fromSlice = 1->0, toSlice = 1, neighbors = depthAlpha->0
function VisibilityController.getSliceOpacity(sim: WorldSim, sliceId: SliceId): number
	local player = sim.player
	local tr = sim.transition

	if not tr.active or player.mode ~= "Transitioning" then
		if Coordinates.slicesEqual(sliceId, player.sliceId) then
			return 1.0
		end
		return 0.0
	end

	local t1 = Config.TRANSITION_ACTIVATE_TIME
	local t2 = t1 + Config.TRANSITION_REVEAL_TIME
	local t3 = t2 + Config.TRANSITION_ORBIT_TIME
	local e = tr.elapsed

	local isFrom = Coordinates.slicesEqual(sliceId, tr.fromSlice)
	local isTo = Coordinates.slicesEqual(sliceId, tr.toSlice)

	if e < t1 then
		return if isFrom then 1.0 else 0.0
	elseif e < t2 then
		local u = smoothstep((e - t1) / math.max(0.001, Config.TRANSITION_REVEAL_TIME))
		if isFrom then
			return 1.0
		elseif isTo then
			return u
		end
		return u
			* VisibilityController.getNeighborDepthOpacity(
				tr.intersection.gx,
				tr.intersection.gz,
				sliceId
			)
	elseif e < t3 then
		if isFrom or isTo then
			return 1.0
		end
		return VisibilityController.getNeighborDepthOpacity(
			tr.intersection.gx,
			tr.intersection.gz,
			sliceId
		)
	else
		local u = smoothstep((e - t3) / math.max(0.001, Config.TRANSITION_COLLAPSE_TIME))
		local fadeOut = 1.0 - u
		if isTo then
			return 1.0
		elseif isFrom then
			return fadeOut
		end
		return fadeOut
			* VisibilityController.getNeighborDepthOpacity(
				tr.intersection.gx,
				tr.intersection.gz,
				sliceId
			)
	end
end

function VisibilityController.getNeighborDepthOpacity(
	pivotGx: number,
	pivotGz: number,
	sliceId: SliceId
): number
	local pivotCoord = if sliceId.axis == "X" then pivotGz else pivotGx
	local latticeDist = math.abs(sliceId.index - pivotCoord) / Config.LATTICE_SPACING
	if latticeDist > Config.REVEAL_LATTICE_RADIUS + 0.5 then
		return 0.0
	elseif latticeDist <= 1.05 then
		return 0.58
	end
	return 0.32
end

-- Shared intersection flags belong to BOTH H(iz) and V(ix), so their opacity is the max of both slices.
function VisibilityController.getFlagOpacity(sim: WorldSim, gx: number, gz: number): number
	local hOpacity = VisibilityController.getSliceOpacity(sim, Coordinates.horizontalSlice(gz))
	local vOpacity = VisibilityController.getSliceOpacity(sim, Coordinates.verticalSlice(gx))
	return math.max(hOpacity, vOpacity)
end

return VisibilityController
