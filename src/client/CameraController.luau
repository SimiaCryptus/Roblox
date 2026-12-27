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
	local groundAnchorStudsY = 0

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

		if not initialized then
			groundAnchorStudsY = rig.pivotStuds.y
		end

		local desiredPivotY = rig.pivotStuds.y
		local lookAheadStuds = 0

		if p.mode == "Play2D" then
			lookAheadStuds = p.facingDir * Config.TILE_SIZE * 1.8

			if p.onGround then
				-- Smoothly update ground reference plane when Mario lands on a platform
				local groundAlpha = 1 - math.exp(-9.5 * dt)
				groundAnchorStudsY += (rig.pivotStuds.y - groundAnchorStudsY) * groundAlpha
			elseif rig.pivotStuds.y < groundAnchorStudsY then
				-- Track downward immediately whenever Mario drops below his last platform so pits/landing stay visible
				groundAnchorStudsY = rig.pivotStuds.y
			elseif rig.pivotStuds.y - groundAnchorStudsY > Config.TILE_SIZE * 3.8 then
				-- Follow high climbs smoothly while keeping ground context
				groundAnchorStudsY = rig.pivotStuds.y - Config.TILE_SIZE * 3.8
			end

			-- Damp vertical jump bob (only 28% of jump height above groundAnchor) + add downward lookahead when falling
			local jumpDelta = math.max(0, rig.pivotStuds.y - groundAnchorStudsY)
			local fallLookDown = if not p.onGround and p.vy < -1.5
				then math.clamp(p.vy * 0.28, -8.5, 0)
				else 0
			desiredPivotY = groundAnchorStudsY + jumpDelta * 0.28 + fallLookDown
		else
			groundAnchorStudsY = rig.pivotStuds.y
		end

		local axisUnit = Coordinates.sliceAxisUnit(rig.activeSliceId.axis)
		local targetPivot = Vector3.new(
			rig.pivotStuds.x + axisUnit.x * lookAheadStuds,
			desiredPivotY,
			rig.pivotStuds.z + axisUnit.z * lookAheadStuds
		)

		if not initialized then
			smoothedPivot = targetPivot
			initialized = true
		else
			local followSpeedH = if p.mode == "Transitioning" then 18.0 else 10.5
			local followSpeedY = if p.mode == "Transitioning"
				then 18.0
				elseif targetPivot.Y < smoothedPivot.Y then 15.0
				else 8.5
			local alphaH = 1 - math.exp(-followSpeedH * dt)
			local alphaY = 1 - math.exp(-followSpeedY * dt)
			smoothedPivot = Vector3.new(
				smoothedPivot.X + (targetPivot.X - smoothedPivot.X) * alphaH,
				smoothedPivot.Y + (targetPivot.Y - smoothedPivot.Y) * alphaY,
				smoothedPivot.Z + (targetPivot.Z - smoothedPivot.Z) * alphaH
			)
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
