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
	"Bean & Byte Roasters",
	"Metro Dispatch Hub",
	"Civic Printworks",
	"Gearworks Lab",
	"Apex Analytics",
	"Starlight Logistics",
	"brick & Mortar Supply",
	"CloudNine Bureau",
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
	{ wall = { r = 212, g = 198, b = 174 }, accent = { r = 168, g = 104, b = 44 } },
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
	local roadCounter = 0
	for r = 0, rows do
		local roadZ = originZ + roadWidth * 0.5 + r * pitch
		for c = 1, cols do
			local cx, _ = blockCenter(1, c)
			roadCounter += 1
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
			roadCounter += 1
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
			roadCounter += 1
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

	-- Ensure balanced Residential (~56%) and Workplace (~44%) mix
	local residentialLotCount = math.max(2, math.ceil(#lotSpecs * 0.56))
	local residentialNamesPool = table.clone(RESIDENTIAL_NAMES)
	local workplaceNamesPool = table.clone(WORKPLACE_NAMES)
	rng:shuffle(residentialNamesPool)
	rng:shuffle(workplaceNamesPool)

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

	-- 4. Instantiate Central Civic Plaza + 4-Stall Public Restroom Pavilion
	local plazaCx, plazaCz = blockCenter(plazaRow, plazaCol)
	local spawnPosition = vec3(plazaCx, 3, plazaCz + 10)

	do
		buildingCounter += 1
		local buildingId = string.format("Bldg_%02d", buildingCounter)
		local bCenter = vec3(plazaCx, 0, plazaCz - 18)
		local bSize = vec3(44, 12, 22)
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

		-- Also connect south plaza promenade so people cutting across the park can enter smoothly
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
		registerNode(centerHubId, vec3(plazaCx, 0, plazaCz + 8), "Frontage", buildingId)
		connectNodes(navNodes, southPromenadeId, centerHubId)
		-- Route around pavilion exterior to frontage
		local eastWalkId = buildingId .. "_PlazaEastWalk"
		local westWalkId = buildingId .. "_PlazaWestWalk"
		registerNode(eastWalkId, vec3(plazaCx + 26, 0, plazaCz - 12), "Frontage", buildingId)
		registerNode(westWalkId, vec3(plazaCx - 26, 0, plazaCz - 12), "Frontage", buildingId)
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
				vec3(bCenter.x + xOff, 0, bCenter.z + 5),
				0,
				interiorId
			)
			table.insert(stationIds, stall.id)
		end

		-- Park benches in the plaza
		local benchOffsets = { -14, 14 }
		for idx, xOff in benchOffsets do
			local bench = registerStation(
				buildingId,
				"Lounge",
				string.format("Central Plaza Bench #%d", idx),
				vec3(plazaCx + xOff, 0, plazaCz + 16),
				0,
				centerHubId
			)
			table.insert(stationIds, bench.id)
		end

		local publicPavilion: Types.Building = {
			id = buildingId,
			name = "Central Park Comfort Station",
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

	-- 5. Instantiate Residential & Workplace Buildings across Surrounding Lots
	local resNameIdx = 0
	local workNameIdx = 0

	for idx, spec in lotSpecs do
		buildingCounter += 1
		local buildingId = string.format("Bldg_%02d", buildingCounter)
		local isResidential = (idx <= residentialLotCount)
		local kind: Types.BuildingKind = if isResidential then "Residential" else "Workplace"

		local cx, cz = blockCenter(spec.row, spec.col)
		local sign = if spec.lotSide == "North" then -1 else 1
		-- Lot center offset toward North (-Z) or South (+Z) edge of the 88x88 block
		local bWidth = 68
		local bDepth = 32
		local bHeight = if isResidential then 13 else 15
		local bCenterZ = cz + sign * 21
		local bCenter = vec3(cx, 0, bCenterZ)
		local doorZ = bCenterZ + sign * (bDepth * 0.5)
		local doorPos = vec3(cx, 0, doorZ)
		local frontagePos = vec3(cx, 0, cz + sign * sidewalkOffset)
		local interiorPos = vec3(cx, 0, bCenterZ + sign * 4)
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

		if isResidential then
			resNameIdx += 1
			local baseName = residentialNamesPool[((resNameIdx - 1) % #residentialNamesPool) + 1]
			bName = string.format("%s (%s)", baseName, blockCode)
			palette = rng:pick(RESIDENTIAL_PALETTES)

			-- 3 Beds along back wall (left & center), 3 Lounge spots, 1 Shared Bathroom Stall on far right
			local bedOffsets = { -24, -10, 4 }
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

			local homeToilet = registerStation(
				buildingId,
				"Toilet",
				string.format("%s Home Restroom", blockCode),
				vec3(cx + 24, 0, backZ),
				doorFacingYawDeg,
				interiorId
			)
			table.insert(stationIds, homeToilet.id)
		else
			workNameIdx += 1
			local baseName = workplaceNamesPool[((workNameIdx - 1) % #workplaceNamesPool) + 1]
			bName = string.format("%s (%s)", baseName, blockCode)
			palette = rng:pick(WORKPLACE_PALETTES)

			-- 4 Workstations + 1 or 2 Workplace Toilet Stalls
			local deskOffsets = { -25, -13, 1, 13 }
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

	-- Connect mid-block crosswalks between directly opposing North/South building frontages across horizontal streets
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
