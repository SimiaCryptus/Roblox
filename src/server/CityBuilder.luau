--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CityLayout = require(ReplicatedStorage.Shared.Simulation.CityLayout)
local WindField = require(ReplicatedStorage.Shared.Simulation.WindField)
local WorldConfig = require(ReplicatedStorage.Shared.Config.WorldConfig)
local CityModels = require(script.Parent.Models.CityModels)
local PropModels = require(script.Parent.Models.PropModels)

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

type StreamedChunkRecord = {
	key: string,
	gx: number,
	gz: number,
	isOriginCore: boolean,
	plan: CityLayout.InfiniteChunkPlan?,
	folder: Folder?,
	stormGratePart: BasePart?,
	pipeGates: { BasePart },
	windCount: number,
	windIds: { [string]: boolean },
	movingCar: MovingTrafficCar?,
}

local loadedChunks: { [string]: StreamedChunkRecord } = {}
local activeCityData: CityData? = nil
local STREAM_LOAD_RADIUS = 2 -- 5x5 chunks (~2,300 x 2,300 studs) continuously streamed around every player!
local STREAM_UNLOAD_RADIUS = 4

local function chunkKey(gx: number, gz: number): string
	return `{gx},{gz}`
end

local function toV3(v: CityLayout.Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

function CityBuilder.build(seedOverride: number?): CityData
	CityModels.setupGoldenHourLighting()

	local existing = Workspace:FindFirstChild("City")
	if existing then
		existing:Destroy()
	end
	local existingTotems = Workspace:FindFirstChild("SpeciesTotems")
	if existingTotems then
		existingTotems:Destroy()
	end
	local totemsFolder = Instance.new("Folder")
	totemsFolder.Name = "SpeciesTotems"
	totemsFolder.Parent = Workspace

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

	-- ========================================================================
	-- 7. SPECIES-SPECIFIC QUEST-GIVING TOTEMS
	-- ========================================================================
	for _, t in plan.totems do
		PropModels.buildSpeciesTotem(
			t.speciesId,
			Vector3.new(t.x, t.y, t.z),
			t.yawDeg,
			totemsFolder,
			nil
		)
	end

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

	local outData: CityData = {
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

	table.clear(loadedChunks)
	for gx = -plan.gridRadius, plan.gridRadius do
		for gz = -plan.gridRadius, plan.gridRadius do
			local k = chunkKey(gx, gz)
			loadedChunks[k] = {
				key = k,
				gx = gx,
				gz = gz,
				isOriginCore = true,
				plan = nil,
				folder = nil,
				stormGratePart = nil,
				pipeGates = {},
				windCount = 0,
				windIds = {},
				movingCar = nil,
			}
		end
	end
	activeCityData = outData
	return outData
end

-- Dynamically streams new procedural city chunks around every player in any direction (-inf .. +inf)
-- and recycles distant streamed chunks so the metropolis is literally unending!
function CityBuilder.stepStreaming(
	playerPositions: { Vector3 },
	onChunkLoaded: ((
		key: string,
		chunkPlan: CityLayout.InfiniteChunkPlan
	) -> ())?,
	onChunkUnloaded: ((key: string) -> ())?
)
	local data = activeCityData
	if not data or #playerPositions == 0 then
		return
	end

	local blocksFolder = data.root:FindFirstChild("CityBlocks")
	local sewerFolder = data.root:FindFirstChild("SewerNetwork")
	local pipeFolder = data.root:FindFirstChild("FlappyBirdCourse")
	if not blocksFolder or not sewerFolder or not pipeFolder then
		return
	end

	-- 1. Build at most 1 newly entered off-tree chunk per step for hitch-free streaming
	local builtThisStep = 0
	for _, pos in playerPositions do
		local pgx, pgz = CityLayout.worldToChunk(pos.X, pos.Z)
		for dx = -STREAM_LOAD_RADIUS, STREAM_LOAD_RADIUS do
			for dz = -STREAM_LOAD_RADIUS, STREAM_LOAD_RADIUS do
				local gx = pgx + dx
				local gz = pgz + dz
				local k = chunkKey(gx, gz)
				if loadedChunks[k] == nil and builtThisStep < 1 then
					builtThisStep += 1
					local chunkPlan = CityLayout.generateChunk(data.seed, gx, gz)
					local chunkWinds: { WindVolume } = {}
					for _, wv in chunkPlan.windVolumes do
						table.insert(chunkWinds, wv)
					end

					local built = CityModels.buildStreamedChunk(
						blocksFolder,
						sewerFolder,
						pipeFolder,
						chunkPlan,
						chunkWinds
					)

					local windIds: { [string]: boolean } = {}
					for _, wv in chunkWinds do
						windIds[wv.id] = true
						table.insert(data.windVolumes, wv)
					end

					for _, c in built.containers do
						table.insert(data.containers, c)
					end
					local distList = data.deterrentGroups[chunkPlan.block.district]
					if distList then
						for _, sp in built.deterrents do
							table.insert(distList, sp)
						end
					end

					local movingSpec: MovingTrafficCar? = nil
					if built.movingCarModel and chunkPlan.movingCar then
						local mc = chunkPlan.movingCar
						local spec: MovingTrafficCar = {
							model = built.movingCarModel,
							axis = mc.axis,
							speed = mc.speed,
							minCoord = mc.minCoord,
							maxCoord = mc.maxCoord,
						}
						movingSpec = spec
						table.insert(data.movingCars, built.movingCarModel)
						table.insert(data.movingTraffic, spec)
					end

					loadedChunks[k] = {
						key = k,
						gx = gx,
						gz = gz,
						isOriginCore = false,
						plan = chunkPlan,
						folder = built.folder,
						stormGratePart = built.stormGratePart,
						pipeGates = built.pipeGates,
						windCount = #chunkWinds,
						windIds = windIds,
						movingCar = movingSpec,
					}

					-- Bump child count attribute on City so client TreeSDF refreshes seamlessly!
					data.root:SetAttribute(
						"StreamedChunkEpoch",
						(data.root:GetAttribute("StreamedChunkEpoch") or 0) :: number + 1
					)

					if chunkPlan.totem then
						local tFolder = Workspace:FindFirstChild("SpeciesTotems")
						if tFolder then
							local t = chunkPlan.totem
							PropModels.buildSpeciesTotem(
								t.speciesId,
								Vector3.new(t.x, t.y, t.z),
								t.yawDeg,
								tFolder,
								k
							)
						end
					end

					if onChunkLoaded then
						onChunkLoaded(k, chunkPlan)
					end
				end
			end
		end
	end

	-- 2. Unload distant non-core chunks far from all players so memory stays bounded forever
	for k, rec in loadedChunks do
		if not rec.isOriginCore then
			local keep = false
			for _, pos in playerPositions do
				local pgx, pgz = CityLayout.worldToChunk(pos.X, pos.Z)
				if
					math.abs(rec.gx - pgx) <= STREAM_UNLOAD_RADIUS
					and math.abs(rec.gz - pgz) <= STREAM_UNLOAD_RADIUS
				then
					keep = true
					break
				end
			end

			if not keep then
				if rec.folder and rec.folder.Parent then
					rec.folder:Destroy()
				end
				if rec.stormGratePart and rec.stormGratePart.Parent then
					rec.stormGratePart:Destroy()
				end
				for _, g in rec.pipeGates do
					if g.Parent then
						g:Destroy()
					end
				end
				local tFolder = Workspace:FindFirstChild("SpeciesTotems")
				if tFolder then
					for _, child in tFolder:GetChildren() do
						if child:GetAttribute("ChunkKey") == k then
							child:Destroy()
						end
					end
				end
				if rec.movingCar then
					for i = #data.movingTraffic, 1, -1 do
						if data.movingTraffic[i] == rec.movingCar then
							table.remove(data.movingTraffic, i)
							break
						end
					end
				end
				for i = #data.windVolumes, 1, -1 do
					if rec.windIds[data.windVolumes[i].id] then
						table.remove(data.windVolumes, i)
					end
				end
				loadedChunks[k] = nil
				data.root:SetAttribute(
					"StreamedChunkEpoch",
					(data.root:GetAttribute("StreamedChunkEpoch") or 0) :: number + 1
				)
				if onChunkUnloaded then
					onChunkUnloaded(k)
				end
			end
		end
	end
end

return CityBuilder
