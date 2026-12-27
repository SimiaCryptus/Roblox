--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GummyCatalog = require(ReplicatedStorage.Shared.GummyCatalog)

export type FactoryRefs = {
	root: Folder,
	syrupLiquid: Part,
	syrupBubbles: ParticleEmitter,
	whiskRotor: Part,
	conveyorBelt: Part,
	chuteExitCFrame: CFrame,
	packingBinCenter: Vector3,
	showcaseAnchor: CFrame,
	showcaseContainer: Folder,
	showcaseLabel: TextLabel,
	autoBotHead: Part,
	autoBotLight: PointLight,
	rainbowBands: { Part },
	customerOrderLabels: { TextLabel },
	feverConfetti: ParticleEmitter,
	prompts: {
		Craft: ProximityPrompt,
		Orders: ProximityPrompt,
		Upgrades: ProximityPrompt,
		Jar: ProximityPrompt,
		Codex: ProximityPrompt,
	},
}

local FactoryBuilder = {}

local function makePart(props: {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	reflectance: number?,
	shape: Enum.PartType?,
	canCollide: boolean?,
	parent: Instance,
}): Part
	local part = Instance.new("Part")
	part.Name = props.name
	part.Size = props.size
	part.CFrame = props.cframe
	part.Color = props.color
	part.Material = props.material or Enum.Material.SmoothPlastic
	part.Transparency = props.transparency or 0
	part.Reflectance = props.reflectance or 0
	part.Shape = props.shape or Enum.PartType.Block
	part.Anchored = true
	part.CanCollide = if props.canCollide ~= nil then props.canCollide else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.parent
	return part
end

local function addBillboardSign(
	adornee: BasePart,
	title: string,
	subtitle: string,
	accentColor: Color3,
	studsOffset: Vector3
): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = "StationBillboard"
	gui.Size = UDim2.fromOffset(230, 74)
	gui.StudsOffset = studsOffset
	gui.AlwaysOnTop = false
	gui.MaxDistance = 75
	gui.Parent = adornee

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromRGB(28, 22, 46)
	frame.BackgroundTransparency = 0.12
	frame.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = accentColor
	stroke.Thickness = 3
	stroke.Parent = frame

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -12, 0.55, 0)
	titleLbl.Position = UDim2.fromOffset(6, 4)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.FredokaOne
	titleLbl.Text = title
	titleLbl.TextColor3 = accentColor
	titleLbl.TextScaled = true
	titleLbl.Parent = frame

	local subLbl = Instance.new("TextLabel")
	subLbl.Name = "Subtitle"
	subLbl.Size = UDim2.new(1, -12, 0.4, 0)
	subLbl.Position = UDim2.new(0, 6, 0.56, 0)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.GothamBold
	subLbl.Text = subtitle
	subLbl.TextColor3 = Color3.fromRGB(245, 240, 255)
	subLbl.TextScaled = true
	subLbl.Parent = frame

	return subLbl
end

local function addPrompt(parent: BasePart, actionText: string, objectText: string): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = parent
	return prompt
end

local function setupLighting()
	Lighting.ClockTime = 11.5
	Lighting.Brightness = 1.55
	Lighting.Ambient = Color3.fromRGB(115, 102, 138)
	Lighting.OutdoorAmbient = Color3.fromRGB(128, 122, 156)
	Lighting.GlobalShadows = true
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.6

	for _, child in Lighting:GetChildren() do
		if
			child:IsA("BloomEffect")
			or child:IsA("ColorCorrectionEffect")
			or child:IsA("Atmosphere")
		then
			child:Destroy()
		end
	end

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.14
	bloom.Size = 16
	bloom.Threshold = 1.65
	bloom.Parent = Lighting

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Saturation = 0.12
	cc.Contrast = 0.06
	cc.Brightness = -0.02
	cc.Parent = Lighting

	local atmo = Instance.new("Atmosphere")
	atmo.Density = 0.22
	atmo.Color = Color3.fromRGB(245, 214, 240)
	atmo.Decay = Color3.fromRGB(175, 210, 250)
	atmo.Glare = 0.08
	atmo.Haze = 0.35
	atmo.Parent = Lighting
end

function FactoryBuilder.build(): FactoryRefs
	-- Clear default baseplate if present so our candy factory shines
	local existingBaseplate = Workspace:FindFirstChild("Baseplate")
	if existingBaseplate then
		existingBaseplate:Destroy()
	end
	local existingFactory = Workspace:FindFirstChild("GummyFactory")
	if existingFactory then
		existingFactory:Destroy()
	end

	setupLighting()

	local root = Instance.new("Folder")
	root.Name = "GummyFactory"
	root.Parent = Workspace

	-- 1. Glossy Pastel Candy Floor & Outer Plaza
	makePart({
		name = "OuterFloor",
		size = Vector3.new(180, 2, 180),
		cframe = CFrame.new(0, -1.2, 0),
		color = Color3.fromRGB(178, 162, 214),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})

	-- Checkerboard candy tiles in the central lab
	local tileSize = 10
	for gx = -3, 3 do
		for gz = -2, 3 do
			local isAlt = (gx + gz) % 2 == 0
			makePart({
				name = `Tile_{gx}_{gz}`,
				size = Vector3.new(tileSize - 0.18, 0.4, tileSize - 0.18),
				cframe = CFrame.new(gx * tileSize, -0.05, gz * tileSize),
				color = if isAlt
					then Color3.fromRGB(224, 206, 242)
					else Color3.fromRGB(168, 218, 238),
				material = Enum.Material.SmoothPlastic,
				reflectance = 0.02,
				parent = root,
			})
		end
	end

	-- Candy-cane perimeter pillars & neon caps (Cylinder length is X axis!)
	local pillarSpots = {
		Vector3.new(-35, 0, -24),
		Vector3.new(35, 0, -24),
		Vector3.new(-35, 0, 34),
		Vector3.new(35, 0, 34),
		Vector3.new(-35, 0, 5),
		Vector3.new(35, 0, 5),
	}
	for idx, pos in pillarSpots do
		local stripeColor = if idx % 2 == 0
			then Color3.fromRGB(255, 88, 148)
			else Color3.fromRGB(64, 198, 255)
		makePart({
			name = `Pillar_{idx}`,
			size = Vector3.new(18, 3.0, 3.0),
			cframe = CFrame.new(pos + Vector3.new(0, 9, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			color = Color3.fromRGB(244, 236, 252),
			shape = Enum.PartType.Cylinder,
			parent = root,
		})
		for ring = 1, 3 do
			makePart({
				name = `PillarRing_{idx}_{ring}`,
				size = Vector3.new(1.1, 3.25, 3.25),
				cframe = CFrame.new(pos + Vector3.new(0, ring * 4.5, 0))
					* CFrame.Angles(0, 0, math.rad(90)),
				color = stripeColor,
				shape = Enum.PartType.Cylinder,
				parent = root,
			})
		end
		makePart({
			name = `PillarGlow_{idx}`,
			size = Vector3.new(3.6, 1.2, 3.6),
			cframe = CFrame.new(pos + Vector3.new(0, 18.4, 0)),
			color = stripeColor,
			material = Enum.Material.Neon,
			parent = root,
		})
	end

	-- SpawnLocation facing the hero gummy line
	local spawnPad = Instance.new("SpawnLocation")
	spawnPad.Name = "GummySpawn"
	spawnPad.Size = Vector3.new(10, 0.5, 10)
	spawnPad.CFrame = CFrame.new(0, 0.25, 24)
	spawnPad.Color = Color3.fromRGB(255, 118, 176)
	spawnPad.Material = Enum.Material.SmoothPlastic
	spawnPad.Anchored = true
	spawnPad.Neutral = true
	spawnPad.Duration = 0
	spawnPad.Parent = root

	makePart({
		name = "SpawnTrim",
		size = Vector3.new(10.8, 0.25, 10.8),
		cframe = CFrame.new(0, 0.12, 24),
		color = Color3.fromRGB(255, 220, 88),
		material = Enum.Material.Neon,
		canCollide = false,
		parent = root,
	})

	-- 2. Hero Rainbow Arch & Giant GUMMY LAB! Sign behind the conveyor
	local rainbowColors = {
		Color3.fromRGB(255, 76, 122),
		Color3.fromRGB(255, 174, 58),
		Color3.fromRGB(255, 234, 72),
		Color3.fromRGB(88, 236, 134),
		Color3.fromRGB(72, 194, 255),
		Color3.fromRGB(178, 96, 255),
	}
	local rainbowBands: { Part } = {}
	local segments = 24
	for i, col in rainbowColors do
		local radius = 23 - i * 1.15
		local segLength = (math.pi * radius / segments) + 0.65
		for seg = 0, segments do
			local theta = (seg / segments) * math.pi
			local x = math.cos(theta) * radius
			local y = math.sin(theta) * radius + 1.0
			local band = makePart({
				name = `Rainbow_{i}_{seg}`,
				size = Vector3.new(1.15, segLength, 1.4),
				cframe = CFrame.new(x, y, -20) * CFrame.Angles(0, 0, theta),
				color = col,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = root,
			})
			table.insert(rainbowBands, band)
		end
	end

	-- Giant Overhead Signboard (Back face points +Z toward Spawn!)
	local signBoard = makePart({
		name = "MainSignBoard",
		size = Vector3.new(28, 6.4, 1.4),
		cframe = CFrame.new(0, 15.2, -18),
		color = Color3.fromRGB(36, 22, 66),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})
	makePart({
		name = "MainSignBorder",
		size = Vector3.new(28.8, 7.2, 0.8),
		cframe = CFrame.new(0, 15.2, -18.2),
		color = Color3.fromRGB(255, 96, 178),
		material = Enum.Material.Neon,
		canCollide = false,
		parent = root,
	})
	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Face = Enum.NormalId.Back
	surfaceGui.CanvasSize = Vector2.new(900, 220)
	surfaceGui.LightInfluence = 0
	surfaceGui.Parent = signBoard

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Size = UDim2.fromScale(1, 0.72)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = Enum.Font.FredokaOne
	headerTitle.Text = "GUMMY LAB!"
	headerTitle.TextColor3 = Color3.fromRGB(255, 102, 186)
	headerTitle.TextStrokeColor3 = Color3.fromRGB(255, 245, 255)
	headerTitle.TextStrokeTransparency = 0.2
	headerTitle.TextScaled = true
	headerTitle.Parent = surfaceGui

	local headerSub = Instance.new("TextLabel")
	headerSub.Size = UDim2.fromScale(1, 0.28)
	headerSub.Position = UDim2.fromScale(0, 0.7)
	headerSub.BackgroundTransparency = 1
	headerSub.Font = Enum.Font.GothamBold
	headerSub.Text = "MIX  •  STIR  •  POP  •  TASTE  •  SUGAR RUSH!"
	headerSub.TextColor3 = Color3.fromRGB(130, 240, 255)
	headerSub.TextScaled = true
	headerSub.Parent = surfaceGui

	-- Fever confetti emitter suspended above plaza
	local confettiHost = makePart({
		name = "FeverConfettiHost",
		size = Vector3.new(44, 1, 36),
		cframe = CFrame.new(0, 24, 4),
		color = Color3.fromRGB(255, 255, 255),
		transparency = 1,
		canCollide = false,
		parent = root,
	})
	local feverConfetti = Instance.new("ParticleEmitter")
	feverConfetti.Name = "SugarRushConfetti"
	feverConfetti.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 140)),
		ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 224, 70)),
		ColorSequenceKeypoint.new(0.66, Color3.fromRGB(70, 230, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(185, 95, 255)),
	})
	feverConfetti.Size = NumberSequence.new(0.45)
	feverConfetti.Lifetime = NumberRange.new(3.5, 5.5)
	feverConfetti.Rate = 45
	feverConfetti.Speed = NumberRange.new(4, 9)
	feverConfetti.EmissionDirection = Enum.NormalId.Bottom
	feverConfetti.RotSpeed = NumberRange.new(-180, 180)
	feverConfetti.Enabled = false
	feverConfetti.Parent = confettiHost

	-- 3. Station 1: Syrup Mixer Vat (x = -16, z = -7)
	makePart({
		name = "VatBase",
		size = Vector3.new(9, 2.2, 9),
		cframe = CFrame.new(-16, 1.1, -7),
		color = Color3.fromRGB(64, 58, 96),
		material = Enum.Material.Metal,
		parent = root,
	})
	local vatGlass = makePart({
		name = "VatGlassTank",
		size = Vector3.new(7.4, 6.2, 7.4),
		cframe = CFrame.new(-16, 5.3, -7),
		color = Color3.fromRGB(220, 246, 255),
		material = Enum.Material.Glass,
		transparency = 0.68,
		parent = root,
	})
	local defaultColor = GummyCatalog.FLAVORS[1].color
	local syrupLiquid = makePart({
		name = "SyrupLiquid",
		size = Vector3.new(6.6, 4.4, 6.6),
		cframe = CFrame.new(-16, 4.5, -7),
		color = Color3.fromRGB(defaultColor.r, defaultColor.g, defaultColor.b),
		material = Enum.Material.Neon,
		transparency = 0.25,
		canCollide = false,
		parent = root,
	})
	local syrupBubbles = Instance.new("ParticleEmitter")
	syrupBubbles.Name = "SyrupBubbles"
	syrupBubbles.Color = ColorSequence.new(syrupLiquid.Color, Color3.fromRGB(255, 255, 255))
	syrupBubbles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(0.8, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	syrupBubbles.Lifetime = NumberRange.new(1.1, 2.0)
	syrupBubbles.Rate = 18
	syrupBubbles.Speed = NumberRange.new(1.8, 3.6)
	syrupBubbles.EmissionDirection = Enum.NormalId.Top
	syrupBubbles.Parent = syrupLiquid

	-- Rotating mixer whisk inside vat
	local whiskRotor = makePart({
		name = "WhiskRotor",
		size = Vector3.new(4.8, 0.45, 0.65),
		cframe = CFrame.new(-16, 6.6, -7),
		color = Color3.fromRGB(225, 235, 248),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = root,
	})
	makePart({
		name = "VatRim",
		size = Vector3.new(8.2, 0.7, 8.2),
		cframe = CFrame.new(-16, 8.6, -7),
		color = Color3.fromRGB(255, 92, 162),
		material = Enum.Material.Neon,
		parent = root,
	})

	local craftPromptHost = makePart({
		name = "CraftConsole",
		size = Vector3.new(4, 3.2, 2.2),
		cframe = CFrame.new(-16, 1.6, -1),
		color = Color3.fromRGB(255, 86, 152),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})
	addBillboardSign(
		vatGlass,
		"GUMMY MIXER VAT",
		"Press [E] or click COOK to craft!",
		Color3.fromRGB(255, 108, 178),
		Vector3.new(0, 6.2, 0)
	)
	local craftPrompt = addPrompt(craftPromptHost, "Mix & Cook Gummies!", "Gummy Mixer Vat")

	-- 4. Mold Press + Glowing Conveyor Belt + Packing Bin
	makePart({
		name = "MoldPressArch",
		size = Vector3.new(4, 6.8, 6.2),
		cframe = CFrame.new(-10, 3.4, -7),
		color = Color3.fromRGB(92, 74, 150),
		material = Enum.Material.Metal,
		parent = root,
	})
	makePart({
		name = "MoldGlowStrip",
		size = Vector3.new(4.2, 0.6, 6.4),
		cframe = CFrame.new(-10, 6.9, -7),
		color = Color3.fromRGB(82, 232, 255),
		material = Enum.Material.Neon,
		parent = root,
	})

	-- Moving Conveyor Belt
	local conveyorBelt = makePart({
		name = "GummyConveyor",
		size = Vector3.new(22, 1.1, 4.6),
		cframe = CFrame.new(2, 2.0, -7),
		color = Color3.fromRGB(48, 42, 74),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})
	conveyorBelt.AssemblyLinearVelocity = Vector3.new(9, 0, 0)

	-- Neon speed strips along belt & glass guardrails
	for i = -4, 4 do
		makePart({
			name = `BeltChevron_{i}`,
			size = Vector3.new(0.4, 0.1, 3.6),
			cframe = CFrame.new(2 + i * 2.2, 2.58, -7),
			color = Color3.fromRGB(96, 235, 255),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = root,
		})
	end
	makePart({
		name = "ConveyorRailFront",
		size = Vector3.new(22, 1.4, 0.35),
		cframe = CFrame.new(2, 3.2, -4.65),
		color = Color3.fromRGB(190, 240, 255),
		material = Enum.Material.Glass,
		transparency = 0.6,
		parent = root,
	})
	makePart({
		name = "ConveyorRailBack",
		size = Vector3.new(22, 1.4, 0.35),
		cframe = CFrame.new(2, 3.2, -9.35),
		color = Color3.fromRGB(190, 240, 255),
		material = Enum.Material.Glass,
		transparency = 0.6,
		parent = root,
	})

	-- Auto-Gummy Bot perched beside conveyor
	makePart({
		name = "AutoBotPedestal",
		size = Vector3.new(3.2, 2.4, 3.2),
		cframe = CFrame.new(2, 1.2, -12),
		color = Color3.fromRGB(70, 65, 112),
		material = Enum.Material.Metal,
		parent = root,
	})
	local autoBotHead = makePart({
		name = "AutoBotHead",
		size = Vector3.new(2.4, 2.1, 2.4),
		cframe = CFrame.new(2, 3.6, -12),
		color = Color3.fromRGB(110, 224, 255),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})
	local autoBotLight = Instance.new("PointLight")
	autoBotLight.Color = Color3.fromRGB(90, 240, 255)
	autoBotLight.Range = 12
	autoBotLight.Brightness = 0
	autoBotLight.Parent = autoBotHead
	addBillboardSign(
		autoBotHead,
		"AUTO-GUMMY BOT",
		"Unlock in Upgrades!",
		Color3.fromRGB(100, 238, 255),
		Vector3.new(0, 3.1, 0)
	)

	-- Packing & Sell Jar Bin at end of conveyor (x = 16, z = -7)
	local binFloor = makePart({
		name = "PackingBinBase",
		size = Vector3.new(7, 1.2, 7),
		cframe = CFrame.new(16, 0.6, -7),
		color = Color3.fromRGB(255, 206, 62),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})
	-- Transparent walls around packing bin
	local binWallOffsets = {
		{ Vector3.new(0, 2.1, 3.3), Vector3.new(7, 3.2, 0.4) },
		{ Vector3.new(0, 2.1, -3.3), Vector3.new(7, 3.2, 0.4) },
		{ Vector3.new(3.3, 2.1, 0), Vector3.new(0.4, 3.2, 7) },
	}
	for idx, wall in binWallOffsets do
		makePart({
			name = `BinWall_{idx}`,
			size = wall[2],
			cframe = CFrame.new(16 + wall[1].X, wall[1].Y, -7 + wall[1].Z),
			color = Color3.fromRGB(255, 240, 175),
			material = Enum.Material.Glass,
			transparency = 0.55,
			parent = root,
		})
	end
	addBillboardSign(
		binFloor,
		"GUMMY JAR & SELL",
		"Sell, Favorite, or EAT for Buffs!",
		Color3.fromRGB(255, 218, 72),
		Vector3.new(0, 6.2, 0)
	)
	local jarPrompt = addPrompt(binFloor, "Open Gummy Jar & Sell", "Packing Jar")

	-- 5. Central Showcase Dome (x = 0, z = 6)
	local showcaseBase = makePart({
		name = "ShowcasePedestal",
		size = Vector3.new(7.5, 2.2, 7.5),
		cframe = CFrame.new(0, 1.1, 6),
		color = Color3.fromRGB(255, 250, 255),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})
	makePart({
		name = "ShowcaseGoldRing",
		size = Vector3.new(8, 0.45, 8),
		cframe = CFrame.new(0, 2.2, 6),
		color = Color3.fromRGB(255, 208, 66),
		material = Enum.Material.Neon,
		canCollide = false,
		parent = root,
	})
	makePart({
		name = "ShowcaseGlassDome",
		size = Vector3.new(7.4, 7.4, 7.4),
		cframe = CFrame.new(0, 5.4, 6),
		color = Color3.fromRGB(210, 245, 255),
		material = Enum.Material.Glass,
		transparency = 0.78,
		shape = Enum.PartType.Ball,
		canCollide = false,
		parent = root,
	})
	local showcaseLabel = addBillboardSign(
		showcaseBase,
		"PRIZE SHOWCASE",
		"Craft your first gummy to display!",
		Color3.fromRGB(255, 215, 78),
		Vector3.new(0, 8.8, 0)
	)
	local codexPrompt =
		addPrompt(showcaseBase, "View Secret Recipe Codex", "Gummy Showcase & Codex")

	local showcaseContainer = Instance.new("Folder")
	showcaseContainer.Name = "ShowcaseGummy"
	showcaseContainer.Parent = root

	-- 6. Customer Order Counter (x = -21, z = 11)
	local orderCounter = makePart({
		name = "OrderCounter",
		size = Vector3.new(4, 3.2, 16),
		cframe = CFrame.new(-21, 1.6, 11),
		color = Color3.fromRGB(255, 122, 178),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})
	makePart({
		name = "OrderAwning",
		size = Vector3.new(5.5, 0.6, 16.8),
		cframe = CFrame.new(-22.5, 10.2, 11) * CFrame.Angles(0, 0, math.rad(-10)),
		color = Color3.fromRGB(96, 206, 255),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})
	addBillboardSign(
		orderCounter,
		"CUSTOMER ORDERS",
		"Bonus Coins & Sugar Stars!",
		Color3.fromRGB(110, 232, 255),
		Vector3.new(0, 10.6, 0)
	)
	local ordersPrompt = addPrompt(orderCounter, "Serve Customer Orders", "Gummy Bar Counter")

	-- 3 Cute Gummy Critter Customers behind counter
	local customerColors = {
		Color3.fromRGB(255, 112, 166),
		Color3.fromRGB(74, 196, 255),
		Color3.fromRGB(175, 104, 255),
	}
	local customerOrderLabels: { TextLabel } = {}
	for i = 1, 3 do
		local zPos = 11 + (i - 2) * 5.2
		makePart({
			name = `CustomerBody_{i}`,
			size = Vector3.new(1.8, 2.4, 1.8),
			cframe = CFrame.new(-24.2, 1.4, zPos),
			color = customerColors[i],
			material = Enum.Material.SmoothPlastic,
			parent = root,
		})
		local head = makePart({
			name = `CustomerHead_{i}`,
			size = Vector3.new(1.7, 1.7, 1.7),
			cframe = CFrame.new(-24.2, 3.5, zPos),
			color = customerColors[i],
			shape = Enum.PartType.Ball,
			material = Enum.Material.SmoothPlastic,
			parent = root,
		})
		local lbl = addBillboardSign(
			head,
			`Customer #{i}`,
			"Waiting for gummies!",
			customerColors[i],
			Vector3.new(0, 2.5, 0)
		)
		local bGui = lbl:FindFirstAncestorOfClass("BillboardGui")
		if bGui then
			bGui.Size = UDim2.fromOffset(160, 52)
			bGui.MaxDistance = 26
		end
		table.insert(customerOrderLabels, lbl)
	end

	-- 7. Upgrade & Unlock Kiosk (x = 21, z = 11)
	local upgradeKiosk = makePart({
		name = "UpgradeKiosk",
		size = Vector3.new(4, 3.6, 12),
		cframe = CFrame.new(21, 1.8, 11),
		color = Color3.fromRGB(132, 92, 255),
		material = Enum.Material.SmoothPlastic,
		parent = root,
	})
	makePart({
		name = "UpgradeScreen",
		size = Vector3.new(0.4, 4.4, 10),
		cframe = CFrame.new(20.6, 5.8, 11),
		color = Color3.fromRGB(82, 232, 255),
		material = Enum.Material.Neon,
		parent = root,
	})
	addBillboardSign(
		upgradeKiosk,
		"UPGRADES & SHOP",
		"Flavors, Molds, Coatings & Bots!",
		Color3.fromRGB(185, 128, 255),
		Vector3.new(0, 8.2, 0)
	)
	local upgradesPrompt =
		addPrompt(upgradeKiosk, "Open Upgrades & Shop", "Confectionery Tech Shop")

	return {
		root = root,
		syrupLiquid = syrupLiquid,
		syrupBubbles = syrupBubbles,
		whiskRotor = whiskRotor,
		conveyorBelt = conveyorBelt,
		chuteExitCFrame = CFrame.new(-7.5, 4.6, -7),
		packingBinCenter = Vector3.new(16, 2.4, -7),
		showcaseAnchor = CFrame.new(0, 4.8, 6),
		showcaseContainer = showcaseContainer,
		showcaseLabel = showcaseLabel,
		autoBotHead = autoBotHead,
		autoBotLight = autoBotLight,
		rainbowBands = rainbowBands,
		customerOrderLabels = customerOrderLabels,
		feverConfetti = feverConfetti,
		prompts = {
			Craft = craftPrompt,
			Orders = ordersPrompt,
			Upgrades = upgradesPrompt,
			Jar = jarPrompt,
			Codex = codexPrompt,
		},
	}
end

return FactoryBuilder
