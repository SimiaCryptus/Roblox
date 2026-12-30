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
		size = Vector3.new(0.7, 13.5, 0.7),
		cframe = CFrame.new(pos.X, pos.Y + 6.75, pos.Z),
		color = Color3.fromRGB(58, 64, 72),
		material = Enum.Material.Metal,
		parent = lampModel,
	})

	local bulb = makePart({
		name = "Bulb",
		size = Vector3.new(1.8, 1.2, 1.8),
		cframe = CFrame.new(pos.X, pos.Y + 14.1, pos.Z),
		color = Color3.fromRGB(255, 232, 172),
		material = Enum.Material.Neon,
		canCollide = false,
		parent = lampModel,
	})

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 224, 164)
	light.Range = 36
	light.Brightness = 1.4
	light.Enabled = false
	light.Parent = bulb
	return light
end

local function buildParkTree(parent: Instance, pos: Vector3, scale: number)
	local tree = Instance.new("Model")
	tree.Name = "ParkTree"
	tree.Parent = parent

	local trunkH = 5.5 * scale
	makePart({
		name = "Trunk",
		size = Vector3.new(1.3 * scale, trunkH, 1.3 * scale),
		cframe = CFrame.new(pos.X, pos.Y + trunkH * 0.5, pos.Z),
		color = Color3.fromRGB(108, 76, 52),
		material = Enum.Material.Wood,
		parent = tree,
	})
	makePart({
		name = "Canopy",
		size = Vector3.new(6.8 * scale, 5.6 * scale, 6.8 * scale),
		cframe = CFrame.new(pos.X, pos.Y + trunkH + 2.4 * scale, pos.Z),
		color = Color3.fromRGB(76, 148, 78),
		material = Enum.Material.Grass,
		canCollide = false,
		parent = tree,
	})
end

local function buildStairFlight(
	parent: Instance,
	laneX: number,
	width: number,
	baseY: number,
	riseY: number,
	startZ: number,
	endZ: number,
	stepColor: Color3
)
	local stepCount = 11
	local stepRise = riseY / stepCount
	local totalRunZ = endZ - startZ
	local stepRun = totalRunZ / stepCount
	local treadDepth = math.abs(stepRun) + 0.12

	for i = 1, stepCount do
		local t = (i - 0.5) / stepCount
		local sz = startZ + totalRunZ * t
		local sy = baseY + i * stepRise - 0.18
		makePart({
			name = string.format("StairStep_%02d", i),
			size = Vector3.new(width, 0.36, treadDepth),
			cframe = CFrame.new(laneX, sy, sz),
			color = stepColor,
			material = Enum.Material.WoodPlanks,
			canCollide = false,
			parent = parent,
		})
	end

	-- Smooth invisible walk ramp flush with step noses so players climb effortlessly without toe-snagging
	local midY = baseY + riseY * 0.5
	local midZ = (startZ + endZ) * 0.5
	local slopeLen = math.sqrt(totalRunZ * totalRunZ + riseY * riseY)
	local dirVec = Vector3.new(0, riseY, totalRunZ).Unit
	local rightVec = Vector3.new(1, 0, 0)
	local upVec = rightVec:Cross(dirVec).Unit
	local rampCf = CFrame.fromMatrix(Vector3.new(laneX, midY, midZ), rightVec, upVec, -dirVec)

	makePart({
		name = "StairWalkRamp",
		size = Vector3.new(width, 0.3, slopeLen),
		cframe = rampCf,
		color = stepColor,
		transparency = 1,
		canCollide = true,
		parent = parent,
	})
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

	-- Elevated cleanly on the station's floor slab top (station.position.y + 0.4)
	local baseCf = CFrame.new(station.position.x, station.position.y + 0.4, station.position.z)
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
			size = Vector3.new(5.0, 0.4, 2.5),
			cframe = baseCf * CFrame.new(0, 2.4, -1.55),
			color = Color3.fromRGB(142, 112, 84),
			material = Enum.Material.Wood,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "DeskLegL",
			size = Vector3.new(0.4, 2.2, 2.3),
			cframe = baseCf * CFrame.new(-2.2, 1.1, -1.55),
			color = Color3.fromRGB(72, 76, 84),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "DeskLegR",
			size = Vector3.new(0.4, 2.2, 2.3),
			cframe = baseCf * CFrame.new(2.2, 1.1, -1.55),
			color = Color3.fromRGB(72, 76, 84),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "MonitorScreen",
			size = Vector3.new(2.3, 1.45, 0.2),
			cframe = baseCf * CFrame.new(0, 3.42, -2.05),
			color = Color3.fromRGB(98, 204, 255),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "ChairSeat",
			size = Vector3.new(2.1, 0.4, 2.1),
			cframe = baseCf * CFrame.new(0, 1.4, 0.3),
			color = Color3.fromRGB(54, 58, 68),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "ChairBack",
			size = Vector3.new(2.1, 2.0, 0.35),
			cframe = baseCf * CFrame.new(0, 2.6, 1.2),
			color = Color3.fromRGB(54, 58, 68),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
	elseif station.kind == "Dining" then
		makePart({
			name = "TableTop",
			size = Vector3.new(3.7, 0.35, 2.4),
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
			size = Vector3.new(1.25, 0.14, 1.25),
			cframe = baseCf * CFrame.new(-0.35, 2.6, -1.25),
			color = Color3.fromRGB(246, 248, 252),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "WarmFood",
			size = Vector3.new(0.82, 0.32, 0.82),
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
			size = Vector3.new(2.05, 0.38, 2.0),
			cframe = baseCf * CFrame.new(0, 1.38, 0.35),
			color = accentColor:Lerp(Color3.fromRGB(88, 68, 54), 0.35),
			material = Enum.Material.Wood,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "DiningChairBack",
			size = Vector3.new(2.05, 1.9, 0.32),
			cframe = baseCf * CFrame.new(0, 2.52, 1.19),
			color = accentColor:Lerp(Color3.fromRGB(88, 68, 54), 0.35),
			material = Enum.Material.Wood,
			canCollide = false,
			parent = model,
		})
	elseif station.kind == "Lounge" then
		makePart({
			name = "BenchSeat",
			size = Vector3.new(4.4, 0.8, 2.3),
			cframe = baseCf * CFrame.new(0, 1.1, 0),
			color = accentColor:Lerp(Color3.fromRGB(120, 92, 68), 0.4),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
		makePart({
			name = "BenchBack",
			size = Vector3.new(4.4, 1.6, 0.5),
			cframe = baseCf * CFrame.new(0, 2.3, 0.9),
			color = accentColor:Lerp(Color3.fromRGB(102, 76, 56), 0.4),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
	elseif station.kind == "Toilet" then
		local stallWallColor = Color3.fromRGB(214, 222, 228)
		makePart({
			name = "StallWallBack",
			size = Vector3.new(5.95, 6.2, 0.35),
			cframe = baseCf * CFrame.new(0, 3.1, 2.625),
			color = stallWallColor,
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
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
		bGui.MaxDistance = 75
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
	local stories = math.max(1, bldg.stories)
	local floorHeight = bldg.floorHeight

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

	local floorThickness = 0.4
	local wallThickness = 1.0
	local pillarWidth = 1.6 -- Proud pilasters (0.3 studs proud of wall faces -> zero coplanar faces!)
	local pillarHalf = pillarWidth * 0.5
	local doorwayWidth = 12.0
	local doorOnNorthEdge = (bldg.doorPosition.z < cz)
	local sign = if doorOnNorthEdge then -1 else 1

	local northWallZ = cz - (d * 0.5 - wallThickness * 0.5)
	local southWallZ = cz + (d * 0.5 - wallThickness * 0.5)
	local westWallX = cx - (w * 0.5 - wallThickness * 0.5)
	local eastWallX = cx + (w * 0.5 - wallThickness * 0.5)

	local frontZ = if doorOnNorthEdge then northWallZ else southWallZ
	local backZ = if doorOnNorthEdge then southWallZ else northWallZ

	-- 1. Ground Floor Slab (inset 0.1 inside outer wall boundary)
	makePart({
		name = "Floor_1F",
		size = Vector3.new(w - 0.2, floorThickness, d - 0.2),
		cframe = CFrame.new(cx, floorThickness * 0.5, cz),
		color = floorColor,
		material = floorMaterial,
		parent = model,
	})

	-- 2. Full-Height Proud Corner Columns rising across all 1, 2, or 3 stories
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

	local spanBetweenColumnsX = w - wallThickness - pillarWidth
	local spanBetweenColumnsZ = d - wallThickness - pillarWidth

	-- 3. Per-Story Walls, Upper Floor Slabs (with Stairwell Openings!), Balcony Railings & Exterior Floor Bands
	for fl = 1, stories do
		local baseY = (fl - 1) * floorHeight
		local storyWallBottom = baseY + floorThickness
		local storyWallHeight = 7.5
		local storyWallCenterY = storyWallBottom + storyWallHeight * 0.5

		-- Back & Side cutaway walls for this story (butt-jointed between corner columns)
		makePart({
			name = string.format("BackWall_%dF", fl),
			size = Vector3.new(spanBetweenColumnsX, storyWallHeight, wallThickness),
			cframe = CFrame.new(cx, storyWallCenterY, backZ),
			color = wallColor,
			material = Enum.Material.SmoothPlastic,
			parent = model,
		})
		makePart({
			name = string.format("LeftWall_%dF", fl),
			size = Vector3.new(wallThickness, storyWallHeight, spanBetweenColumnsZ),
			cframe = CFrame.new(westWallX, storyWallCenterY, cz),
			color = wallColor,
			material = Enum.Material.SmoothPlastic,
			parent = model,
		})
		makePart({
			name = string.format("RightWall_%dF", fl),
			size = Vector3.new(wallThickness, storyWallHeight, spanBetweenColumnsZ),
			cframe = CFrame.new(eastWallX, storyWallCenterY, cz),
			color = wallColor,
			material = Enum.Material.SmoothPlastic,
			parent = model,
		})

		if fl == 1 then
			-- Ground floor front doorway jambs + cutaway observation windows
			local jambWidth = 1.2
			local jambDepth = 1.4
			local jambCenterOffset = doorwayWidth * 0.5 + jambWidth * 0.5

			for _, sideSign in { -1, 1 } do
				makePart({
					name = "DoorJamb",
					size = Vector3.new(jambWidth, storyWallHeight + 0.2, jambDepth),
					cframe = CFrame.new(
						cx + sideSign * jambCenterOffset,
						storyWallBottom + (storyWallHeight + 0.2) * 0.5,
						frontZ
					),
					color = accentColor,
					material = Enum.Material.SmoothPlastic,
					parent = model,
				})
			end

			local jambOuterFromCenter = doorwayWidth * 0.5 + jambWidth
			local columnInnerFromCenter = w * 0.5 - wallThickness * 0.5 - pillarHalf
			local frontSegmentSpan = columnInnerFromCenter - jambOuterFromCenter

			if frontSegmentSpan > 0.8 then
				local sillHeight = 2.4
				local windowHeight = storyWallHeight - sillHeight - 0.3
				for _, sideSign in { -1, 1 } do
					local segCenterX = cx
						+ sideSign * (jambOuterFromCenter + frontSegmentSpan * 0.5)
					makePart({
						name = "FrontWallSill",
						size = Vector3.new(frontSegmentSpan, sillHeight, wallThickness),
						cframe = CFrame.new(segCenterX, storyWallBottom + sillHeight * 0.5, frontZ),
						color = wallColor,
						material = Enum.Material.SmoothPlastic,
						parent = model,
					})
					makePart({
						name = "FrontWindow",
						size = Vector3.new(frontSegmentSpan - 0.4, windowHeight, 0.28),
						cframe = CFrame.new(
							segCenterX,
							storyWallBottom + sillHeight + windowHeight * 0.5,
							frontZ
						),
						color = Color3.fromRGB(175, 220, 245),
						material = Enum.Material.Glass,
						transparency = 0.65,
						canCollide = false,
						parent = model,
					})
					makePart({
						name = "WindowTopTrim",
						size = Vector3.new(frontSegmentSpan, 0.3, wallThickness + 0.16),
						cframe = CFrame.new(
							segCenterX,
							storyWallBottom + storyWallHeight - 0.15,
							frontZ
						),
						color = accentColor,
						material = Enum.Material.SmoothPlastic,
						canCollide = false,
						parent = model,
					})
				end
			end
		else
			-- Upper Floor Slab (leaving West stairwell bay x in [cx - 32.9, cx - 22.0] open for stairs!)
			local slabLeftX = cx - 22.0
			local slabRightX = cx + (w * 0.5 - wallThickness - 0.05)
			local mainDeckWidth = slabRightX - slabLeftX
			local mainDeckCenterX = (slabLeftX + slabRightX) * 0.5
			local interiorDepth = d - wallThickness * 2 - 0.1

			makePart({
				name = string.format("UpperFloorDeck_%dF", fl),
				size = Vector3.new(mainDeckWidth, floorThickness, interiorDepth),
				cframe = CFrame.new(mainDeckCenterX, baseY + floorThickness * 0.5, cz),
				color = floorColor,
				material = floorMaterial,
				parent = model,
			})

			-- Exterior proud inter-story floor band (butt-jointed between corner columns!)
			local bandThickness = wallThickness + 0.24
			local bandHeight = 0.52
			makePart({
				name = string.format("StoryBandBack_%dF", fl),
				size = Vector3.new(spanBetweenColumnsX, bandHeight, bandThickness),
				cframe = CFrame.new(cx, baseY + floorThickness * 0.5, backZ),
				color = accentColor,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = model,
			})
			makePart({
				name = string.format("StoryBandLeft_%dF", fl),
				size = Vector3.new(bandThickness, bandHeight, spanBetweenColumnsZ),
				cframe = CFrame.new(westWallX, baseY + floorThickness * 0.5, cz),
				color = accentColor,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = model,
			})
			makePart({
				name = string.format("StoryBandRight_%dF", fl),
				size = Vector3.new(bandThickness, bandHeight, spanBetweenColumnsZ),
				cframe = CFrame.new(eastWallX, baseY + floorThickness * 0.5, cz),
				color = accentColor,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = model,
			})
			makePart({
				name = string.format("StoryBandFront_%dF", fl),
				size = Vector3.new(spanBetweenColumnsX, bandHeight, bandThickness),
				cframe = CFrame.new(cx, baseY + floorThickness * 0.5, frontZ),
				color = accentColor,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = model,
			})

			-- Clear glass front observation balcony railing on Floor 2 & Floor 3
			local railHeight = 3.2
			makePart({
				name = string.format("BalconyGlass_%dF", fl),
				size = Vector3.new(spanBetweenColumnsX - 0.2, railHeight, 0.26),
				cframe = CFrame.new(cx, storyWallBottom + railHeight * 0.5, frontZ),
				color = Color3.fromRGB(178, 224, 248),
				material = Enum.Material.Glass,
				transparency = 0.62,
				canCollide = true,
				parent = model,
			})
			makePart({
				name = string.format("BalconyHandrail_%dF", fl),
				size = Vector3.new(spanBetweenColumnsX, 0.24, 0.55),
				cframe = CFrame.new(cx, storyWallBottom + railHeight + 0.12, frontZ),
				color = accentColor,
				material = Enum.Material.Metal,
				canCollide = true,
				parent = model,
			})
		end
	end

	-- 4. Walkable Stair Flights & Stairwell Landing Pads for 2- and 3-Story Buildings
	if stories >= 2 then
		local stairFrontZ = cz + sign * 8.0
		local stairBackZ = cz - sign * 7.5
		local innerBackWallZ = cz - sign * (d * 0.5 - wallThickness - 0.05)
		local innerFrontWallZ = cz + sign * (d * 0.5 - wallThickness - 0.05)
		local stepColor = Color3.fromRGB(132, 96, 66)

		-- Flight 1 (1F -> 2F) in outer stairwell lane x = cx - 30.0
		buildStairFlight(
			model,
			cx - 30.0,
			4.4,
			floorThickness,
			floorHeight - floorThickness,
			stairFrontZ,
			stairBackZ,
			stepColor
		)

		-- 2F Back Landing Pad connecting Flight 1 top onto 2F Main Deck
		local westInnerX = cx - (w * 0.5 - wallThickness - 0.05)
		local f2LandingWidth = (cx - 22.05) - westInnerX
		local f2LandingCenterX = (westInnerX + (cx - 22.05)) * 0.5
		local backPadDepth = math.abs(innerBackWallZ - stairBackZ)
		local backPadCenterZ = (innerBackWallZ + stairBackZ) * 0.5

		makePart({
			name = "StairLanding_2F_Back",
			size = Vector3.new(f2LandingWidth, floorThickness, backPadDepth),
			cframe = CFrame.new(
				f2LandingCenterX,
				floorHeight + floorThickness * 0.5,
				backPadCenterZ
			),
			color = floorColor,
			material = floorMaterial,
			parent = model,
		})

		if stories >= 3 then
			-- 2F Front Start Pad for Flight 2 (only spans inner stairwell lane x in [cx - 27.4, cx - 22.05] so Flight 1 headroom stays open!)
			local lane2LeftX = cx - 27.4
			local lane2RightX = cx - 22.05
			local lane2PadW = lane2RightX - lane2LeftX
			local lane2PadCX = (lane2LeftX + lane2RightX) * 0.5
			local frontPadDepth = math.abs(innerFrontWallZ - stairFrontZ)
			local frontPadCenterZ = (innerFrontWallZ + stairFrontZ) * 0.5

			makePart({
				name = "StairLanding_2F_FrontStart",
				size = Vector3.new(lane2PadW, floorThickness, frontPadDepth),
				cframe = CFrame.new(
					lane2PadCX,
					floorHeight + floorThickness * 0.5,
					frontPadCenterZ
				),
				color = floorColor,
				material = floorMaterial,
				parent = model,
			})

			-- Flight 2 (2F -> 3F) in inner stairwell lane x = cx - 25.0
			buildStairFlight(
				model,
				cx - 25.0,
				4.4,
				floorHeight + floorThickness,
				floorHeight - floorThickness,
				stairFrontZ,
				stairBackZ,
				stepColor
			)

			-- 3F Back Landing Pad connecting Flight 2 top onto 3F Main Deck
			makePart({
				name = "StairLanding_3F_Back",
				size = Vector3.new(lane2PadW, floorThickness, backPadDepth),
				cframe = CFrame.new(
					lane2PadCX,
					floorHeight * 2 + floorThickness * 0.5,
					backPadCenterZ
				),
				color = floorColor,
				material = floorMaterial,
				parent = model,
			})
		end
	end

	-- 5. Rooftop Portal Header Beam & Facade Signboard sitting strictly ON TOP of corner columns
	local headerHeight = 1.3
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

	local storyBadge = string.format("%d-STORY ", stories)
	local badgeText = if bldg.kind == "Residential"
		then storyBadge .. "RESIDENTIAL"
		elseif bldg.kind == "Cafe" then storyBadge .. "CAFE & DINER"
		elseif bldg.kind == "Workplace" then storyBadge .. "OFFICE / WORK"
		else "PLAZA & PUBLIC WC"

	local signOffsetZ = if doorOnNorthEdge then -(pillarHalf + 0.55) else (pillarHalf + 0.55)
	local signCf = CFrame.new(cx, pillarHeight - 1.3, frontZ + signOffsetZ)
		* CFrame.Angles(0, if doorOnNorthEdge then math.pi else 0, 0)
	buildSignboard(
		model,
		signCf,
		Vector3.new(math.min(32, w - 6), 4.2, 0.45),
		bldg.name,
		badgeText,
		accentColor
	)

	-- 6. Instantiate interior functional stations across all stories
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

	-- Surrounding grass ground plane
	makePart({
		name = "CityGround",
		size = Vector3.new(city.worldWidth + 200, 2, city.worldDepth + 200),
		cframe = CFrame.new(0, -1, 0),
		color = Color3.fromRGB(84, 136, 78),
		material = Enum.Material.Grass,
		parent = rootFolder,
	})

	-- Two-Lane Roads & Lane Markings
	for _, road in city.roads do
		makePart({
			name = road.id,
			size = Vector3.new(road.size.x, 0.12, road.size.z),
			cframe = CFrame.new(road.center.x, 0.06, road.center.z),
			color = Color3.fromRGB(48, 52, 60),
			material = Enum.Material.Asphalt,
			parent = roadsFolder,
		})

		if road.orientation == "Horizontal" then
			makePart({
				name = "CenterDivider",
				size = Vector3.new(road.size.x * 0.78, 0.04, 0.55),
				cframe = CFrame.new(road.center.x, 0.14, road.center.z),
				color = Color3.fromRGB(232, 194, 72),
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = roadsFolder,
			})
		elseif road.orientation == "Vertical" then
			makePart({
				name = "CenterDivider",
				size = Vector3.new(0.55, 0.04, road.size.z * 0.78),
				cframe = CFrame.new(road.center.x, 0.14, road.center.z),
				color = Color3.fromRGB(232, 194, 72),
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = roadsFolder,
			})
		end
	end

	-- Painted Curbside Parking Bay Boxes
	for _, spot in city.parkingSpots do
		local spotCf = CFrame.new(spot.position.x, 0.145, spot.position.z)
			* CFrame.Angles(0, math.rad(spot.facingYawDeg), 0)
		makePart({
			name = "ParkingBay_" .. spot.id,
			size = Vector3.new(5.2, 0.03, 9.2),
			cframe = spotCf,
			color = Color3.fromRGB(72, 78, 90),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = roadsFolder,
		})
	end

	-- City Blocks, Streetlamps, Pocket Parks & Grand Central Plaza
	for _, block in city.blocks do
		makePart({
			name = string.format("Sidewalk_%d_%d", block.row, block.col),
			size = Vector3.new(block.size.x, 0.24, block.size.z),
			cframe = CFrame.new(block.center.x, 0.12, block.center.z),
			color = Color3.fromRGB(192, 196, 202),
			material = Enum.Material.Concrete,
			parent = blocksFolder,
		})

		local lampOffset = block.size.x * 0.5 - 4.2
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

		if block.hasPocketPark and block.pocketParkSide ~= nil then
			local pSign = if block.pocketParkSide == "North" then -1 else 1
			local parkZ = block.center.z + pSign * 22
			makePart({
				name = string.format("PocketParkLawn_%d_%d", block.row, block.col),
				size = Vector3.new(block.size.x - 16, 0.1, 34),
				cframe = CFrame.new(block.center.x, 0.29, parkZ),
				color = Color3.fromRGB(98, 164, 92),
				material = Enum.Material.Grass,
				parent = blocksFolder,
			})
			buildParkTree(blocksFolder, Vector3.new(block.center.x - 22, 0.34, parkZ - 4), 1.0)
			buildParkTree(blocksFolder, Vector3.new(block.center.x + 20, 0.34, parkZ + 5), 1.15)
			buildParkTree(blocksFolder, Vector3.new(block.center.x + 2, 0.34, parkZ - 6), 0.9)
		end

		if block.isPlaza then
			makePart({
				name = "CentralParkLawn",
				size = Vector3.new(block.size.x - 12, 0.1, block.size.z - 12),
				cframe = CFrame.new(block.center.x, 0.29, block.center.z),
				color = Color3.fromRGB(96, 162, 92),
				material = Enum.Material.Grass,
				parent = blocksFolder,
			})

			buildParkTree(
				blocksFolder,
				Vector3.new(block.center.x - 34, 0.34, block.center.z + 28),
				1.15
			)
			buildParkTree(
				blocksFolder,
				Vector3.new(block.center.x + 34, 0.34, block.center.z + 28),
				1.15
			)

			-- Plaza Food Kiosk Stand
			local kioskPos = Vector3.new(block.center.x - 32, 0.34, block.center.z + 10)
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

			local towerPos = Vector3.new(block.center.x, 0.34, block.center.z + 29)
			makePart({
				name = "ClockTowerPillar",
				size = Vector3.new(4.4, 17.6, 4.4),
				cframe = CFrame.new(towerPos.X, towerPos.Y + 8.8, towerPos.Z),
				color = Color3.fromRGB(64, 72, 86),
				material = Enum.Material.Slate,
				parent = blocksFolder,
			})
			local clockHead = makePart({
				name = "ClockHead",
				size = Vector3.new(5.8, 3.4, 5.8),
				cframe = CFrame.new(towerPos.X, towerPos.Y + 19.3, towerPos.Z),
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
