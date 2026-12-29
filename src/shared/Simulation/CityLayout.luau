--!strict

local FoodConfig = require("../Config/FoodConfig")
local SpeciesConfig = require("../Config/SpeciesConfig")
local Vec3 = require("./Vec3")
local WindField = require("./WindField")
local WorldConfig = require("../Config/WorldConfig")

export type Vec3 = Vec3.Vec3
export type DistrictId = WorldConfig.DistrictId
export type FoodId = FoodConfig.FoodId
export type SpeciesId = SpeciesConfig.SpeciesId
export type WindVolume = WindField.WindVolume

export type TotemPlacement = {
	speciesId: SpeciesId,
	x: number,
	y: number,
	z: number,
	yawDeg: number,
}

export type BlockKind =
	"GrandPark"
	| "SkyscraperCanyon"
	| "CafeQuarter"
	| "GlazingShowroom"
	| "IndustrialAlley"
	| "BrownstoneRow"

export type FrontDir = "+Z" | "-Z" | "+X" | "-X"

export type BuildingPlan = {
	name: string,
	x: number,
	z: number,
	sizeX: number,
	sizeY: number,
	sizeZ: number,
	color: { r: number, g: number, b: number },
	trimColor: { r: number, g: number, b: number },
	district: DistrictId,
	frontDir: FrontDir,
	hasWaterTower: boolean,
	hasFireEscape: boolean,
	hasThermal: boolean,
}

export type TreePlan = {
	x: number,
	y: number,
	z: number,
	height: number,
	district: DistrictId,
}

export type PropPlacement = {
	x: number,
	y: number,
	z: number,
	yawDeg: number,
	district: DistrictId,
}

export type AlleyPlan = {
	centerX: number,
	centerZ: number,
	axis: "X" | "Z",
	length: number,
	width: number,
	wallHeight: number,
	district: DistrictId,
}

export type BlockPlan = {
	gx: number,
	gz: number,
	centerX: number,
	centerZ: number,
	kind: BlockKind,
	district: DistrictId,
	yawDeg: number,
	isPrimaryPark: boolean,
	buildings: { BuildingPlan },
	trees: { TreePlan },
	benches: { PropPlacement },
	lamps: { PropPlacement },
	fountains: { PropPlacement },
	birdFeeders: { PropPlacement },
	picnics: { PropPlacement },
	bistros: { PropPlacement },
	planters: { { x: number, y: number, z: number, sx: number, sz: number, district: DistrictId } },
	hotDogCarts: { PropPlacement },
	dumpsters: { PropPlacement },
	pallets: {
		{
			x: number,
			y: number,
			z: number,
			yawDeg: number,
			count: number,
			district: DistrictId,
		}
	},
	showroom: PropPlacement?,
	alley: AlleyPlan?,
}

export type CarPlan = {
	name: string,
	x: number,
	y: number,
	z: number,
	axis: "X" | "Z",
	facingDir: number,
	speed: number,
	minCoord: number,
	maxCoord: number,
	color: { r: number, g: number, b: number },
	targetKind: "ExpensiveCar" | "MovingCar",
}

export type SewerCorridor = {
	axis: "X" | "Z",
	coord: number,
	length: number,
}

export type PipeGatePlan = {
	index: number,
	x: number,
	z: number,
	gapY: number,
	axis: "X" | "Z",
}

export type MegaParkSeam = {
	x: number,
	z: number,
	sx: number,
	sz: number,
	kind: "Horizontal" | "Vertical" | "Cross",
}

export type InfiniteChunkPlan = {
	seed: number,
	gx: number,
	gz: number,
	block: BlockPlan,
	eastIsParkSeam: boolean,
	southIsParkSeam: boolean,
	seIsFourWayPark: boolean,
	powerEast: boolean,
	powerSouth: boolean,
	seamTrees: { TreePlan },
	foodSpawns: { { x: number, y: number, z: number, district: DistrictId, kind: FoodId } },
	windVolumes: { WindVolume },
	stormGrate: { x: number, y: number, z: number, district: DistrictId }?,
	parkedCar: CarPlan?,
	movingCar: CarPlan?,
	humanLoop: { waypoints: { Vec3 }, district: DistrictId }?,
	catPatrol: { Vec3 }?,
	dogPatrol: { Vec3 }?,
	glassRoute: { startPos: Vec3, endPos: Vec3, district: DistrictId }?,
	pipeCourse: { PipeGatePlan }?,
	totem: TotemPlacement?,
}

export type CityPlan = {
	seed: number,
	gridRadius: number,
	blockSize: number,
	roadWidth: number,
	cellPitch: number,
	halfExtent: number,
	roadCoords: { number },
	innerRoadCoords: { number },
	blocks: { BlockPlan },
	blockMap: { [string]: BlockPlan },
	megaParkSeams: { MegaParkSeam },
	megaParkTrees: { TreePlan },
	windVolumes: { WindVolume },
	utilityPoles: { { x: number, z: number, district: DistrictId } },
	powerSpans: { { aIdx: number, bIdx: number, district: DistrictId } },
	sewerCorridors: { SewerCorridor },
	stormGrates: { { x: number, y: number, z: number, district: DistrictId } },
	parkedCars: { CarPlan },
	movingCars: { CarPlan },
	pipeCourse: { PipeGatePlan },
	foodSpawns: { { x: number, y: number, z: number, district: DistrictId, kind: FoodId } },
	totems: { TotemPlacement },
	spawnPoints: { [string]: { Vec3 } },
	humanLoops: { { waypoints: { Vec3 }, district: DistrictId } },
	catPatrols: { { Vec3 } },
	dogPatrols: { { Vec3 } },
	glassRoutes: { { startPos: Vec3, endPos: Vec3, district: DistrictId } },
}

local CityLayout = {}

CityLayout.BLOCK_SIZE = 380
CityLayout.ROAD_WIDTH = 76
CityLayout.CELL_PITCH = 456 -- 380 + 76

type RNG = {
	state: number,
	nextFloat: (self: RNG) -> number,
	nextRange: (self: RNG, minVal: number, maxVal: number) -> number,
	nextInt: (self: RNG, minVal: number, maxVal: number) -> number,
	chance: (self: RNG, prob: number) -> boolean,
}

local function createRNG(seed: number): RNG
	local init = bit32.bxor(math.floor(math.abs(seed)) % 0xFFFFFFFF, 0x9E3779B9)
	if init == 0 then
		init = 0xA5A5A5A5
	end

	local rng = {} :: any
	rng.state = init

	function rng.nextFloat(self: RNG): number
		local x = self.state
		x = bit32.bxor(x, bit32.lshift(x, 13))
		x = bit32.bxor(x, bit32.rshift(x, 17))
		x = bit32.bxor(x, bit32.lshift(x, 5))
		self.state = if x == 0 then 0x12345678 else x
		return (self.state :: number) / 4294967296.0
	end

	function rng.nextRange(self: RNG, minVal: number, maxVal: number): number
		return minVal + (maxVal - minVal) * self:nextFloat()
	end

	function rng.nextInt(self: RNG, minVal: number, maxVal: number): number
		if maxVal <= minVal then
			return minVal
		end
		return minVal + math.floor(self:nextFloat() * (maxVal - minVal + 1))
	end

	function rng.chance(self: RNG, prob: number): boolean
		return self:nextFloat() < prob
	end

	-- Warm up initial state
	for _ = 1, 6 do
		rng:nextFloat()
	end

	return rng :: RNG
end

local function shuffle<T>(rng: RNG, list: { T })
	for i = #list, 2, -1 do
		local j = rng:nextInt(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local BRICK_PALETTES: { { r: number, g: number, b: number } } = {
	{ r = 158, g = 96, b = 76 }, -- Classic terracotta red brick
	{ r = 136, g = 114, b = 98 }, -- Warm brownstone
	{ r = 180, g = 154, b = 124 }, -- Sandstone buff
	{ r = 114, g = 126, b = 142 }, -- Slate blue-gray tower
	{ r = 146, g = 84, b = 72 }, -- Deep burgundy brick
	{ r = 128, g = 132, b = 126 }, -- Limestone ash
	{ r = 164, g = 128, b = 94 }, -- Ochre masonry
	{ r = 96, g = 106, b = 120 }, -- Charcoal steel granite
}

local TRIM_PALETTES: { { r: number, g: number, b: number } } = {
	{ r = 184, g = 176, b = 164 },
	{ r = 204, g = 198, b = 186 },
	{ r = 152, g = 148, b = 142 },
	{ r = 216, g = 208, b = 192 },
}

local CAR_COLORS: { { r: number, g: number, b: number } } = {
	{ r = 204, g = 34, b = 42 },
	{ r = 242, g = 242, b = 246 },
	{ r = 52, g = 108, b = 178 },
	{ r = 228, g = 174, b = 38 },
	{ r = 42, g = 146, b = 98 },
	{ r = 46, g = 50, b = 58 },
	{ r = 216, g = 98, b = 36 },
}

local FRONT_DIRS: { FrontDir } = { "+Z", "-Z", "+X", "-X" }

local function blockKey(gx: number, gz: number): string
	return `{gx},{gz}`
end

local function districtForKind(kind: BlockKind): DistrictId
	if kind == "GrandPark" then
		return "CentralPark"
	elseif kind == "CafeQuarter" then
		return "CafePlaza"
	elseif kind == "GlazingShowroom" then
		return "GlassDistrict"
	elseif kind == "IndustrialAlley" then
		return "AlleyYard"
	else
		return "MainStreet"
	end
end

function CityLayout.generate(seedInput: number?): CityPlan
	local seed = if seedInput ~= nil then math.floor(math.abs(seedInput)) else 1337
	local rng = createRNG(seed)

	local gridRadius = 2 -- 5x5 = 25 massive city blocks
	local blockSize = 380
	local roadWidth = 76
	local cellPitch = blockSize + roadWidth -- 456
	local roadCount = gridRadius * 2 + 2 -- 6 avenues x 6 boulevards
	local halfExtent = gridRadius * cellPitch + blockSize * 0.5 + roadWidth -- 1178 -> 2,356 x 2,356 studs!

	local roadCoords: { number } = {}
	local innerRoadCoords: { number } = {}
	for idx = 1, roadCount do
		local k = idx - (gridRadius + 2) -- -3..2
		local coord = (k + 0.5) * cellPitch -- -1140, -684, -228, 228, 684, 1140
		table.insert(roadCoords, coord)
		if math.abs(coord) < 900 then
			table.insert(innerRoadCoords, coord) -- -684, -228, 228, 684
		end
	end

	-- Carve a contiguous 6-block (2x3 or 3x2 = ~836 x 1,292 studs!) Central Mega-Park!
	local megaWide = rng:chance(0.5)
	local spanW = if megaWide then 3 else 2
	local spanH = if megaWide then 2 else 3
	local startGX = rng:nextInt(-1, 2 - spanW)
	local startGZ = rng:nextInt(-1, 2 - spanH)

	local megaParkSet: { [string]: boolean } = {}
	for dx = 0, spanW - 1 do
		for dz = 0, spanH - 1 do
			megaParkSet[blockKey(startGX + dx, startGZ + dz)] = true
		end
	end
	local primaryParkCell = {
		gx = startGX + math.floor(spanW * 0.5),
		gz = startGZ + math.floor(spanH * 0.5),
	}

	-- Build randomized deck of 19 remaining non-Mega-Park block archetypes
	local deck: { BlockKind } = {
		"GrandPark", -- 1 extra neighborhood botanical park (7 GrandPark blocks total!)
		"SkyscraperCanyon",
		"SkyscraperCanyon",
		"SkyscraperCanyon",
		"SkyscraperCanyon",
		"CafeQuarter",
		"CafeQuarter",
		"CafeQuarter",
		"GlazingShowroom",
		"GlazingShowroom",
		"IndustrialAlley",
		"IndustrialAlley",
		"IndustrialAlley",
		"IndustrialAlley",
		"BrownstoneRow",
		"BrownstoneRow",
		"BrownstoneRow",
		"BrownstoneRow",
		"BrownstoneRow",
	}
	shuffle(rng, deck)

	local blocks: { BlockPlan } = {}
	local blockMap: { [string]: BlockPlan } = {}
	local windVolumes: { WindVolume } = {}
	local foodSpawns: { { x: number, y: number, z: number, district: DistrictId, kind: FoodId } } =
		{}
	local totems: { TotemPlacement } = {}
	local stormGrates: { { x: number, y: number, z: number, district: DistrictId } } = {}
	local humanLoops: { { waypoints: { Vec3 }, district: DistrictId } } = {}
	local catPatrols: { { Vec3 } } = {}
	local dogPatrols: { { Vec3 } } = {}
	local glassRoutes: { { startPos: Vec3, endPos: Vec3, district: DistrictId } } = {}

	local spawnPoints: { [string]: { Vec3 } } = {
		Pigeon = {},
		Crow = {},
		Hawk = {},
		Squirrel = {},
		Raccoon = {},
		Rat = {},
	}

	local deckCursor = 1
	local buildingSeq = 0

	local function makeBuilding(
		prefix: string,
		bx: number,
		bz: number,
		sx: number,
		sy: number,
		sz: number,
		district: DistrictId,
		forceThermal: boolean?
	): BuildingPlan
		buildingSeq += 1
		local bName = `{prefix}_{buildingSeq}`
		local col = BRICK_PALETTES[rng:nextInt(1, #BRICK_PALETTES)]
		local trim = TRIM_PALETTES[rng:nextInt(1, #TRIM_PALETTES)]
		local fDir = FRONT_DIRS[rng:nextInt(1, #FRONT_DIRS)]
		local hasThermal = if forceThermal ~= nil then forceThermal else rng:chance(0.55)
		return {
			name = bName,
			x = bx,
			z = bz,
			sizeX = sx,
			sizeY = sy,
			sizeZ = sz,
			color = col,
			trimColor = trim,
			district = district,
			frontDir = fDir,
			hasWaterTower = sy >= 90 and rng:chance(0.55),
			hasFireEscape = rng:chance(0.65),
			hasThermal = hasThermal,
		}
	end

	for gx = -gridRadius, gridRadius do
		for gz = -gridRadius, gridRadius do
			local isPrimary = (gx == primaryParkCell.gx and gz == primaryParkCell.gz)
			local inMega = megaParkSet[blockKey(gx, gz)] == true
			local kind: BlockKind
			if inMega then
				kind = "GrandPark"
			else
				kind = deck[deckCursor]
				deckCursor += 1
			end

			local district = districtForKind(kind)
			local cx = gx * cellPitch
			local cz = gz * cellPitch
			local yawDeg = rng:nextInt(0, 3) * 90

			local block: BlockPlan = {
				gx = gx,
				gz = gz,
				centerX = cx,
				centerZ = cz,
				kind = kind,
				district = district,
				yawDeg = yawDeg,
				isPrimaryPark = isPrimary,
				buildings = {},
				trees = {},
				benches = {},
				lamps = {},
				fountains = {},
				birdFeeders = {},
				picnics = {},
				bistros = {},
				planters = {},
				hotDogCarts = {},
				dumpsters = {},
				pallets = {},
				showroom = nil,
				alley = nil,
			}

			-- Populate block interior procedurally based on archetype
			if kind == "GrandPark" then
				table.insert(block.fountains, {
					x = cx,
					y = 0.5,
					z = cz,
					yawDeg = yawDeg,
					district = district,
				})

				-- Dual-ring grove of 10-11 COLOSSAL multi-branch cathedral trees (148..230 studs tall!)
				local outerCount = rng:nextInt(7, 8)
				for t = 1, outerCount do
					local angle = (t - 1) * (math.pi * 2 / outerCount) + rng:nextRange(-0.18, 0.18)
					local radius = rng:nextRange(108, 162)
					local tx = cx + math.cos(angle) * radius
					local tz = cz + math.sin(angle) * radius
					local th = rng:nextRange(148, 224)
					table.insert(block.trees, {
						x = tx,
						y = 0.5,
						z = tz,
						height = th,
						district = district,
					})
					foodSpawns[#foodSpawns + 1] = {
						x = tx + 10,
						y = 1.4,
						z = tz + 10,
						district = district,
						kind = "Acorn",
					}
					if t <= 2 then
						-- Spawn right beside a colossal trunk/bough within SDF auto-grab shell!
						table.insert(spawnPoints.Squirrel, Vec3.new(tx, th * 0.42, tz + 9.5))
					end
					if t == 1 and isPrimary then
						-- Squirrel Totem: Ancient Tree Acorn Nook mounted right on the primary colossal park oak!
						totems[#totems + 1] = {
							speciesId = "Squirrel",
							x = tx,
							y = 26.0,
							z = tz + th * 0.045,
							yawDeg = 0,
						}
					end
				end

				-- Inner cathedral ring of 3 towering 172..232-stud trees framing the fountain glade
				for t = 1, 3 do
					local angle = (t - 1) * (math.pi * 2 / 3) + math.rad(yawDeg) + 0.4
					local radius = rng:nextRange(58, 78)
					local tx = cx + math.cos(angle) * radius
					local tz = cz + math.sin(angle) * radius
					local th = rng:nextRange(172, 232)
					table.insert(block.trees, {
						x = tx,
						y = 0.5,
						z = tz,
						height = th,
						district = district,
					})
				end

				-- Benches & Victorian lamps along the park promenade
				for b = 1, 4 do
					local bAngle = (b - 1) * (math.pi * 0.5) + math.rad(yawDeg)
					local bx = cx + math.cos(bAngle) * 38
					local bz = cz + math.sin(bAngle) * 38
					table.insert(block.benches, {
						x = bx,
						y = 0.5,
						z = bz,
						yawDeg = math.deg(bAngle) + 90,
						district = district,
					})
					table.insert(block.lamps, {
						x = cx + math.cos(bAngle + 0.4) * 32,
						y = 0.5,
						z = cz + math.sin(bAngle + 0.4) * 32,
						yawDeg = 0,
						district = district,
					})
				end

				-- Bird feeder & checkered picnic area
				local feederX = cx + 44
				local feederZ = cz - 44
				table.insert(block.birdFeeders, {
					x = feederX,
					y = 0.5,
					z = feederZ,
					yawDeg = 0,
					district = district,
				})
				foodSpawns[#foodSpawns + 1] = {
					x = feederX,
					y = 10.2,
					z = feederZ,
					district = district,
					kind = "Crumb",
				}

				local picX = cx - 52
				local picZ = cz - 48
				table.insert(block.picnics, {
					x = picX,
					y = 0.65,
					z = picZ,
					yawDeg = yawDeg,
					district = district,
				})
				foodSpawns[#foodSpawns + 1] = {
					x = picX + 4,
					y = 1.6,
					z = picZ + 4,
					district = district,
					kind = "BagOfChips",
				}
				foodSpawns[#foodSpawns + 1] = {
					x = cx + 32,
					y = 4.7,
					z = cz + 8,
					district = district,
					kind = "Sandwich",
				}

				if isPrimary then
					table.insert(spawnPoints.Pigeon, 1, Vec3.new(cx, 6, cz + 46))
				else
					table.insert(spawnPoints.Pigeon, Vec3.new(cx, 6, cz + 46))
				end

				-- Human & Dog patrol loops inside this park
				table.insert(humanLoops, {
					district = district,
					waypoints = {
						Vec3.new(cx - 45, 3, cz - 45),
						Vec3.new(cx + 45, 3, cz - 45),
						Vec3.new(cx + 45, 3, cz + 45),
						Vec3.new(cx - 45, 3, cz + 45),
					},
				})
				table.insert(dogPatrols, {
					Vec3.new(cx - 65, 3, cz),
					Vec3.new(cx, 3, cz - 65),
					Vec3.new(cx + 65, 3, cz),
					Vec3.new(cx, 3, cz + 65),
				})
			elseif kind == "SkyscraperCanyon" then
				-- 3 to 4 towering skyscrapers (155..265 studs tall!) with strong canyon wind & high Hawk perches
				local offsets = {
					{ dx = -74, dz = -74 },
					{ dx = 74, dz = -74 },
					{ dx = -74, dz = 74 },
					{ dx = 74, dz = 74 },
				}
				shuffle(rng, offsets)
				local towerCount = rng:nextInt(3, 4)
				for i = 1, towerCount do
					local off = offsets[i]
					local sx = rng:nextRange(82, 108)
					local sz = rng:nextRange(82, 108)
					local sy = rng:nextRange(155, 265)
					local b = makeBuilding(
						"Skyscraper",
						cx + off.dx,
						cz + off.dz,
						sx,
						sy,
						sz,
						district,
						i <= 2
					)
					table.insert(block.buildings, b)
					if i == 1 then
						table.insert(spawnPoints.Hawk, Vec3.new(b.x, sy + 6, b.z))
						table.insert(spawnPoints.Pigeon, Vec3.new(b.x, sy + 5, b.z))
						totems[#totems + 1] = {
							speciesId = "Hawk",
							x = b.x + sx * 0.22,
							y = sy + 2,
							z = b.z - sz * 0.22,
							yawDeg = yawDeg,
						}
					end
				end
				-- If 3 towers, place a monumental plaza tree in the 4th quadrant!
				if towerCount == 3 then
					local open = offsets[4]
					table.insert(block.trees, {
						x = cx + open.dx,
						y = 0,
						z = cz + open.dz,
						height = rng:nextRange(115, 145),
						district = district,
					})
				end
				-- High-altitude canyon crosswind
				windVolumes[#windVolumes + 1] = {
					id = `CanyonGust_{gx}_{gz}`,
					kind = "RooftopGust",
					center = Vec3.new(cx, 110, cz),
					halfSize = Vec3.new(135, 75, 42),
					windVector = Vec3.new(rng:nextRange(-26, 26), 6, rng:nextRange(-18, 18)),
				}
			elseif kind == "CafeQuarter" then
				-- Two L-framing corner buildings + sunny cobblestone outdoor bistro plaza + NYC hot dog cart!
				local dirSign = if yawDeg == 0 or yawDeg == 90 then 1 else -1
				local b1 = makeBuilding(
					"CafeCorner",
					cx - dirSign * 76,
					cz - 68,
					96,
					rng:nextRange(88, 136),
					108,
					district,
					true
				)
				local b2 = makeBuilding(
					"CafeResidence",
					cx - dirSign * 78,
					cz + 76,
					92,
					rng:nextRange(78, 118),
					96,
					district,
					false
				)
				table.insert(block.buildings, b1)
				table.insert(block.buildings, b2)
				table.insert(spawnPoints.Crow, Vec3.new(b1.x, b1.sizeY + 5, b1.z))
				totems[#totems + 1] = {
					speciesId = "Crow",
					x = b1.x + b1.sizeX * 0.22,
					y = b1.sizeY + 2,
					z = b1.z - b1.sizeZ * 0.22,
					yawDeg = yawDeg,
				}
				totems[#totems + 1] = {
					speciesId = "Pigeon",
					x = b2.x + b2.sizeX * 0.22,
					y = b2.sizeY + 2,
					z = b2.z - b2.sizeZ * 0.22,
					yawDeg = yawDeg,
				}

				local patioX = cx + dirSign * 56
				local patioZ = cz - 18
				local foods: { FoodId } = { "WholePizza", "Sandwich", "FrenchFry", "BagOfChips" }
				for i = 1, 4 do
					local tx = patioX + ((i - 1) % 2 - 0.5) * 32
					local tz = patioZ + (math.floor((i - 1) / 2) - 0.5) * 34
					table.insert(block.bistros, {
						x = tx,
						y = 0.3,
						z = tz,
						yawDeg = 0,
						district = district,
					})
					table.insert(foodSpawns, {
						x = tx,
						y = 7.3,
						z = tz,
						district = district,
						kind = foods[i],
					})
				end
				table.insert(block.planters, {
					x = patioX,
					y = 0.3,
					z = patioZ - 38,
					sx = 54,
					sz = 4.2,
					district = district,
				})

				local cartX = patioX + dirSign * 14
				local cartZ = cz + 78
				table.insert(block.hotDogCarts, {
					x = cartX,
					y = 0,
					z = cartZ,
					yawDeg = yawDeg,
					district = district,
				})
				foodSpawns[#foodSpawns + 1] = {
					x = cartX,
					y = 10.2,
					z = cartZ,
					district = district,
					kind = "HotDog",
				}
				foodSpawns[#foodSpawns + 1] = {
					x = cartX + 4,
					y = 10.2,
					z = cartZ,
					district = district,
					kind = "ShinyKey",
				}

				-- Giant shade tree beside cafe
				table.insert(block.trees, {
					x = patioX + dirSign * 42,
					y = 0,
					z = cz - 92,
					height = 124,
					district = district,
				})

				table.insert(humanLoops, {
					district = district,
					waypoints = {
						Vec3.new(patioX - 28, 3, patioZ - 26),
						Vec3.new(patioX + 28, 3, patioZ - 26),
						Vec3.new(cartX, 3, cartZ + 18),
						Vec3.new(patioX - 24, 3, cartZ),
					},
				})
				if #glassRoutes < 6 then
					table.insert(glassRoutes, {
						startPos = Vec3.new(patioX - 36, 3, cz + 38),
						endPos = Vec3.new(patioX + 38, 3, cz + 38),
						district = district,
					})
				end
			elseif kind == "GlazingShowroom" then
				-- Glass & Glazing Co. flagship pavilion + high-rise office tower behind it + active glazier crew!
				block.showroom = {
					x = cx,
					y = 0,
					z = cz + 56,
					yawDeg = 0,
					district = district,
				}
				local office = makeBuilding(
					"GlazingTower",
					cx,
					cz - 68,
					168,
					rng:nextRange(115, 175),
					86,
					district,
					true
				)
				table.insert(block.buildings, office)

				table.insert(glassRoutes, {
					startPos = Vec3.new(cx - 85, 3, cz + 112),
					endPos = Vec3.new(cx + 85, 3, cz + 112),
					district = district,
				})
			elseif kind == "IndustrialAlley" then
				-- Twin brick warehouse lofts separated by a tight, high-speed Alley Wind Tunnel + Dumpsters!
				local alleyAxis: "X" | "Z" = if rng:chance(0.5) then "X" else "Z"
				local h1 = rng:nextRange(88, 138)
				local h2 = rng:nextRange(84, 132)
				if alleyAxis == "X" then
					table.insert(
						block.buildings,
						makeBuilding("AlleyLoftN", cx, cz - 74, 210, h1, 88, district, true)
					)
					table.insert(
						block.buildings,
						makeBuilding("AlleyLoftS", cx, cz + 74, 210, h2, 88, district, false)
					)
					block.alley = {
						centerX = cx,
						centerZ = cz,
						axis = "X",
						length = 210,
						width = 56,
						wallHeight = math.min(h1, h2),
						district = district,
					}
					windVolumes[#windVolumes + 1] = {
						id = `AlleyTunnel_{gx}_{gz}`,
						kind = "AlleyTunnel",
						center = Vec3.new(cx, 34, cz),
						halfSize = Vec3.new(108, 34, 26),
						windVector = Vec3.new(if rng:chance(0.5) then 25 else -25, 2.5, 0),
					}
					for d = 1, 3 do
						local dx = cx - 72 + (d - 1) * 68
						local dz = cz + (if d % 2 == 1 then -20 else 20)
						table.insert(block.dumpsters, {
							x = dx,
							y = 0.3,
							z = dz,
							yawDeg = if d % 2 == 1 then 0 else 180,
							district = district,
						})
					end
					table.insert(block.pallets, {
						x = cx + 82,
						y = 0.3,
						z = cz - 18,
						yawDeg = 14,
						count = 3,
						district = district,
					})
					table.insert(spawnPoints.Raccoon, Vec3.new(cx - 58, 5, cz))
					totems[#totems + 1] = {
						speciesId = "Raccoon",
						x = cx - 42,
						y = 0.3,
						z = cz + 18,
						yawDeg = 180,
					}
					table.insert(catPatrols, {
						Vec3.new(cx - 85, 2, cz - 12),
						Vec3.new(cx, 2, cz + 12),
						Vec3.new(cx + 85, 2, cz - 10),
					})
					if #glassRoutes < 6 then
						table.insert(glassRoutes, {
							startPos = Vec3.new(cx - 75, 3, cz),
							endPos = Vec3.new(cx + 75, 3, cz),
							district = district,
						})
					end
				else
					table.insert(
						block.buildings,
						makeBuilding("AlleyLoftW", cx - 74, cz, 88, h1, 210, district, true)
					)
					table.insert(
						block.buildings,
						makeBuilding("AlleyLoftE", cx + 74, cz, 88, h2, 210, district, false)
					)
					block.alley = {
						centerX = cx,
						centerZ = cz,
						axis = "Z",
						length = 210,
						width = 56,
						wallHeight = math.min(h1, h2),
						district = district,
					}
					windVolumes[#windVolumes + 1] = {
						id = `AlleyTunnel_{gx}_{gz}`,
						kind = "AlleyTunnel",
						center = Vec3.new(cx, 34, cz),
						halfSize = Vec3.new(26, 34, 108),
						windVector = Vec3.new(0, 2.5, if rng:chance(0.5) then 25 else -25),
					}
					for d = 1, 3 do
						local dz = cz - 72 + (d - 1) * 68
						local dx = cx + (if d % 2 == 1 then -20 else 20)
						table.insert(block.dumpsters, {
							x = dx,
							y = 0.3,
							z = dz,
							yawDeg = if d % 2 == 1 then 90 else -90,
							district = district,
						})
					end
					table.insert(block.pallets, {
						x = cx - 18,
						y = 0.3,
						z = cz + 82,
						yawDeg = -10,
						count = 3,
						district = district,
					})
					table.insert(spawnPoints.Raccoon, Vec3.new(cx, 5, cz - 58))
					totems[#totems + 1] = {
						speciesId = "Raccoon",
						x = cx + 18,
						y = 0.3,
						z = cz - 42,
						yawDeg = -90,
					}
					table.insert(catPatrols, {
						Vec3.new(cx - 12, 2, cz - 85),
						Vec3.new(cx + 12, 2, cz),
						Vec3.new(cx - 10, 2, cz + 85),
					})
				end
			else
				-- BrownstoneRow: 2 to 3 residential/mixed buildings + leafy pocket courtyard with trees & benches
				local bNorth = makeBuilding(
					"Brownstone",
					cx - 56,
					cz - 68,
					124,
					rng:nextRange(78, 128),
					96,
					district,
					rng:chance(0.5)
				)
				local bSouth = makeBuilding(
					"RowApartment",
					cx + 58,
					cz + 66,
					122,
					rng:nextRange(84, 142),
					98,
					district,
					rng:chance(0.5)
				)
				table.insert(block.buildings, bNorth)
				table.insert(block.buildings, bSouth)
				if (gx + gz) % 2 == 0 then
					totems[#totems + 1] = {
						speciesId = "Pigeon",
						x = bNorth.x + bNorth.sizeX * 0.22,
						y = bNorth.sizeY + 2,
						z = bNorth.z - bNorth.sizeZ * 0.22,
						yawDeg = yawDeg,
					}
				end

				if rng:chance(0.55) then
					table.insert(
						block.buildings,
						makeBuilding(
							"CornerFlat",
							cx + 72,
							cz - 72,
							86,
							rng:nextRange(72, 112),
							86,
							district,
							false
						)
					)
				else
					table.insert(block.trees, {
						x = cx + 74,
						y = 0,
						z = cz - 72,
						height = rng:nextRange(108, 138),
						district = district,
					})
				end

				-- Courtyard tree, bench, and crumb/acorn forage
				local courtX = cx - 72
				local courtZ = cz + 68
				table.insert(block.trees, {
					x = courtX,
					y = 0,
					z = courtZ,
					height = rng:nextRange(104, 132),
					district = district,
				})
				table.insert(block.benches, {
					x = courtX + 24,
					y = 0,
					z = courtZ,
					yawDeg = 90,
					district = district,
				})
				foodSpawns[#foodSpawns + 1] = {
					x = courtX + 24,
					y = 4.4,
					z = courtZ,
					district = district,
					kind = if rng:chance(0.5) then "Crumb" else "FrenchFry",
				}
			end

			table.insert(blocks, block)
			blockMap[blockKey(gx, gz)] = block
		end
	end

	-- ========================================================================
	-- MERGED MEGA-PARK MEADOW SEAMS & COLOSSAL ANCIENT BRIDGE TREES
	-- ========================================================================
	local megaParkSeams: { MegaParkSeam } = {}
	local megaParkTrees: { TreePlan } = {}
	local blockedAvenueX: { [number]: boolean } = {}
	local blockedBoulevardZ: { [number]: boolean } = {}

	local function isParkCell(gx: number, gz: number): boolean
		local b = blockMap[blockKey(gx, gz)]
		return b ~= nil and b.kind == "GrandPark"
	end

	for gx = -gridRadius, gridRadius do
		for gz = -gridRadius, gridRadius do
			-- Vertical seam between (gx, gz) and (gx + 1, gz) (eliminates N-S avenue segment!)
			if gx < gridRadius and isParkCell(gx, gz) and isParkCell(gx + 1, gz) then
				local seamX = (gx + 0.5) * cellPitch
				local seamZ = gz * cellPitch
				blockedAvenueX[seamX] = true
				megaParkSeams[#megaParkSeams + 1] = {
					x = seamX,
					z = seamZ,
					sx = roadWidth + 8,
					sz = blockSize + 8,
					kind = "Vertical",
				}
				for _, zOff in { -105, 105 } do
					megaParkTrees[#megaParkTrees + 1] = {
						x = seamX + rng:nextRange(-10, 10),
						y = 0.5,
						z = seamZ + zOff,
						height = rng:nextRange(185, 228),
						district = "CentralPark",
					}
				end
			end

			-- Horizontal seam between (gx, gz) and (gx, gz + 1) (eliminates E-W boulevard segment!)
			if gz < gridRadius and isParkCell(gx, gz) and isParkCell(gx, gz + 1) then
				local seamX = gx * cellPitch
				local seamZ = (gz + 0.5) * cellPitch
				blockedBoulevardZ[seamZ] = true
				megaParkSeams[#megaParkSeams + 1] = {
					x = seamX,
					z = seamZ,
					sx = blockSize + 8,
					sz = roadWidth + 8,
					kind = "Horizontal",
				}
				for _, xOff in { -105, 105 } do
					megaParkTrees[#megaParkTrees + 1] = {
						x = seamX + xOff,
						y = 0.5,
						z = seamZ + rng:nextRange(-10, 10),
						height = rng:nextRange(185, 228),
						district = "CentralPark",
					}
				end
			end

			-- 4-way interior Mega-Park heart junction: plant a 238..248-stud Ancient Mother Oak!
			if
				gx < gridRadius
				and gz < gridRadius
				and isParkCell(gx, gz)
				and isParkCell(gx + 1, gz)
				and isParkCell(gx, gz + 1)
				and isParkCell(gx + 1, gz + 1)
			then
				local crossX = (gx + 0.5) * cellPitch
				local crossZ = (gz + 0.5) * cellPitch
				megaParkSeams[#megaParkSeams + 1] = {
					x = crossX,
					z = crossZ,
					sx = roadWidth + 10,
					sz = roadWidth + 10,
					kind = "Cross",
				}
				local motherH = rng:nextRange(236, 248)
				megaParkTrees[#megaParkTrees + 1] = {
					x = crossX,
					y = 0.5,
					z = crossZ,
					height = motherH,
					district = "CentralPark",
				}
				-- Priority Squirrel spawn high on the Ancient Mother Oak!
				table.insert(spawnPoints.Squirrel, 1, Vec3.new(crossX, motherH * 0.44, crossZ + 14))
			end
		end
	end

	-- ========================================================================
	-- CITY-WIDE OVERHEAD UTILITY POLE & POWER-LINE HIGHWAY NETWORK
	-- ========================================================================
	local utilityPoles: { { x: number, z: number, district: DistrictId } } = {}
	local poleGrid: { [string]: number } = {}
	local curbOffset = roadWidth * 0.5 + 4

	for rIdx, rx in roadCoords do
		for cIdx, rz in roadCoords do
			-- Skip utility poles right inside a 4-way interior Mega-Park forest glade
			local gxLeft = rIdx - (gridRadius + 2)
			local gzTop = cIdx - (gridRadius + 2)
			local insideMegaHeart = isParkCell(gxLeft, gzTop)
				and isParkCell(gxLeft + 1, gzTop)
				and isParkCell(gxLeft, gzTop + 1)
				and isParkCell(gxLeft + 1, gzTop + 1)
			if not insideMegaHeart then
				local px = rx + (if rIdx == #roadCoords then -curbOffset else curbOffset)
				local pz = rz + (if cIdx == #roadCoords then -curbOffset else curbOffset)
				utilityPoles[#utilityPoles + 1] = {
					x = px,
					z = pz,
					district = "MainStreet",
				}
				poleGrid[`{rIdx},{cIdx}`] = #utilityPoles
			end
		end
	end

	local powerSpans: { { aIdx: number, bIdx: number, district: DistrictId } } = {}
	for rIdx = 1, #roadCoords do
		for cIdx = 1, #roadCoords do
			local here = poleGrid[`{rIdx},{cIdx}`]
			if here ~= nil then
				local gxLeft = rIdx - (gridRadius + 2)
				local gzTop = cIdx - (gridRadius + 2)
				if rIdx < #roadCoords then
					local east = poleGrid[`{rIdx + 1},{cIdx}`]
					-- Don't string wires through a merged Mega-Park lawn seam
					local crossesPark = isParkCell(gxLeft + 1, gzTop)
						and isParkCell(gxLeft + 1, gzTop + 1)
					if east ~= nil and not crossesPark then
						powerSpans[#powerSpans + 1] =
							{ aIdx = here, bIdx = east, district = "MainStreet" }
					end
				end
				if cIdx < #roadCoords then
					local south = poleGrid[`{rIdx},{cIdx + 1}`]
					local crossesPark = isParkCell(gxLeft, gzTop + 1)
						and isParkCell(gxLeft + 1, gzTop + 1)
					if south ~= nil and not crossesPark then
						powerSpans[#powerSpans + 1] =
							{ aIdx = here, bIdx = south, district = "MainStreet" }
					end
				end
			end
		end
	end

	-- ========================================================================
	-- CITY-WIDE UNDERGROUND SEWER CORRIDOR GRID & STORM GRATES
	-- ========================================================================
	local sewerCorridors: { SewerCorridor } = {}
	local sewerLength = innerRoadCoords[#innerRoadCoords] - innerRoadCoords[1] + 120
	for _, coord in innerRoadCoords do
		sewerCorridors[#sewerCorridors + 1] = { axis = "X", coord = coord, length = sewerLength }
		sewerCorridors[#sewerCorridors + 1] = { axis = "Z", coord = coord, length = sewerLength }
	end

	for _, rx in innerRoadCoords do
		for _, rz in innerRoadCoords do
			local grateX = rx + 22
			local grateZ = rz - 22
			stormGrates[#stormGrates + 1] = {
				x = grateX,
				y = 0.45,
				z = grateZ,
				district = "AlleyYard",
			}
			if rng:chance(0.45) then
				foodSpawns[#foodSpawns + 1] = {
					x = rx,
					y = -11.8,
					z = rz,
					district = "AlleyYard",
					kind = if rng:chance(0.5) then "FrenchFry" else "Crumb",
				}
			end
		end
	end
	table.insert(spawnPoints.Rat, Vec3.new(innerRoadCoords[2], -11, innerRoadCoords[2]))
	table.insert(spawnPoints.Rat, Vec3.new(innerRoadCoords[3], -11, innerRoadCoords[3]))
	totems[#totems + 1] = {
		speciesId = "Rat",
		x = innerRoadCoords[2] + 9,
		y = -13.0,
		z = innerRoadCoords[2] + 9,
		yawDeg = -135,
	}
	totems[#totems + 1] = {
		speciesId = "Rat",
		x = innerRoadCoords[3] - 9,
		y = -13.0,
		z = innerRoadCoords[3] - 9,
		yawDeg = 45,
	}

	-- ========================================================================
	-- CITY-WIDE AVENUE & BOULEVARD MOVING TRAFFIC + PARKED LUXURY CARS
	-- (Routes traffic strictly on uninterrupted roads outside the Mega-Park!)
	-- ========================================================================
	local movingCars: { CarPlan } = {}
	local parkedCars: { CarPlan } = {}
	local laneLimit = halfExtent - 40
	local carSeq = 0

	local clearBoulevards: { number } = {}
	local clearAvenues: { number } = {}
	for _, zRoad in roadCoords do
		if not blockedBoulevardZ[zRoad] then
			table.insert(clearBoulevards, zRoad)
		end
	end
	for _, xRoad in roadCoords do
		if not blockedAvenueX[xRoad] then
			table.insert(clearAvenues, xRoad)
		end
	end

	for i = 1, 8 do
		local zRoad = clearBoulevards[((i - 1) % #clearBoulevards) + 1]
		local dir = if i % 2 == 1 then 1 else -1
		carSeq += 1
		movingCars[#movingCars + 1] = {
			name = `TrafficCar_{carSeq}`,
			x = rng:nextRange(-laneLimit * 0.8, laneLimit * 0.8),
			y = 0.6,
			z = zRoad + dir * 14,
			axis = "X",
			facingDir = dir,
			speed = dir * rng:nextRange(46, 66),
			minCoord = -laneLimit,
			maxCoord = laneLimit,
			color = CAR_COLORS[rng:nextInt(1, #CAR_COLORS)],
			targetKind = "MovingCar",
		}
	end

	for i = 1, 8 do
		local xRoad = clearAvenues[((i - 1) % #clearAvenues) + 1]
		local dir = if i % 2 == 1 then 1 else -1
		carSeq += 1
		movingCars[#movingCars + 1] = {
			name = `TrafficCar_{carSeq}`,
			x = xRoad - dir * 14,
			y = 0.6,
			z = rng:nextRange(-laneLimit * 0.8, laneLimit * 0.8),
			axis = "Z",
			facingDir = dir,
			speed = dir * rng:nextRange(46, 66),
			minCoord = -laneLimit,
			maxCoord = laneLimit,
			color = CAR_COLORS[rng:nextInt(1, #CAR_COLORS)],
			targetKind = "MovingCar",
		}
	end

	-- 12 Parked Luxury Cars along uninterrupted boulevards
	for i = 1, 4 do
		local zRoad = clearBoulevards[((i - 1) % #clearBoulevards) + 1]
		for g = -1, 1 do
			local px = g * cellPitch + rng:nextRange(-55, 55)
			local pz = zRoad - 28
			parkedCars[#parkedCars + 1] = {
				name = `ParkedLuxuryCar_{(i - 1) * 3 + (g + 2)}`,
				x = px,
				y = 0.6,
				z = pz,
				axis = "X",
				facingDir = if g % 2 == 0 then 1 else -1,
				speed = 0,
				minCoord = 0,
				maxCoord = 0,
				color = CAR_COLORS[((i + g) % #CAR_COLORS) + 1],
				targetKind = "ExpensiveCar",
			}
		end
	end

	-- ========================================================================
	-- PROCEDURALLY ROUTED 10-PIPE "FLAPPY BIRD" AERIAL OBSTACLE COURSE
	-- ========================================================================
	local pipeCourse: { PipeGatePlan } = {}
	local pipeAxis: "X" | "Z" = if rng:chance(0.5) then "X" else "Z"
	local pipeCorridor = innerRoadCoords[rng:nextInt(2, 3)] -- Over one of the central avenues/boulevards!
	local pipePhase = rng:nextRange(0, math.pi * 2)
	local baseAlt = rng:nextRange(62, 78)

	for i = 1, 10 do
		local along = -162 + (i - 1) * 36
		local gapY = baseAlt + math.sin(i * 1.1 + pipePhase) * 18
		if pipeAxis == "X" then
			pipeCourse[#pipeCourse + 1] = {
				index = i,
				x = along,
				z = pipeCorridor,
				gapY = gapY,
				axis = "X",
			}
		else
			pipeCourse[#pipeCourse + 1] = {
				index = i,
				x = pipeCorridor,
				z = along,
				gapY = gapY,
				axis = "Z",
			}
		end
	end

	-- Ensure every species has at least 1 valid spawn point regardless of seed
	if #spawnPoints.Pigeon == 0 then
		table.insert(spawnPoints.Pigeon, Vec3.new(0, 8, 0))
	end
	if #spawnPoints.Crow == 0 then
		table.insert(spawnPoints.Crow, Vec3.new(utilityPoles[1].x, 48, utilityPoles[1].z))
	end
	if #spawnPoints.Hawk == 0 then
		local b = blocks[1].buildings[1]
		if b then
			table.insert(spawnPoints.Hawk, Vec3.new(b.x, b.sizeY + 6, b.z))
		else
			table.insert(spawnPoints.Hawk, Vec3.new(0, 160, 0))
		end
	end
	if #spawnPoints.Squirrel == 0 then
		table.insert(spawnPoints.Squirrel, Vec3.new(0, 32, 0))
	end
	if #spawnPoints.Raccoon == 0 then
		table.insert(spawnPoints.Raccoon, Vec3.new(innerRoadCoords[2] + 60, 5, innerRoadCoords[2]))
	end
	if #catPatrols == 0 then
		table.insert(
			catPatrols,
			{ Vec3.new(-80, 2, -80), Vec3.new(80, 2, -80), Vec3.new(0, 2, 80) }
		)
	end
	if #dogPatrols == 0 then
		table.insert(dogPatrols, { Vec3.new(-60, 3, 60), Vec3.new(60, 3, 60), Vec3.new(0, 3, -60) })
	end
	if #humanLoops == 0 then
		humanLoops[#humanLoops + 1] = {
			district = "MainStreet",
			waypoints = { Vec3.new(-100, 3, -100), Vec3.new(100, 3, -100), Vec3.new(100, 3, 100) },
		}
	end

	-- Guarantee every playable animal has at least 1 species totem in the origin city
	local hasTotem: { [SpeciesId]: boolean } = {}
	for _, t in totems do
		hasTotem[t.speciesId] = true
	end
	for _, spId in SpeciesConfig.ORDER do
		if not hasTotem[spId] then
			local sp = spawnPoints[spId][1]
			totems[#totems + 1] = {
				speciesId = spId,
				x = sp.x + 12,
				y = sp.y,
				z = sp.z,
				yawDeg = 0,
			}
		end
	end

	return {
		seed = seed,
		gridRadius = gridRadius,
		blockSize = blockSize,
		roadWidth = roadWidth,
		cellPitch = cellPitch,
		halfExtent = halfExtent,
		roadCoords = roadCoords,
		innerRoadCoords = innerRoadCoords,
		blocks = blocks,
		blockMap = blockMap,
		megaParkSeams = megaParkSeams,
		megaParkTrees = megaParkTrees,
		windVolumes = windVolumes,
		utilityPoles = utilityPoles,
		powerSpans = powerSpans,
		sewerCorridors = sewerCorridors,
		stormGrates = stormGrates,
		parkedCars = parkedCars,
		movingCars = movingCars,
		pipeCourse = pipeCourse,
		foodSpawns = foodSpawns,
		totems = totems,
		spawnPoints = spawnPoints,
		humanLoops = humanLoops,
		catPatrols = catPatrols,
		dogPatrols = dogPatrols,
		glassRoutes = glassRoutes,
	}
end

function CityLayout.getBlockAt(plan: CityPlan, x: number, z: number): BlockPlan?
	local gx = math.floor((x + plan.cellPitch * 0.5) / plan.cellPitch)
	local gz = math.floor((z + plan.cellPitch * 0.5) / plan.cellPitch)
	local blk = plan.blockMap[blockKey(gx, gz)]
	if not blk then
		return nil
	end
	local halfBlock = plan.blockSize * 0.5
	if math.abs(x - blk.centerX) <= halfBlock and math.abs(z - blk.centerZ) <= halfBlock then
		return blk
	end
	return nil
end

function CityLayout.getGroundY(plan: CityPlan, x: number, z: number): number
	-- Check merged Mega-Park grass seams first (no roads inside Central Mega-Park!)
	for _, seam in plan.megaParkSeams do
		if math.abs(x - seam.x) <= seam.sx * 0.5 and math.abs(z - seam.z) <= seam.sz * 0.5 then
			return 0.5
		end
	end
	-- Check if on an asphalt avenue or boulevard
	local halfRoad = plan.roadWidth * 0.5
	for _, rc in plan.roadCoords do
		if math.abs(x - rc) <= halfRoad or math.abs(z - rc) <= halfRoad then
			return 0.6
		end
	end
	-- Check if inside a GrandPark lawn or CafeQuarter patio
	local blk = CityLayout.getBlockAt(plan, x, z)
	if blk then
		if blk.kind == "GrandPark" then
			return 0.5
		elseif blk.kind == "CafeQuarter" or blk.kind == "IndustrialAlley" then
			return 0.3
		end
	end
	return 0.0
end

-- ============================================================================
-- INFINITE DETERMINISTIC CHUNK STREAMING (gx, gz in -inf .. +inf)
-- ============================================================================
local macroZoningCache: { [string]: { [string]: BlockKind } } = {}

local function hashCoords(seed: number, a: number, b: number, salt: number): number
	local h = bit32.bxor(seed % 0xFFFFFFFF, bit32.band(a * 73856093, 0xFFFFFFFF))
	h = bit32.bxor(h, bit32.band(b * 19349663, 0xFFFFFFFF))
	h = bit32.bxor(h, salt)
	if h == 0 then
		h = 0x9E3779B9
	end
	return h
end

function CityLayout.worldToChunk(x: number, z: number): (number, number)
	local pitch = CityLayout.CELL_PITCH
	local gx = math.floor((x + pitch * 0.5) / pitch)
	local gz = math.floor((z + pitch * 0.5) / pitch)
	return gx, gz
end

local function getMacroTable(seed: number, mx: number, mz: number): { [string]: BlockKind }
	local cacheKey = `{seed}:{mx},{mz}`
	local cached = macroZoningCache[cacheKey]
	if cached then
		return cached
	end

	local mSeed = hashCoords(seed, mx, mz, 0x5A17C3)
	local rng = createRNG(mSeed)

	-- Every 5x5 super-cell across the infinite world gets its own 6-block contiguous Mega-Park!
	local megaWide = rng:chance(0.5)
	local spanW = if megaWide then 3 else 2
	local spanH = if megaWide then 2 else 3
	local startLX = rng:nextInt(-1, 2 - spanW)
	local startLZ = rng:nextInt(-1, 2 - spanH)

	local megaSet: { [string]: boolean } = {}
	for dx = 0, spanW - 1 do
		for dz = 0, spanH - 1 do
			megaSet[blockKey(startLX + dx, startLZ + dz)] = true
		end
	end

	local deck: { BlockKind } = {
		"GrandPark",
		"SkyscraperCanyon",
		"SkyscraperCanyon",
		"SkyscraperCanyon",
		"SkyscraperCanyon",
		"CafeQuarter",
		"CafeQuarter",
		"CafeQuarter",
		"GlazingShowroom",
		"GlazingShowroom",
		"IndustrialAlley",
		"IndustrialAlley",
		"IndustrialAlley",
		"IndustrialAlley",
		"BrownstoneRow",
		"BrownstoneRow",
		"BrownstoneRow",
		"BrownstoneRow",
		"BrownstoneRow",
	}
	shuffle(rng, deck)

	local zoning: { [string]: BlockKind } = {}
	local cursor = 1
	for lx = -2, 2 do
		for lz = -2, 2 do
			local k = blockKey(lx, lz)
			if megaSet[k] then
				zoning[k] = "GrandPark"
			else
				zoning[k] = deck[cursor]
				cursor += 1
			end
		end
	end

	macroZoningCache[cacheKey] = zoning
	return zoning
end

function CityLayout.getInfiniteBlockKind(seed: number, gx: number, gz: number): BlockKind
	local mx = math.floor((gx + 2) / 5)
	local mz = math.floor((gz + 2) / 5)
	local lx = gx - mx * 5
	local lz = gz - mz * 5
	local zoning = getMacroTable(seed, mx, mz)
	return zoning[blockKey(lx, lz)] or "BrownstoneRow"
end

function CityLayout.generateChunk(seed: number, gx: number, gz: number): InfiniteChunkPlan
	local cSeed = hashCoords(seed, gx, gz, 0xC4019B)
	local rng = createRNG(cSeed)

	local blockSize = CityLayout.BLOCK_SIZE
	local cellPitch = CityLayout.CELL_PITCH

	local kind = CityLayout.getInfiniteBlockKind(seed, gx, gz)
	local district = districtForKind(kind)
	local cx = gx * cellPitch
	local cz = gz * cellPitch
	local yawDeg = rng:nextInt(0, 3) * 90

	local block: BlockPlan = {
		gx = gx,
		gz = gz,
		centerX = cx,
		centerZ = cz,
		kind = kind,
		district = district,
		yawDeg = yawDeg,
		isPrimaryPark = (gx == 0 and gz == 0 and kind == "GrandPark"),
		buildings = {},
		trees = {},
		benches = {},
		lamps = {},
		fountains = {},
		birdFeeders = {},
		picnics = {},
		bistros = {},
		planters = {},
		hotDogCarts = {},
		dumpsters = {},
		pallets = {},
		showroom = nil,
		alley = nil,
	}

	local foodSpawns: { { x: number, y: number, z: number, district: DistrictId, kind: FoodId } } =
		{}
	local windVolumes: { WindVolume } = {}
	local seamTrees: { TreePlan } = {}
	local humanLoop: { waypoints: { Vec3 }, district: DistrictId }? = nil
	local catPatrol: { Vec3 }? = nil
	local dogPatrol: { Vec3 }? = nil
	local glassRoute: { startPos: Vec3, endPos: Vec3, district: DistrictId }? = nil
	local bSeq = 0

	local function makeChunkBuilding(
		prefix: string,
		bx: number,
		bz: number,
		sx: number,
		sy: number,
		sz: number,
		forceThermal: boolean?
	): BuildingPlan
		bSeq += 1
		return {
			name = `{prefix}_{gx}_{gz}_{bSeq}`,
			x = bx,
			z = bz,
			sizeX = sx,
			sizeY = sy,
			sizeZ = sz,
			color = BRICK_PALETTES[rng:nextInt(1, #BRICK_PALETTES)],
			trimColor = TRIM_PALETTES[rng:nextInt(1, #TRIM_PALETTES)],
			district = district,
			frontDir = FRONT_DIRS[rng:nextInt(1, #FRONT_DIRS)],
			hasWaterTower = sy >= 90 and rng:chance(0.55),
			hasFireEscape = rng:chance(0.65),
			hasThermal = if forceThermal ~= nil then forceThermal else rng:chance(0.55),
		}
	end

	if kind == "GrandPark" then
		block.fountains[#block.fountains + 1] = {
			x = cx,
			y = 0.5,
			z = cz,
			yawDeg = yawDeg,
			district = district,
		}
		local outerCount = rng:nextInt(7, 8)
		for t = 1, outerCount do
			local angle = (t - 1) * (math.pi * 2 / outerCount) + rng:nextRange(-0.18, 0.18)
			local radius = rng:nextRange(108, 162)
			local tx = cx + math.cos(angle) * radius
			local tz = cz + math.sin(angle) * radius
			local th = rng:nextRange(148, 224)
			block.trees[#block.trees + 1] =
				{ x = tx, y = 0.5, z = tz, height = th, district = district }
			if t % 2 == 1 then
				foodSpawns[#foodSpawns + 1] = {
					x = tx + 10,
					y = 1.4,
					z = tz + 10,
					district = district,
					kind = "Acorn",
				}
			end
		end
		for t = 1, 3 do
			local angle = (t - 1) * (math.pi * 2 / 3) + math.rad(yawDeg) + 0.4
			local radius = rng:nextRange(58, 78)
			block.trees[#block.trees + 1] = {
				x = cx + math.cos(angle) * radius,
				y = 0.5,
				z = cz + math.sin(angle) * radius,
				height = rng:nextRange(172, 232),
				district = district,
			}
		end
		for b = 1, 4 do
			local bAngle = (b - 1) * (math.pi * 0.5) + math.rad(yawDeg)
			block.benches[#block.benches + 1] = {
				x = cx + math.cos(bAngle) * 38,
				y = 0.5,
				z = cz + math.sin(bAngle) * 38,
				yawDeg = math.deg(bAngle) + 90,
				district = district,
			}
			block.lamps[#block.lamps + 1] = {
				x = cx + math.cos(bAngle + 0.4) * 32,
				y = 0.5,
				z = cz + math.sin(bAngle + 0.4) * 32,
				yawDeg = 0,
				district = district,
			}
		end
		block.birdFeeders[#block.birdFeeders + 1] = {
			x = cx + 44,
			y = 0.5,
			z = cz - 44,
			yawDeg = 0,
			district = district,
		}
		block.picnics[#block.picnics + 1] = {
			x = cx - 52,
			y = 0.65,
			z = cz - 48,
			yawDeg = yawDeg,
			district = district,
		}
		foodSpawns[#foodSpawns + 1] =
			{ x = cx - 48, y = 1.6, z = cz - 44, district = district, kind = "BagOfChips" }
		foodSpawns[#foodSpawns + 1] =
			{ x = cx + 32, y = 4.7, z = cz + 8, district = district, kind = "Sandwich" }

		humanLoop = {
			district = district,
			waypoints = {
				Vec3.new(cx - 48, 3, cz - 48),
				Vec3.new(cx + 48, 3, cz - 48),
				Vec3.new(cx + 48, 3, cz + 48),
				Vec3.new(cx - 48, 3, cz + 48),
			},
		}
		if rng:chance(0.55) then
			dogPatrol = {
				Vec3.new(cx - 75, 3, cz),
				Vec3.new(cx, 3, cz - 75),
				Vec3.new(cx + 75, 3, cz),
				Vec3.new(cx, 3, cz + 75),
			}
		end
	elseif kind == "SkyscraperCanyon" then
		local offsets = {
			{ dx = -84, dz = -84 },
			{ dx = 84, dz = -84 },
			{ dx = -84, dz = 84 },
			{ dx = 84, dz = 84 },
		}
		shuffle(rng, offsets)
		local towerCount = rng:nextInt(3, 4)
		for i = 1, towerCount do
			local off = offsets[i]
			block.buildings[#block.buildings + 1] = makeChunkBuilding(
				"Skyscraper",
				cx + off.dx,
				cz + off.dz,
				rng:nextRange(88, 120),
				rng:nextRange(160, 275),
				rng:nextRange(88, 120),
				i <= 2
			)
		end
		if towerCount == 3 then
			local open = offsets[4]
			block.trees[#block.trees + 1] = {
				x = cx + open.dx,
				y = 0,
				z = cz + open.dz,
				height = rng:nextRange(115, 145),
				district = district,
			}
		end
		windVolumes[#windVolumes + 1] = {
			id = `CanyonGust_{gx}_{gz}`,
			kind = "RooftopGust",
			center = Vec3.new(cx, 115, cz),
			halfSize = Vec3.new(150, 80, 48),
			windVector = Vec3.new(rng:nextRange(-26, 26), 6, rng:nextRange(-18, 18)),
		}
	elseif kind == "CafeQuarter" then
		local dirSign = if yawDeg == 0 or yawDeg == 90 then 1 else -1
		block.buildings[#block.buildings + 1] = makeChunkBuilding(
			"CafeCorner",
			cx - dirSign * 86,
			cz - 76,
			108,
			rng:nextRange(88, 138),
			118,
			true
		)
		block.buildings[#block.buildings + 1] = makeChunkBuilding(
			"CafeResidence",
			cx - dirSign * 88,
			cz + 84,
			104,
			rng:nextRange(78, 122),
			106,
			false
		)

		local patioX = cx + dirSign * 64
		local patioZ = cz - 18
		local foods: { FoodId } = { "WholePizza", "Sandwich", "FrenchFry", "BagOfChips" }
		for i = 1, 4 do
			local tx = patioX + ((i - 1) % 2 - 0.5) * 34
			local tz = patioZ + (math.floor((i - 1) / 2) - 0.5) * 36
			block.bistros[#block.bistros + 1] =
				{ x = tx, y = 0.3, z = tz, yawDeg = 0, district = district }
			foodSpawns[#foodSpawns + 1] =
				{ x = tx, y = 7.3, z = tz, district = district, kind = foods[i] }
		end
		block.planters[#block.planters + 1] = {
			x = patioX,
			y = 0.3,
			z = patioZ - 40,
			sx = 56,
			sz = 4.2,
			district = district,
		}
		local cartX = patioX + dirSign * 16
		local cartZ = cz + 86
		block.hotDogCarts[#block.hotDogCarts + 1] =
			{ x = cartX, y = 0, z = cartZ, yawDeg = yawDeg, district = district }
		foodSpawns[#foodSpawns + 1] =
			{ x = cartX, y = 10.2, z = cartZ, district = district, kind = "HotDog" }
		foodSpawns[#foodSpawns + 1] =
			{ x = cartX + 4, y = 10.2, z = cartZ, district = district, kind = "ShinyKey" }
		block.trees[#block.trees + 1] = {
			x = patioX + dirSign * 48,
			y = 0,
			z = cz - 102,
			height = 126,
			district = district,
		}
		humanLoop = {
			district = district,
			waypoints = {
				Vec3.new(patioX - 30, 3, patioZ - 26),
				Vec3.new(patioX + 30, 3, patioZ - 26),
				Vec3.new(cartX, 3, cartZ + 18),
				Vec3.new(patioX - 24, 3, cartZ),
			},
		}
		if rng:chance(0.45) then
			dogPatrol = {
				Vec3.new(patioX - 42, 3, cz + 42),
				Vec3.new(patioX + 42, 3, cz + 42),
				Vec3.new(patioX, 3, patioZ - 32),
			}
		end
	elseif kind == "GlazingShowroom" then
		block.showroom = { x = cx, y = 0, z = cz + 64, yawDeg = 0, district = district }
		block.buildings[#block.buildings + 1] =
			makeChunkBuilding("GlazingTower", cx, cz - 78, 196, rng:nextRange(120, 185), 98, true)
		glassRoute = {
			startPos = Vec3.new(cx - 95, 3, cz + 124),
			endPos = Vec3.new(cx + 95, 3, cz + 124),
			district = district,
		}
	elseif kind == "IndustrialAlley" then
		local alleyAxis: "X" | "Z" = if rng:chance(0.5) then "X" else "Z"
		local h1 = rng:nextRange(92, 144)
		local h2 = rng:nextRange(88, 136)
		if alleyAxis == "X" then
			block.buildings[#block.buildings + 1] =
				makeChunkBuilding("AlleyLoftN", cx, cz - 82, 240, h1, 98, true)
			block.buildings[#block.buildings + 1] =
				makeChunkBuilding("AlleyLoftS", cx, cz + 82, 240, h2, 98, false)
			block.alley = {
				centerX = cx,
				centerZ = cz,
				axis = "X",
				length = 240,
				width = 60,
				wallHeight = math.min(h1, h2),
				district = district,
			}
			windVolumes[#windVolumes + 1] = {
				id = `AlleyTunnel_{gx}_{gz}`,
				kind = "AlleyTunnel",
				center = Vec3.new(cx, 36, cz),
				halfSize = Vec3.new(122, 36, 28),
				windVector = Vec3.new(if rng:chance(0.5) then 26 else -26, 2.5, 0),
			}
			for d = 1, 3 do
				block.dumpsters[#block.dumpsters + 1] = {
					x = cx - 80 + (d - 1) * 76,
					y = 0.3,
					z = cz + (if d % 2 == 1 then -22 else 22),
					yawDeg = if d % 2 == 1 then 0 else 180,
					district = district,
				}
			end
			block.pallets[#block.pallets + 1] = {
				x = cx + 92,
				y = 0.3,
				z = cz - 20,
				yawDeg = 14,
				count = 3,
				district = district,
			}
			catPatrol = {
				Vec3.new(cx - 95, 2, cz - 14),
				Vec3.new(cx, 2, cz + 14),
				Vec3.new(cx + 95, 2, cz - 10),
			}
			if rng:chance(0.5) then
				glassRoute = {
					startPos = Vec3.new(cx - 85, 3, cz),
					endPos = Vec3.new(cx + 85, 3, cz),
					district = district,
				}
			end
		else
			block.buildings[#block.buildings + 1] =
				makeChunkBuilding("AlleyLoftW", cx - 82, cz, 98, h1, 240, true)
			block.buildings[#block.buildings + 1] =
				makeChunkBuilding("AlleyLoftE", cx + 82, cz, 98, h2, 240, false)
			block.alley = {
				centerX = cx,
				centerZ = cz,
				axis = "Z",
				length = 240,
				width = 60,
				wallHeight = math.min(h1, h2),
				district = district,
			}
			windVolumes[#windVolumes + 1] = {
				id = `AlleyTunnel_{gx}_{gz}`,
				kind = "AlleyTunnel",
				center = Vec3.new(cx, 36, cz),
				halfSize = Vec3.new(28, 36, 122),
				windVector = Vec3.new(0, 2.5, if rng:chance(0.5) then 26 else -26),
			}
			for d = 1, 3 do
				block.dumpsters[#block.dumpsters + 1] = {
					x = cx + (if d % 2 == 1 then -22 else 22),
					y = 0.3,
					z = cz - 80 + (d - 1) * 76,
					yawDeg = if d % 2 == 1 then 90 else -90,
					district = district,
				}
			end
			block.pallets[#block.pallets + 1] = {
				x = cx - 20,
				y = 0.3,
				z = cz + 92,
				yawDeg = -10,
				count = 3,
				district = district,
			}
			catPatrol = {
				Vec3.new(cx - 14, 2, cz - 95),
				Vec3.new(cx + 14, 2, cz),
				Vec3.new(cx - 10, 2, cz + 95),
			}
		end
	else
		-- BrownstoneRow
		block.buildings[#block.buildings + 1] = makeChunkBuilding(
			"Brownstone",
			cx - 64,
			cz - 78,
			144,
			rng:nextRange(82, 134),
			108,
			rng:chance(0.5)
		)
		block.buildings[#block.buildings + 1] = makeChunkBuilding(
			"RowApartment",
			cx + 66,
			cz + 76,
			140,
			rng:nextRange(86, 146),
			110,
			rng:chance(0.5)
		)
		if rng:chance(0.55) then
			block.buildings[#block.buildings + 1] = makeChunkBuilding(
				"CornerFlat",
				cx + 82,
				cz - 82,
				98,
				rng:nextRange(76, 118),
				98,
				false
			)
		else
			block.trees[#block.trees + 1] = {
				x = cx + 84,
				y = 0,
				z = cz - 82,
				height = rng:nextRange(112, 142),
				district = district,
			}
		end
		local courtX = cx - 84
		local courtZ = cz + 78
		block.trees[#block.trees + 1] = {
			x = courtX,
			y = 0,
			z = courtZ,
			height = rng:nextRange(108, 136),
			district = district,
		}
		block.benches[#block.benches + 1] =
			{ x = courtX + 26, y = 0, z = courtZ, yawDeg = 90, district = district }
		foodSpawns[#foodSpawns + 1] = {
			x = courtX + 26,
			y = 4.4,
			z = courtZ,
			district = district,
			kind = if rng:chance(0.5) then "Crumb" else "FrenchFry",
		}
		if rng:chance(0.45) then
			catPatrol = {
				Vec3.new(courtX - 24, 2, courtZ - 24),
				Vec3.new(courtX + 36, 2, courtZ + 18),
				Vec3.new(courtX + 10, 2, courtZ + 48),
			}
		end
	end

	-- Edge & SE Intersection neighbor stitching (O(1) deterministic neighbor lookup!)
	local thisPark = (kind == "GrandPark")
	local eastPark = (CityLayout.getInfiniteBlockKind(seed, gx + 1, gz) == "GrandPark")
	local southPark = (CityLayout.getInfiniteBlockKind(seed, gx, gz + 1) == "GrandPark")
	local seDiagPark = (CityLayout.getInfiniteBlockKind(seed, gx + 1, gz + 1) == "GrandPark")

	local eastIsParkSeam = thisPark and eastPark
	local southIsParkSeam = thisPark and southPark
	local seIsFourWayPark = thisPark and eastPark and southPark and seDiagPark

	-- Power lines connect from SE pole East (unless (gx+1,gz) & (gx+1,gz+1) merge into park) and South
	local eastNeighborFourWay = eastPark
		and (CityLayout.getInfiniteBlockKind(seed, gx + 2, gz) == "GrandPark")
		and seDiagPark
		and (CityLayout.getInfiniteBlockKind(seed, gx + 2, gz + 1) == "GrandPark")
	local southNeighborFourWay = southPark
		and seDiagPark
		and (CityLayout.getInfiniteBlockKind(seed, gx, gz + 2) == "GrandPark")
		and (CityLayout.getInfiniteBlockKind(seed, gx + 1, gz + 2) == "GrandPark")

	local powerEast = not seIsFourWayPark
		and not eastNeighborFourWay
		and not (eastPark and seDiagPark)
	local powerSouth = not seIsFourWayPark
		and not southNeighborFourWay
		and not (southPark and seDiagPark)

	local eastRoadX = cx + cellPitch * 0.5
	local southRoadZ = cz + cellPitch * 0.5

	if eastIsParkSeam then
		for _, zOff in { -110, 110 } do
			seamTrees[#seamTrees + 1] = {
				x = eastRoadX + rng:nextRange(-10, 10),
				y = 0.5,
				z = cz + zOff,
				height = rng:nextRange(188, 232),
				district = "CentralPark",
			}
		end
	end
	if southIsParkSeam then
		for _, xOff in { -110, 110 } do
			seamTrees[#seamTrees + 1] = {
				x = cx + xOff,
				y = 0.5,
				z = southRoadZ + rng:nextRange(-10, 10),
				height = rng:nextRange(188, 232),
				district = "CentralPark",
			}
		end
	end
	if seIsFourWayPark then
		seamTrees[#seamTrees + 1] = {
			x = eastRoadX,
			y = 0.5,
			z = southRoadZ,
			height = rng:nextRange(238, 248),
			district = "CentralPark",
		}
	end

	local stormGrate: { x: number, y: number, z: number, district: DistrictId }? = nil
	if not seIsFourWayPark then
		stormGrate = {
			x = eastRoadX + 22,
			y = 0.45,
			z = southRoadZ - 22,
			district = "AlleyYard",
		}
		if rng:chance(0.45) then
			foodSpawns[#foodSpawns + 1] = {
				x = eastRoadX,
				y = -11.8,
				z = southRoadZ,
				district = "AlleyYard",
				kind = if rng:chance(0.5) then "FrenchFry" else "Crumb",
			}
		end
	end

	local parkedCar: CarPlan? = nil
	local movingCar: CarPlan? = nil
	if not southIsParkSeam then
		if rng:chance(0.55) then
			parkedCar = {
				name = `ParkedCar_{gx}_{gz}`,
				x = cx + rng:nextRange(-70, 70),
				y = 0.6,
				z = southRoadZ - 28,
				axis = "X",
				facingDir = if (gx + gz) % 2 == 0 then 1 else -1,
				speed = 0,
				minCoord = 0,
				maxCoord = 0,
				color = CAR_COLORS[rng:nextInt(1, #CAR_COLORS)],
				targetKind = "ExpensiveCar",
			}
		end
		local dir = if gz % 2 == 0 then 1 else -1
		movingCar = {
			name = `MovingCar_{gx}_{gz}`,
			x = cx,
			y = 0.6,
			z = southRoadZ + dir * 14,
			axis = "X",
			facingDir = dir,
			speed = dir * rng:nextRange(48, 66),
			minCoord = cx - blockSize * 0.48,
			maxCoord = cx + blockSize * 0.48,
			color = CAR_COLORS[rng:nextInt(1, #CAR_COLORS)],
			targetKind = "MovingCar",
		}
	elseif not eastIsParkSeam then
		local dir = if gx % 2 == 0 then 1 else -1
		movingCar = {
			name = `MovingCar_{gx}_{gz}`,
			x = eastRoadX - dir * 14,
			y = 0.6,
			z = cz,
			axis = "Z",
			facingDir = dir,
			speed = dir * rng:nextRange(48, 66),
			minCoord = cz - blockSize * 0.48,
			maxCoord = cz + blockSize * 0.48,
			color = CAR_COLORS[rng:nextInt(1, #CAR_COLORS)],
			targetKind = "MovingCar",
		}
	end

	-- Every 5x5 super-cell hosts an aerial 10-Pipe Flappy Bird Course along its central non-park boulevard!
	local mx = math.floor((gx + 2) / 5)
	local mz = math.floor((gz + 2) / 5)
	local lx = gx - mx * 5
	local lz = gz - mz * 5
	local pipeCourse: { PipeGatePlan }? = nil
	if lx == 0 and lz == -2 and not southIsParkSeam then
		local gates: { PipeGatePlan } = {}
		local phase = rng:nextRange(0, math.pi * 2)
		for i = 1, 10 do
			gates[#gates + 1] = {
				index = i,
				x = cx - 162 + (i - 1) * 36,
				z = southRoadZ,
				gapY = 72 + math.sin(i * 1.1 + phase) * 18,
				axis = "X",
			}
		end
		pipeCourse = gates
	end

	-- Streamed Species Totem placement across unending districts
	local totem: TotemPlacement? = nil
	if kind == "GrandPark" and #block.trees > 0 and (gx + gz) % 2 == 0 then
		local tr = block.trees[1]
		totem = {
			speciesId = "Squirrel",
			x = tr.x,
			y = 26.0,
			z = tr.z + tr.height * 0.045,
			yawDeg = 0,
		}
	elseif kind == "SkyscraperCanyon" and #block.buildings > 0 then
		local b = block.buildings[1]
		totem = {
			speciesId = "Hawk",
			x = b.x + b.sizeX * 0.22,
			y = b.sizeY + 2,
			z = b.z - b.sizeZ * 0.22,
			yawDeg = yawDeg,
		}
	elseif kind == "CafeQuarter" and #block.buildings >= 2 then
		if (gx + gz) % 2 == 0 then
			local b = block.buildings[1]
			totem = {
				speciesId = "Crow",
				x = b.x + b.sizeX * 0.22,
				y = b.sizeY + 2,
				z = b.z - b.sizeZ * 0.22,
				yawDeg = yawDeg,
			}
		else
			local b = block.buildings[2]
			totem = {
				speciesId = "Pigeon",
				x = b.x + b.sizeX * 0.22,
				y = b.sizeY + 2,
				z = b.z - b.sizeZ * 0.22,
				yawDeg = yawDeg,
			}
		end
	elseif kind == "IndustrialAlley" and block.alley then
		if block.alley.axis == "X" then
			totem = {
				speciesId = "Raccoon",
				x = cx - 42,
				y = 0.3,
				z = cz + 18,
				yawDeg = 180,
			}
		else
			totem = {
				speciesId = "Raccoon",
				x = cx + 18,
				y = 0.3,
				z = cz - 42,
				yawDeg = -90,
			}
		end
	elseif kind == "BrownstoneRow" and #block.buildings > 0 then
		if (gx + gz) % 2 == 0 then
			local b = block.buildings[1]
			totem = {
				speciesId = "Pigeon",
				x = b.x + b.sizeX * 0.22,
				y = b.sizeY + 2,
				z = b.z - b.sizeZ * 0.22,
				yawDeg = yawDeg,
			}
		elseif not seIsFourWayPark then
			totem = {
				speciesId = "Rat",
				x = eastRoadX + 9,
				y = -13.0,
				z = southRoadZ + 9,
				yawDeg = -135,
			}
		end
	end

	return {
		seed = seed,
		gx = gx,
		gz = gz,
		block = block,
		eastIsParkSeam = eastIsParkSeam,
		southIsParkSeam = southIsParkSeam,
		seIsFourWayPark = seIsFourWayPark,
		powerEast = powerEast,
		powerSouth = powerSouth,
		seamTrees = seamTrees,
		foodSpawns = foodSpawns,
		windVolumes = windVolumes,
		stormGrate = stormGrate,
		parkedCar = parkedCar,
		movingCar = movingCar,
		humanLoop = humanLoop,
		catPatrol = catPatrol,
		dogPatrol = dogPatrol,
		glassRoute = glassRoute,
		pipeCourse = pipeCourse,
		totem = totem,
	}
end

function CityLayout.getInfiniteGroundY(seed: number, x: number, z: number): number
	local pitch = CityLayout.CELL_PITCH
	local halfBlock = CityLayout.BLOCK_SIZE * 0.5
	local gx, gz = CityLayout.worldToChunk(x, z)
	local cx = gx * pitch
	local cz = gz * pitch
	local dx = x - cx
	local dz = z - cz

	local inBlockX = math.abs(dx) <= halfBlock
	local inBlockZ = math.abs(dz) <= halfBlock
	local hereKind = CityLayout.getInfiniteBlockKind(seed, gx, gz)

	if inBlockX and inBlockZ then
		if hereKind == "GrandPark" then
			return 0.5
		elseif hereKind == "CafeQuarter" or hereKind == "IndustrialAlley" then
			return 0.3
		end
		return 0.0
	end

	-- In road/seam band between blocks: check if merged Mega-Park grass seam!
	local nx = if dx > halfBlock then gx + 1 elseif dx < -halfBlock then gx - 1 else gx
	local nz = if dz > halfBlock then gz + 1 elseif dz < -halfBlock then gz - 1 else gz
	if
		hereKind == "GrandPark"
		and CityLayout.getInfiniteBlockKind(seed, nx, gz) == "GrandPark"
		and CityLayout.getInfiniteBlockKind(seed, gx, nz) == "GrandPark"
		and CityLayout.getInfiniteBlockKind(seed, nx, nz) == "GrandPark"
	then
		return 0.5
	end
	return 0.6
end

return CityLayout
