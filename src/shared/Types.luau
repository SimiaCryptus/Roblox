--!strict

export type UnitAxis = "PosX" | "NegX" | "PosY" | "NegY" | "PosZ" | "NegZ"

export type AxisPair = "X" | "Y" | "Z"

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type Int3 = {
	x: number,
	y: number,
	z: number,
}

export type Basis3 = {
	right: Vec3,
	up: Vec3,
	back: Vec3,
}

export type Quat = {
	x: number,
	y: number,
	z: number,
	w: number,
}

export type ComfortMode = "SmoothFlow" | "CrispSnap"

export type SocketWidth = "Door" | "Stair" | "Balcony"

export type ConnectorKind = "Flat" | "Fold90" | "Twist180"

export type LandmarkKind = "Astrolabe" | "Tribar" | "Sundial" | "Belltower" | "None"

export type CoinKind = "Trail" | "Keystone" | "VaultReward"

export type GameMode = "SoloHeist" | "EscherHunt" | "RelativityInfection" | "CrownAndCoin"

export type PlayerRole = "Runner" | "Seeker" | "Caged" | "Crowned" | "Escaped"

export type RoomCategory = "Atrium" | "Stair" | "Twist" | "Chamber" | "Shrine" | "Vault"

export type ArchetypeSocket = {
	id: string,
	cellOffset: Int3,
	exitNormal: UnitAxis,
	localDown: UnitAxis,
	widthClass: SocketWidth,
}

export type CoinSlot = {
	localPos: Vec3,
	localDown: UnitAxis,
	kind: CoinKind,
}

export type LeapEdgeDef = {
	fromDown: UnitAxis,
	toDown: UnitAxis,
	anchorPos: Vec3,
}

export type RoomArchetype = {
	id: string,
	name: string,
	category: RoomCategory,
	cells: { Int3 },
	walkableDowns: { UnitAxis },
	sockets: { ArchetypeSocket },
	internalTransitions: { { fromDown: UnitAxis, toDown: UnitAxis, kind: ConnectorKind } },
	leapEdges: { LeapEdgeDef },
	coinSlots: { CoinSlot },
	hasShrine: boolean,
	hasVault: boolean,
	landmark: LandmarkKind,
}

export type PlacedSocket = {
	socketId: string,
	roomId: number,
	worldCell: Int3,
	neighborCell: Int3,
	exitNormal: UnitAxis,
	localDown: UnitAxis,
	widthClass: SocketWidth,
	connectedRoomId: number?,
	connectedSocketId: string?,
	connectorKind: ConnectorKind?,
}

export type PlacedRoom = {
	id: number,
	archetypeId: string,
	category: RoomCategory,
	originCell: Int3,
	rotationIndex: number,
	basis: Basis3,
	worldCells: { Int3 },
	walkableDowns: { UnitAxis },
	sockets: { PlacedSocket },
	landmark: LandmarkKind,
	hasShrine: boolean,
	hasVault: boolean,
}

export type WorldConnection = {
	fromRoomId: number,
	fromSocketId: string,
	fromDown: UnitAxis,
	toRoomId: number,
	toSocketId: string,
	toDown: UnitAxis,
	kind: ConnectorKind,
	worldMidpoint: Vec3,
}

export type SpawnedCoin = {
	id: number,
	roomId: number,
	worldPos: Vec3,
	downAxis: UnitAxis,
	kind: CoinKind,
	value: number,
	collected: boolean,
}

export type ShrineNode = {
	id: number,
	roomId: number,
	worldPos: Vec3,
	downAxis: UnitAxis,
}

export type VaultPlate = {
	plateIndex: number,
	worldPos: Vec3,
	downAxis: UnitAxis,
	activatedAt: number?,
	activatedBy: string?,
}

export type RelativityVault = {
	id: number,
	roomId: number,
	worldPos: Vec3,
	rewardValue: number,
	unlocked: boolean,
	plates: { VaultPlate },
}

export type PrismCage = {
	id: number,
	roomId: number,
	cagePos: Vec3,
	cageDown: UnitAxis,
	releasePlatePos: Vec3,
	releasePlateDown: UnitAxis,
	occupantIds: { string },
}

export type ExitPrism = {
	id: number,
	roomId: number,
	worldPos: Vec3,
	downAxis: UnitAxis,
	open: boolean,
}

export type StateNodeKey = string

export type StateEdge = {
	toKey: StateNodeKey,
	toRoomId: number,
	toDown: UnitAxis,
	cost: number,
	viaLeap: boolean,
}

export type StateNode = {
	key: StateNodeKey,
	roomId: number,
	downAxis: UnitAxis,
	worldPos: Vec3,
	edges: { StateEdge },
}

export type WorldInvariantsReport = {
	valid: boolean,
	noCellOverlap: boolean,
	maxCoplanarRun: number,
	coplanarBoundOk: boolean,
	allSixAxesPresent: boolean,
	axisCounts: { [UnitAxis]: number },
	minAxisShare: number,
	atriumHolonomyOk: boolean,
	multiAxisHubsOk: boolean,
	stronglyConnected: boolean,
	minOutDegree: number,
	antiTrapDegreeOk: boolean,
	failureReasons: { string },
}

export type GeneratedWorld = {
	seed: number,
	cellSize: number,
	rooms: { PlacedRoom },
	connections: { WorldConnection },
	coins: { SpawnedCoin },
	shrines: { ShrineNode },
	vaults: { RelativityVault },
	cages: { PrismCage },
	exits: { ExitPrism },
	report: WorldInvariantsReport,
}

local Types = {}
return Types
