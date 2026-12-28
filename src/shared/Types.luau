--!strict

local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3
export type ColorRGB = Vec3.ColorRGB

export type MutatorId = "Standard" | "Cathedral" | "LowGravity" | "Breathing" | "HyperSpeed"

export type FieldParams = {
	torusSize: number,
	harmonicsX: number,
	harmonicsY: number,
	harmonicsZ: number,
	levelOffset: number,
	gravity: number,
	speedScale: number,
}

export type TangentFrame = {
	up: Vec3,
	forward: Vec3,
	right: Vec3,
}

export type ControllerInput = {
	moveForward: number,
	moveRight: number,
	jumpPressed: boolean,
	yawDelta: number,
	dt: number,
}

export type MotionState = {
	pos: Vec3,
	vel: Vec3,
	frame: TangentFrame,
	grounded: boolean,
	boostTimer: number,
	boostSpeedFloor: number,
	speedCapBonus: number,
	airTime: number,
	wrapOffset: Vec3,
}

export type MeshBuffer = {
	vertices: { Vec3 },
	normals: { Vec3 },
	colors: { ColorRGB },
	triangles: { number }, -- Flat 1-based triplets (i0, i1, i2)
}

export type CoinNode = {
	id: number,
	pos: Vec3,
	up: Vec3,
	ribbonId: number,
	active: boolean,
	respawnTimer: number,
}

export type BoostPad = {
	id: number,
	pos: Vec3,
	up: Vec3,
	forward: Vec3,
	radius: number,
	boostSpeed: number,
}

export type Role = "Runner" | "Chaser"

export type ParticipantState = {
	id: string,
	displayName: string,
	isBot: boolean,
	role: Role,
	score: number,
	streakCount: number,
	multiplier: number,
	streakTimer: number,
	jackpot: number,
	tagImmunityTimer: number,
	boostPadCooldown: number,
	motion: MotionState,
	botSeed: number,
	botJumpCooldown: number,
}

export type MatchPhase = "Active" | "Intermission"

export type TagEventInfo = {
	chaserId: string,
	chaserName: string,
	victimId: string,
	victimName: string,
	stolenJackpot: number,
}

export type MutatorSpec = {
	id: MutatorId,
	title: string,
	subtitle: string,
	harmonicsX: number,
	harmonicsY: number,
	harmonicsZ: number,
	baseLevelOffset: number,
	breathingAmplitude: number,
	breathingFrequency: number,
	gravity: number,
	speedScale: number,
}

return nil
