--!strict

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CityLayout = require(ReplicatedStorage.Shared.Simulation.CityLayout)
local TreeSDF = require(ReplicatedStorage.Shared.Simulation.TreeSDF)
local WindField = require(ReplicatedStorage.Shared.Simulation.WindField)
local WorldConfig = require(ReplicatedStorage.Shared.Config.WorldConfig)

export type WindVolume = WindField.WindVolume
export type DistrictId = WorldConfig.DistrictId

export type PartProps = {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	reflectance: number?,
	canCollide: boolean?,
	castShadow: boolean?,
	anchored: boolean?,
	shape: Enum.PartType?,
	parent: Instance,
	collisionGroup: string?,
	attributes: { [string]: any }?,
}

local CityModels = {}

function CityModels.makePart(props: PartProps): Part
	local part = Instance.new("Part")
	part.Name = props.name
	part.Size = props.size
	part.CFrame = props.cframe
	part.Color = props.color
	part.Material = props.material or Enum.Material.SmoothPlastic
	part.Transparency = props.transparency or 0
	part.Reflectance = props.reflectance or 0
	part.CanCollide = if props.canCollide ~= nil then props.canCollide else true
	part.Anchored = if props.anchored ~= nil then props.anchored else true
	if props.castShadow ~= nil then
		part.CastShadow = props.castShadow
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.shape then
		part.Shape = props.shape
	end
	if props.collisionGroup then
		part.CollisionGroup = props.collisionGroup
	end
	if props.attributes then
		for k, v in props.attributes do
			part:SetAttribute(k, v)
		end
		if props.attributes.ContainerKind ~= nil then
			CollectionService:AddTag(part, "LootContainer")
		end
	end
	part.Parent = props.parent
	return part
end

function CityModels.makeWedge(props: PartProps): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = props.name
	wedge.Size = props.size
	wedge.CFrame = props.cframe
	wedge.Color = props.color
	wedge.Material = props.material or Enum.Material.SmoothPlastic
	wedge.Transparency = props.transparency or 0
	wedge.Reflectance = props.reflectance or 0
	wedge.CanCollide = if props.canCollide ~= nil then props.canCollide else true
	wedge.Anchored = if props.anchored ~= nil then props.anchored else true
	if props.castShadow ~= nil then
		wedge.CastShadow = props.castShadow
	end
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	if props.collisionGroup then
		wedge.CollisionGroup = props.collisionGroup
	end
	if props.attributes then
		for k, v in props.attributes do
			wedge:SetAttribute(k, v)
		end
	end
	wedge.Parent = props.parent
	return wedge
end

-- Roblox Cylinder axis is local X; rotating 90 deg on Z aligns height with world/local Y.
function CityModels.makeVerticalCylinder(
	name: string,
	baseCF: CFrame,
	height: number,
	diameter: number,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	extra: {
		transparency: number?,
		reflectance: number?,
		canCollide: boolean?,
		collisionGroup: string?,
		attributes: { [string]: any }?,
	}?
): Part
	return CityModels.makePart({
		name = name,
		size = Vector3.new(height, diameter, diameter),
		cframe = baseCF * CFrame.Angles(0, 0, math.rad(90)),
		color = color,
		material = material,
		transparency = if extra then extra.transparency else nil,
		reflectance = if extra then extra.reflectance else nil,
		canCollide = if extra then extra.canCollide else nil,
		collisionGroup = if extra then extra.collisionGroup else nil,
		attributes = if extra then extra.attributes else nil,
		shape = Enum.PartType.Cylinder,
		parent = parent,
	})
end

-- Creates a cylinder spanning between world points a and b.
function CityModels.makeSpanCylinder(
	name: string,
	a: Vector3,
	b: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	extra: {
		canCollide: boolean?,
		collisionGroup: string?,
		attributes: { [string]: any }?,
	}?
): Part
	local delta = b - a
	local len = delta.Magnitude
	local mid = (a + b) * 0.5
	local look = CFrame.lookAt(mid, b)
	return CityModels.makePart({
		name = name,
		size = Vector3.new(len, diameter, diameter),
		cframe = look * CFrame.Angles(0, math.rad(90), 0),
		color = color,
		material = material,
		canCollide = if extra then extra.canCollide else nil,
		collisionGroup = if extra then extra.collisionGroup else nil,
		attributes = if extra then extra.attributes else nil,
		shape = Enum.PartType.Cylinder,
		parent = parent,
	})
end

function CityModels.addSignSurface(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	textColor: Color3,
	bgColor: Color3,
	bgTransparency: number
)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0.25
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = bgColor
	label.BackgroundTransparency = bgTransparency
	label.Text = text
	label.TextColor3 = textColor
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = gui

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.PaddingTop = UDim.new(0.12, 0)
	pad.PaddingBottom = UDim.new(0.12, 0)
	pad.Parent = label
end

-- ============================================================================
-- 1. CINEMATIC GOLDEN-HOUR LIGHTING
-- ============================================================================
function CityModels.setupGoldenHourLighting()
	Lighting.ClockTime = 16.4
	Lighting.GeographicLatitude = 40.7
	Lighting.Brightness = 2.6
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.2
	Lighting.Ambient = Color3.fromRGB(68, 62, 78)
	Lighting.OutdoorAmbient = Color3.fromRGB(134, 112, 96)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 214, 166)
	Lighting.ColorShift_Bottom = Color3.fromRGB(82, 76, 96)
	Lighting.EnvironmentDiffuseScale = 0.85
	Lighting.EnvironmentSpecularScale = 0.9

	for _, child in Lighting:GetChildren() do
		if string.sub(child.Name, 1, 13) == "CityLighting_" then
			child:Destroy()
		end
	end

	local sky = Instance.new("Sky")
	sky.Name = "CityLighting_Sky"
	sky.SunAngularSize = 15
	sky.CelestialBodiesShown = true
	sky.Parent = Lighting

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "CityLighting_Atmosphere"
	atmosphere.Density = 0.27
	atmosphere.Offset = 0.12
	atmosphere.Color = Color3.fromRGB(248, 210, 174)
	atmosphere.Decay = Color3.fromRGB(168, 126, 108)
	atmosphere.Glare = 0.35
	atmosphere.Haze = 1.45
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "CityLighting_Bloom"
	bloom.Intensity = 0.45
	bloom.Size = 24
	bloom.Threshold = 1.15
	bloom.Parent = Lighting

	local sunRays = Instance.new("SunRaysEffect")
	sunRays.Name = "CityLighting_SunRays"
	sunRays.Intensity = 0.12
	sunRays.Spread = 0.65
	sunRays.Parent = Lighting

	local colorGrade = Instance.new("ColorCorrectionEffect")
	colorGrade.Name = "CityLighting_ColorGrade"
	colorGrade.Brightness = 0.02
	colorGrade.Contrast = 0.08
	colorGrade.Saturation = 0.12
	colorGrade.TintColor = Color3.fromRGB(255, 246, 236)
	colorGrade.Parent = Lighting
end

-- Helper to attach hidden-until-Tier-4 metallic anti-bird spikes on a perch ledge
local function addDeterrentSpikeStrip(
	parent: Instance,
	name: string,
	ledgeCF: CFrame,
	lengthX: number,
	depthZ: number,
	district: DistrictId,
	deterrentList: { BasePart }
)
	-- Invisible/togglable primary spike barrier + metallic base rail
	local spikeCollider = CityModels.makePart({
		name = name,
		size = Vector3.new(lengthX, 1.4, depthZ),
		cframe = ledgeCF * CFrame.new(0, 1.1, 0),
		color = Color3.fromRGB(186, 194, 202),
		material = Enum.Material.Metal,
		transparency = 1,
		canCollide = false,
		parent = parent,
		attributes = {
			DeterrentSpikes = true,
			District = district,
		},
	})
	table.insert(deterrentList, spikeCollider)

	-- Sculpted V-shaped stainless steel spike prongs along the strip
	local clusterCount = math.clamp(math.floor(lengthX / 8), 3, 9)
	local step = lengthX / (clusterCount + 1)
	for c = 1, clusterCount do
		local xOff = -lengthX * 0.5 + c * step
		for _, tiltDeg in { -24, 24 } do
			local prong = CityModels.makePart({
				name = `{name}_Prong_{c}`,
				size = Vector3.new(0.25, 1.9, 0.25),
				cframe = ledgeCF
					* CFrame.new(xOff, 1.25, 0)
					* CFrame.Angles(math.rad(tiltDeg), 0, 0),
				color = Color3.fromRGB(212, 218, 226),
				material = Enum.Material.Metal,
				reflectance = 0.35,
				transparency = 1,
				canCollide = false,
				parent = parent,
				attributes = {
					DeterrentSpikes = true,
					District = district,
				},
			})
			table.insert(deterrentList, prong)
		end
	end
end

-- ============================================================================
-- 2. RICH 10X URBAN ARCHITECTURE (Buildings, Water Towers, HVAC, Fire Escapes)
-- ============================================================================
local function buildRooftopWaterTower(parent: Instance, basePos: Vector3, district: DistrictId)
	local wtFolder = Instance.new("Folder")
	wtFolder.Name = "WaterTower"
	wtFolder.Parent = parent

	local legHeight = 11
	local legSpan = 4.6
	local steelColor = Color3.fromRGB(56, 60, 66)

	for _, lx in { -legSpan, legSpan } do
		for _, lz in { -legSpan, legSpan } do
			local foot = basePos + Vector3.new(lx * 1.2, 0, lz * 1.2)
			local top = basePos + Vector3.new(lx * 0.85, legHeight, lz * 0.85)
			CityModels.makeSpanCylinder(
				"TrestleLeg",
				foot,
				top,
				0.9,
				steelColor,
				Enum.Material.Metal,
				wtFolder,
				{
					attributes = {
						Climbable = true,
						SurfaceKind = "Branch",
						District = district,
					},
				}
			)
		end
	end

	-- Cross-brace ring & wooden tank platform
	CityModels.makeVerticalCylinder(
		"TowerDeck",
		CFrame.new(basePos + Vector3.new(0, legHeight + 0.5, 0)),
		1.0,
		13.5,
		Color3.fromRGB(102, 76, 54),
		Enum.Material.WoodPlanks,
		wtFolder,
		{
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
				NestSpot = true,
			},
		}
	)

	-- Wooden stave barrel
	local barrelY = legHeight + 8.0
	CityModels.makeVerticalCylinder(
		"TankBarrel",
		CFrame.new(basePos + Vector3.new(0, barrelY, 0)),
		14.0,
		12.0,
		Color3.fromRGB(128, 92, 62),
		Enum.Material.WoodPlanks,
		wtFolder,
		{
			attributes = {
				Climbable = true,
				SurfaceKind = "Ledge",
				District = district,
			},
		}
	)

	-- Iron tension hoops around barrel
	for _, hOff in { -4.8, -1.5, 1.8, 5.0 } do
		CityModels.makeVerticalCylinder(
			"IronHoop",
			CFrame.new(basePos + Vector3.new(0, barrelY + hOff, 0)),
			0.45,
			12.35,
			Color3.fromRGB(42, 44, 48),
			Enum.Material.Metal,
			wtFolder,
			nil
		)
	end

	-- Tiered conical shingle roof + finial spire
	local coneBaseY = legHeight + 15.2
	local coneTiers = {
		{ h = 1.4, d = 13.4 },
		{ h = 1.4, d = 10.6 },
		{ h = 1.3, d = 7.6 },
		{ h = 1.2, d = 4.6 },
		{ h = 1.0, d = 2.0 },
	}
	local curY = coneBaseY
	for idx, tier in coneTiers do
		CityModels.makeVerticalCylinder(
			`ConeRoof_{idx}`,
			CFrame.new(basePos + Vector3.new(0, curY + tier.h * 0.5, 0)),
			tier.h,
			tier.d,
			Color3.fromRGB(68, 76, 82),
			Enum.Material.Slate,
			wtFolder,
			{
				attributes = {
					SurfaceKind = "Ledge",
					District = district,
					NestSpot = idx == 1,
				},
			}
		)
		curY += tier.h * 0.88
	end

	CityModels.makePart({
		name = "TowerFinial",
		size = Vector3.new(0.5, 3.2, 0.5),
		cframe = CFrame.new(basePos + Vector3.new(0, curY + 1.4, 0)),
		color = Color3.fromRGB(178, 144, 78),
		material = Enum.Material.Metal,
		parent = wtFolder,
		attributes = {
			SurfaceKind = "Branch",
			District = district,
		},
	})
end

local function buildDetailedHVAC(
	parent: Instance,
	buildingName: string,
	hvacBasePos: Vector3,
	district: DistrictId,
	windVolumes: { WindVolume }
)
	local hvacFolder = Instance.new("Folder")
	hvacFolder.Name = "HVACAssembly"
	hvacFolder.Parent = parent

	-- Concrete equipment curb
	CityModels.makePart({
		name = "HVACCurb",
		size = Vector3.new(14.5, 1.2, 14.5),
		cframe = CFrame.new(hvacBasePos + Vector3.new(0, 0.6, 0)),
		color = Color3.fromRGB(112, 114, 118),
		material = Enum.Material.Concrete,
		parent = hvacFolder,
	})

	-- Sheet-metal casing
	local hvacCenter = hvacBasePos + Vector3.new(0, 4.4, 0)
	local casing = CityModels.makePart({
		name = "HVACUnit",
		size = Vector3.new(13, 6.4, 13),
		cframe = CFrame.new(hvacCenter),
		color = Color3.fromRGB(138, 146, 154),
		material = Enum.Material.Metal,
		parent = hvacFolder,
		attributes = {
			SurfaceKind = "Ledge",
			District = district,
		},
	})

	-- Louvered intake vents on front & back faces
	for _, zSide in { -6.55, 6.55 } do
		for slot = 1, 4 do
			CityModels.makePart({
				name = "HVACLouver",
				size = Vector3.new(10.2, 0.45, 0.3),
				cframe = CFrame.new(hvacCenter + Vector3.new(0, -2.0 + slot * 1.0, zSide)),
				color = Color3.fromRGB(54, 58, 64),
				material = Enum.Material.Metal,
				canCollide = false,
				parent = hvacFolder,
			})
		end
	end

	-- Cylindrical fan cowling & dark fan hub/blades
	local cowlCenter = hvacBasePos + Vector3.new(0, 8.2, 0)
	local cowling = CityModels.makeVerticalCylinder(
		"FanCowling",
		CFrame.new(cowlCenter),
		1.6,
		9.2,
		Color3.fromRGB(116, 124, 132),
		Enum.Material.Metal,
		hvacFolder,
		{
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
			},
		}
	)

	CityModels.makeVerticalCylinder(
		"FanWell",
		CFrame.new(cowlCenter + Vector3.new(0, 0.55, 0)),
		0.6,
		7.8,
		Color3.fromRGB(28, 30, 34),
		Enum.Material.Metal,
		hvacFolder,
		{ canCollide = false }
	)

	for bladeIdx = 1, 4 do
		CityModels.makePart({
			name = `FanBlade_{bladeIdx}`,
			size = Vector3.new(7.2, 0.18, 1.1),
			cframe = CFrame.new(cowlCenter + Vector3.new(0, 0.88, 0))
				* CFrame.Angles(math.rad(14), math.rad((bladeIdx - 1) * 45), 0),
			color = Color3.fromRGB(48, 52, 58),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = hvacFolder,
		})
	end

	-- Coolant ductwork pipes running into roof deck
	CityModels.makePart({
		name = "HVACDuctHorizontal",
		size = Vector3.new(2.2, 2.2, 7.5),
		cframe = CFrame.new(hvacBasePos + Vector3.new(5.5, 3.6, -7.8)),
		color = Color3.fromRGB(154, 160, 168),
		material = Enum.Material.Metal,
		parent = hvacFolder,
		attributes = { SurfaceKind = "Ledge", District = district },
	})
	CityModels.makePart({
		name = "HVACDuctDrop",
		size = Vector3.new(2.2, 3.8, 2.2),
		cframe = CFrame.new(hvacBasePos + Vector3.new(5.5, 1.9, -10.8)),
		color = Color3.fromRGB(154, 160, 168),
		material = Enum.Material.Metal,
		parent = hvacFolder,
	})

	-- Thermal updraft particles
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(238, 246, 255))
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.82),
		NumberSequenceKeypoint.new(0.45, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 3.2),
		NumberSequenceKeypoint.new(1, 9.5),
	})
	emitter.Speed = NumberRange.new(25, 36)
	emitter.Lifetime = NumberRange.new(2.2, 3.5)
	emitter.Rate = 10
	emitter.SpreadAngle = Vector2.new(8, 8)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Parent = cowling

	-- Preserve thermal wind volume centered over the HVAC unit
	local thermalOrigin = casing.Position
	table.insert(windVolumes, {
		id = `{buildingName}_Thermal`,
		kind = "Thermal" :: WindField.WindVolumeKind,
		center = { x = thermalOrigin.X, y = thermalOrigin.Y + 42, z = thermalOrigin.Z },
		halfSize = { x = 22, y = 44, z = 22 },
		windVector = { x = 0, y = 26, z = 0 },
	})
end

export type BuildingOptions = {
	parent: Instance,
	name: string,
	pos: Vector3,
	size: Vector3,
	color: Color3,
	trimColor: Color3?,
	district: DistrictId,
	frontDir: "+Z" | "-Z" | "+X" | "-X",
	ledgeDepth: number?,
	hasWaterTower: boolean?,
	hasFireEscape: boolean?,
	hasThermal: boolean,
	windVolumes: { WindVolume },
	deterrentList: { BasePart },
}

function CityModels.buildBuilding(opts: BuildingOptions)
	local folder = Instance.new("Folder")
	folder.Name = opts.name
	folder.Parent = opts.parent

	local pos = opts.pos
	local size = opts.size
	local district = opts.district
	local stoneColor = opts.trimColor or Color3.fromRGB(178, 170, 158)
	local darkStone = Color3.fromRGB(108, 104, 98)
	local ironColor = Color3.fromRGB(40, 44, 48)
	local plinthH = 15

	-- 1. Ground-floor rusticated stone plinth
	CityModels.makePart({
		name = "StonePlinth",
		size = Vector3.new(size.X + 1.2, plinthH, size.Z + 1.2),
		cframe = CFrame.new(pos + Vector3.new(0, plinthH * 0.5, 0)),
		color = darkStone,
		material = Enum.Material.Slate,
		parent = folder,
		attributes = {
			Climbable = true,
			SurfaceKind = "Ledge",
			District = district,
		},
	})

	-- Stone water-table cornice above plinth
	CityModels.makePart({
		name = "PlinthCornice",
		size = Vector3.new(size.X + 2.6, 1.8, size.Z + 2.6),
		cframe = CFrame.new(pos + Vector3.new(0, plinthH + 0.6, 0)),
		color = stoneColor,
		material = Enum.Material.Concrete,
		parent = folder,
		attributes = {
			SurfaceKind = "Ledge",
			Climbable = true,
			District = district,
		},
	})

	-- 2. Main climbable brick facade shaft
	local upperH = size.Y - plinthH
	CityModels.makePart({
		name = "Body",
		size = Vector3.new(size.X, upperH, size.Z),
		cframe = CFrame.new(pos + Vector3.new(0, plinthH + upperH * 0.5, 0)),
		color = opts.color,
		material = Enum.Material.Brick,
		parent = folder,
		attributes = {
			Climbable = true,
			SurfaceKind = "Ledge",
			District = district,
		},
	})

	-- Corner stone quoins / vertical brick pilasters
	local pilasterColor = Color3.new(
		math.clamp(opts.color.R * 0.86, 0, 1),
		math.clamp(opts.color.G * 0.86, 0, 1),
		math.clamp(opts.color.B * 0.86, 0, 1)
	)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			CityModels.makePart({
				name = "CornerPilaster",
				size = Vector3.new(3.2, size.Y, 3.2),
				cframe = CFrame.new(
					pos.X + sx * (size.X * 0.5 - 1.0),
					pos.Y + size.Y * 0.5,
					pos.Z + sz * (size.Z * 0.5 - 1.0)
				),
				color = pilasterColor,
				material = Enum.Material.Brick,
				parent = folder,
				attributes = {
					Climbable = true,
					SurfaceKind = "Ledge",
					District = district,
				},
			})
		end
	end

	-- Horizontal floor belt courses + crown cornice
	for floor = 1, 3 do
		local bandY = pos.Y + floor * (size.Y / 4) - 0.8
		CityModels.makePart({
			name = `BeltCourse_{floor}`,
			size = Vector3.new(size.X + 1.4, 1.1, size.Z + 1.4),
			cframe = CFrame.new(pos.X, bandY, pos.Z),
			color = stoneColor,
			material = Enum.Material.Concrete,
			parent = folder,
			attributes = {
				SurfaceKind = "Ledge",
				Climbable = true,
				District = district,
			},
		})
	end

	CityModels.makePart({
		name = "CrownCornice",
		size = Vector3.new(size.X + 4.2, 2.4, size.Z + 4.2),
		cframe = CFrame.new(pos + Vector3.new(0, size.Y - 0.6, 0)),
		color = stoneColor,
		material = Enum.Material.Concrete,
		parent = folder,
		attributes = {
			SurfaceKind = "Ledge",
			District = district,
			NestSpot = true,
		},
	})

	-- 3. Broad rooftop deck + perimeter parapet walls
	CityModels.makePart({
		name = "RoofDeck",
		size = Vector3.new(size.X + 2, 2, size.Z + 2),
		cframe = CFrame.new(pos + Vector3.new(0, size.Y + 1, 0)),
		color = Color3.fromRGB(74, 78, 84),
		material = Enum.Material.Concrete,
		parent = folder,
		attributes = {
			SurfaceKind = "Ground",
			District = district,
		},
	})

	local roofTopY = pos.Y + size.Y + 2
	local parapetH = 2.8
	for _, zSide in { -1, 1 } do
		CityModels.makePart({
			name = "RoofParapetZ",
			size = Vector3.new(size.X + 2.4, parapetH, 1.8),
			cframe = CFrame.new(
				pos.X,
				roofTopY + parapetH * 0.5,
				pos.Z + zSide * (size.Z * 0.5 + 0.3)
			),
			color = opts.color,
			material = Enum.Material.Brick,
			parent = folder,
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
				NestSpot = true,
			},
		})
	end
	for _, xSide in { -1, 1 } do
		CityModels.makePart({
			name = "RoofParapetX",
			size = Vector3.new(1.8, parapetH, size.Z - 1.2),
			cframe = CFrame.new(
				pos.X + xSide * (size.X * 0.5 + 0.3),
				roofTopY + parapetH * 0.5,
				pos.Z
			),
			color = opts.color,
			material = Enum.Material.Brick,
			parent = folder,
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
				NestSpot = true,
			},
		})
	end

	-- 4. Determine primary facade orientation frame
	local faceYaw = 0
	local faceWidth = size.X
	local faceHalfDepth = size.Z * 0.5
	if opts.frontDir == "-Z" then
		faceYaw = 180
		faceWidth = size.X
		faceHalfDepth = size.Z * 0.5
	elseif opts.frontDir == "+X" then
		faceYaw = 90
		faceWidth = size.Z
		faceHalfDepth = size.X * 0.5
	elseif opts.frontDir == "-X" then
		faceYaw = -90
		faceWidth = size.Z
		faceHalfDepth = size.X * 0.5
	end
	local frontFaceCF = CFrame.new(pos.X, pos.Y, pos.Z)
		* CFrame.Angles(0, math.rad(faceYaw), 0)
		* CFrame.new(0, 0, faceHalfDepth)

	-- Warm ground-floor lobby entrance portal on primary facade
	CityModels.makePart({
		name = "EntryArchSurround",
		size = Vector3.new(16, 13, 1.8),
		cframe = frontFaceCF * CFrame.new(0, 6.5, 0.9),
		color = stoneColor,
		material = Enum.Material.Concrete,
		parent = folder,
		attributes = { SurfaceKind = "Ledge", District = district },
	})
	CityModels.makePart({
		name = "EntryLobbyGlass",
		size = Vector3.new(11, 10.5, 0.6),
		cframe = frontFaceCF * CFrame.new(0, 5.25, 1.2),
		color = Color3.fromRGB(244, 206, 146),
		material = Enum.Material.Glass,
		transparency = 0.35,
		reflectance = 0.35,
		collisionGroup = "GlassPane",
		parent = folder,
		attributes = {
			IsGlass = true,
			TargetKind = "CleanWindow",
			District = district,
		},
	})

	-- 5. Upper-story framed windows, sills, lintels, mullions & deterrent spikes
	local ledgeDepth = opts.ledgeDepth or 2.6
	local bayCount = math.clamp(math.floor(faceWidth / 24), 2, 5)
	local usableSpan = faceWidth * 0.82
	local bayStep = usableSpan / bayCount
	local paneW = bayStep * 0.72

	for floor = 1, 3 do
		local ledgeY = floor * (size.Y / 4)
		local ledge = CityModels.makePart({
			name = `WindowLedge_{floor}`,
			size = Vector3.new(usableSpan + 2, 1.2, ledgeDepth),
			cframe = frontFaceCF * CFrame.new(0, ledgeY, ledgeDepth * 0.5),
			color = stoneColor,
			material = Enum.Material.Concrete,
			parent = folder,
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
				NestSpot = true,
			},
		})

		addDeterrentSpikeStrip(
			folder,
			`DeterrentSpikes_{floor}`,
			ledge.CFrame,
			ledge.Size.X - 1.0,
			math.min(2.0, ledgeDepth * 0.8),
			district,
			opts.deterrentList
		)

		for bay = 1, bayCount do
			local bx = -usableSpan * 0.5 + (bay - 0.5) * bayStep
			-- Dark window recess backing
			CityModels.makePart({
				name = `WindowBacking_{floor}_{bay}`,
				size = Vector3.new(paneW, 12.2, 0.3),
				cframe = frontFaceCF * CFrame.new(bx, ledgeY + 6.8, 0.15),
				color = if (floor + bay) % 3 == 0
					then Color3.fromRGB(168, 136, 92)
					else Color3.fromRGB(36, 44, 56),
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = folder,
			})

			-- Reflective glass window pane
			CityModels.makePart({
				name = `FacadeWindow_{floor}_{bay}`,
				size = Vector3.new(paneW - 0.6, 11.6, 0.5),
				cframe = frontFaceCF * CFrame.new(bx, ledgeY + 6.8, 0.45),
				color = Color3.fromRGB(172, 214, 238),
				material = Enum.Material.Glass,
				transparency = 0.45,
				reflectance = 0.48,
				collisionGroup = "GlassPane",
				parent = folder,
				attributes = {
					IsGlass = true,
					TargetKind = "CleanWindow",
					District = district,
				},
			})

			-- Center sash mullion + decorative stone lintel header
			CityModels.makePart({
				name = "WindowMullion",
				size = Vector3.new(paneW - 0.6, 0.45, 0.65),
				cframe = frontFaceCF * CFrame.new(bx, ledgeY + 6.8, 0.55),
				color = Color3.fromRGB(224, 220, 212),
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = folder,
			})
			CityModels.makePart({
				name = "WindowLintel",
				size = Vector3.new(paneW + 1.4, 1.3, 1.1),
				cframe = frontFaceCF * CFrame.new(bx, ledgeY + 13.2, 0.55),
				color = stoneColor,
				material = Enum.Material.Concrete,
				parent = folder,
				attributes = { SurfaceKind = "Ledge", District = district },
			})
		end

		-- Wrought-iron fire-escape balcony & climbable diagonal stair flights
		if opts.hasFireEscape then
			local balcW = math.min(22, usableSpan * 0.42)
			local balcZ = 4.2
			local balcCF = frontFaceCF * CFrame.new(usableSpan * 0.2, ledgeY - 0.2, balcZ * 0.5)
			CityModels.makePart({
				name = `FireEscapeDeck_{floor}`,
				size = Vector3.new(balcW, 0.55, balcZ),
				cframe = balcCF,
				color = ironColor,
				material = Enum.Material.DiamondPlate,
				parent = folder,
				attributes = {
					SurfaceKind = "Ledge",
					Climbable = true,
					District = district,
					NestSpot = true,
				},
			})
			-- Front & side wrought-iron railings (great bird perches!)
			CityModels.makePart({
				name = `FireEscapeRail_{floor}`,
				size = Vector3.new(balcW, 0.45, 0.45),
				cframe = balcCF * CFrame.new(0, 3.0, balcZ * 0.5 - 0.2),
				color = ironColor,
				material = Enum.Material.Metal,
				parent = folder,
				attributes = {
					SurfaceKind = "Branch",
					Climbable = true,
					District = district,
				},
			})
			for postIdx = -2, 2 do
				CityModels.makePart({
					name = "BalconyBaluster",
					size = Vector3.new(0.3, 3.0, 0.3),
					cframe = balcCF * CFrame.new(postIdx * (balcW * 0.22), 1.5, balcZ * 0.5 - 0.2),
					color = ironColor,
					material = Enum.Material.Metal,
					canCollide = false,
					parent = folder,
				})
			end
			if floor < 3 then
				local nextY = (floor + 1) * (size.Y / 4)
				local stairA = (frontFaceCF * CFrame.new(
					usableSpan * 0.2 - balcW * 0.35,
					ledgeY,
					balcZ * 0.65
				)).Position
				local stairB = (frontFaceCF * CFrame.new(
					usableSpan * 0.2 + balcW * 0.35,
					nextY,
					balcZ * 0.65
				)).Position
				CityModels.makeSpanCylinder(
					`FireEscapeLadder_{floor}`,
					stairA,
					stairB,
					1.1,
					ironColor,
					Enum.Material.Metal,
					folder,
					{
						attributes = {
							Climbable = true,
							SurfaceKind = "Branch",
							District = district,
						},
					}
				)
			end
		end
	end

	-- 6. Secondary facade windows on opposite/side wall so 360-degree skyline feels alive
	local sideFaceCF = CFrame.new(pos.X, pos.Y, pos.Z)
		* CFrame.Angles(0, math.rad(faceYaw + 90), 0)
		* CFrame.new(0, 0, if faceYaw == 0 or faceYaw == 180 then size.X * 0.5 else size.Z * 0.5)
	local sideWidth = if faceYaw == 0 or faceYaw == 180 then size.Z else size.X
	local sideBays = math.clamp(math.floor(sideWidth / 28), 2, 4)
	local sideSpan = sideWidth * 0.76
	for floor = 1, 3 do
		local sy = floor * (size.Y / 4)
		for sb = 1, sideBays do
			local sx = -sideSpan * 0.5 + (sb - 0.5) * (sideSpan / sideBays)
			CityModels.makePart({
				name = `SideSill_{floor}_{sb}`,
				size = Vector3.new(11, 1.0, 1.6),
				cframe = sideFaceCF * CFrame.new(sx, sy, 0.8),
				color = stoneColor,
				material = Enum.Material.Concrete,
				parent = folder,
				attributes = {
					SurfaceKind = "Ledge",
					District = district,
				},
			})
			CityModels.makePart({
				name = `SideWindow_{floor}_{sb}`,
				size = Vector3.new(9.5, 11, 0.45),
				cframe = sideFaceCF * CFrame.new(sx, sy + 6.4, 0.3),
				color = Color3.fromRGB(162, 206, 232),
				material = Enum.Material.Glass,
				transparency = 0.45,
				reflectance = 0.42,
				collisionGroup = "GlassPane",
				parent = folder,
				attributes = {
					IsGlass = true,
					TargetKind = "CleanWindow",
					District = district,
				},
			})
		end
	end

	-- 7. Rooftop props offset from center (0, 0) so center rooftop bird spawns remain wide open!
	if opts.hasThermal then
		local hvacOffset = Vector3.new(size.X * 0.24, size.Y + 2, size.Z * 0.2)
		buildDetailedHVAC(folder, opts.name, pos + hvacOffset, district, opts.windVolumes)
	end

	if opts.hasWaterTower then
		local towerOffset = Vector3.new(-size.X * 0.26, size.Y + 2, -size.Z * 0.2)
		buildRooftopWaterTower(folder, pos + towerOffset, district)
	end

	-- Architectural pitched glass skylight on opposite roof quadrant
	local skyPos = pos + Vector3.new(-size.X * 0.24, size.Y + 2, size.Z * 0.22)
	CityModels.makePart({
		name = "SkylightCurb",
		size = Vector3.new(12, 1.6, 8),
		cframe = CFrame.new(skyPos + Vector3.new(0, 0.8, 0)),
		color = stoneColor,
		material = Enum.Material.Concrete,
		parent = folder,
	})
	CityModels.makePart({
		name = "SkylightGlass",
		size = Vector3.new(11.4, 0.5, 7.4),
		cframe = CFrame.new(skyPos + Vector3.new(0, 1.85, 0)),
		color = Color3.fromRGB(190, 228, 246),
		material = Enum.Material.Glass,
		transparency = 0.35,
		reflectance = 0.45,
		collisionGroup = "GlassPane",
		parent = folder,
		attributes = {
			IsGlass = true,
			TargetKind = "CleanWindow",
			District = district,
		},
	})
end

-- ============================================================================
-- 3. CENTRAL POCKET PARK (Fountain, Multi-Branch Trees, Benches, Lamps, Feeder)
-- ============================================================================
function CityModels.buildFountain(parent: Instance, center: Vector3, district: DistrictId)
	local folder = Instance.new("Folder")
	folder.Name = "OrnateFountain"
	folder.Parent = parent

	local marbleWhite = Color3.fromRGB(224, 218, 208)
	local marbleTrim = Color3.fromRGB(196, 188, 176)
	local bronze = Color3.fromRGB(118, 92, 58)
	local waterBlue = Color3.fromRGB(68, 176, 218)

	-- Stepped circular plinth apron
	CityModels.makeVerticalCylinder(
		"FountainPlinth",
		CFrame.new(center + Vector3.new(0, 0.45, 0)),
		0.9,
		30,
		marbleTrim,
		Enum.Material.Marble,
		folder,
		{ attributes = { SurfaceKind = "Ground", District = district } }
	)

	-- Main marble basin & wide sculpted rim perch
	CityModels.makeVerticalCylinder(
		"FountainBasin",
		CFrame.new(center + Vector3.new(0, 2.5, 0)),
		3.6,
		26,
		marbleWhite,
		Enum.Material.Marble,
		folder,
		{
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
				NestSpot = true,
			},
		}
	)
	CityModels.makeVerticalCylinder(
		"FountainRimLip",
		CFrame.new(center + Vector3.new(0, 4.35, 0)),
		0.7,
		27.4,
		marbleTrim,
		Enum.Material.Marble,
		folder,
		{
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
				NestSpot = true,
			},
		}
	)

	-- Shimmering main water disc
	CityModels.makeVerticalCylinder(
		"FountainWater",
		CFrame.new(center + Vector3.new(0, 4.35, 0)),
		0.65,
		23.2,
		waterBlue,
		Enum.Material.Glass,
		folder,
		{
			transparency = 0.28,
			reflectance = 0.35,
			canCollide = false,
		}
	)

	-- Sculpted central pedestal column + bronze collars
	CityModels.makeVerticalCylinder(
		"PedestalBase",
		CFrame.new(center + Vector3.new(0, 5.4, 0)),
		2.6,
		7.6,
		marbleTrim,
		Enum.Material.Marble,
		folder,
		nil
	)
	CityModels.makeVerticalCylinder(
		"PedestalColumn",
		CFrame.new(center + Vector3.new(0, 8.6, 0)),
		5.2,
		4.6,
		marbleWhite,
		Enum.Material.Marble,
		folder,
		{ attributes = { Climbable = true, District = district } }
	)
	CityModels.makeVerticalCylinder(
		"BronzeCollar",
		CFrame.new(center + Vector3.new(0, 10.8, 0)),
		0.6,
		5.4,
		bronze,
		Enum.Material.Metal,
		folder,
		nil
	)

	-- Upper spilling marble bowl + upper water disc
	CityModels.makeVerticalCylinder(
		"UpperBowl",
		CFrame.new(center + Vector3.new(0, 11.8, 0)),
		1.6,
		11.8,
		marbleWhite,
		Enum.Material.Marble,
		folder,
		{
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
				NestSpot = true,
			},
		}
	)
	CityModels.makeVerticalCylinder(
		"UpperBowlWater",
		CFrame.new(center + Vector3.new(0, 12.65, 0)),
		0.25,
		10.2,
		waterBlue,
		Enum.Material.Glass,
		folder,
		{
			transparency = 0.25,
			reflectance = 0.35,
			canCollide = false,
		}
	)

	-- Finial bronze spout & gentle water spray ParticleEmitter
	local spout = CityModels.makeVerticalCylinder(
		"FinialSpout",
		CFrame.new(center + Vector3.new(0, 14.1, 0)),
		3.0,
		2.0,
		bronze,
		Enum.Material.Metal,
		folder,
		{
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
			},
		}
	)

	local spray = Instance.new("ParticleEmitter")
	spray.Color = ColorSequence.new(Color3.fromRGB(214, 246, 255), Color3.fromRGB(142, 214, 242))
	spray.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.6, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	spray.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(0.5, 1.5),
		NumberSequenceKeypoint.new(1, 2.2),
	})
	spray.Speed = NumberRange.new(14, 19)
	spray.Acceleration = Vector3.new(0, -28, 0)
	spray.Lifetime = NumberRange.new(1.1, 1.5)
	spray.Rate = 28
	spray.SpreadAngle = Vector2.new(26, 26)
	spray.EmissionDirection = Enum.NormalId.Top
	spray.Parent = spout
end

function CityModels.buildTree(
	parent: Instance,
	basePos: Vector3,
	height: number,
	district: DistrictId
)
	local skel = TreeSDF.buildSkeleton({ x = basePos.X, y = basePos.Y, z = basePos.Z }, height)

	local treeFolder = Instance.new("Folder")
	treeFolder.Name = "Tree"
	treeFolder:SetAttribute("IsSDFTree", true)
	treeFolder:SetAttribute("TreeBasePos", basePos)
	treeFolder:SetAttribute("TreeHeight", skel.height)
	CollectionService:AddTag(treeFolder, "SDFTree")

	local barkDark = Color3.fromRGB(88, 62, 42)
	local barkMid = Color3.fromRGB(104, 74, 50)
	local leafPalette = {
		Color3.fromRGB(54, 126, 58),
		Color3.fromRGB(68, 142, 62),
		Color3.fromRGB(44, 108, 50),
		Color3.fromRGB(78, 148, 66),
	}

	local barkAttrs = {
		Climbable = true,
		SurfaceKind = "Branch",
		District = district,
	}

	-- Build exact 3D visual bark segments matching every tapered capsule in TreeSDF!
	for idx, cap in skel.capsules do
		local aV = Vector3.new(cap.a.x, cap.a.y, cap.a.z)
		local bV = Vector3.new(cap.b.x, cap.b.y, cap.b.z)
		local midV = (aV + bV) * 0.5
		local barkCol = if cap.kind == "Trunk" or cap.kind == "Root" then barkDark else barkMid

		-- Two half-spans + smooth spherical joint collar so visual geometry mirrors the smin SDF!
		CityModels.makeSpanCylinder(
			`{cap.kind}_{idx}_A`,
			aV,
			midV,
			cap.rA * 1.92,
			barkCol,
			Enum.Material.Wood,
			treeFolder,
			{ attributes = barkAttrs }
		)
		CityModels.makeSpanCylinder(
			`{cap.kind}_{idx}_B`,
			midV,
			bV,
			(cap.rA + cap.rB) * 0.96,
			barkCol,
			Enum.Material.Wood,
			treeFolder,
			{ attributes = barkAttrs }
		)

		-- Rounded bark joint sphere at branch/trunk junctions
		if cap.kind ~= "Root" then
			local dJoint = cap.rB * 2.0
			CityModels.makePart({
				name = `{cap.kind}Joint_{idx}`,
				size = Vector3.new(dJoint, dJoint, dJoint),
				cframe = CFrame.new(bV),
				color = barkCol,
				material = Enum.Material.Wood,
				shape = Enum.PartType.Ball,
				parent = treeFolder,
				attributes = barkAttrs,
			})
		end
	end

	-- Monumental Squirrel & Small-Bird Foliage Sanctuary Clusters (blocks Hawks & large animals!)
	for _, cluster in skel.canopies do
		local leafColor = leafPalette[((cluster.paletteIndex - 1) % #leafPalette) + 1]
		CityModels.makePart({
			name = cluster.name,
			size = Vector3.new(cluster.size.x, cluster.size.y, cluster.size.z),
			cframe = CFrame.new(cluster.center.x, cluster.center.y, cluster.center.z),
			color = leafColor,
			material = Enum.Material.Grass,
			canCollide = true,
			transparency = 0.24,
			shape = Enum.PartType.Ball,
			collisionGroup = "FoliageZone",
			parent = treeFolder,
			attributes = {
				Foliage = true,
				Climbable = true,
				SurfaceKind = "Branch",
				District = district,
			},
		})
	end

	treeFolder.Parent = parent
end

function CityModels.buildBench(parent: Instance, pos: Vector3, yawDeg: number, district: DistrictId)
	local benchFolder = Instance.new("Folder")
	benchFolder.Name = "ParkBench"
	benchFolder.Parent = parent

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local woodLight = Color3.fromRGB(142, 98, 60)
	local woodDark = Color3.fromRGB(124, 84, 50)
	local castIron = Color3.fromRGB(38, 42, 46)

	-- Individual wood seat slats raised so bottom face sits at Y = 3.2 (Rat under-bench sanctuary!)
	local seatZs = { -1.65, -0.55, 0.55, 1.65 }
	for idx, zOff in seatZs do
		CityModels.makePart({
			name = `BenchSeatSlat_{idx}`,
			size = Vector3.new(14.2, 0.55, 0.95),
			cframe = cf * CFrame.new(0, 3.48, zOff),
			color = if idx % 2 == 0 then woodLight else woodDark,
			material = Enum.Material.WoodPlanks,
			parent = benchFolder,
			attributes = {
				SurfaceKind = "Ledge",
				Climbable = true,
				District = district,
			},
		})
	end

	-- Individual angled backrest slats
	for idx = 1, 4 do
		local yOff = 4.2 + (idx - 1) * 0.95
		CityModels.makePart({
			name = `BenchBackSlat_{idx}`,
			size = Vector3.new(14.2, 0.78, 0.45),
			cframe = cf
				* CFrame.new(0, yOff, -2.1 - (idx - 1) * 0.14)
				* CFrame.Angles(math.rad(-10), 0, 0),
			color = if idx % 2 == 0 then woodDark else woodLight,
			material = Enum.Material.WoodPlanks,
			parent = benchFolder,
			attributes = {
				SurfaceKind = "Ledge",
				Climbable = true,
				District = district,
			},
		})
	end

	-- Ornate cast-iron end frames & curved armrests (NO center leg so under-bench tunnel stays wide open!)
	for _, xOff in { -6.1, 6.1 } do
		-- Front & rear cast-iron legs
		CityModels.makePart({
			name = "BenchFrontLeg",
			size = Vector3.new(0.75, 3.2, 0.85),
			cframe = cf * CFrame.new(xOff, 1.6, 1.6),
			color = castIron,
			material = Enum.Material.Metal,
			parent = benchFolder,
		})
		CityModels.makePart({
			name = "BenchRearLeg",
			size = Vector3.new(0.75, 3.2, 0.85),
			cframe = cf * CFrame.new(xOff, 1.6, -1.7),
			color = castIron,
			material = Enum.Material.Metal,
			parent = benchFolder,
		})
		-- Seat side support rail (at Y = 3.25 so clearance under bench remains >= 3.2 studs)
		CityModels.makePart({
			name = "BenchSideBracket",
			size = Vector3.new(0.75, 0.45, 4.3),
			cframe = cf * CFrame.new(xOff, 3.35, -0.1),
			color = castIron,
			material = Enum.Material.Metal,
			parent = benchFolder,
		})
		-- Backrest upright spine
		CityModels.makePart({
			name = "BenchBackSpine",
			size = Vector3.new(0.7, 4.2, 0.65),
			cframe = cf * CFrame.new(xOff, 5.4, -2.35) * CFrame.Angles(math.rad(-10), 0, 0),
			color = castIron,
			material = Enum.Material.Metal,
			parent = benchFolder,
		})
		-- Curved cast-iron armrest loop
		CityModels.makePart({
			name = "BenchArmrestTop",
			size = Vector3.new(0.75, 0.4, 3.8),
			cframe = cf * CFrame.new(xOff, 4.9, -0.15),
			color = castIron,
			material = Enum.Material.Metal,
			parent = benchFolder,
			attributes = {
				SurfaceKind = "Ledge",
				Climbable = true,
				District = district,
			},
		})
		CityModels.makePart({
			name = "BenchArmrestScroll",
			size = Vector3.new(0.7, 1.4, 0.55),
			cframe = cf * CFrame.new(xOff, 4.2, 1.55),
			color = castIron,
			material = Enum.Material.Metal,
			parent = benchFolder,
		})
	end
end

function CityModels.buildVictorianLamp(parent: Instance, pos: Vector3, district: DistrictId)
	local lampFolder = Instance.new("Folder")
	lampFolder.Name = "ParkLamppost"
	lampFolder.Parent = parent

	local iron = Color3.fromRGB(34, 42, 40)

	CityModels.makeVerticalCylinder(
		"LampPedestal",
		CFrame.new(pos + Vector3.new(0, 1.4, 0)),
		2.8,
		2.2,
		iron,
		Enum.Material.Metal,
		lampFolder,
		nil
	)
	CityModels.makeVerticalCylinder(
		"LampShaft",
		CFrame.new(pos + Vector3.new(0, 9.2, 0)),
		13.2,
		1.0,
		iron,
		Enum.Material.Metal,
		lampFolder,
		{
			attributes = {
				Climbable = true,
				SurfaceKind = "Branch",
				District = district,
			},
		}
	)
	-- Classic lamppost crossbar perch
	CityModels.makePart({
		name = "LampCrossbar",
		size = Vector3.new(4.2, 0.4, 0.4),
		cframe = CFrame.new(pos + Vector3.new(0, 14.2, 0)),
		color = iron,
		material = Enum.Material.Metal,
		parent = lampFolder,
		attributes = {
			SurfaceKind = "Branch",
			Climbable = true,
			District = district,
		},
	})

	local globe = CityModels.makePart({
		name = "LampGlobe",
		size = Vector3.new(2.4, 2.8, 2.4),
		cframe = CFrame.new(pos + Vector3.new(0, 17.0, 0)),
		color = Color3.fromRGB(255, 224, 156),
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		parent = lampFolder,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 212, 142)
	light.Brightness = 1.45
	light.Range = 36
	light.Shadows = false
	light.Parent = globe

	CityModels.makeVerticalCylinder(
		"LampCap",
		CFrame.new(pos + Vector3.new(0, 18.6, 0)),
		0.7,
		2.8,
		iron,
		Enum.Material.Metal,
		lampFolder,
		{ attributes = { SurfaceKind = "Ledge", District = district } }
	)
end

function CityModels.buildBirdFeeder(parent: Instance, pos: Vector3, district: DistrictId)
	local feeder = Instance.new("Folder")
	feeder.Name = "ParkBirdFeeder"
	feeder.Parent = parent

	local cedar = Color3.fromRGB(148, 102, 62)
	local roofWood = Color3.fromRGB(98, 64, 42)

	CityModels.makePart({
		name = "FeederPost",
		size = Vector3.new(1.3, 9.0, 1.3),
		cframe = CFrame.new(pos + Vector3.new(0, 4.5, 0)),
		color = cedar,
		material = Enum.Material.Wood,
		parent = feeder,
		attributes = {
			Climbable = true,
			SurfaceKind = "Branch",
			District = district,
		},
	})
	CityModels.makePart({
		name = "FeederTray",
		size = Vector3.new(5.4, 0.5, 5.4),
		cframe = CFrame.new(pos + Vector3.new(0, 9.2, 0)),
		color = cedar,
		material = Enum.Material.WoodPlanks,
		parent = feeder,
		attributes = {
			SurfaceKind = "Ledge",
			District = district,
			NestSpot = true,
		},
	})
	CityModels.makePart({
		name = "BirdseedBed",
		size = Vector3.new(4.4, 0.25, 4.4),
		cframe = CFrame.new(pos + Vector3.new(0, 9.5, 0)),
		color = Color3.fromRGB(224, 188, 92),
		material = Enum.Material.Sand,
		canCollide = false,
		parent = feeder,
	})
	-- Perch dowels sticking out for songbirds/pigeons
	CityModels.makePart({
		name = "FeederPerchBarX",
		size = Vector3.new(7.4, 0.35, 0.35),
		cframe = CFrame.new(pos + Vector3.new(0, 9.35, 0)),
		color = roofWood,
		material = Enum.Material.Wood,
		parent = feeder,
		attributes = {
			SurfaceKind = "Branch",
			Climbable = true,
			District = district,
		},
	})
	-- Pitched feeder hopper & gable roof
	CityModels.makePart({
		name = "FeederHopper",
		size = Vector3.new(2.6, 2.6, 2.6),
		cframe = CFrame.new(pos + Vector3.new(0, 10.7, 0)),
		color = Color3.fromRGB(212, 232, 240),
		material = Enum.Material.Glass,
		transparency = 0.35,
		parent = feeder,
	})
	for _, side in { -1, 1 } do
		CityModels.makePart({
			name = "FeederRoofSlope",
			size = Vector3.new(3.8, 0.4, 5.8),
			cframe = CFrame.new(pos + Vector3.new(side * 1.45, 12.3, 0))
				* CFrame.Angles(0, 0, math.rad(-side * 28)),
			color = roofWood,
			material = Enum.Material.WoodPlanks,
			parent = feeder,
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
			},
		})
	end
end

function CityModels.buildPicnicArea(
	parent: Instance,
	center: Vector3,
	district: DistrictId
): BasePart
	local folder = Instance.new("Folder")
	folder.Name = "PicnicArea"
	folder.Parent = parent

	-- Red-and-white checkered fabric blanket (4x3 tiles = 18x14 studs)
	local cols = 4
	local rows = 3
	local tileW = 18 / cols
	local tileD = 14 / rows
	local redCloth = Color3.fromRGB(198, 52, 48)
	local creamCloth = Color3.fromRGB(244, 238, 226)

	for r = 1, rows do
		for c = 1, cols do
			local tx = center.X - 9 + (c - 0.5) * tileW
			local tz = center.Z - 7 + (r - 0.5) * tileD
			CityModels.makePart({
				name = `PicnicTile_{r}_{c}`,
				size = Vector3.new(tileW, 0.25, tileD),
				cframe = CFrame.new(tx, center.Y, tz),
				color = if (r + c) % 2 == 0 then redCloth else creamCloth,
				material = Enum.Material.Fabric,
				parent = folder,
				attributes = {
					SurfaceKind = "Ground",
					District = district,
				},
			})
		end
	end

	-- Detailed woven PicnicBasket (interactive container)
	local basketBody = CityModels.makePart({
		name = "PicnicBasket",
		size = Vector3.new(5.5, 3.6, 4.0),
		cframe = CFrame.new(center.X, center.Y + 1.9, center.Z),
		color = Color3.fromRGB(172, 124, 68),
		material = Enum.Material.WoodPlanks,
		parent = folder,
		attributes = {
			ContainerKind = "PicnicBasket",
			SurfaceKind = "Ledge",
			District = district,
			IsOpen = false,
		},
	})
	-- Split wicker lid flaps & arched handle (CanCollide = false so spawned food pops cleanly!)
	for _, s in { -1, 1 } do
		CityModels.makePart({
			name = "BasketLidFlap",
			size = Vector3.new(2.7, 0.35, 4.3),
			cframe = CFrame.new(center.X + s * 1.45, center.Y + 3.85, center.Z),
			color = Color3.fromRGB(156, 108, 56),
			material = Enum.Material.WoodPlanks,
			canCollide = false,
			parent = folder,
		})
	end
	CityModels.makePart({
		name = "BasketHandle",
		size = Vector3.new(0.45, 2.0, 4.2),
		cframe = CFrame.new(center.X, center.Y + 4.8, center.Z),
		color = Color3.fromRGB(136, 92, 48),
		material = Enum.Material.Wood,
		canCollide = false,
		parent = folder,
	})

	return basketBody
end

-- ============================================================================
-- 4. OUTDOOR CAFE & NYC HOT DOG STAND (CafePlaza)
-- ============================================================================
function CityModels.buildBistroSet(
	parent: Instance,
	pos: Vector3,
	idx: number,
	district: DistrictId,
	deterrentList: { BasePart }
)
	local setFolder = Instance.new("Folder")
	setFolder.Name = `BistroSet_{idx}`
	setFolder.Parent = parent

	local castIron = Color3.fromRGB(46, 50, 56)
	local creamTop = Color3.fromRGB(238, 232, 222)
	local stripeRed = Color3.fromRGB(196, 48, 42)
	local stripeCream = Color3.fromRGB(246, 238, 224)

	-- Pedestal base & round bistro tabletop
	CityModels.makeVerticalCylinder(
		"TableBase",
		CFrame.new(pos.X, 0.3, pos.Z),
		0.6,
		4.4,
		castIron,
		Enum.Material.Metal,
		setFolder,
		nil
	)
	CityModels.makeVerticalCylinder(
		`CafeTable_{idx}`,
		CFrame.new(pos.X, 5.8, pos.Z),
		0.8,
		9.6,
		creamTop,
		Enum.Material.Marble,
		setFolder,
		{
			attributes = {
				SurfaceKind = "Ledge",
				TargetKind = "CafeTable",
				District = district,
			},
		}
	)

	-- Non-colliding porcelain plates & folded red napkins near rim (leaves center open for food spawn)
	for p = 1, 2 do
		local pAngle = (p - 1) * math.pi + 0.5
		local px = pos.X + math.cos(pAngle) * 3.1
		local pz = pos.Z + math.sin(pAngle) * 3.1
		CityModels.makeVerticalCylinder(
			"PorcelainPlate",
			CFrame.new(px, 6.28, pz),
			0.16,
			2.1,
			Color3.fromRGB(250, 250, 252),
			Enum.Material.SmoothPlastic,
			setFolder,
			{ canCollide = false }
		)
		CityModels.makePart({
			name = "ClothNapkin",
			size = Vector3.new(1.1, 0.12, 0.7),
			cframe = CFrame.new(px + 0.9, 6.26, pz) * CFrame.Angles(0, pAngle, 0),
			color = stripeRed,
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = setFolder,
		})
	end

	-- 2 bistro chairs tucked neatly beside each table
	for c = 1, 2 do
		local cAngle = (c - 1) * math.pi + 0.45
		local cx = pos.X + math.cos(cAngle) * 5.8
		local cz = pos.Z + math.sin(cAngle) * 5.8
		local chairCF = CFrame.lookAt(Vector3.new(cx, 0, cz), Vector3.new(pos.X, 0, pos.Z))

		CityModels.makeVerticalCylinder(
			"ChairSeat",
			chairCF * CFrame.new(0, 3.6, 0),
			0.45,
			3.4,
			Color3.fromRGB(132, 88, 54),
			Enum.Material.WoodPlanks,
			setFolder,
			{
				attributes = {
					SurfaceKind = "Ledge",
					Climbable = true,
					District = district,
				},
			}
		)
		for _, lx in { -1.1, 1.1 } do
			for _, lz in { -1.1, 1.1 } do
				CityModels.makePart({
					name = "ChairLeg",
					size = Vector3.new(0.3, 3.5, 0.3),
					cframe = chairCF * CFrame.new(lx, 1.75, lz),
					color = castIron,
					material = Enum.Material.Metal,
					parent = setFolder,
				})
			end
		end
		CityModels.makePart({
			name = "ChairBack",
			size = Vector3.new(3.1, 3.6, 0.35),
			cframe = chairCF * CFrame.new(0, 5.5, -1.55) * CFrame.Angles(math.rad(-8), 0, 0),
			color = castIron,
			material = Enum.Material.Metal,
			parent = setFolder,
			attributes = {
				SurfaceKind = "Ledge",
				Climbable = true,
				District = district,
			},
		})
	end

	-- Climbable umbrella pole
	CityModels.makeVerticalCylinder(
		`CafePole_{idx}`,
		CFrame.new(pos.X, 8.4, pos.Z),
		16.8,
		0.85,
		castIron,
		Enum.Material.Metal,
		setFolder,
		{ attributes = { Climbable = true, District = district } }
	)

	-- Striped red-and-cream cafe umbrella canopy + wooden finial
	CityModels.makeVerticalCylinder(
		`CafeUmbrella_{idx}`,
		CFrame.new(pos.X, 16.6, pos.Z),
		0.9,
		16.2,
		stripeRed,
		Enum.Material.Fabric,
		setFolder,
		{
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
			},
		}
	)
	for panel = 1, 8 do
		local ang = (panel - 1) * (math.pi / 4)
		CityModels.makePart({
			name = `UmbrellaPanel_{panel}`,
			size = Vector3.new(3.8, 0.35, 8.0),
			cframe = CFrame.new(pos.X, 16.85, pos.Z)
				* CFrame.Angles(0, ang, 0)
				* CFrame.Angles(math.rad(-11), 0, 0)
				* CFrame.new(0, 0, -3.9),
			color = if panel % 2 == 0 then stripeRed else stripeCream,
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = setFolder,
		})
	end
	CityModels.makeVerticalCylinder(
		"UmbrellaFinial",
		CFrame.new(pos.X, 17.8, pos.Z),
		1.1,
		1.1,
		Color3.fromRGB(168, 126, 66),
		Enum.Material.Wood,
		setFolder,
		{ attributes = { SurfaceKind = "Ledge", District = district } }
	)

	addDeterrentSpikeStrip(
		setFolder,
		`CafeDeterrent_{idx}`,
		CFrame.new(pos.X, 16.6, pos.Z),
		13.5,
		13.5,
		district,
		deterrentList
	)
end

function CityModels.buildCafePlanter(
	parent: Instance,
	pos: Vector3,
	sizeX: number,
	sizeZ: number,
	district: DistrictId
)
	local planter = Instance.new("Folder")
	planter.Name = "CafePlanter"
	planter.Parent = parent

	CityModels.makePart({
		name = "PlanterBox",
		size = Vector3.new(sizeX, 3.2, sizeZ),
		cframe = CFrame.new(pos + Vector3.new(0, 1.6, 0)),
		color = Color3.fromRGB(166, 98, 72),
		material = Enum.Material.Brick,
		parent = planter,
		attributes = {
			SurfaceKind = "Ledge",
			Climbable = true,
			District = district,
		},
	})
	CityModels.makePart({
		name = "BoxwoodHedge",
		size = Vector3.new(sizeX - 0.8, 2.8, sizeZ - 0.8),
		cframe = CFrame.new(pos + Vector3.new(0, 4.2, 0)),
		color = Color3.fromRGB(62, 134, 64),
		material = Enum.Material.Grass,
		parent = planter,
		attributes = {
			SurfaceKind = "Ledge",
			Climbable = true,
			District = district,
		},
	})
end

function CityModels.buildHotDogCart(parent: Instance, pos: Vector3, district: DistrictId)
	local cart = Instance.new("Folder")
	cart.Name = "NYCHotDogStand"
	cart.Parent = parent

	local steel = Color3.fromRGB(198, 204, 212)
	local yellowPanel = Color3.fromRGB(232, 182, 42)
	local redAccent = Color3.fromRGB(198, 46, 38)
	local tireBlack = Color3.fromRGB(32, 34, 38)

	-- Spoked side wheels rolling along X (axle along Z)
	for _, zSide in { -4.3, 4.3 } do
		local wheelCenter = pos + Vector3.new(1.5, 2.8, zSide)
		CityModels.makePart({
			name = "CartTire",
			size = Vector3.new(0.9, 5.6, 5.6),
			cframe = CFrame.new(wheelCenter) * CFrame.Angles(0, math.rad(90), 0),
			color = tireBlack,
			material = Enum.Material.SmoothPlastic,
			shape = Enum.PartType.Cylinder,
			parent = cart,
		})
		CityModels.makePart({
			name = "CartWheelRim",
			size = Vector3.new(1.0, 4.0, 4.0),
			cframe = CFrame.new(wheelCenter) * CFrame.Angles(0, math.rad(90), 0),
			color = steel,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			canCollide = false,
			parent = cart,
		})
	end

	-- Stainless steel body & vibrant NYC menu sign panel
	CityModels.makePart({
		name = "HotDogCart",
		size = Vector3.new(14, 6.2, 7.8),
		cframe = CFrame.new(pos + Vector3.new(0, 5.4, 0)),
		color = steel,
		material = Enum.Material.Metal,
		reflectance = 0.2,
		parent = cart,
		attributes = {
			SurfaceKind = "Ledge",
			Climbable = true,
			District = district,
		},
	})

	local menuBoard = CityModels.makePart({
		name = "MenuSignPanel",
		size = Vector3.new(12.6, 3.8, 0.25),
		cframe = CFrame.new(pos + Vector3.new(0, 5.4, 4.0)),
		color = yellowPanel,
		material = Enum.Material.SmoothPlastic,
		parent = cart,
	})
	CityModels.addSignSurface(
		menuBoard,
		Enum.NormalId.Front,
		"NYC HOT DOGS • PRETZELS",
		redAccent,
		yellowPanel,
		0
	)

	-- Serving counter deck at Y = 8.8 (keeps (112,10.2,42) and (116,10.2,42) clear for HotDog & ShinyKey!)
	CityModels.makePart({
		name = "ServingCounter",
		size = Vector3.new(15.0, 0.6, 8.6),
		cframe = CFrame.new(pos + Vector3.new(0, 8.8, 0)),
		color = steel,
		material = Enum.Material.Metal,
		reflectance = 0.25,
		parent = cart,
		attributes = {
			SurfaceKind = "Ledge",
			District = district,
		},
	})

	-- Push bar on west end (-X)
	CityModels.makePart({
		name = "PushHandleBar",
		size = Vector3.new(0.5, 0.5, 6.8),
		cframe = CFrame.new(pos + Vector3.new(-8.6, 7.8, 0)),
		color = steel,
		material = Enum.Material.Metal,
		parent = cart,
		attributes = {
			SurfaceKind = "Branch",
			Climbable = true,
			District = district,
		},
	})
	for _, zArm in { -3.0, 3.0 } do
		CityModels.makePart({
			name = "PushHandleArm",
			size = Vector3.new(2.2, 0.45, 0.45),
			cframe = CFrame.new(pos + Vector3.new(-7.6, 7.8, zArm)),
			color = steel,
			material = Enum.Material.Metal,
			parent = cart,
		})
	end

	-- Clear glass sneeze guard along front customer edge (+Z)
	CityModels.makePart({
		name = "SneezeGuardGlass",
		size = Vector3.new(13.6, 3.0, 0.35),
		cframe = CFrame.new(pos + Vector3.new(0, 10.6, 3.8)),
		color = Color3.fromRGB(196, 232, 248),
		material = Enum.Material.Glass,
		transparency = 0.48,
		reflectance = 0.35,
		collisionGroup = "GlassPane",
		parent = cart,
		attributes = {
			IsGlass = true,
			District = district,
		},
	})

	-- Ketchup & Mustard condiment bottles on west end of counter
	CityModels.makeVerticalCylinder(
		"KetchupBottle",
		CFrame.new(pos + Vector3.new(-5.2, 9.8, 2.2)),
		1.5,
		0.75,
		redAccent,
		Enum.Material.SmoothPlastic,
		cart,
		{ canCollide = false }
	)
	CityModels.makeVerticalCylinder(
		"MustardBottle",
		CFrame.new(pos + Vector3.new(-4.0, 9.8, 2.2)),
		1.5,
		0.75,
		yellowPanel,
		Enum.Material.SmoothPlastic,
		cart,
		{ canCollide = false }
	)

	-- Colorful red-and-yellow striped vendor umbrella offset on west corner
	local umbBase = pos + Vector3.new(-5.4, 9.0, -2.2)
	CityModels.makeVerticalCylinder(
		"CartUmbrellaPole",
		CFrame.new(umbBase + Vector3.new(0, 4.8, 0)),
		9.6,
		0.65,
		steel,
		Enum.Material.Metal,
		cart,
		{ attributes = { Climbable = true, District = district } }
	)
	CityModels.makeVerticalCylinder(
		"CartUmbrellaCanopy",
		CFrame.new(umbBase + Vector3.new(1.5, 9.8, 1.2)),
		0.8,
		15.0,
		yellowPanel,
		Enum.Material.Fabric,
		cart,
		{
			attributes = {
				SurfaceKind = "Ledge",
				District = district,
			},
		}
	)
	for stripe = 1, 6 do
		local ang = (stripe - 1) * (math.pi / 3)
		CityModels.makePart({
			name = "VendorStripe",
			size = Vector3.new(3.6, 0.3, 7.2),
			cframe = CFrame.new(umbBase + Vector3.new(1.5, 10.05, 1.2))
				* CFrame.Angles(0, ang, 0)
				* CFrame.Angles(math.rad(-10), 0, 0)
				* CFrame.new(0, 0, -3.5),
			color = if stripe % 2 == 0 then redAccent else Color3.fromRGB(48, 118, 206),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = cart,
		})
	end
end

-- ============================================================================
-- 5. ALLEY & DUMPSTER YARD (Ribbed Dumpsters, Pallets, Conduits, String Lights)
-- ============================================================================
function CityModels.buildDumpster(
	parent: Instance,
	name: string,
	pos: Vector3,
	yawDeg: number,
	district: DistrictId
): BasePart
	local folder = Instance.new("Folder")
	folder.Name = `{name}_Model`
	folder.Parent = parent

	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local greenBody = Color3.fromRGB(44, 94, 58)
	local greenRib = Color3.fromRGB(34, 76, 46)
	local blackLid = Color3.fromRGB(28, 30, 34)

	-- Interactive container body
	local body = CityModels.makePart({
		name = name,
		size = Vector3.new(12.0, 7.6, 8.6),
		cframe = cf * CFrame.new(0, 4.3, 0),
		color = greenBody,
		material = Enum.Material.Metal,
		parent = folder,
		attributes = {
			ContainerKind = "Dumpster",
			SurfaceKind = "Ledge",
			Climbable = true,
			District = district,
			IsOpen = false,
		},
	})

	-- Caster wheels
	for _, wx in { -5.0, 5.0 } do
		for _, wz in { -3.5, 3.5 } do
			CityModels.makeVerticalCylinder(
				"CasterWheel",
				cf * CFrame.new(wx, 0.35, wz),
				0.7,
				1.1,
				blackLid,
				Enum.Material.Metal,
				folder,
				nil
			)
		end
	end

	-- Vertical reinforcement ribs & top rim channel
	for rib = -2, 2 do
		for _, zFace in { -4.4, 4.4 } do
			CityModels.makePart({
				name = "SteelRib",
				size = Vector3.new(0.55, 6.8, 0.35),
				cframe = cf * CFrame.new(rib * 2.3, 4.2, zFace),
				color = greenRib,
				material = Enum.Material.Metal,
				canCollide = false,
				parent = folder,
			})
		end
	end

	-- Side forklift pockets
	for _, xSide in { -6.35, 6.35 } do
		CityModels.makePart({
			name = "ForkliftPocket",
			size = Vector3.new(0.75, 0.95, 7.4),
			cframe = cf * CFrame.new(xSide, 4.6, 0),
			color = greenRib,
			material = Enum.Material.Metal,
			parent = folder,
			attributes = {
				SurfaceKind = "Ledge",
				Climbable = true,
				District = district,
			},
		})
	end

	-- Black ridged plastic lids (low profile & non-colliding so opened loot spawns freely above)
	for _, lx in { -3.0, 3.0 } do
		CityModels.makePart({
			name = "DumpsterLid",
			size = Vector3.new(5.7, 0.45, 8.9),
			cframe = cf * CFrame.new(lx, 8.35, 0) * CFrame.Angles(math.rad(-3), 0, 0),
			color = blackLid,
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = folder,
		})
	end

	-- Warning decal on front face
	local decalPlate = CityModels.makePart({
		name = "WarningDecal",
		size = Vector3.new(4.2, 1.5, 0.12),
		cframe = cf * CFrame.new(0, 5.4, 4.38),
		color = Color3.fromRGB(234, 184, 38),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = folder,
	})
	CityModels.addSignSurface(
		decalPlate,
		Enum.NormalId.Front,
		"CAUTION • KEEP CLOSED",
		Color3.fromRGB(24, 24, 24),
		Color3.fromRGB(234, 184, 38),
		0
	)

	return body
end

function CityModels.buildPalletStack(
	parent: Instance,
	pos: Vector3,
	yawDeg: number,
	layers: number,
	district: DistrictId
)
	local folder = Instance.new("Folder")
	folder.Name = "WoodenPalletStack"
	folder.Parent = parent

	local palletWood = Color3.fromRGB(162, 124, 78)
	for layer = 1, layers do
		local lcf = CFrame.new(pos + Vector3.new(0, (layer - 1) * 1.35, 0))
			* CFrame.Angles(0, math.rad(yawDeg + (layer - 1) * 7), 0)
		for _, sx in { -2.6, 0, 2.6 } do
			CityModels.makePart({
				name = "PalletStringer",
				size = Vector3.new(0.65, 0.9, 6.4),
				cframe = lcf * CFrame.new(sx, 0.45, 0),
				color = palletWood,
				material = Enum.Material.Wood,
				parent = folder,
			})
		end
		for slat = -2, 2 do
			CityModels.makePart({
				name = "PalletDeckSlat",
				size = Vector3.new(6.4, 0.35, 0.95),
				cframe = lcf * CFrame.new(0, 1.08, slat * 1.25),
				color = palletWood,
				material = Enum.Material.WoodPlanks,
				parent = folder,
				attributes = {
					SurfaceKind = "Ledge",
					Climbable = true,
					District = district,
				},
			})
		end
	end
end

function CityModels.buildAlleyAtmosphere(parent: Instance, district: DistrictId)
	local folder = Instance.new("Folder")
	folder.Name = "AlleyDetails"
	folder.Parent = parent

	local pipeMetal = Color3.fromRGB(118, 124, 130)
	local copperPipe = Color3.fromRGB(138, 96, 72)

	-- Climbable vertical drainpipes & electrical conduits running up the brick alley walls!
	local pipeRuns = {
		{ pos = Vector3.new(-147, 0, -102), h = 92, col = pipeMetal },
		{ pos = Vector3.new(-165, 0, -99.2), h = 90, col = copperPipe },
		{ pos = Vector3.new(-117, 0, -35), h = 82, col = pipeMetal },
		{ pos = Vector3.new(-142, 0, -55.8), h = 82, col = copperPipe },
	}
	for idx, run in pipeRuns do
		CityModels.makeVerticalCylinder(
			`WallConduit_{idx}`,
			CFrame.new(run.pos + Vector3.new(0, run.h * 0.5, 0)),
			run.h,
			1.5,
			run.col,
			Enum.Material.Metal,
			folder,
			{
				attributes = {
					Climbable = true,
					SurfaceKind = "Branch",
					District = district,
				},
			}
		)
	end

	-- Overhead alley string lights spanning between NorthWestApartments (Z=-100) and WestLofts (Z=-55)
	for strandIdx, xCoord in { -152, -168, -184 } do
		local a = Vector3.new(xCoord, 28 + (strandIdx % 2) * 3, -99.5)
		local b = Vector3.new(xCoord + 4, 27 + (strandIdx % 2) * 3, -55.5)
		CityModels.makeSpanCylinder(
			`AlleyStringWire_{strandIdx}`,
			a,
			b,
			0.35,
			Color3.fromRGB(28, 30, 34),
			Enum.Material.Metal,
			folder,
			{
				attributes = {
					SurfaceKind = "Wire",
					Climbable = true,
					District = district,
				},
			}
		)
		for bulbIdx = 1, 5 do
			local t = bulbIdx / 6
			local bulbPos = a:Lerp(b, t) - Vector3.new(0, 0.7, 0)
			local bulb = CityModels.makePart({
				name = "AlleyBulb",
				size = Vector3.new(0.9, 1.1, 0.9),
				cframe = CFrame.new(bulbPos),
				color = Color3.fromRGB(255, 206, 132),
				material = Enum.Material.Neon,
				shape = Enum.PartType.Ball,
				canCollide = false,
				parent = folder,
			})
			if bulbIdx == 3 then
				local pl = Instance.new("PointLight")
				pl.Color = Color3.fromRGB(255, 198, 122)
				pl.Brightness = 1.4
				pl.Range = 38
				pl.Parent = bulb
			end
		end
	end
end

-- ============================================================================
-- 6. GLASS & GLAZING CO. SHOWROOM & LOADING BAY (GlassDistrict)
-- ============================================================================
function CityModels.buildGlassShowroom(parent: Instance, district: DistrictId): Model
	local glassFolder = Instance.new("Model")
	glassFolder.Name = "GlassDistrict"
	glassFolder.Parent = parent

	local aluminum = Color3.fromRGB(192, 200, 208)
	local darkSlate = Color3.fromRGB(54, 60, 68)
	local glassTint = Color3.fromRGB(186, 228, 246)

	-- Polished showroom floor slab (leaves Z=72 loading apron flush for glazier delivery team!)
	CityModels.makePart({
		name = "ShowroomFloor",
		size = Vector3.new(82, 0.6, 40),
		cframe = CFrame.new(186, 0.3, 64),
		color = darkSlate,
		material = Enum.Material.Marble,
		parent = glassFolder,
		attributes = { SurfaceKind = "Ground", District = district },
	})

	-- Cantilevered architectural roof & fascia sign
	CityModels.makePart({
		name = "GlazingCoRoof",
		size = Vector3.new(86, 3.6, 44),
		cframe = CFrame.new(186, 50, 64),
		color = Color3.fromRGB(84, 94, 106),
		material = Enum.Material.Concrete,
		parent = glassFolder,
		attributes = {
			SurfaceKind = "Ground",
			District = district,
		},
	})
	CityModels.makePart({
		name = "ShowroomFasciaTrim",
		size = Vector3.new(87.2, 5.2, 1.4),
		cframe = CFrame.new(186, 50.4, 85.8),
		color = darkSlate,
		material = Enum.Material.Metal,
		parent = glassFolder,
		attributes = { SurfaceKind = "Ledge", District = district },
	})

	-- Glowing "GLASS & GLAZING CO." signage on both Main Street (+Z) and Plaza (-Z) fascias
	for _, signCfg in
		{
			{ z = 86.6, face = Enum.NormalId.Front },
			{ z = 41.8, face = Enum.NormalId.Back },
		}
	do
		local signBoard = CityModels.makePart({
			name = "GlazingCoSignBoard",
			size = Vector3.new(54, 4.2, 0.4),
			cframe = CFrame.new(188, 50.4, signCfg.z),
			color = Color3.fromRGB(28, 38, 48),
			material = Enum.Material.SmoothPlastic,
			parent = glassFolder,
		})
		CityModels.addSignSurface(
			signBoard,
			signCfg.face,
			"GLASS & GLAZING CO.",
			Color3.fromRGB(174, 240, 255),
			Color3.fromRGB(24, 34, 44),
			0
		)
		CityModels.makePart({
			name = "SignNeonAccent",
			size = Vector3.new(54, 0.35, 0.5),
			cframe = CFrame.new(188, 48.1, signCfg.z),
			color = Color3.fromRGB(142, 232, 255),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = glassFolder,
		})
	end

	-- Iconic deceptive floor-to-ceiling DisplayGlass_1..4 panes along Z = 78 + brushed-aluminum mullions
	for i = 1, 4 do
		local gx = 152 + (i - 1) * 20
		CityModels.makePart({
			name = `DisplayGlass_{i}`,
			size = Vector3.new(18.8, 46, 0.8),
			cframe = CFrame.new(gx, 24.5, 78),
			color = glassTint,
			material = Enum.Material.Glass,
			transparency = 0.72,
			reflectance = 0.38,
			collisionGroup = "GlassPane",
			parent = glassFolder,
			attributes = {
				IsGlass = true,
				TargetKind = "CleanWindow",
				District = district,
			},
		})
		-- North showroom glass facade at Z = 45 (starts at X = 162 so west loading bay X=145..158 is open!)
		if i >= 2 then
			CityModels.makePart({
				name = `NorthShowroomGlass_{i}`,
				size = Vector3.new(18.8, 46, 0.8),
				cframe = CFrame.new(gx, 24.5, 45),
				color = glassTint,
				material = Enum.Material.Glass,
				transparency = 0.72,
				reflectance = 0.38,
				collisionGroup = "GlassPane",
				parent = glassFolder,
				attributes = {
					IsGlass = true,
					TargetKind = "CleanWindow",
					District = district,
				},
			})
		end
	end

	-- Brushed-aluminum vertical curtain-wall mullions & horizontal transom bar
	for m = 1, 5 do
		local mx = 142 + (m - 1) * 20
		CityModels.makePart({
			name = `AluminumMullion_{m}`,
			size = Vector3.new(1.2, 47.5, 1.4),
			cframe = CFrame.new(mx, 24.5, 78),
			color = aluminum,
			material = Enum.Material.Metal,
			reflectance = 0.3,
			parent = glassFolder,
			attributes = { Climbable = true, District = district },
		})
	end
	CityModels.makePart({
		name = "HorizontalTransom",
		size = Vector3.new(81, 0.9, 1.3),
		cframe = CFrame.new(182, 34, 78),
		color = aluminum,
		material = Enum.Material.Metal,
		parent = glassFolder,
		attributes = { SurfaceKind = "Ledge", District = district },
	})

	-- East glass wall closing the showroom corner
	CityModels.makePart({
		name = "EastShowroomGlass",
		size = Vector3.new(0.8, 46, 32),
		cframe = CFrame.new(222, 24.5, 61.5),
		color = glassTint,
		material = Enum.Material.Glass,
		transparency = 0.72,
		reflectance = 0.38,
		collisionGroup = "GlassPane",
		parent = glassFolder,
		attributes = {
			IsGlass = true,
			TargetKind = "CleanWindow",
			District = district,
		},
	})

	-- Interior display pedestals & sculptural sample glass panes visible right through the glass!
	for p = 1, 3 do
		local px = 172 + (p - 1) * 18
		CityModels.makePart({
			name = `DisplayPedestal_{p}`,
			size = Vector3.new(5.5, 4.8, 5.5),
			cframe = CFrame.new(px, 3.0, 61),
			color = Color3.fromRGB(228, 228, 232),
			material = Enum.Material.Marble,
			parent = glassFolder,
			attributes = { SurfaceKind = "Ledge", District = district },
		})
		CityModels.makePart({
			name = `ExhibitGlassSample_{p}`,
			size = Vector3.new(4.2, 9.5, 0.5),
			cframe = CFrame.new(px, 10.2, 61) * CFrame.Angles(0, math.rad(p * 28), 0),
			color = Color3.fromRGB(154, 224, 248),
			material = Enum.Material.Glass,
			transparency = 0.55,
			reflectance = 0.45,
			collisionGroup = "GlassPane",
			parent = glassFolder,
			attributes = {
				IsGlass = true,
				TargetKind = "CleanWindow",
				District = district,
			},
		})
	end

	-- Wooden A-frame glass-transport racks in the west loading bay (clear of Z=72 glazier path!)
	for rackIdx, rz in { 50, 56 } do
		local rackBase = Vector3.new(150, 0.6, rz)
		local timber = Color3.fromRGB(168, 122, 68)
		CityModels.makePart({
			name = `AFrameBase_{rackIdx}`,
			size = Vector3.new(11, 0.7, 5.2),
			cframe = CFrame.new(rackBase + Vector3.new(0, 0.35, 0)),
			color = timber,
			material = Enum.Material.Wood,
			parent = glassFolder,
		})
		for _, s in { -1, 1 } do
			CityModels.makePart({
				name = "AFrameStrut",
				size = Vector3.new(10.5, 8.6, 0.6),
				cframe = CFrame.new(rackBase + Vector3.new(0, 4.6, s * 1.15))
					* CFrame.Angles(math.rad(-s * 12), 0, 0),
				color = timber,
				material = Enum.Material.WoodPlanks,
				parent = glassFolder,
				attributes = { SurfaceKind = "Ledge", District = district },
			})
			CityModels.makePart({
				name = "RackSheetGlass",
				size = Vector3.new(9.8, 7.8, 0.4),
				cframe = CFrame.new(rackBase + Vector3.new(0, 4.7, s * 1.65))
					* CFrame.Angles(math.rad(-s * 12), 0, 0),
				color = glassTint,
				material = Enum.Material.Glass,
				transparency = 0.62,
				reflectance = 0.4,
				collisionGroup = "GlassPane",
				parent = glassFolder,
				attributes = {
					IsGlass = true,
					TargetKind = "CleanWindow",
					District = district,
				},
			})
		end
	end

	glassFolder.WorldPivot = CFrame.new(186, 0, 64)
	return glassFolder
end

function CityModels.buildGlassShowroomAt(
	parent: Instance,
	center: Vector3,
	yawDeg: number,
	district: DistrictId
): Model
	local model = CityModels.buildGlassShowroom(parent, district)
	model:PivotTo(CFrame.new(center) * CFrame.Angles(0, math.rad(yawDeg), 0))
	return model
end

-- ============================================================================
-- 7. MAIN STREET, SCULPTED CARS & UTILITY POWER GRID
-- ============================================================================
function CityModels.buildMainStreetDetails(parent: Instance, district: DistrictId)
	local roadFolder = Instance.new("Folder")
	roadFolder.Name = "MainStreetDetails"
	roadFolder.Parent = parent

	local curbStone = Color3.fromRGB(178, 176, 170)
	local paintYellow = Color3.fromRGB(238, 194, 48)
	local paintWhite = Color3.fromRGB(242, 244, 246)

	-- Raised concrete sidewalk curbs framing MainStreetRoad (Z = 92..164)
	for _, cz in { 91, 165 } do
		CityModels.makePart({
			name = "StreetCurb",
			size = Vector3.new(540, 1.1, 2.4),
			cframe = CFrame.new(0, 0.55, cz),
			color = curbStone,
			material = Enum.Material.Concrete,
			parent = roadFolder,
			attributes = { SurfaceKind = "Ground", District = district },
		})
	end

	-- Painted yellow dashed center lane lines along Z = 131
	for dash = -11, 11 do
		if dash ~= -1 and dash ~= 4 then -- Leave gaps at crosswalks
			CityModels.makePart({
				name = "YellowCenterDash",
				size = Vector3.new(11, 0.08, 0.9),
				cframe = CFrame.new(dash * 22, 0.62, 131),
				color = paintYellow,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = roadFolder,
			})
		end
	end

	-- White zebra crosswalk stripes at X = -22 and X = 88
	for _, crossX in { -22, 88 } do
		for stripe = 1, 8 do
			local sz = 96 + (stripe - 0.5) * 8.2
			CityModels.makePart({
				name = "CrosswalkStripe",
				size = Vector3.new(13, 0.08, 3.8),
				cframe = CFrame.new(crossX, 0.62, sz),
				color = paintWhite,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = roadFolder,
			})
		end
	end

	-- Classic red cast-iron fire hydrants along the north sidewalk curb
	for _, hx in { -78, 18, 132 } do
		local hBase = Vector3.new(hx, 0, 88.5)
		local hydrantRed = Color3.fromRGB(196, 38, 34)
		CityModels.makeVerticalCylinder(
			"FireHydrantBody",
			CFrame.new(hBase + Vector3.new(0, 2.1, 0)),
			4.2,
			1.9,
			hydrantRed,
			Enum.Material.Metal,
			roadFolder,
			{
				attributes = {
					SurfaceKind = "Ledge",
					Climbable = true,
					District = district,
				},
			}
		)
		CityModels.makePart({
			name = "HydrantNozzles",
			size = Vector3.new(2.9, 0.75, 0.75),
			cframe = CFrame.new(hBase + Vector3.new(0, 2.9, 0)),
			color = Color3.fromRGB(214, 214, 218),
			material = Enum.Material.Metal,
			parent = roadFolder,
		})
		CityModels.makePart({
			name = "HydrantDome",
			size = Vector3.new(1.8, 1.4, 1.8),
			cframe = CFrame.new(hBase + Vector3.new(0, 4.3, 0)),
			color = hydrantRed,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Ball,
			parent = roadFolder,
			attributes = { SurfaceKind = "Ledge", District = district },
		})
	end
end

-- Sculpted car with identity-rotation Chassis PrimaryPart so NPCManager car:PivotTo(CFrame.new(pos))
-- moves the entire car smoothly along Main Street (X-axis) while preserving facingDir (+1 or -1)!
function CityModels.buildCar(
	parent: Instance,
	name: string,
	pos: Vector3,
	color: Color3,
	targetKind: string,
	facingDir: number,
	axis: ("X" | "Z")?
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local dir = if facingDir >= 0 then 1 else -1
	local isLuxury = targetKind == "ExpensiveCar"
	local trimDark = Color3.fromRGB(30, 32, 36)
	local alloy = Color3.fromRGB(204, 210, 218)
	local glassColor = Color3.fromRGB(152, 196, 220)

	local bodyAttrs = {
		TargetKind = targetKind,
		SurfaceKind = "Ledge",
		District = "MainStreet",
		CarAlarm = true,
	}
	local glassAttrs = {
		TargetKind = targetKind,
		IsGlass = true,
		District = "MainStreet",
		CarAlarm = true,
	}

	-- PrimaryPart Chassis: MUST keep pure CFrame.new(...) with zero rotation!
	local chassisCenter = pos + Vector3.new(0, 3.6, 0)
	local chassis = CityModels.makePart({
		name = "Chassis",
		size = Vector3.new(33.5, 4.2, 15.2),
		cframe = CFrame.new(chassisCenter),
		color = color,
		material = Enum.Material.Metal,
		reflectance = if isLuxury then 0.34 else 0.22,
		parent = model,
		attributes = bodyAttrs,
	})
	model.PrimaryPart = chassis

	-- Lower dark rocker skirt & front/rear bumpers
	CityModels.makePart({
		name = "UnderbodySkirt",
		size = Vector3.new(34.4, 1.1, 15.6),
		cframe = CFrame.new(pos + Vector3.new(0, 1.85, 0)),
		color = trimDark,
		material = Enum.Material.SmoothPlastic,
		parent = model,
		attributes = bodyAttrs,
	})

	-- Aerodynamic sloped wedge hood (flush on Chassis top Y=5.7 from cowl X=9.5 to nose X=16.7)
	local hoodYaw = if dir > 0 then -90 else 90
	CityModels.makeWedge({
		name = "AeroHood",
		size = Vector3.new(14.6, 0.85, 7.2),
		cframe = CFrame.new(pos + Vector3.new(dir * 13.1, 6.1, 0))
			* CFrame.Angles(0, math.rad(hoodYaw), 0),
		color = color,
		material = Enum.Material.Metal,
		reflectance = if isLuxury then 0.34 else 0.22,
		parent = model,
		attributes = bodyAttrs,
	})

	-- Sculpted rear trunk deck lid
	CityModels.makePart({
		name = "RearTrunkDeck",
		size = Vector3.new(4.2, 0.45, 14.4),
		cframe = CFrame.new(pos + Vector3.new(-dir * 14.5, 5.9, 0)),
		color = color,
		material = Enum.Material.Metal,
		reflectance = if isLuxury then 0.34 else 0.22,
		parent = model,
		attributes = bodyAttrs,
	})

	-- Cabin roof & pillars (seamlessly caps CabinSideGlass + FrontWindshield + RearWindow at Y=9.5)
	CityModels.makePart({
		name = "CabinRoof",
		size = Vector3.new(12.8, 0.6, 13.2),
		cframe = CFrame.new(pos + Vector3.new(-dir * 1.6, 9.75, 0)),
		color = color,
		material = Enum.Material.Metal,
		reflectance = if isLuxury then 0.34 else 0.22,
		parent = model,
		attributes = bodyAttrs,
	})

	-- Tinted glass cabin core (side windows, X in [-7.9, +4.7] for dir=1, Y in [5.7, 9.5])
	CityModels.makePart({
		name = "CabinSideGlass",
		size = Vector3.new(12.6, 3.8, 13.6),
		cframe = CFrame.new(pos + Vector3.new(-dir * 1.6, 7.6, 0)),
		color = glassColor,
		material = Enum.Material.Glass,
		transparency = 0.36,
		reflectance = 0.42,
		collisionGroup = "GlassPane",
		parent = model,
		attributes = glassAttrs,
	})

	-- Sloped front windshield (X in [4.7, 9.5]) & rear glass window (X in [-12.5, -7.9])
	CityModels.makeWedge({
		name = "FrontWindshield",
		size = Vector3.new(13.4, 3.8, 4.8),
		cframe = CFrame.new(pos + Vector3.new(dir * 7.1, 7.6, 0))
			* CFrame.Angles(0, math.rad(hoodYaw), 0),
		color = glassColor,
		material = Enum.Material.Glass,
		transparency = 0.34,
		reflectance = 0.45,
		collisionGroup = "GlassPane",
		parent = model,
		attributes = glassAttrs,
	})
	local rearYaw = if dir > 0 then 90 else -90
	CityModels.makeWedge({
		name = "RearWindow",
		size = Vector3.new(13.2, 3.8, 4.6),
		cframe = CFrame.new(pos + Vector3.new(-dir * 10.2, 7.6, 0))
			* CFrame.Angles(0, math.rad(rearYaw), 0),
		color = glassColor,
		material = Enum.Material.Glass,
		transparency = 0.36,
		reflectance = 0.42,
		collisionGroup = "GlassPane",
		parent = model,
		attributes = glassAttrs,
	})

	-- B-pillars & side mirrors
	for _, zSide in { -6.9, 6.9 } do
		CityModels.makePart({
			name = "BPillar",
			size = Vector3.new(1.1, 4.0, 0.35),
			cframe = CFrame.new(pos + Vector3.new(-dir * 1.5, 7.6, zSide)),
			color = trimDark,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = model,
		})
		CityModels.makePart({
			name = "SideMirror",
			size = Vector3.new(1.1, 0.85, 1.5),
			cframe = CFrame.new(pos + Vector3.new(dir * 5.2, 6.4, zSide * 1.15)),
			color = color,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = model,
		})
	end

	-- Front grille, glowing LED headlights & ruby taillights
	CityModels.makePart({
		name = "FrontGrille",
		size = Vector3.new(0.45, 2.1, 8.6),
		cframe = CFrame.new(pos + Vector3.new(dir * 16.9, 3.4, 0)),
		color = trimDark,
		material = Enum.Material.DiamondPlate,
		canCollide = false,
		parent = model,
	})
	for _, lz in { -5.4, 5.4 } do
		CityModels.makePart({
			name = "Headlight",
			size = Vector3.new(0.5, 1.2, 2.6),
			cframe = CFrame.new(pos + Vector3.new(dir * 16.85, 4.3, lz)),
			color = Color3.fromRGB(255, 246, 214),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = model,
		})
		CityModels.makePart({
			name = "Taillight",
			size = Vector3.new(0.5, 1.2, 3.2),
			cframe = CFrame.new(pos + Vector3.new(-dir * 16.85, 4.4, lz)),
			color = Color3.fromRGB(235, 36, 36),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = model,
		})
	end

	-- Sport rear wing spoiler & chrome exhausts on luxury parked cars!
	if isLuxury then
		for _, sz in { -4.4, 4.4 } do
			CityModels.makePart({
				name = "SpoilerStrut",
				size = Vector3.new(1.8, 1.8, 0.45),
				cframe = CFrame.new(pos + Vector3.new(-dir * 15.2, 6.4, sz)),
				color = trimDark,
				material = Enum.Material.Metal,
				parent = model,
				attributes = bodyAttrs,
			})
		end
		CityModels.makePart({
			name = "RearSpoilerWing",
			size = Vector3.new(3.2, 0.45, 14.4),
			cframe = CFrame.new(pos + Vector3.new(-dir * 15.5, 7.45, 0)),
			color = color,
			material = Enum.Material.Metal,
			reflectance = 0.35,
			parent = model,
			attributes = bodyAttrs,
		})
	end

	-- 4 sculpted wheels (rubber tires + alloy rims, axles along Z so they roll along X)
	for _, wx in { -10.5, 10.5 } do
		for _, wz in { -7.6, 7.6 } do
			local wheelCenter = pos + Vector3.new(wx, 2.4, wz)
			CityModels.makePart({
				name = "WheelTire",
				size = Vector3.new(2.2, 4.8, 4.8),
				cframe = CFrame.new(wheelCenter) * CFrame.Angles(0, math.rad(90), 0),
				color = trimDark,
				material = Enum.Material.SmoothPlastic,
				shape = Enum.PartType.Cylinder,
				parent = model,
			})
			CityModels.makePart({
				name = "AlloyRim",
				size = Vector3.new(2.32, 3.1, 3.1),
				cframe = CFrame.new(wheelCenter) * CFrame.Angles(0, math.rad(90), 0),
				color = alloy,
				material = Enum.Material.Metal,
				reflectance = 0.3,
				shape = Enum.PartType.Cylinder,
				canCollide = false,
				parent = model,
			})
		end
	end

	if axis == "Z" then
		local piv = model:GetPivot()
		model:PivotTo(CFrame.new(piv.Position) * CFrame.Angles(0, math.rad(-90), 0))
	end

	return model
end

function CityModels.buildUtilityPole(
	parent: Instance,
	idx: number,
	polePos: Vector3,
	district: DistrictId
)
	local poleFolder = Instance.new("Folder")
	poleFolder.Name = `UtilityPoleAssembly_{idx}`
	poleFolder.Parent = parent

	local woodPole = Color3.fromRGB(88, 64, 46)
	local crossWood = Color3.fromRGB(98, 72, 52)
	local steelGray = Color3.fromRGB(114, 120, 128)

	-- Main creosote timber pole
	CityModels.makeVerticalCylinder(
		`UtilityPole_{idx}`,
		CFrame.new(polePos + Vector3.new(0, 23, 0)),
		46,
		2.5,
		woodPole,
		Enum.Material.Wood,
		poleFolder,
		{
			attributes = {
				Climbable = true,
				SurfaceKind = "Branch",
				District = district,
			},
		}
	)

	-- Primary crossarm at Y = 44 (kept unobstructed on top so Crow spawn at (0, 48, 88) perches cleanly!)
	CityModels.makePart({
		name = `PoleCrossbar_{idx}`,
		size = Vector3.new(12.6, 1.4, 1.4),
		cframe = CFrame.new(polePos + Vector3.new(0, 44, 0)),
		color = crossWood,
		material = Enum.Material.Wood,
		parent = poleFolder,
		attributes = {
			SurfaceKind = "Wire",
			Climbable = true,
			District = district,
		},
	})

	-- Diagonal metal V-braces under crossarm
	for _, s in { -1, 1 } do
		CityModels.makeSpanCylinder(
			"CrossarmBrace",
			polePos + Vector3.new(0, 41.2, 0),
			polePos + Vector3.new(s * 3.8, 43.6, 0),
			0.3,
			steelGray,
			Enum.Material.Metal,
			poleFolder,
			{ canCollide = false }
		)
	end

	-- Green glass pin insulators (CanCollide = false so birds never snag when landing on crossbar!)
	for _, ix in { -5.2, 0, 5.2 } do
		CityModels.makeVerticalCylinder(
			"GlassInsulator",
			CFrame.new(polePos + Vector3.new(ix, 45.0, 0)),
			0.85,
			0.85,
			Color3.fromRGB(72, 186, 146),
			Enum.Material.Glass,
			poleFolder,
			{
				transparency = 0.28,
				reflectance = 0.35,
				canCollide = false,
			}
		)
	end

	-- Pole-mounted gray cylindrical electrical transformer on odd poles
	if idx % 2 == 1 then
		local tfCenter = polePos + Vector3.new(0, 33.5, -2.3)
		CityModels.makeVerticalCylinder(
			"PoleTransformer",
			CFrame.new(tfCenter),
			5.4,
			3.2,
			steelGray,
			Enum.Material.Metal,
			poleFolder,
			{
				attributes = {
					SurfaceKind = "Ledge",
					Climbable = true,
					District = district,
				},
			}
		)
		for _, bx in { -0.7, 0.7 } do
			CityModels.makeVerticalCylinder(
				"PorcelainBushing",
				CFrame.new(tfCenter + Vector3.new(bx, 3.2, 0)),
				1.2,
				0.55,
				Color3.fromRGB(222, 224, 228),
				Enum.Material.SmoothPlastic,
				poleFolder,
				{ canCollide = false }
			)
		end
	end
end

function CityModels.buildPowerLineSpan(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	district: DistrictId
)
	local delta = b - a
	local horiz = Vector3.new(delta.X, 0, delta.Z)
	local perp = if horiz.Magnitude > 0.01
		then horiz.Unit:Cross(Vector3.yAxis).Unit
		else Vector3.xAxis

	-- 3 parallel phase conductors across the crossarms
	for _, offset in { -5.0, 0, 5.0 } do
		local pA = a + perp * offset
		local pB = b + perp * offset
		local dist = (pB - pA).Magnitude
		local mid = (pA + pB) * 0.5
		CityModels.makePart({
			name = "PowerLineWire",
			size = Vector3.new(0.6, 0.6, dist),
			cframe = CFrame.lookAt(mid, pB),
			color = Color3.fromRGB(28, 30, 34),
			material = Enum.Material.Metal,
			parent = parent,
			attributes = {
				SurfaceKind = "Wire",
				Climbable = true,
				District = district,
			},
		})
	end
end

-- ============================================================================
-- 8. UNDERGROUND SEWER NETWORK & SLOTTED CAST-IRON CURB GRATES
-- ============================================================================
function CityModels.buildSewerNetwork(root: Instance)
	-- Contract: Workspace.City.SewerNetwork MUST contain StormGrate BaseParts as direct children
	-- with SewerGrate = true and CollisionGroup = "SewerGrate"!
	local sewerFolder = Instance.new("Folder")
	sewerFolder.Name = "SewerNetwork"
	sewerFolder.Parent = root

	local archFolder = Instance.new("Folder")
	archFolder.Name = "SewerArchitecture"
	archFolder.Parent = sewerFolder

	local sewerBrick = Color3.fromRGB(92, 64, 54)
	local dampConcrete = Color3.fromRGB(70, 74, 72)
	local darkCeiling = Color3.fromRGB(48, 50, 52)
	local rustyPipe = Color3.fromRGB(126, 72, 46)

	-- Dry brick/concrete walkways on North (Z = -58) and South (Z = 82) sides, separated by central water channel at Z = 14
	-- Grate landing pads are at (-108,-68), (0,86), (118,62), (-42,-8) — ALL safely on dry Y = -13 walkways!
	CityModels.makePart({
		name = "SewerWalkwayNorth",
		size = Vector3.new(340, 2, 132),
		cframe = CFrame.new(0, -14, -58),
		color = dampConcrete,
		material = Enum.Material.Concrete,
		parent = archFolder,
		attributes = { SurfaceKind = "Ground", District = "AlleyYard" },
	})
	CityModels.makePart({
		name = "SewerWalkwaySouth",
		size = Vector3.new(340, 2, 124),
		cframe = CFrame.new(0, -14, 82),
		color = dampConcrete,
		material = Enum.Material.Concrete,
		parent = archFolder,
		attributes = { SurfaceKind = "Ground", District = "AlleyYard" },
	})

	-- Recessed central sewer water channel (Z = 8..20, shallow enough for Rats to splash across or take bridges)
	CityModels.makePart({
		name = "SewerChannelBed",
		size = Vector3.new(340, 1.4, 16),
		cframe = CFrame.new(0, -14.7, 14),
		color = Color3.fromRGB(44, 50, 48),
		material = Enum.Material.Slate,
		parent = archFolder,
		attributes = { SurfaceKind = "Ground", District = "AlleyYard" },
	})
	CityModels.makePart({
		name = "SewerChannelWater",
		size = Vector3.new(338, 0.7, 15.6),
		cframe = CFrame.new(0, -13.65, 14),
		color = Color3.fromRGB(54, 112, 96),
		material = Enum.Material.Glass,
		transparency = 0.32,
		reflectance = 0.25,
		canCollide = false,
		parent = archFolder,
	})

	-- 4 arched stone footbridges spanning across the central sewer channel
	for _, bx in { -110, -42, 24, 112 } do
		CityModels.makePart({
			name = "SewerFootbridge",
			size = Vector3.new(10, 0.6, 18),
			cframe = CFrame.new(bx, -12.9, 14),
			color = sewerBrick,
			material = Enum.Material.Brick,
			parent = archFolder,
			attributes = { SurfaceKind = "Ground", District = "AlleyYard" },
		})
	end

	-- Perimeter vaulted brick walls & ceiling ribs
	for _, wz in { -123, 143 } do
		CityModels.makePart({
			name = "SewerWallZ",
			size = Vector3.new(342, 9.5, 3),
			cframe = CFrame.new(0, -8.5, wz),
			color = sewerBrick,
			material = Enum.Material.Brick,
			parent = archFolder,
		})
	end
	for _, wx in { -170, 170 } do
		CityModels.makePart({
			name = "SewerWallX",
			size = Vector3.new(3, 9.5, 266),
			cframe = CFrame.new(wx, -8.5, 10),
			color = sewerBrick,
			material = Enum.Material.Brick,
			parent = archFolder,
		})
	end

	-- Vaulted brick support pillars, ceiling beams & warm industrial bulkhead lights
	for px = -135, 135, 54 do
		CityModels.makePart({
			name = "SewerCeilingRib",
			size = Vector3.new(3.5, 1.4, 262),
			cframe = CFrame.new(px, -4.6, 10),
			color = darkCeiling,
			material = Enum.Material.Concrete,
			parent = archFolder,
		})
		for _, pz in { -78, -18, 46, 102 } do
			CityModels.makePart({
				name = "SewerBrickPillar",
				size = Vector3.new(4.2, 9.2, 4.2),
				cframe = CFrame.new(px, -8.5, pz),
				color = sewerBrick,
				material = Enum.Material.Brick,
				parent = archFolder,
			})
			-- Warm caged industrial bulkhead lamp
			local lamp = CityModels.makePart({
				name = "BulkheadLight",
				size = Vector3.new(0.7, 1.2, 0.9),
				cframe = CFrame.new(px + 2.3, -6.4, pz),
				color = Color3.fromRGB(255, 194, 112),
				material = Enum.Material.Neon,
				canCollide = false,
				parent = archFolder,
			})
			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(255, 188, 108)
			pl.Brightness = 1.6
			pl.Range = 46
			pl.Shadows = false
			pl.Parent = lamp
		end
	end

	-- Rusty overhead utility pipes & red valve wheels running down the sewer ceiling
	for _, pipeZ in { -44, 6, 56 } do
		CityModels.makeSpanCylinder(
			"OverheadSewerPipe",
			Vector3.new(-166, -5.6, pipeZ),
			Vector3.new(166, -5.6, pipeZ),
			1.6,
			rustyPipe,
			Enum.Material.CorrodedMetal,
			archFolder,
			{ attributes = { SurfaceKind = "Branch", Climbable = true, District = "AlleyYard" } }
		)
	end

	-- 4 Slotted Cast-Iron Storm Grates (DIRECT children of SewerNetwork!)
	local gratePositions = {
		Vector3.new(-108, 0.35, -68), -- Alley Yard
		Vector3.new(0, 0.45, 86), -- Park Curb
		Vector3.new(118, 0.35, 62), -- Cafe Curb
		Vector3.new(-42, 0.55, -8), -- Park Center Drain
	}
	local castIron = Color3.fromRGB(44, 48, 52)
	for i, gPos in gratePositions do
		-- Direct child sensor/collider required by GroundController.luau
		CityModels.makePart({
			name = `StormGrate_{i}`,
			size = Vector3.new(6.6, 0.8, 6.6),
			cframe = CFrame.new(gPos),
			color = Color3.fromRGB(16, 18, 20),
			material = Enum.Material.Metal,
			transparency = 0.25,
			collisionGroup = "SewerGrate",
			parent = sewerFolder,
			attributes = { SewerGrate = true },
		})

		-- Slotted cast-iron curb grate frame & bars (all in SewerGrate collision group so Rats pass cleanly!)
		for _, side in { -3.0, 3.0 } do
			CityModels.makePart({
				name = "GrateFrameX",
				size = Vector3.new(6.6, 0.9, 0.6),
				cframe = CFrame.new(gPos + Vector3.new(0, 0.06, side)),
				color = castIron,
				material = Enum.Material.Metal,
				collisionGroup = "SewerGrate",
				parent = archFolder,
			})
			CityModels.makePart({
				name = "GrateFrameZ",
				size = Vector3.new(0.6, 0.9, 5.4),
				cframe = CFrame.new(gPos + Vector3.new(side, 0.06, 0)),
				color = castIron,
				material = Enum.Material.Metal,
				collisionGroup = "SewerGrate",
				parent = archFolder,
			})
		end
		for slot = -2, 2 do
			CityModels.makePart({
				name = "GrateIronBar",
				size = Vector3.new(5.4, 0.88, 0.48),
				cframe = CFrame.new(gPos + Vector3.new(0, 0.06, slot * 1.05)),
				color = castIron,
				material = Enum.Material.DiamondPlate,
				collisionGroup = "SewerGrate",
				parent = archFolder,
			})
		end

		-- Daylight beacon shaft & brick catch-basin column below each grate so Rats spot exits underground!
		local shaftLight = CityModels.makePart({
			name = `GrateLightBeacon_{i}`,
			size = Vector3.new(3.6, 0.3, 3.6),
			cframe = CFrame.new(gPos.X, -4.15, gPos.Z),
			color = Color3.fromRGB(214, 236, 255),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = archFolder,
		})
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Color = Color3.fromRGB(216, 238, 255)
		spot.Brightness = 2.4
		spot.Angle = 62
		spot.Range = 16
		spot.Parent = shaftLight

		-- Brick catch-basin pad & access ramp on sewer floor
		CityModels.makePart({
			name = `GrateLandingPad_{i}`,
			size = Vector3.new(7.5, 0.3, 7.5),
			cframe = CFrame.new(gPos.X, -12.9, gPos.Z),
			color = Color3.fromRGB(116, 112, 102),
			material = Enum.Material.Cobblestone,
			parent = archFolder,
			attributes = { SurfaceKind = "Ground", District = "AlleyYard" },
		})
	end
end

-- ============================================================================
-- 9. GLOSSY EMERALD-GREEN FLAPPY BIRD PIPE COURSE
-- ============================================================================
function CityModels.buildFlappyPipeCourse(root: Instance): { BasePart }
	-- Contract: Workspace.City.FlappyBirdCourse MUST contain PipeGate_1..10 as direct children
	-- with attribute PipeGateIndex = i!
	local pipeFolder = Instance.new("Folder")
	pipeFolder.Name = "FlappyBirdCourse"
	pipeFolder.Parent = root

	local decorFolder = Instance.new("Folder")
	decorFolder.Name = "PipeStructures"
	decorFolder.Parent = pipeFolder

	local pipeGates: { BasePart } = {}
	local emerald = Color3.fromRGB(48, 184, 64)
	local emeraldLip = Color3.fromRGB(58, 198, 74)
	local pipeMouth = Color3.fromRGB(16, 38, 20)

	for i = 1, 10 do
		local px = -140 + (i - 1) * 32
		local pz = -125
		local gapY = 58 + math.sin(i * 1.15) * 16
		local gapHalf = 11.5

		-- Bottom glossy cylindrical pipe + concrete pedestal + flanged collar lip
		local bottomLipTop = gapY - gapHalf
		local lipH = 3.6
		local shaftH = math.max(6, bottomLipTop - lipH)

		CityModels.makeVerticalCylinder(
			`PipePedestal_{i}`,
			CFrame.new(px, 0.9, pz),
			1.8,
			12.2,
			Color3.fromRGB(142, 144, 148),
			Enum.Material.Concrete,
			decorFolder,
			{ attributes = { SurfaceKind = "Ledge", District = "CentralPark" } }
		)
		CityModels.makeVerticalCylinder(
			`PipeBottom_{i}`,
			CFrame.new(px, shaftH * 0.5, pz),
			shaftH,
			9.2,
			emerald,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{
				reflectance = 0.2,
				attributes = { SurfaceKind = "Ledge", District = "CentralPark" },
			}
		)
		CityModels.makeVerticalCylinder(
			`PipeBottomLip_{i}`,
			CFrame.new(px, bottomLipTop - lipH * 0.5, pz),
			lipH,
			11.2,
			emeraldLip,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{
				reflectance = 0.22,
				attributes = {
					SurfaceKind = "Ledge",
					District = "CentralPark",
					NestSpot = true,
				},
			}
		)
		CityModels.makeVerticalCylinder(
			`PipeBottomMouth_{i}`,
			CFrame.new(px, bottomLipTop - 0.08, pz),
			0.25,
			8.6,
			pipeMouth,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{ canCollide = false }
		)

		-- Top glossy cylindrical pipe + wider flanged collar lip + upper sky gantry ring
		local topLipBottom = gapY + gapHalf
		local topH = 48
		local topShaftStart = topLipBottom + lipH
		local topShaftH = topH - lipH

		CityModels.makeVerticalCylinder(
			`PipeTopLip_{i}`,
			CFrame.new(px, topLipBottom + lipH * 0.5, pz),
			lipH,
			11.2,
			emeraldLip,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{ reflectance = 0.22 }
		)
		CityModels.makeVerticalCylinder(
			`PipeTopMouth_{i}`,
			CFrame.new(px, topLipBottom + 0.08, pz),
			0.25,
			8.6,
			pipeMouth,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{ canCollide = false }
		)
		CityModels.makeVerticalCylinder(
			`PipeTop_{i}`,
			CFrame.new(px, topShaftStart + topShaftH * 0.5, pz),
			topShaftH,
			9.2,
			emerald,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{
				reflectance = 0.2,
				attributes = { SurfaceKind = "Ledge", District = "CentralPark" },
			}
		)
		CityModels.makeVerticalCylinder(
			`PipeTopCap_{i}`,
			CFrame.new(px, topLipBottom + topH + 0.8, pz),
			1.6,
			10.6,
			emeraldLip,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{
				reflectance = 0.22,
				attributes = { SurfaceKind = "Ledge", District = "CentralPark" },
			}
		)

		-- Direct child invisible gate sensor required by BirdController.luau
		local gate = CityModels.makePart({
			name = `PipeGate_{i}`,
			size = Vector3.new(4, gapHalf * 2, 10),
			cframe = CFrame.new(px, gapY, pz),
			color = Color3.fromRGB(255, 255, 100),
			transparency = 1,
			canCollide = false,
			parent = pipeFolder,
			attributes = { PipeGateIndex = i },
		})
		table.insert(pipeGates, gate)
	end

	return pipeGates
end

-- ============================================================================
-- 10. PROCEDURAL METROPOLIS MULTI-BLOCK BUILDERS
-- ============================================================================
function CityModels.buildAlleyBlockDetails(parent: Instance, alley: CityLayout.AlleyPlan)
	local folder = Instance.new("Folder")
	folder.Name = "AlleyDetails"
	folder.Parent = parent

	local cx = alley.centerX
	local cz = alley.centerZ
	local halfGap = alley.width * 0.5
	local halfLen = alley.length * 0.5
	local pipeMetal = Color3.fromRGB(118, 124, 130)
	local copperPipe = Color3.fromRGB(138, 96, 72)

	local paveSize = if alley.axis == "X"
		then Vector3.new(alley.length + 12, 0.3, alley.width + 4)
		else Vector3.new(alley.width + 4, 0.3, alley.length + 12)
	CityModels.makePart({
		name = "AlleyPavement",
		size = paveSize,
		cframe = CFrame.new(cx, 0.15, cz),
		color = Color3.fromRGB(60, 62, 66),
		material = Enum.Material.Asphalt,
		parent = folder,
		attributes = { SurfaceKind = "Ground", District = alley.district },
	})

	-- Climbable vertical drainpipes & conduits up both flanking brick walls
	for i, alongFrac in { -0.6, -0.15, 0.25, 0.65 } do
		local side = if i % 2 == 1 then -1 else 1
		local along = alongFrac * halfLen
		local pipePos = if alley.axis == "X"
			then Vector3.new(cx + along, 0, cz + side * (halfGap - 1.2))
			else Vector3.new(cx + side * (halfGap - 1.2), 0, cz + along)
		local col = if i % 2 == 1 then pipeMetal else copperPipe
		CityModels.makeVerticalCylinder(
			`WallConduit_{i}`,
			CFrame.new(pipePos + Vector3.new(0, alley.wallHeight * 0.48, 0)),
			alley.wallHeight * 0.96,
			1.5,
			col,
			Enum.Material.Metal,
			folder,
			{
				attributes = {
					Climbable = true,
					SurfaceKind = "Branch",
					District = alley.district,
				},
			}
		)
	end

	-- Overhead Edison-bulb alley string lights spanning across the wind-tunnel canyon
	for strandIdx, alongFrac in { -0.45, 0.0, 0.45 } do
		local along = alongFrac * halfLen
		local yA = 28 + (strandIdx % 2) * 3
		local a = if alley.axis == "X"
			then Vector3.new(cx + along, yA, cz - halfGap + 1)
			else Vector3.new(cx - halfGap + 1, yA, cz + along)
		local b = if alley.axis == "X"
			then Vector3.new(cx + along + 3, yA - 1, cz + halfGap - 1)
			else Vector3.new(cx + halfGap - 1, yA - 1, cz + along + 3)

		CityModels.makeSpanCylinder(
			`AlleyStringWire_{strandIdx}`,
			a,
			b,
			0.35,
			Color3.fromRGB(28, 30, 34),
			Enum.Material.Metal,
			folder,
			{
				attributes = {
					SurfaceKind = "Wire",
					Climbable = true,
					District = alley.district,
				},
			}
		)
		for bulbIdx = 1, 4 do
			local bulbPos = a:Lerp(b, bulbIdx / 5) - Vector3.new(0, 0.7, 0)
			local bulb = CityModels.makePart({
				name = "AlleyBulb",
				size = Vector3.new(0.9, 1.1, 0.9),
				cframe = CFrame.new(bulbPos),
				color = Color3.fromRGB(255, 206, 132),
				material = Enum.Material.Neon,
				shape = Enum.PartType.Ball,
				canCollide = false,
				parent = folder,
			})
			if bulbIdx == 2 then
				local pl = Instance.new("PointLight")
				pl.Color = Color3.fromRGB(255, 198, 122)
				pl.Brightness = 1.3
				pl.Range = 36
				pl.Shadows = false
				pl.Parent = bulb
			end
		end
	end
end

function CityModels.buildRoadNetwork(root: Instance, plan: CityLayout.CityPlan)
	local netFolder = Instance.new("Folder")
	netFolder.Name = "RoadNetwork"
	netFolder.Parent = root

	local roadW = plan.roadWidth
	local halfRoad = roadW * 0.5
	local asphaltColor = Color3.fromRGB(48, 50, 54)
	local curbStone = Color3.fromRGB(178, 176, 170)
	local paintYellow = Color3.fromRGB(238, 194, 48)
	local paintWhite = Color3.fromRGB(242, 244, 246)
	local hydrantRed = Color3.fromRGB(196, 38, 34)
	local parkGrass = Color3.fromRGB(78, 144, 70)
	local pathStone = Color3.fromRGB(186, 180, 168)

	local function isPark(gx: number, gz: number): boolean
		local b = plan.blockMap[`{gx},{gz}`]
		return b ~= nil and b.kind == "GrandPark"
	end

	-- Tile concrete sidewalk base slabs per block (avoids 2048-stud single-part cap!)
	for _, blk in plan.blocks do
		CityModels.makePart({
			name = `BlockSidewalk_{blk.gx}_{blk.gz}`,
			size = Vector3.new(plan.cellPitch, 4, plan.cellPitch),
			cframe = CFrame.new(blk.centerX, -2, blk.centerZ),
			color = Color3.fromRGB(168, 166, 160),
			material = Enum.Material.Concrete,
			parent = netFolder,
			attributes = { SurfaceKind = "Ground", District = blk.district },
		})
	end

	-- Tiled outer perimeter sidewalk apron slabs
	local outerCenter = plan.halfExtent - roadW * 0.5
	for g = -plan.gridRadius, plan.gridRadius do
		local c = g * plan.cellPitch
		for _, side in { -1, 1 } do
			CityModels.makePart({
				name = "PerimeterApronX",
				size = Vector3.new(roadW + 32, 4, plan.cellPitch + roadW),
				cframe = CFrame.new(side * outerCenter, -2, c),
				color = Color3.fromRGB(168, 166, 160),
				material = Enum.Material.Concrete,
				parent = netFolder,
				attributes = { SurfaceKind = "Ground", District = "MainStreet" },
			})
			CityModels.makePart({
				name = "PerimeterApronZ",
				size = Vector3.new(plan.cellPitch + roadW, 4, roadW + 32),
				cframe = CFrame.new(c, -2, side * outerCenter),
				color = Color3.fromRGB(168, 166, 160),
				material = Enum.Material.Concrete,
				parent = netFolder,
				attributes = { SurfaceKind = "Ground", District = "MainStreet" },
			})
		end
	end

	-- Segmented East-West Boulevards & North-South Avenues:
	-- Skips interior Mega-Park seams so multi-block parks merge into one unbroken forest!
	for rIdx, zCoord in plan.roadCoords do
		local gzNorth = rIdx - (plan.gridRadius + 2)
		local gzSouth = gzNorth + 1
		for gx = -plan.gridRadius, plan.gridRadius do
			if not (isPark(gx, gzNorth) and isPark(gx, gzSouth)) then
				local segX = gx * plan.cellPitch
				CityModels.makePart({
					name = `BoulevardSeg_{rIdx}_{gx}`,
					size = Vector3.new(plan.blockSize, 0.6, roadW),
					cframe = CFrame.new(segX, 0.3, zCoord),
					color = asphaltColor,
					material = Enum.Material.Asphalt,
					parent = netFolder,
					attributes = { SurfaceKind = "Ground", District = "MainStreet" },
				})
				for d = -4, 4 do
					CityModels.makePart({
						name = "YellowDashX",
						size = Vector3.new(15, 0.08, 0.9),
						cframe = CFrame.new(segX + d * 34, 0.62, zCoord),
						color = paintYellow,
						material = Enum.Material.SmoothPlastic,
						canCollide = false,
						parent = netFolder,
					})
				end
			end
		end
	end

	for cIdx, xCoord in plan.roadCoords do
		local gxWest = cIdx - (plan.gridRadius + 2)
		local gxEast = gxWest + 1
		for gz = -plan.gridRadius, plan.gridRadius do
			if not (isPark(gxWest, gz) and isPark(gxEast, gz)) then
				local segZ = gz * plan.cellPitch
				CityModels.makePart({
					name = `AvenueSeg_{cIdx}_{gz}`,
					size = Vector3.new(roadW, 0.6, plan.blockSize),
					cframe = CFrame.new(xCoord, 0.3, segZ),
					color = asphaltColor,
					material = Enum.Material.Asphalt,
					parent = netFolder,
					attributes = { SurfaceKind = "Ground", District = "MainStreet" },
				})
				for d = -4, 4 do
					CityModels.makePart({
						name = "YellowDashZ",
						size = Vector3.new(0.9, 0.08, 15),
						cframe = CFrame.new(xCoord, 0.62, segZ + d * 34),
						color = paintYellow,
						material = Enum.Material.SmoothPlastic,
						canCollide = false,
						parent = netFolder,
					})
				end
			end
		end
	end

	-- Road intersection squares (every intersection EXCEPT 4-way Mega-Park forest heart!)
	for cIdx, xCoord in plan.roadCoords do
		local gxW = cIdx - (plan.gridRadius + 2)
		for rIdx, zCoord in plan.roadCoords do
			local gzN = rIdx - (plan.gridRadius + 2)
			local isFourWayPark = isPark(gxW, gzN)
				and isPark(gxW + 1, gzN)
				and isPark(gxW, gzN + 1)
				and isPark(gxW + 1, gzN + 1)
			if not isFourWayPark then
				CityModels.makePart({
					name = `Intersection_{cIdx}_{rIdx}`,
					size = Vector3.new(roadW, 0.6, roadW),
					cframe = CFrame.new(xCoord, 0.3, zCoord),
					color = asphaltColor,
					material = Enum.Material.Asphalt,
					parent = netFolder,
					attributes = { SurfaceKind = "Ground", District = "MainStreet" },
				})
			end
		end
	end

	-- Merged Mega-Park seamless grass meadows & connecting stone parkway promenades!
	for idx, seam in plan.megaParkSeams do
		CityModels.makePart({
			name = `MegaParkMeadow_{idx}`,
			size = Vector3.new(seam.sx, 0.5, seam.sz),
			cframe = CFrame.new(seam.x, 0.25, seam.z),
			color = parkGrass,
			material = Enum.Material.Grass,
			parent = netFolder,
			attributes = { SurfaceKind = "Ground", District = "CentralPark" },
		})
		if seam.kind == "Vertical" then
			CityModels.makePart({
				name = `MegaParkPromenadeEW_{idx}`,
				size = Vector3.new(seam.sx + 4, 0.12, 14),
				cframe = CFrame.new(seam.x, 0.53, seam.z),
				color = pathStone,
				material = Enum.Material.Cobblestone,
				parent = netFolder,
				attributes = { SurfaceKind = "Ground", District = "CentralPark" },
			})
		elseif seam.kind == "Horizontal" then
			CityModels.makePart({
				name = `MegaParkPromenadeNS_{idx}`,
				size = Vector3.new(14, 0.12, seam.sz + 4),
				cframe = CFrame.new(seam.x, 0.53, seam.z),
				color = pathStone,
				material = Enum.Material.Cobblestone,
				parent = netFolder,
				attributes = { SurfaceKind = "Ground", District = "CentralPark" },
			})
		end
	end

	-- Per-block raised sidewalk curbs (ONLY on edges bordering real streets!), crosswalks & hydrants
	for _, blk in plan.blocks do
		local halfB = plan.blockSize * 0.5
		local thisIsPark = blk.kind == "GrandPark"

		if not (thisIsPark and isPark(blk.gx, blk.gz - 1)) then
			CityModels.makePart({
				name = "BlockCurbNorth",
				size = Vector3.new(plan.blockSize, 1.0, 2.4),
				cframe = CFrame.new(blk.centerX, 0.5, blk.centerZ - (halfB - 1.2)),
				color = curbStone,
				material = Enum.Material.Concrete,
				parent = netFolder,
				attributes = { SurfaceKind = "Ground", District = blk.district },
			})
		end
		if not (thisIsPark and isPark(blk.gx, blk.gz + 1)) then
			CityModels.makePart({
				name = "BlockCurbSouth",
				size = Vector3.new(plan.blockSize, 1.0, 2.4),
				cframe = CFrame.new(blk.centerX, 0.5, blk.centerZ + (halfB - 1.2)),
				color = curbStone,
				material = Enum.Material.Concrete,
				parent = netFolder,
				attributes = { SurfaceKind = "Ground", District = blk.district },
			})
			local southRoadZ = blk.centerZ + halfB + halfRoad
			local crossX = blk.centerX + halfB - 12
			for stripe = -3, 3 do
				CityModels.makePart({
					name = "CrosswalkStripe",
					size = Vector3.new(12, 0.08, 3.8),
					cframe = CFrame.new(crossX, 0.62, southRoadZ + stripe * 9.2),
					color = paintWhite,
					material = Enum.Material.SmoothPlastic,
					canCollide = false,
					parent = netFolder,
				})
			end
		end
		if not (thisIsPark and isPark(blk.gx - 1, blk.gz)) then
			CityModels.makePart({
				name = "BlockCurbWest",
				size = Vector3.new(2.4, 1.0, plan.blockSize - 4.8),
				cframe = CFrame.new(blk.centerX - (halfB - 1.2), 0.5, blk.centerZ),
				color = curbStone,
				material = Enum.Material.Concrete,
				parent = netFolder,
				attributes = { SurfaceKind = "Ground", District = blk.district },
			})
		end
		if not (thisIsPark and isPark(blk.gx + 1, blk.gz)) then
			CityModels.makePart({
				name = "BlockCurbEast",
				size = Vector3.new(2.4, 1.0, plan.blockSize - 4.8),
				cframe = CFrame.new(blk.centerX + (halfB - 1.2), 0.5, blk.centerZ),
				color = curbStone,
				material = Enum.Material.Concrete,
				parent = netFolder,
				attributes = { SurfaceKind = "Ground", District = blk.district },
			})
		end

		-- Corner fire hydrant only on non-merged street corners
		if not (thisIsPark and (isPark(blk.gx + 1, blk.gz) or isPark(blk.gx, blk.gz + 1))) then
			local hBase = Vector3.new(blk.centerX + halfB - 8, 0, blk.centerZ + halfB - 6)
			CityModels.makeVerticalCylinder(
				"FireHydrantBody",
				CFrame.new(hBase + Vector3.new(0, 2.1, 0)),
				4.2,
				1.9,
				hydrantRed,
				Enum.Material.Metal,
				netFolder,
				{
					attributes = {
						SurfaceKind = "Ledge",
						Climbable = true,
						District = blk.district,
					},
				}
			)
			CityModels.makePart({
				name = "HydrantDome",
				size = Vector3.new(1.8, 1.4, 1.8),
				cframe = CFrame.new(hBase + Vector3.new(0, 4.3, 0)),
				color = hydrantRed,
				material = Enum.Material.Metal,
				shape = Enum.PartType.Ball,
				parent = netFolder,
				attributes = { SurfaceKind = "Ledge", District = blk.district },
			})
		end
	end
end

function CityModels.buildProceduralSewerNetwork(root: Instance, plan: CityLayout.CityPlan)
	local sewerFolder = Instance.new("Folder")
	sewerFolder.Name = "SewerNetwork"
	sewerFolder.Parent = root

	local archFolder = Instance.new("Folder")
	archFolder.Name = "SewerArchitecture"
	archFolder.Parent = sewerFolder

	local sewerBrick = Color3.fromRGB(92, 64, 54)
	local dampConcrete = Color3.fromRGB(70, 74, 72)
	local rustyPipe = Color3.fromRGB(126, 72, 46)
	local castIron = Color3.fromRGB(44, 48, 52)
	local tunnelWidth = 72

	-- Interconnected grid of underground vaulted sewer tunnels beneath the inner avenues & boulevards!
	for idx, corr in plan.sewerCorridors do
		local len = math.min(2040, corr.length)
		local floorSize = if corr.axis == "X"
			then Vector3.new(len, 2, tunnelWidth)
			else Vector3.new(tunnelWidth, 2, len)
		local floorPos = if corr.axis == "X"
			then Vector3.new(0, -14, corr.coord)
			else Vector3.new(corr.coord, -14, 0)

		CityModels.makePart({
			name = `SewerWalkway_{corr.axis}_{idx}`,
			size = floorSize,
			cframe = CFrame.new(floorPos),
			color = dampConcrete,
			material = Enum.Material.Concrete,
			parent = archFolder,
			attributes = { SurfaceKind = "Ground", District = "AlleyYard" },
		})

		-- Shallow glowing green sewer stream down the center of each corridor
		local waterSize = if corr.axis == "X"
			then Vector3.new(len - 8, 0.35, 10)
			else Vector3.new(10, 0.35, len - 8)
		CityModels.makePart({
			name = `SewerWater_{corr.axis}_{idx}`,
			size = waterSize,
			cframe = CFrame.new(floorPos + Vector3.new(0, 1.05, 0)),
			color = Color3.fromRGB(54, 118, 98),
			material = Enum.Material.Glass,
			transparency = 0.35,
			canCollide = false,
			parent = archFolder,
		})

		-- Overhead rusty climbable pipe along each sewer tunnel
		local pipeA = if corr.axis == "X"
			then Vector3.new(-len * 0.48, -5.6, corr.coord + 16)
			else Vector3.new(corr.coord + 16, -5.6, -len * 0.48)
		local pipeB = if corr.axis == "X"
			then Vector3.new(len * 0.48, -5.6, corr.coord + 16)
			else Vector3.new(corr.coord + 16, -5.6, len * 0.48)
		CityModels.makeSpanCylinder(
			`OverheadSewerPipe_{idx}`,
			pipeA,
			pipeB,
			1.6,
			rustyPipe,
			Enum.Material.CorrodedMetal,
			archFolder,
			{ attributes = { SurfaceKind = "Branch", Climbable = true, District = "AlleyYard" } }
		)

		-- Warm bulkhead lamps spaced every 188 studs along the tunnel
		for step = -3, 3 do
			local along = step * 188
			local lampPos = if corr.axis == "X"
				then Vector3.new(along, -6.2, corr.coord - 24)
				else Vector3.new(corr.coord - 24, -6.2, along)
			local lamp = CityModels.makePart({
				name = "BulkheadLight",
				size = Vector3.new(0.9, 1.2, 0.9),
				cframe = CFrame.new(lampPos),
				color = Color3.fromRGB(255, 194, 112),
				material = Enum.Material.Neon,
				canCollide = false,
				parent = archFolder,
			})
			local pl = Instance.new("PointLight")
			pl.Color = Color3.fromRGB(255, 188, 108)
			pl.Brightness = 1.6
			pl.Range = 56
			pl.Shadows = false
			pl.Parent = lamp

			-- Vaulted brick support pillar beside each lamp
			CityModels.makePart({
				name = "SewerBrickPillar",
				size = Vector3.new(4.2, 9.2, 4.2),
				cframe = CFrame.new(lampPos.X, -8.5, lampPos.Z),
				color = sewerBrick,
				material = Enum.Material.Brick,
				parent = archFolder,
			})
		end
	end

	-- Extend initial sewer tunnels to +/-1140 so they link seamlessly with streamed outer sewer chunks!
	for idx, corr in plan.sewerCorridors do
		for _, sign in { -1, 1 } do
			local extCenter = sign * 912
			local extSize = if corr.axis == "X"
				then Vector3.new(456, 2, tunnelWidth)
				else Vector3.new(tunnelWidth, 2, 456)
			local extPos = if corr.axis == "X"
				then Vector3.new(extCenter, -14, corr.coord)
				else Vector3.new(corr.coord, -14, extCenter)
			CityModels.makePart({
				name = `SewerWalkwayExt_{corr.axis}_{idx}_{sign}`,
				size = extSize,
				cframe = CFrame.new(extPos),
				color = dampConcrete,
				material = Enum.Material.Concrete,
				parent = archFolder,
				attributes = { SurfaceKind = "Ground", District = "AlleyYard" },
			})
		end
	end

	-- Slotted Cast-Iron Storm Grates across all quadrants (DIRECT children of SewerNetwork!)
	for i, g in plan.stormGrates do
		local gPos = Vector3.new(g.x, g.y, g.z)
		CityModels.makePart({
			name = `StormGrate_{i}`,
			size = Vector3.new(6.6, 0.8, 6.6),
			cframe = CFrame.new(gPos),
			color = Color3.fromRGB(16, 18, 20),
			material = Enum.Material.Metal,
			transparency = 0.25,
			collisionGroup = "SewerGrate",
			parent = sewerFolder,
			attributes = { SewerGrate = true },
		})

		for slot = -2, 2 do
			CityModels.makePart({
				name = "GrateIronBar",
				size = Vector3.new(5.8, 0.88, 0.5),
				cframe = CFrame.new(gPos + Vector3.new(0, 0.06, slot * 1.1)),
				color = castIron,
				material = Enum.Material.DiamondPlate,
				collisionGroup = "SewerGrate",
				parent = archFolder,
			})
		end

		local shaftLight = CityModels.makePart({
			name = `GrateLightBeacon_{i}`,
			size = Vector3.new(3.6, 0.3, 3.6),
			cframe = CFrame.new(gPos.X, -4.15, gPos.Z),
			color = Color3.fromRGB(214, 236, 255),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = archFolder,
		})
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Color = Color3.fromRGB(216, 238, 255)
		spot.Brightness = 2.4
		spot.Angle = 62
		spot.Range = 16
		spot.Parent = shaftLight

		CityModels.makePart({
			name = `GrateLandingPad_{i}`,
			size = Vector3.new(7.5, 0.3, 7.5),
			cframe = CFrame.new(gPos.X, -12.9, gPos.Z),
			color = Color3.fromRGB(116, 112, 102),
			material = Enum.Material.Cobblestone,
			parent = archFolder,
			attributes = { SurfaceKind = "Ground", District = g.district },
		})
	end
end

function CityModels.buildProceduralPipeCourse(
	root: Instance,
	gates: { CityLayout.PipeGatePlan }
): { BasePart }
	local pipeFolder = Instance.new("Folder")
	pipeFolder.Name = "FlappyBirdCourse"
	pipeFolder.Parent = root

	local decorFolder = Instance.new("Folder")
	decorFolder.Name = "PipeStructures"
	decorFolder.Parent = pipeFolder

	local pipeGates: { BasePart } = {}
	local emerald = Color3.fromRGB(48, 184, 64)
	local emeraldLip = Color3.fromRGB(58, 198, 74)
	local pipeMouth = Color3.fromRGB(16, 38, 20)
	local gapHalf = 12.0
	local lipH = 3.6
	local topH = 52

	for _, g in gates do
		local i = g.index
		local px = g.x
		local pz = g.z
		local gapY = g.gapY

		local bottomLipTop = gapY - gapHalf
		local shaftH = math.max(6, bottomLipTop - lipH)

		CityModels.makeVerticalCylinder(
			`PipePedestal_{i}`,
			CFrame.new(px, 0.9, pz),
			1.8,
			12.2,
			Color3.fromRGB(142, 144, 148),
			Enum.Material.Concrete,
			decorFolder,
			{ attributes = { SurfaceKind = "Ledge", District = "CentralPark" } }
		)
		CityModels.makeVerticalCylinder(
			`PipeBottom_{i}`,
			CFrame.new(px, shaftH * 0.5, pz),
			shaftH,
			9.2,
			emerald,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{
				reflectance = 0.2,
				attributes = { SurfaceKind = "Ledge", District = "CentralPark" },
			}
		)
		CityModels.makeVerticalCylinder(
			`PipeBottomLip_{i}`,
			CFrame.new(px, bottomLipTop - lipH * 0.5, pz),
			lipH,
			11.2,
			emeraldLip,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{
				reflectance = 0.22,
				attributes = { SurfaceKind = "Ledge", District = "CentralPark", NestSpot = true },
			}
		)
		CityModels.makeVerticalCylinder(
			`PipeBottomMouth_{i}`,
			CFrame.new(px, bottomLipTop - 0.08, pz),
			0.25,
			8.6,
			pipeMouth,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{ canCollide = false }
		)

		local topLipBottom = gapY + gapHalf
		local topShaftStart = topLipBottom + lipH
		local topShaftH = topH - lipH

		CityModels.makeVerticalCylinder(
			`PipeTopLip_{i}`,
			CFrame.new(px, topLipBottom + lipH * 0.5, pz),
			lipH,
			11.2,
			emeraldLip,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{ reflectance = 0.22 }
		)
		CityModels.makeVerticalCylinder(
			`PipeTopMouth_{i}`,
			CFrame.new(px, topLipBottom + 0.08, pz),
			0.25,
			8.6,
			pipeMouth,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{ canCollide = false }
		)
		CityModels.makeVerticalCylinder(
			`PipeTop_{i}`,
			CFrame.new(px, topShaftStart + topShaftH * 0.5, pz),
			topShaftH,
			9.2,
			emerald,
			Enum.Material.SmoothPlastic,
			decorFolder,
			{
				reflectance = 0.2,
				attributes = { SurfaceKind = "Ledge", District = "CentralPark" },
			}
		)

		local gateSize = if g.axis == "X"
			then Vector3.new(4, gapHalf * 2, 11)
			else Vector3.new(11, gapHalf * 2, 4)
		local gate = CityModels.makePart({
			name = `PipeGate_{i}`,
			size = gateSize,
			cframe = CFrame.new(px, gapY, pz),
			color = Color3.fromRGB(255, 255, 100),
			transparency = 1,
			canCollide = false,
			parent = pipeFolder,
			attributes = { PipeGateIndex = i },
		})
		table.insert(pipeGates, gate)
	end

	return pipeGates
end

export type StreamedChunkBuildResult = {
	folder: Folder,
	stormGratePart: BasePart?,
	pipeGates: { BasePart },
	containers: { BasePart },
	deterrents: { BasePart },
	movingCarModel: Model?,
}

function CityModels.buildStreamedChunk(
	blocksParent: Instance,
	sewerFolder: Instance,
	pipeFolder: Instance,
	chunk: CityLayout.InfiniteChunkPlan,
	windVolumesOut: { WindVolume }
): StreamedChunkBuildResult
	local blk = chunk.block
	-- Construct all ~1,400 parts off-tree in memory first, then attach to Workspace in one atomic batch!
	local folder = Instance.new("Folder")
	folder.Name = `StreamChunk_{chunk.gx}_{chunk.gz}_{blk.kind}`

	local blockSize = CityLayout.BLOCK_SIZE
	local roadW = CityLayout.ROAD_WIDTH
	local cellPitch = CityLayout.CELL_PITCH
	local halfB = blockSize * 0.5

	local asphaltColor = Color3.fromRGB(48, 50, 54)
	local curbStone = Color3.fromRGB(178, 176, 170)
	local paintYellow = Color3.fromRGB(238, 194, 48)
	local parkGrass = Color3.fromRGB(78, 144, 70)
	local pathStone = Color3.fromRGB(186, 180, 168)
	local dampConcrete = Color3.fromRGB(70, 74, 72)

	local containers: { BasePart } = {}
	local deterrents: { BasePart } = {}
	local pipeGates: { BasePart } = {}

	-- 1. Base concrete slab for this 456x456 cell
	CityModels.makePart({
		name = "ChunkBaseSlab",
		size = Vector3.new(cellPitch, 4, cellPitch),
		cframe = CFrame.new(blk.centerX + roadW * 0.5, -2, blk.centerZ + roadW * 0.5),
		color = Color3.fromRGB(168, 166, 160),
		material = Enum.Material.Concrete,
		parent = folder,
		attributes = { SurfaceKind = "Ground", District = blk.district },
	})

	-- 2. East Avenue or Merged Park Seam (at cx + 228)
	local eastRoadX = blk.centerX + cellPitch * 0.5
	local southRoadZ = blk.centerZ + cellPitch * 0.5

	if chunk.eastIsParkSeam then
		CityModels.makePart({
			name = "EastParkSeam",
			size = Vector3.new(roadW + 8, 0.5, blockSize + 8),
			cframe = CFrame.new(eastRoadX, 0.25, blk.centerZ),
			color = parkGrass,
			material = Enum.Material.Grass,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "CentralPark" },
		})
		CityModels.makePart({
			name = "EastParkPromenade",
			size = Vector3.new(roadW + 12, 0.12, 14),
			cframe = CFrame.new(eastRoadX, 0.53, blk.centerZ),
			color = pathStone,
			material = Enum.Material.Cobblestone,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "CentralPark" },
		})
	else
		CityModels.makePart({
			name = "EastAvenue",
			size = Vector3.new(roadW, 0.6, blockSize),
			cframe = CFrame.new(eastRoadX, 0.3, blk.centerZ),
			color = asphaltColor,
			material = Enum.Material.Asphalt,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "MainStreet" },
		})
		for d = -3, 3 do
			CityModels.makePart({
				name = "YellowDashZ",
				size = Vector3.new(0.9, 0.08, 16),
				cframe = CFrame.new(eastRoadX, 0.62, blk.centerZ + d * 42),
				color = paintYellow,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = folder,
			})
		end
		CityModels.makePart({
			name = "BlockCurbEast",
			size = Vector3.new(2.4, 1.0, blockSize - 4.8),
			cframe = CFrame.new(blk.centerX + (halfB - 1.2), 0.5, blk.centerZ),
			color = curbStone,
			material = Enum.Material.Concrete,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = blk.district },
		})
	end

	-- 3. South Boulevard or Merged Park Seam (at cz + 228)
	if chunk.southIsParkSeam then
		CityModels.makePart({
			name = "SouthParkSeam",
			size = Vector3.new(blockSize + 8, 0.5, roadW + 8),
			cframe = CFrame.new(blk.centerX, 0.25, southRoadZ),
			color = parkGrass,
			material = Enum.Material.Grass,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "CentralPark" },
		})
		CityModels.makePart({
			name = "SouthParkPromenade",
			size = Vector3.new(14, 0.12, roadW + 12),
			cframe = CFrame.new(blk.centerX, 0.53, southRoadZ),
			color = pathStone,
			material = Enum.Material.Cobblestone,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "CentralPark" },
		})
	else
		CityModels.makePart({
			name = "SouthBoulevard",
			size = Vector3.new(blockSize, 0.6, roadW),
			cframe = CFrame.new(blk.centerX, 0.3, southRoadZ),
			color = asphaltColor,
			material = Enum.Material.Asphalt,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "MainStreet" },
		})
		for d = -3, 3 do
			CityModels.makePart({
				name = "YellowDashX",
				size = Vector3.new(16, 0.08, 0.9),
				cframe = CFrame.new(blk.centerX + d * 42, 0.62, southRoadZ),
				color = paintYellow,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = folder,
			})
		end
		CityModels.makePart({
			name = "BlockCurbSouth",
			size = Vector3.new(blockSize, 1.0, 2.4),
			cframe = CFrame.new(blk.centerX, 0.5, blk.centerZ + (halfB - 1.2)),
			color = curbStone,
			material = Enum.Material.Concrete,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = blk.district },
		})
	end

	-- 4. SE Corner Intersection or 4-Way Mega-Park Forest Heart + Utility Pole & Underground Sewer!
	local stormGratePart: BasePart? = nil
	if chunk.seIsFourWayPark then
		CityModels.makePart({
			name = "CrossParkMeadow",
			size = Vector3.new(roadW + 10, 0.5, roadW + 10),
			cframe = CFrame.new(eastRoadX, 0.25, southRoadZ),
			color = parkGrass,
			material = Enum.Material.Grass,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "CentralPark" },
		})
	else
		CityModels.makePart({
			name = "SEIntersection",
			size = Vector3.new(roadW, 0.6, roadW),
			cframe = CFrame.new(eastRoadX, 0.3, southRoadZ),
			color = asphaltColor,
			material = Enum.Material.Asphalt,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "MainStreet" },
		})

		local poleOffset = roadW * 0.5 + 4
		local polePos = Vector3.new(eastRoadX + poleOffset, 0, southRoadZ + poleOffset)
		CityModels.buildUtilityPole(
			folder,
			math.abs(chunk.gx * 31 + chunk.gz * 17) + 100,
			polePos,
			"MainStreet"
		)

		if chunk.powerEast then
			CityModels.buildPowerLineSpan(
				folder,
				polePos + Vector3.new(0, 44, 0),
				polePos + Vector3.new(cellPitch, 44, 0),
				"MainStreet"
			)
		end
		if chunk.powerSouth then
			CityModels.buildPowerLineSpan(
				folder,
				polePos + Vector3.new(0, 44, 0),
				polePos + Vector3.new(0, 44, cellPitch),
				"MainStreet"
			)
		end

		-- Infinite Underground Sewer Cross-Segment beneath this chunk's road corridors!
		CityModels.makePart({
			name = "SewerTunnelX",
			size = Vector3.new(cellPitch, 2, 72),
			cframe = CFrame.new(blk.centerX + roadW * 0.5, -14, southRoadZ),
			color = dampConcrete,
			material = Enum.Material.Concrete,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "AlleyYard" },
		})
		CityModels.makePart({
			name = "SewerTunnelZ",
			size = Vector3.new(72, 2, cellPitch),
			cframe = CFrame.new(eastRoadX, -14, blk.centerZ + roadW * 0.5),
			color = dampConcrete,
			material = Enum.Material.Concrete,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = "AlleyYard" },
		})
		local lamp = CityModels.makePart({
			name = "SewerBulkheadLight",
			size = Vector3.new(0.9, 1.2, 0.9),
			cframe = CFrame.new(eastRoadX - 22, -6.2, southRoadZ - 22),
			color = Color3.fromRGB(255, 194, 112),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = folder,
		})
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(255, 188, 108)
		pl.Brightness = 1.6
		pl.Range = 56
		pl.Shadows = false
		pl.Parent = lamp

		if chunk.stormGrate then
			local g = chunk.stormGrate
			local gPos = Vector3.new(g.x, g.y, g.z)
			stormGratePart = CityModels.makePart({
				name = `StormGrate_{chunk.gx}_{chunk.gz}`,
				size = Vector3.new(6.6, 0.8, 6.6),
				cframe = CFrame.new(gPos),
				color = Color3.fromRGB(28, 32, 36),
				material = Enum.Material.DiamondPlate,
				collisionGroup = "SewerGrate",
				parent = sewerFolder,
				attributes = { SewerGrate = true },
			})
		end
	end

	-- 5. Block Interior Ground, Buildings, Trees & Landmarks
	if blk.kind == "GrandPark" then
		CityModels.makePart({
			name = "ParkLawn",
			size = Vector3.new(blockSize, 0.5, blockSize),
			cframe = CFrame.new(blk.centerX, 0.25, blk.centerZ),
			color = parkGrass,
			material = Enum.Material.Grass,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = blk.district },
		})
		CityModels.makePart({
			name = "ParkPathNS",
			size = Vector3.new(14, 0.12, blockSize - 6),
			cframe = CFrame.new(blk.centerX, 0.53, blk.centerZ),
			color = pathStone,
			material = Enum.Material.Cobblestone,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = blk.district },
		})
		CityModels.makePart({
			name = "ParkPathEW",
			size = Vector3.new(blockSize - 6, 0.12, 14),
			cframe = CFrame.new(blk.centerX, 0.53, blk.centerZ),
			color = pathStone,
			material = Enum.Material.Cobblestone,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = blk.district },
		})
	elseif blk.kind == "CafeQuarter" and #blk.bistros > 0 then
		local b1 = blk.bistros[1]
		local bLast = blk.bistros[#blk.bistros]
		CityModels.makePart({
			name = "CafePatioPaving",
			size = Vector3.new(88, 0.3, 84),
			cframe = CFrame.new((b1.x + bLast.x) * 0.5, 0.15, (b1.z + bLast.z) * 0.5),
			color = Color3.fromRGB(194, 182, 166),
			material = Enum.Material.Cobblestone,
			parent = folder,
			attributes = { SurfaceKind = "Ground", District = blk.district },
		})
	end

	for _, b in blk.buildings do
		CityModels.buildBuilding({
			parent = folder,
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
			windVolumes = windVolumesOut,
			deterrentList = deterrents,
		})
	end

	for _, f in blk.fountains do
		CityModels.buildFountain(folder, Vector3.new(f.x, f.y, f.z), f.district)
	end
	for _, tr in blk.trees do
		CityModels.buildTree(folder, Vector3.new(tr.x, tr.y, tr.z), tr.height, tr.district)
	end
	for _, tr in chunk.seamTrees do
		CityModels.buildTree(folder, Vector3.new(tr.x, tr.y, tr.z), tr.height, tr.district)
	end
	for _, bn in blk.benches do
		CityModels.buildBench(folder, Vector3.new(bn.x, bn.y, bn.z), bn.yawDeg, bn.district)
	end
	for _, lm in blk.lamps do
		CityModels.buildVictorianLamp(folder, Vector3.new(lm.x, lm.y, lm.z), lm.district)
	end
	for _, bf in blk.birdFeeders do
		CityModels.buildBirdFeeder(folder, Vector3.new(bf.x, bf.y, bf.z), bf.district)
	end
	for _, pc in blk.picnics do
		table.insert(
			containers,
			CityModels.buildPicnicArea(folder, Vector3.new(pc.x, pc.y, pc.z), pc.district)
		)
	end
	for idx, bs in blk.bistros do
		CityModels.buildBistroSet(
			folder,
			Vector3.new(bs.x, bs.y, bs.z),
			idx,
			bs.district,
			deterrents
		)
	end
	for _, pl in blk.planters do
		CityModels.buildCafePlanter(
			folder,
			Vector3.new(pl.x, pl.y, pl.z),
			pl.sx,
			pl.sz,
			pl.district
		)
	end
	for _, cart in blk.hotDogCarts do
		CityModels.buildHotDogCart(folder, Vector3.new(cart.x, cart.y, cart.z), cart.district)
	end
	if blk.showroom then
		local sr = blk.showroom
		CityModels.buildGlassShowroomAt(
			folder,
			Vector3.new(sr.x, sr.y, sr.z),
			sr.yawDeg,
			sr.district
		)
	end
	if blk.alley then
		CityModels.buildAlleyBlockDetails(folder, blk.alley)
	end
	for idx, dm in blk.dumpsters do
		table.insert(
			containers,
			CityModels.buildDumpster(
				folder,
				`Dumpster_{chunk.gx}_{chunk.gz}_{idx}`,
				Vector3.new(dm.x, dm.y, dm.z),
				dm.yawDeg,
				dm.district
			)
		)
	end
	for _, pal in blk.pallets do
		CityModels.buildPalletStack(
			folder,
			Vector3.new(pal.x, pal.y, pal.z),
			pal.yawDeg,
			pal.count,
			pal.district
		)
	end

	if chunk.parkedCar then
		local pc = chunk.parkedCar
		CityModels.buildCar(
			folder,
			pc.name,
			Vector3.new(pc.x, pc.y, pc.z),
			Color3.fromRGB(pc.color.r, pc.color.g, pc.color.b),
			pc.targetKind,
			pc.facingDir,
			pc.axis
		)
	end

	local movingCarModel: Model? = nil
	if chunk.movingCar then
		local mc = chunk.movingCar
		movingCarModel = CityModels.buildCar(
			folder,
			mc.name,
			Vector3.new(mc.x, mc.y, mc.z),
			Color3.fromRGB(mc.color.r, mc.color.g, mc.color.b),
			mc.targetKind,
			mc.facingDir,
			mc.axis
		)
	end

	if chunk.pipeCourse then
		local emerald = Color3.fromRGB(48, 184, 64)
		local emeraldLip = Color3.fromRGB(58, 198, 74)
		local gapHalf = 12.0
		local lipH = 3.6
		for _, g in chunk.pipeCourse do
			local bottomLipTop = g.gapY - gapHalf
			local shaftH = math.max(6, bottomLipTop - lipH)
			CityModels.makeVerticalCylinder(
				`PipeBottom_{g.index}`,
				CFrame.new(g.x, shaftH * 0.5, g.z),
				shaftH,
				9.2,
				emerald,
				Enum.Material.SmoothPlastic,
				folder,
				{
					reflectance = 0.2,
					attributes = { SurfaceKind = "Ledge", District = "CentralPark" },
				}
			)
			CityModels.makeVerticalCylinder(
				`PipeBottomLip_{g.index}`,
				CFrame.new(g.x, bottomLipTop - lipH * 0.5, g.z),
				lipH,
				11.2,
				emeraldLip,
				Enum.Material.SmoothPlastic,
				folder,
				{
					reflectance = 0.22,
					attributes = { SurfaceKind = "Ledge", District = "CentralPark" },
				}
			)
			local topLipBottom = g.gapY + gapHalf
			CityModels.makeVerticalCylinder(
				`PipeTopLip_{g.index}`,
				CFrame.new(g.x, topLipBottom + lipH * 0.5, g.z),
				lipH,
				11.2,
				emeraldLip,
				Enum.Material.SmoothPlastic,
				folder,
				{ reflectance = 0.22 }
			)
			CityModels.makeVerticalCylinder(
				`PipeTop_{g.index}`,
				CFrame.new(g.x, topLipBottom + lipH + 24, g.z),
				48,
				9.2,
				emerald,
				Enum.Material.SmoothPlastic,
				folder,
				{
					reflectance = 0.2,
					attributes = { SurfaceKind = "Ledge", District = "CentralPark" },
				}
			)
			local gate = CityModels.makePart({
				name = `PipeGate_{chunk.gx}_{chunk.gz}_{g.index}`,
				size = Vector3.new(4, gapHalf * 2, 11),
				cframe = CFrame.new(g.x, g.gapY, g.z),
				color = Color3.fromRGB(255, 255, 100),
				transparency = 1,
				canCollide = false,
				parent = pipeFolder,
				attributes = { PipeGateIndex = g.index },
			})
			table.insert(pipeGates, gate)
		end
	end

	folder.Parent = blocksParent

	return {
		folder = folder,
		stormGratePart = stormGratePart,
		pipeGates = pipeGates,
		containers = containers,
		deterrents = deterrents,
		movingCarModel = movingCarModel,
	}
end

return CityModels
