--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Coordinates = require(ReplicatedStorage.Shared.math.Coordinates)
local WorldSimulation = require(ReplicatedStorage.Shared.sim.WorldSimulation)

type WorldSim = WorldSimulation.WorldSim

export type TransitionBannerInfo = {
	active: boolean,
	title: string,
	subtitle: string,
	progress: number,
}

export type TransitionInstance = {
	update: (self: TransitionInstance, sim: WorldSim) -> TransitionBannerInfo,
}

local TransitionController = {}

function TransitionController.new(): TransitionInstance
	local controller = {} :: any

	function controller.update(_self: TransitionInstance, sim: WorldSim): TransitionBannerInfo
		local tr = sim.transition
		local rig = sim:getCameraRigSnapshot()

		-- Modulate atmosphere haze subtly during 3D dimensional reveal for depth separation
		local atmo = Lighting:FindFirstChild("SliceAtmosphere") :: Atmosphere?
		if atmo ~= nil then
			atmo.Density = 0.22 + rig.revealAlpha * 0.08
		end

		if not tr.active or sim.player.mode ~= "Transitioning" then
			return {
				active = false,
				title = "",
				subtitle = "",
				progress = 0,
			}
		end

		local fromName = Coordinates.sliceDisplayName(tr.fromSlice)
		local toName = Coordinates.sliceDisplayName(tr.toSlice)
		local phaseLabel = "ALIGNING INTERSECTION"
		if tr.phase == "Reveal" then
			phaseLabel = "REVEALING ORTHOGONAL LATTICE"
		elseif tr.phase == "Orbit" then
			phaseLabel = "ROTATING REFERENCE FRAME 90°"
		elseif tr.phase == "Collapse" then
			phaseLabel = "LOCKING 2D PROJECTION"
		end

		return {
			active = true,
			title = `{fromName}  ⟶  {toName}`,
			subtitle = phaseLabel,
			progress = math.clamp(tr.elapsed / math.max(0.01, tr.totalDuration), 0, 1),
		}
	end

	return controller :: TransitionInstance
end

return TransitionController
