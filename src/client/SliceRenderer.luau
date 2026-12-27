--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Coordinates = require(ReplicatedStorage.Shared.math.Coordinates)
local Types = require(ReplicatedStorage.Shared.Types)
local VisibilityController = require(script.Parent.VisibilityController)
local WorldSimulation = require(ReplicatedStorage.Shared.sim.WorldSimulation)

type EmergenceTelegraph = Types.EmergenceTelegraph
type EnemyArchetype = Types.EnemyArchetype
type EntityState = Types.EntityState
type IntersectionSpec = Types.IntersectionSpec
type SliceId = Types.SliceId
type SpanData = Types.SpanData
type TileKind = Types.TileKind
type WorldSim = WorldSimulation.WorldSim

type PartAlphaEntry = {
	part: Part,
	baseTransparency: number,
}

type CoinEntry = {
	id: string,
	part: Part,
	basePos: Vector3,
}

type QuestionBlockEntry = {
	key: string,
	colS: number,
	rowY: number,
	part: Part,
}

type SpanVisual = {
	key: string,
	sliceId: SliceId,
	spanIndex: number,
	folder: Folder,
	parts: { PartAlphaEntry },
	coins: { CoinEntry },
	questionBlocks: { QuestionBlockEntry },
	lastOpacity: number,
}

type FlagVisual = {
	key: string,
	gx: number,
	gz: number,
	spec: IntersectionSpec,
	folder: Folder,
	parts: { PartAlphaEntry },
	finial: Part,
	telegraphRing: Part,
	billboard: BillboardGui?,
	lastOpacity: number,
}

type EntityVisual = {
	id: number,
	archetype: EnemyArchetype,
	model: Model,
	root: Part,
	parts: { PartAlphaEntry },
}

local SliceRenderer = {}

local COLORS_X = {
	Ground = Color3.fromRGB(186, 108, 62),
	Turf = Color3.fromRGB(78, 178, 82),
	Brick = Color3.fromRGB(168, 78, 48),
	OneWay = Color3.fromRGB(214, 158, 92),
}

local COLORS_Z = {
	Ground = Color3.fromRGB(76, 112, 164),
	Turf = Color3.fromRGB(58, 184, 164),
	Brick = Color3.fromRGB(88, 128, 188),
	OneWay = Color3.fromRGB(128, 196, 224),
}

local COLORS_HUB = {
	Ground = Color3.fromRGB(224, 214, 194),
	Turf = Color3.fromRGB(238, 188, 68),
	Brick = Color3.fromRGB(198, 176, 138),
	OneWay = Color3.fromRGB(236, 198, 112),
}

local COLOR_QUESTION = Color3.fromRGB(246, 196, 44)
local COLOR_USED_BLOCK = Color3.fromRGB(122, 112, 98)
local COLOR_MONOLITH = Color3.fromRGB(34, 32, 46)
local COLOR_MONOLITH_RUNE = Color3.fromRGB(224, 68, 168)
local COLOR_HAZARD = Color3.fromRGB(235, 64, 52)
local COLOR_COIN = Color3.fromRGB(255, 214, 48)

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
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function applyOpacityList(entries: { PartAlphaEntry }, opacity: number)
	local clamped = math.clamp(opacity, 0, 1)
	local castShadow = clamped > 0.85
	for _, entry in entries do
		entry.part.Transparency = 1 - (1 - entry.baseTransparency) * clamped
		entry.part.CastShadow = castShadow
	end
end

local function sliceCenterCFrame(sliceId: SliceId, centerS: number, centerY: number): CFrame
	local studs = Coordinates.toWorldStuds(sliceId, centerS, centerY)
	return CFrame.new(studs.x, studs.y, studs.z)
end

local function sliceBoxSize(
	sliceId: SliceId,
	lengthTilesS: number,
	heightTilesY: number,
	depthTiles: number
): Vector3
	local scale = Config.TILE_SIZE
	if sliceId.axis == "X" then
		return Vector3.new(lengthTilesS * scale, heightTilesY * scale, depthTiles * scale)
	end
	return Vector3.new(depthTiles * scale, heightTilesY * scale, lengthTilesS * scale)
end

local function enemyPrimaryColor(archetype: EnemyArchetype): Color3
	if archetype == "Goomba" then
		return Color3.fromRGB(164, 88, 48)
	elseif archetype == "LocalKoopa" then
		return Color3.fromRGB(58, 176, 78)
	elseif archetype == "DimensionalKoopa" then
		return Color3.fromRGB(54, 198, 224)
	elseif archetype == "Shell" then
		return Color3.fromRGB(52, 196, 108)
	elseif archetype == "Hunter" then
		return Color3.fromRGB(228, 46, 68)
	elseif archetype == "Wanderer" then
		return Color3.fromRGB(162, 84, 236)
	elseif archetype == "Guardian" then
		return Color3.fromRGB(242, 188, 54)
	end
	return Color3.fromRGB(180, 90, 60)
end

export type PeerSnapshot = {
	userId: number,
	displayName: string,
	axis: "X" | "Z",
	sliceIndex: number,
	s: number,
	y: number,
	facingDir: number,
}

export type RendererInstance = {
	sync: (
		self: RendererInstance,
		sim: WorldSim,
		dt: number,
		peers: { [number]: PeerSnapshot }?
	) -> (),
	destroy: (self: RendererInstance) -> (),
}

function SliceRenderer.new(): RendererInstance
	local rootFolder = Workspace:FindFirstChild("OrthogonalWorld") :: Folder?
	if rootFolder ~= nil then
		rootFolder:Destroy()
	end
	local worldFolder = Instance.new("Folder")
	worldFolder.Name = "OrthogonalWorld"
	worldFolder.Parent = Workspace

	local spansFolder = Instance.new("Folder")
	spansFolder.Name = "Spans"
	spansFolder.Parent = worldFolder

	local flagsFolder = Instance.new("Folder")
	flagsFolder.Name = "Flags"
	flagsFolder.Parent = worldFolder

	local entitiesFolder = Instance.new("Folder")
	entitiesFolder.Name = "Entities"
	entitiesFolder.Parent = worldFolder

	local peersFolder = Instance.new("Folder")
	peersFolder.Name = "Peers"
	peersFolder.Parent = worldFolder

	type PeerVisual = {
		model: Model,
		torso: Part,
		head: Part,
		cap: Part,
		parts: { PartAlphaEntry },
		billboard: BillboardGui,
	}

	local spanVisuals: { [string]: SpanVisual } = {}
	local flagVisuals: { [string]: FlagVisual } = {}
	local entityVisuals: { [number]: EntityVisual } = {}
	local peerVisuals: { [number]: PeerVisual } = {}

	-- Build Player Visual Rig
	local playerModel = Instance.new("Model")
	playerModel.Name = "SlicePlayer"
	playerModel.Parent = worldFolder

	local torso = makePart(
		"Torso",
		Vector3.new(2.2, 2.8, 2.2),
		CFrame.new(0, 10, 0),
		Color3.fromRGB(232, 64, 58),
		Enum.Material.SmoothPlastic,
		playerModel
	)
	local head = makePart(
		"Head",
		Vector3.new(2.0, 1.8, 2.0),
		CFrame.new(0, 12.3, 0),
		Color3.fromRGB(252, 214, 172),
		Enum.Material.SmoothPlastic,
		playerModel
	)
	local cap = makePart(
		"Cap",
		Vector3.new(2.3, 0.7, 2.2),
		CFrame.new(0, 13.3, 0),
		Color3.fromRGB(220, 44, 44),
		Enum.Material.SmoothPlastic,
		playerModel
	)
	local visor = makePart(
		"Visor",
		Vector3.new(0.8, 0.35, 1.8),
		CFrame.new(1.1, 13.05, 0),
		Color3.fromRGB(36, 44, 62),
		Enum.Material.SmoothPlastic,
		playerModel
	)
	local footL = makePart(
		"FootL",
		Vector3.new(1.0, 0.75, 0.9),
		CFrame.new(0, 8.5, -0.55),
		Color3.fromRGB(82, 52, 36),
		Enum.Material.SmoothPlastic,
		playerModel
	)
	local footR = makePart(
		"FootR",
		Vector3.new(1.0, 0.75, 0.9),
		CFrame.new(0, 8.5, 0.55),
		Color3.fromRGB(82, 52, 36),
		Enum.Material.SmoothPlastic,
		playerModel
	)

	local animClock = 0

	local function ensureFlagVisual(spec: IntersectionSpec): FlagVisual
		local key = Coordinates.intersectionKey(spec.ix, spec.iz)
		local existing = flagVisuals[key]
		if existing ~= nil then
			return existing
		end

		local folder = Instance.new("Folder")
		folder.Name = `Flag_{spec.ix}_{spec.iz}`
		folder.Parent = flagsFolder

		local entries: { PartAlphaEntry } = {}
		local scale = Config.TILE_SIZE
		local baseStudX = spec.gx * scale
		local baseStudZ = spec.gz * scale
		local floorStudY = (spec.groundY + 1) * scale

		-- Cross-shaped plinth signaling orthogonal intersection
		local plinthX = makePart(
			"PlinthX",
			Vector3.new(scale * 1.35, 0.7, scale * 0.55),
			CFrame.new(baseStudX, floorStudY + 0.35, baseStudZ),
			Color3.fromRGB(228, 232, 240),
			Enum.Material.SmoothPlastic,
			folder
		)
		local plinthZ = makePart(
			"PlinthZ",
			Vector3.new(scale * 0.55, 0.7, scale * 1.35),
			CFrame.new(baseStudX, floorStudY + 0.35, baseStudZ),
			Color3.fromRGB(210, 218, 232),
			Enum.Material.SmoothPlastic,
			folder
		)
		table.insert(entries, { part = plinthX, baseTransparency = 0 })
		table.insert(entries, { part = plinthZ, baseTransparency = 0 })

		local poleHeight = (
			if spec.isLandmark then Config.FLAG_HEIGHT_TILES + 2.2 else Config.FLAG_HEIGHT_TILES
		) * scale
		local pole = makePart(
			"Pole",
			Vector3.new(0.55, poleHeight, 0.55),
			CFrame.new(baseStudX, floorStudY + poleHeight * 0.5, baseStudZ),
			Color3.fromRGB(245, 247, 252),
			Enum.Material.Metal,
			folder
		)
		table.insert(entries, { part = pole, baseTransparency = 0 })

		-- Dual orthogonal pennants (warm East pennant + cool North pennant)
		local pennantX = makePart(
			"PennantX",
			Vector3.new(3.2, 1.8, 0.22),
			CFrame.new(baseStudX + 1.75, floorStudY + poleHeight - 1.8, baseStudZ),
			if spec.isLandmark then Color3.fromRGB(255, 208, 54) else Color3.fromRGB(238, 92, 62),
			Enum.Material.SmoothPlastic,
			folder
		)
		local pennantZ = makePart(
			"PennantZ",
			Vector3.new(0.22, 1.8, 3.2),
			CFrame.new(baseStudX, floorStudY + poleHeight - 3.2, baseStudZ + 1.75),
			if spec.isLandmark then Color3.fromRGB(72, 238, 255) else Color3.fromRGB(68, 162, 238),
			Enum.Material.SmoothPlastic,
			folder
		)
		table.insert(entries, { part = pennantX, baseTransparency = 0 })
		table.insert(entries, { part = pennantZ, baseTransparency = 0 })

		local finialSize = if spec.isLandmark
			then Vector3.new(2.4, 2.4, 2.4)
			else Vector3.new(1.35, 1.35, 1.35)
		local finial = makePart(
			"Finial",
			finialSize,
			CFrame.new(baseStudX, floorStudY + poleHeight + finialSize.Y * 0.45, baseStudZ),
			if spec.isLandmark then Color3.fromRGB(80, 245, 255) else Color3.fromRGB(255, 212, 64),
			Enum.Material.Neon,
			folder
		)
		finial.Shape = Enum.PartType.Ball
		table.insert(entries, { part = finial, baseTransparency = 0.05 })

		-- Origin Plaza Sky-Beacon at (0, 0) OR 3D Golden Hub Pointer Weathervanes on adventure flags
		if spec.ix == 0 and spec.iz == 0 then
			local skyBeacon = makePart(
				"OriginSkyBeacon",
				Vector3.new(80, 2.8, 2.8),
				CFrame.new(baseStudX, floorStudY + 42, baseStudZ)
					* CFrame.Angles(0, 0, math.pi * 0.5),
				Color3.fromRGB(255, 218, 92),
				Enum.Material.Neon,
				folder
			)
			skyBeacon.Shape = Enum.PartType.Cylinder
			table.insert(entries, { part = skyBeacon, baseTransparency = 0.72 })
		elseif not spec.isHubGate then
			-- Point back toward Origin Hub planes V(0) (X=0) and H(0) (Z=0)
			if spec.ix ~= 0 then
				local dirToV0 = if spec.ix > 0 then -1 else 1
				local vaneX = makePart(
					"HubPointerX",
					Vector3.new(2.8, 0.55, 0.55),
					CFrame.new(baseStudX + dirToV0 * 1.6, floorStudY + 5.2, baseStudZ),
					Color3.fromRGB(255, 214, 68),
					Enum.Material.Neon,
					folder
				)
				table.insert(entries, { part = vaneX, baseTransparency = 0.1 })
			end
			if spec.iz ~= 0 then
				local dirToH0 = if spec.iz > 0 then -1 else 1
				local vaneZ = makePart(
					"HubPointerZ",
					Vector3.new(0.55, 0.55, 2.8),
					CFrame.new(baseStudX, floorStudY + 5.9, baseStudZ + dirToH0 * 1.6),
					Color3.fromRGB(255, 214, 68),
					Enum.Material.Neon,
					folder
				)
				table.insert(entries, { part = vaneZ, baseTransparency = 0.1 })
			end
		end

		-- Emergence telegraph warning ring around flag base (hidden until an enemy emerges)
		local telegraphRing = makePart(
			"TelegraphRing",
			Vector3.new(0.35, 5.5, 5.5),
			CFrame.new(baseStudX, floorStudY + 0.3, baseStudZ) * CFrame.Angles(0, 0, math.pi * 0.5),
			Color3.fromRGB(255, 56, 76),
			Enum.Material.Neon,
			folder
		)
		telegraphRing.Shape = Enum.PartType.Cylinder
		telegraphRing.Transparency = 1

		local billboard: BillboardGui? = nil
		local signTitle: string? = nil
		local signColor = Color3.fromRGB(115, 245, 255)
		if spec.isLandmark and spec.landmarkName ~= nil then
			signTitle = `★ {spec.landmarkName}`
			signColor = Color3.fromRGB(115, 245, 255)
		elseif spec.isHubGate and spec.hubGateLabel ~= nil then
			signTitle = if spec.ix == 0 and spec.iz == 0
				then `⌂ {spec.hubGateLabel}`
				else `🚪 {spec.hubGateLabel}`
			signColor = Color3.fromRGB(255, 224, 118)
		end

		if signTitle ~= nil then
			local bb = Instance.new("BillboardGui")
			bb.Name = "GateOrLandmarkLabel"
			bb.Size = UDim2.fromOffset(250, 42)
			bb.StudsOffset = Vector3.new(0, 4.0, 0)
			bb.AlwaysOnTop = false
			bb.MaxDistance = 280
			bb.Adornee = finial
			bb.Parent = folder

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundTransparency = 0.22
			lbl.BackgroundColor3 = Color3.fromRGB(18, 24, 38)
			lbl.BorderSizePixel = 0
			lbl.Font = Enum.Font.GothamBold
			lbl.TextSize = 13
			lbl.TextColor3 = signColor
			lbl.Text = signTitle
			lbl.Parent = bb

			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 8)
			corner.Parent = lbl

			billboard = bb
		end

		local visual: FlagVisual = {
			key = key,
			gx = spec.gx,
			gz = spec.gz,
			spec = spec,
			folder = folder,
			parts = entries,
			finial = finial,
			telegraphRing = telegraphRing,
			billboard = billboard,
			lastOpacity = -1,
		}
		flagVisuals[key] = visual
		return visual
	end

	local function buildSpanVisual(sim: WorldSim, span: SpanData): SpanVisual
		local folder = Instance.new("Folder")
		folder.Name = span.key
		folder.Parent = spansFolder

		local entries: { PartAlphaEntry } = {}
		local questionBlocks: { QuestionBlockEntry } = {}
		local coinEntries: { CoinEntry } = {}

		local palette = if Coordinates.isOriginHubSlice(span.sliceId)
			then COLORS_HUB
			elseif span.sliceId.axis == "X" then COLORS_X
			else COLORS_Z

		-- Greedy horizontal run meshing per rowY
		for rowY = span.minY, span.maxY do
			local col = span.startTile
			while col < span.endTile do
				local kind = sim:getTile(span.sliceId, col, rowY)
				if kind == "Empty" then
					col += 1
				elseif kind == "Question" or kind == "UsedBlock" then
					-- Individual part so bumped Question blocks can update to UsedBlock cleanly
					local color = if kind == "Question" then COLOR_QUESTION else COLOR_USED_BLOCK
					local p = makePart(
						`Q_{col}_{rowY}`,
						sliceBoxSize(span.sliceId, 0.96, 0.96, 0.96),
						sliceCenterCFrame(span.sliceId, col, rowY + 0.5),
						color,
						Enum.Material.SmoothPlastic,
						folder
					)
					table.insert(entries, { part = p, baseTransparency = 0 })
					table.insert(questionBlocks, {
						key = `{col}:{rowY}`,
						colS = col,
						rowY = rowY,
						part = p,
					})
					col += 1
				else
					local hasAirAbove = (sim:getTile(span.sliceId, col, rowY + 1) == "Empty")
					local runEnd = col
					while runEnd + 1 < span.endTile do
						local nextKind = sim:getTile(span.sliceId, runEnd + 1, rowY)
						local nextAir = (sim:getTile(span.sliceId, runEnd + 1, rowY + 1) == "Empty")
						if nextKind == kind and nextAir == hasAirAbove then
							runEnd += 1
						else
							break
						end
					end

					local runLen = (runEnd - col) + 1
					local centerS = (col + runEnd) * 0.5

					if kind == "Ground" then
						if hasAirAbove then
							local body = makePart(
								"Ground",
								sliceBoxSize(span.sliceId, runLen, 0.78, 0.98),
								sliceCenterCFrame(span.sliceId, centerS, rowY + 0.39),
								palette.Ground,
								Enum.Material.SmoothPlastic,
								folder
							)
							local turf = makePart(
								"Turf",
								sliceBoxSize(span.sliceId, runLen, 0.22, 1.02),
								sliceCenterCFrame(span.sliceId, centerS, rowY + 0.89),
								palette.Turf,
								Enum.Material.SmoothPlastic,
								folder
							)
							table.insert(entries, { part = body, baseTransparency = 0 })
							table.insert(entries, { part = turf, baseTransparency = 0 })
						else
							local body = makePart(
								"SubGround",
								sliceBoxSize(span.sliceId, runLen, 1.0, 0.96),
								sliceCenterCFrame(span.sliceId, centerS, rowY + 0.5),
								palette.Ground,
								Enum.Material.SmoothPlastic,
								folder
							)
							table.insert(entries, { part = body, baseTransparency = 0 })
						end
					elseif kind == "Brick" then
						local p = makePart(
							"Brick",
							sliceBoxSize(span.sliceId, runLen - 0.04, 0.96, 0.96),
							sliceCenterCFrame(span.sliceId, centerS, rowY + 0.5),
							palette.Brick,
							Enum.Material.Brick,
							folder
						)
						table.insert(entries, { part = p, baseTransparency = 0 })
					elseif kind == "OneWay" then
						local p = makePart(
							"OneWay",
							sliceBoxSize(span.sliceId, runLen, 0.28, 0.96),
							sliceCenterCFrame(span.sliceId, centerS, rowY + 0.86),
							palette.OneWay,
							Enum.Material.WoodPlanks,
							folder
						)
						table.insert(entries, { part = p, baseTransparency = 0 })
					elseif kind == "Monolith" then
						local p = makePart(
							"Monolith",
							sliceBoxSize(span.sliceId, runLen, 1.0, 1.06),
							sliceCenterCFrame(span.sliceId, centerS, rowY + 0.5),
							COLOR_MONOLITH,
							Enum.Material.Slate,
							folder
						)
						table.insert(entries, { part = p, baseTransparency = 0 })
						if rowY % 3 == 1 then
							local rune = makePart(
								"MonolithRune",
								sliceBoxSize(span.sliceId, runLen * 0.7, 0.18, 1.12),
								sliceCenterCFrame(span.sliceId, centerS, rowY + 0.5),
								COLOR_MONOLITH_RUNE,
								Enum.Material.Neon,
								folder
							)
							table.insert(entries, { part = rune, baseTransparency = 0.1 })
						end
					elseif kind == "Hazard" then
						local p = makePart(
							"Hazard",
							sliceBoxSize(span.sliceId, runLen, 0.85, 0.9),
							sliceCenterCFrame(span.sliceId, centerS, rowY + 0.425),
							COLOR_HAZARD,
							Enum.Material.Neon,
							folder
						)
						table.insert(entries, { part = p, baseTransparency = 0 })
					end

					col = runEnd + 1
				end
			end
		end

		-- Coins
		for _, coin in span.coins do
			if not sim.collectedCoins[coin.id] then
				local studs = Coordinates.toWorldStuds(span.sliceId, coin.s, coin.y)
				local basePos = Vector3.new(studs.x, studs.y, studs.z)
				local coinPart = makePart(
					"Coin",
					Vector3.new(0.45, 1.85, 1.85),
					CFrame.new(basePos),
					COLOR_COIN,
					Enum.Material.Neon,
					folder
				)
				coinPart.Shape = Enum.PartType.Cylinder
				table.insert(entries, { part = coinPart, baseTransparency = 0.05 })
				table.insert(coinEntries, {
					id = coin.id,
					part = coinPart,
					basePos = basePos,
				})
			end
		end

		-- Ensure shared flags at endpoints exist
		if span.leftFlag ~= nil then
			ensureFlagVisual(span.leftFlag)
		end
		if span.rightFlag ~= nil then
			ensureFlagVisual(span.rightFlag)
		end

		local visual: SpanVisual = {
			key = span.key,
			sliceId = span.sliceId,
			spanIndex = span.spanIndex,
			folder = folder,
			parts = entries,
			coins = coinEntries,
			questionBlocks = questionBlocks,
			lastOpacity = -1,
		}
		spanVisuals[span.key] = visual
		return visual
	end

	local function buildEntityVisual(ent: EntityState): EntityVisual
		local model = Instance.new("Model")
		model.Name = `{ent.archetype}_{ent.id}`
		model.Parent = entitiesFolder

		local entries: { PartAlphaEntry } = {}
		local color = enemyPrimaryColor(ent.archetype)
		local scale = Config.TILE_SIZE

		local bodySize = Vector3.new(
			ent.width * scale * 0.92,
			ent.height * scale * 0.88,
			ent.width * scale * 0.92
		)
		if ent.archetype == "Shell" then
			bodySize = Vector3.new(
				ent.width * scale * 0.95,
				ent.height * scale * 0.72,
				ent.width * scale * 0.95
			)
		end

		local root = makePart(
			"Body",
			bodySize,
			CFrame.new(0, 10, 0),
			color,
			Enum.Material.SmoothPlastic,
			model
		)
		if ent.archetype == "Shell" or ent.archetype == "Goomba" then
			root.Shape = Enum.PartType.Ball
		end
		table.insert(entries, { part = root, baseTransparency = 0 })

		-- Distinct silhouette/accent part so Tier 1, Tier 2, and Tier 3 enemies read instantly
		if ent.archetype == "Hunter" then
			local visorPart = makePart(
				"EyeVisor",
				Vector3.new(bodySize.X * 0.5, 0.55, bodySize.Z * 0.85),
				CFrame.new(0, 10, 0),
				Color3.fromRGB(255, 235, 92),
				Enum.Material.Neon,
				model
			)
			local crest = makePart(
				"Crest",
				Vector3.new(bodySize.X * 0.65, 0.9, 0.45),
				CFrame.new(0, 11, 0),
				Color3.fromRGB(255, 64, 96),
				Enum.Material.Neon,
				model
			)
			table.insert(entries, { part = visorPart, baseTransparency = 0 })
			table.insert(entries, { part = crest, baseTransparency = 0 })
		elseif
			ent.archetype == "DimensionalKoopa"
			or ent.archetype == "Wanderer"
			or ent.archetype == "Guardian"
		then
			local halo = makePart(
				"DimensionalHalo",
				Vector3.new(0.28, bodySize.X * 1.28, bodySize.Z * 1.28),
				CFrame.new(0, 10, 0) * CFrame.Angles(0, 0, math.pi * 0.5),
				color,
				Enum.Material.Neon,
				model
			)
			halo.Shape = Enum.PartType.Cylinder
			table.insert(entries, { part = halo, baseTransparency = 0.2 })
		else
			local eyes = makePart(
				"Eyes",
				Vector3.new(0.35, 0.55, bodySize.Z * 0.68),
				CFrame.new(0, 10, 0),
				Color3.fromRGB(245, 245, 250),
				Enum.Material.SmoothPlastic,
				model
			)
			table.insert(entries, { part = eyes, baseTransparency = 0 })
		end

		local visual: EntityVisual = {
			id = ent.id,
			archetype = ent.archetype,
			model = model,
			root = root,
			parts = entries,
		}
		entityVisuals[ent.id] = visual
		return visual
	end

	local renderer = {} :: any

	local function ensurePeerVisual(peer: PeerSnapshot): PeerVisual
		local existing = peerVisuals[peer.userId]
		if existing ~= nil then
			return existing
		end

		local m = Instance.new("Model")
		m.Name = `Peer_{peer.userId}`
		m.Parent = peersFolder

		local pTorso = makePart(
			"Torso",
			Vector3.new(2.2, 2.8, 2.2),
			CFrame.new(0, 10, 0),
			Color3.fromRGB(64, 156, 236),
			Enum.Material.SmoothPlastic,
			m
		)
		local pHead = makePart(
			"Head",
			Vector3.new(2.0, 1.8, 2.0),
			CFrame.new(0, 12.3, 0),
			Color3.fromRGB(252, 214, 172),
			Enum.Material.SmoothPlastic,
			m
		)
		local pCap = makePart(
			"Cap",
			Vector3.new(2.3, 0.7, 2.2),
			CFrame.new(0, 13.3, 0),
			Color3.fromRGB(48, 122, 212),
			Enum.Material.SmoothPlastic,
			m
		)

		local bb = Instance.new("BillboardGui")
		bb.Name = "PeerName"
		bb.Size = UDim2.fromOffset(140, 28)
		bb.StudsOffset = Vector3.new(0, 2.5, 0)
		bb.MaxDistance = 240
		bb.Adornee = pCap
		bb.Parent = m

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 0.35
		lbl.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 12
		lbl.TextColor3 = Color3.fromRGB(218, 240, 255)
		lbl.Text = peer.displayName
		lbl.Parent = bb
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 6)
		c.Parent = lbl

		local created: PeerVisual = {
			model = m,
			torso = pTorso,
			head = pHead,
			cap = pCap,
			parts = {
				{ part = pTorso, baseTransparency = 0 },
				{ part = pHead, baseTransparency = 0 },
				{ part = pCap, baseTransparency = 0 },
			},
			billboard = bb,
		}
		peerVisuals[peer.userId] = created
		return created
	end

	function renderer.sync(
		_self: RendererInstance,
		sim: WorldSim,
		dt: number,
		peers: { [number]: PeerSnapshot }?
	)
		animClock += dt

		-- 1. Hydrate nearby spans and cull distant ones
		local p = sim.player
		local centerIx = if p.sliceId.axis == "X"
			then Coordinates.tileToNearestLattice(p.s)
			else Coordinates.tileToNearestLattice(p.sliceId.index)
		local centerIz = if p.sliceId.axis == "Z"
			then Coordinates.tileToNearestLattice(p.s)
			else Coordinates.tileToNearestLattice(p.sliceId.index)

		local keepSpans: { [string]: boolean } = {}
		local r = Config.ACTIVE_LATTICE_RADIUS
		for dz = -r, r do
			local hSlice = Coordinates.horizontalSlice(Coordinates.latticeToTile(centerIz + dz))
			for dx = -r - 1, r do
				local span = sim:getSpan(hSlice, centerIx + dx)
				keepSpans[span.key] = true
				if spanVisuals[span.key] == nil then
					buildSpanVisual(sim, span)
				end
			end
		end
		for dx = -r, r do
			local vSlice = Coordinates.verticalSlice(Coordinates.latticeToTile(centerIx + dx))
			for dz = -r - 1, r do
				local span = sim:getSpan(vSlice, centerIz + dz)
				keepSpans[span.key] = true
				if spanVisuals[span.key] == nil then
					buildSpanVisual(sim, span)
				end
			end
		end

		for key, vis in spanVisuals do
			if not keepSpans[key] then
				vis.folder:Destroy()
				spanVisuals[key] = nil
			else
				local opacity = VisibilityController.getSliceOpacity(sim, vis.sliceId)
				if math.abs(opacity - vis.lastOpacity) > 0.004 then
					vis.lastOpacity = opacity
					applyOpacityList(vis.parts, opacity)
				end

				-- Update dynamic Question->UsedBlock states & spinning/collected coins
				for _, qb in vis.questionBlocks do
					local currentKind = sim:getTile(vis.sliceId, qb.colS, qb.rowY)
					if currentKind == "UsedBlock" then
						qb.part.Color = COLOR_USED_BLOCK
					end
				end

				for _, cEntry in vis.coins do
					if sim.collectedCoins[cEntry.id] then
						cEntry.part.Transparency = 1
					elseif opacity > 0.01 then
						local bob = math.sin(animClock * 4.2 + cEntry.basePos.X * 0.2) * 0.35
						cEntry.part.CFrame = CFrame.new(cEntry.basePos + Vector3.new(0, bob, 0))
							* CFrame.Angles(0, animClock * 3.0, 0)
					end
				end
			end
		end

		-- 2. Sync Flag Opacity & Emergence Telegraph Pulses
		local activeTelegraphByFlag: { [string]: EmergenceTelegraph } = {}
		for _, tel in sim.telegraphs do
			local ix = Coordinates.tileToNearestLattice(tel.gx)
			local iz = Coordinates.tileToNearestLattice(tel.gz)
			activeTelegraphByFlag[Coordinates.intersectionKey(ix, iz)] = tel
		end

		for key, fVis in flagVisuals do
			local fOpacity = VisibilityController.getFlagOpacity(sim, fVis.gx, fVis.gz)
			if math.abs(fOpacity - fVis.lastOpacity) > 0.004 then
				fVis.lastOpacity = fOpacity
				applyOpacityList(fVis.parts, fOpacity)
				if fVis.billboard ~= nil then
					fVis.billboard.Enabled = fOpacity > 0.35
				end
			end

			local tel = activeTelegraphByFlag[key]
			if tel ~= nil and fOpacity > 0.02 then
				local pulse = 0.5 + 0.5 * math.sin(animClock * 18)
				local ringScale = 4.5 + (1 - (tel.remaining / math.max(0.01, tel.duration))) * 4.5
				fVis.telegraphRing.Color = enemyPrimaryColor(tel.archetype)
				fVis.telegraphRing.Size = Vector3.new(0.4, ringScale, ringScale)
				fVis.telegraphRing.Transparency = 0.15 + 0.45 * (1 - pulse)
			else
				fVis.telegraphRing.Transparency = 1
			end
		end

		-- 3. Sync Enemy Visuals (including archetype change when Koopa -> Shell!)
		local aliveIds: { [number]: boolean } = {}
		for _, ent in sim.entities do
			if ent.alive then
				aliveIds[ent.id] = true
				local eVis = entityVisuals[ent.id]
				if eVis ~= nil and eVis.archetype ~= ent.archetype then
					eVis.model:Destroy()
					entityVisuals[ent.id] = nil
					eVis = nil
				end
				if eVis == nil then
					eVis = buildEntityVisual(ent)
				end

				local vis = eVis :: EntityVisual
				local sliceOpacity = VisibilityController.getSliceOpacity(sim, ent.sliceId)
				local emergeAlpha = if ent.emergeTimer > 0
					then 0.35 + 0.65 * math.abs(math.sin(animClock * 16))
					else 1.0
				applyOpacityList(vis.parts, sliceOpacity * emergeAlpha)

				if sliceOpacity > 0.005 then
					local studs =
						Coordinates.toWorldStuds(ent.sliceId, ent.s, ent.y + ent.height * 0.5)
					local pos = Vector3.new(studs.x, studs.y, studs.z)
					local forward = if ent.sliceId.axis == "X"
						then Vector3.new(ent.dir, 0, 0)
						else Vector3.new(0, 0, ent.dir)
					local spin = if ent.archetype == "Shell" and ent.shellMoving
						then animClock * 18
						else 0
					local waddle = if math.abs(ent.vs) > 0.2 and ent.archetype ~= "Shell"
						then math.sin(animClock * 12 + ent.id) * 0.12
						else 0
					local baseCf = CFrame.lookAt(pos, pos + forward)
						* CFrame.Angles(0, spin, waddle)
					vis.root.CFrame = baseCf

					for idx = 2, #vis.parts do
						local extra = vis.parts[idx].part
						if extra.Name == "EyeVisor" or extra.Name == "Eyes" then
							extra.CFrame = baseCf * CFrame.new(0, 0.35, -vis.root.Size.Z * 0.45)
						elseif extra.Name == "Crest" then
							extra.CFrame = baseCf * CFrame.new(0, vis.root.Size.Y * 0.55, 0)
						elseif extra.Name == "DimensionalHalo" then
							extra.CFrame = CFrame.new(pos)
								* CFrame.Angles(0, animClock * 2.5, math.pi * 0.5)
						end
					end
				end
			end
		end

		for id, eVis in entityVisuals do
			if not aliveIds[id] then
				eVis.model:Destroy()
				entityVisuals[id] = nil
			end
		end

		-- 4. Sync Player Rig Position, FacingAlongSlice & Invulnerability Blink
		local pStuds = Coordinates.toWorldStuds(p.sliceId, p.s, p.y)
		local basePos = Vector3.new(pStuds.x, pStuds.y, pStuds.z)
		local forward = if p.sliceId.axis == "X"
			then Vector3.new(p.facingDir, 0, 0)
			else Vector3.new(0, 0, p.facingDir)
		local lookCf = CFrame.lookAt(basePos, basePos + forward)

		local blinkHide = p.invulnTimer > 0 and (math.floor(animClock * 18) % 2 == 0)
		local pAlpha = if blinkHide then 0.55 else 0.0
		for _, part in { torso, head, cap, visor, footL, footR } do
			part.Transparency = pAlpha
		end

		local stride = if p.onGround and math.abs(p.vs) > 0.4
			then math.sin(animClock * 16) * 0.65
			else 0
		local jumpStretch = if not p.onGround then math.clamp(p.vy * 0.012, -0.15, 0.2) else 0

		torso.CFrame = lookCf * CFrame.new(0, 2.1 + jumpStretch, 0)
		head.CFrame = lookCf * CFrame.new(0, 4.25 + jumpStretch * 1.3, 0)
		cap.CFrame = lookCf * CFrame.new(0, 5.15 + jumpStretch * 1.4, 0)
		visor.CFrame = lookCf * CFrame.new(0, 4.95 + jumpStretch * 1.4, -1.05)
		footL.CFrame = lookCf * CFrame.new(-0.52, 0.42 + math.max(0, stride * 0.35), -stride)
		footR.CFrame = lookCf * CFrame.new(0.52, 0.42 + math.max(0, -stride * 0.35), stride)

		-- 5. Sync Social Hub & Cross-Slice Multiplayer Peers
		local activePeerIds: { [number]: boolean } = {}
		if peers ~= nil then
			for userId, peer in peers do
				activePeerIds[userId] = true
				local pVis = ensurePeerVisual(peer)
				local peerSlice: SliceId = { axis = peer.axis, index = peer.sliceIndex }
				local peerOpacity = VisibilityController.getSliceOpacity(sim, peerSlice)
				applyOpacityList(pVis.parts, peerOpacity)
				pVis.billboard.Enabled = peerOpacity > 0.35
				if peerOpacity > 0.01 then
					local peerStuds = Coordinates.toWorldStuds(peerSlice, peer.s, peer.y)
					local peerPos = Vector3.new(peerStuds.x, peerStuds.y, peerStuds.z)
					local peerFwd = if peer.axis == "X"
						then Vector3.new(peer.facingDir, 0, 0)
						else Vector3.new(0, 0, peer.facingDir)
					local peerCf = CFrame.lookAt(peerPos, peerPos + peerFwd)
					pVis.torso.CFrame = peerCf * CFrame.new(0, 2.1, 0)
					pVis.head.CFrame = peerCf * CFrame.new(0, 4.25, 0)
					pVis.cap.CFrame = peerCf * CFrame.new(0, 5.15, 0)
				end
			end
		end
		for userId, pVis in peerVisuals do
			if not activePeerIds[userId] then
				pVis.model:Destroy()
				peerVisuals[userId] = nil
			end
		end
	end

	function renderer.destroy(_self: RendererInstance)
		worldFolder:Destroy()
	end

	return renderer :: RendererInstance
end

return SliceRenderer
