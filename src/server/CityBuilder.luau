--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)

local CityBuilder = {}

export type ToiletVisual = {
	stationId: string,
	beaconPart: Part,
	statusLabel: TextLabel,
	lastOccupied: boolean?,
}

export type CityVisuals = {
	rootFolder: Folder,
	toiletVisuals: { [string]: ToiletVisual },
	streetLights: { PointLight },
	clockLabels: { TextLabel },
}

local function toColor3(rgb: Types.Rgb): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function makePart(props: {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	shape: Enum.PartType?,
	canCollide: boolean?,
	parent: Instance,
}): Part
	local part = Instance.new("Part")
	part.Name = props.name
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.shape ~= nil then
		part.Shape = props.shape
	end
	part.Size = props.size
	part.CFrame = props.cframe
	part.Color = props.color
	part.Material = props.material or Enum.Material.SmoothPlastic
	part.Transparency = props.transparency or 0
	part.CanCollide = if props.canCollide ~= nil then props.canCollide else true
	part.Parent = props.parent
	return part
end

local function buildSignboard(
	parent: Instance,
	cframe: CFrame,
	size: Vector3,
	titleText: string,
	badgeText: string,
	accentColor: Color3
)
	local board = makePart({
		name = "Signboard",
		size = size,
		cframe = cframe,
		color = Color3.fromRGB(28, 32, 40),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = parent,
	})

	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 36
		gui.Parent = board

		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundColor3 = Color3.fromRGB(24, 28, 36)
		bg.BorderSizePixel = 0
		bg.Parent = gui

		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.fromScale(1, 0.18)
		stripe.BackgroundColor3 = accentColor
		stripe.BorderSizePixel = 0
		stripe.Parent = bg

		local badge = Instance.new("TextLabel")
		badge.Size = UDim2.new(1, -16, 0.32, 0)
		badge.Position = UDim2.new(0, 8, 0.18, 0)
		badge.BackgroundTransparency = 1
		badge.Font = Enum.Font.GothamBold
		badge.Text = badgeText
		badge.TextColor3 = accentColor:Lerp(Color3.new(1, 1, 1), 0.35)
		badge.TextScaled = true
		badge.Parent = bg

		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, -20, 0.46, 0)
		label.Position = UDim2.new(0, 10, 0.48, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.Text = titleText
		label.TextColor3 = Color3.fromRGB(244, 246, 250)
		label.TextScaled = true
		label.Parent = bg
	end
end

local function buildStreetLamp(parent: Instance, pos: Vector3): PointLight
	local lampModel = Instance.new("Model")
	lampModel.Name = "StreetLamp"
	lampModel.Parent = parent

	makePart({
		name = "Pole",
		size = Vector3.new(0.7, 13, 0.7),
		cframe = CFrame.new(pos.X, 6.8, pos.Z),
		color = Color3.fromRGB(58, 64, 72),
		material = Enum.Material.Metal,
		parent = lampModel,
	})

	local bulb = makePart({
		name = "Bulb",
		size = Vector3.new(1.8, 1.2, 1.8),
		cframe = CFrame.new(pos.X, 13.9, pos.Z),
		color = Color3.fromRGB(255, 232, 172),
		material = Enum.Material.Neon,
		canCollide = false,
		parent = lampModel,
	})

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 224, 164)
	light.Range = 34
	light.Brightness = 1.4
	light.Enabled = false
	light.Parent = bulb
	return light
end

local function buildStationProps(
	parent: Instance,
	station: Types.Station,
	accentColor: Color3,
	toiletVisuals: { [string]: ToiletVisual }
)
	local model = Instance.new("Model")
	model.Name = station.kind .. "_" .. station.id
	model.Parent = parent

	-- Sit cleanly at Y = 0.4 (top of building floor slab) so props don't Z-fight with floors
	local baseCf = CFrame.new(station.position.x, 0.4, station.position.z)
		* CFrame.Angles(0, math.rad(station.facingYawDeg), 0)

	if station.kind == "Bed" then
		makePart({
			name = "BedFrame",
			size = Vector3.new(4.6, 1.1, 7.2),
			cframe = baseCf * CFrame.new(0, 0.55, 0),
			color = Color3.fromRGB(116, 82, 54),
			material = Enum.Material.Wood,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "Headboard",
			size = Vector3.new(4.6, 1.8, 0.6),
			cframe = baseCf * CFrame.new(0, 2.0, 3.3),
			color = Color3.fromRGB(96, 66, 42),
			material = Enum.Material.Wood,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "Mattress",
			size = Vector3.new(4.2, 0.6, 6.3),
			cframe = baseCf * CFrame.new(0, 1.4, -0.3),
			color = accentColor:Lerp(Color3.fromRGB(235, 238, 245), 0.35),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "Pillow",
			size = Vector3.new(3.0, 0.45, 1.5),
			cframe = baseCf * CFrame.new(0, 1.93, 2.0),
			color = Color3.fromRGB(246, 246, 250),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
	elseif station.kind == "Workstation" then
		makePart({
			name = "DeskTop",
			size = Vector3.new(5.2, 0.4, 2.6),
			cframe = baseCf * CFrame.new(0, 2.4, -1.6),
			color = Color3.fromRGB(142, 112, 84),
			material = Enum.Material.Wood,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "DeskLegL",
			size = Vector3.new(0.4, 2.2, 2.4),
			cframe = baseCf * CFrame.new(-2.3, 1.1, -1.6),
			color = Color3.fromRGB(72, 76, 84),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "DeskLegR",
			size = Vector3.new(0.4, 2.2, 2.4),
			cframe = baseCf * CFrame.new(2.3, 1.1, -1.6),
			color = Color3.fromRGB(72, 76, 84),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "MonitorScreen",
			size = Vector3.new(2.4, 1.5, 0.2),
			cframe = baseCf * CFrame.new(0, 3.45, -2.1),
			color = Color3.fromRGB(98, 204, 255),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "ChairSeat",
			size = Vector3.new(2.2, 0.4, 2.2),
			cframe = baseCf * CFrame.new(0, 1.4, 0.3),
			color = Color3.fromRGB(54, 58, 68),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "ChairBack",
			size = Vector3.new(2.2, 2.0, 0.35),
			cframe = baseCf * CFrame.new(0, 2.6, 1.22),
			color = Color3.fromRGB(54, 58, 68),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
	elseif station.kind == "Dining" then
		-- Dining table, chair, plate with warm meal, and mug
		makePart({
			name = "TableTop",
			size = Vector3.new(3.8, 0.35, 2.5),
			cframe = baseCf * CFrame.new(0, 2.35, -1.45),
			color = Color3.fromRGB(186, 142, 98),
			material = Enum.Material.Wood,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "TablePedestal",
			size = Vector3.new(0.65, 2.18, 0.65),
			cframe = baseCf * CFrame.new(0, 1.09, -1.45),
			color = Color3.fromRGB(68, 72, 82),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "DinnerPlate",
			size = Vector3.new(1.3, 0.14, 1.3),
			cframe = baseCf * CFrame.new(-0.35, 2.6, -1.25),
			color = Color3.fromRGB(246, 248, 252),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "WarmFood",
			size = Vector3.new(0.85, 0.32, 0.85),
			cframe = baseCf * CFrame.new(-0.35, 2.83, -1.25),
			color = Color3.fromRGB(224, 138, 62),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "DrinkMug",
			size = Vector3.new(0.45, 0.55, 0.45),
			cframe = baseCf * CFrame.new(0.85, 2.8, -1.35),
			color = accentColor:Lerp(Color3.fromRGB(240, 240, 245), 0.25),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "DiningChairSeat",
			size = Vector3.new(2.1, 0.38, 2.0),
			cframe = baseCf * CFrame.new(0, 1.38, 0.35),
			color = accentColor:Lerp(Color3.fromRGB(88, 68, 54), 0.35),
			material = Enum.Material.Wood,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "DiningChairBack",
			size = Vector3.new(2.1, 1.9, 0.32),
			cframe = baseCf * CFrame.new(0, 2.52, 1.19),
			color = accentColor:Lerp(Color3.fromRGB(88, 68, 54), 0.35),
			material = Enum.Material.Wood,
			canCollide = false,
			parent = model,
		})
	elseif station.kind == "Lounge" then
		makePart({
			name = "BenchSeat",
			size = Vector3.new(4.6, 0.8, 2.4),
			cframe = baseCf * CFrame.new(0, 1.1, 0),
			color = accentColor:Lerp(Color3.fromRGB(120, 92, 68), 0.4),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "BenchBack",
			size = Vector3.new(4.6, 1.6, 0.5),
			cframe = baseCf * CFrame.new(0, 2.3, 0.95),
			color = accentColor:Lerp(Color3.fromRGB(102, 76, 56), 0.4),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
	elseif station.kind == "Toilet" then
		-- Non-overlapping butt-jointed stall partitions + porcelain toilet + VACANT/OCCUPIED beacon
		local stallWallColor = Color3.fromRGB(214, 222, 228)
		-- Back wall spans full 5.95 width at Z = +2.625 (thickness 0.35 -> Z in [2.45, 2.80])
		makePart({
			name = "StallWallBack",
			size = Vector3.new(5.95, 6.2, 0.35),
			cframe = baseCf * CFrame.new(0, 3.1, 2.625),
			color = stallWallColor,
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
		-- Side walls butt strictly up to StallWallBack front face (Z in [-2.80, +2.45] -> depth 5.25, center -0.175)
		makePart({
			name = "StallWallL",
			size = Vector3.new(0.35, 6.2, 5.25),
			cframe = baseCf * CFrame.new(-2.8, 3.1, -0.175),
			color = stallWallColor,
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "StallWallR",
			size = Vector3.new(0.35, 6.2, 5.25),
			cframe = baseCf * CFrame.new(2.8, 3.1, -0.175),
			color = stallWallColor,
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "StallDoorSaloon",
			size = Vector3.new(4.6, 3.8, 0.25),
			cframe = baseCf * CFrame.new(0, 2.7, -2.65),
			color = Color3.fromRGB(178, 190, 200),
			material = Enum.Material.SmoothPlastic,
			transparency = 0.15,
			canCollide = false,
			parent = model,
		})

		makePart({
			name = "ToiletBowl",
			size = Vector3.new(1.8, 1.4, 2.2),
			cframe = baseCf * CFrame.new(0, 0.7, 0.6),
			color = Color3.fromRGB(248, 250, 252),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "ToiletTank",
			size = Vector3.new(2.0, 1.6, 0.9),
			cframe = baseCf * CFrame.new(0, 2.2, 1.65),
			color = Color3.fromRGB(248, 250, 252),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})

		local beacon = makePart({
			name = "OccupancyBeacon",
			size = Vector3.new(2.6, 0.65, 0.65),
			cframe = baseCf * CFrame.new(0, 6.6, -2.65),
			color = Color3.fromRGB(64, 214, 116),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = model,
		})

		local bGui = Instance.new("BillboardGui")
		bGui.Size = UDim2.fromOffset(96, 26)
		bGui.StudsOffset = Vector3.new(0, 1.3, 0)
		bGui.MaxDistance = 70
		bGui.AlwaysOnTop = false
		bGui.Parent = beacon

		local statusLabel = Instance.new("TextLabel")
		statusLabel.Size = UDim2.fromScale(1, 1)
		statusLabel.BackgroundColor3 = Color3.fromRGB(20, 26, 32)
		statusLabel.BackgroundTransparency = 0.2
		statusLabel.BorderSizePixel = 0
		statusLabel.Font = Enum.Font.GothamBold
		statusLabel.Text = "WC VACANT"
		statusLabel.TextColor3 = Color3.fromRGB(92, 238, 142)
		statusLabel.TextSize = 12
		statusLabel.Parent = bGui

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = statusLabel

		toiletVisuals[station.id] = {
			stationId = station.id,
			beaconPart = beacon,
			statusLabel = statusLabel,
			lastOccupied = false,
		}
	end
end

local function buildCutawayBuilding(
	parent: Instance,
	city: Types.City,
	bldg: Types.Building,
	toiletVisuals: { [string]: ToiletVisual }
)
	local model = Instance.new("Model")
	model.Name = bldg.id .. "_" .. bldg.name
	model.Parent = parent

	local wallColor = toColor3(bldg.wallColor)
	local accentColor = toColor3(bldg.accentColor)
	local cx = bldg.center.x
	local cz = bldg.center.z
	local w = bldg.size.x
	local h = bldg.size.y
	local d = bldg.size.z

	local floorMaterial = if bldg.kind == "Residential"
		then Enum.Material.WoodPlanks
		elseif bldg.kind == "Cafe" then Enum.Material.Cobblestone
		elseif bldg.kind == "Workplace" then Enum.Material.Marble
		else Enum.Material.Slate
	local floorColor = if bldg.kind == "Residential"
		then Color3.fromRGB(168, 134, 98)
		elseif bldg.kind == "Cafe" then Color3.fromRGB(194, 156, 118)
		elseif bldg.kind == "Workplace" then Color3.fromRGB(218, 222, 228)
		else Color3.fromRGB(192, 204, 206)

	-- Floor slab: inset by 0.1 studs inside wall outer boundary so floor edges never Z-fight with walls
	local floorThickness = 0.4
	makePart({
		name = "Floor",
		size = Vector3.new(w - 0.2, floorThickness, d - 0.2),
		cframe = CFrame.new(cx, floorThickness * 0.5, cz),
		color = floorColor,
		material = floorMaterial,
		parent = model,
	})

	-- Architectural geometry with proud corner pilasters and butt-jointed walls (ZERO coplanar planes!)
	local wallBottom = floorThickness
	local wallHeight = 7.4
	local wallCenterY = wallBottom + wallHeight * 0.5
	local wallThickness = 1.0
	local pillarWidth = 1.6 -- Projects 0.3 studs proud of both exterior and interior 1.0-stud wall faces!
	local pillarHalf = pillarWidth * 0.5 -- 0.8
	local doorwayWidth = 12.0
	local doorOnNorthEdge = (bldg.doorPosition.z < cz)

	local northWallZ = cz - (d * 0.5 - wallThickness * 0.5)
	local southWallZ = cz + (d * 0.5 - wallThickness * 0.5)
	local westWallX = cx - (w * 0.5 - wallThickness * 0.5)
	local eastWallX = cx + (w * 0.5 - wallThickness * 0.5)

	local frontZ = if doorOnNorthEdge then northWallZ else southWallZ
	local backZ = if doorOnNorthEdge then southWallZ else northWallZ

	-- 1. Four Proud Corner Columns centered on wall-centerline corners:
	--    Outer faces sit at ±(w*0.5 + 0.3) and ±(d*0.5 + 0.3); inner faces at ±(w*0.5 - 1.3) and ±(d*0.5 - 1.3).
	local pillarHeight = h + 0.4
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local px = cx + sx * (w * 0.5 - wallThickness * 0.5)
			local pz = cz + sz * (d * 0.5 - wallThickness * 0.5)
			makePart({
				name = "CornerColumn",
				size = Vector3.new(pillarWidth, pillarHeight, pillarWidth),
				cframe = CFrame.new(px, pillarHeight * 0.5, pz),
				color = accentColor,
				material = Enum.Material.SmoothPlastic,
				parent = model,
			})
		end
	end

	-- 2. Back & Side Walls trimmed strictly between the inner faces of the corner columns (butt joints!)
	local spanBetweenColumnsX = w - wallThickness - pillarWidth -- (w - 2.6)
	local spanBetweenColumnsZ = d - wallThickness - pillarWidth -- (d - 2.6)

	makePart({
		name = "BackWall",
		size = Vector3.new(spanBetweenColumnsX, wallHeight, wallThickness),
		cframe = CFrame.new(cx, wallCenterY, backZ),
		color = wallColor,
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})
	makePart({
		name = "LeftWall",
		size = Vector3.new(wallThickness, wallHeight, spanBetweenColumnsZ),
		cframe = CFrame.new(westWallX, wallCenterY, cz),
		color = wallColor,
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})
	makePart({
		name = "RightWall",
		size = Vector3.new(wallThickness, wallHeight, spanBetweenColumnsZ),
		cframe = CFrame.new(eastWallX, wallCenterY, cz),
		color = wallColor,
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- 3. Front Facade: proud doorway jamb posts + butt-jointed window sills & recessed glass panes
	local jambWidth = 1.2
	local jambDepth = 1.4 -- 0.2 studs proud of front wall faces
	local jambHalfX = jambWidth * 0.5
	local jambCenterOffset = doorwayWidth * 0.5 + jambHalfX

	for _, sideSign in { -1, 1 } do
		makePart({
			name = "DoorJamb",
			size = Vector3.new(jambWidth, wallHeight + 0.2, jambDepth),
			cframe = CFrame.new(
				cx + sideSign * jambCenterOffset,
				wallBottom + (wallHeight + 0.2) * 0.5,
				frontZ
			),
			color = accentColor,
			material = Enum.Material.SmoothPlastic,
			parent = model,
		})
	end

	-- Each front sill runs strictly from DoorJamb outer X face to CornerColumn inner X face
	local jambOuterFromCenter = doorwayWidth * 0.5 + jambWidth
	local columnInnerFromCenter = w * 0.5 - wallThickness * 0.5 - pillarHalf
	local frontSegmentSpan = columnInnerFromCenter - jambOuterFromCenter

	if frontSegmentSpan > 0.8 then
		local sillHeight = 2.4
		local windowHeight = wallHeight - sillHeight - 0.3
		for _, sideSign in { -1, 1 } do
			local segCenterX = cx + sideSign * (jambOuterFromCenter + frontSegmentSpan * 0.5)
			makePart({
				name = "FrontWallSill",
				size = Vector3.new(frontSegmentSpan, sillHeight, wallThickness),
				cframe = CFrame.new(segCenterX, wallBottom + sillHeight * 0.5, frontZ),
				color = wallColor,
				material = Enum.Material.SmoothPlastic,
				parent = model,
			})
			makePart({
				name = "FrontWindow",
				size = Vector3.new(frontSegmentSpan - 0.4, windowHeight, 0.28),
				cframe = CFrame.new(
					segCenterX,
					wallBottom + sillHeight + windowHeight * 0.5,
					frontZ
				),
				color = Color3.fromRGB(175, 220, 245),
				material = Enum.Material.Glass,
				transparency = 0.65,
				canCollide = false,
				parent = model,
			})
			-- Clean window top mullion bar sitting strictly above glass
			makePart({
				name = "WindowTopTrim",
				size = Vector3.new(frontSegmentSpan, 0.3, wallThickness + 0.16),
				cframe = CFrame.new(segCenterX, wallBottom + wallHeight - 0.15, frontZ),
				color = accentColor,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = model,
			})
		end
	end

	-- 4. Portal Header Beam sitting strictly ON TOP of the corner columns (Y >= pillarHeight)
	local headerHeight = 1.2
	local headerCenterY = pillarHeight + headerHeight * 0.5
	makePart({
		name = "PortalHeader",
		size = Vector3.new(w + 1.2, headerHeight, pillarWidth + 0.4),
		cframe = CFrame.new(cx, headerCenterY, frontZ),
		color = accentColor,
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = model,
	})

	local badgeText = if bldg.kind == "Residential"
		then "RESIDENTIAL HOME"
		elseif bldg.kind == "Cafe" then "CAFE & DINER"
		elseif bldg.kind == "Workplace" then "WORKPLACE"
		else "PLAZA & PUBLIC WC"

	-- Mount signboard cleanly proud in front of PortalHeader
	local signOffsetZ = if doorOnNorthEdge then -(pillarHalf + 0.55) else (pillarHalf + 0.55)
	local signCf = CFrame.new(cx, pillarHeight - 1.2, frontZ + signOffsetZ)
		* CFrame.Angles(0, if doorOnNorthEdge then math.pi else 0, 0)
	buildSignboard(
		model,
		signCf,
		Vector3.new(math.min(30, w - 6), 4.0, 0.45),
		bldg.name,
		badgeText,
		accentColor
	)

	-- 5. Instantiate interior functional stations
	for _, stId in bldg.stationIds do
		local station = city.stationsById[stId]
		if station ~= nil then
			buildStationProps(model, station, accentColor, toiletVisuals)
		end
	end
end

function CityBuilder.build(city: Types.City): CityVisuals
	local existing = Workspace:FindFirstChild("ProceduralCity")
	if existing ~= nil then
		existing:Destroy()
	end
	local defaultBaseplate = Workspace:FindFirstChild("Baseplate")
	if defaultBaseplate ~= nil then
		defaultBaseplate:Destroy()
	end

	Lighting.Brightness = 2.2
	Lighting.OutdoorAmbient = Color3.fromRGB(118, 126, 142)
	Lighting.Ambient = Color3.fromRGB(78, 84, 96)
	Lighting.ClockTime = 6.5

	local rootFolder = Instance.new("Folder")
	rootFolder.Name = "ProceduralCity"
	rootFolder.Parent = Workspace

	local roadsFolder = Instance.new("Folder")
	roadsFolder.Name = "Roads"
	roadsFolder.Parent = rootFolder

	local blocksFolder = Instance.new("Folder")
	blocksFolder.Name = "Blocks"
	blocksFolder.Parent = rootFolder

	local buildingsFolder = Instance.new("Folder")
	buildingsFolder.Name = "Buildings"
	buildingsFolder.Parent = rootFolder

	local toiletVisuals: { [string]: ToiletVisual } = {}
	local streetLights: { PointLight } = {}
	local clockLabels: { TextLabel } = {}

	-- Surrounding grass ground plane (top strictly at Y = 0.0)
	makePart({
		name = "CityGround",
		size = Vector3.new(city.worldWidth + 160, 2, city.worldDepth + 160),
		cframe = CFrame.new(0, -1, 0),
		color = Color3.fromRGB(84, 136, 78),
		material = Enum.Material.Grass,
		parent = rootFolder,
	})

	-- Roads (top at Y = 0.12, lane dashes strictly on top at Y = 0.13..0.16)
	for _, road in city.roads do
		makePart({
			name = road.id,
			size = Vector3.new(road.size.x, 0.12, road.size.z),
			cframe = CFrame.new(road.center.x, 0.06, road.center.z),
			color = Color3.fromRGB(50, 54, 62),
			material = Enum.Material.Asphalt,
			parent = roadsFolder,
		})

		if road.orientation == "Horizontal" then
			makePart({
				name = "CenterLine",
				size = Vector3.new(road.size.x * 0.7, 0.04, 0.5),
				cframe = CFrame.new(road.center.x, 0.14, road.center.z),
				color = Color3.fromRGB(228, 192, 74),
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = roadsFolder,
			})
		elseif road.orientation == "Vertical" then
			makePart({
				name = "CenterLine",
				size = Vector3.new(0.5, 0.04, road.size.z * 0.7),
				cframe = CFrame.new(road.center.x, 0.14, road.center.z),
				color = Color3.fromRGB(228, 192, 74),
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = roadsFolder,
			})
		end
	end

	-- City Blocks (sidewalk slab Y in [0.0, 0.24]; building floors sit above at Y = 0.40)
	for _, block in city.blocks do
		makePart({
			name = string.format("Sidewalk_%d_%d", block.row, block.col),
			size = Vector3.new(block.size.x, 0.24, block.size.z),
			cframe = CFrame.new(block.center.x, 0.12, block.center.z),
			color = Color3.fromRGB(192, 196, 202),
			material = Enum.Material.Concrete,
			parent = blocksFolder,
		})

		local lampOffset = block.size.x * 0.5 - 4
		table.insert(
			streetLights,
			buildStreetLamp(
				blocksFolder,
				Vector3.new(block.center.x - lampOffset, 0.24, block.center.z - lampOffset)
			)
		)
		table.insert(
			streetLights,
			buildStreetLamp(
				blocksFolder,
				Vector3.new(block.center.x + lampOffset, 0.24, block.center.z + lampOffset)
			)
		)

		if block.isPlaza then
			-- Central Park Lawn sitting cleanly atop sidewalk apron (Y in [0.24, 0.34])
			makePart({
				name = "CentralParkLawn",
				size = Vector3.new(block.size.x - 10, 0.1, block.size.z - 10),
				cframe = CFrame.new(block.center.x, 0.29, block.center.z),
				color = Color3.fromRGB(96, 162, 92),
				material = Enum.Material.Grass,
				parent = blocksFolder,
			})

			-- Plaza Food Kiosk Stand next to the outdoor patio tables
			local kioskPos = Vector3.new(block.center.x - 28, 0.34, block.center.z + 10)
			makePart({
				name = "FoodKioskCounter",
				size = Vector3.new(4.5, 3.2, 8.5),
				cframe = CFrame.new(kioskPos.X, kioskPos.Y + 1.6, kioskPos.Z),
				color = Color3.fromRGB(196, 92, 58),
				material = Enum.Material.Wood,
				parent = blocksFolder,
			})
			makePart({
				name = "FoodKioskAwning",
				size = Vector3.new(6.2, 0.6, 9.6),
				cframe = CFrame.new(kioskPos.X + 0.4, kioskPos.Y + 6.8, kioskPos.Z),
				color = Color3.fromRGB(238, 178, 72),
				material = Enum.Material.Fabric,
				canCollide = false,
				parent = blocksFolder,
			})

			-- Player SpawnLocation in Central Plaza
			local spawn = Instance.new("SpawnLocation")
			spawn.Name = "PlazaSpawn"
			spawn.Anchored = true
			spawn.Neutral = true
			spawn.Size = Vector3.new(10, 0.2, 10)
			spawn.CFrame = CFrame.new(city.spawnPosition.x, 0.44, city.spawnPosition.z)
			spawn.Color = Color3.fromRGB(214, 208, 192)
			spawn.Material = Enum.Material.Cobblestone
			spawn.TopSurface = Enum.SurfaceType.Smooth
			spawn.Parent = blocksFolder

			-- Central Clock Obelisk
			local towerPos = Vector3.new(block.center.x, 0.34, block.center.z + 25)
			makePart({
				name = "ClockTowerPillar",
				size = Vector3.new(4.2, 15.6, 4.2),
				cframe = CFrame.new(towerPos.X, towerPos.Y + 7.8, towerPos.Z),
				color = Color3.fromRGB(64, 72, 86),
				material = Enum.Material.Slate,
				parent = blocksFolder,
			})
			local clockHead = makePart({
				name = "ClockHead",
				size = Vector3.new(5.4, 3.2, 5.4),
				cframe = CFrame.new(towerPos.X, towerPos.Y + 17.2, towerPos.Z),
				color = Color3.fromRGB(28, 32, 42),
				material = Enum.Material.Metal,
				parent = blocksFolder,
			})

			for _, face in
				{
					Enum.NormalId.Front,
					Enum.NormalId.Back,
					Enum.NormalId.Left,
					Enum.NormalId.Right,
				}
			do
				local sGui = Instance.new("SurfaceGui")
				sGui.Face = face
				sGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				sGui.PixelsPerStud = 36
				sGui.Parent = clockHead

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.fromScale(1, 1)
				lbl.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
				lbl.BorderSizePixel = 0
				lbl.Font = Enum.Font.Code
				lbl.Text = "DAY 1\n06:30"
				lbl.TextColor3 = Color3.fromRGB(118, 232, 255)
				lbl.TextScaled = true
				lbl.Parent = sGui
				table.insert(clockLabels, lbl)
			end
		end
	end

	for _, bldg in city.buildings do
		buildCutawayBuilding(buildingsFolder, city, bldg, toiletVisuals)
	end

	return {
		rootFolder = rootFolder,
		toiletVisuals = toiletVisuals,
		streetLights = streetLights,
		clockLabels = clockLabels,
	}
end

function CityBuilder.updateDynamicVisuals(
	city: Types.City,
	visuals: CityVisuals,
	day: number,
	minuteOfDay: number,
	clockText: string
)
	for stId, tv in visuals.toiletVisuals do
		local st = city.stationsById[stId]
		if st ~= nil then
			local isOccupied = (st.occupantId ~= nil)
			if tv.lastOccupied ~= isOccupied then
				tv.lastOccupied = isOccupied
				if isOccupied then
					tv.beaconPart.Color = Color3.fromRGB(238, 74, 74)
					tv.statusLabel.Text = "WC OCCUPIED"
					tv.statusLabel.TextColor3 = Color3.fromRGB(255, 112, 112)
				else
					tv.beaconPart.Color = Color3.fromRGB(64, 214, 116)
					tv.statusLabel.Text = "WC VACANT"
					tv.statusLabel.TextColor3 = Color3.fromRGB(92, 238, 142)
				end
			end
		end
	end

	local towerText = string.format("DAY %d\n%s", day, clockText)
	for _, lbl in visuals.clockLabels do
		lbl.Text = towerText
	end

	Lighting.ClockTime = (minuteOfDay / 60) % 24
	local lightsOn = (minuteOfDay >= 1110 or minuteOfDay < 375)
	for _, light in visuals.streetLights do
		if light.Enabled ~= lightsOn then
			light.Enabled = lightsOn
		end
	end
end

return CityBuilder
