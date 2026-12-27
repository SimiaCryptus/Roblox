--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Coordinates = require(ReplicatedStorage.Shared.math.Coordinates)
local EnemyModels = require(script.Parent.EnemyModels)
local Types = require(ReplicatedStorage.Shared.Types)
local VisibilityController = require(script.Parent.VisibilityController)
local WorldSimulation = require(ReplicatedStorage.Shared.sim.WorldSimulation)

type EmergenceTelegraph = Types.EmergenceTelegraph
type EnemyArchetype = Types.EnemyArchetype
type EntityState = Types.EntityState
type IntersectionSpec = Types.IntersectionSpec
type PowerupKind = Types.PowerupKind
type RigVisual = EnemyModels.RigVisual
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

type StaticPowerupEntry = {
	id: string,
	kind: PowerupKind,
	rig: RigVisual,
	basePos: Vector3,
}

type DynamicTileEntry = {
	colS: number,
	rowY: number,
	part: Part,
	initialKind: TileKind,
}

type SpanVisual = {
	key: string,
	sliceId: SliceId,
	spanIndex: number,
	folder: Folder,
	parts: { PartAlphaEntry },
	coins: { CoinEntry },
	powerups: { StaticPowerupEntry },
	dynamicTiles: { DynamicTileEntry },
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
	rig: RigVisual,
}

type DropVisual = {
	id: number,
	kind: PowerupKind,
	rig: RigVisual,
}

type FireballVisual = {
	id: number,
	core: Part,
	glow: Part,
}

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
		return Color3.fromRGB(168, 86, 44)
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

local function computeAvatarFootOffset(character: Model): number
	local hrp = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if hrp == nil or humanoid == nil then
		return 3.0
	end
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		return (2.0 + hrp.Size.Y * 0.5) * character:GetScale()
	end
	return humanoid.HipHeight + hrp.Size.Y * 0.5
end

local function setCharacterLocalTransparency(character: Model, modifier: number)
	local clamped = math.clamp(modifier, 0, 1)
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.LocalTransparencyModifier = clamped
		end
	end
end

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

	local dropsFolder = Instance.new("Folder")
	dropsFolder.Name = "PowerupDrops"
	dropsFolder.Parent = worldFolder

	local fireballsFolder = Instance.new("Folder")
	fireballsFolder.Name = "Fireballs"
	fireballsFolder.Parent = worldFolder

	-- Glowing Powerup Aura Ring positioned around the local player's real Roblox avatar
	local playerAuraRing = makePart(
		"PlayerPowerupAura",
		Vector3.new(0.42, 4.6, 4.6),
		CFrame.new(0, -100, 0) * CFrame.Angles(0, 0, math.pi * 0.5),
		Color3.fromRGB(255, 224, 64),
		Enum.Material.Neon,
		worldFolder
	)
	playerAuraRing.Shape = Enum.PartType.Cylinder
	playerAuraRing.Transparency = 1

	local spanVisuals: { [string]: SpanVisual } = {}
	local flagVisuals: { [string]: FlagVisual } = {}
	local entityVisuals: { [number]: EntityVisual } = {}
	local dropVisuals: { [number]: DropVisual } = {}
	local fireballVisuals: { [number]: FireballVisual } = {}

	local lastAppliedAvatarScale = 1.0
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
		local dynamicTiles: { DynamicTileEntry } = {}
		local coinEntries: { CoinEntry } = {}
		local powerupEntries: { StaticPowerupEntry } = {}

		local palette = if Coordinates.isOriginHubSlice(span.sliceId)
			then COLORS_HUB
			elseif span.sliceId.axis == "X" then COLORS_X
			else COLORS_Z

		-- Greedy horizontal run meshing per rowY (keep Question and Brick individual for bumping/breaking!)
		for rowY = span.minY, span.maxY do
			local col = span.startTile
			while col < span.endTile do
				local kind = sim:getTile(span.sliceId, col, rowY)
				if kind == "Empty" then
					col += 1
				elseif kind == "Question" or kind == "UsedBlock" or kind == "Brick" then
					local color = if kind == "Question"
						then COLOR_QUESTION
						elseif kind == "UsedBlock" then COLOR_USED_BLOCK
						else palette.Brick
					local mat = if kind == "Brick"
						then Enum.Material.Brick
						else Enum.Material.SmoothPlastic
					local p = makePart(
						`D_{col}_{rowY}`,
						sliceBoxSize(span.sliceId, 0.96, 0.96, 0.96),
						sliceCenterCFrame(span.sliceId, col, rowY + 0.5),
						color,
						mat,
						folder
					)
					table.insert(entries, { part = p, baseTransparency = 0 })
					table.insert(dynamicTiles, {
						colS = col,
						rowY = rowY,
						part = p,
						initialKind = kind,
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

		-- Static Powerup Pickups
		for _, marker in span.powerups do
			if not sim.collectedPowerups[marker.id] then
				local studs = Coordinates.toWorldStuds(span.sliceId, marker.s, marker.y)
				local basePos = Vector3.new(studs.x, studs.y, studs.z)
				local rig = EnemyModels.buildPowerup(marker.kind, `Powerup_{marker.id}`, folder)
				table.insert(powerupEntries, {
					id = marker.id,
					kind = marker.kind,
					rig = rig,
					basePos = basePos,
				})
			end
		end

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
			powerups = powerupEntries,
			dynamicTiles = dynamicTiles,
			lastOpacity = -1,
		}
		spanVisuals[span.key] = visual
		return visual
	end

	local renderer = {} :: any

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

				for _, dtile in vis.dynamicTiles do
					local currentKind = sim:getTile(vis.sliceId, dtile.colS, dtile.rowY)
					if currentKind == "UsedBlock" then
						dtile.part.Color = COLOR_USED_BLOCK
					elseif currentKind == "Empty" then
						dtile.part.Transparency = 1
						dtile.part.CastShadow = false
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

				for idx, pwEntry in vis.powerups do
					if sim.collectedPowerups[pwEntry.id] then
						EnemyModels.updateRigPose(
							pwEntry.rig,
							CFrame.new(pwEntry.basePos),
							0,
							animClock,
							false,
							idx
						)
					else
						local bob = math.sin(animClock * 3.6 + idx) * 0.45
						local cf = CFrame.new(pwEntry.basePos + Vector3.new(0, bob, 0))
							* CFrame.Angles(0, animClock * 2.2, 0)
						EnemyModels.updateRigPose(pwEntry.rig, cf, opacity, animClock, false, idx)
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

		-- 3. Sync Rich Hybrid-Roblox Enemy Models
		local aliveIds: { [number]: boolean } = {}
		for _, ent in sim.entities do
			if ent.alive then
				aliveIds[ent.id] = true
				local eVis = entityVisuals[ent.id]
				if eVis ~= nil and eVis.archetype ~= ent.archetype then
					eVis.rig.model:Destroy()
					entityVisuals[ent.id] = nil
					eVis = nil
				end
				if eVis == nil then
					eVis = {
						id = ent.id,
						archetype = ent.archetype,
						rig = EnemyModels.buildEnemy(ent.archetype, ent.id, entitiesFolder),
					}
					entityVisuals[ent.id] = eVis
				end

				local vis = eVis :: EntityVisual
				local sliceOpacity = VisibilityController.getSliceOpacity(sim, ent.sliceId)
				local emergeAlpha = if ent.emergeTimer > 0
					then 0.35 + 0.65 * math.abs(math.sin(animClock * 16))
					else 1.0

				local studs = Coordinates.toWorldStuds(ent.sliceId, ent.s, ent.y)
				local pos = Vector3.new(studs.x, studs.y, studs.z)
				local forward = if ent.sliceId.axis == "X"
					then Vector3.new(ent.dir, 0, 0)
					else Vector3.new(0, 0, ent.dir)
				local spin = if ent.archetype == "Shell" and ent.shellMoving
					then animClock * 18
					else 0
				local rootCf = CFrame.lookAt(pos, pos + forward) * CFrame.Angles(0, spin, 0)
				EnemyModels.updateRigPose(
					vis.rig,
					rootCf,
					sliceOpacity * emergeAlpha,
					animClock,
					math.abs(ent.vs) > 0.2,
					ent.id
				)
			end
		end

		for id, eVis in entityVisuals do
			if not aliveIds[id] then
				eVis.rig.model:Destroy()
				entityVisuals[id] = nil
			end
		end

		-- 3b. Sync Dynamic PowerupDrops (from Interdimensional Enemies & Question Blocks)
		local activeDropIds: { [number]: boolean } = {}
		for _, drop in sim.powerupDrops do
			activeDropIds[drop.id] = true
			local dVis = dropVisuals[drop.id]
			if dVis == nil then
				dVis = {
					id = drop.id,
					kind = drop.kind,
					rig = EnemyModels.buildPowerup(drop.kind, `Drop_{drop.id}`, dropsFolder),
				}
				dropVisuals[drop.id] = dVis
			end
			local sliceOpacity = VisibilityController.getSliceOpacity(sim, drop.sliceId)
			local studs = Coordinates.toWorldStuds(drop.sliceId, drop.s, drop.y + 0.55)
			local bob = math.sin(animClock * 5.0 + drop.id) * 0.3
			local cf = CFrame.new(studs.x, studs.y + bob, studs.z)
				* CFrame.Angles(0, animClock * 3.0, 0)
			EnemyModels.updateRigPose(
				(dVis :: DropVisual).rig,
				cf,
				sliceOpacity,
				animClock,
				false,
				drop.id
			)
		end
		for id, dVis in dropVisuals do
			if not activeDropIds[id] then
				dVis.rig.model:Destroy()
				dropVisuals[id] = nil
			end
		end

		-- 3c. Sync Active Bouncing Fireball Projectiles
		local activeFbIds: { [number]: boolean } = {}
		for _, fb in sim.fireballs do
			if fb.alive then
				activeFbIds[fb.id] = true
				local fVis = fireballVisuals[fb.id]
				if fVis == nil then
					local core = makePart(
						`FireCore_{fb.id}`,
						Vector3.new(1.5, 1.5, 1.5),
						CFrame.new(0, 0, 0),
						Color3.fromRGB(255, 232, 92),
						Enum.Material.Neon,
						fireballsFolder
					)
					core.Shape = Enum.PartType.Ball
					local glow = makePart(
						`FireGlow_{fb.id}`,
						Vector3.new(2.1, 2.1, 2.1),
						CFrame.new(0, 0, 0),
						Color3.fromRGB(255, 86, 28),
						Enum.Material.Neon,
						fireballsFolder
					)
					fVis = { id = fb.id, core = core, glow = glow }
					fireballVisuals[fb.id] = fVis
				end
				local vis = fVis :: FireballVisual
				local sliceOpacity = VisibilityController.getSliceOpacity(sim, fb.sliceId)
				local studs = Coordinates.toWorldStuds(fb.sliceId, fb.s, fb.y + 0.25)
				local cf = CFrame.new(studs.x, studs.y, studs.z)
					* CFrame.Angles(animClock * 16, animClock * 14, 0)
				vis.core.CFrame = cf
				vis.glow.CFrame = cf
				vis.core.Transparency = 1 - sliceOpacity
				vis.glow.Transparency = 1 - 0.55 * sliceOpacity
			end
		end
		for id, fVis in fireballVisuals do
			if not activeFbIds[id] then
				fVis.core:Destroy()
				fVis.glow:Destroy()
				fireballVisuals[id] = nil
			end
		end

		-- 4. Sync Local Player's REAL Default Roblox Avatar (+ BigSize scale & Powerup Auras!)
		local pStuds = Coordinates.toWorldStuds(p.sliceId, p.s, p.y)
		local basePos = Vector3.new(pStuds.x, pStuds.y, pStuds.z)
		local forward = if p.sliceId.axis == "X"
			then Vector3.new(p.facingDir, 0, 0)
			else Vector3.new(0, 0, p.facingDir)

		local localPlayer = Players.LocalPlayer
		local character = if localPlayer ~= nil then localPlayer.Character else nil
		if character ~= nil then
			local desiredScale = if p.powerups.isBig then 1.55 else 1.0
			if math.abs(desiredScale - lastAppliedAvatarScale) > 0.02 then
				lastAppliedAvatarScale = desiredScale
				pcall(function()
					character:ScaleTo(desiredScale)
				end)
			end

			local footOffset = computeAvatarFootOffset(character)
			local leanAngle = math.clamp(math.abs(p.vs) * 0.014, 0, 0.24)
			local runBob = if p.onGround and math.abs(p.vs) > 0.5
				then math.abs(math.sin(animClock * 15)) * 0.32
				else 0
			local pivotPos = basePos + Vector3.new(0, footOffset + runBob, 0)
			local avatarCf = CFrame.lookAt(pivotPos, pivotPos + forward)
				* CFrame.Angles(-leanAngle, 0, 0)
			character:PivotTo(avatarCf)

			local blinkHide = p.invulnTimer > 0
				and p.powerups.invincibleTimer <= 0
				and (math.floor(animClock * 18) % 2 == 0)
			setCharacterLocalTransparency(character, if blinkHide then 0.65 else 0)
		end

		-- Powerup Aura Ring around player avatar
		local pw = p.powerups
		if pw.invincibleTimer > 0 then
			local hue = (animClock * 1.8) % 1
			playerAuraRing.Color = Color3.fromHSV(hue, 0.9, 1)
			playerAuraRing.Transparency = 0.2
			playerAuraRing.CFrame = CFrame.new(basePos + Vector3.new(0, 1.5, 0))
				* CFrame.Angles(0, animClock * 4, math.pi * 0.5)
		elseif pw.fireballTimer > 0 then
			playerAuraRing.Color = Color3.fromRGB(255, 96, 36)
			playerAuraRing.Transparency = 0.35
			playerAuraRing.CFrame = CFrame.new(basePos + Vector3.new(0, 0.4, 0))
				* CFrame.Angles(0, animClock * 3, math.pi * 0.5)
		elseif pw.superSpeedTimer > 0 then
			playerAuraRing.Color = Color3.fromRGB(255, 236, 56)
			playerAuraRing.Transparency = 0.35
			playerAuraRing.CFrame = CFrame.new(basePos + Vector3.new(0, 0.4, 0))
				* CFrame.Angles(0, animClock * 5, math.pi * 0.5)
		elseif pw.multiJumpTimer > 0 then
			playerAuraRing.Color = Color3.fromRGB(98, 240, 255)
			playerAuraRing.Transparency = 0.35
			playerAuraRing.CFrame = CFrame.new(basePos + Vector3.new(0, 0.4, 0))
				* CFrame.Angles(0, animClock * 2.5, math.pi * 0.5)
		else
			playerAuraRing.Transparency = 1
		end

		-- 5. Sync Social Hub & Cross-Slice Multiplayer Peers' Real Default Roblox Avatars
		if peers ~= nil then
			for userId, peer in peers do
				local peerPlayer = Players:GetPlayerByUserId(userId)
				local peerChar = if peerPlayer ~= nil then peerPlayer.Character else nil
				if peerChar ~= nil then
					local peerSlice: SliceId = { axis = peer.axis, index = peer.sliceIndex }
					local peerOpacity = VisibilityController.getSliceOpacity(sim, peerSlice)
					setCharacterLocalTransparency(peerChar, 1 - peerOpacity)
					if peerOpacity > 0.01 then
						local peerStuds = Coordinates.toWorldStuds(peerSlice, peer.s, peer.y)
						local peerFootOffset = computeAvatarFootOffset(peerChar)
						local peerPos =
							Vector3.new(peerStuds.x, peerStuds.y + peerFootOffset, peerStuds.z)
						local peerFwd = if peer.axis == "X"
							then Vector3.new(peer.facingDir, 0, 0)
							else Vector3.new(0, 0, peer.facingDir)
						peerChar:PivotTo(CFrame.lookAt(peerPos, peerPos + peerFwd))
					end
				end
			end
		end
	end

	function renderer.destroy(_self: RendererInstance)
		worldFolder:Destroy()
	end

	return renderer :: RendererInstance
end

return SliceRenderer
