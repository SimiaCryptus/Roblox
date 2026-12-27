--!strict

local GravityMath = require("./GravityMath")
local Types = require("./Types")

type RoomArchetype = Types.RoomArchetype
type Int3 = Types.Int3
type Vec3 = Types.Vec3

local RoomArchetypes = {}

local function i3(x: number, y: number, z: number): Int3
	return GravityMath.int3(x, y, z)
end

local function v3(x: number, y: number, z: number): Vec3
	return GravityMath.vec3(x, y, z)
end

local CATALOG: { RoomArchetype } = {
	{
		id = "RelativityAtrium",
		name = "Relativity Grand Atrium",
		category = "Atrium",
		cells = {
			i3(0, 0, 0),
			i3(1, 0, 0),
			i3(0, 1, 0),
			i3(1, 1, 0),
			i3(0, 0, 1),
			i3(1, 0, 1),
			i3(0, 1, 1),
			i3(1, 1, 1),
		},
		walkableDowns = { "NegY", "PosX", "PosY", "NegZ" },
		internalTransitions = {
			{ fromDown = "NegY", toDown = "PosX", kind = "Fold90" },
			{ fromDown = "PosX", toDown = "PosY", kind = "Fold90" },
			{ fromDown = "PosY", toDown = "NegZ", kind = "Fold90" },
			{ fromDown = "NegZ", toDown = "NegY", kind = "Fold90" },
		},
		leapEdges = {
			{ fromDown = "NegY", toDown = "NegZ", anchorPos = v3(0.5, 0.2, 0.2) },
			{ fromDown = "PosX", toDown = "NegZ", anchorPos = v3(0.8, 0.5, 0.2) },
		},
		sockets = {
			{
				id = "A_W0",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegX",
				localDown = "NegY",
				widthClass = "Stair",
			},
			{
				id = "A_W1",
				cellOffset = i3(0, 1, 0),
				exitNormal = "NegX",
				localDown = "NegZ",
				widthClass = "Balcony",
			},
			{
				id = "A_E0",
				cellOffset = i3(1, 0, 1),
				exitNormal = "PosX",
				localDown = "PosY",
				widthClass = "Balcony",
			},
			{
				id = "A_E1",
				cellOffset = i3(1, 1, 1),
				exitNormal = "PosX",
				localDown = "NegZ",
				widthClass = "Stair",
			},
			{
				id = "A_S0",
				cellOffset = i3(0, 0, 1),
				exitNormal = "PosZ",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "A_S1",
				cellOffset = i3(1, 1, 1),
				exitNormal = "PosZ",
				localDown = "PosX",
				widthClass = "Balcony",
			},
			{
				id = "A_N0",
				cellOffset = i3(1, 0, 0),
				exitNormal = "NegZ",
				localDown = "PosX",
				widthClass = "Door",
			},
			{
				id = "A_T0",
				cellOffset = i3(0, 1, 1),
				exitNormal = "PosY",
				localDown = "NegZ",
				widthClass = "Stair",
			},
			{
				id = "A_B0",
				cellOffset = i3(1, 0, 0),
				exitNormal = "NegY",
				localDown = "PosX",
				widthClass = "Stair",
			},
		},
		coinSlots = {
			{ localPos = v3(0.2, -0.32, 0.2), localDown = "NegY", kind = "Trail" },
			{ localPos = v3(1.32, 0.5, 0.8), localDown = "PosX", kind = "Trail" },
			{ localPos = v3(0.7, 1.32, 0.7), localDown = "PosY", kind = "Trail" },
			{ localPos = v3(0.5, 0.5, 0.5), localDown = "NegY", kind = "Keystone" },
			{ localPos = v3(0.8, 0.8, 0.2), localDown = "NegZ", kind = "Keystone" },
		},
		hasShrine = false,
		hasVault = true,
		landmark = "Astrolabe",
	},
	{
		id = "GrandVaultHall",
		name = "Orthogonal Vault Hall",
		category = "Vault",
		cells = {
			i3(0, 0, 0),
			i3(1, 0, 0),
			i3(0, 0, 1),
			i3(1, 0, 1),
		},
		walkableDowns = { "NegY", "PosX", "PosY" },
		internalTransitions = {
			{ fromDown = "NegY", toDown = "PosX", kind = "Fold90" },
			{ fromDown = "PosX", toDown = "PosY", kind = "Fold90" },
			{ fromDown = "PosY", toDown = "NegY", kind = "Twist180" },
		},
		leapEdges = {
			{ fromDown = "NegY", toDown = "PosX", anchorPos = v3(0.8, 0.0, 0.5) },
		},
		sockets = {
			{
				id = "V_W0",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegX",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "V_E0",
				cellOffset = i3(1, 0, 1),
				exitNormal = "PosX",
				localDown = "PosY",
				widthClass = "Balcony",
			},
			{
				id = "V_N0",
				cellOffset = i3(1, 0, 0),
				exitNormal = "NegZ",
				localDown = "PosX",
				widthClass = "Stair",
			},
			{
				id = "V_S0",
				cellOffset = i3(0, 0, 1),
				exitNormal = "PosZ",
				localDown = "PosY",
				widthClass = "Stair",
			},
			{
				id = "V_T0",
				cellOffset = i3(1, 0, 0),
				exitNormal = "PosY",
				localDown = "PosX",
				widthClass = "Door",
			},
		},
		coinSlots = {
			{ localPos = v3(0.3, -0.32, 0.4), localDown = "NegY", kind = "Trail" },
			{ localPos = v3(1.32, 0.0, 0.6), localDown = "PosX", kind = "Trail" },
			{ localPos = v3(0.5, 0.1, 0.5), localDown = "PosY", kind = "Keystone" },
		},
		hasShrine = false,
		hasVault = true,
		landmark = "Tribar",
	},
	{
		id = "DoubleHelixLanding",
		name = "Double-Helix Stairwell",
		category = "Stair",
		cells = {
			i3(0, 0, 0),
			i3(0, 1, 0),
		},
		walkableDowns = { "NegY", "PosX", "PosY" },
		internalTransitions = {
			{ fromDown = "NegY", toDown = "PosX", kind = "Fold90" },
			{ fromDown = "PosX", toDown = "PosY", kind = "Fold90" },
			{ fromDown = "PosY", toDown = "NegY", kind = "Twist180" },
		},
		leapEdges = {},
		sockets = {
			{
				id = "DH_N0",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegZ",
				localDown = "NegY",
				widthClass = "Stair",
			},
			{
				id = "DH_S1",
				cellOffset = i3(0, 1, 0),
				exitNormal = "PosZ",
				localDown = "PosX",
				widthClass = "Stair",
			},
			{
				id = "DH_W1",
				cellOffset = i3(0, 1, 0),
				exitNormal = "NegX",
				localDown = "PosY",
				widthClass = "Balcony",
			},
			{
				id = "DH_T1",
				cellOffset = i3(0, 1, 0),
				exitNormal = "PosY",
				localDown = "PosX",
				widthClass = "Door",
			},
		},
		coinSlots = {
			{ localPos = v3(0.0, 0.2, 0.0), localDown = "PosX", kind = "Trail" },
			{ localPos = v3(0.0, 0.8, 0.0), localDown = "PosY", kind = "Keystone" },
		},
		hasShrine = false,
		hasVault = false,
		landmark = "None",
	},
	{
		id = "FoldedStairwell",
		name = "Escher Folded Stairwell",
		category = "Stair",
		cells = {
			i3(0, 0, 0),
			i3(0, 1, 0),
		},
		walkableDowns = { "NegY", "PosZ" },
		internalTransitions = {
			{ fromDown = "NegY", toDown = "PosZ", kind = "Fold90" },
		},
		leapEdges = {
			{ fromDown = "NegY", toDown = "PosZ", anchorPos = v3(0.0, 0.4, 0.25) },
		},
		sockets = {
			{
				id = "FS_N0",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegZ",
				localDown = "NegY",
				widthClass = "Stair",
			},
			{
				id = "FS_W0",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegX",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "FS_T1",
				cellOffset = i3(0, 1, 0),
				exitNormal = "PosY",
				localDown = "PosZ",
				widthClass = "Stair",
			},
			{
				id = "FS_E1",
				cellOffset = i3(0, 1, 0),
				exitNormal = "PosX",
				localDown = "PosZ",
				widthClass = "Door",
			},
		},
		coinSlots = {
			{ localPos = v3(0.0, -0.32, -0.1), localDown = "NegY", kind = "Trail" },
			{ localPos = v3(0.0, 0.8, 0.32), localDown = "PosZ", kind = "Trail" },
		},
		hasShrine = false,
		hasVault = false,
		landmark = "None",
	},
	{
		id = "CloisterGallery",
		name = "Perpendicular Cloister",
		category = "Chamber",
		cells = {
			i3(0, 0, 0),
			i3(1, 0, 0),
		},
		walkableDowns = { "NegY", "PosZ", "PosY" },
		internalTransitions = {
			{ fromDown = "NegY", toDown = "PosZ", kind = "Fold90" },
			{ fromDown = "PosZ", toDown = "PosY", kind = "Fold90" },
			{ fromDown = "PosY", toDown = "NegY", kind = "Twist180" },
		},
		leapEdges = {
			{ fromDown = "NegY", toDown = "PosZ", anchorPos = v3(0.5, 0.0, 0.25) },
		},
		sockets = {
			{
				id = "CG_W0",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegX",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "CG_E0",
				cellOffset = i3(1, 0, 0),
				exitNormal = "PosX",
				localDown = "PosZ",
				widthClass = "Balcony",
			},
			{
				id = "CG_N0",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegZ",
				localDown = "PosY",
				widthClass = "Door",
			},
			{
				id = "CG_T1",
				cellOffset = i3(1, 0, 0),
				exitNormal = "PosY",
				localDown = "PosZ",
				widthClass = "Stair",
			},
		},
		coinSlots = {
			{ localPos = v3(0.2, -0.32, 0.0), localDown = "NegY", kind = "Trail" },
			{ localPos = v3(0.8, 0.0, 0.32), localDown = "PosZ", kind = "Trail" },
			{ localPos = v3(0.5, 0.1, 0.0), localDown = "PosY", kind = "Keystone" },
		},
		hasShrine = false,
		hasVault = false,
		landmark = "None",
	},
	{
		id = "MobiusBridge",
		name = "Mobius Inversion Span",
		category = "Twist",
		cells = {
			i3(0, 0, 0),
			i3(1, 0, 0),
		},
		walkableDowns = { "NegY", "PosY" },
		internalTransitions = {
			{ fromDown = "NegY", toDown = "PosY", kind = "Twist180" },
		},
		leapEdges = {},
		sockets = {
			{
				id = "MB_W0",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegX",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "MB_E1",
				cellOffset = i3(1, 0, 0),
				exitNormal = "PosX",
				localDown = "PosY",
				widthClass = "Door",
			},
			{
				id = "MB_S0",
				cellOffset = i3(0, 0, 0),
				exitNormal = "PosZ",
				localDown = "NegY",
				widthClass = "Balcony",
			},
			{
				id = "MB_N1",
				cellOffset = i3(1, 0, 0),
				exitNormal = "NegZ",
				localDown = "PosY",
				widthClass = "Balcony",
			},
		},
		coinSlots = {
			{ localPos = v3(0.15, -0.32, 0.0), localDown = "NegY", kind = "Trail" },
			{ localPos = v3(0.85, 0.32, 0.0), localDown = "PosY", kind = "Trail" },
			{ localPos = v3(0.5, 0.0, 0.0), localDown = "PosY", kind = "Keystone" },
		},
		hasShrine = false,
		hasVault = false,
		landmark = "None",
	},
	{
		id = "TwistArchway",
		name = "Escher Twist Threshold",
		category = "Twist",
		cells = {
			i3(0, 0, 0),
		},
		walkableDowns = { "NegY", "PosX" },
		internalTransitions = {
			{ fromDown = "NegY", toDown = "PosX", kind = "Fold90" },
		},
		leapEdges = {
			{ fromDown = "NegY", toDown = "PosX", anchorPos = v3(0.25, -0.25, 0.0) },
		},
		sockets = {
			{
				id = "TA_N",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegZ",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "TA_W",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegX",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "TA_S",
				cellOffset = i3(0, 0, 0),
				exitNormal = "PosZ",
				localDown = "PosX",
				widthClass = "Door",
			},
			{
				id = "TA_T",
				cellOffset = i3(0, 0, 0),
				exitNormal = "PosY",
				localDown = "PosX",
				widthClass = "Stair",
			},
		},
		coinSlots = {
			{ localPos = v3(0.0, -0.32, 0.0), localDown = "NegY", kind = "Trail" },
			{ localPos = v3(0.32, 0.0, 0.0), localDown = "PosX", kind = "Trail" },
		},
		hasShrine = false,
		hasVault = false,
		landmark = "None",
	},
	{
		id = "SundialShrineNode",
		name = "Sundial Banking Sanctuary",
		category = "Shrine",
		cells = {
			i3(0, 0, 0),
		},
		walkableDowns = { "NegY", "PosX", "PosZ" },
		internalTransitions = {
			{ fromDown = "NegY", toDown = "PosX", kind = "Fold90" },
			{ fromDown = "PosX", toDown = "PosZ", kind = "Fold90" },
			{ fromDown = "PosZ", toDown = "NegY", kind = "Fold90" },
		},
		leapEdges = {},
		sockets = {
			{
				id = "SS_NX",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegX",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "SS_PX",
				cellOffset = i3(0, 0, 0),
				exitNormal = "PosX",
				localDown = "PosZ",
				widthClass = "Door",
			},
			{
				id = "SS_NY",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegY",
				localDown = "PosX",
				widthClass = "Stair",
			},
			{
				id = "SS_PY",
				cellOffset = i3(0, 0, 0),
				exitNormal = "PosY",
				localDown = "PosZ",
				widthClass = "Stair",
			},
			{
				id = "SS_NZ",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegZ",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "SS_PZ",
				cellOffset = i3(0, 0, 0),
				exitNormal = "PosZ",
				localDown = "PosX",
				widthClass = "Door",
			},
		},
		coinSlots = {
			{ localPos = v3(0.0, 0.0, 0.0), localDown = "NegY", kind = "Keystone" },
		},
		hasShrine = true,
		hasVault = false,
		landmark = "Sundial",
	},
	{
		id = "TriAxisCrossing",
		name = "Tri-Axis Escher Crossing",
		category = "Chamber",
		cells = {
			i3(0, 0, 0),
		},
		walkableDowns = { "NegY", "PosX", "PosZ" },
		internalTransitions = {
			{ fromDown = "NegY", toDown = "PosX", kind = "Fold90" },
			{ fromDown = "PosX", toDown = "PosZ", kind = "Fold90" },
			{ fromDown = "PosZ", toDown = "NegY", kind = "Fold90" },
		},
		leapEdges = {},
		sockets = {
			{
				id = "TC_NX",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegX",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "TC_PX",
				cellOffset = i3(0, 0, 0),
				exitNormal = "PosX",
				localDown = "PosZ",
				widthClass = "Door",
			},
			{
				id = "TC_NY",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegY",
				localDown = "PosX",
				widthClass = "Stair",
			},
			{
				id = "TC_PY",
				cellOffset = i3(0, 0, 0),
				exitNormal = "PosY",
				localDown = "PosZ",
				widthClass = "Stair",
			},
			{
				id = "TC_NZ",
				cellOffset = i3(0, 0, 0),
				exitNormal = "NegZ",
				localDown = "NegY",
				widthClass = "Door",
			},
			{
				id = "TC_PZ",
				cellOffset = i3(0, 0, 0),
				exitNormal = "PosZ",
				localDown = "PosX",
				widthClass = "Door",
			},
		},
		coinSlots = {
			{ localPos = v3(0.0, -0.32, 0.0), localDown = "NegY", kind = "Trail" },
			{ localPos = v3(0.32, 0.0, 0.0), localDown = "PosX", kind = "Trail" },
			{ localPos = v3(0.0, 0.0, 0.32), localDown = "PosZ", kind = "Trail" },
		},
		hasShrine = false,
		hasVault = false,
		landmark = "None",
	},
}

local BY_ID: { [string]: RoomArchetype } = {}
for _, arch in CATALOG do
	BY_ID[arch.id] = arch
end

RoomArchetypes.CATALOG = CATALOG

function RoomArchetypes.getById(id: string): RoomArchetype
	local found = BY_ID[id]
	assert(found ~= nil, `Unknown RoomArchetype id: {id}`)
	return found
end

return RoomArchetypes
