--!strict

local Rng = require("./Rng")
local Types = require("./Types")

local CityGenerator = {}

CityGenerator.FLOOR_HEIGHT = 11.0
CityGenerator.LANE_OFFSET = 5.2
CityGenerator.PARKING_OFFSET = 10.6

local RESIDENTIAL_NAMES: { string } = {
	"Maple Court Apts",
	"Sunrise Flats",
	"Cedar Row Homes",
	"Birchwood Lofts",
	"Oakview Terrace",
	"Harborlight Condos",
	"Pinecrest Manor",
	"Willowbrook Suites",
	"Elm Street Residence",
	"Cloverfield Towers",
	"Juniper House",
	"Lantern Walk Flats",
	"Skyline Residences",
	"Cobblestone Arms",
	"riverbend Apartments",
	"Magnolia Gardens",
	"Hawthorne Suites",
	"Chestnut Villas",
}

local WORKPLACE_NAMES: { string } = {
	"OmniCorp Tower",
	"Pixel Foundry",
	"Metro Dispatch Hub",
	"Civic Printworks",
	"Gearworks Lab",
	"Apex Analytics",
	"Starlight Logistics",
	"Brick & Mortar Supply",
	"CloudNine Bureau",
	"Veridian Dynamics",
	"Summit Engineering",
	"Northstar Media",
}

local CAFE_NAMES: { string } = {
	"Bean & Byte Cafe",
	"Sunrise Noodle Bar",
	"Cornerstone Diner",
	"Golden Waffle House",
	"Rooftop Espresso Co",
	" Velvet Taco & Grill",
}

local RESIDENTIAL_PALETTES: { { wall: Types.Rgb, accent: Types.Rgb } } = {
	{ wall = { r = 218, g = 190, b = 166 }, accent = { r = 138, g = 86, b = 62 } },
	{ wall = { r = 189, g = 205, b = 196 }, accent = { r = 84, g = 118, b = 104 } },
	{ wall = { r = 224, g = 206, b = 176 }, accent = { r = 152, g = 112, b = 68 } },
	{ wall = { r = 198, g = 194, b = 216 }, accent = { r = 98, g = 88, b = 136 } },
	{ wall = { r = 216, g = 182, b = 178 }, accent = { r = 142, g = 78, b = 78 } },
}

local WORKPLACE_PALETTES: { { wall: Types.Rgb, accent: Types.Rgb } } = {
	{ wall = { r = 172, g = 194, b = 214 }, accent = { r = 52, g = 98, b = 148 } },
	{ wall = { r = 196, g = 202, b = 208 }, accent = { r = 68, g = 82, b = 98 } },
	{ wall = { r = 182, g = 208, b = 198 }, accent = { r = 46, g = 124, b = 108 } },
}

local CAFE_PALETTES: { { wall: Types.Rgb, accent: Types.Rgb } } = {
	{ wall = { r = 236, g = 210, b = 172 }, accent = { r = 192, g = 84, b = 52 } },
	{ wall = { r = 226, g = 194, b = 182 }, accent = { r = 166, g = 62, b = 74 } },
}

local function vec3(x: number, y: number, z: number): Types.Vec3
	return { x = x, y = y, z = z }
end

local function trimLeading(s: string): string
	if string.sub(s, 1, 1) == " " then
		return string.upper(string.sub(s, 2, 2)) .. string.sub(s, 3)
	end
	return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
end

local function addNeighborUnique(neighbors: { string }, neighborId: string)
	for _, existing in neighbors do
		if existing == neighborId then
			return
		end
	end
	table.insert(neighbors, neighborId)
end

local function connectNodes(navNodes: { [string]: Types.NavNode }, idA: string, idB: string)
	local a = navNodes[idA]
	local b = navNodes[idB]
	if a == nil or b == nil or idA == idB then
		return
	end
	addNeighborUnique(a.neighbors, idB)
	addNeighborUnique(b.neighbors, idA)
end

local function removeDirectEdge(navNodes: { [string]: Types.NavNode }, idA: string, idB: string)
	local a = navNodes[idA]
	local b = navNodes[idB]
	if a ~= nil then
		for i = #a.neighbors, 1, -1 do
			if a.neighbors[i] == idB then
				table.remove(a.neighbors, i)
			end
		end
	end
	if b ~= nil then
		for i = #b.neighbors, 1, -1 do
			if b.neighbors[i] == idA then
				table.remove(b.neighbors, i)
			end
		end
	end
end

local function spliceNodeOnEdge(
	navNodes: { [string]: Types.NavNode },
	cornerAId: string,
	cornerBId: string,
	midNodeId: string
)
	removeDirectEdge(navNodes, cornerAId, cornerBId)
	connectNodes(navNodes, cornerAId, midNodeId)
	connectNodes(navNodes, midNodeId, cornerBId)
end

local function connectDirectedRoad(
	roadNodes: { [string]: Types.RoadNode },
	fromId: string,
	toId: string
)
	local a = roadNodes[fromId]
	local b = roadNodes[toId]
	if a == nil or b == nil or fromId == toId then
		return
	end
	addNeighborUnique(a.neighbors, toId)
end

local function spliceDirectedRoadNode(
	roadNodes: { [string]: Types.RoadNode },
	fromId: string,
	toId: string,
	midId: string
)
	local a = roadNodes[fromId]
	if a ~= nil then
		for i = #a.neighbors, 1, -1 do
			if a.neighbors[i] == toId then
				table.remove(a.neighbors, i)
			end
		end
	end
	connectDirectedRoad(roadNodes, fromId, midId)
	connectDirectedRoad(roadNodes, midId, toId)
end

function CityGenerator.defaultConfig(seed: number): Types.CityConfig
	return {
		seed = seed,
		gridRows = 5,
		gridCols = 5,
		blockSize = 96,
		roadWidth = 28,
	}
end

function CityGenerator.generate(config: Types.CityConfig): Types.City
	local rng = Rng.new(config.seed)
	local rows = math.max(3, config.gridRows)
	local cols = math.max(3, config.gridCols)
	local blockSize = config.blockSize
	local roadWidth = config.roadWidth
	local floorHeight = CityGenerator.FLOOR_HEIGHT
	local laneOffset = CityGenerator.LANE_OFFSET
	local parkingOffset = CityGenerator.PARKING_OFFSET
	local pitch = blockSize + roadWidth

	local worldWidth = cols * blockSize + (cols + 1) * roadWidth
	local worldDepth = rows * blockSize + (rows + 1) * roadWidth
	local originX = -worldWidth * 0.5
	local originZ = -worldDepth * 0.5

	local plazaRow = math.ceil(rows / 2)
	local plazaCol = math.ceil(cols / 2)

	local blocks: { Types.BlockPlot } = {}
	local roads: { Types.RoadSegment } = {}
	local buildings: { Types.Building } = {}
	local buildingsById: { [string]: Types.Building } = {}
	local stations: { Types.Station } = {}
	local stationsById: { [string]: Types.Station } = {}
	local parkingSpots: { Types.ParkingSpot } = {}
	local parkingSpotsById: { [string]: Types.ParkingSpot } = {}
	local navNodes: { [string]: Types.NavNode } = {}
	local roadNodes: { [string]: Types.RoadNode } = {}

	local function registerNode(
		id: string,
		pos: Types.Vec3,
		kind: Types.NavNodeKind,
		buildingId: string?
	): Types.NavNode
		local node: Types.NavNode = {
			id = id,
			position = pos,
			kind = kind,
			buildingId = buildingId,
			neighbors = {},
		}
		navNodes[id] = node
		return node
	end

	local function registerRoadNode(id: string, pos: Types.Vec3): Types.RoadNode
		local node: Types.RoadNode = {
			id = id,
			position = pos,
			neighbors = {},
		}
		roadNodes[id] = node
		return node
	end

	local function blockCenter(r: number, c: number): (number, number)
		local cx = originX + roadWidth + (c - 0.5) * blockSize + (c - 1) * roadWidth
		local cz = originZ + roadWidth + (r - 0.5) * blockSize + (r - 1) * roadWidth
		return cx, cz
	end

	local function roadCenterX(ic: number): number
		return originX + roadWidth * 0.5 + ic * pitch
	end

	local function roadCenterZ(ir: number): number
		return originZ + roadWidth * 0.5 + ir * pitch
	end

	-- 1. Build Road Grid Geometry & Directed Right-Hand Traffic Lane Graph
	for r = 0, rows do
		local rz = roadCenterZ(r)
		for c = 1, cols do
			local cx, _ = blockCenter(1, c)
			local road: Types.RoadSegment = {
				id = string.format("Road_H_%d_%d", r, c),
				center = vec3(cx, 0, rz),
				size = vec3(blockSize, 0.5, roadWidth),
				orientation = "Horizontal",
			}
			table.insert(roads, road)
		end
	end
	for c = 0, cols do
		local rx = roadCenterX(c)
		for r = 1, rows do
			local _, cz = blockCenter(r, 1)
			local road: Types.RoadSegment = {
				id = string.format("Road_V_%d_%d", r, c),
				center = vec3(rx, 0, cz),
				size = vec3(roadWidth, 0.5, blockSize),
				orientation = "Vertical",
			}
			table.insert(roads, road)
		end
	end
	for ir = 0, rows do
		local rz = roadCenterZ(ir)
		for ic = 0, cols do
			local rx = roadCenterX(ic)
			local road: Types.RoadSegment = {
				id = string.format("Road_X_%d_%d", ir, ic),
				center = vec3(rx, 0, rz),
				size = vec3(roadWidth, 0.5, roadWidth),
				orientation = "Intersection",
			}
			table.insert(roads, road)

			-- 4-quadrant counter-clockwise right-hand traffic intersection nodes: SW -> SE -> NE -> NW -> SW
			local swId = string.format("RInt_%d_%d_SW", ir, ic)
			local seId = string.format("RInt_%d_%d_SE", ir, ic)
			local neId = string.format("RInt_%d_%d_NE", ir, ic)
			local nwId = string.format("RInt_%d_%d_NW", ir, ic)

			registerRoadNode(swId, vec3(rx - laneOffset, 0, rz + laneOffset))
			registerRoadNode(seId, vec3(rx + laneOffset, 0, rz + laneOffset))
			registerRoadNode(neId, vec3(rx + laneOffset, 0, rz - laneOffset))
			registerRoadNode(nwId, vec3(rx - laneOffset, 0, rz - laneOffset))

			connectDirectedRoad(roadNodes, swId, seId)
			connectDirectedRoad(roadNodes, seId, neId)
			connectDirectedRoad(roadNodes, neId, nwId)
			connectDirectedRoad(roadNodes, nwId, swId)
		end
	end

	-- Connect directional street lanes between adjacent intersections
	for ir = 0, rows do
		for ic = 0, cols do
			if ic < cols then
				-- Eastbound (+X) along z = rz + laneOffset: SE(ir, ic) -> SW(ir, ic + 1)
				connectDirectedRoad(
					roadNodes,
					string.format("RInt_%d_%d_SE", ir, ic),
					string.format("RInt_%d_%d_SW", ir, ic + 1)
				)
				-- Westbound (-X) along z = rz - laneOffset: NW(ir, ic + 1) -> NE(ir, ic)
				connectDirectedRoad(
					roadNodes,
					string.format("RInt_%d_%d_NW", ir, ic + 1),
					string.format("RInt_%d_%d_NE", ir, ic)
				)
			end
			if ir < rows then
				-- Southbound (+Z) along x = rx - laneOffset: SW(ir, ic) -> NW(ir + 1, ic)
				connectDirectedRoad(
					roadNodes,
					string.format("RInt_%d_%d_SW", ir, ic),
					string.format("RInt_%d_%d_NW", ir + 1, ic)
				)
				-- Northbound (-Z) along x = rx + laneOffset: NE(ir + 1, ic) -> SE(ir, ic)
				connectDirectedRoad(
					roadNodes,
					string.format("RInt_%d_%d_NE", ir + 1, ic),
					string.format("RInt_%d_%d_SE", ir, ic)
				)
			end
		end
	end

	-- 2. Register Block Plots and Sidewalk Corner Waypoints
	local sidewalkOffset = blockSize * 0.5 - 3.5
	local function cornerId(r: number, c: number, tag: string): string
		return string.format("Corner_%d_%d_%s", r, c, tag)
	end

	-- Determine which blocks are Downtown Core (Chebyshev distance 1 from plaza) vs Outer Ring
	type LotSpec = {
		row: number,
		col: number,
		lotSide: "North" | "South",
		isDowntown: boolean,
	}

	local lotSpecs: { LotSpec } = {}

	for r = 1, rows do
		for c = 1, cols do
			local cx, cz = blockCenter(r, c)
			local isPlaza = (r == plazaRow and c == plazaCol)
			local distFromCenter = math.max(math.abs(r - plazaRow), math.abs(c - plazaCol))
			local isDowntown = (distFromCenter <= 1 and not isPlaza)

			-- Outer ring corner/edge blocks occasionally feature a sunny pocket park on half the block
			local hasPocketPark = (not isPlaza) and not isDowntown and ((r + c) % 3 == 0)
			local pocketSide: ("North" | "South")? = if hasPocketPark
				then (if (r * 3 + c) % 2 == 0 then "South" else "North")
				else nil

			table.insert(blocks, {
				row = r,
				col = c,
				center = vec3(cx, 0, cz),
				size = vec3(blockSize, 1, blockSize),
				isPlaza = isPlaza,
				hasPocketPark = hasPocketPark,
				pocketParkSide = pocketSide,
			})

			local nw = registerNode(
				cornerId(r, c, "NW"),
				vec3(cx - sidewalkOffset, 0, cz - sidewalkOffset),
				"Corner",
				nil
			)
			local ne = registerNode(
				cornerId(r, c, "NE"),
				vec3(cx + sidewalkOffset, 0, cz - sidewalkOffset),
				"Corner",
				nil
			)
			local sw = registerNode(
				cornerId(r, c, "SW"),
				vec3(cx - sidewalkOffset, 0, cz + sidewalkOffset),
				"Corner",
				nil
			)
			local se = registerNode(
				cornerId(r, c, "SE"),
				vec3(cx + sidewalkOffset, 0, cz + sidewalkOffset),
				"Corner",
				nil
			)

			connectNodes(navNodes, nw.id, ne.id)
			connectNodes(navNodes, sw.id, se.id)
			connectNodes(navNodes, nw.id, sw.id)
			connectNodes(navNodes, ne.id, se.id)

			if not isPlaza then
				if pocketSide ~= "North" then
					local northLot: LotSpec = {
						row = r,
						col = c,
						lotSide = "North",
						isDowntown = isDowntown,
					}
					table.insert(lotSpecs, northLot)
				end
				if pocketSide ~= "South" then
					local southLot: LotSpec = {
						row = r,
						col = c,
						lotSide = "South",
						isDowntown = isDowntown,
					}
					table.insert(lotSpecs, southLot)
				end
			end
		end
	end

	-- Connect pedestrian crosswalks between neighboring blocks
	for r = 1, rows do
		for c = 1, cols do
			if c < cols then
				connectNodes(navNodes, cornerId(r, c, "NE"), cornerId(r, c + 1, "NW"))
				connectNodes(navNodes, cornerId(r, c, "SE"), cornerId(r, c + 1, "SW"))
			end
			if r < rows then
				connectNodes(navNodes, cornerId(r, c, "SW"), cornerId(r + 1, c, "NW"))
				connectNodes(navNodes, cornerId(r, c, "SE"), cornerId(r + 1, c, "NE"))
			end
		end
	end

	rng:shuffle(lotSpecs)

	local residentialLotCount = math.max(4, math.ceil(#lotSpecs * 0.55))
	local residentialNamesPool = table.clone(RESIDENTIAL_NAMES)
	local workplaceNamesPool = table.clone(WORKPLACE_NAMES)
	local cafeNamesPool = table.clone(CAFE_NAMES)
	rng:shuffle(residentialNamesPool)
	rng:shuffle(workplaceNamesPool)
	rng:shuffle(cafeNamesPool)

	local buildingCounter = 0
	local stationCounter = 0
	local parkingCounter = 0

	local function registerStation(
		buildingId: string,
		kind: Types.StationKind,
		floor: number,
		label: string,
		pos: Types.Vec3,
		facingYawDeg: number,
		connectToNodeId: string
	): Types.Station
		stationCounter += 1
		local prefix = if kind == "Bed"
			then "B"
			elseif kind == "Workstation" then "W"
			elseif kind == "Toilet" then "T"
			elseif kind == "Dining" then "D"
			else "L"
		local stationId = string.format("%s-%03d", prefix, stationCounter)
		local nodeId = "StationNode_" .. stationId
		registerNode(nodeId, pos, "Station", buildingId)
		connectNodes(navNodes, connectToNodeId, nodeId)

		local station: Types.Station = {
			id = stationId,
			buildingId = buildingId,
			kind = kind,
			floor = floor,
			label = label,
			position = pos,
			facingYawDeg = facingYawDeg,
			nodeId = nodeId,
			occupantId = nil,
		}
		table.insert(stations, station)
		stationsById[stationId] = station
		return station
	end

	local function registerCurbParkingForBuilding(
		buildingId: string,
		blockRow: number,
		blockCol: number,
		lotSide: "North" | "South",
		centerX: number,
		sidewalkNodeId: string
	): (string, { string })
		local spotIds: { string } = {}
		local roadNodeId = buildingId .. "_RoadStop"

		if lotSide == "North" then
			-- Faces horizontal street ir = blockRow - 1 (South side of street = Eastbound +X lane)
			local ir = blockRow - 1
			local rz = roadCenterZ(ir)
			registerRoadNode(roadNodeId, vec3(centerX, 0, rz + laneOffset))
			spliceDirectedRoadNode(
				roadNodes,
				string.format("RInt_%d_%d_SE", ir, blockCol - 1),
				string.format("RInt_%d_%d_SW", ir, blockCol),
				roadNodeId
			)

			local xOffsets = { -27, -16, -5, 5, 16, 27 }
			for _, xOff in xOffsets do
				parkingCounter += 1
				local pId = string.format("P-%03d", parkingCounter)
				local spot: Types.ParkingSpot = {
					id = pId,
					buildingId = buildingId,
					position = vec3(centerX + xOff, 0, rz + parkingOffset),
					facingYawDeg = -90, -- Facing East (+X)
					roadNodeId = roadNodeId,
					sidewalkNodeId = sidewalkNodeId,
					occupantCarId = nil,
				}
				table.insert(parkingSpots, spot)
				parkingSpotsById[pId] = spot
				table.insert(spotIds, pId)
			end
		else
			-- Faces horizontal street ir = blockRow (North side of street = Westbound -X lane)
			local ir = blockRow
			local rz = roadCenterZ(ir)
			registerRoadNode(roadNodeId, vec3(centerX, 0, rz - laneOffset))
			spliceDirectedRoadNode(
				roadNodes,
				string.format("RInt_%d_%d_NW", ir, blockCol),
				string.format("RInt_%d_%d_NE", ir, blockCol - 1),
				roadNodeId
			)

			local xOffsets = { -27, -16, -5, 5, 16, 27 }
			for _, xOff in xOffsets do
				parkingCounter += 1
				local pId = string.format("P-%03d", parkingCounter)
				local spot: Types.ParkingSpot = {
					id = pId,
					buildingId = buildingId,
					position = vec3(centerX + xOff, 0, rz - parkingOffset),
					facingYawDeg = 90, -- Facing West (-X)
					roadNodeId = roadNodeId,
					sidewalkNodeId = sidewalkNodeId,
					occupantCarId = nil,
				}
				table.insert(parkingSpots, spot)
				parkingSpotsById[pId] = spot
				table.insert(spotIds, pId)
			end
		end

		return roadNodeId, spotIds
	end

	-- 3. Instantiate Central Civic Plaza + Comfort Station + Outdoor Food Patio + Curb Parking
	local plazaCx, plazaCz = blockCenter(plazaRow, plazaCol)
	local spawnPosition = vec3(plazaCx, 3, plazaCz + 8)

	do
		buildingCounter += 1
		local buildingId = string.format("Bldg_%02d", buildingCounter)
		local bCenter = vec3(plazaCx, 0, plazaCz - 21)
		local bSize = vec3(48, 12, 20)
		local doorPos = vec3(plazaCx, 0, bCenter.z - bSize.z * 0.5)
		local frontagePos = vec3(plazaCx, 0, plazaCz - sidewalkOffset)
		local interiorPos = vec3(plazaCx, 0, bCenter.z - 2)

		local frontageId = buildingId .. "_Frontage"
		local doorId = buildingId .. "_Door"
		local interiorId = buildingId .. "_Interior"

		registerNode(frontageId, frontagePos, "Frontage", buildingId)
		registerNode(doorId, doorPos, "Door", buildingId)
		registerNode(interiorId, interiorPos, "Interior", buildingId)

		spliceNodeOnEdge(
			navNodes,
			cornerId(plazaRow, plazaCol, "NW"),
			cornerId(plazaRow, plazaCol, "NE"),
			frontageId
		)
		connectNodes(navNodes, frontageId, doorId)
		connectNodes(navNodes, doorId, interiorId)

		local southPromenadeId = buildingId .. "_PlazaSouth"
		registerNode(
			southPromenadeId,
			vec3(plazaCx, 0, plazaCz + sidewalkOffset),
			"Frontage",
			buildingId
		)
		spliceNodeOnEdge(
			navNodes,
			cornerId(plazaRow, plazaCol, "SW"),
			cornerId(plazaRow, plazaCol, "SE"),
			southPromenadeId
		)
		local centerHubId = buildingId .. "_PlazaHub"
		registerNode(centerHubId, vec3(plazaCx, 0, plazaCz + 10), "Frontage", buildingId)
		connectNodes(navNodes, southPromenadeId, centerHubId)

		local eastWalkId = buildingId .. "_PlazaEastWalk"
		local westWalkId = buildingId .. "_PlazaWestWalk"
		registerNode(eastWalkId, vec3(plazaCx + 28, 0, plazaCz - 10), "Frontage", buildingId)
		registerNode(westWalkId, vec3(plazaCx - 28, 0, plazaCz - 10), "Frontage", buildingId)
		connectNodes(navNodes, centerHubId, eastWalkId)
		connectNodes(navNodes, centerHubId, westWalkId)
		connectNodes(navNodes, eastWalkId, frontageId)
		connectNodes(navNodes, westWalkId, frontageId)

		local roadNodeId, parkingSpotIds = registerCurbParkingForBuilding(
			buildingId,
			plazaRow,
			plazaCol,
			"North",
			plazaCx,
			frontageId
		)

		local stationIds: { string } = {}
		local stallOffsets = { -16.5, -5.5, 5.5, 16.5 }
		for idx, xOff in stallOffsets do
			local stall = registerStation(
				buildingId,
				"Toilet",
				1,
				string.format("Central Public Stall #%d", idx),
				vec3(bCenter.x + xOff, 0, bCenter.z + 4),
				0,
				interiorId
			)
			table.insert(stationIds, stall.id)
		end

		local patioCoords = {
			{ x = -24, z = 4 },
			{ x = -24, z = 16 },
			{ x = -14, z = 10 },
			{ x = 24, z = 4 },
			{ x = 24, z = 16 },
			{ x = 14, z = 10 },
		}
		for idx, coord in patioCoords do
			local patioTable = registerStation(
				buildingId,
				"Dining",
				1,
				string.format("Plaza Food Patio #%d", idx),
				vec3(plazaCx + coord.x, 0, plazaCz + coord.z),
				0,
				centerHubId
			)
			table.insert(stationIds, patioTable.id)
		end

		for idx, xOff in { -12, 12 } do
			local bench = registerStation(
				buildingId,
				"Lounge",
				1,
				string.format("Central Plaza Bench #%d", idx),
				vec3(plazaCx + xOff, 0, plazaCz + 20),
				0,
				centerHubId
			)
			table.insert(stationIds, bench.id)
		end

		local publicPavilion: Types.Building = {
			id = buildingId,
			name = "Central Park Plaza & Comfort Station",
			kind = "PublicRestroom",
			stories = 1,
			floorHeight = floorHeight,
			blockRow = plazaRow,
			blockCol = plazaCol,
			lotLabel = string.format("Block %s%d Plaza", string.char(64 + plazaRow), plazaCol),
			center = bCenter,
			size = bSize,
			doorPosition = doorPos,
			doorFacingYawDeg = 0,
			frontageNodeId = frontageId,
			doorNodeId = doorId,
			interiorNodeId = interiorId,
			roadNodeId = roadNodeId,
			parkingSpotIds = parkingSpotIds,
			wallColor = { r = 205, g = 216, b = 204 },
			accentColor = { r = 64, g = 132, b = 96 },
			stationIds = stationIds,
		}
		table.insert(buildings, publicPavilion)
		buildingsById[buildingId] = publicPavilion
	end

	-- 4. Instantiate 1-, 2-, and 3-Story Residential, Cafe, & Workplace Buildings
	local resNameIdx = 0
	local workNameIdx = 0
	local cafeNameIdx = 0
	local commercialIdx = 0

	for idx, spec in lotSpecs do
		buildingCounter += 1
		local buildingId = string.format("Bldg_%02d", buildingCounter)
		local isResidential = (idx <= residentialLotCount)
		local kind: Types.BuildingKind
		if isResidential then
			kind = "Residential"
		else
			commercialIdx += 1
			kind = if commercialIdx % 4 == 1 then "Cafe" else "Workplace"
		end

		-- Story distribution: Downtown towers are 2-3 stories; Outer ring is 1-2 stories
		local stories: number
		if kind == "Cafe" then
			stories = if spec.isDowntown or rng:chance(0.5) then 2 else 1
		elseif spec.isDowntown then
			stories = if rng:chance(0.58) then 3 else 2
		else
			local roll = rng:nextFloat()
			stories = if roll < 0.45 then 1 elseif roll < 0.85 then 2 else 3
		end

		local cx, cz = blockCenter(spec.row, spec.col)
		local sign = if spec.lotSide == "North" then -1 else 1
		local bWidth = 68
		local bDepth = 30
		local bHeight = stories * floorHeight + 2.0
		local bCenterZ = cz + sign * 23
		local bCenter = vec3(cx, 0, bCenterZ)
		local doorZ = bCenterZ + sign * (bDepth * 0.5)
		local doorPos = vec3(cx, 0, doorZ)
		local frontagePos = vec3(cx, 0, cz + sign * sidewalkOffset)
		local interiorPos = vec3(cx + 2, 0, bCenterZ + sign * 5)
		local doorFacingYawDeg = if spec.lotSide == "North" then 0 else 180

		local frontageId = buildingId .. "_Frontage"
		local doorId = buildingId .. "_Door"
		local interiorId = buildingId .. "_Interior_F1"

		registerNode(frontageId, frontagePos, "Frontage", buildingId)
		registerNode(doorId, doorPos, "Door", buildingId)
		registerNode(interiorId, interiorPos, "Interior", buildingId)

		if spec.lotSide == "North" then
			spliceNodeOnEdge(
				navNodes,
				cornerId(spec.row, spec.col, "NW"),
				cornerId(spec.row, spec.col, "NE"),
				frontageId
			)
		else
			spliceNodeOnEdge(
				navNodes,
				cornerId(spec.row, spec.col, "SW"),
				cornerId(spec.row, spec.col, "SE"),
				frontageId
			)
		end

		connectNodes(navNodes, frontageId, doorId)
		connectNodes(navNodes, doorId, interiorId)

		local roadNodeId, parkingSpotIds = registerCurbParkingForBuilding(
			buildingId,
			spec.row,
			spec.col,
			spec.lotSide,
			cx,
			frontageId
		)

		-- Create interior floor hubs and staircase waypoint chains for floors 2 & 3
		-- West stairwell bay occupies x in [cx - 33, cx - 22] so stations stay in x in [cx - 19, cx + 26]
		local floorHubIds: { [number]: string } = {
			[1] = interiorId,
		}
		local stairFrontZ = bCenterZ + sign * 8.0
		local stairBackZ = bCenterZ - sign * 7.5
		local backLandingZ = bCenterZ - sign * 11.2

		if stories >= 2 then
			local lane1X = cx - 30.0
			local f1StairBot = buildingId .. "_Stair1_Bot"
			local f2StairCrest = buildingId .. "_Stair1_Crest"
			local f2StairTop = buildingId .. "_Stair1_Top"
			local f2Entry = buildingId .. "_F2_Entry"
			local f2Hub = buildingId .. "_Interior_F2"

			registerNode(f1StairBot, vec3(lane1X, 0, stairFrontZ), "Stair", buildingId)
			registerNode(f2StairCrest, vec3(lane1X, floorHeight, stairBackZ), "Stair", buildingId)
			registerNode(f2StairTop, vec3(lane1X, floorHeight, backLandingZ), "Stair", buildingId)
			registerNode(f2Entry, vec3(cx - 18, floorHeight, backLandingZ), "Interior", buildingId)
			registerNode(
				f2Hub,
				vec3(cx + 2, floorHeight, bCenterZ + sign * 4),
				"Interior",
				buildingId
			)

			connectNodes(navNodes, interiorId, f1StairBot)
			connectNodes(navNodes, f1StairBot, f2StairCrest)
			connectNodes(navNodes, f2StairCrest, f2StairTop)
			connectNodes(navNodes, f2StairTop, f2Entry)
			connectNodes(navNodes, f2Entry, f2Hub)
			floorHubIds[2] = f2Hub
		end

		if stories >= 3 then
			local lane2X = cx - 25.0
			local f2FrontEntry = buildingId .. "_F2_Stair2_Lead"
			local f2StairBot = buildingId .. "_Stair2_Bot"
			local f3StairCrest = buildingId .. "_Stair2_Crest"
			local f3StairTop = buildingId .. "_Stair2_Top"
			local f3Entry = buildingId .. "_F3_Entry"
			local f3Hub = buildingId .. "_Interior_F3"

			registerNode(
				f2FrontEntry,
				vec3(cx - 18, floorHeight, stairFrontZ + sign * 2.5),
				"Interior",
				buildingId
			)
			registerNode(f2StairBot, vec3(lane2X, floorHeight, stairFrontZ), "Stair", buildingId)
			registerNode(
				f3StairCrest,
				vec3(lane2X, floorHeight * 2, stairBackZ),
				"Stair",
				buildingId
			)
			registerNode(
				f3StairTop,
				vec3(lane2X, floorHeight * 2, backLandingZ),
				"Stair",
				buildingId
			)
			registerNode(
				f3Entry,
				vec3(cx - 18, floorHeight * 2, backLandingZ),
				"Interior",
				buildingId
			)
			registerNode(
				f3Hub,
				vec3(cx + 2, floorHeight * 2, bCenterZ + sign * 4),
				"Interior",
				buildingId
			)

			connectNodes(navNodes, floorHubIds[2], f2FrontEntry)
			connectNodes(navNodes, f2FrontEntry, f2StairBot)
			connectNodes(navNodes, f2StairBot, f3StairCrest)
			connectNodes(navNodes, f3StairCrest, f3StairTop)
			connectNodes(navNodes, f3StairTop, f3Entry)
			connectNodes(navNodes, f3Entry, f3Hub)
			floorHubIds[3] = f3Hub
		end

		local blockCode = string.format(
			"%s%d%s",
			string.char(64 + spec.row),
			spec.col,
			string.sub(spec.lotSide, 1, 1)
		)
		local bName: string
		local palette: { wall: Types.Rgb, accent: Types.Rgb }
		local stationIds: { string } = {}

		local backZ = bCenterZ - sign * 8.0
		local midZ = bCenterZ + sign * 3.5

		if kind == "Residential" then
			resNameIdx += 1
			local baseName =
				trimLeading(residentialNamesPool[((resNameIdx - 1) % #residentialNamesPool) + 1])
			bName = string.format("%s (%s, %dF)", baseName, blockCode, stories)
			palette = rng:pick(RESIDENTIAL_PALETTES)

			-- Populate every story with 2-3 apartments (Beds + Lounges + Kitchen Table + Shared Floor Restroom)
			local bedXOffsets = if stories == 1 then { -24, -13, -2 } else { -16, -4, 7 }
			for fl = 1, stories do
				local yElev = (fl - 1) * floorHeight
				local hubId = floorHubIds[fl]
				local floorTag = string.format("%s %dF", blockCode, fl)

				for unitIdx, xOff in bedXOffsets do
					local bed = registerStation(
						buildingId,
						"Bed",
						fl,
						string.format("%s Bed #%d", floorTag, unitIdx),
						vec3(cx + xOff, yElev, backZ),
						doorFacingYawDeg,
						hubId
					)
					table.insert(stationIds, bed.id)

					local lounge = registerStation(
						buildingId,
						"Lounge",
						fl,
						string.format("%s Sofa #%d", floorTag, unitIdx),
						vec3(cx + xOff, yElev, midZ),
						doorFacingYawDeg,
						hubId
					)
					table.insert(stationIds, lounge.id)
				end

				local kitchenSeat = registerStation(
					buildingId,
					"Dining",
					fl,
					string.format("%s Kitchen Table", floorTag),
					vec3(cx + 16, yElev, midZ),
					doorFacingYawDeg,
					hubId
				)
				table.insert(stationIds, kitchenSeat.id)

				local homeToilet = registerStation(
					buildingId,
					"Toilet",
					fl,
					string.format("%s Restroom", floorTag),
					vec3(cx + 25, yElev, backZ),
					doorFacingYawDeg,
					hubId
				)
				table.insert(stationIds, homeToilet.id)
			end
		elseif kind == "Cafe" then
			cafeNameIdx += 1
			local baseName = trimLeading(cafeNamesPool[((cafeNameIdx - 1) % #cafeNamesPool) + 1])
			bName = string.format("%s (%s, %dF)", baseName, blockCode, stories)
			palette = rng:pick(CAFE_PALETTES)

			for fl = 1, stories do
				local yElev = (fl - 1) * floorHeight
				local hubId = floorHubIds[fl]
				local floorTag = string.format("%s %dF", baseName, fl)

				if fl == 1 then
					-- Ground floor barista/kitchen counters + dining booths + restroom
					local counterOffsets = if stories == 1 then { -24, -15, -6 } else { -16, -7 }
					for deskIdx, xOff in counterOffsets do
						local counter = registerStation(
							buildingId,
							"Workstation",
							1,
							string.format("%s Counter #%d", blockCode, deskIdx),
							vec3(cx + xOff, yElev, backZ),
							doorFacingYawDeg,
							hubId
						)
						table.insert(stationIds, counter.id)
					end
				end

				local boothXs = if fl == 1 then { 4, 14 } else { -14, -3, 8, 17 }
				for bIdx, bx in boothXs do
					local boothBack = registerStation(
						buildingId,
						"Dining",
						fl,
						string.format("%s Booth #%dA", floorTag, bIdx),
						vec3(cx + bx, yElev, backZ),
						doorFacingYawDeg,
						hubId
					)
					table.insert(stationIds, boothBack.id)

					if fl == 1 or bIdx <= 2 then
						local boothMid = registerStation(
							buildingId,
							"Dining",
							fl,
							string.format("%s Booth #%dB", floorTag, bIdx),
							vec3(cx + bx, yElev, midZ),
							doorFacingYawDeg,
							hubId
						)
						table.insert(stationIds, boothMid.id)
					end
				end

				local cafeToilet = registerStation(
					buildingId,
					"Toilet",
					fl,
					string.format("%s %dF Restroom", blockCode, fl),
					vec3(cx + 25, yElev, backZ),
					doorFacingYawDeg,
					hubId
				)
				table.insert(stationIds, cafeToilet.id)
			end
		else
			workNameIdx += 1
			local baseName =
				trimLeading(workplaceNamesPool[((workNameIdx - 1) % #workplaceNamesPool) + 1])
			bName = string.format("%s (%s, %dF)", baseName, blockCode, stories)
			palette = rng:pick(WORKPLACE_PALETTES)

			local deskXOffsets = if stories == 1 then { -25, -14, -3, 8 } else { -16, -6, 4, 14 }
			for fl = 1, stories do
				local yElev = (fl - 1) * floorHeight
				local hubId = floorHubIds[fl]
				local floorTag = string.format("%s %dF", blockCode, fl)

				for deskIdx, xOff in deskXOffsets do
					local desk = registerStation(
						buildingId,
						"Workstation",
						fl,
						string.format("%s Desk #%d", floorTag, deskIdx),
						vec3(cx + xOff, yElev, backZ),
						doorFacingYawDeg,
						hubId
					)
					table.insert(stationIds, desk.id)
				end

				local breakTable = registerStation(
					buildingId,
					"Dining",
					fl,
					string.format("%s Breakroom", floorTag),
					vec3(cx - 10, yElev, midZ),
					doorFacingYawDeg,
					hubId
				)
				table.insert(stationIds, breakTable.id)

				local workToilet = registerStation(
					buildingId,
					"Toilet",
					fl,
					string.format("%s Restroom", floorTag),
					vec3(cx + 25, yElev, backZ),
					doorFacingYawDeg,
					hubId
				)
				table.insert(stationIds, workToilet.id)
			end
		end

		local building: Types.Building = {
			id = buildingId,
			name = bName,
			kind = kind,
			stories = stories,
			floorHeight = floorHeight,
			blockRow = spec.row,
			blockCol = spec.col,
			lotLabel = "Block " .. blockCode,
			center = bCenter,
			size = vec3(bWidth, bHeight, bDepth),
			doorPosition = doorPos,
			doorFacingYawDeg = doorFacingYawDeg,
			frontageNodeId = frontageId,
			doorNodeId = doorId,
			interiorNodeId = interiorId,
			roadNodeId = roadNodeId,
			parkingSpotIds = parkingSpotIds,
			wallColor = palette.wall,
			accentColor = palette.accent,
			stationIds = stationIds,
		}
		table.insert(buildings, building)
		buildingsById[buildingId] = building
	end

	-- Connect mid-block pedestrian crosswalks between directly opposing North/South building frontages
	for _, bA in buildings do
		for _, bB in buildings do
			if bA.id < bB.id and bA.blockCol == bB.blockCol then
				local nodeA = navNodes[bA.frontageNodeId]
				local nodeB = navNodes[bB.frontageNodeId]
				if nodeA ~= nil and nodeB ~= nil then
					local dx = math.abs(nodeA.position.x - nodeB.position.x)
					local dz = math.abs(nodeA.position.z - nodeB.position.z)
					if dx < 2 and dz <= roadWidth + 10 then
						connectNodes(navNodes, nodeA.id, nodeB.id)
					end
				end
			end
		end
	end

	return {
		seed = config.seed,
		gridRows = rows,
		gridCols = cols,
		blockSize = blockSize,
		roadWidth = roadWidth,
		floorHeight = floorHeight,
		worldWidth = worldWidth,
		worldDepth = worldDepth,
		spawnPosition = spawnPosition,
		blocks = blocks,
		roads = roads,
		buildings = buildings,
		buildingsById = buildingsById,
		stations = stations,
		stationsById = stationsById,
		parkingSpots = parkingSpots,
		parkingSpotsById = parkingSpotsById,
		navNodes = navNodes,
		roadNodes = roadNodes,
	}
end

return CityGenerator
