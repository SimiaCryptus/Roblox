--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CityLayout = require(ReplicatedStorage.Shared.Simulation.CityLayout)
local WindField = require(ReplicatedStorage.Shared.Simulation.WindField)
local WorldConfig = require(ReplicatedStorage.Shared.Config.WorldConfig)
local CityModels = require(script.Parent.Models.CityModels)

export type WindVolume = WindField.WindVolume
export type DistrictId = WorldConfig.DistrictId

export type MovingTrafficCar = {
	model: Model,
	axis: "X" | "Z",
	speed: number,
	minCoord: number,
	maxCoord: number,
}

export type CityData = {
	seed: number,
	plan: CityLayout.CityPlan,
	root: Folder,
	windVolumes: { WindVolume },
	spawnPoints: { [string]: { Vector3 } },
	foodSpawns: { { position: Vector3, district: DistrictId, kind: string } },
	containers: { BasePart },
	deterrentGroups: { [DistrictId]: { BasePart } },
	movingCars: { Model },
	movingTraffic: { MovingTrafficCar },
	pipeGates: { BasePart },
	humanWaypoints: { Vector3 },
	humanLoops: { { waypoints: { Vector3 }, district: DistrictId } },
	catPatrolPoints: { Vector3 },
	catPatrolGroups: { { Vector3 } },
	dogPatrolPoints: { Vector3 },
	dogPatrolGroups: { { Vector3 } },
	glassDeliveryRoutes: { { startPos: Vector3, endPos: Vector3, district: DistrictId } },
}

local CityBuilder = {}

local function toV3(v: CityLayout.Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

function CityBuilder.build(seedOverride: number?): CityData
	CityModels.setupGoldenHourLighting()

	local existing = Workspace:FindFirstChild("City")
	if existing then
		existing:Destroy()
	end

	-- Generate a unique random seed each server session unless explicitly specified
	local seed = if seedOverride ~= nil
		then seedOverride
		else (math.floor(os.clock() * 100000) + (os.time() % 1000000)) % 900000 + 100000
	local plan = CityLayout.generate(seed)
	print(
		`[CityBuilder] Generating procedural 10x metropolis (Seed #{plan.seed}, {#plan.blocks} blocks, {plan.halfExtent * 2}x{plan.halfExtent * 2} studs)...`
	)

	local root = Instance.new("Folder")
	root.Name = "City"
	root:SetAttribute("CitySeed", plan.seed)
	root:SetAttribute("HalfExtent", plan.halfExtent)
	root.Parent = Workspace

	local windVolumes: { WindVolume } = {}
	for _, wv in plan.windVolumes do
		table.insert(windVolumes, wv)
	end

	local foodSpawns: { { position: Vector3, district: DistrictId, kind: string } } = {}
	for _, fs in plan.foodSpawns do
		table.insert(foodSpawns, {
			position = Vector3.new(fs.x, fs.y, fs.z),
			district = fs.district,
			kind = fs.kind,
		})
	end

	local containers: { BasePart } = {}
	local deterrentGroups: { [DistrictId]: { BasePart } } = {
		CentralPark = {},
		CafePlaza = {},
		AlleyYard = {},
		GlassDistrict = {},
		MainStreet = {},
	}
	local movingCars: { Model } = {}
	local movingTraffic: { MovingTrafficCar } = {}

	-- ========================================================================
	-- 1. METROPOLITAN ROAD, AVENUE, BOULEVARD & SIDEWALK GRID
	-- ========================================================================
	CityModels.buildRoadNetwork(root, plan)

	-- ========================================================================
	-- 2. BUILD ALL 25 PROCEDURALLY ZONED CITY BLOCKS
	-- ========================================================================
	local blocksFolder = Instance.new("Folder")
	blocksFolder.Name = "CityBlocks"
	blocksFolder.Parent = root

	local pathStone = Color3.fromRGB(186, 180, 168)
	local bistroSeq = 0
	local dumpsterSeq = 0

	for _, blk in plan.blocks do
		local blkFolder = Instance.new("Folder")
		blkFolder.Name = `Block_{blk.gx}_{blk.gz}_{blk.kind}`
		blkFolder.Parent = blocksFolder

		local innerSpan = plan.blockSize - 8

		-- Flush full-block grass lawn for Mega-Park merging!
		if blk.kind == "GrandPark" then
			CityModels.makePart({
				name = "ParkLawn",
				size = Vector3.new(plan.blockSize, 0.5, plan.blockSize),
				cframe = CFrame.new(blk.centerX, 0.25, blk.centerZ),
				color = Color3.fromRGB(78, 144, 70),
				material = Enum.Material.Grass,
				parent = blkFolder,
				attributes = { SurfaceKind = "Ground", District = blk.district },
			})
			CityModels.makeVerticalCylinder(
				"FountainPlazaPaving",
				CFrame.new(blk.centerX, 0.53, blk.centerZ),
				0.12,
				54,
				pathStone,
				Enum.Material.Cobblestone,
				blkFolder,
				{ attributes = { SurfaceKind = "Ground", District = blk.district } }
			)
			CityModels.makePart({
				name = "ParkPathNS",
				size = Vector3.new(14, 0.12, innerSpan - 6),
				cframe = CFrame.new(blk.centerX, 0.53, blk.centerZ),
				color = pathStone,
				material = Enum.Material.Cobblestone,
				parent = blkFolder,
				attributes = { SurfaceKind = "Ground", District = blk.district },
			})
			CityModels.makePart({
				name = "ParkPathEW",
				size = Vector3.new(innerSpan - 6, 0.12, 14),
				cframe = CFrame.new(blk.centerX, 0.53, blk.centerZ),
				color = pathStone,
				material = Enum.Material.Cobblestone,
				parent = blkFolder,
				attributes = { SurfaceKind = "Ground", District = blk.district },
			})
		elseif blk.kind == "CafeQuarter" and #blk.bistros > 0 then
			local b1 = blk.bistros[1]
			local bLast = blk.bistros[#blk.bistros]
			local patioCenter = Vector3.new((b1.x + bLast.x) * 0.5, 0.15, (b1.z + bLast.z) * 0.5)
			CityModels.makePart({
				name = "CafePatioPaving",
				size = Vector3.new(88, 0.3, 84),
				cframe = CFrame.new(patioCenter),
				color = Color3.fromRGB(194, 182, 166),
				material = Enum.Material.Cobblestone,
				parent = blkFolder,
				attributes = { SurfaceKind = "Ground", District = blk.district },
			})
		end

		-- Procedural Buildings & Skyscrapers
		for _, b in blk.buildings do
			CityModels.buildBuilding({
				parent = blkFolder,
				name = b.name,
				pos = Vector3.new(b.x, 0, b.z),
				size = Vector3.new(b.sizeX, b.sizeY, b.sizeZ),
				color = Color3.fromRGB(b.color.r, b.color.g, b.color.b),
				trimColor = Color3.fromRGB(b.trimColor.r, b.trimColor.g, b.trimColor.b),
				district = b.district,
				frontDir = b.frontDir,
				hasWaterTower = b.hasWaterTower,
				hasFireEscape = b.hasFireEscape,
				hasThermal = b.hasThermal,
				windVolumes = windVolumes,
				deterrentList = deterrentGroups[b.district],
			})
		end

		-- Fountains
		for _, f in blk.fountains do
			CityModels.buildFountain(blkFolder, Vector3.new(f.x, f.y, f.z), f.district)
		end

		-- Multi-Branch Climbable Sanctuary Trees
		for _, tr in blk.trees do
			CityModels.buildTree(blkFolder, Vector3.new(tr.x, tr.y, tr.z), tr.height, tr.district)
		end

		-- Park & Courtyard Benches (3.2-stud Rat gap preserved!)
		for _, bn in blk.benches do
			CityModels.buildBench(blkFolder, Vector3.new(bn.x, bn.y, bn.z), bn.yawDeg, bn.district)
		end

		-- Victorian Cast-Iron Lamps
		for _, lm in blk.lamps do
			CityModels.buildVictorianLamp(blkFolder, Vector3.new(lm.x, lm.y, lm.z), lm.district)
		end

		-- Park Bird Feeders
		for _, bf in blk.birdFeeders do
			CityModels.buildBirdFeeder(blkFolder, Vector3.new(bf.x, bf.y, bf.z), bf.district)
		end

		-- Checkered Picnic Blankets & Interactive Picnic Baskets
		for _, pc in blk.picnics do
			local basket =
				CityModels.buildPicnicArea(blkFolder, Vector3.new(pc.x, pc.y, pc.z), pc.district)
			table.insert(containers, basket)
		end

		-- Outdoor Cafe Bistro Sets & Planters
		for _, bs in blk.bistros do
			bistroSeq += 1
			CityModels.buildBistroSet(
				blkFolder,
				Vector3.new(bs.x, bs.y, bs.z),
				bistroSeq,
				bs.district,
				deterrentGroups[bs.district]
			)
		end
		for _, pl in blk.planters do
			CityModels.buildCafePlanter(
				blkFolder,
				Vector3.new(pl.x, pl.y, pl.z),
				pl.sx,
				pl.sz,
				pl.district
			)
		end

		-- NYC Hot Dog Carts
		for _, cart in blk.hotDogCarts do
			CityModels.buildHotDogCart(
				blkFolder,
				Vector3.new(cart.x, cart.y, cart.z),
				cart.district
			)
		end

		-- Glass & Glazing Co. Flagship Showrooms
		if blk.showroom then
			local sr = blk.showroom
			CityModels.buildGlassShowroomAt(
				blkFolder,
				Vector3.new(sr.x, sr.y, sr.z),
				sr.yawDeg,
				sr.district
			)
		end

		-- Industrial Alleys, Conduits, String Lights, Dumpsters & Pallet Stacks
		if blk.alley then
			CityModels.buildAlleyBlockDetails(blkFolder, blk.alley)
		end
		for _, dm in blk.dumpsters do
			dumpsterSeq += 1
			local dumpster = CityModels.buildDumpster(
				blkFolder,
				`Dumpster_{dumpsterSeq}`,
				Vector3.new(dm.x, dm.y, dm.z),
				dm.yawDeg,
				dm.district
			)
			table.insert(containers, dumpster)
		end
		for _, pal in blk.pallets do
			CityModels.buildPalletStack(
				blkFolder,
				Vector3.new(pal.x, pal.y, pal.z),
				pal.yawDeg,
				pal.count,
				pal.district
			)
		end
	end

	-- Colossal Ancient Mother & Bridge Trees planted across the merged 6-block Mega-Park meadows!
	local megaForestFolder = Instance.new("Folder")
	megaForestFolder.Name = "MegaParkForest"
	megaForestFolder.Parent = blocksFolder
	for _, tr in plan.megaParkTrees do
		CityModels.buildTree(
			megaForestFolder,
			Vector3.new(tr.x, tr.y, tr.z),
			tr.height,
			tr.district
		)
	end

	-- ========================================================================
	-- 3. CITY-WIDE OVERHEAD UTILITY POLE & POWER-LINE HIGHWAY NETWORK
	-- ========================================================================
	local powerFolder = Instance.new("Folder")
	powerFolder.Name = "PowerGrid"
	powerFolder.Parent = root

	for idx, pole in plan.utilityPoles do
		CityModels.buildUtilityPole(powerFolder, idx, Vector3.new(pole.x, 0, pole.z), pole.district)
	end

	for _, span in plan.powerSpans do
		local pA = plan.utilityPoles[span.aIdx]
		local pB = plan.utilityPoles[span.bIdx]
		if pA and pB then
			CityModels.buildPowerLineSpan(
				powerFolder,
				Vector3.new(pA.x, 44, pA.z),
				Vector3.new(pB.x, 44, pB.z),
				span.district
			)
		end
	end

	-- ========================================================================
	-- 4. PARKED LUXURY CARS & MULTI-AVENUE MOVING TRAFFIC
	-- ========================================================================
	local trafficFolder = Instance.new("Folder")
	trafficFolder.Name = "Vehicles"
	trafficFolder.Parent = root

	for _, carPlan in plan.parkedCars do
		CityModels.buildCar(
			trafficFolder,
			carPlan.name,
			Vector3.new(carPlan.x, carPlan.y, carPlan.z),
			Color3.fromRGB(carPlan.color.r, carPlan.color.g, carPlan.color.b),
			carPlan.targetKind,
			carPlan.facingDir,
			carPlan.axis
		)
	end

	for _, carPlan in plan.movingCars do
		local carModel = CityModels.buildCar(
			trafficFolder,
			carPlan.name,
			Vector3.new(carPlan.x, carPlan.y, carPlan.z),
			Color3.fromRGB(carPlan.color.r, carPlan.color.g, carPlan.color.b),
			carPlan.targetKind,
			carPlan.facingDir,
			carPlan.axis
		)
		table.insert(movingCars, carModel)
		table.insert(movingTraffic, {
			model = carModel,
			axis = carPlan.axis,
			speed = carPlan.speed,
			minCoord = carPlan.minCoord,
			maxCoord = carPlan.maxCoord,
		})
	end

	-- ========================================================================
	-- 5. CITY-WIDE UNDERGROUND SEWER NETWORK & SLOTTED STORM GRATES
	-- ========================================================================
	CityModels.buildProceduralSewerNetwork(root, plan)

	-- ========================================================================
	-- 6. PROCEDURALLY ROUTED 10-PIPE "FLAPPY BIRD" AERIAL COURSE
	-- ========================================================================
	local pipeGates = CityModels.buildProceduralPipeCourse(root, plan.pipeCourse)

	-- Convert pure Vec3 coordinates from CityPlan into Roblox Vector3 tables
	local spawnPoints: { [string]: { Vector3 } } = {}
	for spId, list in plan.spawnPoints do
		local out: { Vector3 } = {}
		for _, v in list do
			table.insert(out, toV3(v))
		end
		spawnPoints[spId] = out
	end

	local humanLoops: { { waypoints: { Vector3 }, district: DistrictId } } = {}
	local humanWaypoints: { Vector3 } = {}
	for _, loop in plan.humanLoops do
		local wps: { Vector3 } = {}
		for _, v in loop.waypoints do
			local p = toV3(v)
			table.insert(wps, p)
			table.insert(humanWaypoints, p)
		end
		table.insert(humanLoops, { waypoints = wps, district = loop.district })
	end

	local catPatrolGroups: { { Vector3 } } = {}
	local catPatrolPoints: { Vector3 } = {}
	for _, grp in plan.catPatrols do
		local pts: { Vector3 } = {}
		for _, v in grp do
			local p = toV3(v)
			table.insert(pts, p)
			table.insert(catPatrolPoints, p)
		end
		table.insert(catPatrolGroups, pts)
	end

	local dogPatrolGroups: { { Vector3 } } = {}
	local dogPatrolPoints: { Vector3 } = {}
	for _, grp in plan.dogPatrols do
		local pts: { Vector3 } = {}
		for _, v in grp do
			local p = toV3(v)
			table.insert(pts, p)
			table.insert(dogPatrolPoints, p)
		end
		table.insert(dogPatrolGroups, pts)
	end

	local glassRoutes: { { startPos: Vector3, endPos: Vector3, district: DistrictId } } = {}
	for _, rt in plan.glassRoutes do
		table.insert(glassRoutes, {
			startPos = toV3(rt.startPos),
			endPos = toV3(rt.endPos),
			district = rt.district,
		})
	end

	return {
		seed = plan.seed,
		plan = plan,
		root = root,
		windVolumes = windVolumes,
		spawnPoints = spawnPoints,
		foodSpawns = foodSpawns,
		containers = containers,
		deterrentGroups = deterrentGroups,
		movingCars = movingCars,
		movingTraffic = movingTraffic,
		pipeGates = pipeGates,
		humanWaypoints = humanWaypoints,
		humanLoops = humanLoops,
		catPatrolPoints = catPatrolPoints,
		catPatrolGroups = catPatrolGroups,
		dogPatrolPoints = dogPatrolPoints,
		dogPatrolGroups = dogPatrolGroups,
		glassDeliveryRoutes = glassRoutes,
	}
end

return CityBuilder
