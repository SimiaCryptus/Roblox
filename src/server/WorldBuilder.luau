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
local PORTAL_HALF_OPENING = 5.5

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
			-- Inlaid architectural brass/cobalt/copper trim framing walkable gravity planes
			local trim = makePart(
				`Trim_{faceAxis}`,
				Vector3.new(cellSize - 4, cellSize - 4, 0.25),
				baseCF * CFrame.new(0, 0, -WALL_THICKNESS * 0.5 - 0.05),
				RobloxAdapter.axisAccentColor(faceAxis),
				Enum.Material.Metal,
				roomFolder
			)
			trim.CanCollide = false
		end
	else
		-- Build open Escher portal archway with 4 surrounding lintels so doorway is clear!
		local sideWidth = math.max(2.0, (cellSize - PORTAL_HALF_OPENING * 2) * 0.5)
		local sideOffset = PORTAL_HALF_OPENING + sideWidth * 0.5

		local leftPillar = makePart(
			`PortalLeft_{faceAxis}`,
			Vector3.new(sideWidth, cellSize, WALL_THICKNESS),
			baseCF * CFrame.new(-sideOffset, 0, 0),
			surfaceColor,
			surfaceMat,
			roomFolder
		)
		leftPillar:SetAttribute("ClaimableSurface", isWalkableFloor)

		local rightPillar = makePart(
			`PortalRight_{faceAxis}`,
			Vector3.new(sideWidth, cellSize, WALL_THICKNESS),
			baseCF * CFrame.new(sideOffset, 0, 0),
			surfaceColor,
			surfaceMat,
			roomFolder
		)
		rightPillar:SetAttribute("ClaimableSurface", isWalkableFloor)

		-- Bottom sill sits flush with the socket's local floor so walking through is seamless
		local topHeight = math.max(2.0, (cellSize - PORTAL_HALF_OPENING * 2) * 0.5)
		local topOffset = PORTAL_HALF_OPENING + topHeight * 0.5

		local topLintel = makePart(
			`PortalTop_{faceAxis}`,
			Vector3.new(PORTAL_HALF_OPENING * 2, topHeight, WALL_THICKNESS),
			baseCF * CFrame.new(0, topOffset, 0),
			surfaceColor,
			surfaceMat,
			roomFolder
		)
		topLintel:SetAttribute("ClaimableSurface", isWalkableFloor)

		local bottomSill = makePart(
			`PortalBottom_{faceAxis}`,
			Vector3.new(PORTAL_HALF_OPENING * 2, topHeight, WALL_THICKNESS),
			baseCF * CFrame.new(0, -topOffset, 0),
			RobloxAdapter.axisSurfaceColor(connectedSocket.localDown),
			Enum.Material.Limestone,
			roomFolder
		)
		bottomSill:SetAttribute("TargetDownAxis", connectedSocket.localDown)
		bottomSill:SetAttribute("ClaimableSurface", true)

		-- Glowing portal arch keystone accent indicating this threshold's Down direction
		local archFrame = makePart(
			`PortalKeystone_{faceAxis}`,
			Vector3.new(PORTAL_HALF_OPENING * 2 + 1.2, 0.9, WALL_THICKNESS + 0.5),
			baseCF * CFrame.new(0, PORTAL_HALF_OPENING + 0.45, 0),
			RobloxAdapter.axisAccentColor(connectedSocket.localDown),
			Enum.Material.Neon,
			roomFolder
		)
		archFrame.CanCollide = false
	end
end

-- Build a smooth 90-degree folded Escher corner staircase bridging inner floor d1 to wall/ceiling d2!
local function buildQuarterEscherStair(
	parent: Instance,
	anchorCenter: Vec3,
	d1: UnitAxis,
	d2: UnitAxis,
	lateralOffset: number,
	extent1: number,
	extent2: number
)
	local v1 = GravityMath.axisToVec3(d1)
	local v2 = GravityMath.axisToVec3(d2)
	local lateral = GravityMath.normalize(GravityMath.cross(v1, v2))
	local baseOrigin = GravityMath.add(anchorCenter, GravityMath.scale(lateral, lateralOffset))

	local maxExt = math.max(extent1, extent2)
	local numSteps = if maxExt > 20 then 13 else 8
	local arcLengthApprox = 0.5 * math.pi * (extent1 + extent2) * 0.5
	local treadDepth = (arcLengthApprox / numSteps) + 1.6

	for stepIdx = 1, numSteps do
		local t = 0.06 + 0.88 * ((stepIdx - 1) / math.max(1, numSteps - 1))
		local theta = t * (math.pi * 0.5)

		local stepPos = GravityMath.add(
			baseOrigin,
			GravityMath.add(
				GravityMath.scale(v1, extent1 * math.cos(theta)),
				GravityMath.scale(v2, extent2 * math.sin(theta))
			)
		)
		local tangent = GravityMath.normalize(
			GravityMath.add(
				GravityMath.scale(v1, -extent1 * math.sin(theta)),
				GravityMath.scale(v2, extent2 * math.cos(theta))
			)
		)
		local stepUp = GravityMath.normalize(GravityMath.cross(tangent, lateral))
		-- Ensure stepUp points inward toward the room center (opposite the corner outward diagonal)
		local inwardGuess = GravityMath.scale(GravityMath.add(v1, v2), -1)
		if GravityMath.dot(stepUp, inwardGuess) < 0 then
			stepUp = GravityMath.scale(stepUp, -1)
		end

		local stepBasis: Basis3 = {
			right = lateral,
			up = stepUp,
			back = GravityMath.normalize(GravityMath.cross(lateral, stepUp)),
		}

		local targetDown: UnitAxis? = nil
		if stepIdx <= 2 then
			targetDown = d1
		elseif stepIdx >= numSteps - 1 then
			targetDown = d2
		end

		local stepColor = if stepIdx <= math.floor(numSteps * 0.35)
			then RobloxAdapter.axisSurfaceColor(d1)
			elseif stepIdx >= math.ceil(numSteps * 0.68) then RobloxAdapter.axisSurfaceColor(
				d2
			)
			else RobloxAdapter.axisAccentColor(d2)

		local stepPart = makePart(
			`EscherStep_{d1}_{d2}_{stepIdx}`,
			Vector3.new(7.4, 1.35, treadDepth),
			RobloxAdapter.toCFrame(stepPos, stepBasis),
			stepColor,
			Enum.Material.Marble,
			parent
		)
		stepPart:SetAttribute("ClaimableSurface", true)
		if targetDown ~= nil then
			stepPart:SetAttribute("TargetDownAxis", targetDown)
		end
	end
end

local function buildPlumbBobTellTale(parent: Instance, origin: Vec3, downAxis: UnitAxis)
	local downVec = GravityMath.axisToVec3(downAxis)
	local orthos = GravityMath.getOrthogonalAxes(downAxis)
	local forward = GravityMath.axisToVec3(orthos[1])
	local basis = GravityMath.basisFromUpAndForward(GravityMath.scale(downVec, -1), forward)

	local rodCenter = GravityMath.add(origin, GravityMath.scale(downVec, 2.2))
	local rod = makePart(
		`PlumbRod_{downAxis}`,
		Vector3.new(0.22, 4.4, 0.22),
		RobloxAdapter.toCFrame(rodCenter, basis),
		Color3.fromRGB(184, 152, 86),
		Enum.Material.Metal,
		parent
	)
	rod.CanCollide = false

	local bobCenter = GravityMath.add(origin, GravityMath.scale(downVec, 4.7))
	local accent = RobloxAdapter.axisAccentColor(downAxis)
	local bob = makePart(
		`PlumbBob_{downAxis}`,
		Vector3.new(1.1, 1.4, 1.1),
		RobloxAdapter.toCFrame(bobCenter, basis),
		accent,
		Enum.Material.Neon,
		parent
	)
	bob.Shape = Enum.PartType.Ball
	bob.CanCollide = false

	-- Warm lantern illumination so inverted (+Y) and wall-aligned surfaces stay readable
	local lantern = Instance.new("PointLight")
	lantern.Name = "PlumbLantern"
	lantern.Color = accent
	lantern.Brightness = 1.25
	lantern.Range = 34
	lantern.Shadows = false
	lantern.Parent = bob

	-- Passive dust motes drifting along this zone's local GravityDir
	local motes = Instance.new("ParticleEmitter")
	motes.Name = "GravityDustMotes"
	motes.Color = ColorSequence.new(accent)
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.5, 0.22),
		NumberSequenceKeypoint.new(1, 0.06),
	})
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.5, 0.25),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	motes.Lifetime = NumberRange.new(2.2, 3.4)
	motes.Rate = 5
	motes.Speed = NumberRange.new(0.4, 1.1)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Acceleration = RobloxAdapter.toVector3(GravityMath.scale(downVec, 2.8))
	motes.Parent = bob
end

local function buildStealthColonnades(
	parent: Instance,
	room: PlacedRoom,
	center: Vec3,
	cellSize: number
)
	if room.category ~= "Atrium" and room.category ~= "Vault" then
		return
	end
	local span = if room.category == "Atrium" then cellSize * 0.48 else cellSize * 0.34
	for idx, wd in room.walkableDowns do
		local downVec = GravityMath.axisToVec3(wd)
		local upVec = GravityMath.scale(downVec, -1)
		local orthos = GravityMath.getOrthogonalAxes(wd)
		local latVec = GravityMath.axisToVec3(orthos[((idx - 1) % #orthos) + 1])
		local basis = GravityMath.basisFromUpAndForward(upVec, latVec)
		local pillarBase = GravityMath.add(
			center,
			GravityMath.add(
				GravityMath.scale(downVec, span * 0.65),
				GravityMath.scale(latVec, span * 0.55)
			)
		)
		local pillar = makePart(
			`Colonnade_{wd}_{idx}`,
			Vector3.new(2.6, 8.5, 2.6),
			RobloxAdapter.toCFrame(pillarBase, basis),
			RobloxAdapter.axisSurfaceColor(wd),
			Enum.Material.Limestone,
			parent
		)
		pillar:SetAttribute("ClaimableSurface", true)
	end
end

local function configureEscherLighting()
	Lighting.Ambient = Color3.fromRGB(128, 124, 116)
	Lighting.OutdoorAmbient = Color3.fromRGB(142, 136, 126)
	Lighting.Brightness = 1.8
	Lighting.ColorShift_Top = Color3.fromRGB(245, 232, 204)
	Lighting.ColorShift_Bottom = Color3.fromRGB(168, 182, 204)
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
				Vector3.new(12 - i * 1.6, 0.9, 12 - i * 1.6),
				CFrame.new(c) * CFrame.Angles(math.rad(i * 52), math.rad(i * 37), 0),
				Color3.fromRGB(217, 177, 89),
				Enum.Material.Metal,
				parent
			)
			ring.CanCollide = false
		end
		local core = makePart(
			"AstrolabeCore",
			Vector3.new(3.2, 3.2, 3.2),
			CFrame.new(c),
			Color3.fromRGB(255, 224, 140),
			Enum.Material.Neon,
			parent
		)
		core.Shape = Enum.PartType.Ball
		core.CanCollide = false
	elseif kind == "Tribar" then
		local armOffsets = {
			{ pos = Vector3.new(0, 3.5, 0), size = Vector3.new(9, 1.8, 1.8) },
			{ pos = Vector3.new(3.6, 0, 0), size = Vector3.new(1.8, 9, 1.8) },
			{ pos = Vector3.new(0, -3.5, 3.6), size = Vector3.new(1.8, 1.8, 9) },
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
			Vector3.new(1.4, 11.0, 4.2),
			CFrame.new(c) * CFrame.Angles(0, 0, math.rad(28)),
			Color3.fromRGB(205, 162, 84),
			Enum.Material.Metal,
			parent
		)
	else
		makePart(
			"BelltowerSpire",
			Vector3.new(3.0, 13.0, 3.0),
			CFrame.new(c),
			Color3.fromRGB(128, 146, 168),
			Enum.Material.Slate,
			parent
		)
	end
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

	local connectorsFolder = Instance.new("Folder")
	connectorsFolder.Name = "Connectors"
	connectorsFolder.Parent = rootFolder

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

	for _, room in world.rooms do
		local roomFolder = Instance.new("Folder")
		roomFolder.Name = `Room_{room.id}_{room.archetypeId}`
		roomFolder:SetAttribute("RoomId", room.id)
		roomFolder:SetAttribute("Category", room.category)
		roomFolder.Parent = roomsFolder

		-- 1. Build outer shell walls & open doorways
		for _, cell in room.worldCells do
			for _, faceAxis in GravityMath.ALL_AXES do
				local neighbor = GravityMath.addInt3(cell, GravityMath.axisToInt3(faceAxis))
				if not roomContainsCell(room, neighbor) then
					buildWallFace(roomFolder, room, cell, faceAxis, cellSize)
				end
			end
		end

		-- 2. Compute room bounding center for stairs, landmarks, and gravity tell-tales
		local sx, sy, sz = 0, 0, 0
		for _, c in room.worldCells do
			sx += c.x * cellSize
			sy += c.y * cellSize
			sz += c.z * cellSize
		end
		local nCells = math.max(#room.worldCells, 1)
		local roomCenter: Vec3 = { x = sx / nCells, y = sy / nCells, z = sz / nCells }

		-- 3. Build interior Escher Folded Stairways for each internal transition
		local arch = RoomArchetypes.getById(room.archetypeId)
		for idx, internal in arch.internalTransitions do
			local d1 = GravityMath.rotateAxis(room.basis, internal.fromDown)
			local d2 = GravityMath.rotateAxis(room.basis, internal.toDown)
			local ext1 = StateGraph.innerHalfExtentAlong(room, d1, cellSize)
			local ext2 = StateGraph.innerHalfExtentAlong(room, d2, cellSize)
			local latOffset = ((idx % 3) - 1) * 4.2
			if GravityMath.areOrthogonalAxes(d1, d2) then
				buildQuarterEscherStair(roomFolder, roomCenter, d1, d2, latOffset, ext1, ext2)
			else
				-- 180-degree Twist180: build two 90-degree helical quarters around an orthogonal wall!
				local midAxis = GravityMath.getOrthogonalAxes(d1)[1]
				local extMid = StateGraph.innerHalfExtentAlong(room, midAxis, cellSize)
				buildQuarterEscherStair(roomFolder, roomCenter, d1, midAxis, -3.5, ext1, extMid)
				buildQuarterEscherStair(roomFolder, roomCenter, midAxis, d2, 3.5, extMid, ext2)
			end
		end

		-- 4. Build passive hanging Plumb-Bob Tell-Tales for each walkable gravity axis in the room
		for idx, wd in room.walkableDowns do
			local offset = GravityMath.scale(GravityMath.axisToVec3(wd), -cellSize * 0.16)
			local lateralAxes = GravityMath.getOrthogonalAxes(wd)
			local spread =
				GravityMath.scale(GravityMath.axisToVec3(lateralAxes[((idx - 1) % 4) + 1]), 3.5)
			buildPlumbBobTellTale(
				roomFolder,
				GravityMath.add(roomCenter, GravityMath.add(offset, spread)),
				wd
			)
		end

		-- 5. Landmark centerpiece & stealth colonnade pillars for Atriums / Shrines / Vaults
		if room.landmark ~= "None" then
			buildAtriumLandmark(roomFolder, roomCenter, room.landmark)
		end
		buildStealthColonnades(roomFolder, room, roomCenter, cellSize)
	end

	-- Build cross-threshold transition bridges where room-to-room portals fold or twist gravity
	for idx, conn in world.connections do
		if conn.kind ~= "Flat" then
			local vFrom = GravityMath.axisToVec3(conn.fromDown)
			local vTo = GravityMath.axisToVec3(conn.toDown)
			local blendedDown = GravityMath.normalize(GravityMath.add(vFrom, vTo))
			if GravityMath.length(GravityMath.add(vFrom, vTo)) < 0.1 then
				local ortho = GravityMath.getOrthogonalAxes(conn.fromDown)[1]
				blendedDown = GravityMath.axisToVec3(ortho)
			end
			local padUp = GravityMath.scale(blendedDown, -1)
			local orthos = GravityMath.getOrthogonalAxes(conn.toDown)
			local basis =
				GravityMath.basisFromUpAndForward(padUp, GravityMath.axisToVec3(orthos[1]))
			local bridgePos =
				GravityMath.add(conn.worldMidpoint, GravityMath.scale(blendedDown, 5.2))
			local pad = makePart(
				`ThresholdFold_{idx}`,
				Vector3.new(7.5, 1.2, 5.5),
				RobloxAdapter.toCFrame(bridgePos, basis),
				RobloxAdapter.axisAccentColor(conn.toDown),
				Enum.Material.Marble,
				connectorsFolder
			)
			pad:SetAttribute("ClaimableSurface", true)
			pad:SetAttribute("TargetDownAxis", conn.toDown)
		end
	end

	-- 6. Spawn Collectible Trail & Keystone Coins
	for _, coin in world.coins do
		local upVec = GravityMath.scale(GravityMath.axisToVec3(coin.downAxis), -1)
		local orthos = GravityMath.getOrthogonalAxes(coin.downAxis)
		local basis = GravityMath.basisFromUpAndForward(upVec, GravityMath.axisToVec3(orthos[1]))
		local hoverPos = GravityMath.add(coin.worldPos, GravityMath.scale(upVec, 2.4))
		local isKeystone = coin.kind == "Keystone"
		local size = if isKeystone then Vector3.new(2.4, 2.4, 2.4) else Vector3.new(1.5, 0.35, 1.5)
		local color = if isKeystone
			then Color3.fromRGB(255, 214, 92)
			else Color3.fromRGB(232, 184, 72)

		local part = makePart(
			`Coin_{coin.id}`,
			size,
			RobloxAdapter.toCFrame(hoverPos, basis),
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
				Vector3.new(5.2, 0.5, 5.2),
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

	-- 10. Spawn Exit Prisms (ignite bright cyan/gold once Vault Quota is banked)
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
