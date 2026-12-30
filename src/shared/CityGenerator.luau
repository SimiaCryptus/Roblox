--!strict

local Rng = require("./Rng")
local Types = require("./Types")

local CityGenerator = {}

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
	"Cloverfield Studios",
	"Juniper House",
	"Lantern Walk Flats",
}

local WORKPLACE_NAMES: { string } = {
	"OmniCorp Office",
	"Pixel Foundry",
	"Metro Dispatch Hub",
	"Civic Printworks",
	"Gearworks Lab",
	"Apex Analytics",
	"Starlight Logistics",
	"Brick & Mortar Supply",
	"CloudNine Bureau",
}

local CAFE_NAMES: { string } = {
	"Bean & Byte Cafe",
	"Sunrise Noodle Bar",
	"Cornerstone Diner",
	"Golden Waffle House",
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

local function addNeighborUnique(node: Types.NavNode, neighborId: string)
	for _, existing in node.neighbors do
		if existing == neighborId then
			return
		end
	end
	table.insert(node.neighbors, neighborId)
end

local function connectNodes(navNodes: { [string]: Types.NavNode }, idA: string, idB: string)
	local a = navNodes[idA]
	local b = navNodes[idB]
	if a == nil or b == nil or idA == idB then
		return
	end
	addNeighborUnique(a, idB)
	addNeighborUnique(b, idA)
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

function CityGenerator.defaultConfig(seed: number): Types.CityConfig
	return {
		seed = seed,
		gridRows = 3,
		gridCols = 3,
		blockSize = 88,
		roadWidth = 24,
	}
end

function CityGenerator.generate(config: Types.CityConfig): Types.City
	local rng = Rng.new(config.seed)
	local rows = math.max(2, config.gridRows)
	local cols = math.max(2, config.gridCols)
	local blockSize = config.blockSize
	local roadWidth = config.roadWidth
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
	local navNodes: { [string]: Types.NavNode } = {}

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

	local function blockCenter(r: number, c: number): (number, number)
		local cx = originX + roadWidth + (c - 0.5) * blockSize + (c - 1) * roadWidth
		local cz = originZ + roadWidth + (r - 0.5) * blockSize + (r - 1) * roadWidth
		return cx, cz
	end

	-- 1. Build Road Grid (horizontal streets, vertical avenues, intersections)
	for r = 0, rows do
		local roadZ = originZ + roadWidth * 0.5 + r * pitch
		for c = 1, cols do
			local cx, _ = blockCenter(1, c)
			local road: Types.RoadSegment = {
				id = string.format("Road_H_%d_%d", r, c),
				center = vec3(cx, 0, roadZ),
				size = vec3(blockSize, 0.5, roadWidth),
				orientation = "Horizontal",
			}
			table.insert(roads, road)
		end
	end
	for c = 0, cols do
		local roadX = originX + roadWidth * 0.5 + c * pitch
		for r = 1, rows do
			local _, cz = blockCenter(r, 1)
			local road: Types.RoadSegment = {
				id = string.format("Road_V_%d_%d", r, c),
				center = vec3(roadX, 0, cz),
				size = vec3(roadWidth, 0.5, blockSize),
				orientation = "Vertical",
			}
			table.insert(roads, road)
		end
	end
	for r = 0, rows do
		local roadZ = originZ + roadWidth * 0.5 + r * pitch
		for c = 0, cols do
			local roadX = originX + roadWidth * 0.5 + c * pitch
			local road: Types.RoadSegment = {
				id = string.format("Road_X_%d_%d", r, c),
				center = vec3(roadX, 0, roadZ),
				size = vec3(roadWidth, 0.5, roadWidth),
				orientation = "Intersection",
			}
			table.insert(roads, road)
		end
	end

	-- 2. Register Block Plots and Sidewalk Corner Waypoints
	local sidewalkOffset = blockSize * 0.5 - 2.5
	local function cornerId(r: number, c: number, tag: string): string
		return string.format("Corner_%d_%d_%s", r, c, tag)
	end

	for r = 1, rows do
		for c = 1, cols do
			local cx, cz = blockCenter(r, c)
			local isPlaza = (r == plazaRow and c == plazaCol)
			table.insert(blocks, {
				row = r,
				col = c,
				center = vec3(cx, 0, cz),
				size = vec3(blockSize, 1, blockSize),
				isPlaza = isPlaza,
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
		end
	end

	-- Connect crosswalks between neighboring blocks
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

	-- 3. Plan Lot Assignments (North & South lots on every non-plaza block)
	type LotSpec = {
		row: number,
		col: number,
		lotSide: "North" | "South",
	}

	local lotSpecs: { LotSpec } = {}
	for r = 1, rows do
		for c = 1, cols do
			if not (r == plazaRow and c == plazaCol) then
				local northLot: LotSpec = { row = r, col = c, lotSide = "North" }
				local southLot: LotSpec = { row = r, col = c, lotSide = "South" }
				table.insert(lotSpecs, northLot)
				table.insert(lotSpecs, southLot)
			end
		end
	end
	rng:shuffle(lotSpecs)

	-- Ensure balanced Residential (~56%), Workplace, and dedicated Cafe/Diner mix
	local residentialLotCount = math.max(2, math.ceil(#lotSpecs * 0.56))
	local residentialNamesPool = table.clone(RESIDENTIAL_NAMES)
	local workplaceNamesPool = table.clone(WORKPLACE_NAMES)
	local cafeNamesPool = table.clone(CAFE_NAMES)
	rng:shuffle(residentialNamesPool)
	rng:shuffle(workplaceNamesPool)
	rng:shuffle(cafeNamesPool)

	local buildingCounter = 0
	local stationCounter = 0

	local function registerStation(
		buildingId: string,
		kind: Types.StationKind,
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
		local stationId = string.format("%s-%02d", prefix, stationCounter)
		local nodeId = "StationNode_" .. stationId
		registerNode(nodeId, pos, "Station", buildingId)
		connectNodes(navNodes, connectToNodeId, nodeId)

		local station: Types.Station = {
			id = stationId,
			buildingId = buildingId,
			kind = kind,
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

	-- 4. Instantiate Central Civic Plaza + 4-Stall Public Restroom Pavilion + Outdoor Food Patio
	local plazaCx, plazaCz = blockCenter(plazaRow, plazaCol)
	local spawnPosition = vec3(plazaCx, 3, plazaCz + 8)

	do
		buildingCounter += 1
		local buildingId = string.format("Bldg_%02d", buildingCounter)
		local bCenter = vec3(plazaCx, 0, plazaCz - 19)
		local bSize = vec3(44, 12, 20)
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

		-- South plaza promenade & patio hub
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
		registerNode(eastWalkId, vec3(plazaCx + 26, 0, plazaCz - 10), "Frontage", buildingId)
		registerNode(westWalkId, vec3(plazaCx - 26, 0, plazaCz - 10), "Frontage", buildingId)
		connectNodes(navNodes, centerHubId, eastWalkId)
		connectNodes(navNodes, centerHubId, westWalkId)
		connectNodes(navNodes, eastWalkId, frontageId)
		connectNodes(navNodes, westWalkId, frontageId)

		local stationIds: { string } = {}
		local stallOffsets = { -15, -5, 5, 15 }
		for idx, xOff in stallOffsets do
			local stall = registerStation(
				buildingId,
				"Toilet",
				string.format("Central Public Stall #%d", idx),
				vec3(bCenter.x + xOff, 0, bCenter.z + 4),
				0,
				interiorId
			)
			table.insert(stationIds, stall.id)
		end

		-- Outdoor Plaza Food Patio Tables (east & west of central lawn)
		local patioCoords = {
			{ x = -22, z = 4 },
			{ x = -22, z = 16 },
			{ x = 22, z = 4 },
			{ x = 22, z = 16 },
		}
		for idx, coord in patioCoords do
			local patioTable = registerStation(
				buildingId,
				"Dining",
				string.format("Plaza Food Patio #%d", idx),
				vec3(plazaCx + coord.x, 0, plazaCz + coord.z),
				0,
				centerHubId
			)
			table.insert(stationIds, patioTable.id)
		end

		-- Park benches in the plaza
		local benchOffsets = { -12, 12 }
		for idx, xOff in benchOffsets do
			local bench = registerStation(
				buildingId,
				"Lounge",
				string.format("Central Plaza Bench #%d", idx),
				vec3(plazaCx + xOff, 0, plazaCz + 18),
				0,
				centerHubId
			)
			table.insert(stationIds, bench.id)
		end

		local publicPavilion: Types.Building = {
			id = buildingId,
			name = "Central Park Plaza & Comfort Station",
			kind = "PublicRestroom",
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
			wallColor = { r = 205, g = 216, b = 204 },
			accentColor = { r = 64, g = 132, b = 96 },
			stationIds = stationIds,
		}
		table.insert(buildings, publicPavilion)
		buildingsById[buildingId] = publicPavilion
	end

	-- 5. Instantiate Residential, Cafe/Diner, & Workplace Buildings across Surrounding Lots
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
			-- Make 2 commercial lots dedicated Cafes/Diners and the rest Offices/Workshops
			kind = if commercialIdx <= 2 then "Cafe" else "Workplace"
		end

		local cx, cz = blockCenter(spec.row, spec.col)
		local sign = if spec.lotSide == "North" then -1 else 1
		local bWidth = 68
		local bDepth = 32
		local bHeight = if isResidential then 13 else 15
		local bCenterZ = cz + sign * 21
		local bCenter = vec3(cx, 0, bCenterZ)
		local doorZ = bCenterZ + sign * (bDepth * 0.5)
		local doorPos = vec3(cx, 0, doorZ)
		local frontagePos = vec3(cx, 0, cz + sign * sidewalkOffset)
		local interiorPos = vec3(cx, 0, bCenterZ + sign * 5)
		local doorFacingYawDeg = if spec.lotSide == "North" then 0 else 180

		local frontageId = buildingId .. "_Frontage"
		local doorId = buildingId .. "_Door"
		local interiorId = buildingId .. "_Interior"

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

		local blockCode = string.format(
			"%s%d%s",
			string.char(64 + spec.row),
			spec.col,
			string.sub(spec.lotSide, 1, 1)
		)
		local bName: string
		local palette: { wall: Types.Rgb, accent: Types.Rgb }
		local stationIds: { string } = {}

		local backZ = bCenterZ - sign * 8
		local midZ = bCenterZ + sign * 3

		if kind == "Residential" then
			resNameIdx += 1
			local baseName = residentialNamesPool[((resNameIdx - 1) % #residentialNamesPool) + 1]
			bName = string.format("%s (%s)", baseName, blockCode)
			palette = rng:pick(RESIDENTIAL_PALETTES)

			-- 3 Beds, 3 Lounges, 2 Home Kitchen Dining seats, 1 Shared Bathroom Stall
			local bedOffsets = { -25, -14, -3 }
			for unitIdx, xOff in bedOffsets do
				local bed = registerStation(
					buildingId,
					"Bed",
					string.format("%s Bed #%d", blockCode, unitIdx),
					vec3(cx + xOff, 0, backZ),
					doorFacingYawDeg,
					interiorId
				)
				table.insert(stationIds, bed.id)

				local lounge = registerStation(
					buildingId,
					"Lounge",
					string.format("%s Sofa #%d", blockCode, unitIdx),
					vec3(cx + xOff, 0, midZ),
					doorFacingYawDeg,
					interiorId
				)
				table.insert(stationIds, lounge.id)
			end

			for seatIdx, zPos in { backZ, midZ } do
				local kitchenSeat = registerStation(
					buildingId,
					"Dining",
					string.format("%s Kitchen Table #%d", blockCode, seatIdx),
					vec3(cx + 11, 0, zPos),
					doorFacingYawDeg,
					interiorId
				)
				table.insert(stationIds, kitchenSeat.id)
			end

			local homeToilet = registerStation(
				buildingId,
				"Toilet",
				string.format("%s Home Restroom", blockCode),
				vec3(cx + 24, 0, backZ),
				doorFacingYawDeg,
				interiorId
			)
			table.insert(stationIds, homeToilet.id)
		elseif kind == "Cafe" then
			cafeNameIdx += 1
			local baseName = cafeNamesPool[((cafeNameIdx - 1) % #cafeNamesPool) + 1]
			bName = string.format("%s (%s)", baseName, blockCode)
			palette = rng:pick(CAFE_PALETTES)

			-- 3 Staff Workstations (counters/kitchen) + 4 Customer Dining Booths + 1 Restroom
			local counterOffsets = { -25, -16, -7 }
			for deskIdx, xOff in counterOffsets do
				local counter = registerStation(
					buildingId,
					"Workstation",
					string.format("%s Service Counter #%d", blockCode, deskIdx),
					vec3(cx + xOff, 0, backZ),
					doorFacingYawDeg,
					interiorId
				)
				table.insert(stationIds, counter.id)
			end

			local boothCoords = {
				{ x = 5, z = backZ },
				{ x = 14, z = backZ },
				{ x = 5, z = midZ },
				{ x = 14, z = midZ },
			}
			for boothIdx, bc in boothCoords do
				local booth = registerStation(
					buildingId,
					"Dining",
					string.format("%s Booth #%d", bName, boothIdx),
					vec3(cx + bc.x, 0, bc.z),
					doorFacingYawDeg,
					interiorId
				)
				table.insert(stationIds, booth.id)
			end

			local cafeToilet = registerStation(
				buildingId,
				"Toilet",
				string.format("%s Restroom", blockCode),
				vec3(cx + 25, 0, backZ),
				doorFacingYawDeg,
				interiorId
			)
			table.insert(stationIds, cafeToilet.id)
		else
			workNameIdx += 1
			local baseName = workplaceNamesPool[((workNameIdx - 1) % #workplaceNamesPool) + 1]
			bName = string.format("%s (%s)", baseName, blockCode)
			palette = rng:pick(WORKPLACE_PALETTES)

			-- 4 Workstations + 2 Breakroom Dining Tables + 1 or 2 Workplace Toilet Stalls
			local deskOffsets = { -25, -14, -3, 8 }
			for deskIdx, xOff in deskOffsets do
				local desk = registerStation(
					buildingId,
					"Workstation",
					string.format("%s Desk #%d", blockCode, deskIdx),
					vec3(cx + xOff, 0, backZ),
					doorFacingYawDeg,
					interiorId
				)
				table.insert(stationIds, desk.id)
			end

			local breakroomOffsets = { -20, -9 }
			for brIdx, xOff in breakroomOffsets do
				local breakTable = registerStation(
					buildingId,
					"Dining",
					string.format("%s Breakroom Table #%d", blockCode, brIdx),
					vec3(cx + xOff, 0, midZ),
					doorFacingYawDeg,
					interiorId
				)
				table.insert(stationIds, breakTable.id)
			end

			local stallCount = if workNameIdx % 2 == 1 then 2 else 1
			for stallIdx = 1, stallCount do
				local stallZ = if stallIdx == 1 then backZ else midZ
				local workToilet = registerStation(
					buildingId,
					"Toilet",
					string.format("%s Restroom #%d", blockCode, stallIdx),
					vec3(cx + 25, 0, stallZ),
					doorFacingYawDeg,
					interiorId
				)
				table.insert(stationIds, workToilet.id)
			end
		end

		local building: Types.Building = {
			id = buildingId,
			name = bName,
			kind = kind,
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
			wallColor = palette.wall,
			accentColor = palette.accent,
			stationIds = stationIds,
		}
		table.insert(buildings, building)
		buildingsById[buildingId] = building
	end

	-- Connect mid-block crosswalks between directly opposing North/South building frontages
	for _, bA in buildings do
		for _, bB in buildings do
			if bA.id < bB.id and bA.blockCol == bB.blockCol then
				local nodeA = navNodes[bA.frontageNodeId]
				local nodeB = navNodes[bB.frontageNodeId]
				if nodeA ~= nil and nodeB ~= nil then
					local dx = math.abs(nodeA.position.x - nodeB.position.x)
					local dz = math.abs(nodeA.position.z - nodeB.position.z)
					if dx < 2 and dz <= roadWidth + 8 then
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
		worldWidth = worldWidth,
		worldDepth = worldDepth,
		spawnPosition = spawnPosition,
		blocks = blocks,
		roads = roads,
		buildings = buildings,
		buildingsById = buildingsById,
		stations = stations,
		stationsById = stationsById,
		navNodes = navNodes,
	}
end

return CityGenerator
