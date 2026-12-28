--!strict

local WorldConfig = require("../Config/WorldConfig")
local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3

export type TargetKind =
	"ExpensiveCar"
	| "MovingCar"
	| "Pedestrian"
	| "CleanWindow"
	| "CafeTable"
	| "Ground"

export type ProjectileState = {
	position: Vec3,
	velocity: Vec3,
	age: number,
}

local Ballistics = {}

local TARGET_POINTS: { [TargetKind]: number } = {
	ExpensiveCar = 50,
	MovingCar = 75,
	Pedestrian = 40,
	CleanWindow = 35,
	CafeTable = 30,
	Ground = 0,
}

local TARGET_ATTENTION: { [TargetKind]: number } = {
	ExpensiveCar = 12,
	MovingCar = 10,
	Pedestrian = 18,
	CleanWindow = 8,
	CafeTable = 15,
	Ground = 0,
}

function Ballistics.stepDropping(state: ProjectileState, wind: Vec3, dt: number): ProjectileState
	local safeDt = math.clamp(dt, 1 / 240, 0.1)
	local relVel = Vec3.sub(state.velocity, wind)
	local airDrag = Vec3.scale(relVel, -0.35)
	local gravity = Vec3.new(0, -WorldConfig.GRAVITY * 0.9, 0)
	local accel = Vec3.add(gravity, airDrag)

	local newVel = Vec3.add(state.velocity, Vec3.scale(accel, safeDt))
	local newPos = Vec3.add(state.position, Vec3.scale(newVel, safeDt))
	return {
		position = newPos,
		velocity = newVel,
		age = state.age + safeDt,
	}
end

function Ballistics.getTargetReward(kind: TargetKind): (number, number)
	return TARGET_POINTS[kind] or 0, TARGET_ATTENTION[kind] or 0
end

return Ballistics
