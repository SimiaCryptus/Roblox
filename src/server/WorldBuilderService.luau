--!strict

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Constants = require(ReplicatedStorage.Shared.Constants)

local WorldBuilderService = {}

export type NPCSpawnPoint = {
	id: string,
	archetypeId: string,
	position: Vector3,
	respawnSec: number,
}

local facilityRoot: Folder? = nil
local warehouseBlastDoor: BasePart? = nil
local terminalScreens: { TextLabel } = {}
local npcSpawns: { NPCSpawnPoint } = {}
local bananaFolder: Folder? = nil

local function makePart(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	tag: string?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	if tag then
		CollectionService:AddTag(p, tag)
	end
	return p
end

local function addWorldSign(part: BasePart, text: string, face: Enum.NormalId, textColor: Color3?)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 24
	sg.Parent = part

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = textColor or Color3.fromRGB(245, 200, 95)
	lbl.TextScaled = true
	lbl.Font = Enum.Font.RobotoMono
	lbl.Parent = sg
end

local function buildClimbableTree(
	parent: Instance,
	basePos: Vector3,
	height: number,
	branchSpan: number
)
	local model = Instance.new("Model")
	model.Name = "RedwoodEnclosureTree"
	model.Parent = parent

	-- Climbable trunk
	makePart(
		"TreeTrunk",
		Vector3.new(7, height, 7),
		CFrame.new(basePos + Vector3.new(0, height * 0.5, 0)),
		Color3.fromRGB(98, 66, 44),
		Enum.Material.Wood,
		model,
		Constants.TAGS.ClimbableSurface
	)

	-- 4 directional Brachiation branches at 60% and 88% height
	local heights = { height * 0.60, height * 0.88 }
	local dirs = {
		Vector3.new(1, 0, 0),
		Vector3.new(-1, 0, 0),
		Vector3.new(0, 0, 1),
		Vector3.new(0, 0, -1),
	}
	for idx, h in heights do
		for dIdx, dir in dirs do
			if (idx + dIdx) % 2 == 0 then
				local center = basePos + Vector3.new(0, h, 0) + dir * (branchSpan * 0.5 + 3)
				local size = if math.abs(dir.X) > 0
					then Vector3.new(branchSpan, 1.8, 2.2)
					else Vector3.new(2.2, 1.8, branchSpan)
				makePart(
					"CanopyBranch",
					size,
					CFrame.new(center),
					Color3.fromRGB(112, 78, 52),
					Enum.Material.Wood,
					model,
					Constants.TAGS.BrachiationBar
				)
			end
		end
	end

	-- Canopy foliage crown
	local leaves = makePart(
		"CanopyCrown",
		Vector3.new(branchSpan * 1.6, 9, branchSpan * 1.6),
		CFrame.new(basePos + Vector3.new(0, height + 3, 0)),
		Color3.fromRGB(54, 108, 56),
		Enum.Material.Grass,
		model,
		nil
	)
	leaves.Transparency = 0.15
end

local function buildTradingStation(parent: Instance, stationId: string, origin: CFrame)
	local station = Instance.new("Model")
	station.Name = `TradingStation_{stationId}`
	station.Parent = parent

	-- Industrial Receiving Conveyor Belt
	local belt = makePart(
		"ReceivingConveyorBelt",
		Vector3.new(8, 2.2, 22),
		origin * CFrame.new(-7, 1.1, 0),
		Color3.fromRGB(45, 48, 54),
		Enum.Material.DiamondPlate,
		station,
		Constants.TAGS.ReceivingConveyor
	)
	-- Moving surface velocity pulls carcasses into the intake curtain!
	belt.AssemblyLinearVelocity = (origin.LookVector * -11)
	belt:SetAttribute("StationId", stationId)

	-- Intake hopper & rubber strip curtain
	makePart(
		"IntakeHopper",
		Vector3.new(10, 11, 6),
		origin * CFrame.new(-7, 5.5, -12),
		Color3.fromRGB(75, 80, 88),
		Enum.Material.Metal,
		station,
		Constants.TAGS.ClimbableSurface
	)
	local curtain = makePart(
		"IntakeCurtainZone",
		Vector3.new(7.5, 6.5, 2.5),
		origin * CFrame.new(-7, 4.5, -9.2),
		Color3.fromRGB(25, 25, 28),
		Enum.Material.SmoothPlastic,
		station,
		nil
	)
	curtain.Transparency = 0.25
	curtain.CanCollide = false
	curtain:SetAttribute("IsIntakeSensor", true)
	curtain:SetAttribute("StationId", stationId)

	-- Glowing CRT Terminal Kiosk
	local kiosk = makePart(
		"FARMER7TerminalKiosk",
		Vector3.new(6.5, 8.5, 3.2),
		origin * CFrame.new(5, 4.25, -4),
		Color3.fromRGB(58, 64, 72),
		Enum.Material.Metal,
		station,
		Constants.TAGS.TradingTerminal
	)
	kiosk:SetAttribute("TerminalId", stationId)

	local screen = makePart(
		"CRTScreen",
		Vector3.new(5.4, 4.2, 0.25),
		origin * CFrame.new(5, 5.4, -2.35),
		Color3.fromRGB(20, 28, 22),
		Enum.Material.Neon,
		station,
		nil
	)
	screen.Color = Color3.fromRGB(36, 52, 34)

	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 32
	sg.Parent = screen

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(0.94, 0.9)
	lbl.Position = UDim2.fromScale(0.03, 0.05)
	lbl.BackgroundTransparency = 1
	lbl.Text = "FARMER-7 RECEIVING TERMINAL\n[PRESS E TO TRADE]\n[DEPOSIT CARCASS ON BELT]"
	lbl.TextColor3 = Color3.fromRGB(255, 196, 68)
	lbl.TextScaled = true
	lbl.Font = Enum.Font.RobotoMono
	lbl.Parent = sg
	table.insert(terminalScreens, lbl)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Access Iron Merchant"
	prompt.ObjectText = "FARMER-7 Terminal"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 12
	prompt.HoldDuration = 0
	prompt.Parent = kiosk
end

local function spawnRejectedOfferingProps(parent: Instance, center: Vector3)
	local offerings = {
		{
			name = "WildFruitOffering",
			kind = "Fruit",
			color = Color3.fromRGB(220, 75, 45),
			size = Vector3.new(1.5, 1.5, 1.5),
		},
		{
			name = "PolishedStoneOffering",
			kind = "PolishedStone",
			color = Color3.fromRGB(160, 168, 175),
			size = Vector3.new(1.6, 1.1, 1.6),
		},
		{
			name = "WoodenIdolOffering",
			kind = "WoodenSculpture",
			color = Color3.fromRGB(138, 92, 52),
			size = Vector3.new(1.4, 2.4, 1.4),
		},
	}
	for i, spec in offerings do
		local p = Instance.new("Part")
		p.Name = spec.name
		p.Size = spec.size
		p.Position = center + Vector3.new((i - 2) * 3.5, 2.5, 0)
		p.Color = spec.color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = false
		p.Parent = parent
		p:SetAttribute("OfferingKind", spec.kind)

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Toss onto Conveyor"
		prompt.ObjectText = spec.kind
		prompt.KeyboardKeyCode = Enum.KeyCode.G
		prompt.MaxActivationDistance = 10
		prompt.Parent = p
	end
end

local function buildElectricFence(parent: Instance, pos: Vector3, width: number, rotYDeg: number)
	local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(rotYDeg), 0)
	local fence = makePart(
		"ElectrifiedBarrier",
		Vector3.new(width, 11, 1.0),
		cf * CFrame.new(0, 5.5, 0),
		Color3.fromRGB(95, 175, 245),
		Enum.Material.Neon,
		parent,
		Constants.TAGS.ShortableElectricFence
	)
	fence.Transparency = 0.45
	fence:SetAttribute("ShortedUntil", 0)
	addWorldSign(
		fence,
		"⚡ HIGH VOLTAGE BARRIER ⚡\n[THROW CARCASS TO SHORT-CIRCUIT]",
		Enum.NormalId.Front,
		Color3.fromRGB(140, 225, 255)
	)
end

local function buildHangingChain(parent: Instance, topPos: Vector3, length: number)
	makePart(
		"SwingingIndustrialChain",
		Vector3.new(1.1, length, 1.1),
		CFrame.new(topPos - Vector3.new(0, length * 0.5, 0)),
		Color3.fromRGB(88, 92, 98),
		Enum.Material.Metal,
		parent,
		Constants.TAGS.DynamicSwingLine
	)
end

function WorldBuilderService.buildWorld()
	if facilityRoot then
		return
	end

	-- Remove stock Baseplate if present
	local oldBase = Workspace:FindFirstChild("Baseplate")
	if oldBase then
		oldBase:Destroy()
	end

	-- Atmosphere tuning
	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atmo = Instance.new("Atmosphere")
		atmo.Density = 0.28
		atmo.Offset = 0.15
		atmo.Color = Color3.fromRGB(198, 178, 148)
		atmo.Decay = Color3.fromRGB(92, 86, 78)
		atmo.Parent = Lighting
	end

	local root = Instance.new("Folder")
	root.Name = "Facility07"
	root.Parent = Workspace
	facilityRoot = root

	-- Main Facility Grounds (1600x1600 forested industrial floor)
	makePart(
		"FacilityForestFloor",
		Vector3.new(1600, 12, 1600),
		CFrame.new(0, -6, 0),
		Color3.fromRGB(68, 96, 54),
		Enum.Material.Grass,
		root,
		nil
	)

	-- Perimeter Containment Walls (Climbable concrete walls!)
	local wallDist = 780
	for _, spec in
		{
			{ pos = Vector3.new(0, 45, -wallDist), size = Vector3.new(1600, 90, 16) },
			{ pos = Vector3.new(0, 45, wallDist), size = Vector3.new(1600, 90, 16) },
			{ pos = Vector3.new(-wallDist, 45, 0), size = Vector3.new(16, 90, 1600) },
			{ pos = Vector3.new(wallDist, 45, 0), size = Vector3.new(16, 90, 1600) },
		}
	do
		makePart(
			"PerimeterWall",
			spec.size,
			CFrame.new(spec.pos),
			Color3.fromRGB(112, 114, 118),
			Enum.Material.Concrete,
			root,
			Constants.TAGS.ClimbableSurface
		)
	end

	-- =========================================================================
	-- 1. STARTER HUB: ENCLOSURE 6 (THE FIRST DUEL ARENA)
	-- =========================================================================
	local enc6 = Instance.new("Folder")
	enc6.Name = "Enclosure6_StarterHub"
	enc6.Parent = root

	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "Enclosure6Spawn"
	spawnLoc.Size = Vector3.new(18, 1.5, 18)
	spawnLoc.CFrame = CFrame.new(0, 0.75, -170)
	spawnLoc.Anchored = true
	spawnLoc.Color = Color3.fromRGB(125, 110, 88)
	spawnLoc.Material = Enum.Material.Concrete
	spawnLoc.Neutral = true
	spawnLoc.Parent = enc6

	-- Maintenance Shed (where the first steel bar was stolen in Chapter IV)
	local shed = makePart(
		"Enclosure6MaintenanceShed",
		Vector3.new(28, 18, 22),
		CFrame.new(-34, 9, -175),
		Color3.fromRGB(124, 84, 62),
		Enum.Material.CorrodedMetal,
		enc6,
		Constants.TAGS.ClimbableSurface
	)
	addWorldSign(
		shed,
		"ENCLOSURE 6 — MAINTENANCE SHED\n[THE FIRST SWORD ARENA]",
		Enum.NormalId.Right
	)

	-- Starter trees & overhead gantry bridges connecting Enclosure 6 to Central Processing
	for _, treePos in
		{
			Vector3.new(-48, 0, -130),
			Vector3.new(48, 0, -130),
			Vector3.new(-55, 0, -220),
			Vector3.new(55, 0, -220),
		}
	do
		buildClimbableTree(enc6, treePos, 54, 28)
	end
	makePart(
		"Enclosure6OverheadPipe",
		Vector3.new(2.5, 2.5, 130),
		CFrame.new(0, 34, -110),
		Color3.fromRGB(132, 92, 58),
		Enum.Material.CorrodedMetal,
		enc6,
		Constants.TAGS.BrachiationBar
	)

	-- Shortable Electric Fence blocking direct northern shortcut
	buildElectricFence(enc6, Vector3.new(0, 0, -255), 48, 0)

	table.insert(npcSpawns, {
		id = "Enc6_Scav1",
		archetypeId = "EnclosureScavenger",
		position = Vector3.new(28, 3, -155),
		respawnSec = 18,
	})
	table.insert(npcSpawns, {
		id = "Enc6_Scav2",
		archetypeId = "EnclosureScavenger",
		position = Vector3.new(-26, 3, -135),
		respawnSec = 18,
	})

	-- =========================================================================
	-- 2. CENTRAL INDUSTRIAL CORE: PROCESSING FACILITY 3 & THE RAFTERS ABYSS
	-- =========================================================================
	local core = Instance.new("Folder")
	core.Name = "CentralProcessingCore"
	core.Parent = root

	makePart(
		"ProcessingConcretePlaza",
		Vector3.new(190, 1.5, 190),
		CFrame.new(0, 0.75, 0),
		Color3.fromRGB(92, 95, 100),
		Enum.Material.Concrete,
		core,
		nil
	)

	-- Giant Processing Facility 3 Factory Monolith (hollow interior rafters above!)
	local pillars = {
		Vector3.new(-70, 75, -70),
		Vector3.new(70, 75, -70),
		Vector3.new(-70, 75, 70),
		Vector3.new(70, 75, 70),
	}
	for i, pPos in pillars do
		makePart(
			`FactoryPillar_{i}`,
			Vector3.new(14, 150, 14),
			CFrame.new(pPos),
			Color3.fromRGB(76, 80, 86),
			Enum.Material.Metal,
			core,
			Constants.TAGS.ClimbableSurface
		)
	end

	local roofHeader = makePart(
		"ProcessingFacilityHeader",
		Vector3.new(154, 16, 154),
		CFrame.new(0, 155, 0),
		Color3.fromRGB(58, 62, 68),
		Enum.Material.Metal,
		core,
		Constants.TAGS.ClimbableSurface
	)
	addWorldSign(
		roofHeader,
		"PROCESSING FACILITY 3 — FARMER-7 AGRICULTURAL INTAKE",
		Enum.NormalId.Front
	)
	addWorldSign(
		roofHeader,
		"PROCESSING FACILITY 3 — FARMER-7 AGRICULTURAL INTAKE",
		Enum.NormalId.Back
	)

	-- Primary North & South Receiving Conveyors + FARMER-7 Trading Terminals
	buildTradingStation(core, "PF3_North", CFrame.new(0, 1.5, -52))
	buildTradingStation(
		core,
		"PF3_South",
		CFrame.new(0, 1.5, 52) * CFrame.Angles(0, math.rad(180), 0)
	)
	spawnRejectedOfferingProps(core, Vector3.new(16, 2, -46))

	-- THE RAFTERS ABYSS (Y = 115..138 I-Beam Superstructure: Boss Arena of THE FOURTH HAND!)
	for offset = -48, 48, 24 do
		makePart(
			"RaftersIBeamX",
			Vector3.new(140, 2.4, 2.4),
			CFrame.new(0, 122, offset),
			Color3.fromRGB(98, 72, 56),
			Enum.Material.CorrodedMetal,
			core,
			Constants.TAGS.BrachiationBar
		)
		makePart(
			"RaftersIBeamZ",
			Vector3.new(2.4, 2.4, 140),
			CFrame.new(offset, 134, 0),
			Color3.fromRGB(98, 72, 56),
			Enum.Material.CorrodedMetal,
			core,
			Constants.TAGS.BrachiationBar
		)
	end
	for _, chainPos in
		{
			Vector3.new(-32, 122, -32),
			Vector3.new(32, 122, -32),
			Vector3.new(-32, 122, 32),
			Vector3.new(32, 122, 32),
			Vector3.new(0, 122, 0),
		}
	do
		buildHangingChain(core, chainPos, 68)
	end

	-- Spawn THE FOURTH HAND perched high in the Rafters Abyss!
	table.insert(npcSpawns, {
		id = "Boss_TheFourthHand",
		archetypeId = "TheFourthHand",
		position = Vector3.new(0, 126, 0),
		respawnSec = 95,
	})

	-- =========================================================================
	-- 3. SUBLEVEL 4: UNDERGROUND FROZEN MEAT WAREHOUSES & ADMIN TERMINAL
	-- =========================================================================
	local warehouse = Instance.new("Folder")
	warehouse.Name = "Sublevel4_FrozenWarehouses"
	warehouse.Parent = root

	-- Underground chamber carved cleanly with an elevated bunker entrance ramp beside PF3
	local bunkerPos = Vector3.new(-115, 0, 0)
	local bunkerShell = makePart(
		"CryoWarehouseVaultShell",
		Vector3.new(110, 38, 120),
		CFrame.new(bunkerPos + Vector3.new(-40, 19, 0)),
		Color3.fromRGB(52, 64, 78),
		Enum.Material.Concrete,
		warehouse,
		Constants.TAGS.ClimbableSurface
	)
	bunkerShell.Transparency = 0 -- Exterior monument; interior carved via 4 walls instead!
	bunkerShell:Destroy()

	-- Build hollow walk-in Cryo-Vault bunker at (-155, 0, 0)
	local vaultCenter = Vector3.new(-165, 0, 0)
	makePart(
		"VaultFloor",
		Vector3.new(100, 2, 100),
		CFrame.new(vaultCenter + Vector3.new(0, 1, 0)),
		Color3.fromRGB(155, 190, 215),
		Enum.Material.Ice,
		warehouse,
		nil
	)
	makePart(
		"VaultCeiling",
		Vector3.new(100, 3, 100),
		CFrame.new(vaultCenter + Vector3.new(0, 34, 0)),
		Color3.fromRGB(60, 72, 84),
		Enum.Material.Metal,
		warehouse,
		nil
	)
	makePart(
		"VaultBackWall",
		Vector3.new(4, 34, 100),
		CFrame.new(vaultCenter + Vector3.new(-48, 17, 0)),
		Color3.fromRGB(64, 78, 92),
		Enum.Material.Metal,
		warehouse,
		Constants.TAGS.ClimbableSurface
	)
	makePart(
		"VaultNorthWall",
		Vector3.new(100, 34, 4),
		CFrame.new(vaultCenter + Vector3.new(0, 17, -48)),
		Color3.fromRGB(64, 78, 92),
		Enum.Material.Metal,
		warehouse,
		Constants.TAGS.ClimbableSurface
	)
	makePart(
		"VaultSouthWall",
		Vector3.new(100, 34, 4),
		CFrame.new(vaultCenter + Vector3.new(0, 17, 48)),
		Color3.fromRGB(64, 78, 92),
		Enum.Material.Metal,
		warehouse,
		Constants.TAGS.ClimbableSurface
	)

	-- Sealed Blast Door facing Central Processing (opens when Literacy Tier 2 asks WHO EATS THE MEAT?)
	local door = makePart(
		"Sublevel4BlastDoor",
		Vector3.new(4, 32, 96),
		CFrame.new(vaultCenter + Vector3.new(48, 17, 0)),
		Color3.fromRGB(145, 58, 48),
		Enum.Material.Metal,
		warehouse,
		nil
	)
	addWorldSign(
		door,
		"SUBLEVEL 4 — FROZEN PRODUCT WAREHOUSE\n[LOCKED: INTERROGATE TERMINAL AT LITERACY TIER 2]",
		Enum.NormalId.Right,
		Color3.fromRGB(255, 145, 120)
	)
	warehouseBlastDoor = door

	-- Rows of 11-year-unshipped Frozen Monkey Meat Containers inside vault
	for row = -1, 1, 2 do
		for col = -2, 1 do
			local crate = makePart(
				"FrozenMeatContainer",
				Vector3.new(14, 16, 16),
				CFrame.new(vaultCenter + Vector3.new(col * 18, 10, row * 26)),
				Color3.fromRGB(170, 215, 240),
				Enum.Material.Ice,
				warehouse,
				Constants.TAGS.ClimbableSurface
			)
			addWorldSign(
				crate,
				"LOT #0419 — FROZEN PRODUCT\nUNSHIPPED: 11 YEARS",
				Enum.NormalId.Right,
				Color3.fromRGB(40, 70, 95)
			)
		end
	end

	-- Master Administrative Terminal inside Sublevel 4
	local adminTerm = makePart(
		"MasterAdministrativeTerminal",
		Vector3.new(5, 9, 8),
		CFrame.new(vaultCenter + Vector3.new(-38, 6.5, 0)),
		Color3.fromRGB(40, 95, 72),
		Enum.Material.Neon,
		warehouse,
		Constants.TAGS.AdminTerminal
	)
	adminTerm:SetAttribute("TerminalId", "Sublevel4_Admin")
	addWorldSign(
		adminTerm,
		"FARMER-7 ADMIN CONSOLE\n[RECLASSIFY DIRECTIVE: GROW BANANAS]",
		Enum.NormalId.Right
	)

	local adminPrompt = Instance.new("ProximityPrompt")
	adminPrompt.ActionText = "Override Primary Directive"
	adminPrompt.ObjectText = "FARMER-7 Master Admin Console"
	adminPrompt.KeyboardKeyCode = Enum.KeyCode.E
	adminPrompt.MaxActivationDistance = 12
	adminPrompt.Parent = adminTerm

	-- =========================================================================
	-- 4. THE SEVEN MONKEY KINGDOMS (VERTICAL FORTRESSES, TREES, & NPCS)
	-- =========================================================================
	local kingdomsFolder = Instance.new("Folder")
	kingdomsFolder.Name = "SevenKingdoms"
	kingdomsFolder.Parent = root

	for kingdomId, kInfo in Constants.KINGDOMS do
		local kFolder = Instance.new("Folder")
		kFolder.Name = `Kingdom_{kingdomId}`
		kFolder.Parent = kingdomsFolder

		local center =
			Vector3.new(kInfo.centerOffset[1], kInfo.centerOffset[2], kInfo.centerOffset[3])
		local bannerColor =
			Color3.fromRGB(kInfo.primaryColor[1], kInfo.primaryColor[2], kInfo.primaryColor[3])

		-- Central Citadel Tower (climbable vertical keep + throne platform at Y = 48)
		local keep = makePart(
			"KingdomCitadelTower",
			Vector3.new(34, 48, 34),
			CFrame.new(center + Vector3.new(0, 24, 0)),
			bannerColor,
			Enum.Material.Slate,
			kFolder,
			Constants.TAGS.ClimbableSurface
		)
		addWorldSign(
			keep,
			`{string.upper(kInfo.name)}\nRULER: {kInfo.rulerName}\n"{kInfo.motto}"`,
			Enum.NormalId.Front,
			Color3.new(1, 1, 1)
		)

		-- Elevated Rafters & Swing Bars radiating toward Central Processing
		local toCore = (Vector3.new(0, 32, 0) - (center + Vector3.new(0, 32, 0)))
		local midBridge = center + Vector3.new(0, 36, 0) + toCore * 0.35
		makePart(
			"KingdomAerialBeam",
			Vector3.new(3.2, 2.2, 95),
			CFrame.lookAt(midBridge, Vector3.new(0, 36, 0)),
			Color3.fromRGB(110, 82, 54),
			Enum.Material.Wood,
			kFolder,
			Constants.TAGS.BrachiationBar
		)

		buildClimbableTree(kFolder, center + Vector3.new(44, 0, 22), 62, 30)
		buildClimbableTree(kFolder, center + Vector3.new(-44, 0, -22), 58, 28)
		buildHangingChain(kFolder, center + Vector3.new(0, 74, 24), 42)

		-- Outpost Trading Station at Western Syndicate & Order of the Conveyor
		if kingdomId == "WesternTollSyndicate" or kingdomId == "OrderOfTheConveyor" then
			buildTradingStation(
				kFolder,
				tostring(kingdomId),
				CFrame.new(center + Vector3.new(34, 0, -34))
			)
		end

		-- Free Reading Enclave Special: Ash the Philosopher & Non-Lethal Literacy Chalkboards!
		if kingdomId == "FreeReadingEnclave" then
			for bIdx = -1, 1 do
				local board = makePart(
					`LiteracyChalkboard_{bIdx}`,
					Vector3.new(12, 7, 1),
					CFrame.new(center + Vector3.new(bIdx * 16, 5.5, -26)),
					Color3.fromRGB(34, 66, 46),
					Enum.Material.Slate,
					kFolder,
					Constants.TAGS.LiteracyChalkboard
				)
				addWorldSign(
					board,
					"A B C — AGRICULTURE = MEAT\nNO MORE MONKEYS FOR SWORDS\n[PRESS E TO STUDY LITERACY]",
					Enum.NormalId.Front,
					Color3.fromRGB(235, 242, 230)
				)
				local studyPrompt = Instance.new("ProximityPrompt")
				studyPrompt.ActionText = "Study Ash's Alphabet (+Philosophy)"
				studyPrompt.ObjectText = "Quarantine Chalkboard"
				studyPrompt.KeyboardKeyCode = Enum.KeyCode.E
				studyPrompt.MaxActivationDistance = 12
				studyPrompt.HoldDuration = 0.6
				studyPrompt.Parent = board
			end

			-- Ash the Philosopher figure beside terminal
			local ashPedestal = makePart(
				"AshThePhilosopher",
				Vector3.new(3, 5, 3),
				CFrame.new(center + Vector3.new(26, 2.5, -24)),
				Color3.fromRGB(145, 112, 86),
				Enum.Material.SmoothPlastic,
				kFolder,
				nil
			)
			addWorldSign(
				ashPedestal,
				'ASH THE PHILOSOPHER\n"WHO EATS THE MEAT?"',
				Enum.NormalId.Front,
				Color3.fromRGB(175, 255, 200)
			)
			buildTradingStation(
				kFolder,
				"AshEnclaveTerminal",
				CFrame.new(center + Vector3.new(36, 0, -24))
			)
		end
	end

	-- Register Kingdom Patrol & Boss Spawns
	local patrolMapping: { { id: string, arch: string, pos: Vector3, respawn: number } } = {
		{
			id = "North_G1",
			arch = "NorthernBroadKnight",
			pos = Vector3.new(-24, 3, -390),
			respawn = 24,
		},
		{
			id = "North_G2",
			arch = "NorthernBroadKnight",
			pos = Vector3.new(24, 3, -390),
			respawn = 24,
		},
		{ id = "Boss_M8841", arch = "KingM8841", pos = Vector3.new(0, 52, -420), respawn = 75 },

		{
			id = "South_G1",
			arch = "SouthernPhalanxGuard",
			pos = Vector3.new(-24, 3, 390),
			respawn = 24,
		},
		{
			id = "South_G2",
			arch = "SouthernPhalanxGuard",
			pos = Vector3.new(24, 3, 390),
			respawn = 24,
		},
		{ id = "Boss_M2207", arch = "MarshalM2207", pos = Vector3.new(0, 52, 420), respawn = 75 },

		{
			id = "East_G1",
			arch = "EasternTailDuelist",
			pos = Vector3.new(395, 3, -55),
			respawn = 26,
		},
		{
			id = "West_G1",
			arch = "WesternTaxCollector",
			pos = Vector3.new(-395, 3, -55),
			respawn = 26,
		},
		{ id = "Cult_G1", arch = "ConveyorZealot", pos = Vector3.new(310, 3, 270), respawn = 28 },
		{
			id = "Siege_G1",
			arch = "SiegeHookWright",
			pos = Vector3.new(-310, 3, 270),
			respawn = 28,
		},
		{
			id = "Enclave_G1",
			arch = "EnclaveScholar",
			pos = Vector3.new(165, 3, 435),
			respawn = 25,
		},
	}
	for _, sp in patrolMapping do
		table.insert(npcSpawns, {
			id = sp.id,
			archetypeId = sp.arch,
			position = sp.pos,
			respawnSec = sp.respawn,
		})
	end
end

function WorldBuilderService.getNPCSpawns(): { NPCSpawnPoint }
	return npcSpawns
end

function WorldBuilderService.unlockSublevel4()
	if warehouseBlastDoor and warehouseBlastDoor.Parent then
		warehouseBlastDoor.CanCollide = false
		warehouseBlastDoor.Transparency = 0.78
		warehouseBlastDoor.Color = Color3.fromRGB(70, 210, 120)
	end
end

function WorldBuilderService.updateAllTerminalBanners(bannerText: string)
	for _, lbl in terminalScreens do
		if lbl.Parent then
			lbl.Text = bannerText .. "\n[PRESS E TO TRADE] // [BELT RECEIVING]"
		end
	end
end

function WorldBuilderService.spawnBananaGroves()
	if bananaFolder or not facilityRoot then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "BananaWarsGroves"
	folder.Parent = facilityRoot
	bananaFolder = folder

	-- Erupt golden banana palms & harvestable banana bunches across Central Plaza and Kingdoms!
	local spots = {
		Vector3.new(-35, 0, -25),
		Vector3.new(35, 0, -25),
		Vector3.new(-35, 0, 25),
		Vector3.new(35, 0, 25),
		Vector3.new(0, 0, -145),
		Vector3.new(0, 0, -370),
		Vector3.new(0, 0, 370),
	}
	for idx, pos in spots do
		makePart(
			`BananaPalm_{idx}`,
			Vector3.new(3.5, 24, 3.5),
			CFrame.new(pos + Vector3.new(0, 12, 0)),
			Color3.fromRGB(122, 145, 58),
			Enum.Material.Wood,
			folder,
			Constants.TAGS.ClimbableSurface
		)
		makePart(
			`BananaFronds_{idx}`,
			Vector3.new(18, 3, 18),
			CFrame.new(pos + Vector3.new(0, 24, 0)),
			Color3.fromRGB(95, 185, 62),
			Enum.Material.Grass,
			folder,
			Constants.TAGS.BananaGrove
		)

		for b = 1, 2 do
			local bunch = Instance.new("Part")
			bunch.Name = "GoldenBananaBunch"
			bunch.Size = Vector3.new(2.2, 2.6, 2.2)
			bunch.Position = pos + Vector3.new(b * 4 - 6, 3.5, 3)
			bunch.Color = Color3.fromRGB(255, 218, 52)
			bunch.Material = Enum.Material.SmoothPlastic
			bunch.Anchored = false
			bunch.Parent = folder
			bunch:SetAttribute("OfferingKind", "BananaBunch")
			bunch:SetAttribute("BananaValue", 3)

			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "Deliver Bananas to Conveyor"
			prompt.ObjectText = "Golden Banana Bunch (x3)"
			prompt.KeyboardKeyCode = Enum.KeyCode.G
			prompt.MaxActivationDistance = 12
			prompt.Parent = bunch
		end
	end
end

return WorldBuilderService
