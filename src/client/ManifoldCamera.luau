--!strict

local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GyroidConfig = require(ReplicatedStorage.Shared.GyroidConfig)
local GyroidField = require(ReplicatedStorage.Shared.GyroidField)
local ParallelFrame = require(ReplicatedStorage.Shared.ParallelFrame)
local Types = require(ReplicatedStorage.Shared.Types)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)

type Vec3 = Types.Vec3
type TangentFrame = Types.TangentFrame
type FieldParams = Types.FieldParams

export type ManifoldCameraHandle = {
	step: (
		self: ManifoldCameraHandle,
		surfacePos: Vec3,
		playerFrame: TangentFrame,
		vel: Vec3,
		grounded: boolean,
		pitchInputDelta: number,
		wrapShift: Vec3,
		params: FieldParams,
		dt: number
	) -> (),
}

local ManifoldCamera = {}

function ManifoldCamera.new(initialFrame: TangentFrame): ManifoldCameraHandle
	local smoothedFrame: TangentFrame = {
		up = initialFrame.up,
		forward = initialFrame.forward,
		right = initialFrame.right,
	}
	local pitchAngle = 0.22 -- Slight downward skatepark overview angle
	local smoothedCamPos: Vec3? = nil
	local smoothedFov = GyroidConfig.BaseFov

	local handle = {} :: ManifoldCameraHandle

	function handle:step(
		surfacePos: Vec3,
		playerFrame: TangentFrame,
		vel: Vec3,
		grounded: boolean,
		pitchInputDelta: number,
		wrapShift: Vec3,
		params: FieldParams,
		dt: number
	)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end

		if smoothedCamPos ~= nil and Vec3.magSq(wrapShift) > 1 then
			smoothedCamPos = Vec3.add(smoothedCamPos, wrapShift)
		end

		pitchAngle = math.clamp(pitchAngle + pitchInputDelta, -0.35, 0.85)

		-- Smoothly align camera UpVector to manifold normal (faster on surface, gentler across aerial jumps)
		local upLambda = if grounded
			then GyroidConfig.CameraUpSmoothGrounded
			else GyroidConfig.CameraUpSmoothAirborne
		local upAlpha = 1 - math.exp(-upLambda * dt)
		local nextUp = Vec3.slerpUnit(smoothedFrame.up, playerFrame.up, upAlpha)
		smoothedFrame = ParallelFrame.transport(smoothedFrame, nextUp)

		-- Track player's yaw heading smoothly onto the camera's tangent plane
		local targetFwdOnCamPlane = Vec3.safeUnit(
			Vec3.projectOnPlane(playerFrame.forward, smoothedFrame.up),
			smoothedFrame.forward
		)
		local yawAlpha = 1 - math.exp(-14 * dt)
		local blendedFwd = Vec3.slerpUnit(smoothedFrame.forward, targetFwdOnCamPlane, yawAlpha)
		smoothedFrame = ParallelFrame.fromUpAndHint(smoothedFrame.up, blendedFwd)

		local focusPos =
			Vec3.addScaled(surfacePos, playerFrame.up, GyroidConfig.CameraLookAheadHeight)

		-- Compute boom direction pitched above `-smoothedFrame.forward`
		local cosP = math.cos(pitchAngle)
		local sinP = math.sin(pitchAngle)
		local boomBack =
			Vec3.add(Vec3.scale(smoothedFrame.forward, -cosP), Vec3.scale(smoothedFrame.up, sinP))
		boomBack = Vec3.safeUnit(boomBack, smoothedFrame.up)

		local desiredDist = GyroidConfig.CameraDistance
		-- Analytic field occlusion pull-in so solid gyroid arches never block the player silhouette
		local safeDist = desiredDist
		local samples = 6
		for i = 1, samples do
			local testDist = desiredDist * (i / samples)
			local testPos = Vec3.add(
				Vec3.addScaled(
					focusPos,
					smoothedFrame.up,
					GyroidConfig.CameraHeight * (testDist / desiredDist) * 0.35
				),
				Vec3.scale(boomBack, testDist)
			)
			if GyroidField.evaluate(testPos, params) < 0.09 then
				safeDist = math.max(5.5, desiredDist * ((i - 1) / samples))
				break
			end
		end

		local idealCamPos = Vec3.add(
			Vec3.addScaled(focusPos, smoothedFrame.up, GyroidConfig.CameraHeight * 0.32),
			Vec3.scale(boomBack, safeDist)
		)

		if smoothedCamPos == nil then
			smoothedCamPos = idealCamPos
		else
			local posAlpha = 1 - math.exp(-GyroidConfig.CameraPosSmooth * dt)
			smoothedCamPos = Vec3.lerp(smoothedCamPos, idealCamPos, posAlpha)
		end

		local camPos = smoothedCamPos :: Vec3
		local lookDir = Vec3.safeUnit(Vec3.sub(focusPos, camPos), smoothedFrame.forward)
		local camRight = Vec3.safeUnit(Vec3.cross(lookDir, smoothedFrame.up), smoothedFrame.right)
		local camOrthoUp = Vec3.safeUnit(Vec3.cross(camRight, lookDir), smoothedFrame.up)

		camera.CFrame = CFrame.fromMatrix(
			Vector3.new(camPos.x, camPos.y, camPos.z),
			Vector3.new(camRight.x, camRight.y, camRight.z),
			Vector3.new(camOrthoUp.x, camOrthoUp.y, camOrthoUp.z),
			Vector3.new(-lookDir.x, -lookDir.y, -lookDir.z)
		)

		local speed = Vec3.mag(vel)
		local speedT = math.clamp((speed - 35) / 85, 0, 1)
		local targetFov = GyroidConfig.BaseFov
			+ (GyroidConfig.MaxFov - GyroidConfig.BaseFov) * speedT
		smoothedFov += (targetFov - smoothedFov) * (1 - math.exp(-8 * dt))
		camera.FieldOfView = smoothedFov
	end

	return handle
end

return ManifoldCamera
