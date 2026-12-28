--!strict

local Types = require("./Types")
local Vec3 = require("./Vec3")

type Vec3 = Types.Vec3
type TangentFrame = Types.TangentFrame

local ParallelFrame = {}

-- Builds a right-handed orthonormal tangent basis where:
--   right = forward x up
--   forward = up x right
function ParallelFrame.fromUpAndHint(upUnit: Vec3, forwardHint: Vec3?): TangentFrame
	local up = Vec3.safeUnit(upUnit, Vec3.yAxis)
	local hint = forwardHint or Vec3.zAxis
	local projected = Vec3.projectOnPlane(hint, up)

	if Vec3.magSq(projected) < 1e-8 then
		local alt = if math.abs(up.z) < 0.8 then Vec3.zAxis else Vec3.xAxis
		projected = Vec3.projectOnPlane(alt, up)
	end

	local forward = Vec3.safeUnit(projected, Vec3.zAxis)
	local right = Vec3.safeUnit(Vec3.cross(forward, up), Vec3.xAxis)
	-- Final cross guarantees machine-precision orthogonality
	forward = Vec3.safeUnit(Vec3.cross(up, right), forward)

	return {
		up = up,
		forward = forward,
		right = right,
	}
end

-- Parallel-transports `frame` along the minimal-angle rotation from `frame.up` to `newUpUnit`.
-- Eliminates gimbal lock across walls, vertical loops, and inverted ceilings.
function ParallelFrame.transport(frame: TangentFrame, newUpUnit: Vec3): TangentFrame
	local newUp = Vec3.safeUnit(newUpUnit, frame.up)
	local transportedForward = Vec3.rotateBetweenUnitVectors(frame.up, newUp, frame.forward)
	return ParallelFrame.fromUpAndHint(newUp, transportedForward)
end

-- Positive `yawRightRadians` turns the heading toward `+frame.right`.
function ParallelFrame.applyYaw(frame: TangentFrame, yawRightRadians: number): TangentFrame
	if math.abs(yawRightRadians) < 1e-9 then
		return frame
	end
	local rotatedForward = Vec3.rotateAroundAxis(frame.forward, frame.up, -yawRightRadians)
	return ParallelFrame.fromUpAndHint(frame.up, rotatedForward)
end

function ParallelFrame.slerp(a: TangentFrame, b: TangentFrame, alpha: number): TangentFrame
	local t = math.clamp(alpha, 0, 1)
	local blendedUp = Vec3.slerpUnit(a.up, b.up, t)
	local aAlignedForward = Vec3.rotateBetweenUnitVectors(a.up, blendedUp, a.forward)
	local bAlignedForward = Vec3.rotateBetweenUnitVectors(b.up, blendedUp, b.forward)
	local blendedForward = Vec3.slerpUnit(
		Vec3.safeUnit(aAlignedForward, b.forward),
		Vec3.safeUnit(bAlignedForward, b.forward),
		t
	)
	return ParallelFrame.fromUpAndHint(blendedUp, blendedForward)
end

return ParallelFrame
