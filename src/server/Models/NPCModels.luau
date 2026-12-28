--!strict

local NPCModels = {}

export type LimbPivot = {
	model: Model,
	pivot: Part,
	restOffset: CFrame,
}

export type HumanRig = {
	model: Model,
	root: Part,
	head: LimbPivot,
	leftArm: LimbPivot,
	rightArm: LimbPivot,
	leftLeg: LimbPivot,
	rightLeg: LimbPivot,
	rootHalfHeight: number,
	holdsRightProp: boolean,
	holdsLeftProp: boolean,
}

export type GlazierRig = {
	model: Model,
	root: Part,
	head: LimbPivot,
	leftArm: LimbPivot,
	rightArm: LimbPivot,
	leftLeg: LimbPivot,
	rightLeg: LimbPivot,
	rootHalfHeight: number,
	side: "Left" | "Right",
}

export type CarriedGlassRig = {
	model: Model,
	pane: Part,
	centerHeight: number,
}

export type QuadrupedRig = {
	model: Model,
	root: Part,
	head: LimbPivot,
	frontLeftLeg: LimbPivot,
	frontRightLeg: LimbPivot,
	backLeftLeg: LimbPivot,
	backRightLeg: LimbPivot,
	tailBase: LimbPivot,
	tailTip: LimbPivot?,
	rootHalfHeight: number,
}

type HumanOutfitSpec = {
	skin: Color3,
	hair: Color3,
	outerwear: Color3,
	outerwearAccent: Color3,
	shirt: Color3,
	trousers: Color3,
	shoes: Color3,
	shoeSole: Color3,
	bagColor: Color3,
	outerStyle: "Bomber" | "Hoodie" | "Windbreaker" | "Cardigan" | "Flannel" | "PufferVest",
	headStyle: "Quiff" | "Beanie" | "CapPonytail" | "WavyBob" | "FlatCap" | "SweptWave",
	hatColor: Color3,
	hasBackpack: boolean,
	hasGlasses: boolean,
	rightProp: "Coffee" | "LunchBag" | "None",
	leftProp: "Coffee" | "LunchBag" | "None",
}

local HUMAN_OUTFITS: { HumanOutfitSpec } = {
	{
		-- Human 1: Park commuter in navy bomber jacket & backpack with hot coffee
		skin = Color3.fromRGB(224, 178, 144),
		hair = Color3.fromRGB(54, 38, 28),
		outerwear = Color3.fromRGB(38, 58, 92),
		outerwearAccent = Color3.fromRGB(26, 38, 62),
		shirt = Color3.fromRGB(242, 242, 246),
		trousers = Color3.fromRGB(58, 62, 70),
		shoes = Color3.fromRGB(186, 48, 46),
		shoeSole = Color3.fromRGB(244, 244, 246),
		bagColor = Color3.fromRGB(124, 78, 46),
		outerStyle = "Bomber",
		headStyle = "Quiff",
		hatColor = Color3.fromRGB(38, 58, 92),
		hasBackpack = true,
		hasGlasses = false,
		rightProp = "Coffee",
		leftProp = "None",
	},
	{
		-- Human 2: Stroller in forest-olive pullover hoodie, burgundy beanie & paper lunch bag
		skin = Color3.fromRGB(118, 78, 54),
		hair = Color3.fromRGB(28, 22, 20),
		outerwear = Color3.fromRGB(76, 98, 68),
		outerwearAccent = Color3.fromRGB(58, 76, 52),
		shirt = Color3.fromRGB(226, 178, 64),
		trousers = Color3.fromRGB(44, 62, 88),
		shoes = Color3.fromRGB(176, 126, 68),
		shoeSole = Color3.fromRGB(46, 38, 32),
		bagColor = Color3.fromRGB(82, 74, 64),
		outerStyle = "Hoodie",
		headStyle = "Beanie",
		hatColor = Color3.fromRGB(142, 42, 54),
		hasBackpack = false,
		hasGlasses = false,
		rightProp = "None",
		leftProp = "LunchBag",
	},
	{
		-- Human 3: Sporty jogger/student in coral-teal windbreaker & cap with ponytail + coffee
		skin = Color3.fromRGB(240, 202, 176),
		hair = Color3.fromRGB(88, 56, 36),
		outerwear = Color3.fromRGB(222, 92, 78),
		outerwearAccent = Color3.fromRGB(46, 146, 148),
		shirt = Color3.fromRGB(228, 232, 236),
		trousers = Color3.fromRGB(36, 46, 68),
		shoes = Color3.fromRGB(238, 242, 246),
		shoeSole = Color3.fromRGB(64, 164, 168),
		bagColor = Color3.fromRGB(52, 64, 86),
		outerStyle = "Windbreaker",
		headStyle = "CapPonytail",
		hatColor = Color3.fromRGB(38, 54, 88),
		hasBackpack = true,
		hasGlasses = false,
		rightProp = "Coffee",
		leftProp = "None",
	},
	{
		-- Human 4: Cafe Plaza diner in camel trench cardigan, glasses & satchel + bakery lunch bag
		skin = Color3.fromRGB(198, 152, 116),
		hair = Color3.fromRGB(36, 28, 28),
		outerwear = Color3.fromRGB(192, 148, 102),
		outerwearAccent = Color3.fromRGB(162, 120, 78),
		shirt = Color3.fromRGB(184, 212, 236),
		trousers = Color3.fromRGB(48, 52, 58),
		shoes = Color3.fromRGB(98, 42, 38),
		shoeSole = Color3.fromRGB(34, 28, 28),
		bagColor = Color3.fromRGB(112, 66, 42),
		outerStyle = "Cardigan",
		headStyle = "WavyBob",
		hatColor = Color3.fromRGB(36, 28, 28),
		hasBackpack = false,
		hasGlasses = true,
		rightProp = "LunchBag",
		leftProp = "None",
	},
	{
		-- Human 5: Creative urbanite in burgundy flannel jacket, flat cap, glasses & coffee
		skin = Color3.fromRGB(168, 118, 84),
		hair = Color3.fromRGB(122, 58, 36),
		outerwear = Color3.fromRGB(136, 46, 56),
		outerwearAccent = Color3.fromRGB(88, 32, 40),
		shirt = Color3.fromRGB(238, 232, 218),
		trousers = Color3.fromRGB(38, 40, 46),
		shoes = Color3.fromRGB(42, 44, 48),
		shoeSole = Color3.fromRGB(240, 240, 242),
		bagColor = Color3.fromRGB(84, 96, 68),
		outerStyle = "Flannel",
		headStyle = "FlatCap",
		hatColor = Color3.fromRGB(68, 70, 76),
		hasBackpack = true,
		hasGlasses = true,
		rightProp = "None",
		leftProp = "Coffee",
	},
	{
		-- Human 6: Cafe regular in teal quilted puffer vest carrying BOTH coffee AND lunch bag!
		skin = Color3.fromRGB(236, 192, 166),
		hair = Color3.fromRGB(198, 156, 94),
		outerwear = Color3.fromRGB(38, 128, 136),
		outerwearAccent = Color3.fromRGB(28, 96, 104),
		shirt = Color3.fromRGB(236, 228, 212),
		trousers = Color3.fromRGB(154, 134, 98),
		shoes = Color3.fromRGB(92, 62, 42),
		shoeSole = Color3.fromRGB(40, 32, 28),
		bagColor = Color3.fromRGB(164, 118, 72),
		outerStyle = "PufferVest",
		headStyle = "SweptWave",
		hatColor = Color3.fromRGB(198, 156, 94),
		hasBackpack = false,
		hasGlasses = false,
		rightProp = "Coffee",
		leftProp = "LunchBag",
	},
}

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Parent = parent
	return p
end

local function makeWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = material or Enum.Material.SmoothPlastic
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Anchored = true
	w.CanCollide = false
	w.CanQuery = false
	w.Parent = parent
	return w
end

local function createLimbPivot(
	parentModel: Model,
	name: string,
	rootCF: CFrame,
	restOffset: CFrame
): LimbPivot
	local sub = Instance.new("Model")
	sub.Name = name
	sub.Parent = parentModel

	local piv = Instance.new("Part")
	piv.Name = "Pivot"
	piv.Size = Vector3.new(0.2, 0.2, 0.2)
	piv.Transparency = 1
	piv.Anchored = true
	piv.CanCollide = false
	piv.CanQuery = false
	piv.CastShadow = false
	piv.CFrame = rootCF * restOffset
	piv.Parent = sub

	sub.PrimaryPart = piv
	return {
		model = sub,
		pivot = piv,
		restOffset = restOffset,
	}
end

local function tagPedestrian(part: BasePart, humanId: number, district: string)
	part.CanQuery = true
	part:SetAttribute("TargetKind", "Pedestrian")
	part:SetAttribute("HumanId", humanId)
	part:SetAttribute("District", district)
end

local function buildCoffeeCup(parent: Instance, handCF: CFrame, sleeveColor: Color3)
	local cupCenter = handCF * CFrame.new(0, -0.05, -0.82) * CFrame.Angles(math.rad(-10), 0, 0)
	local cylUp = CFrame.Angles(0, 0, math.rad(90))

	-- White paper cup body
	makePart(
		parent,
		"CoffeeCup",
		Vector3.new(1.52, 1.04, 1.04),
		cupCenter * cylUp,
		Color3.fromRGB(246, 244, 238),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	-- Corrugated cardboard sleeve
	makePart(
		parent,
		"CoffeeSleeve",
		Vector3.new(0.72, 1.12, 1.12),
		cupCenter * CFrame.new(0, 0.04, 0) * cylUp,
		sleeveColor,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	-- Snap-on dome sippy lid + rim
	makePart(
		parent,
		"CoffeeLidRim",
		Vector3.new(0.18, 1.18, 1.18),
		cupCenter * CFrame.new(0, 0.82, 0) * cylUp,
		Color3.fromRGB(250, 250, 252),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	makePart(
		parent,
		"CoffeeLidTop",
		Vector3.new(0.18, 1.02, 1.02),
		cupCenter * CFrame.new(0, 0.94, 0) * cylUp,
		Color3.fromRGB(242, 242, 246),
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	makePart(
		parent,
		"CoffeeSipTab",
		Vector3.new(0.24, 0.12, 0.22),
		cupCenter * CFrame.new(0, 1.04, -0.34),
		Color3.fromRGB(62, 58, 56)
	)
end

local function buildPaperLunchBag(parent: Instance, handCF: CFrame)
	local bagTop = handCF * CFrame.new(0, -0.35, -0.72) * CFrame.Angles(math.rad(-8), 0, 0)
	local kraft = Color3.fromRGB(192, 146, 94)
	local kraftDark = Color3.fromRGB(166, 122, 74)

	-- Main brown kraft paper sack
	makePart(
		parent,
		"LunchBagBody",
		Vector3.new(1.38, 1.92, 1.08),
		bagTop * CFrame.new(0, -1.02, 0),
		kraft,
		Enum.Material.SmoothPlastic
	)
	-- Side gusset crease shadows
	for _, sx in { -1, 1 } do
		makePart(
			parent,
			"LunchBagGusset",
			Vector3.new(0.08, 1.75, 0.42),
			bagTop * CFrame.new(sx * 0.68, -1.02, 0),
			kraftDark
		)
	end
	-- Twice-folded crimped top closure + red bakery sticker
	makePart(
		parent,
		"LunchBagFold",
		Vector3.new(1.40, 0.42, 0.56),
		bagTop * CFrame.new(0, 0.02, -0.18) * CFrame.Angles(math.rad(24), 0, 0),
		kraftDark
	)
	makePart(
		parent,
		"DeliSticker",
		Vector3.new(0.42, 0.34, 0.08),
		bagTop * CFrame.new(0, -0.12, -0.54),
		Color3.fromRGB(198, 52, 46)
	)
end

local function buildHumanLeg(
	leg: LimbPivot,
	trouserColor: Color3,
	cuffColor: Color3,
	shoeColor: Color3,
	soleColor: Color3,
	hasStripe: boolean
)
	local pCF = leg.pivot.CFrame
	-- Hip joint & upper thigh (ground is at y = -6.9 from hip pivot)
	makePart(
		leg.model,
		"Thigh",
		Vector3.new(1.56, 2.95, 1.66),
		pCF * CFrame.new(0, -1.45, 0),
		trouserColor,
		Enum.Material.Fabric
	)
	makePart(
		leg.model,
		"Knee",
		Vector3.new(1.48, 1.48, 1.54),
		pCF * CFrame.new(0, -2.90, 0),
		trouserColor,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	makePart(
		leg.model,
		"Shin",
		Vector3.new(1.42, 2.75, 1.52),
		pCF * CFrame.new(0, -4.22, 0),
		trouserColor,
		Enum.Material.Fabric
	)
	makePart(
		leg.model,
		"TrouserCuff",
		Vector3.new(1.52, 0.44, 1.62),
		pCF * CFrame.new(0, -5.44, 0),
		cuffColor,
		Enum.Material.Fabric
	)
	if hasStripe then
		for _, sx in { -1, 1 } do
			makePart(
				leg.model,
				"TrackStripe",
				Vector3.new(0.10, 5.1, 0.28),
				pCF * CFrame.new(sx * 0.76, -2.85, 0),
				soleColor
			)
		end
	end

	-- Sneaker / Boot assembly (bottom of sole exactly at y = -6.90)
	makePart(
		leg.model,
		"ShoeCollar",
		Vector3.new(1.46, 0.64, 1.64),
		pCF * CFrame.new(0, -5.86, -0.04),
		shoeColor
	)
	makePart(
		leg.model,
		"ShoeUpper",
		Vector3.new(1.56, 0.74, 2.38),
		pCF * CFrame.new(0, -6.26, -0.34),
		shoeColor
	)
	makeWedge(
		leg.model,
		"ShoeToe",
		Vector3.new(1.52, 0.56, 0.96),
		pCF * CFrame.new(0, -6.36, -1.42),
		shoeColor
	)
	makePart(
		leg.model,
		"ShoeOutsole",
		Vector3.new(1.64, 0.36, 2.86),
		pCF * CFrame.new(0, -6.72, -0.44),
		soleColor
	)
	-- Laces
	for i = 1, 2 do
		makePart(
			leg.model,
			"ShoeLace",
			Vector3.new(0.92, 0.12, 0.18),
			pCF * CFrame.new(0, -5.92 - i * 0.14, -0.78 - i * 0.24),
			soleColor
		)
	end
end

local function buildHumanArm(
	arm: LimbPivot,
	isRight: boolean,
	sleeveColor: Color3,
	cuffColor: Color3,
	handColor: Color3,
	isSkinForearm: boolean,
	propKind: "Coffee" | "LunchBag" | "None",
	sleevePropColor: Color3
)
	local pCF = arm.pivot.CFrame
	local sideSign = if isRight then 1 else -1

	makePart(
		arm.model,
		"ShoulderCap",
		Vector3.new(1.38, 1.38, 1.38),
		pCF * CFrame.new(0, -0.08, 0),
		sleeveColor,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	makePart(
		arm.model,
		"UpperArm",
		Vector3.new(1.26, 2.35, 1.32),
		pCF * CFrame.new(0, -1.25, 0),
		sleeveColor,
		Enum.Material.Fabric
	)
	local forearmCF = pCF * CFrame.new(0, -3.32, -0.14) * CFrame.Angles(math.rad(8), 0, 0)
	makePart(
		arm.model,
		"Forearm",
		Vector3.new(1.14, 2.15, 1.20),
		forearmCF,
		if isSkinForearm then cuffColor else sleeveColor,
		Enum.Material.Fabric
	)
	makePart(
		arm.model,
		"SleeveCuff",
		Vector3.new(1.22, 0.38, 1.28),
		pCF * CFrame.new(0, -4.32, -0.24) * CFrame.Angles(math.rad(8), 0, 0),
		cuffColor,
		Enum.Material.Fabric
	)

	local handCF = pCF * CFrame.new(0, -4.92, -0.32) * CFrame.Angles(math.rad(10), 0, 0)
	makePart(arm.model, "Hand", Vector3.new(0.94, 1.02, 1.02), handCF, handColor)
	makePart(
		arm.model,
		"Thumb",
		Vector3.new(0.34, 0.54, 0.38),
		handCF * CFrame.new(-sideSign * 0.48, 0.08, -0.32) * CFrame.Angles(math.rad(20), 0, 0),
		handColor
	)

	if propKind == "Coffee" then
		buildCoffeeCup(arm.model, handCF, sleevePropColor)
	elseif propKind == "LunchBag" then
		buildPaperLunchBag(arm.model, handCF)
	end
end

function NPCModels.buildHuman(
	humanId: number,
	spawnFootPos: Vector3,
	district: string,
	parent: Instance
): HumanRig
	local spec = HUMAN_OUTFITS[((humanId - 1) % #HUMAN_OUTFITS) + 1]
	local rootHalfHeight = 7.6
	local rootCF = CFrame.new(spawnFootPos + Vector3.new(0, rootHalfHeight, 0))

	local model = Instance.new("Model")
	model.Name = `Human_{humanId}`
	model.Parent = parent

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(4.2, rootHalfHeight * 2, 3.2)
	root.CFrame = rootCF
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.CanQuery = true
	root.CastShadow = false
	root.CollisionGroup = "HumanNPC"
	root.Parent = model
	model.PrimaryPart = root
	tagPedestrian(root, humanId, district)

	local function gy(h: number): number
		return h - rootHalfHeight
	end

	-- Pelvis, Belt & Inner Shirt
	local pelvis = makePart(
		model,
		"Pelvis",
		Vector3.new(3.64, 1.25, 2.12),
		rootCF * CFrame.new(0, gy(7.15), 0),
		spec.trousers,
		Enum.Material.Fabric
	)
	tagPedestrian(pelvis, humanId, district)

	makePart(
		model,
		"Belt",
		Vector3.new(3.76, 0.40, 2.22),
		rootCF * CFrame.new(0, gy(7.62), 0),
		Color3.fromRGB(54, 38, 28)
	)
	makePart(
		model,
		"BeltBuckle",
		Vector3.new(0.72, 0.48, 0.16),
		rootCF * CFrame.new(0, gy(7.62), -1.14),
		Color3.fromRGB(214, 188, 112),
		Enum.Material.Metal
	)

	local shirt = makePart(
		model,
		"InnerShirt",
		Vector3.new(3.68, 4.35, 2.06),
		rootCF * CFrame.new(0, gy(9.88), 0),
		spec.shirt,
		Enum.Material.Fabric
	)
	tagPedestrian(shirt, humanId, district)

	-- Collar / Shirt Neckline
	makePart(
		model,
		"ShirtCollar",
		Vector3.new(1.68, 0.44, 1.56),
		rootCF * CFrame.new(0, gy(12.06), -0.14),
		spec.shirt,
		Enum.Material.Fabric
	)

	-- Layered Outerwear (Jacket / Hoodie / Windbreaker / Cardigan / Flannel / PufferVest)
	local backCoat = makePart(
		model,
		"OuterwearBack",
		Vector3.new(3.98, 4.55, 0.56),
		rootCF * CFrame.new(0, gy(9.90), 0.90),
		spec.outerwear,
		Enum.Material.Fabric
	)
	tagPedestrian(backCoat, humanId, district)

	for _, sx in { -1, 1 } do
		makePart(
			model,
			"OuterwearSide",
			Vector3.new(0.46, 4.52, 2.28),
			rootCF * CFrame.new(sx * 1.82, gy(9.90), 0),
			spec.outerwear,
			Enum.Material.Fabric
		)
	end

	if spec.outerStyle == "Hoodie" then
		local frontHoodie = makePart(
			model,
			"HoodieFront",
			Vector3.new(3.94, 4.48, 0.54),
			rootCF * CFrame.new(0, gy(9.86), -0.92),
			spec.outerwear,
			Enum.Material.Fabric
		)
		tagPedestrian(frontHoodie, humanId, district)
		-- Kangaroo pouch + drawstrings + bunched back hood
		makeWedge(
			model,
			"KangarooPocket",
			Vector3.new(2.55, 1.45, 0.36),
			rootCF * CFrame.new(0, gy(8.55), -1.26),
			spec.outerwearAccent,
			Enum.Material.Fabric
		)
		for _, sx in { -1, 1 } do
			makePart(
				model,
				"Drawstring",
				Vector3.new(0.12, 1.25, 0.12),
				rootCF * CFrame.new(sx * 0.42, gy(11.25), -1.22),
				Color3.fromRGB(238, 236, 230)
			)
		end
		makePart(
			model,
			"HoodRoll",
			Vector3.new(2.65, 1.15, 1.35),
			rootCF * CFrame.new(0, gy(12.22), 0.86) * CFrame.Angles(math.rad(-18), 0, 0),
			spec.outerwearAccent,
			Enum.Material.Fabric
		)
	else
		-- Open-front layered jacket/cardigan/vest panels + lapels + pockets
		for _, sx in { -1, 1 } do
			local panel = makePart(
				model,
				"OuterwearFrontPanel",
				Vector3.new(1.32, 4.55, 0.58),
				rootCF * CFrame.new(sx * 1.34, gy(9.90), -0.92),
				spec.outerwear,
				Enum.Material.Fabric
			)
			tagPedestrian(panel, humanId, district)

			makePart(
				model,
				"OuterwearLapel",
				Vector3.new(0.54, 2.15, 0.24),
				rootCF
					* CFrame.new(sx * 0.82, gy(10.95), -1.22)
					* CFrame.Angles(0, 0, math.rad(-sx * 14)),
				spec.outerwearAccent,
				Enum.Material.Fabric
			)
			makePart(
				model,
				"JacketPocket",
				Vector3.new(1.02, 1.05, 0.18),
				rootCF * CFrame.new(sx * 1.38, gy(8.55), -1.24),
				spec.outerwearAccent,
				Enum.Material.Fabric
			)
		end
		-- High jacket/vest collar around back & sides of neck
		makePart(
			model,
			"OuterwearCollar",
			Vector3.new(2.45, 0.72, 1.85),
			rootCF * CFrame.new(0, gy(12.22), 0.16),
			spec.outerwearAccent,
			Enum.Material.Fabric
		)
		if spec.outerStyle == "Windbreaker" then
			-- Retro color-block chest chevron band
			for _, sx in { -1, 1 } do
				makePart(
					model,
					"ColorBlockBand",
					Vector3.new(1.34, 0.92, 0.62),
					rootCF * CFrame.new(sx * 1.34, gy(10.85), -0.93),
					spec.outerwearAccent
				)
			end
		end
	end

	-- Backpack or Crossbody Shoulder Satchel
	if spec.hasBackpack then
		local pack = makePart(
			model,
			"BackpackBody",
			Vector3.new(2.85, 3.45, 1.32),
			rootCF * CFrame.new(0, gy(9.95), 1.78),
			spec.bagColor,
			Enum.Material.Fabric
		)
		tagPedestrian(pack, humanId, district)
		makePart(
			model,
			"BackpackTop",
			Vector3.new(2.84, 1.30, 1.30),
			rootCF * CFrame.new(0, gy(11.62), 1.78),
			spec.bagColor,
			Enum.Material.Fabric,
			Enum.PartType.Cylinder
		)
		makePart(
			model,
			"BackpackPouch",
			Vector3.new(2.35, 1.55, 0.56),
			rootCF * CFrame.new(0, gy(9.12), 2.58),
			spec.bagColor:Lerp(Color3.new(0, 0, 0), 0.16),
			Enum.Material.Fabric
		)
		for _, sx in { -1, 1 } do
			makePart(
				model,
				"BackpackStrapFront",
				Vector3.new(0.42, 3.65, 0.24),
				rootCF * CFrame.new(sx * 1.24, gy(10.25), -1.24),
				Color3.fromRGB(44, 40, 38)
			)
			makePart(
				model,
				"BackpackStrapTop",
				Vector3.new(0.44, 0.24, 2.55),
				rootCF * CFrame.new(sx * 1.24, gy(12.22), 0.05),
				Color3.fromRGB(44, 40, 38)
			)
		end
	else
		-- Crossbody messenger strap + hip satchel bag
		makePart(
			model,
			"SatchelStrapFront",
			Vector3.new(0.38, 4.95, 0.22),
			rootCF * CFrame.new(-0.15, gy(9.95), -1.25) * CFrame.Angles(0, 0, math.rad(32)),
			spec.bagColor:Lerp(Color3.new(0, 0, 0), 0.22)
		)
		makePart(
			model,
			"SatchelStrapBack",
			Vector3.new(0.38, 4.95, 0.22),
			rootCF * CFrame.new(-0.15, gy(9.95), 1.25) * CFrame.Angles(0, 0, math.rad(-32)),
			spec.bagColor:Lerp(Color3.new(0, 0, 0), 0.22)
		)
		makePart(
			model,
			"ShoulderBag",
			Vector3.new(0.96, 2.15, 2.35),
			rootCF * CFrame.new(-2.16, gy(7.45), 0.15),
			spec.bagColor,
			Enum.Material.Fabric
		)
		makePart(
			model,
			"ShoulderBagFlap",
			Vector3.new(1.04, 1.05, 2.38),
			rootCF * CFrame.new(-2.18, gy(8.02), 0.15),
			spec.bagColor:Lerp(Color3.new(1, 1, 1), 0.08),
			Enum.Material.Fabric
		)
	end

	-- Articulated Legs
	local leftLeg = createLimbPivot(model, "LeftLeg", rootCF, CFrame.new(-1.02, gy(6.90), 0))
	local rightLeg = createLimbPivot(model, "RightLeg", rootCF, CFrame.new(1.02, gy(6.90), 0))
	local trouserCuff = spec.trousers:Lerp(Color3.new(1, 1, 1), 0.14)
	local hasTrackStripe = spec.outerStyle == "Windbreaker"
	buildHumanLeg(leftLeg, spec.trousers, trouserCuff, spec.shoes, spec.shoeSole, hasTrackStripe)
	buildHumanLeg(rightLeg, spec.trousers, trouserCuff, spec.shoes, spec.shoeSole, hasTrackStripe)

	-- Articulated Arms + Props
	local isPufferVest = spec.outerStyle == "PufferVest"
	local armSleeveColor = if isPufferVest then spec.shirt else spec.outerwear
	local armCuffColor = if isPufferVest then spec.shirt else spec.outerwearAccent
	local cupSleeveColor = if humanId % 2 == 1
		then Color3.fromRGB(184, 138, 92)
		else Color3.fromRGB(48, 128, 86)

	local leftArm = createLimbPivot(model, "LeftArm", rootCF, CFrame.new(-2.36, gy(11.65), 0))
	local rightArm = createLimbPivot(model, "RightArm", rootCF, CFrame.new(2.36, gy(11.65), 0))
	buildHumanArm(
		leftArm,
		false,
		armSleeveColor,
		armCuffColor,
		spec.skin,
		isPufferVest,
		spec.leftProp,
		cupSleeveColor
	)
	buildHumanArm(
		rightArm,
		true,
		armSleeveColor,
		armCuffColor,
		spec.skin,
		isPufferVest,
		spec.rightProp,
		cupSleeveColor
	)

	-- Articulated Head, Expressive Face, Hair & Headwear
	local head = createLimbPivot(model, "Head", rootCF, CFrame.new(0, gy(12.25), 0))
	local hCF = head.pivot.CFrame
	local cylUp = CFrame.Angles(0, 0, math.rad(90))

	makePart(
		head.model,
		"Neck",
		Vector3.new(1.05, 1.38, 1.38),
		hCF * CFrame.new(0, 0.42, 0) * cylUp,
		spec.skin,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	local skull = makePart(
		head.model,
		"Skull",
		Vector3.new(2.64, 2.74, 2.64),
		hCF * CFrame.new(0, 1.92, 0),
		spec.skin
	)
	tagPedestrian(skull, humanId, district)

	-- Ears
	for _, sx in { -1, 1 } do
		makePart(
			head.model,
			"Ear",
			Vector3.new(0.36, 0.72, 0.52),
			hCF * CFrame.new(sx * 1.42, 1.88, 0.06),
			spec.skin
		)
	end

	-- Eyes, Pupils, Sparkles, Expressive Eyebrows, Nose, Mouth
	for _, sx in { -1, 1 } do
		makePart(
			head.model,
			"EyeSclera",
			Vector3.new(0.54, 0.48, 0.12),
			hCF * CFrame.new(sx * 0.58, 2.02, -1.30),
			Color3.fromRGB(250, 250, 252)
		)
		makePart(
			head.model,
			"EyePupil",
			Vector3.new(0.32, 0.36, 0.14),
			hCF * CFrame.new(sx * 0.56, 2.00, -1.33),
			Color3.fromRGB(34, 28, 26)
		)
		makePart(
			head.model,
			"EyeCatchlight",
			Vector3.new(0.12, 0.12, 0.16),
			hCF * CFrame.new(sx * 0.62, 2.08, -1.34),
			Color3.fromRGB(255, 255, 255)
		)
		makePart(
			head.model,
			"Eyebrow",
			Vector3.new(0.68, 0.17, 0.16),
			hCF * CFrame.new(sx * 0.58, 2.42, -1.32) * CFrame.Angles(0, 0, math.rad(sx * 5)),
			spec.hair
		)
	end
	makePart(
		head.model,
		"Nose",
		Vector3.new(0.36, 0.48, 0.34),
		hCF * CFrame.new(0, 1.74, -1.42),
		spec.skin:Lerp(Color3.fromRGB(185, 110, 95), 0.18)
	)
	makePart(
		head.model,
		"Mouth",
		Vector3.new(0.66, 0.15, 0.12),
		hCF * CFrame.new(0, 1.28, -1.31),
		Color3.fromRGB(148, 78, 72)
	)

	if spec.hasGlasses then
		local frameCol = Color3.fromRGB(34, 30, 32)
		for _, sx in { -1, 1 } do
			makePart(
				head.model,
				"GlassesRimTop",
				Vector3.new(0.76, 0.10, 0.14),
				hCF * CFrame.new(sx * 0.58, 2.28, -1.38),
				frameCol
			)
			makePart(
				head.model,
				"GlassesRimBot",
				Vector3.new(0.74, 0.08, 0.14),
				hCF * CFrame.new(sx * 0.58, 1.76, -1.38),
				frameCol
			)
			makePart(
				head.model,
				"GlassesTemple",
				Vector3.new(0.10, 0.10, 1.45),
				hCF * CFrame.new(sx * 1.32, 2.12, -0.66),
				frameCol
			)
		end
		makePart(
			head.model,
			"GlassesBridge",
			Vector3.new(0.38, 0.09, 0.14),
			hCF * CFrame.new(0, 2.16, -1.38),
			frameCol
		)
	end

	-- Hair & Hats (tagged Pedestrian so bird droppings on top of hats always score!)
	if spec.headStyle == "Quiff" or spec.headStyle == "SweptWave" then
		local crown = makePart(
			head.model,
			"HairCrown",
			Vector3.new(2.84, 0.78, 2.86),
			hCF * CFrame.new(0, 3.24, 0.06),
			spec.hair
		)
		tagPedestrian(crown, humanId, district)
		makePart(
			head.model,
			"HairBack",
			Vector3.new(2.76, 1.75, 0.54),
			hCF * CFrame.new(0, 2.38, 1.24),
			spec.hair
		)
		makePart(
			head.model,
			"HairQuiff",
			Vector3.new(2.42, 0.62, 1.12),
			hCF * CFrame.new(0.12, 3.48, -0.96) * CFrame.Angles(math.rad(-16), 0, math.rad(-5)),
			spec.hair
		)
		for _, sx in { -1, 1 } do
			makePart(
				head.model,
				"Sideburn",
				Vector3.new(0.28, 1.15, 1.25),
				hCF * CFrame.new(sx * 1.34, 2.48, 0.15),
				spec.hair
			)
		end
	elseif spec.headStyle == "Beanie" then
		local cuff = makePart(
			head.model,
			"BeanieCuff",
			Vector3.new(2.94, 0.72, 2.94),
			hCF * CFrame.new(0, 3.04, 0.06),
			spec.hatColor,
			Enum.Material.Fabric
		)
		local dome = makePart(
			head.model,
			"BeanieDome",
			Vector3.new(2.74, 2.74, 2.74),
			hCF * CFrame.new(0, 2.72, 0.10),
			spec.hatColor,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		local pom = makePart(
			head.model,
			"BeaniePom",
			Vector3.new(0.76, 0.76, 0.76),
			hCF * CFrame.new(0, 4.18, 0.22),
			spec.hatColor:Lerp(Color3.new(1, 1, 1), 0.25),
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		tagPedestrian(cuff, humanId, district)
		tagPedestrian(dome, humanId, district)
		tagPedestrian(pom, humanId, district)
		makePart(
			head.model,
			"HairFringe",
			Vector3.new(2.35, 0.34, 0.42),
			hCF * CFrame.new(0, 2.68, -1.22),
			spec.hair
		)
	elseif spec.headStyle == "CapPonytail" then
		local capCrown = makePart(
			head.model,
			"CapCrown",
			Vector3.new(2.84, 1.05, 2.86),
			hCF * CFrame.new(0, 3.12, 0.04),
			spec.hatColor,
			Enum.Material.Fabric
		)
		local visor = makePart(
			head.model,
			"CapVisor",
			Vector3.new(2.48, 0.18, 1.45),
			hCF * CFrame.new(0, 2.74, -1.78) * CFrame.Angles(math.rad(10), 0, 0),
			spec.hatColor,
			Enum.Material.Fabric
		)
		tagPedestrian(capCrown, humanId, district)
		tagPedestrian(visor, humanId, district)
		-- Bouncy ponytail out the back of the cap
		makePart(
			head.model,
			"PonytailTie",
			Vector3.new(0.58, 0.58, 0.48),
			hCF * CFrame.new(0, 2.65, 1.52),
			spec.outerwear
		)
		makePart(
			head.model,
			"Ponytail",
			Vector3.new(0.84, 1.75, 0.84),
			hCF * CFrame.new(0, 1.92, 2.02) * CFrame.Angles(math.rad(26), 0, 0),
			spec.hair
		)
	elseif spec.headStyle == "WavyBob" then
		local bobTop = makePart(
			head.model,
			"BobCrown",
			Vector3.new(2.92, 0.82, 2.94),
			hCF * CFrame.new(0, 3.24, 0.05),
			spec.hair
		)
		tagPedestrian(bobTop, humanId, district)
		makePart(
			head.model,
			"BobBack",
			Vector3.new(2.92, 2.45, 0.68),
			hCF * CFrame.new(0, 2.15, 1.24),
			spec.hair
		)
		for _, sx in { -1, 1 } do
			makePart(
				head.model,
				"BobSide",
				Vector3.new(0.46, 2.38, 2.35),
				hCF * CFrame.new(sx * 1.38, 2.12, -0.02),
				spec.hair
			)
		end
	elseif spec.headStyle == "FlatCap" then
		makePart(
			head.model,
			"HairSides",
			Vector3.new(2.76, 0.88, 2.76),
			hCF * CFrame.new(0, 2.72, 0.12),
			spec.hair
		)
		local beret = makePart(
			head.model,
			"FlatCapBody",
			Vector3.new(2.96, 0.78, 3.12),
			hCF * CFrame.new(0, 3.18, -0.14) * CFrame.Angles(math.rad(6), 0, 0),
			spec.hatColor,
			Enum.Material.Fabric
		)
		local brim = makePart(
			head.model,
			"FlatCapBrim",
			Vector3.new(2.42, 0.16, 0.92),
			hCF * CFrame.new(0, 2.86, -1.58) * CFrame.Angles(math.rad(12), 0, 0),
			spec.hatColor:Lerp(Color3.new(0, 0, 0), 0.2),
			Enum.Material.Fabric
		)
		tagPedestrian(beret, humanId, district)
		tagPedestrian(brim, humanId, district)
	end

	return {
		model = model,
		root = root,
		head = head,
		leftArm = leftArm,
		rightArm = rightArm,
		leftLeg = leftLeg,
		rightLeg = rightLeg,
		rootHalfHeight = rootHalfHeight,
		holdsRightProp = spec.rightProp ~= "None",
		holdsLeftProp = spec.leftProp ~= "None",
	}
end

function NPCModels.buildGlazier(
	side: "Left" | "Right",
	spawnFootPos: Vector3,
	parent: Instance
): GlazierRig
	local isRightWorker = side == "Right"
	local rootHalfHeight = 7.7
	local rootCF = CFrame.new(spawnFootPos + Vector3.new(0, rootHalfHeight, 0))

	local model = Instance.new("Model")
	model.Name = if isRightWorker then "GlazierA" else "GlazierB"
	model.Parent = parent

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(4.6, rootHalfHeight * 2, 3.4)
	root.CFrame = rootCF
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.CanQuery = true
	root.CastShadow = false
	root.CollisionGroup = "HumanNPC"
	root.Parent = model
	model.PrimaryPart = root

	local function gy(h: number): number
		return h - rootHalfHeight
	end

	local skin = if isRightWorker
		then Color3.fromRGB(224, 174, 140)
		else Color3.fromRGB(168, 120, 86)
	local vestColor = if isRightWorker
		then Color3.fromRGB(198, 242, 36) -- Hi-vis neon lime-yellow
		else Color3.fromRGB(252, 116, 24) -- Hi-vis safety blaze-orange
	local shirtColor = if isRightWorker
		then Color3.fromRGB(62, 74, 92)
		else Color3.fromRGB(78, 82, 88)
	local pantsColor = if isRightWorker
		then Color3.fromRGB(46, 68, 102) -- Rugged indigo denim
		else Color3.fromRGB(74, 78, 68) -- Heavy slate-olive cargo pants
	local hardhatColor = if isRightWorker
		then Color3.fromRGB(248, 194, 28)
		else Color3.fromRGB(244, 138, 26)
	local reflective = Color3.fromRGB(234, 240, 246)
	local bootLeather = Color3.fromRGB(148, 98, 52)
	local bootSole = Color3.fromRGB(32, 30, 30)
	local steelCap = Color3.fromRGB(172, 178, 186)

	-- Burly Pelvis & Heavy Leather Tool Belt
	makePart(
		model,
		"Pelvis",
		Vector3.new(4.02, 1.32, 2.34),
		rootCF * CFrame.new(0, gy(7.18), 0),
		pantsColor,
		Enum.Material.Fabric
	)
	makePart(
		model,
		"ToolBelt",
		Vector3.new(4.18, 0.56, 2.46),
		rootCF * CFrame.new(0, gy(7.68), 0),
		Color3.fromRGB(64, 42, 26)
	)
	makePart(
		model,
		"BeltBuckle",
		Vector3.new(0.84, 0.62, 0.20),
		rootCF * CFrame.new(0, gy(7.68), -1.26),
		Color3.fromRGB(218, 184, 88),
		Enum.Material.Metal
	)
	makePart(
		model,
		"ToolPouch",
		Vector3.new(0.72, 1.35, 1.25),
		rootCF * CFrame.new(if isRightWorker then 2.22 else -2.22, gy(7.25), 0.18),
		Color3.fromRGB(88, 58, 34)
	)

	-- Work Shirt & High-Visibility Safety Vest with Silver Reflective Stripes
	makePart(
		model,
		"WorkShirt",
		Vector3.new(4.14, 4.48, 2.28),
		rootCF * CFrame.new(0, gy(9.98), 0),
		shirtColor,
		Enum.Material.Fabric
	)
	makePart(
		model,
		"HiVisVest",
		Vector3.new(4.32, 4.32, 2.44),
		rootCF * CFrame.new(0, gy(9.96), 0),
		vestColor,
		Enum.Material.SmoothPlastic
	)
	-- Center vest zipper opening showing shirt underneath
	makePart(
		model,
		"VestZipperChannel",
		Vector3.new(0.56, 4.36, 0.12),
		rootCF * CFrame.new(0, gy(9.96), -1.20),
		shirtColor,
		Enum.Material.Fabric
	)

	-- Horizontal & vertical silver reflective stripes (front, back, and over shoulders)
	for _, hBand in { 8.65, 9.75 } do
		local stripe = makePart(
			model,
			"ReflectiveBand",
			Vector3.new(4.38, 0.38, 2.50),
			rootCF * CFrame.new(0, gy(hBand), 0),
			reflective,
			Enum.Material.Metal
		)
		stripe.Reflectance = 0.35
	end
	for _, sx in { -1, 1 } do
		for _, sz in { -1.22, 1.22 } do
			local vStripe = makePart(
				model,
				"ReflectiveSuspender",
				Vector3.new(0.46, 2.45, 0.12),
				rootCF * CFrame.new(sx * 1.28, gy(10.98), sz),
				reflective,
				Enum.Material.Metal
			)
			vStripe.Reflectance = 0.35
		end
		local topStripe = makePart(
			model,
			"ReflectiveShoulder",
			Vector3.new(0.46, 0.12, 2.48),
			rootCF * CFrame.new(sx * 1.28, gy(12.16), 0),
			reflective,
			Enum.Material.Metal
		)
		topStripe.Reflectance = 0.35
	end

	-- Articulated Legs with Knee Pads & Steel-Toe Work Boots
	local leftLeg = createLimbPivot(model, "LeftLeg", rootCF, CFrame.new(-1.14, gy(7.00), 0))
	local rightLeg = createLimbPivot(model, "RightLeg", rootCF, CFrame.new(1.14, gy(7.00), 0))
	for _, leg in { leftLeg, rightLeg } do
		local pCF = leg.pivot.CFrame
		makePart(
			leg.model,
			"WorkPantThigh",
			Vector3.new(1.74, 3.05, 1.82),
			pCF * CFrame.new(0, -1.48, 0),
			pantsColor,
			Enum.Material.Fabric
		)
		makePart(
			leg.model,
			"KneePad",
			Vector3.new(1.38, 1.05, 0.24),
			pCF * CFrame.new(0, -2.95, -0.88),
			Color3.fromRGB(42, 44, 48)
		)
		makePart(
			leg.model,
			"WorkPantShin",
			Vector3.new(1.64, 2.68, 1.72),
			pCF * CFrame.new(0, -4.25, 0),
			pantsColor,
			Enum.Material.Fabric
		)
		-- Steel-toe work boot (bottom at y = -7.00 = exact ground)
		makePart(
			leg.model,
			"BootAnkle",
			Vector3.new(1.68, 0.88, 1.84),
			pCF * CFrame.new(0, -5.82, -0.04),
			bootLeather
		)
		makePart(
			leg.model,
			"BootBody",
			Vector3.new(1.76, 0.78, 2.48),
			pCF * CFrame.new(0, -6.32, -0.34),
			bootLeather
		)
		local toe = makePart(
			leg.model,
			"SteelToeCap",
			Vector3.new(1.70, 0.68, 0.86),
			pCF * CFrame.new(0, -6.36, -1.48),
			steelCap,
			Enum.Material.Metal
		)
		toe.Reflectance = 0.28
		makePart(
			leg.model,
			"LuggedOutsole",
			Vector3.new(1.86, 0.42, 2.98),
			pCF * CFrame.new(0, -6.79, -0.44),
			bootSole
		)
	end

	-- Articulated Burly Arms with Heavy-Duty Work Gloves
	local leftArm = createLimbPivot(model, "LeftArm", rootCF, CFrame.new(-2.62, gy(11.78), 0))
	local rightArm = createLimbPivot(model, "RightArm", rootCF, CFrame.new(2.62, gy(11.78), 0))
	local glovePalm = Color3.fromRGB(204, 158, 92)
	local gloveCuff = Color3.fromRGB(68, 72, 78)

	for idx, arm in { leftArm, rightArm } do
		local pCF = arm.pivot.CFrame
		local sideSign = if idx == 2 then 1 else -1
		makePart(
			arm.model,
			"Shoulder",
			Vector3.new(1.52, 1.52, 1.52),
			pCF * CFrame.new(0, -0.10, 0),
			shirtColor,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		makePart(
			arm.model,
			"UpperSleeve",
			Vector3.new(1.42, 2.38, 1.46),
			pCF * CFrame.new(0, -1.28, 0),
			shirtColor,
			Enum.Material.Fabric
		)
		makePart(
			arm.model,
			"Forearm",
			Vector3.new(1.28, 2.05, 1.32),
			pCF * CFrame.new(0, -3.32, -0.14) * CFrame.Angles(math.rad(10), 0, 0),
			skin
		)
		makePart(
			arm.model,
			"GloveGauntlet",
			Vector3.new(1.42, 0.68, 1.46),
			pCF * CFrame.new(0, -4.34, -0.26) * CFrame.Angles(math.rad(10), 0, 0),
			gloveCuff,
			Enum.Material.Fabric
		)
		local handCF = pCF * CFrame.new(0, -4.98, -0.36) * CFrame.Angles(math.rad(12), 0, 0)
		makePart(
			arm.model,
			"WorkGlove",
			Vector3.new(1.16, 1.14, 1.18),
			handCF,
			glovePalm,
			Enum.Material.Fabric
		)
		makePart(
			arm.model,
			"GloveThumb",
			Vector3.new(0.42, 0.62, 0.44),
			handCF * CFrame.new(-sideSign * 0.56, 0.10, -0.34) * CFrame.Angles(math.rad(20), 0, 0),
			glovePalm,
			Enum.Material.Fabric
		)
	end

	-- Articulated Head, Mustache/Beard & ANSI Safety Hardhat
	local head = createLimbPivot(model, "Head", rootCF, CFrame.new(0, gy(12.38), 0))
	local hCF = head.pivot.CFrame
	local cylUp = CFrame.Angles(0, 0, math.rad(90))

	makePart(
		head.model,
		"Neck",
		Vector3.new(1.12, 1.54, 1.54),
		hCF * CFrame.new(0, 0.44, 0) * cylUp,
		skin,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	makePart(head.model, "Skull", Vector3.new(2.74, 2.78, 2.72), hCF * CFrame.new(0, 1.92, 0), skin)

	for _, sx in { -1, 1 } do
		makePart(
			head.model,
			"Ear",
			Vector3.new(0.38, 0.74, 0.54),
			hCF * CFrame.new(sx * 1.48, 1.88, 0.06),
			skin
		)
		makePart(
			head.model,
			"EyeSclera",
			Vector3.new(0.54, 0.46, 0.12),
			hCF * CFrame.new(sx * 0.60, 2.02, -1.34),
			Color3.fromRGB(250, 250, 252)
		)
		makePart(
			head.model,
			"EyePupil",
			Vector3.new(0.32, 0.34, 0.14),
			hCF * CFrame.new(sx * 0.58, 2.00, -1.37),
			Color3.fromRGB(32, 26, 24)
		)
		makePart(
			head.model,
			"Eyebrow",
			Vector3.new(0.74, 0.22, 0.18),
			hCF * CFrame.new(sx * 0.60, 2.40, -1.36),
			Color3.fromRGB(58, 42, 32)
		)
	end
	makePart(
		head.model,
		"Nose",
		Vector3.new(0.42, 0.52, 0.38),
		hCF * CFrame.new(0, 1.72, -1.46),
		skin:Lerp(Color3.fromRGB(182, 106, 90), 0.22)
	)
	if isRightWorker then
		-- Burly walrus mustache
		makePart(
			head.model,
			"Mustache",
			Vector3.new(1.36, 0.36, 0.28),
			hCF * CFrame.new(0, 1.34, -1.42),
			Color3.fromRGB(68, 48, 34)
		)
	else
		-- Short rugged work beard
		makePart(
			head.model,
			"WorkBeard",
			Vector3.new(2.78, 1.08, 1.75),
			hCF * CFrame.new(0, 1.06, -0.58),
			Color3.fromRGB(46, 36, 30)
		)
	end

	-- Domed Safety Hardhat with front visor brim, center rib & company badge
	makePart(
		head.model,
		"HardhatBrim",
		Vector3.new(0.22, 3.42, 3.42),
		hCF * CFrame.new(0, 2.86, -0.08) * cylUp,
		hardhatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	makePart(
		head.model,
		"HardhatVisor",
		Vector3.new(2.54, 0.18, 1.18),
		hCF * CFrame.new(0, 2.82, -1.56) * CFrame.Angles(math.rad(8), 0, 0),
		hardhatColor
	)
	makePart(
		head.model,
		"HardhatDome",
		Vector3.new(2.96, 2.96, 2.96),
		hCF * CFrame.new(0, 2.74, 0.02),
		hardhatColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	makePart(
		head.model,
		"HardhatRidge",
		Vector3.new(0.46, 0.36, 2.65),
		hCF * CFrame.new(0, 4.16, 0.02),
		hardhatColor
	)
	makePart(
		head.model,
		"HardhatBadge",
		Vector3.new(0.86, 0.52, 0.12),
		hCF * CFrame.new(0, 3.38, -1.52),
		Color3.fromRGB(242, 246, 250)
	)

	return {
		model = model,
		root = root,
		head = head,
		leftArm = leftArm,
		rightArm = rightArm,
		leftLeg = leftLeg,
		rightLeg = rightLeg,
		rootHalfHeight = rootHalfHeight,
		side = side,
	}
end

local function buildTripleSuctionLifter(parent: Instance, mountCF: CFrame)
	local cylZ = CFrame.Angles(0, math.rad(90), 0)
	local cylUp = CFrame.Angles(0, 0, math.rad(90))
	local padBlack = Color3.fromRGB(28, 30, 34)
	local cupOrange = Color3.fromRGB(246, 102, 22)
	local handleDark = Color3.fromRGB(44, 48, 54)
	local brass = Color3.fromRGB(224, 186, 74)

	local cupOffsets = {
		Vector3.new(0, 1.08, 0),
		Vector3.new(-0.92, -0.68, 0),
		Vector3.new(0.92, -0.68, 0),
	}

	for i, off in cupOffsets do
		-- Black rubber vacuum disc flush against glass
		makePart(
			parent,
			`SuctionPad_{i}`,
			Vector3.new(0.22, 1.38, 1.38),
			mountCF * CFrame.new(off.X, off.Y, 0.10) * cylZ,
			padBlack,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		-- Die-cast safety-orange vacuum cup housing
		makePart(
			parent,
			`VacuumCup_{i}`,
			Vector3.new(0.28, 1.14, 1.14),
			mountCF * CFrame.new(off.X, off.Y, 0.30) * cylZ,
			cupOrange,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		-- Brass vacuum release plunger tab
		makePart(
			parent,
			`PumpTab_{i}`,
			Vector3.new(0.24, 0.24, 0.28),
			mountCF * CFrame.new(off.X, off.Y + 0.52, 0.34),
			brass,
			Enum.Material.Metal
		)
	end

	-- 3-way cast-orange triangular Y-bridge frame
	makePart(
		parent,
		"LifterHub",
		Vector3.new(0.82, 0.82, 0.36),
		mountCF * CFrame.new(0, 0.04, 0.54),
		cupOrange,
		Enum.Material.Metal
	)
	makePart(
		parent,
		"LifterArmTop",
		Vector3.new(0.42, 1.18, 0.30),
		mountCF * CFrame.new(0, 0.58, 0.50),
		cupOrange,
		Enum.Material.Metal
	)
	for _, sx in { -1, 1 } do
		makePart(
			parent,
			"LifterArmLow",
			Vector3.new(0.40, 1.24, 0.30),
			mountCF * CFrame.new(sx * 0.48, -0.34, 0.50) * CFrame.Angles(0, 0, math.rad(sx * 52)),
			cupOrange,
			Enum.Material.Metal
		)
	end

	-- Heavy ergonomic vertical grip bar for the glazier's gloved hand
	makePart(
		parent,
		"LifterGripPostTop",
		Vector3.new(0.36, 0.36, 0.56),
		mountCF * CFrame.new(0, 0.72, 0.88),
		cupOrange,
		Enum.Material.Metal
	)
	makePart(
		parent,
		"LifterGripPostBot",
		Vector3.new(0.36, 0.36, 0.56),
		mountCF * CFrame.new(0, -0.64, 0.88),
		cupOrange,
		Enum.Material.Metal
	)
	makePart(
		parent,
		"LifterGripHandle",
		Vector3.new(1.68, 0.46, 0.46),
		mountCF * CFrame.new(0, 0.04, 1.14) * cylUp,
		handleDark,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
end

function NPCModels.buildCarriedGlass(
	teamIdx: number,
	groundPos: Vector3,
	district: string,
	parent: Instance
): CarriedGlassRig
	local centerHeight = 8.0
	local paneW = 18.0
	local paneH = 13.0
	local paneT = 0.8
	local paneCF = CFrame.new(groundPos + Vector3.new(0, centerHeight, 0))

	local model = Instance.new("Model")
	model.Name = "CarriedGlassAssembly"
	model.Parent = parent

	-- Main plate-glass sheet (preserves exact GlassPane bonk contract!)
	local pane = Instance.new("Part")
	pane.Name = "CarriedGlassPane"
	pane.Size = Vector3.new(paneW, paneH, paneT)
	pane.CFrame = paneCF
	pane.Color = Color3.fromRGB(184, 228, 248)
	pane.Material = Enum.Material.Glass
	pane.Transparency = 0.72
	pane.Reflectance = 0.42
	pane.Anchored = true
	pane.CanCollide = true
	pane.CanQuery = true
	pane.CollisionGroup = "GlassPane"
	pane:SetAttribute("IsGlass", true)
	pane:SetAttribute("GlassTeamIdx", teamIdx)
	pane:SetAttribute("District", district)
	pane.Parent = model
	model.PrimaryPart = pane

	-- Thin brushed-aluminum perimeter edge trim (subtle glint clue for observant flyers)
	local trimCol = Color3.fromRGB(198, 208, 218)
	for _, sy in { -1, 1 } do
		local hTrim = makePart(
			model,
			"EdgeTrimHoriz",
			Vector3.new(paneW - 3.2, 0.16, paneT + 0.08),
			paneCF * CFrame.new(0, sy * (paneH * 0.5 + 0.04), 0),
			trimCol,
			Enum.Material.Metal
		)
		hTrim.Transparency = 0.25
		hTrim.Reflectance = 0.35
	end
	for _, sx in { -1, 1 } do
		local vTrim = makePart(
			model,
			"EdgeTrimVert",
			Vector3.new(0.16, paneH - 3.2, paneT + 0.08),
			paneCF * CFrame.new(sx * (paneW * 0.5 + 0.04), 0, 0),
			trimCol,
			Enum.Material.Metal
		)
		vTrim.Transparency = 0.25
		vTrim.Reflectance = 0.35
	end

	-- 4 Blue Rubber Corner Protector Bumpers
	local bumperBlue = Color3.fromRGB(34, 108, 214)
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			makePart(
				model,
				"CornerBumperH",
				Vector3.new(1.95, 0.58, paneT + 0.30),
				paneCF * CFrame.new(sx * (paneW * 0.5 - 0.85), sy * (paneH * 0.5 - 0.16), 0),
				bumperBlue
			)
			makePart(
				model,
				"CornerBumperV",
				Vector3.new(0.58, 1.95, paneT + 0.30),
				paneCF * CFrame.new(sx * (paneW * 0.5 - 0.16), sy * (paneH * 0.5 - 0.85), 0),
				bumperBlue
			)
		end
	end

	-- Subtle Diagonal Frosted Shipping Label / Barcode Sticker in one upper corner
	local stickerCF = paneCF * CFrame.new(4.8, 3.4, 0) * CFrame.Angles(0, 0, math.rad(13))
	local sticker = makePart(
		model,
		"ShippingLabel",
		Vector3.new(2.65, 1.68, paneT + 0.06),
		stickerCF,
		Color3.fromRGB(242, 246, 250)
	)
	sticker.Transparency = 0.38

	local header = makePart(
		model,
		"LabelHeader",
		Vector3.new(2.45, 0.32, paneT + 0.08),
		stickerCF * CFrame.new(0, 0.54, 0),
		Color3.fromRGB(46, 118, 212)
	)
	header.Transparency = 0.25

	local barWidths = { 0.18, 0.10, 0.24, 0.12, 0.20, 0.10 }
	for idx, bw in barWidths do
		local bx = -0.92 + (idx - 1) * 0.36
		local bar = makePart(
			model,
			"BarcodeStripe",
			Vector3.new(bw, 0.76, paneT + 0.09),
			stickerCF * CFrame.new(bx, -0.22, 0),
			Color3.fromRGB(36, 40, 48)
		)
		bar.Transparency = 0.22
	end

	-- Two Heavy-Duty Triple-Cup Orange Vacuum Glass Lifters clamped on left & right sides
	buildTripleSuctionLifter(model, paneCF * CFrame.new(7.25, 0.15, paneT * 0.5))
	buildTripleSuctionLifter(model, paneCF * CFrame.new(-7.25, 0.15, paneT * 0.5))

	return {
		model = model,
		pane = pane,
		centerHeight = centerHeight,
	}
end

function NPCModels.buildAlleyCat(spawnFootPos: Vector3, parent: Instance): QuadrupedRig
	local rootHalfHeight = 1.15
	local rootCF = CFrame.new(spawnFootPos + Vector3.new(0, rootHalfHeight, 0))

	local model = Instance.new("Model")
	model.Name = "AlleyCat"
	model.Parent = parent

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2.2, rootHalfHeight * 2, 4.8)
	root.CFrame = rootCF
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.CanQuery = true
	root.CastShadow = false
	root.CollisionGroup = "HumanNPC"
	root.Parent = model
	model.PrimaryPart = root

	local coat = Color3.fromRGB(38, 36, 42)
	local stripeDark = Color3.fromRGB(20, 18, 24)
	local tuxWhite = Color3.fromRGB(242, 242, 246)
	local earPink = Color3.fromRGB(234, 150, 164)
	local eyeEmerald = Color3.fromRGB(62, 242, 108)

	-- Sculpted Chest, Tuxedo White Bib, Arched Tabby Spine & Muscular Haunches
	makePart(
		model,
		"Chest",
		Vector3.new(1.52, 1.30, 1.78),
		rootCF * CFrame.new(0, 0.08, -1.06),
		coat
	)
	makePart(
		model,
		"TuxedoBib",
		Vector3.new(0.98, 1.02, 0.48),
		rootCF * CFrame.new(0, -0.06, -1.76) * CFrame.Angles(math.rad(-14), 0, 0),
		tuxWhite
	)
	makePart(
		model,
		"ArchedSpine",
		Vector3.new(1.38, 1.28, 1.72),
		rootCF * CFrame.new(0, 0.22, 0.24) * CFrame.Angles(math.rad(5), 0, 0),
		coat
	)
	for i = 1, 3 do
		makePart(
			model,
			"TabbyStripe",
			Vector3.new(1.42, 0.86, 0.22),
			rootCF * CFrame.new(0, 0.36, -0.35 + (i - 1) * 0.56),
			stripeDark
		)
	end
	makePart(
		model,
		"Haunches",
		Vector3.new(1.56, 1.56, 1.56),
		rootCF * CFrame.new(0, 0.14, 1.32),
		coat,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)

	-- 4 Articulated Legs with Snow-White Tuxedo Paws (ground is at y = -1.15)
	local fl = createLimbPivot(model, "FrontLeftLeg", rootCF, CFrame.new(-0.58, -0.05, -1.28))
	local fr = createLimbPivot(model, "FrontRightLeg", rootCF, CFrame.new(0.58, -0.05, -1.28))
	local bl = createLimbPivot(model, "BackLeftLeg", rootCF, CFrame.new(-0.62, 0.02, 1.26))
	local br = createLimbPivot(model, "BackRightLeg", rootCF, CFrame.new(0.62, 0.02, 1.26))

	for idx, leg in { fl, fr, bl, br } do
		local isBack = idx >= 3
		local drop = if isBack then 1.17 else 1.10
		local pCF = leg.pivot.CFrame
		makePart(
			leg.model,
			"UpperLeg",
			Vector3.new(0.48, drop * 0.56, 0.54),
			pCF * CFrame.new(0, -drop * 0.28, if isBack then 0.06 else -0.02),
			coat
		)
		makePart(
			leg.model,
			"LowerLeg",
			Vector3.new(0.38, drop * 0.46, 0.42),
			pCF * CFrame.new(0, -drop * 0.68, -0.04),
			coat
		)
		makePart(
			leg.model,
			"WhitePaw",
			Vector3.new(0.46, 0.26, 0.58),
			pCF * CFrame.new(0, -drop + 0.13, -0.10),
			tuxWhite
		)
	end

	-- Feline Head with Triangular Pink-Lined Ears, Glowing Emerald Slit Eyes, Pink Nose & Whiskers
	local head = createLimbPivot(model, "Head", rootCF, CFrame.new(0, 0.56, -1.78))
	local hCF = head.pivot.CFrame

	makePart(
		head.model,
		"Neck",
		Vector3.new(0.92, 0.88, 0.86),
		hCF * CFrame.new(0, 0.14, -0.16) * CFrame.Angles(math.rad(-22), 0, 0),
		coat
	)
	makePart(
		head.model,
		"Skull",
		Vector3.new(1.50, 1.50, 1.50),
		hCF * CFrame.new(0, 0.44, -0.56),
		coat,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
	makePart(
		head.model,
		"Muzzle",
		Vector3.new(0.92, 0.56, 0.66),
		hCF * CFrame.new(0, 0.20, -1.16),
		tuxWhite
	)

	-- Pointed Triangular Ears with Pink Interiors
	for _, sx in { -1, 1 } do
		local earCF = hCF
			* CFrame.new(sx * 0.50, 1.16, -0.44)
			* CFrame.Angles(math.rad(-6), 0, math.rad(-sx * 14))
		makeWedge(
			head.model,
			"EarOuterL",
			Vector3.new(0.32, 0.62, 0.26),
			earCF * CFrame.new(-0.13, 0, 0) * CFrame.Angles(0, math.rad(90), 0),
			coat
		)
		makeWedge(
			head.model,
			"EarOuterR",
			Vector3.new(0.32, 0.62, 0.26),
			earCF * CFrame.new(0.13, 0, 0) * CFrame.Angles(0, math.rad(-90), 0),
			coat
		)
		makePart(
			head.model,
			"EarPinkInner",
			Vector3.new(0.24, 0.38, 0.08),
			earCF * CFrame.new(0, -0.06, -0.14),
			earPink
		)

		-- Glowing Emerald-Green Eyes + Vertical Slit Pupils
		local eyeCF = hCF
			* CFrame.new(sx * 0.38, 0.50, -1.20)
			* CFrame.Angles(0, math.rad(-sx * 14), math.rad(-sx * 8))
		makePart(
			head.model,
			"EmeraldEye",
			Vector3.new(0.34, 0.28, 0.14),
			eyeCF,
			eyeEmerald,
			Enum.Material.Neon
		)
		makePart(
			head.model,
			"SlitPupil",
			Vector3.new(0.09, 0.27, 0.16),
			eyeCF * CFrame.new(0, 0, -0.02),
			Color3.fromRGB(10, 10, 12)
		)

		-- 3 Crisp White Whiskers per cheek
		for w = -1, 1 do
			makePart(
				head.model,
				"Whisker",
				Vector3.new(0.84, 0.05, 0.05),
				hCF
					* CFrame.new(sx * 0.72, 0.22 + w * 0.08, -1.16)
					* CFrame.Angles(0, math.rad(-sx * 16), math.rad(sx * w * 11)),
				tuxWhite
			)
		end
	end

	makePart(
		head.model,
		"PinkNose",
		Vector3.new(0.24, 0.18, 0.20),
		hCF * CFrame.new(0, 0.32, -1.44),
		earPink
	)

	-- Two-Stage Articulated S-Curved Tail with White Dipped Tip
	local tailBaseOffset = CFrame.new(0, 0.46, 2.02)
	local tailBase = createLimbPivot(model, "TailBase", rootCF, tailBaseOffset)
	local tbCF = tailBase.pivot.CFrame

	makePart(
		tailBase.model,
		"TailSeg1",
		Vector3.new(0.32, 0.32, 0.92),
		tbCF * CFrame.new(0, 0.22, 0.38) * CFrame.Angles(math.rad(28), 0, 0),
		coat
	)
	makePart(
		tailBase.model,
		"TailSeg2",
		Vector3.new(0.28, 0.28, 0.88),
		tbCF * CFrame.new(0, 0.68, 0.96) * CFrame.Angles(math.rad(46), 0, 0),
		coat
	)

	-- Secondary tail tip pivot (restOffset is relative to tailBase!)
	local tailTipRel = CFrame.new(0, 0.96, 1.24)
	local tailTip = createLimbPivot(model, "TailTip", tbCF, tailTipRel)
	local ttCF = tailTip.pivot.CFrame

	makePart(
		tailTip.model,
		"TailSeg3",
		Vector3.new(0.25, 0.25, 0.82),
		ttCF * CFrame.new(0, 0.28, 0.30) * CFrame.Angles(math.rad(36), 0, 0),
		coat
	)
	makePart(
		tailTip.model,
		"TailWhiteTip",
		Vector3.new(0.23, 0.23, 0.56),
		ttCF * CFrame.new(0, 0.56, 0.78) * CFrame.Angles(math.rad(12), 0, 0),
		tuxWhite
	)

	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc:SetAttribute("PredatorKind", "Cat")
		end
	end

	return {
		model = model,
		root = root,
		head = head,
		frontLeftLeg = fl,
		frontRightLeg = fr,
		backLeftLeg = bl,
		backRightLeg = br,
		tailBase = tailBase,
		tailTip = tailTip,
		rootHalfHeight = rootHalfHeight,
	}
end

function NPCModels.buildParkDog(spawnFootPos: Vector3, parent: Instance): QuadrupedRig
	local rootHalfHeight = 1.65
	local rootCF = CFrame.new(spawnFootPos + Vector3.new(0, rootHalfHeight, 0))

	local model = Instance.new("Model")
	model.Name = "ParkDog"
	model.Parent = parent

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(3.0, rootHalfHeight * 2, 6.0)
	root.CFrame = rootCF
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = true
	root.CanQuery = true
	root.CastShadow = false
	root.CollisionGroup = "HumanNPC"
	root.Parent = model
	model.PrimaryPart = root

	local goldCoat = Color3.fromRGB(210, 154, 74)
	local amberSaddle = Color3.fromRGB(182, 122, 50)
	local creamFluff = Color3.fromRGB(246, 228, 188)
	local collarRed = Color3.fromRGB(206, 38, 36)
	local brassBell = Color3.fromRGB(246, 202, 62)
	local noseBlack = Color3.fromRGB(24, 22, 26)
	local tonguePink = Color3.fromRGB(242, 118, 138)

	-- Golden Barrel Chest, Fluffy Cream Chest Tuft, Ribcage & Hindquarters
	makePart(
		model,
		"Chest",
		Vector3.new(2.26, 1.88, 2.38),
		rootCF * CFrame.new(0, 0.18, -1.24),
		goldCoat
	)
	makePart(
		model,
		"CreamChestTuftTop",
		Vector3.new(1.74, 1.24, 0.88),
		rootCF * CFrame.new(0, 0.12, -2.26) * CFrame.Angles(math.rad(-18), 0, 0),
		creamFluff
	)
	makePart(
		model,
		"CreamChestTuftLow",
		Vector3.new(1.52, 0.86, 1.45),
		rootCF * CFrame.new(0, -0.56, -1.72),
		creamFluff
	)
	makePart(
		model,
		"MidTorso",
		Vector3.new(2.06, 1.72, 2.48),
		rootCF * CFrame.new(0, 0.22, 0.56),
		goldCoat
	)
	makePart(
		model,
		"BackSaddle",
		Vector3.new(1.88, 0.36, 3.15),
		rootCF * CFrame.new(0, 1.02, 0.08),
		amberSaddle
	)
	makePart(
		model,
		"CreamBelly",
		Vector3.new(1.66, 0.38, 2.55),
		rootCF * CFrame.new(0, -0.58, 0.32),
		creamFluff
	)
	makePart(
		model,
		"Hindquarters",
		Vector3.new(1.92, 1.92, 1.92),
		rootCF * CFrame.new(0, 0.18, 1.76),
		goldCoat,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)

	-- Red Leather Collar + Silver Loop + Gleaming Brass Bell/Tag
	local collarCF = rootCF
		* CFrame.new(0, 0.68, -2.12)
		* CFrame.Angles(math.rad(34), 0, 0)
		* CFrame.Angles(0, 0, math.rad(90))
	makePart(
		model,
		"RedCollar",
		Vector3.new(0.44, 1.98, 1.98),
		collarCF,
		collarRed,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Cylinder
	)
	makePart(
		model,
		"CollarRing",
		Vector3.new(0.28, 0.24, 0.22),
		rootCF * CFrame.new(0, 0.16, -2.76),
		Color3.fromRGB(212, 218, 224),
		Enum.Material.Metal
	)
	local bell = makePart(
		model,
		"BrassBell",
		Vector3.new(0.54, 0.54, 0.54),
		rootCF * CFrame.new(0, -0.14, -2.82),
		brassBell,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	bell.Reflectance = 0.38

	-- 4 Articulated Running Legs (ground is at y = -1.65)
	local fl = createLimbPivot(model, "FrontLeftLeg", rootCF, CFrame.new(-0.84, 0.04, -1.56))
	local fr = createLimbPivot(model, "FrontRightLeg", rootCF, CFrame.new(0.84, 0.04, -1.56))
	local bl = createLimbPivot(model, "BackLeftLeg", rootCF, CFrame.new(-0.86, 0.08, 1.62))
	local br = createLimbPivot(model, "BackRightLeg", rootCF, CFrame.new(0.86, 0.08, 1.62))

	for idx, leg in { fl, fr, bl, br } do
		local isBack = idx >= 3
		local drop = if isBack then 1.73 else 1.69
		local pCF = leg.pivot.CFrame
		makePart(
			leg.model,
			"UpperLeg",
			Vector3.new(0.68, drop * 0.56, 0.78),
			pCF * CFrame.new(0, -drop * 0.28, if isBack then 0.06 else -0.02),
			goldCoat
		)
		makePart(
			leg.model,
			"LegFeathering",
			Vector3.new(0.42, drop * 0.44, 0.28),
			pCF * CFrame.new(0, -drop * 0.36, 0.42),
			creamFluff
		)
		makePart(
			leg.model,
			"LowerLeg",
			Vector3.new(0.56, drop * 0.46, 0.62),
			pCF * CFrame.new(0, -drop * 0.68, -0.04),
			goldCoat
		)
		makePart(
			leg.model,
			"DogPaw",
			Vector3.new(0.66, 0.36, 0.84),
			pCF * CFrame.new(0, -drop + 0.18, -0.14),
			creamFluff
		)
	end

	-- Expressive Golden Retriever Head, Snout, Happy Panting Pink Tongue & Floppy Ears
	local head = createLimbPivot(model, "Head", rootCF, CFrame.new(0, 0.88, -2.18))
	local hCF = head.pivot.CFrame

	makePart(
		head.model,
		"Neck",
		Vector3.new(1.48, 1.38, 1.32),
		hCF * CFrame.new(0, 0.28, -0.22) * CFrame.Angles(math.rad(-24), 0, 0),
		goldCoat
	)
	makePart(
		head.model,
		"Skull",
		Vector3.new(1.94, 1.72, 1.84),
		hCF * CFrame.new(0, 0.82, -0.68),
		goldCoat
	)
	makePart(
		head.model,
		"SnoutUpper",
		Vector3.new(1.18, 0.78, 1.38),
		hCF * CFrame.new(0, 0.56, -1.78),
		goldCoat
	)
	makePart(
		head.model,
		"MuzzleCream",
		Vector3.new(1.24, 0.44, 1.16),
		hCF * CFrame.new(0, 0.36, -1.72),
		creamFluff
	)
	makePart(
		head.model,
		"BlackNose",
		Vector3.new(0.52, 0.40, 0.42),
		hCF * CFrame.new(0, 0.74, -2.42),
		noseBlack
	)

	-- Happy open lower jaw & panting pink tongue!
	local jawCF = hCF * CFrame.new(0, 0.12, -1.56) * CFrame.Angles(math.rad(16), 0, 0)
	makePart(head.model, "LowerJaw", Vector3.new(0.96, 0.30, 1.08), jawCF, goldCoat)
	makePart(
		head.model,
		"PantingTongue",
		Vector3.new(0.58, 0.16, 0.96),
		jawCF * CFrame.new(0.08, 0.14, -0.24) * CFrame.Angles(math.rad(10), 0, math.rad(-8)),
		tonguePink
	)
	makePart(
		head.model,
		"TongueTip",
		Vector3.new(0.54, 0.16, 0.48),
		jawCF * CFrame.new(0.14, 0.06, -0.72) * CFrame.Angles(math.rad(28), 0, math.rad(-10)),
		tonguePink
	)

	-- Bright Dark-Amber Eyes, Catchlights & Floppy Ears
	for _, sx in { -1, 1 } do
		makePart(
			head.model,
			"DogEye",
			Vector3.new(0.34, 0.36, 0.18),
			hCF * CFrame.new(sx * 0.56, 1.02, -1.54),
			Color3.fromRGB(36, 24, 18)
		)
		makePart(
			head.model,
			"EyeSparkle",
			Vector3.new(0.12, 0.12, 0.20),
			hCF * CFrame.new(sx * 0.60, 1.08, -1.56),
			Color3.fromRGB(255, 255, 255)
		)
		makePart(
			head.model,
			"DogBrow",
			Vector3.new(0.46, 0.18, 0.22),
			hCF * CFrame.new(sx * 0.56, 1.32, -1.52) * CFrame.Angles(0, 0, math.rad(-sx * 8)),
			amberSaddle
		)
		makePart(
			head.model,
			"FloppyEar",
			Vector3.new(0.42, 1.42, 0.94),
			hCF
				* CFrame.new(sx * 1.08, 0.62, -0.58)
				* CFrame.Angles(math.rad(8), 0, math.rad(-sx * 18)),
			amberSaddle
		)
	end

	-- Rapidly Wagging Feathered Golden Tail
	local tailBase = createLimbPivot(model, "TailBase", rootCF, CFrame.new(0, 0.72, 2.48))
	local tbCF = tailBase.pivot.CFrame

	makePart(
		tailBase.model,
		"TailBaseSeg",
		Vector3.new(0.46, 0.46, 1.28),
		tbCF * CFrame.new(0, 0.34, 0.52) * CFrame.Angles(math.rad(30), 0, 0),
		goldCoat
	)
	makePart(
		tailBase.model,
		"TailTipSeg",
		Vector3.new(0.38, 0.40, 1.22),
		tbCF * CFrame.new(0, 0.94, 1.34) * CFrame.Angles(math.rad(44), 0, 0),
		goldCoat
	)
	makePart(
		tailBase.model,
		"TailCreamPlume",
		Vector3.new(0.30, 0.48, 1.48),
		tbCF * CFrame.new(0, 0.48, 1.08) * CFrame.Angles(math.rad(36), 0, 0),
		creamFluff
	)

	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc:SetAttribute("PredatorKind", "Dog")
		end
	end

	return {
		model = model,
		root = root,
		head = head,
		frontLeftLeg = fl,
		frontRightLeg = fr,
		backLeftLeg = bl,
		backRightLeg = br,
		tailBase = tailBase,
		tailTip = nil,
		rootHalfHeight = rootHalfHeight,
	}
end

return NPCModels
