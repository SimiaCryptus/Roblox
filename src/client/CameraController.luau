--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Coordinates = require(ReplicatedStorage.Shared.math.Coordinates)
local WorldSimulation = require(ReplicatedStorage.Shared.sim.WorldSimulation)

type WorldSim = WorldSimulation.WorldSim

export type CameraInstance = {
	update: (self: CameraInstance, sim: WorldSim, dt: number) -> (),
}

local CameraController = {}

function CameraController.new(): CameraInstance
	local initialized = false
	local smoothedPivot = Vector3.zero

	local controller = {} :: any

	function controller.update(_self: CameraInstance, sim: WorldSim, dt: number)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end

		local rig = sim:getCameraRigSnapshot()
		local p = sim.player

		-- Subtle horizontal lookahead along active slice during normal 2D play
		local lookAheadStuds = 0
		if p.mode == "Play2D" then
			lookAheadStuds = p.facingDir * Config.TILE_SIZE * 1.4
		end
		local axisUnit = Coordinates.sliceAxisUnit(rig.activeSliceId.axis)
		local targetPivot = Vector3.new(
			rig.pivotStuds.x + axisUnit.x * lookAheadStuds,
			rig.pivotStuds.y,
			rig.pivotStuds.z + axisUnit.z * lookAheadStuds
		)

		if not initialized then
			smoothedPivot = targetPivot
			initialized = true
		else
			local followSpeed = if p.mode == "Transitioning" then 18.0 else 10.5
			local alpha = 1 - math.exp(-followSpeed * dt)
			smoothedPivot = smoothedPivot:Lerp(targetPivot, alpha)
		end

		local normal = Coordinates.cameraNormalFromYaw(rig.yawRadians)
		local offset = Vector3.new(
			normal.x * rig.distanceStuds,
			rig.elevationStuds,
			normal.z * rig.distanceStuds
		)

		local camPos = smoothedPivot + offset
		camera.FieldOfView = rig.fov
		camera.CFrame = CFrame.lookAt(camPos, smoothedPivot, Vector3.yAxis)
		camera.Focus = CFrame.new(smoothedPivot)
	end

	return controller :: CameraInstance
end

return CameraController
