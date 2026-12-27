--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GravityMath = require(ReplicatedStorage.Shared.GravityMath)
local RobloxAdapter = require(ReplicatedStorage.Shared.RobloxAdapter)
local RoomArchetypes = require(ReplicatedStorage.Shared.RoomArchetypes)
local StateGraph = require(ReplicatedStorage.Shared.StateGraph)
local Types = require(ReplicatedStorage.Shared.Types)

type UnitAxis = Types.UnitAxis
type Int3 = Types.Int3
type Vec3 = Types.Vec3
type Basis3 = Types.Basis3
type PlacedRoom = Types.PlacedRoom
type PlacedSocket = Types.PlacedSocket
type GeneratedWorld = Types.GeneratedWorld

local WorldBuilder = {}

local WALL_THICKNESS = 1.5
local PILASTER_WIDTH = 3.6

local function makePart(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

local function faceBasisForNormal(outwardAxis: UnitAxis, preferredDown: UnitAxis?): Basis3
	local normalVec = GravityMath.axisToVec3(outwardAxis)
	local upAxis: UnitAxis
	if preferredDown ~= nil and GravityMath.areOrthogonalAxes(outwardAxis, preferredDown) then
		upAxis = GravityMath.oppositeAxis(preferredDown)
	else
		local orthos = GravityMath.getOrthogonalAxes(outwardAxis)
		upAxis = orthos[1]
	end
	local upVec = GravityMath.axisToVec3(upAxis)
	local rightVec = GravityMath.normalize(GravityMath.cross(upVec, normalVec))
	return {
		right = rightVec,
		up = upVec,
		back = normalVec,
	}
end

local function roomContainsCell(room: PlacedRoom, target: Int3): boolean
	for _, c in room.worldCells do
		if GravityMath.int3Equals(c, target) then
			return true
		end
	end
	return false
end

local function findConnectedSocketOnFace(
	room: PlacedRoom,
	cell: Int3,
	faceAxis: UnitAxis
): PlacedSocket?
	for _, s in room.sockets do
		if
			s.connectedRoomId ~= nil
			and GravityMath.int3Equals(s.worldCell, cell)
			and s.exitNormal == faceAxis
		then
			return s
		end
	end
	return nil
end

local function isWalkableDownInRoom(room: PlacedRoom, axis: UnitAxis): boolean
	for _, d in room.walkableDowns do
		if d == axis then
			return true
		end
	end
	return false
end

local function buildWallFace(
	roomFolder: Folder,
	room: PlacedRoom,
	cell: Int3,
	faceAxis: UnitAxis,
	cellSize: number
)
	local connectedSocket = findConnectedSocketOnFace(room, cell, faceAxis)
	local cellCenter = RobloxAdapter.cellCenterToVec3(cell, cellSize)
	local faceNormal = GravityMath.axisToVec3(faceAxis)
	local halfCell = cellSize * 0.5
	local faceCenter =
		GravityMath.add(cellCenter, GravityMath.scale(faceNormal, halfCell - WALL_THICKNESS * 0.5))

	local isWalkableFloor = isWalkableDownInRoom(room, faceAxis)
	local surfaceColor = if isWalkableFloor
		then RobloxAdapter.axisSurfaceColor(faceAxis)
		else Color3.fromRGB(64, 68, 76)
	local surfaceMat = if isWalkableFloor then Enum.Material.Limestone else Enum.Material.Slate

	local basis =
		faceBasisForNormal(faceAxis, if connectedSocket then connectedSocket.localDown else nil)
	local baseCF = RobloxAdapter.toCFrame(faceCenter, basis)

	if connectedSocket == nil then
		local slab = makePart(
			`Face_{faceAxis}`,
			Vector3.new(cellSize, cellSize, WALL_THICKNESS),
			baseCF,
			surfaceColor,
			surfaceMat,
			roomFolder
		)
		slab:SetAttribute("ClaimableSurface", isWalkableFloor)
		if isWalkableFloor then
			local trim = makePart(
				`Trim_{faceAxis}`,
				Vector3.new(cellSize - 6, cellSize - 6, 0.2),
				baseCF * CFrame.new(0, 0, -WALL_THICKNESS * 0.5 - 0.04),
				RobloxAdapter.axisAccentColor(faceAxis),
				Enum.Material.Metal,
				roomFolder
			)
			trim.CanCollide = false
		end
	else
		-- Flush Escher gallery archway: floors/walls/ceilings run seamlessly across threshold with 0 lip!
		-- Frame only the outer wall thickness + clean corner stone pilasters so center 34+ studs stay wide open.
		local innerSpan = cellSize - WALL_THICKNESS * 2
		local pilasterOffset = innerSpan * 0.5 - PILASTER_WIDTH * 0.5

		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				local cornerPilaster = makePart(
					`PortalPilaster_{faceAxis}`,
					Vector3.new(PILASTER_WIDTH, PILASTER_WIDTH, WALL_THICKNESS + 0.6),
					baseCF * CFrame.new(sx * pilasterOffset, sy * pilasterOffset, 0),
					surfaceColor,
					surfaceMat,
					roomFolder
				)
				cornerPilaster:SetAttribute("ClaimableSurface", isWalkableFloor)
			end
		end

		-- Flush outer perimeter seal matching wall thickness so outer seams never show gaps
		local edgeOffset = halfCell - WALL_THICKNESS * 0.5
		makePart(
			`PortalEdgeL_{faceAxis}`,
			Vector3.new(WALL_THICKNESS, cellSize, WALL_THICKNESS),
			baseCF * CFrame.new(-edgeOffset, 0, 0),
			surfaceColor,
			surfaceMat,
			roomFolder
		)
		makePart(
			`PortalEdgeR_{faceAxis}`,
			Vector3.new(WALL_THICKNESS, cellSize, WALL_THICKNESS),
			baseCF * CFrame.new(edgeOffset, 0, 0),
			surfaceColor,
			surfaceMat,
			roomFolder
		)
		makePart(
			`PortalEdgeT_{faceAxis}`,
			Vector3.new(innerSpan, WALL_THICKNESS, WALL_THICKNESS),
			baseCF * CFrame.new(0, edgeOffset, 0),
			surfaceColor,
			surfaceMat,
			roomFolder
		)
		local floorStrip = makePart(
			`PortalEdgeB_{faceAxis}`,
			Vector3.new(innerSpan, WALL_THICKNESS, WALL_THICKNESS),
			baseCF * CFrame.new(0, -edgeOffset, 0),
			RobloxAdapter.axisSurfaceColor(connectedSocket.localDown),
			Enum.Material.Limestone,
			roomFolder
		)
		floorStrip:SetAttribute("ClaimableSurface", true)

		-- Thin recessed keystone arch bar overhead indicating this gallery's local Down
		local keystone = makePart(
			`PortalKeystone_{faceAxis}`,
			Vector3.new(innerSpan - PILASTER_WIDTH * 2, 0.7, 0.8),
			baseCF * CFrame.new(0, innerSpan * 0.5 - 0.35, 0),
			RobloxAdapter.axisAccentColor(connectedSocket.localDown),
			Enum.Material.Neon,
			roomFolder
		)
		keystone.CanCollide = false
	end
end

-- Corner-Tangent Concave Fillet Ramp: tucked neatly into the room corner/edge, tangent to both d1 and d2,
-- with continuous StepDownVector on every step so the 45-degree halfway section firmly grabs the player!
local function buildCornerFilletRamp(
	parent: Instance,
	roomCenter: Vec3,
	d1: UnitAxis,
	d2: UnitAxis,
	lateralOffset: number,
	extent1: number,
	extent2: number
)
	local v1 = GravityMath.axisToVec3(d1)
	local v2 = GravityMath.axisToVec3(d2)
	local lateral = GravityMath.normalize(GravityMath.cross(v1, v2))
	local baseOrigin = GravityMath.add(roomCenter, GravityMath.scale(lateral, lateralOffset))

	local maxTargetR = if math.max(extent1, extent2) > 30 then 19.0 else 13.5
	local radius = math.min(maxTargetR, math.min(extent1 - 2.0, extent2 - 2.0))
	radius = math.max(radius, 8.0)

	-- Center of curvature tangent to floor d1 (+extent1*v1) and wall d2 (+extent2*v2)
	local arcOrigin = GravityMath.add(
		baseOrigin,
		GravityMath.add(
			GravityMath.scale(v1, extent1 - radius),
			GravityMath.scale(v2, extent2 - radius)
		)
	)

	local numSteps = if radius > 16 then 16 else 12
	local arcLen = 0.5 * math.pi * radius
	local treadDepth = (arcLen / numSteps) + 1.15
	local treadThickness = 1.0

	for stepIdx = 1, numSteps do
		local t = (stepIdx - 0.5) / numSteps
		local theta = t * (math.pi * 0.5)

		-- Outward radial vector from arcOrigin toward corner
		local stepDown = GravityMath.normalize(
			GravityMath.add(
				GravityMath.scale(v1, math.cos(theta)),
				GravityMath.scale(v2, math.sin(theta))
			)
		)
		local stepUp = GravityMath.scale(stepDown, -1)
		local tangent = GravityMath.normalize(
			GravityMath.add(
				GravityMath.scale(v1, -math.sin(theta)),
				GravityMath.scale(v2, math.cos(theta))
			)
		)

		-- Offset by +treadThickness*0.5 along stepDown so top walking face of tread sits flush at radius!
		local surfacePos = GravityMath.add(arcOrigin, GravityMath.scale(stepDown, radius))
		local partCenter =
			GravityMath.add(surfacePos, GravityMath.scale(stepDown, treadThickness * 0.42))

		local stepBasis: Basis3 = {
			right = lateral,
			up = stepUp,
			back = GravityMath.scale(tangent, -1),
		}

		local targetDown: UnitAxis = if t < 0.5 then d1 else d2
		local stepColor = if t < 0.36
			then RobloxAdapter.axisSurfaceColor(d1)
			elseif t > 0.64 then RobloxAdapter.axisSurfaceColor(d2)
			else RobloxAdapter.axisAccentColor(d2)

		local stepPart = makePart(
			`EscherStep_{d1}_{d2}_{stepIdx}`,
			Vector3.new(7.0, treadThickness, treadDepth),
			RobloxAdapter.toCFrame(partCenter, stepBasis),
			stepColor,
			Enum.Material.Marble,
			parent
		)
		stepPart:SetAttribute("ClaimableSurface", true)
		stepPart:SetAttribute("StepDownVector", RobloxAdapter.toVector3(stepDown))
		stepPart:SetAttribute("TargetDownAxis", targetDown)
	end
end

local function buildAmbientRoomLantern(parent: Instance, center: Vec3, primaryDown: UnitAxis)
	local downVec = GravityMath.axisToVec3(primaryDown)
	local accent = RobloxAdapter.axisAccentColor(primaryDown)

	local crystal = makePart(
		"GravityLantern",
		Vector3.new(0.85, 0.85, 0.85),
		CFrame.new(RobloxAdapter.toVector3(center)),
		accent,
		Enum.Material.Neon,
		parent
	)
	crystal.Shape = Enum.PartType.Ball
	crystal.Transparency = 0.2
	crystal.CanCollide = false

	local lantern = Instance.new("PointLight")
	lantern.Name = "RoomLanternLight"
	lantern.Color = accent
	lantern.Brightness = 1.35
	lantern.Range = 54
	lantern.Shadows = false
	lantern.Parent = crystal

	local motes = Instance.new("ParticleEmitter")
	motes.Name = "GravityDustMotes"
	motes.Color = ColorSequence.new(accent)
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.5, 0.18),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.5, 0.3),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	motes.Lifetime = NumberRange.new(2.4, 3.6)
	motes.Rate = 4
	motes.Speed = NumberRange.new(0.3, 0.9)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Acceleration = RobloxAdapter.toVector3(GravityMath.scale(downVec, 2.8))
	motes.Parent = crystal
end

local function buildAtriumColonnades(
	parent: Instance,
	room: PlacedRoom,
	center: Vec3,
	cellSize: number
)
	if room.category ~= "Atrium" then
		return
	end
	local span = cellSize * 0.56
	for idx, wd in room.walkableDowns do
		local downVec = GravityMath.axisToVec3(wd)
		local upVec = GravityMath.scale(downVec, -1)
		local orthos = GravityMath.getOrthogonalAxes(wd)
		local latVec = GravityMath.axisToVec3(orthos[((idx - 1) % #orthos) + 1])
		local basis = GravityMath.basisFromUpAndForward(upVec, latVec)
		local pillarBase = GravityMath.add(
			center,
			GravityMath.add(
				GravityMath.scale(downVec, span * 0.72),
				GravityMath.scale(latVec, span * 0.45)
			)
		)
		local pillar = makePart(
			`Colonnade_{wd}_{idx}`,
			Vector3.new(3.2, 11.0, 3.2),
			RobloxAdapter.toCFrame(pillarBase, basis),
			RobloxAdapter.axisSurfaceColor(wd),
			Enum.Material.Limestone,
			parent
		)
		pillar:SetAttribute("ClaimableSurface", true)
	end
end

local function buildAtriumLandmark(parent: Instance, center: Vec3, kind: Types.LandmarkKind)
	if kind == "None" then
		return
	end
	local c = RobloxAdapter.toVector3(center)
	if kind == "Astrolabe" then
		for i = 1, 3 do
			local ring = makePart(
				`AstrolabeRing_{i}`,
				Vector3.new(15 - i * 2.0, 1.0, 15 - i * 2.0),
				CFrame.new(c) * CFrame.Angles(math.rad(i * 52), math.rad(i * 37), 0),
				Color3.fromRGB(217, 177, 89),
				Enum.Material.Metal,
				parent
			)
			ring.CanCollide = false
		end
		local core = makePart(
			"AstrolabeCore",
			Vector3.new(3.6, 3.6, 3.6),
			CFrame.new(c),
			Color3.fromRGB(255, 224, 140),
			Enum.Material.Neon,
			parent
		)
		core.Shape = Enum.PartType.Ball
		core.CanCollide = false
	elseif kind == "Tribar" then
		local armOffsets = {
			{ pos = Vector3.new(0, 4.5, 0), size = Vector3.new(11, 2.0, 2.0) },
			{ pos = Vector3.new(4.5, 0, 0), size = Vector3.new(2.0, 11, 2.0) },
			{ pos = Vector3.new(0, -4.5, 4.5), size = Vector3.new(2.0, 2.0, 11) },
		}
		for idx, arm in armOffsets do
			makePart(
				`TribarArm_{idx}`,
				arm.size,
				CFrame.new(c + arm.pos),
				Color3.fromRGB(218, 208, 188),
				Enum.Material.Marble,
				parent
			)
		end
	elseif kind == "Sundial" then
		makePart(
			"SundialGnomon",
			Vector3.new(1.6, 13.0, 4.8),
			CFrame.new(c) * CFrame.Angles(0, 0, math.rad(28)),
			Color3.fromRGB(205, 162, 84),
			Enum.Material.Metal,
			parent
		)
	else
		makePart(
			"BelltowerSpire",
			Vector3.new(3.4, 15.0, 3.4),
			CFrame.new(c),
			Color3.fromRGB(128, 146, 168),
			Enum.Material.Slate,
			parent
		)
	end
end

local function configureEscherLighting()
	Lighting.Ambient = Color3.fromRGB(128, 124, 116)
	Lighting.OutdoorAmbient = Color3.fromRGB(142, 136, 126)
	Lighting.Brightness = 1.8
	Lighting.ColorShift_Top = Color3.fromRGB(245, 232, 204)
	Lighting.ColorShift_Bottom = Color3.fromRGB(168, 182, 204)
end

local function rampPairKey(a: UnitAxis, b: UnitAxis): string
	return if a < b then `{a}:{b}` else `{b}:{a}`
end

function WorldBuilder.buildWorld(world: GeneratedWorld): Folder
	configureEscherLighting()
	local existing = Workspace:FindFirstChild("EscherWorld")
	if existing then
		existing:Destroy()
	end

	local rootFolder = Instance.new("Folder")
	rootFolder.Name = "EscherWorld"
	rootFolder:SetAttribute("Seed", world.seed)
	rootFolder.Parent = Workspace

	local roomsFolder = Instance.new("Folder")
	roomsFolder.Name = "Rooms"
	roomsFolder.Parent = rootFolder

	local coinsFolder = Instance.new("Folder")
	coinsFolder.Name = "Coins"
	coinsFolder.Parent = rootFolder

	local shrinesFolder = Instance.new("Folder")
	shrinesFolder.Name = "Shrines"
	shrinesFolder.Parent = rootFolder

	local vaultsFolder = Instance.new("Folder")
	vaultsFolder.Name = "Vaults"
	vaultsFolder.Parent = rootFolder

	local cagesFolder = Instance.new("Folder")
	cagesFolder.Name = "Cages"
	cagesFolder.Parent = rootFolder

	local exitsFolder = Instance.new("Folder")
	exitsFolder.Name = "Exits"
	exitsFolder.Parent = rootFolder

	local curtainsFolder = Instance.new("Folder")
	curtainsFolder.Name = "Curtains"
	curtainsFolder.Parent = rootFolder

	local wardensFolder = Instance.new("Folder")
	wardensFolder.Name = "Wardens"
	wardensFolder.Parent = rootFolder

	local cellSize = world.cellSize
	local roomFoldersById: { [number]: Folder } = {}
	local roomCentersById: { [number]: Vec3 } = {}
	local builtRampsByRoom: { [number]: { [string]: boolean } } = {}

	local function addRoomRampPair(room: PlacedRoom, d1: UnitAxis, d2: UnitAxis, sideSign: number)
		local roomFolder = roomFoldersById[room.id]
		local roomCenter = roomCentersById[room.id]
		local seen = builtRampsByRoom[room.id]
		if not roomFolder or not roomCenter or not seen or d1 == d2 then
			return
		end

		if GravityMath.areOrthogonalAxes(d1, d2) then
			local pk = rampPairKey(d1, d2)
			if seen[pk] then
				return
			end
			seen[pk] = true

			local v1 = GravityMath.axisToVec3(d1)
			local v2 = GravityMath.axisToVec3(d2)
			local latAxis = GravityMath.snapToUnitAxis(GravityMath.cross(v1, v2))
			local latExtent = StateGraph.innerHalfExtentAlong(room, latAxis, cellSize)
			local ext1 = StateGraph.innerHalfExtentAlong(room, d1, cellSize)
			local ext2 = StateGraph.innerHalfExtentAlong(room, d2, cellSize)
			-- Tuck ramp flush against the side wall so room center & portals remain completely open
			local tuckedLateral = sideSign * math.max(0, latExtent - 5.2)
			buildCornerFilletRamp(roomFolder, roomCenter, d1, d2, tuckedLateral, ext1, ext2)
		else
			-- 180-degree inversion: two corner-tucked 90-degree quarter-fillets via an orthogonal wall
			local midAxis = GravityMath.getOrthogonalAxes(d1)[1]
			addRoomRampPair(room, d1, midAxis, -1)
			addRoomRampPair(room, midAxis, d2, 1)
		end
	end

	for _, room in world.rooms do
		local roomFolder = Instance.new("Folder")
		roomFolder.Name = `Room_{room.id}_{room.archetypeId}`
		roomFolder:SetAttribute("RoomId", room.id)
		roomFolder:SetAttribute("Category", room.category)
		roomFolder.Parent = roomsFolder

		roomFoldersById[room.id] = roomFolder
		builtRampsByRoom[room.id] = {}

		-- 1. Build outer shell walls & flush open gallery portals
		for _, cell in room.worldCells do
			for _, faceAxis in GravityMath.ALL_AXES do
				local neighbor = GravityMath.addInt3(cell, GravityMath.axisToInt3(faceAxis))
				if not roomContainsCell(room, neighbor) then
					buildWallFace(roomFolder, room, cell, faceAxis, cellSize)
				end
			end
		end

		-- 2. Compute room center
		local sx, sy, sz = 0, 0, 0
		for _, c in room.worldCells do
			sx += c.x * cellSize
			sy += c.y * cellSize
			sz += c.z * cellSize
		end
		local nCells = math.max(#room.worldCells, 1)
		local roomCenter: Vec3 = { x = sx / nCells, y = sy / nCells, z = sz / nCells }
		roomCentersById[room.id] = roomCenter

		-- 3. Build corner-tucked Escher fillet ramps for each internal transition
		local arch = RoomArchetypes.getById(room.archetypeId)
		for idx, internal in arch.internalTransitions do
			local d1 = GravityMath.rotateAxis(room.basis, internal.fromDown)
			local d2 = GravityMath.rotateAxis(room.basis, internal.toDown)
			local sideSign = if idx % 2 == 1 then -1 else 1
			addRoomRampPair(room, d1, d2, sideSign)
		end

		-- 4. Single clean ambient lantern crystal + local-gravity dust motes
		buildAmbientRoomLantern(roomFolder, roomCenter, room.walkableDowns[1])

		-- 5. Grand centerpiece landmarks & colonnades ONLY inside spacious 2x2x2 Atriums
		if room.category == "Atrium" then
			if room.landmark ~= "None" then
				buildAtriumLandmark(roomFolder, roomCenter, room.landmark)
			end
			buildAtriumColonnades(roomFolder, room, roomCenter, cellSize)
		end
	end

	-- Ensure any cross-room Fold90/Twist180 doorway has a matching corner fillet ramp inside the entrant room
	for _, conn in world.connections do
		if conn.fromDown ~= conn.toDown then
			local roomA = world.rooms[conn.fromRoomId]
			local roomB = world.rooms[conn.toRoomId]
			if roomA then
				addRoomRampPair(roomA, conn.fromDown, conn.toDown, 1)
			end
			if roomB then
				addRoomRampPair(roomB, conn.toDown, conn.fromDown, -1)
			end
		end
	end

	-- 6. Spawn Collectible Trail & Keystone Coins (worldPos already includes exact surface hover height)
	for _, coin in world.coins do
		local upVec = GravityMath.scale(GravityMath.axisToVec3(coin.downAxis), -1)
		local orthos = GravityMath.getOrthogonalAxes(coin.downAxis)
		local basis = GravityMath.basisFromUpAndForward(upVec, GravityMath.axisToVec3(orthos[1]))
		local isKeystone = coin.kind == "Keystone"
		local size = if isKeystone then Vector3.new(2.4, 2.4, 2.4) else Vector3.new(1.6, 0.38, 1.6)
		local color = if isKeystone
			then Color3.fromRGB(255, 214, 92)
			else Color3.fromRGB(232, 184, 72)

		local part = makePart(
			`Coin_{coin.id}`,
			size,
			RobloxAdapter.toCFrame(coin.worldPos, basis),
			color,
			Enum.Material.Neon,
			coinsFolder
		)
		part.CanCollide = false
		part:SetAttribute("CoinId", coin.id)
		part:SetAttribute("CoinKind", coin.kind)
	end

	-- 7. Spawn Sundial Banking Shrines
	for _, shrine in world.shrines do
		local upVec = GravityMath.scale(GravityMath.axisToVec3(shrine.downAxis), -1)
		local orthos = GravityMath.getOrthogonalAxes(shrine.downAxis)
		local basis = GravityMath.basisFromUpAndForward(upVec, GravityMath.axisToVec3(orthos[1]))
		local pedPos = GravityMath.add(shrine.worldPos, GravityMath.scale(upVec, 1.8))

		local pedestal = makePart(
			`Shrine_{shrine.id}`,
			Vector3.new(4.2, 3.6, 4.2),
			RobloxAdapter.toCFrame(pedPos, basis),
			Color3.fromRGB(224, 206, 162),
			Enum.Material.Marble,
			shrinesFolder
		)
		pedestal:SetAttribute("ShrineId", shrine.id)

		local ringPos = GravityMath.add(shrine.worldPos, GravityMath.scale(upVec, 4.6))
		local halo = makePart(
			`ShrineHalo_{shrine.id}`,
			Vector3.new(0.45, 4.0, 4.0),
			RobloxAdapter.toCFrame(ringPos, basis) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(255, 215, 96),
			Enum.Material.Neon,
			shrinesFolder
		)
		halo.Shape = Enum.PartType.Cylinder
		halo.CanCollide = false
	end

	-- 8. Spawn 2-Axis Relativity Vaults & Orthogonal Pressure Plates
	for _, vault in world.vaults do
		local chest = makePart(
			`VaultCore_{vault.id}`,
			Vector3.new(4.4, 4.4, 4.4),
			CFrame.new(RobloxAdapter.toVector3(vault.worldPos)),
			Color3.fromRGB(115, 224, 255),
			Enum.Material.Glass,
			vaultsFolder
		)
		chest.Transparency = 0.15
		chest:SetAttribute("VaultId", vault.id)

		for _, plate in vault.plates do
			local upVec = GravityMath.scale(GravityMath.axisToVec3(plate.downAxis), -1)
			local orthos = GravityMath.getOrthogonalAxes(plate.downAxis)
			local basis =
				GravityMath.basisFromUpAndForward(upVec, GravityMath.axisToVec3(orthos[1]))
			local platePos = GravityMath.add(plate.worldPos, GravityMath.scale(upVec, 0.35))
			local platePart = makePart(
				`VaultPlate_{vault.id}_{plate.plateIndex}`,
				Vector3.new(5.4, 0.5, 5.4),
				RobloxAdapter.toCFrame(platePos, basis),
				RobloxAdapter.axisAccentColor(plate.downAxis),
				Enum.Material.Neon,
				vaultsFolder
			)
			platePart:SetAttribute("VaultId", vault.id)
			platePart:SetAttribute("PlateIndex", plate.plateIndex)
			platePart:SetAttribute("ClaimableSurface", true)
		end
	end

	-- 9. Spawn Atrium Prism Cages & Orthogonal Rescue Plates
	for _, cage in world.cages do
		local cageUp = GravityMath.scale(GravityMath.axisToVec3(cage.cageDown), -1)
		local cageOrthos = GravityMath.getOrthogonalAxes(cage.cageDown)
		local cageBasis =
			GravityMath.basisFromUpAndForward(cageUp, GravityMath.axisToVec3(cageOrthos[1]))
		local enclosurePos = GravityMath.add(cage.cagePos, GravityMath.scale(cageUp, 4.0))

		local prism = makePart(
			`PrismCage_{cage.id}`,
			Vector3.new(7.5, 8.0, 7.5),
			RobloxAdapter.toCFrame(enclosurePos, cageBasis),
			Color3.fromRGB(245, 110, 110),
			Enum.Material.ForceField,
			cagesFolder
		)
		prism.CanCollide = false
		prism:SetAttribute("CageId", cage.id)

		local relUp = GravityMath.scale(GravityMath.axisToVec3(cage.releasePlateDown), -1)
		local relOrthos = GravityMath.getOrthogonalAxes(cage.releasePlateDown)
		local relBasis =
			GravityMath.basisFromUpAndForward(relUp, GravityMath.axisToVec3(relOrthos[1]))
		local relPos = GravityMath.add(cage.releasePlatePos, GravityMath.scale(relUp, 0.35))
		local relPlate = makePart(
			`CageRelease_{cage.id}`,
			Vector3.new(5.6, 0.55, 5.6),
			RobloxAdapter.toCFrame(relPos, relBasis),
			Color3.fromRGB(108, 255, 168),
			Enum.Material.Neon,
			cagesFolder
		)
		relPlate:SetAttribute("CageId", cage.id)
		relPlate:SetAttribute("ClaimableSurface", true)
	end

	-- 10. Spawn Exit Prisms
	for _, exitPrism in world.exits do
		local upVec = GravityMath.scale(GravityMath.axisToVec3(exitPrism.downAxis), -1)
		local orthos = GravityMath.getOrthogonalAxes(exitPrism.downAxis)
		local basis = GravityMath.basisFromUpAndForward(upVec, GravityMath.axisToVec3(orthos[1]))
		local pPos = GravityMath.add(exitPrism.worldPos, GravityMath.scale(upVec, 4.2))
		local portal = makePart(
			`ExitPrism_{exitPrism.id}`,
			Vector3.new(5.4, 8.4, 1.6),
			RobloxAdapter.toCFrame(pPos, basis),
			Color3.fromRGB(92, 100, 116),
			Enum.Material.Glass,
			exitsFolder
		)
		portal.Transparency = 0.45
		portal.CanCollide = false
		portal:SetAttribute("ExitId", exitPrism.id)
	end

	return rootFolder
end

function WorldBuilder.spawnPolarityCurtain(curtainId: number, worldPos: Vec3, forcedDown: UnitAxis)
	local worldFolder = Workspace:FindFirstChild("EscherWorld")
	if not worldFolder then
		return
	end
	local curtainsFolder = worldFolder:FindFirstChild("Curtains")
	if not curtainsFolder then
		return
	end
	local curtain = makePart(
		`PolarityCurtain_{curtainId}`,
		Vector3.new(7.0, 7.0, 0.6),
		CFrame.new(RobloxAdapter.toVector3(worldPos)),
		RobloxAdapter.axisAccentColor(forcedDown),
		Enum.Material.ForceField,
		curtainsFolder
	)
	curtain.CanCollide = false
	curtain:SetAttribute("CurtainId", curtainId)
end

return WorldBuilder
