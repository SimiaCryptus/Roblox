--!strict

local SpeciesConfig = require("../Config/SpeciesConfig")
local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3
export type SpeciesDef = SpeciesConfig.SpeciesDef

export type ClimbInput = {
	forward: number, -- -1..1
	right: number, -- -1..1
	sprint: boolean,
}

local ClimbLogic = {}

function ClimbLogic.computeClimbVelocity(
	species: SpeciesDef,
	surfaceNormal: Vec3,
	cameraRight: Vec3,
	input: ClimbInput
): Vec3
	if not species.ground.canClimb then
		return Vec3.ZERO
	end

	local n = Vec3.unit(surfaceNormal)
	-- Derive surface-aligned up & right axes
	local surfRight = Vec3.unit(Vec3.projectOnPlane(cameraRight, n))
	if Vec3.magnitudeSq(surfRight) < 1e-4 then
		surfRight = Vec3.unit(Vec3.cross(Vec3.UP, n))
	end
	local surfUp = Vec3.unit(Vec3.cross(n, surfRight))

	local dir = Vec3.add(Vec3.scale(surfUp, input.forward), Vec3.scale(surfRight, input.right))
	if Vec3.magnitudeSq(dir) < 1e-4 then
		return Vec3.ZERO
	end

	local speed = species.ground.climbSpeed
	if input.sprint then
		speed *= 1.32
	end
	return Vec3.scale(Vec3.unit(dir), speed)
end

function ClimbLogic.computeLeapVelocity(
	species: SpeciesDef,
	surfaceNormal: Vec3,
	aimDirection: Vec3
): Vec3
	local aim = Vec3.unit(aimDirection)
	local normalKick = Vec3.scale(Vec3.unit(surfaceNormal), species.ground.jumpSpeed * 0.45)
	local directedLeap = Vec3.scale(aim, species.ground.jumpSpeed * 0.95)
	local verticalLift = Vec3.new(0, species.ground.jumpSpeed * 0.35, 0)
	return Vec3.add(Vec3.add(normalKick, directedLeap), verticalLift)
end

function ClimbLogic.applyTailStabilization(
	species: SpeciesDef,
	currentVelocity: Vec3,
	wishDir: Vec3,
	dt: number
): Vec3
	local authority = species.ground.tailAirControl
	if authority <= 0 or Vec3.magnitudeSq(wishDir) < 1e-4 then
		return currentVelocity
	end

	local steer =
		Vec3.scale(Vec3.unit(Vec3.horizontal(wishDir)), 28 * authority * math.clamp(dt, 0, 0.1))
	return Vec3.add(currentVelocity, steer)
end

-- Check whether a leaping squirrel can physically land on a passing bird
function ClimbLogic.canMountBird(
	riderSpecies: SpeciesDef,
	riderPos: Vec3,
	birdPos: Vec3,
	birdBodySize: number
): boolean
	if not riderSpecies.ground.canMountBirds then
		return false
	end
	local dist = Vec3.distance(riderPos, birdPos)
	local verticalOffset = riderPos.y - birdPos.y
	return dist <= (birdBodySize + 3.2) and verticalOffset >= -1.0
end

return ClimbLogic
