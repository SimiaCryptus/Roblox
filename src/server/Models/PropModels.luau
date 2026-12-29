--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)
local TheftLogic = require(ReplicatedStorage.Shared.Simulation.TheftLogic)

export type FoodId = FoodConfig.FoodId
export type SpeciesId = SpeciesConfig.SpeciesId

local PropModels = {}

type FoodPartSpec = {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	reflectance: number?,
	transparency: number?,
	shape: Enum.PartType?,
	meshType: Enum.MeshType?,
	meshScale: Vector3?,
	portionIndex: number?,
}

type StaticPartSpec = {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	reflectance: number?,
	transparency: number?,
	canCollide: boolean?,
	shape: Enum.PartType?,
	meshType: Enum.MeshType?,
	meshScale: Vector3?,
	parent: Instance,
	attributes: { [string]: any }?,
}

local function applySmoothSurfaces(part: BasePart)
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
end

local function attachFoodWeld(rootPart: Part, subPart: BasePart, relativeCF: CFrame)
	subPart.Anchored = false
	subPart.CanCollide = false
	subPart.CanTouch = false
	subPart.Massless = true
	subPart.CollisionGroup = "FoodProp"
	subPart.CFrame = rootPart.CFrame * relativeCF

	local weld = Instance.new("Weld")
	weld.Name = "PropWeld"
	weld.Part0 = rootPart
	weld.Part1 = subPart
	weld.C0 = relativeCF
	weld.Parent = subPart

	subPart.Parent = rootPart
end

local function addFoodPart(rootPart: Part, spec: FoodPartSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.name
	part.Size = spec.size
	part.Color = spec.color
	part.Material = spec.material or Enum.Material.SmoothPlastic
	part.Reflectance = spec.reflectance or 0
	part.Transparency = spec.transparency or 0
	applySmoothSurfaces(part)

	if spec.shape then
		part.Shape = spec.shape
	end
	if spec.meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = spec.meshType
		if spec.meshScale then
			mesh.Scale = spec.meshScale
		end
		mesh.Parent = part
	end
	if spec.portionIndex ~= nil then
		part:SetAttribute("PortionIndex", spec.portionIndex)
	end

	attachFoodWeld(rootPart, part, spec.cframe)
	return part
end

local function addFoodWedge(
	rootPart: Part,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	portionIndex: number?
): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Size = size
	wedge.Color = color
	wedge.Material = material or Enum.Material.SmoothPlastic
	applySmoothSurfaces(wedge)

	if portionIndex ~= nil then
		wedge:SetAttribute("PortionIndex", portionIndex)
	end

	attachFoodWeld(rootPart, wedge, cframe)
	return wedge
end

-- Builds a horizontal isosceles triangle slab (apex at sectorCF origin, base at +Z = radialLen)
local function addFoodSectorSlab(
	rootPart: Part,
	name: string,
	sectorCF: CFrame,
	radialLen: number,
	halfBaseWidth: number,
	thickness: number,
	color: Color3,
	material: Enum.Material?,
	portionIndex: number?
)
	local wedgeSize = Vector3.new(thickness, halfBaseWidth, radialLen)
	local leftCF = sectorCF
		* CFrame.new(-halfBaseWidth * 0.5, 0, radialLen * 0.5)
		* CFrame.Angles(0, 0, math.rad(90))
	local rightCF = sectorCF
		* CFrame.new(halfBaseWidth * 0.5, 0, radialLen * 0.5)
		* CFrame.Angles(0, 0, math.rad(-90))

	addFoodWedge(rootPart, `{name}_L`, wedgeSize, leftCF, color, material, portionIndex)
	addFoodWedge(rootPart, `{name}_R`, wedgeSize, rightCF, color, material, portionIndex)
end

local function addStaticPart(spec: StaticPartSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.name
	part.Size = spec.size
	part.CFrame = spec.cframe
	part.Color = spec.color
	part.Material = spec.material or Enum.Material.SmoothPlastic
	part.Reflectance = spec.reflectance or 0
	part.Transparency = spec.transparency or 0
	part.Anchored = true
	part.CanCollide = if spec.canCollide ~= nil then spec.canCollide else false
	applySmoothSurfaces(part)

	if spec.shape then
		part.Shape = spec.shape
	end
	if spec.meshType then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = spec.meshType
		if spec.meshScale then
			mesh.Scale = spec.meshScale
		end
		mesh.Parent = part
	end
	if spec.attributes then
		for key, val in spec.attributes do
			part:SetAttribute(key, val)
		end
	end

	part.Parent = spec.parent
	return part
end

local function addSurfaceLabel(
	hostPart: BasePart,
	face: Enum.NormalId,
	text: string,
	textColor: Color3,
	rotationDeg: number?
)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PropLabel"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 110
	gui.LightInfluence = 0.25
	gui.Parent = hostPart

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.9, 0.84)
	label.Position = UDim2.fromScale(0.05, 0.08)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = text
	label.TextColor3 = textColor
	label.TextScaled = true
	label.Rotation = rotationDeg or 0
	label.Parent = gui
end

local function buildWholePizza(rootPart: Part)
	local doughColor = Color3.fromRGB(218, 160, 82)
	local crustColor = Color3.fromRGB(204, 132, 52)
	local charColor = Color3.fromRGB(108, 58, 28)
	local sauceColor = Color3.fromRGB(186, 36, 24)
	local cheeseColor = Color3.fromRGB(248, 222, 148)
	local toastedCheese = Color3.fromRGB(232, 170, 68)
	local pepperoniColor = Color3.fromRGB(168, 30, 24)
	local pepperoniCrisp = Color3.fromRGB(142, 24, 20)
	local basilColor = Color3.fromRGB(54, 142, 48)

	local sliceCount = 8
	local stepAngle = (math.pi * 2) / sliceCount

	for i = 1, sliceCount do
		local yaw = (i - 1) * stepAngle
		local sliceYawCF = CFrame.Angles(0, yaw, 0)

		-- Baked golden dough base wedge
		local doughRad = 1.78
		local doughHalfW = doughRad * math.tan(math.rad(22.3))
		addFoodSectorSlab(
			rootPart,
			`SliceDough_{i}`,
			sliceYawCF * CFrame.new(0, -0.17, 0.02),
			doughRad,
			doughHalfW,
			0.11,
			doughColor,
			Enum.Material.SmoothPlastic,
			i
		)

		-- Rich marinara sauce layer (peeked through cut grooves & near crust rim)
		local sauceRad = 1.66
		local sauceHalfW = sauceRad * math.tan(math.rad(22.0))
		addFoodSectorSlab(
			rootPart,
			`SliceSauce_{i}`,
			sliceYawCF * CFrame.new(0, -0.105, 0.03),
			sauceRad,
			sauceHalfW,
			0.045,
			sauceColor,
			Enum.Material.SmoothPlastic,
			i
		)

		-- Melted mozzarella layer (narrower angle creates distinct slice cut grooves!)
		local cheeseRad = 1.58
		local cheeseHalfW = cheeseRad * math.tan(math.rad(20.6))
		addFoodSectorSlab(
			rootPart,
			`SliceCheese_{i}`,
			sliceYawCF * CFrame.new(0, -0.065, 0.05),
			cheeseRad,
			cheeseHalfW,
			0.055,
			cheeseColor,
			Enum.Material.SmoothPlastic,
			i
		)

		-- Puffy golden-brown cornicione outer crust ring (2 overlapping curved pillows per slice)
		for _, subSign in { -1, 1 } do
			local subYaw = yaw + subSign * (stepAngle * 0.24)
			local rimCF = CFrame.Angles(0, subYaw, 0) * CFrame.new(0, -0.08, 1.88)
			addFoodPart(rootPart, {
				name = `Cornicione_{i}_{if subSign < 0 then "A" else "B"}`,
				size = Vector3.new(0.92, 0.28, 0.44),
				cframe = rimCF,
				color = crustColor,
				meshType = Enum.MeshType.Sphere,
				portionIndex = i,
			})
		end

		-- Wood-fired blistered char spot on outer crust
		local charYaw = yaw + (if i % 2 == 0 then 0.14 else -0.12)
		addFoodPart(rootPart, {
			name = `CrustBlister_{i}`,
			size = Vector3.new(0.28, 0.12, 0.22),
			cframe = CFrame.Angles(0, charYaw, 0) * CFrame.new(0, 0.02, 1.92),
			color = charColor,
			meshType = Enum.MeshType.Sphere,
			portionIndex = i,
		})

		-- Savory pepperoni slice #1 (inner ring) + #2 (outer staggered ring) -> 16 total!
		local innerSide = if i % 2 == 0 then 0.09 else -0.08
		addFoodPart(rootPart, {
			name = `PepperoniInner_{i}`,
			size = Vector3.new(0.045, 0.38, 0.38),
			cframe = sliceYawCF
				* CFrame.new(innerSide, -0.02, 0.80)
				* CFrame.Angles(0, 0, math.rad(90)),
			color = pepperoniColor,
			reflectance = 0.08,
			shape = Enum.PartType.Cylinder,
			portionIndex = i,
		})

		local outerOffset = if i % 2 == 0 then -0.24 else 0.24
		addFoodPart(rootPart, {
			name = `PepperoniOuter_{i}`,
			size = Vector3.new(0.048, 0.42, 0.42),
			cframe = sliceYawCF
				* CFrame.new(outerOffset, -0.018, 1.32)
				* CFrame.Angles(0, 0, math.rad(90)),
			color = if i % 3 == 0 then pepperoniCrisp else pepperoniColor,
			reflectance = 0.08,
			shape = Enum.PartType.Cylinder,
			portionIndex = i,
		})

		-- Extra outer pepperoni on alternating slices for generous 20-pepperoni coverage
		if i % 2 == 1 then
			addFoodPart(rootPart, {
				name = `PepperoniBonus_{i}`,
				size = Vector3.new(0.045, 0.34, 0.34),
				cframe = sliceYawCF
					* CFrame.new(-outerOffset * 0.95, -0.02, 1.36)
					* CFrame.Angles(0, 0, math.rad(90)),
				color = pepperoniColor,
				reflectance = 0.08,
				shape = Enum.PartType.Cylinder,
				portionIndex = i,
			})
		else
			-- Golden-brown bubbly toasted mozzarella spot
			addFoodPart(rootPart, {
				name = `CheeseBubble_{i}`,
				size = Vector3.new(0.24, 0.06, 0.20),
				cframe = sliceYawCF * CFrame.new(-outerOffset * 0.8, -0.025, 1.24),
				color = toastedCheese,
				meshType = Enum.MeshType.Sphere,
				portionIndex = i,
			})
		end

		-- Fresh green basil leaf accents across the pizza
		if i % 2 == 0 or i == 1 then
			addFoodPart(rootPart, {
				name = `BasilLeaf_{i}`,
				size = Vector3.new(0.16, 0.045, 0.34),
				cframe = sliceYawCF
					* CFrame.new(if i % 2 == 0 then 0.16 else -0.14, -0.005, 1.04)
					* CFrame.Angles(math.rad(5), math.rad(28 * i), math.rad(-6)),
				color = basilColor,
				meshType = Enum.MeshType.Sphere,
				portionIndex = i,
			})
		end
	end
end

local function buildSandwich(rootPart: Part)
	local crustGold = Color3.fromRGB(188, 122, 54)
	local breadCrumb = Color3.fromRGB(244, 226, 184)
	local smokedHam = Color3.fromRGB(228, 126, 130)
	local roastTurkey = Color3.fromRGB(236, 206, 172)
	local sharpCheddar = Color3.fromRGB(248, 168, 34)
	local swissCheese = Color3.fromRGB(248, 236, 176)
	local tomatoRed = Color3.fromRGB(214, 40, 32)
	local tomatoCenter = Color3.fromRGB(238, 82, 54)
	local lettuceBright = Color3.fromRGB(92, 188, 54)
	local lettuceCrisp = Color3.fromRGB(122, 208, 68)
	local oliveGreen = Color3.fromRGB(118, 158, 48)
	local pimentoRed = Color3.fromRGB(218, 42, 32)
	local pickWood = Color3.fromRGB(226, 196, 142)

	-- 4 X-cut artisan deli club quarters (each quarter = 1 portion!)
	for q = 1, 4 do
		local yaw = (q - 1) * (math.pi * 0.5)
		local qCF = CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, 0.03)
		local topTilt = CFrame.Angles(math.rad(2.2), 0, math.rad(if q % 2 == 0 then 1.8 else -1.8))

		-- Bottom artisan bread slice + golden crust rim
		addFoodSectorSlab(
			rootPart,
			`BottomBread_{q}`,
			qCF * CFrame.new(0, -0.43, 0),
			0.72,
			0.71,
			0.18,
			breadCrumb,
			Enum.Material.SmoothPlastic,
			q
		)
		addFoodPart(rootPart, {
			name = `BottomCrust_{q}`,
			size = Vector3.new(1.46, 0.21, 0.14),
			cframe = qCF * CFrame.new(0, -0.43, 0.72),
			color = crustGold,
			meshType = Enum.MeshType.Sphere,
			portionIndex = q,
		})

		-- Folded deli ham & roasted turkey ribbons peeking out
		addFoodSectorSlab(
			rootPart,
			`HamLayer_{q}`,
			qCF * CFrame.new(0, -0.30, 0.02),
			0.72,
			0.70,
			0.08,
			smokedHam,
			Enum.Material.SmoothPlastic,
			q
		)
		for _, foldX in { -0.30, 0.26 } do
			addFoodPart(rootPart, {
				name = `HamFold_{q}_{if foldX < 0 then "L" else "R"}`,
				size = Vector3.new(0.46, 0.09, 0.24),
				cframe = qCF
					* CFrame.new(foldX, -0.28, 0.68)
					* CFrame.Angles(math.rad(6), math.rad(foldX * 30), math.rad(foldX * 18)),
				color = smokedHam,
				meshType = Enum.MeshType.Sphere,
				portionIndex = q,
			})
		end

		addFoodSectorSlab(
			rootPart,
			`TurkeyLayer_{q}`,
			qCF * CFrame.new(0, -0.21, 0.01),
			0.70,
			0.68,
			0.075,
			roastTurkey,
			Enum.Material.SmoothPlastic,
			q
		)
		addFoodPart(rootPart, {
			name = `TurkeyFold_{q}`,
			size = Vector3.new(0.54, 0.08, 0.22),
			cframe = qCF * CFrame.new(0.02, -0.20, 0.69) * CFrame.Angles(0, math.rad(8), 0),
			color = roastTurkey,
			meshType = Enum.MeshType.Sphere,
			portionIndex = q,
		})

		-- Sharp cheddar & Swiss cheese slice corners draping past the bread edge
		addFoodPart(rootPart, {
			name = `CheddarCorner_{q}`,
			size = Vector3.new(0.68, 0.045, 0.68),
			cframe = qCF
				* CFrame.new(-0.14, -0.13, 0.44)
				* CFrame.Angles(math.rad(4), math.rad(34), math.rad(-3)),
			color = sharpCheddar,
			portionIndex = q,
		})
		addFoodPart(rootPart, {
			name = `SwissCorner_{q}`,
			size = Vector3.new(0.64, 0.042, 0.64),
			cframe = qCF
				* CFrame.new(0.16, -0.085, 0.43)
				* CFrame.Angles(math.rad(3), math.rad(-28), math.rad(3)),
			color = swissCheese,
			portionIndex = q,
		})

		-- Ripe red tomato round peeking past the outer edge
		addFoodPart(rootPart, {
			name = `TomatoRound_{q}`,
			size = Vector3.new(0.085, 0.62, 0.62),
			cframe = qCF * CFrame.new(0.04, -0.01, 0.47) * CFrame.Angles(0, 0, math.rad(90)),
			color = tomatoRed,
			reflectance = 0.1,
			shape = Enum.PartType.Cylinder,
			portionIndex = q,
		})
		addFoodPart(rootPart, {
			name = `TomatoSeedGel_{q}`,
			size = Vector3.new(0.09, 0.44, 0.44),
			cframe = qCF * CFrame.new(0.04, -0.01, 0.47) * CFrame.Angles(0, 0, math.rad(90)),
			color = tomatoCenter,
			shape = Enum.PartType.Cylinder,
			portionIndex = q,
		})

		-- Ruffled bright-green lettuce leaves frilling out around the perimeter
		for idx, lx in { -0.44, -0.04, 0.40 } do
			addFoodPart(rootPart, {
				name = `LettuceRuffle_{q}_{idx}`,
				size = Vector3.new(0.52, 0.09, 0.36),
				cframe = qCF * CFrame.new(lx, 0.085, 0.64) * CFrame.Angles(
					math.rad(idx * 5 - 8),
					math.rad(lx * 36),
					math.rad((idx - 2) * 9)
				),
				color = if idx % 2 == 1 then lettuceBright else lettuceCrisp,
				meshType = Enum.MeshType.Sphere,
				portionIndex = q,
			})
		end

		-- Top artisan golden-crust bread slice (angled slightly for handcrafted stack look)
		local topCF = qCF * CFrame.new(0, 0.23, 0) * topTilt
		addFoodSectorSlab(
			rootPart,
			`TopBread_{q}`,
			topCF,
			0.73,
			0.71,
			0.20,
			breadCrumb,
			Enum.Material.SmoothPlastic,
			q
		)
		addFoodPart(rootPart, {
			name = `TopBreadCrown_{q}`,
			size = Vector3.new(1.16, 0.08, 0.48),
			cframe = topCF * CFrame.new(0, 0.09, 0.44),
			color = crustGold,
			meshType = Enum.MeshType.Sphere,
			portionIndex = q,
		})
		addFoodPart(rootPart, {
			name = `TopCrustRim_{q}`,
			size = Vector3.new(1.48, 0.23, 0.16),
			cframe = topCF * CFrame.new(0, 0.01, 0.72),
			color = crustGold,
			meshType = Enum.MeshType.Sphere,
			portionIndex = q,
		})

		-- Cocktail toothpick + pimento-stuffed green deli olive on diagonal club quarters
		if q == 1 or q == 3 then
			addFoodPart(rootPart, {
				name = `DeliPick_{q}`,
				size = Vector3.new(0.04, 0.34, 0.04),
				cframe = topCF * CFrame.new(0, 0.22, 0.38),
				color = pickWood,
				material = Enum.Material.Wood,
				portionIndex = q,
			})
			addFoodPart(rootPart, {
				name = `DeliOlive_{q}`,
				size = Vector3.new(0.17, 0.22, 0.17),
				cframe = topCF * CFrame.new(0, 0.25, 0.38) * CFrame.Angles(math.rad(10), 0, 0),
				color = oliveGreen,
				meshType = Enum.MeshType.Sphere,
				portionIndex = q,
			})
			addFoodPart(rootPart, {
				name = `OlivePimento_{q}`,
				size = Vector3.new(0.075, 0.08, 0.075),
				cframe = topCF * CFrame.new(0, 0.34, 0.40),
				color = pimentoRed,
				meshType = Enum.MeshType.Sphere,
				portionIndex = q,
			})
		end
	end
end

local function buildHotDog(rootPart: Part)
	local bunGolden = Color3.fromRGB(224, 160, 78)
	local bunBottom = Color3.fromRGB(204, 138, 62)
	local bunInner = Color3.fromRGB(248, 232, 196)
	local frankRed = Color3.fromRGB(186, 62, 42)
	local grillChar = Color3.fromRGB(78, 28, 18)
	local mustardYellow = Color3.fromRGB(250, 206, 24)
	local ketchupRed = Color3.fromRGB(210, 26, 22)

	-- Golden baked bun cradle bottom
	addFoodPart(rootPart, {
		name = "BunBaseFlat",
		size = Vector3.new(0.68, 0.24, 1.68),
		cframe = CFrame.new(0, -0.26, 0),
		color = bunBottom,
	})
	addFoodPart(rootPart, {
		name = "BunBasePillow",
		size = Vector3.new(0.74, 0.26, 2.02),
		cframe = CFrame.new(0, -0.23, 0),
		color = bunBottom,
		meshType = Enum.MeshType.Sphere,
	})

	-- Soft split-top pillow bun halves (left & right cylinders + rounded end pillows)
	for _, side in { -1, 1 } do
		local sideTag = if side < 0 then "L" else "R"
		addFoodPart(rootPart, {
			name = `BunPillow_{sideTag}`,
			size = Vector3.new(1.68, 0.43, 0.43),
			cframe = CFrame.new(side * 0.22, -0.04, 0) * CFrame.Angles(0, math.rad(90), 0),
			color = bunGolden,
			shape = Enum.PartType.Cylinder,
		})
		addFoodPart(rootPart, {
			name = `BunInnerCrease_{sideTag}`,
			size = Vector3.new(0.16, 0.24, 1.72),
			cframe = CFrame.new(side * 0.12, -0.06, 0),
			color = bunInner,
			meshType = Enum.MeshType.Sphere,
		})
		for _, zEnd in { -0.84, 0.84 } do
			addFoodPart(rootPart, {
				name = `BunEndCap_{sideTag}_{if zEnd < 0 then "F" else "B"}`,
				size = Vector3.new(0.43, 0.43, 0.43),
				cframe = CFrame.new(side * 0.22, -0.04, zEnd),
				color = bunGolden,
				shape = Enum.PartType.Ball,
			})
		end
	end

	-- Glossy grilled frankfurter extending past both ends of the bun
	addFoodPart(rootPart, {
		name = "FrankfurterBody",
		size = Vector3.new(1.98, 0.38, 0.38),
		cframe = CFrame.new(0, 0.08, 0) * CFrame.Angles(0, math.rad(90), 0),
		color = frankRed,
		reflectance = 0.12,
		shape = Enum.PartType.Cylinder,
	})
	for _, zTip in { -0.99, 0.99 } do
		addFoodPart(rootPart, {
			name = `FrankfurterTip_{if zTip < 0 then "F" else "B"}`,
			size = Vector3.new(0.38, 0.38, 0.38),
			cframe = CFrame.new(0, 0.08, zTip),
			color = frankRed,
			reflectance = 0.12,
			shape = Enum.PartType.Ball,
		})
	end

	-- Diagonal dark char-grill sear marks across the frankfurter
	for g = 1, 5 do
		local gz = -0.72 + (g - 1) * 0.36
		addFoodPart(rootPart, {
			name = `GrillMark_{g}`,
			size = Vector3.new(0.26, 0.04, 0.055),
			cframe = CFrame.new(0, 0.255, gz) * CFrame.Angles(0, math.rad(28), 0),
			color = grillChar,
			meshType = Enum.MeshType.Sphere,
		})
	end

	-- Bright yellow mustard + glossy red ketchup zigzag squiggles along the top
	local zigPoints = 9
	for k = 1, zigPoints do
		local zA = -0.88 + (k - 1) * 0.195
		local zB = zA + 0.195
		local xA = (if k % 2 == 1 then -1 else 1) * 0.115
		local xB = -xA
		local mid = Vector3.new((xA + xB) * 0.5, 0.285, (zA + zB) * 0.5)
		local segVec = Vector3.new(xB - xA, 0, zB - zA)

		addFoodPart(rootPart, {
			name = `MustardZig_{k}`,
			size = Vector3.new(0.065, 0.055, segVec.Magnitude + 0.04),
			cframe = CFrame.lookAt(mid, mid + segVec),
			color = mustardYellow,
			reflectance = 0.08,
			meshType = Enum.MeshType.Sphere,
		})

		-- Counter-phase ketchup squiggle
		if k <= zigPoints - 1 then
			local kxA = -xA * 0.85
			local kxB = -xB * 0.85
			local kzA = zA + 0.08
			local kzB = zB + 0.08
			local kMid = Vector3.new((kxA + kxB) * 0.5, 0.278, (kzA + kzB) * 0.5)
			local kVec = Vector3.new(kxB - kxA, 0, kzB - kzA)
			addFoodPart(rootPart, {
				name = `KetchupZig_{k}`,
				size = Vector3.new(0.058, 0.05, kVec.Magnitude + 0.03),
				cframe = CFrame.lookAt(kMid, kMid + kVec),
				color = ketchupRed,
				reflectance = 0.16,
				meshType = Enum.MeshType.Sphere,
			})
		end
	end
end

local function buildBagOfChips(rootPart: Part)
	local pouchCrimson = Color3.fromRGB(214, 34, 36)
	local bannerDarkRed = Color3.fromRGB(164, 18, 24)
	local silverSeal = Color3.fromRGB(218, 224, 232)
	local silverRidge = Color3.fromRGB(184, 192, 202)
	local sunGold = Color3.fromRGB(250, 196, 36)
	local chipGold = Color3.fromRGB(244, 206, 86)
	local chipToast = Color3.fromRGB(228, 174, 52)
	local labelWhite = Color3.fromRGB(248, 248, 245)
	local printInk = Color3.fromRGB(42, 44, 48)

	-- Sculpted inflated crimson snack pouch (pillow belly + wide heat-seal shoulders)
	addFoodPart(rootPart, {
		name = "PouchBelly",
		size = Vector3.new(1.24, 1.38, 0.62),
		cframe = CFrame.new(0, 0, 0),
		color = pouchCrimson,
		reflectance = 0.24,
		meshType = Enum.MeshType.Sphere,
	})
	for _, yShoulder in { -0.52, 0.52 } do
		local tag = if yShoulder < 0 then "Lower" else "Upper"
		addFoodPart(rootPart, {
			name = `PouchShoulder_{tag}`,
			size = Vector3.new(1.28, 0.50, 0.42),
			cframe = CFrame.new(0, yShoulder, 0),
			color = pouchCrimson,
			reflectance = 0.24,
			meshType = Enum.MeshType.Sphere,
		})
		addFoodPart(rootPart, {
			name = `PouchNeck_{tag}`,
			size = Vector3.new(1.30, 0.22, 0.22),
			cframe = CFrame.new(0, yShoulder * 1.35, 0),
			color = pouchCrimson,
			reflectance = 0.24,
			meshType = Enum.MeshType.Sphere,
		})
	end

	-- Metallic silver crimped top & bottom heat-seal ridges
	for _, ySeal in { -0.80, 0.80 } do
		local tag = if ySeal < 0 then "Bot" else "Top"
		local sign = if ySeal < 0 then -1 else 1
		addFoodPart(rootPart, {
			name = `SilverHeatSeal_{tag}`,
			size = Vector3.new(1.32, 0.13, 0.065),
			cframe = CFrame.new(0, ySeal, 0),
			color = silverSeal,
			material = Enum.Material.Metal,
			reflectance = 0.62,
		})
		addFoodPart(rootPart, {
			name = `CrimsonSealLip_{tag}`,
			size = Vector3.new(1.32, 0.035, 0.055),
			cframe = CFrame.new(0, ySeal + sign * 0.075, 0),
			color = pouchCrimson,
			reflectance = 0.22,
		})
		for r = 1, 9 do
			local rx = -0.56 + (r - 1) * 0.14
			addFoodPart(rootPart, {
				name = `CrimpRidge_{tag}_{r}`,
				size = Vector3.new(0.04, 0.135, 0.082),
				cframe = CFrame.new(rx, ySeal, 0),
				color = silverRidge,
				material = Enum.Material.Metal,
				reflectance = 0.55,
			})
		end
	end

	-- Golden Sun / Chip Logo Medallion on front (-Z face)
	addFoodPart(rootPart, {
		name = "LogoHaloRing",
		size = Vector3.new(0.05, 0.72, 0.72),
		cframe = CFrame.new(0, 0.10, -0.285) * CFrame.Angles(0, math.rad(90), 0),
		color = labelWhite,
		shape = Enum.PartType.Cylinder,
	})
	addFoodPart(rootPart, {
		name = "LogoGoldenSun",
		size = Vector3.new(0.06, 0.62, 0.62),
		cframe = CFrame.new(0, 0.10, -0.292) * CFrame.Angles(0, math.rad(90), 0),
		color = sunGold,
		reflectance = 0.26,
		shape = Enum.PartType.Cylinder,
	})
	for ray = 1, 8 do
		local ang = (ray - 1) * (math.pi * 0.25)
		addFoodPart(rootPart, {
			name = `SunRay_{ray}`,
			size = Vector3.new(0.09, 0.84, 0.04),
			cframe = CFrame.new(0, 0.10, -0.28) * CFrame.Angles(0, 0, ang),
			color = sunGold,
			reflectance = 0.22,
		})
	end

	local banner = addFoodPart(rootPart, {
		name = "LogoBrandBanner",
		size = Vector3.new(0.84, 0.22, 0.05),
		cframe = CFrame.new(0, 0.10, -0.31),
		color = bannerDarkRed,
	})
	addSurfaceLabel(banner, Enum.NormalId.Front, "SUN CHIPS", labelWhite, 0)

	-- Sculpted 3D crispy potato chip illustrations on front lower pouch
	addFoodPart(rootPart, {
		name = "FrontChipLeft",
		size = Vector3.new(0.32, 0.24, 0.05),
		cframe = CFrame.new(-0.14, -0.34, -0.27) * CFrame.Angles(0, math.rad(10), math.rad(18)),
		color = chipGold,
		meshType = Enum.MeshType.Sphere,
	})
	addFoodPart(rootPart, {
		name = "FrontChipRight",
		size = Vector3.new(0.30, 0.22, 0.05),
		cframe = CFrame.new(0.14, -0.38, -0.275) * CFrame.Angles(0, math.rad(-12), math.rad(-20)),
		color = chipToast,
		meshType = Enum.MeshType.Sphere,
	})

	-- Back vertical foil seam + crisp white Nutrition Facts label patch (+Z face)
	addFoodPart(rootPart, {
		name = "BackFinSeam",
		size = Vector3.new(0.07, 1.48, 0.05),
		cframe = CFrame.new(-0.04, 0, 0.27),
		color = pouchCrimson,
		reflectance = 0.24,
	})
	addFoodPart(rootPart, {
		name = "NutritionLabelPatch",
		size = Vector3.new(0.50, 0.74, 0.045),
		cframe = CFrame.new(0.26, -0.04, 0.255) * CFrame.Angles(0, math.rad(-8), 0),
		color = labelWhite,
	})
	addFoodPart(rootPart, {
		name = "NutritionHeaderRule",
		size = Vector3.new(0.42, 0.08, 0.05),
		cframe = CFrame.new(0.26, 0.25, 0.26) * CFrame.Angles(0, math.rad(-8), 0),
		color = printInk,
	})
	for line = 1, 5 do
		local ly = 0.12 - (line - 1) * 0.085
		addFoodPart(rootPart, {
			name = `NutritionLine_{line}`,
			size = Vector3.new(0.40, 0.025, 0.05),
			cframe = CFrame.new(0.26, ly, 0.26) * CFrame.Angles(0, math.rad(-8), 0),
			color = printInk,
		})
	end
end

local function buildAcorn(rootPart: Part)
	local nutChestnut = Color3.fromRGB(160, 96, 44)
	local nutSheen = Color3.fromRGB(186, 120, 58)
	local nutTip = Color3.fromRGB(108, 62, 26)
	local capWood = Color3.fromRGB(86, 52, 26)
	local capScaleA = Color3.fromRGB(102, 64, 34)
	local capScaleB = Color3.fromRGB(74, 44, 22)
	local stemWood = Color3.fromRGB(68, 42, 20)

	-- Smooth warm-chestnut ovoid nut + glossy highlight + tiny pointed bottom tip
	addFoodPart(rootPart, {
		name = "NutBody",
		size = Vector3.new(0.54, 0.58, 0.54),
		cframe = CFrame.new(0, -0.10, 0),
		color = nutChestnut,
		reflectance = 0.14,
		meshType = Enum.MeshType.Sphere,
	})
	addFoodPart(rootPart, {
		name = "NutHighlight",
		size = Vector3.new(0.48, 0.24, 0.48),
		cframe = CFrame.new(0, -0.02, 0),
		color = nutSheen,
		reflectance = 0.12,
		meshType = Enum.MeshType.Sphere,
	})
	addFoodPart(rootPart, {
		name = "NutPointedTip",
		size = Vector3.new(0.16, 0.16, 0.16),
		cframe = CFrame.new(0, -0.38, 0),
		color = nutTip,
		meshType = Enum.MeshType.Sphere,
	})

	-- Detailed dark-wood dome cap (cupule) + textured scale rim
	addFoodPart(rootPart, {
		name = "CupuleDome",
		size = Vector3.new(0.64, 0.32, 0.64),
		cframe = CFrame.new(0, 0.15, 0),
		color = capWood,
		material = Enum.Material.Wood,
		meshType = Enum.MeshType.Sphere,
	})
	addFoodPart(rootPart, {
		name = "CupuleCrown",
		size = Vector3.new(0.48, 0.20, 0.48),
		cframe = CFrame.new(0, 0.24, 0),
		color = capScaleB,
		material = Enum.Material.Wood,
		meshType = Enum.MeshType.Sphere,
	})

	local scaleCount = 10
	for s = 1, scaleCount do
		local ang = (s - 1) * ((math.pi * 2) / scaleCount)
		addFoodPart(rootPart, {
			name = `CupuleScale_{s}`,
			size = Vector3.new(0.19, 0.13, 0.11),
			cframe = CFrame.Angles(0, ang, 0)
				* CFrame.new(0, 0.095, 0.28)
				* CFrame.Angles(math.rad(-18), math.rad(25), math.rad(14)),
			color = if s % 2 == 0 then capScaleA else capScaleB,
			material = Enum.Material.Wood,
		})
	end

	-- Short curved twig stem
	addFoodPart(rootPart, {
		name = "TwigStemBase",
		size = Vector3.new(0.09, 0.15, 0.09),
		cframe = CFrame.new(0.01, 0.34, 0) * CFrame.Angles(0, 0, math.rad(-14)),
		color = stemWood,
		material = Enum.Material.Wood,
	})
	addFoodPart(rootPart, {
		name = "TwigStemCurve",
		size = Vector3.new(0.08, 0.13, 0.08),
		cframe = CFrame.new(0.06, 0.41, 0.01) * CFrame.Angles(math.rad(8), 0, math.rad(-38)),
		color = capScaleA,
		material = Enum.Material.Wood,
	})
end

local function buildFrenchFry(rootPart: Part)
	local cartonRed = Color3.fromRGB(208, 32, 32)
	local linerWhite = Color3.fromRGB(248, 246, 240)
	local stripeGold = Color3.fromRGB(250, 202, 36)
	local fryGoldA = Color3.fromRGB(248, 204, 62)
	local fryGoldB = Color3.fromRGB(238, 184, 46)
	local fryCrisp = Color3.fromRGB(218, 154, 34)

	-- Red-and-white fast-food fry sleeve resting flat (opening facing -Z)
	addFoodPart(rootPart, {
		name = "SleeveBottom",
		size = Vector3.new(0.56, 0.05, 0.78),
		cframe = CFrame.new(0, -0.145, 0.38),
		color = cartonRed,
	})
	addFoodPart(rootPart, {
		name = "SleeveTopArch",
		size = Vector3.new(0.58, 0.07, 0.68),
		cframe = CFrame.new(0, 0.125, 0.43) * CFrame.Angles(math.rad(-3), 0, 0),
		color = cartonRed,
		meshType = Enum.MeshType.Sphere,
	})
	addFoodPart(rootPart, {
		name = "SleeveBackBase",
		size = Vector3.new(0.52, 0.27, 0.06),
		cframe = CFrame.new(0, -0.02, 0.76),
		color = cartonRed,
	})
	for _, side in { -1, 1 } do
		local sideTag = if side < 0 then "L" else "R"
		addFoodPart(rootPart, {
			name = `SleeveSide_{sideTag}`,
			size = Vector3.new(0.055, 0.28, 0.76),
			cframe = CFrame.new(side * 0.265, -0.02, 0.39)
				* CFrame.Angles(0, math.rad(-side * 4), math.rad(-side * 6)),
			color = cartonRed,
		})
	end

	-- White greaseproof paper collar + golden/white fast-food trim stripe across top
	addFoodPart(rootPart, {
		name = "SleeveWhiteCollar",
		size = Vector3.new(0.54, 0.23, 0.10),
		cframe = CFrame.new(0, -0.02, 0.03),
		color = linerWhite,
	})
	addFoodPart(rootPart, {
		name = "SleeveGoldBand",
		size = Vector3.new(0.50, 0.075, 0.14),
		cframe = CFrame.new(0, 0.125, 0.24),
		color = stripeGold,
	})
	addFoodPart(rootPart, {
		name = "SleeveWhitePinstripe",
		size = Vector3.new(0.54, 0.072, 0.05),
		cframe = CFrame.new(0, 0.126, 0.15),
		color = linerWhite,
	})

	-- 7 crispy golden-yellow fry batons splaying out at jaunty angles
	local frySpecs: { { x: number, y: number, z: number, len: number, yaw: number, pitch: number, col: Color3 } } =
		{
			{ x = -0.18, y = -0.06, z = -0.26, len = 0.96, yaw = 14, pitch = -3, col = fryGoldA },
			{ x = -0.08, y = 0.04, z = -0.34, len = 1.06, yaw = 6, pitch = 4, col = fryGoldB },
			{ x = 0.02, y = -0.05, z = -0.38, len = 1.08, yaw = -2, pitch = -2, col = fryGoldA },
			{ x = 0.12, y = 0.05, z = -0.30, len = 1.00, yaw = -8, pitch = 5, col = fryCrisp },
			{ x = 0.20, y = -0.04, z = -0.22, len = 0.92, yaw = -16, pitch = -3, col = fryGoldA },
			{ x = -0.13, y = -0.01, z = -0.18, len = 0.88, yaw = 9, pitch = 2, col = fryCrisp },
			{ x = 0.07, y = 0.01, z = -0.24, len = 0.94, yaw = -5, pitch = 1, col = fryGoldB },
		}
	for idx, f in frySpecs do
		local fryCF = CFrame.new(f.x, f.y, f.z)
			* CFrame.Angles(math.rad(f.pitch), math.rad(f.yaw), math.rad(idx * 11))
		addFoodPart(rootPart, {
			name = `FryBaton_{idx}`,
			size = Vector3.new(0.095, 0.095, f.len),
			cframe = fryCF,
			color = f.col,
		})
		addFoodPart(rootPart, {
			name = `FryCrispTip_{idx}`,
			size = Vector3.new(0.092, 0.092, 0.12),
			cframe = fryCF * CFrame.new(0, 0, -f.len * 0.5 + 0.05),
			color = fryCrisp,
		})
	end
end

local function buildCrumb(rootPart: Part)
	local crustAmber = Color3.fromRGB(196, 128, 54)
	local crustToasted = Color3.fromRGB(172, 106, 42)
	local crumbCream = Color3.fromRGB(246, 234, 198)
	local crumbWarm = Color3.fromRGB(238, 220, 174)

	-- 5 irregular torn baguette chunks (golden crust shells + airy soft-white torn centers)
	local chunks: { { pos: Vector3, size: Vector3, rot: Vector3, crust: Color3, crumb: Color3 } } =
		{
			{
				pos = Vector3.new(-0.10, -0.07, -0.06),
				size = Vector3.new(0.28, 0.22, 0.24),
				rot = Vector3.new(12, 26, -8),
				crust = crustAmber,
				crumb = crumbCream,
			},
			{
				pos = Vector3.new(0.16, -0.09, 0.08),
				size = Vector3.new(0.22, 0.18, 0.20),
				rot = Vector3.new(-10, -38, 14),
				crust = crustToasted,
				crumb = crumbWarm,
			},
			{
				pos = Vector3.new(0.06, -0.11, -0.18),
				size = Vector3.new(0.18, 0.15, 0.17),
				rot = Vector3.new(8, 54, -12),
				crust = crustAmber,
				crumb = crumbCream,
			},
			{
				pos = Vector3.new(-0.16, -0.12, 0.16),
				size = Vector3.new(0.17, 0.14, 0.16),
				rot = Vector3.new(-14, 18, 10),
				crust = crustToasted,
				crumb = crumbCream,
			},
			{
				pos = Vector3.new(0.02, -0.13, 0.20),
				size = Vector3.new(0.13, 0.11, 0.14),
				rot = Vector3.new(6, -15, -6),
				crust = crustAmber,
				crumb = crumbWarm,
			},
		}

	for idx, c in chunks do
		local baseCF = CFrame.new(c.pos)
			* CFrame.Angles(math.rad(c.rot.X), math.rad(c.rot.Y), math.rad(c.rot.Z))
		addFoodPart(rootPart, {
			name = `BaguetteCrust_{idx}`,
			size = c.size,
			cframe = baseCF,
			color = c.crust,
			meshType = Enum.MeshType.Sphere,
		})
		addFoodPart(rootPart, {
			name = `BaguetteCrumb_{idx}`,
			size = c.size * Vector3.new(0.82, 0.85, 0.78),
			cframe = baseCF * CFrame.new(c.size.X * 0.16, c.size.Y * 0.14, -c.size.Z * 0.12),
			color = c.crumb,
		})
	end
end

local function buildShinyKey(rootPart: Part)
	local chromeSilver = Color3.fromRGB(232, 238, 246)
	local brassGold = Color3.fromRGB(244, 202, 68)
	local bronzeWarm = Color3.fromRGB(214, 154, 56)
	local tagBlue = Color3.fromRGB(28, 112, 224)
	local tagYellow = Color3.fromRGB(252, 218, 44)
	local tagNavy = Color3.fromRGB(16, 32, 68)

	-- Polished chrome 10-segment split keyring centered at z = -0.34
	local ringCenter = Vector3.new(0, -0.01, -0.34)
	local ringSegs = 10
	local ringRadius = 0.145
	for s = 1, ringSegs do
		local ang = (s - 1) * ((math.pi * 2) / ringSegs)
		local segCF = CFrame.new(ringCenter)
			* CFrame.Angles(0, ang, 0)
			* CFrame.new(0, (s % 2) * 0.012, ringRadius)
		addFoodPart(rootPart, {
			name = `SplitKeyring_{s}`,
			size = Vector3.new(0.11, 0.036, 0.038),
			cframe = segCF,
			color = chromeSilver,
			material = Enum.Material.Metal,
			reflectance = 0.88,
		})
	end

	-- 3 distinct notched metallic vendor keys fanned out from the split ring
	local keyConfigs: {
		{
			name: string,
			yaw: number,
			yOff: number,
			bladeLen: number,
			col: Color3,
			refl: number,
			teeth: { number },
		}
	} =
		{
			{
				name = "MasterBrassKey",
				yaw = -16,
				yOff = 0.02,
				bladeLen = 0.50,
				col = brassGold,
				refl = 0.82,
				teeth = { 0.24, 0.34, 0.44 },
			},
			{
				name = "ChromeLockKey",
				yaw = 7,
				yOff = 0.0,
				bladeLen = 0.44,
				col = chromeSilver,
				refl = 0.88,
				teeth = { 0.22, 0.36 },
			},
			{
				name = "BronzeCashKey",
				yaw = 28,
				yOff = -0.02,
				bladeLen = 0.38,
				col = bronzeWarm,
				refl = 0.76,
				teeth = { 0.30 },
			},
		}

	for _, k in keyConfigs do
		local pivotCF = CFrame.new(ringCenter + Vector3.new(0, k.yOff, 0))
			* CFrame.Angles(0, math.rad(k.yaw), 0)
			* CFrame.new(0, 0, ringRadius + 0.06)

		-- Key bow head + inner eyelet ring accent
		addFoodPart(rootPart, {
			name = `{k.name}_Bow`,
			size = Vector3.new(0.038, 0.19, 0.19),
			cframe = pivotCF * CFrame.Angles(0, 0, math.rad(90)),
			color = k.col,
			material = Enum.Material.Metal,
			reflectance = k.refl,
			shape = Enum.PartType.Cylinder,
		})
		addFoodPart(rootPart, {
			name = `{k.name}_BowEyelet`,
			size = Vector3.new(0.042, 0.075, 0.075),
			cframe = pivotCF * CFrame.new(0, 0, -0.025) * CFrame.Angles(0, 0, math.rad(90)),
			color = tagNavy,
			shape = Enum.PartType.Cylinder,
		})
		-- Blade shaft
		addFoodPart(rootPart, {
			name = `{k.name}_Blade`,
			size = Vector3.new(0.065, 0.032, k.bladeLen),
			cframe = pivotCF * CFrame.new(0, 0, 0.08 + k.bladeLen * 0.5),
			color = k.col,
			material = Enum.Material.Metal,
			reflectance = k.refl,
		})
		-- Distinct notched bit teeth
		for tIdx, tz in k.teeth do
			addFoodPart(rootPart, {
				name = `{k.name}_Tooth_{tIdx}`,
				size = Vector3.new(0.075, 0.032, 0.048),
				cframe = pivotCF * CFrame.new(0.055, 0, 0.08 + tz),
				color = k.col,
				material = Enum.Material.Metal,
				reflectance = k.refl,
			})
		end
	end

	-- Bright blue & yellow plastic "HOT DOG CART" vendor key tag
	local tagPivot = CFrame.new(ringCenter + Vector3.new(0, 0.015, 0))
		* CFrame.Angles(0, math.rad(-42), 0)
		* CFrame.new(0, 0, ringRadius + 0.04)

	addFoodPart(rootPart, {
		name = "KeyTagGrommet",
		size = Vector3.new(0.09, 0.04, 0.09),
		cframe = tagPivot * CFrame.new(0, 0, 0.03),
		color = chromeSilver,
		material = Enum.Material.Metal,
		reflectance = 0.85,
	})
	addFoodPart(rootPart, {
		name = "KeyTagPlasticBody",
		size = Vector3.new(0.25, 0.052, 0.48),
		cframe = tagPivot * CFrame.new(0, 0, 0.28),
		color = tagBlue,
		reflectance = 0.2,
	})
	local tagCard = addFoodPart(rootPart, {
		name = "KeyTagYellowInsert",
		size = Vector3.new(0.21, 0.058, 0.38),
		cframe = tagPivot * CFrame.new(0, 0, 0.29),
		color = tagYellow,
	})
	addSurfaceLabel(tagCard, Enum.NormalId.Top, "HOT DOG\nCART", tagNavy, 0)
end

function PropModels.decorateFood(rootPart: Part, foodId: FoodId)
	rootPart.Transparency = 1

	if foodId == "WholePizza" then
		buildWholePizza(rootPart)
	elseif foodId == "Sandwich" then
		buildSandwich(rootPart)
	elseif foodId == "HotDog" then
		buildHotDog(rootPart)
	elseif foodId == "BagOfChips" then
		buildBagOfChips(rootPart)
	elseif foodId == "Acorn" then
		buildAcorn(rootPart)
	elseif foodId == "FrenchFry" then
		buildFrenchFry(rootPart)
	elseif foodId == "Crumb" then
		buildCrumb(rootPart)
	elseif foodId == "ShinyKey" then
		buildShinyKey(rootPart)
	end
end

function PropModels.updateFoodPortions(rootPart: Part, portionsLeft: number)
	if portionsLeft <= 0 then
		return
	end
	for _, child in rootPart:GetChildren() do
		if child:IsA("BasePart") then
			local idx = child:GetAttribute("PortionIndex")
			if typeof(idx) == "number" and idx > portionsLeft then
				child:Destroy()
			end
		end
	end
end

function PropModels.buildNest(parent: Instance, position: Vector3, ownerName: string): Model
	local model = Instance.new("Model")
	model.Name = `Nest_{ownerName}`

	local barkDark = Color3.fromRGB(92, 64, 38)
	local barkMid = Color3.fromRGB(118, 84, 50)
	local barkWarm = Color3.fromRGB(142, 104, 64)
	local mossGreen = Color3.fromRGB(86, 126, 56)
	local strawCup = Color3.fromRGB(182, 154, 98)
	local featherSoft = Color3.fromRGB(236, 238, 244)
	local featherGray = Color3.fromRGB(174, 180, 192)
	local eggPaleBlue = Color3.fromRGB(170, 222, 236)
	local eggSpeckle = Color3.fromRGB(116, 80, 54)
	local capRed = Color3.fromRGB(210, 40, 36)
	local foilSilver = Color3.fromRGB(230, 236, 246)
	local budGreen = Color3.fromRGB(96, 168, 62)

	-- Collidable perchable main base part ("SurfaceKind" = "Ledge")
	local base = addStaticPart({
		name = "NestBase",
		size = Vector3.new(1.10, 4.9, 4.9),
		cframe = CFrame.new(position + Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color = barkDark,
		material = Enum.Material.Wood,
		canCollide = true,
		shape = Enum.PartType.Cylinder,
		parent = model,
		attributes = {
			SurfaceKind = "Ledge",
		},
	})
	model.PrimaryPart = base

	-- Soft mossy & downy-feathery cup interior
	addStaticPart({
		name = "MossLining",
		size = Vector3.new(0.16, 3.8, 3.8),
		cframe = CFrame.new(position + Vector3.new(0, 1.12, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color = mossGreen,
		material = Enum.Material.Grass,
		shape = Enum.PartType.Cylinder,
		parent = model,
	})
	addStaticPart({
		name = "DownyStrawCup",
		size = Vector3.new(0.14, 2.85, 2.85),
		cframe = CFrame.new(position + Vector3.new(0, 1.18, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color = strawCup,
		material = Enum.Material.Fabric,
		shape = Enum.PartType.Cylinder,
		parent = model,
	})

	for f = 1, 6 do
		local fAng = (f - 1) * (math.pi / 3) + 0.25
		addStaticPart({
			name = `TuckedFeather_{f}`,
			size = Vector3.new(0.32, 0.08, 0.74),
			cframe = CFrame.new(position)
				* CFrame.Angles(0, fAng, 0)
				* CFrame.new(0, 1.25, 1.12)
				* CFrame.Angles(math.rad(16), math.rad(18), 0),
			color = if f % 2 == 0 then featherSoft else featherGray,
			meshType = Enum.MeshType.Sphere,
			parent = model,
		})
	end

	-- Woven ring of 30 overlapping angled wooden twigs across 3 interwoven tiers
	local twigColors = { barkDark, barkMid, barkWarm }
	local tiers = {
		{ count = 10, y = 0.36, radius = 2.26, len = 2.45, thick = 0.34, pitch = 8, offset = 0.0 },
		{
			count = 10,
			y = 0.78,
			radius = 2.20,
			len = 2.35,
			thick = 0.30,
			pitch = -10,
			offset = 0.31,
		},
		{ count = 10, y = 1.16, radius = 2.06, len = 2.18, thick = 0.26, pitch = 9, offset = 0.16 },
	}

	local twigIdx = 0
	for _, tier in tiers do
		for i = 1, tier.count do
			twigIdx += 1
			local ang = (i - 1) * ((math.pi * 2) / tier.count) + tier.offset
			local pitchSign = if i % 2 == 0 then 1 else -1
			local twigCF = CFrame.new(position)
				* CFrame.Angles(0, ang, 0)
				* CFrame.new(0, tier.y, tier.radius)
				* CFrame.Angles(
					math.rad(tier.pitch * 0.4),
					math.rad(pitchSign * 8),
					math.rad(tier.pitch * pitchSign)
				)
			addStaticPart({
				name = `WovenTwig_{twigIdx}`,
				size = Vector3.new(tier.len, tier.thick, tier.thick),
				cframe = twigCF,
				color = twigColors[(twigIdx % #twigColors) + 1],
				material = Enum.Material.Wood,
				parent = model,
			})
		end
	end

	-- 4 longer anchor twigs jutting organically out with fresh leaf buds
	for b = 1, 4 do
		local bAng = (b - 1) * (math.pi * 0.5) + 0.42
		local branchCF = CFrame.new(position)
			* CFrame.Angles(0, bAng, 0)
			* CFrame.new(0.35, 0.95, 2.15)
			* CFrame.Angles(math.rad(7), math.rad(24), math.rad(-5))
		addStaticPart({
			name = `AnchorBranch_{b}`,
			size = Vector3.new(3.3, 0.25, 0.25),
			cframe = branchCF,
			color = barkMid,
			material = Enum.Material.Wood,
			parent = model,
		})
		addStaticPart({
			name = `TwigLeafBud_{b}`,
			size = Vector3.new(0.24, 0.10, 0.42),
			cframe = branchCF * CFrame.new(1.45, 0.12, 0.14) * CFrame.Angles(0, math.rad(32), 0),
			color = budGreen,
			meshType = Enum.MeshType.Sphere,
			parent = model,
		})
	end

	-- 2 pale-blue speckled bird eggs nestled in the center cup
	local eggPlacements = {
		{
			pos = Vector3.new(-0.32, 1.44, -0.10),
			rot = CFrame.Angles(math.rad(14), math.rad(20), math.rad(-12)),
		},
		{
			pos = Vector3.new(0.30, 1.43, 0.14),
			rot = CFrame.Angles(math.rad(-10), math.rad(-25), math.rad(16)),
		},
	}
	for eIdx, eggSpec in eggPlacements do
		local eggCF = CFrame.new(position + eggSpec.pos) * eggSpec.rot
		addStaticPart({
			name = `NestEgg_{eIdx}`,
			size = Vector3.new(0.60, 0.80, 0.60),
			cframe = eggCF,
			color = eggPaleBlue,
			reflectance = 0.14,
			meshType = Enum.MeshType.Sphere,
			parent = model,
		})
		for sp = 1, 3 do
			local spAng = (sp - 1) * 2.1 + eIdx
			addStaticPart({
				name = `EggSpeckle_{eIdx}_{sp}`,
				size = Vector3.new(0.11, 0.11, 0.06),
				cframe = eggCF * CFrame.Angles(0, spAng, 0) * CFrame.new(0, (sp - 2) * 0.14, 0.275),
				color = eggSpeckle,
				meshType = Enum.MeshType.Sphere,
				parent = model,
			})
		end
	end

	-- Stolen shiny crimped bottle-cap & crumpled foil pull-tab trinket tucked into rim!
	local trinketCF = CFrame.new(position)
		* CFrame.Angles(0, math.rad(38), 0)
		* CFrame.new(0, 1.34, 1.88)
		* CFrame.Angles(math.rad(-28), 0, math.rad(16))

	addStaticPart({
		name = "StolenBottleCap",
		size = Vector3.new(0.10, 0.52, 0.52),
		cframe = trinketCF * CFrame.Angles(0, 0, math.rad(90)),
		color = capRed,
		material = Enum.Material.Metal,
		reflectance = 0.65,
		shape = Enum.PartType.Cylinder,
		parent = model,
	})
	addStaticPart({
		name = "BottleCapCrimpedRim",
		size = Vector3.new(0.07, 0.58, 0.58),
		cframe = trinketCF * CFrame.new(0, -0.02, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = foilSilver,
		material = Enum.Material.Metal,
		reflectance = 0.88,
		shape = Enum.PartType.Cylinder,
		parent = model,
	})
	addStaticPart({
		name = "StolenFoilTrinket",
		size = Vector3.new(0.42, 0.08, 0.26),
		cframe = CFrame.new(position)
			* CFrame.Angles(0, math.rad(56), 0)
			* CFrame.new(0, 1.32, 1.82)
			* CFrame.Angles(math.rad(-18), math.rad(22), math.rad(-24)),
		color = foilSilver,
		material = Enum.Material.Metal,
		reflectance = 0.90,
		parent = model,
	})

	model.Parent = parent
	return model
end

local function decorateOpenedDumpster(container: BasePart, folder: Folder)
	local cf = container.CFrame
	local sx = container.Size.X
	local sy = container.Size.Y
	local sz = container.Size.Z

	local lidPlastic = Color3.fromRGB(34, 38, 42)
	local hingeSteel = Color3.fromRGB(72, 78, 84)
	local cavityDark = Color3.fromRGB(22, 26, 24)
	local trashBagCharcoal = Color3.fromRGB(40, 46, 48)
	local trashBagGreen = Color3.fromRGB(36, 58, 44)
	local cardboardKraft = Color3.fromRGB(178, 136, 86)
	local canTurquoise = Color3.fromRGB(44, 178, 196)
	local bananaYellow = Color3.fromRGB(238, 198, 52)

	-- Dark open dumpster interior cavity + rear hinge bar
	addStaticPart({
		name = "OpenInteriorShadow",
		size = Vector3.new(sx * 0.90, 0.16, sz * 0.86),
		cframe = cf * CFrame.new(0, sy * 0.5 + 0.05, 0),
		color = cavityDark,
		parent = folder,
	})
	addStaticPart({
		name = "RearHingeRod",
		size = Vector3.new(sx * 0.98, 0.36, 0.36),
		cframe = cf * CFrame.new(0, sy * 0.5 + 0.20, -sz * 0.48),
		color = hingeSteel,
		material = Enum.Material.Metal,
		parent = folder,
	})

	-- Left ribbed plastic lid flung wide open past vertical (-116 deg)
	local lidW = sx * 0.46
	local lidD = sz * 0.94
	local leftHinge = cf
		* CFrame.new(-sx * 0.24, sy * 0.5 + 0.22, -sz * 0.46)
		* CFrame.Angles(math.rad(-116), 0, 0)
	local leftLidCF = leftHinge * CFrame.new(0, 0, lidD * 0.5)

	addStaticPart({
		name = "FlungLeftLid",
		size = Vector3.new(lidW, 0.26, lidD),
		cframe = leftLidCF,
		color = lidPlastic,
		parent = folder,
	})
	for r = -1, 1 do
		addStaticPart({
			name = `LeftLidRib_{r + 2}`,
			size = Vector3.new(0.32, 0.40, lidD * 0.88),
			cframe = leftLidCF * CFrame.new(r * (lidW * 0.28), 0.10, 0),
			color = lidPlastic,
			parent = folder,
		})
	end

	-- Right ribbed plastic lid propped ajar at a busted 54-degree angle
	local rightHinge = cf
		* CFrame.new(sx * 0.24, sy * 0.5 + 0.22, -sz * 0.46)
		* CFrame.Angles(math.rad(-54), 0, math.rad(4))
	local rightLidCF = rightHinge * CFrame.new(0, 0, lidD * 0.5)

	addStaticPart({
		name = "ProppedRightLid",
		size = Vector3.new(lidW, 0.26, lidD),
		cframe = rightLidCF,
		color = lidPlastic,
		parent = folder,
	})
	for r = -1, 1 do
		addStaticPart({
			name = `RightLidRib_{r + 2}`,
			size = Vector3.new(0.32, 0.40, lidD * 0.88),
			cframe = rightLidCF * CFrame.new(r * (lidW * 0.28), 0.10, 0),
			color = lidPlastic,
			parent = folder,
		})
	end

	-- Rummaged bulging trash bags, cardboard carton flap, crushed soda can & banana peel
	addStaticPart({
		name = "RummagedBagLeft",
		size = Vector3.new(sx * 0.34, 2.4, sz * 0.40),
		cframe = cf * CFrame.new(-sx * 0.20, sy * 0.5 + 0.85, 0.4) * CFrame.Angles(0, 0.3, 0.12),
		color = trashBagCharcoal,
		reflectance = 0.08,
		meshType = Enum.MeshType.Sphere,
		parent = folder,
	})
	addStaticPart({
		name = "RummagedBagRight",
		size = Vector3.new(sx * 0.30, 2.2, sz * 0.36),
		cframe = cf * CFrame.new(sx * 0.18, sy * 0.5 + 0.78, 0.9) * CFrame.Angles(0.15, -0.4, -0.1),
		color = trashBagGreen,
		reflectance = 0.08,
		meshType = Enum.MeshType.Sphere,
		parent = folder,
	})
	addStaticPart({
		name = "HangingCardboardFlap",
		size = Vector3.new(3.2, 0.16, 2.6),
		cframe = cf
			* CFrame.new(-sx * 0.16, sy * 0.5 + 0.35, sz * 0.46)
			* CFrame.Angles(math.rad(48), math.rad(14), math.rad(-8)),
		color = cardboardKraft,
		parent = folder,
	})
	addStaticPart({
		name = "CrushedSodaCan",
		size = Vector3.new(0.95, 0.52, 0.52),
		cframe = cf
			* CFrame.new(-sx * 0.32, sy * 0.5 + 0.34, sz * 0.30)
			* CFrame.Angles(math.rad(18), math.rad(35), math.rad(82)),
		color = canTurquoise,
		material = Enum.Material.Metal,
		reflectance = 0.55,
		shape = Enum.PartType.Cylinder,
		parent = folder,
	})
	addStaticPart({
		name = "DrapedBananaPeel",
		size = Vector3.new(0.28, 0.18, 1.25),
		cframe = cf
			* CFrame.new(sx * 0.28, sy * 0.5 + 0.28, sz * 0.47)
			* CFrame.Angles(math.rad(52), math.rad(-16), 0),
		color = bananaYellow,
		meshType = Enum.MeshType.Sphere,
		parent = folder,
	})
end

local function decorateOpenedPicnicBasket(container: BasePart, folder: Folder)
	local cf = container.CFrame
	local sx = container.Size.X
	local sy = container.Size.Y
	local sz = container.Size.Z

	local wickerWarm = Color3.fromRGB(178, 130, 72)
	local wickerRim = Color3.fromRGB(148, 102, 52)
	local basketInterior = Color3.fromRGB(58, 38, 22)
	local leatherStrap = Color3.fromRGB(92, 50, 26)
	local brassClasp = Color3.fromRGB(232, 192, 68)
	local ginghamRed = Color3.fromRGB(206, 46, 48)
	local ginghamWhite = Color3.fromRGB(248, 244, 238)

	-- Open wicker cavity + center arched woven handle
	addStaticPart({
		name = "BasketOpenCavity",
		size = Vector3.new(sx * 0.86, 0.12, sz * 0.84),
		cframe = cf * CFrame.new(0, sy * 0.5 + 0.04, 0),
		color = basketInterior,
		parent = folder,
	})
	addStaticPart({
		name = "BasketHandleTop",
		size = Vector3.new(0.32, 0.26, sz * 0.96),
		cframe = cf * CFrame.new(0, sy * 0.5 + 1.85, 0),
		color = wickerRim,
		material = Enum.Material.WoodPlanks,
		parent = folder,
	})
	for _, zSide in { -1, 1 } do
		addStaticPart({
			name = `BasketHandlePost_{if zSide < 0 then "F" else "B"}`,
			size = Vector3.new(0.30, 1.85, 0.30),
			cframe = cf * CFrame.new(0, sy * 0.5 + 0.92, zSide * (sz * 0.46)),
			color = wickerRim,
			material = Enum.Material.WoodPlanks,
			parent = folder,
		})
	end

	-- Double split wicker lids flung wide open on left (-X) and right (+X) sides
	local halfW = sx * 0.47
	for _, side in { -1, 1 } do
		local sideTag = if side < 0 then "Left" else "Right"
		local openDeg = if side < 0 then 118 else 104
		local hingeCF = cf
			* CFrame.new(side * (sx * 0.48), sy * 0.5 + 0.12, 0)
			* CFrame.Angles(0, 0, math.rad(-side * openDeg))
		local lidCF = hingeCF * CFrame.new(-side * (halfW * 0.5), 0, 0)

		addStaticPart({
			name = `FlungWickerLid_{sideTag}`,
			size = Vector3.new(halfW, 0.22, sz * 0.96),
			cframe = lidCF,
			color = wickerWarm,
			material = Enum.Material.WoodPlanks,
			parent = folder,
		})
		addStaticPart({
			name = `LeatherStrap_{sideTag}`,
			size = Vector3.new(0.42, 0.26, 0.28),
			cframe = lidCF * CFrame.new(-side * (halfW * 0.34), 0.02, sz * 0.34),
			color = leatherStrap,
			parent = folder,
		})
		addStaticPart({
			name = `BrassBuckle_{sideTag}`,
			size = Vector3.new(0.20, 0.28, 0.24),
			cframe = lidCF * CFrame.new(-side * (halfW * 0.44), 0.03, sz * 0.34),
			color = brassClasp,
			material = Enum.Material.Metal,
			reflectance = 0.65,
			parent = folder,
		})
	end

	-- Rummaged red-and-white checkered picnic cloth napkins draped out over the basket rim!
	local drapeFront = cf
		* CFrame.new(0.55, sy * 0.5 - 0.18, sz * 0.50)
		* CFrame.Angles(math.rad(62), math.rad(14), math.rad(-10))
	addStaticPart({
		name = "PicnicClothDrapeRed",
		size = Vector3.new(1.85, 0.10, 1.65),
		cframe = drapeFront,
		color = ginghamRed,
		material = Enum.Material.Fabric,
		parent = folder,
	})
	addStaticPart({
		name = "PicnicClothCheckA",
		size = Vector3.new(0.75, 0.11, 1.55),
		cframe = drapeFront * CFrame.new(-0.34, 0.01, 0),
		color = ginghamWhite,
		material = Enum.Material.Fabric,
		parent = folder,
	})
	addStaticPart({
		name = "PicnicClothCheckB",
		size = Vector3.new(1.75, 0.11, 0.55),
		cframe = drapeFront * CFrame.new(0, 0.01, 0.32),
		color = ginghamWhite,
		material = Enum.Material.Fabric,
		parent = folder,
	})
	addStaticPart({
		name = "RummagedInnerNapkin",
		size = Vector3.new(1.5, 0.45, 1.3),
		cframe = cf * CFrame.new(-0.65, sy * 0.5 + 0.26, -0.35) * CFrame.Angles(0.2, 0.5, -0.15),
		color = ginghamWhite,
		material = Enum.Material.Fabric,
		meshType = Enum.MeshType.Sphere,
		parent = folder,
	})
end

function PropModels.decorateOpenedContainer(container: BasePart)
	local existing = container:FindFirstChild("OpenedVisuals")
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "OpenedVisuals"
	folder.Parent = container

	local kind = container:GetAttribute("ContainerKind")
	if kind == "Dumpster" then
		decorateOpenedDumpster(container, folder)
	else
		decorateOpenedPicnicBasket(container, folder)
	end
end

function PropModels.addQuestStashGlow(foodPart: BasePart, ownerUserId: number)
	foodPart:SetAttribute("QuestStashOwner", ownerUserId)
	if foodPart:FindFirstChild("QuestStashAroma") then
		return
	end

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "QuestStashAroma"
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 224, 102), Color3.fromRGB(255, 168, 56))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	emitter.Lifetime = NumberRange.new(1.1, 1.9)
	emitter.Rate = 10
	emitter.Speed = NumberRange.new(2.2, 4.4)
	emitter.SpreadAngle = Vector2.new(32, 32)
	emitter.LightEmission = 0.75
	emitter.Parent = foodPart

	local light = Instance.new("PointLight")
	light.Name = "QuestStashLight"
	light.Color = Color3.fromRGB(255, 212, 92)
	light.Brightness = 1.6
	light.Range = 12
	light.Shadows = false
	light.Parent = foodPart
end

local function sculptPigeonBirdseedTotem(cf: CFrame, parent: Instance)
	local slate = Color3.fromRGB(108, 114, 122)
	local burlap = Color3.fromRGB(178, 142, 94)
	local burlapDark = Color3.fromRGB(142, 108, 68)
	local seedGold = Color3.fromRGB(238, 194, 78)
	local millet = Color3.fromRGB(246, 214, 112)
	local sunflower = Color3.fromRGB(58, 54, 52)
	local terracotta = Color3.fromRGB(186, 98, 64)

	-- Weathered rooftop slate apron
	addStaticPart({
		name = "RooftopSeedSlate",
		size = Vector3.new(6.2, 0.24, 6.2),
		cframe = cf * CFrame.new(0, 0.12, 0),
		color = slate,
		material = Enum.Material.Slate,
		parent = parent,
	})

	-- Tipped-over woven burlap birdseed sack spilling golden grain
	local sackCF = cf
		* CFrame.new(-1.35, 0.95, -0.85)
		* CFrame.Angles(math.rad(16), math.rad(28), math.rad(-68))
	addStaticPart({
		name = "BurlapSeedSack",
		size = Vector3.new(1.85, 2.55, 1.45),
		cframe = sackCF,
		color = burlap,
		material = Enum.Material.Fabric,
		meshType = Enum.MeshType.Sphere,
		parent = parent,
	})
	local collar = addStaticPart({
		name = "BurlapSackMouth",
		size = Vector3.new(1.15, 0.55, 1.05),
		cframe = sackCF * CFrame.new(0, 1.18, 0),
		color = burlapDark,
		material = Enum.Material.Fabric,
		parent = parent,
	})
	addSurfaceLabel(collar, Enum.NormalId.Front, "SEED", Color3.fromRGB(68, 44, 24), 0)

	-- Generous spilled birdseed mound & scattered millet/sunflower clusters
	addStaticPart({
		name = "GoldenBirdseedMound",
		size = Vector3.new(3.8, 1.35, 3.4),
		cframe = cf * CFrame.new(0.45, 0.58, 0.25),
		color = seedGold,
		material = Enum.Material.Sand,
		meshType = Enum.MeshType.Sphere,
		parent = parent,
	})
	addStaticPart({
		name = "BirdseedCrest",
		size = Vector3.new(2.4, 1.05, 2.1),
		cframe = cf * CFrame.new(0.15, 0.92, -0.05),
		color = millet,
		material = Enum.Material.Sand,
		meshType = Enum.MeshType.Sphere,
		parent = parent,
	})
	for i = 1, 10 do
		local ang = (i - 1) * (math.pi * 2 / 10)
		local rad = 1.65 + (i % 3) * 0.48
		addStaticPart({
			name = `ScatteredSeed_{i}`,
			size = Vector3.new(0.52, 0.22, 0.42),
			cframe = cf
				* CFrame.new(0.4 + math.cos(ang) * rad, 0.28, 0.2 + math.sin(ang) * rad)
				* CFrame.Angles(0, ang, 0),
			color = if i % 3 == 0 then sunflower else millet,
			material = Enum.Material.Sand,
			meshType = Enum.MeshType.Sphere,
			parent = parent,
		})
	end

	-- Terracotta rooftop bird-bath saucer
	addStaticPart({
		name = "TerracottaSaucer",
		size = Vector3.new(0.36, 1.55, 1.55),
		cframe = cf * CFrame.new(1.85, 0.36, -1.55) * CFrame.Angles(0, 0, math.rad(90)),
		color = terracotta,
		material = Enum.Material.Brick,
		shape = Enum.PartType.Cylinder,
		parent = parent,
	})
	addStaticPart({
		name = "SaucerWater",
		size = Vector3.new(0.14, 1.28, 1.28),
		cframe = cf * CFrame.new(1.85, 0.50, -1.55) * CFrame.Angles(0, 0, math.rad(90)),
		color = Color3.fromRGB(122, 198, 236),
		material = Enum.Material.Glass,
		reflectance = 0.45,
		shape = Enum.PartType.Cylinder,
		parent = parent,
	})
end

local function sculptCrowTrinketTotem(cf: CFrame, parent: Instance)
	local darkSlate = Color3.fromRGB(52, 56, 66)
	local twigBark = Color3.fromRGB(88, 66, 48)
	local gold = Color3.fromRGB(246, 202, 68)
	local chrome = Color3.fromRGB(224, 232, 242)
	local crimsonCap = Color3.fromRGB(204, 48, 52)
	local seaGlass = Color3.fromRGB(76, 196, 238)

	addStaticPart({
		name = "CorniceSlatePedestal",
		size = Vector3.new(5.8, 0.32, 5.8),
		cframe = cf * CFrame.new(0, 0.16, 0),
		color = darkSlate,
		material = Enum.Material.Slate,
		parent = parent,
	})

	-- Woven twig nest ring cradling the murder's shiny treasures
	for i = 1, 10 do
		local ang = (i - 1) * (math.pi * 2 / 10)
		addStaticPart({
			name = `HoardTwig_{i}`,
			size = Vector3.new(1.75, 0.32, 0.34),
			cframe = cf
				* CFrame.new(math.cos(ang) * 1.95, 0.44, math.sin(ang) * 1.95)
				* CFrame.Angles(math.rad(8), -ang, math.rad(5)),
			color = twigBark,
			material = Enum.Material.Wood,
			parent = parent,
		})
	end

	-- Tilted broken pocket-mirror shard catching the sun
	addStaticPart({
		name = "MirrorShard",
		size = Vector3.new(1.55, 1.95, 0.16),
		cframe = cf
			* CFrame.new(-0.55, 1.12, -0.45)
			* CFrame.Angles(math.rad(-26), math.rad(22), math.rad(14)),
		color = chrome,
		material = Enum.Material.Metal,
		reflectance = 0.82,
		parent = parent,
	})
	addStaticPart({
		name = "SeaGlassGem",
		size = Vector3.new(0.75, 1.15, 0.45),
		cframe = cf
			* CFrame.new(0.72, 0.82, -0.35)
			* CFrame.Angles(math.rad(14), math.rad(-32), math.rad(-18)),
		color = seaGlass,
		material = Enum.Material.Glass,
		transparency = 0.22,
		reflectance = 0.48,
		parent = parent,
	})

	-- Ring of bottle caps, coins & brass keys
	local capColors = { crimsonCap, gold, chrome, Color3.fromRGB(56, 138, 224) }
	for i = 1, 8 do
		local ang = (i - 1) * (math.pi * 2 / 8) + 0.2
		addStaticPart({
			name = `BottleCap_{i}`,
			size = Vector3.new(0.18, 0.62, 0.62),
			cframe = cf
				* CFrame.new(math.cos(ang) * 1.25, 0.40, math.sin(ang) * 1.25)
				* CFrame.Angles(math.rad(8), ang, math.rad(90)),
			color = capColors[((i - 1) % #capColors) + 1],
			material = Enum.Material.Metal,
			reflectance = 0.62,
			shape = Enum.PartType.Cylinder,
			parent = parent,
		})
	end
	addStaticPart({
		name = "BrassSkeletonKeyShaft",
		size = Vector3.new(1.55, 0.16, 0.22),
		cframe = cf * CFrame.new(0.25, 0.44, 0.68) * CFrame.Angles(0, math.rad(36), 0),
		color = gold,
		material = Enum.Material.Metal,
		reflectance = 0.68,
		parent = parent,
	})
	addStaticPart({
		name = "BrassSkeletonKeyBow",
		size = Vector3.new(0.16, 0.58, 0.58),
		cframe = cf * CFrame.new(-0.38, 0.45, 0.22) * CFrame.Angles(0, math.rad(36), math.rad(90)),
		color = gold,
		material = Enum.Material.Metal,
		reflectance = 0.68,
		shape = Enum.PartType.Cylinder,
		parent = parent,
	})
end

local function sculptHawkEyrieTotem(cf: CFrame, parent: Instance)
	local granite = Color3.fromRGB(118, 116, 112)
	local whitewash = Color3.fromRGB(236, 234, 226)
	local driftwood = Color3.fromRGB(154, 134, 108)
	local raptorRust = Color3.fromRGB(148, 76, 42)

	-- Windswept craggy summit boulder & raptor perch spire
	addStaticPart({
		name = "EyrieBaseBoulder",
		size = Vector3.new(5.4, 1.45, 5.2),
		cframe = cf * CFrame.new(0, 0.65, 0),
		color = granite,
		material = Enum.Material.Slate,
		meshType = Enum.MeshType.Sphere,
		parent = parent,
	})
	addStaticPart({
		name = "Eyrie LookoutCrag",
		size = Vector3.new(2.4, 2.65, 2.2),
		cframe = cf
			* CFrame.new(-0.45, 1.65, -0.35)
			* CFrame.Angles(math.rad(-8), math.rad(18), math.rad(10)),
		color = granite,
		material = Enum.Material.Slate,
		parent = parent,
	})
	addStaticPart({
		name = "EyrieWhitewashCap",
		size = Vector3.new(2.0, 0.35, 1.8),
		cframe = cf * CFrame.new(-0.42, 2.88, -0.32),
		color = whitewash,
		material = Enum.Material.Concrete,
		meshType = Enum.MeshType.Sphere,
		parent = parent,
	})

	-- Interlocked bleached driftwood boughs framing the eyrie bowl
	for i = 1, 9 do
		local ang = (i - 1) * (math.pi * 2 / 9)
		addStaticPart({
			name = `EyrieDriftwood_{i}`,
			size = Vector3.new(2.6, 0.44, 0.46),
			cframe = cf
				* CFrame.new(math.cos(ang) * 1.85, 1.18 + (i % 2) * 0.16, math.sin(ang) * 1.85)
				* CFrame.Angles(math.rad(10), -ang + 0.35, math.rad(-12)),
			color = driftwood,
			material = Enum.Material.Wood,
			parent = parent,
		})
	end

	-- Tucked red-tailed hawk primary feathers planted in the eyrie
	for idx, side in { -1, 1 } do
		addStaticPart({
			name = `HawkTotemFeather_{idx}`,
			size = Vector3.new(0.28, 2.15, 0.62),
			cframe = cf
				* CFrame.new(1.05 + side * 0.35, 2.05, 0.55)
				* CFrame.Angles(math.rad(16 * side), math.rad(25), math.rad(-18)),
			color = if side < 0 then raptorRust else whitewash,
			material = Enum.Material.Fabric,
			parent = parent,
		})
	end
end

local function sculptSquirrelTreeNookTotem(cf: CFrame, parent: Instance)
	local oakBark = Color3.fromRGB(92, 64, 42)
	local hollowDark = Color3.fromRGB(34, 22, 14)
	local mossGreen = Color3.fromRGB(84, 152, 64)
	local acornNut = Color3.fromRGB(164, 98, 44)
	local acornCap = Color3.fromRGB(86, 54, 28)
	local autumnLeaf = Color3.fromRGB(224, 128, 38)

	-- Carved mossy bark shelf & knot-hole frame projecting out from the giant oak trunk!
	addStaticPart({
		name = "TreeNookBarkBracket",
		size = Vector3.new(5.4, 1.35, 4.8),
		cframe = cf * CFrame.new(0, 0.65, 0.2),
		color = oakBark,
		material = Enum.Material.Wood,
		parent = parent,
	})
	addStaticPart({
		name = "TreeNookMossCushion",
		size = Vector3.new(4.8, 0.38, 4.2),
		cframe = cf * CFrame.new(0, 1.38, 0.25),
		color = mossGreen,
		material = Enum.Material.Grass,
		parent = parent,
	})
	addStaticPart({
		name = "TreeNookHollowHood",
		size = Vector3.new(4.2, 3.2, 2.1),
		cframe = cf * CFrame.new(0, 2.65, -1.25),
		color = oakBark,
		material = Enum.Material.Wood,
		meshType = Enum.MeshType.Sphere,
		parent = parent,
	})
	addStaticPart({
		name = "TreeNookDarkCavity",
		size = Vector3.new(2.7, 2.2, 0.85),
		cframe = cf * CFrame.new(0, 2.45, -0.68),
		color = hollowDark,
		material = Enum.Material.SmoothPlastic,
		meshType = Enum.MeshType.Sphere,
		parent = parent,
	})

	-- Overflowing golden acorn pyramid inside the tree nook
	local offsets = {
		Vector3.new(-0.9, 1.78, 0.1),
		Vector3.new(0.0, 1.82, -0.05),
		Vector3.new(0.9, 1.78, 0.15),
		Vector3.new(-0.45, 1.76, 0.85),
		Vector3.new(0.55, 1.76, 0.82),
		Vector3.new(-0.35, 2.34, 0.25),
		Vector3.new(0.45, 2.34, 0.28),
		Vector3.new(0.05, 2.82, 0.20),
	}
	for i, off in offsets do
		local nutCF = cf
			* CFrame.new(off)
			* CFrame.Angles(math.rad(14 * ((i % 3) - 1)), i * 0.9, math.rad(10))
		addStaticPart({
			name = `NookAcornNut_{i}`,
			size = Vector3.new(0.78, 0.96, 0.78),
			cframe = nutCF,
			color = acornNut,
			material = Enum.Material.SmoothPlastic,
			meshType = Enum.MeshType.Sphere,
			parent = parent,
		})
		addStaticPart({
			name = `NookAcornCap_{i}`,
			size = Vector3.new(0.86, 0.36, 0.86),
			cframe = nutCF * CFrame.new(0, 0.38, 0),
			color = acornCap,
			material = Enum.Material.Wood,
			meshType = Enum.MeshType.Sphere,
			parent = parent,
		})
	end

	for i, side in { -1, 1 } do
		addStaticPart({
			name = `AutumnOakLeaf_{i}`,
			size = Vector3.new(1.15, 0.12, 0.68),
			cframe = cf
				* CFrame.new(side * 1.65, 1.56, 0.95)
				* CFrame.Angles(0, side * 0.45, side * 0.12),
			color = autumnLeaf,
			material = Enum.Material.Fabric,
			parent = parent,
		})
	end
end

local function sculptRaccoonDumpsterShrineTotem(cf: CFrame, parent: Instance)
	local dumpsterGreen = Color3.fromRGB(46, 98, 62)
	local galvanized = Color3.fromRGB(168, 176, 184)
	local crateOrange = Color3.fromRGB(206, 108, 42)
	local lanternGold = Color3.fromRGB(255, 214, 96)
	local canRed = Color3.fromRGB(214, 54, 58)

	-- Mini alley shrine dumpster overflowing with treasures
	addStaticPart({
		name = "ShrineDumpsterTub",
		size = Vector3.new(4.6, 2.55, 3.3),
		cframe = cf * CFrame.new(0, 1.28, -0.2),
		color = dumpsterGreen,
		material = Enum.Material.Metal,
		parent = parent,
	})
	for _, xOff in { -1.5, 0, 1.5 } do
		addStaticPart({
			name = "ShrineDumpsterRib",
			size = Vector3.new(0.24, 2.35, 3.46),
			cframe = cf * CFrame.new(xOff, 1.28, -0.2),
			color = Color3.fromRGB(36, 78, 48),
			material = Enum.Material.Metal,
			parent = parent,
		})
	end

	-- Upturned alley milk-crate step & glowing firefly mason-jar lantern
	addStaticPart({
		name = "AlleyMilkCrate",
		size = Vector3.new(1.65, 1.35, 1.65),
		cframe = cf * CFrame.new(-2.15, 0.68, 1.15) * CFrame.Angles(0, math.rad(18), 0),
		color = crateOrange,
		material = Enum.Material.Plastic,
		parent = parent,
	})
	addStaticPart({
		name = "FireflyLanternJar",
		size = Vector3.new(0.85, 0.72, 0.72),
		cframe = cf * CFrame.new(-2.15, 1.78, 1.15) * CFrame.Angles(0, 0, math.rad(90)),
		color = lanternGold,
		material = Enum.Material.Neon,
		shape = Enum.PartType.Cylinder,
		parent = parent,
	})

	-- Crowned with a gleaming galvanized trash-can lid shield & shiny soda cans!
	local lidCF = cf
		* CFrame.new(0.25, 2.88, -0.35)
		* CFrame.Angles(math.rad(-28), math.rad(14), math.rad(12))
	addStaticPart({
		name = "TrashLidCrown",
		size = Vector3.new(0.26, 2.85, 2.85),
		cframe = lidCF * CFrame.Angles(0, 0, math.rad(90)),
		color = galvanized,
		material = Enum.Material.Metal,
		reflectance = 0.45,
		shape = Enum.PartType.Cylinder,
		parent = parent,
	})
	addStaticPart({
		name = "TrashLidHandle",
		size = Vector3.new(0.75, 0.28, 0.24),
		cframe = lidCF * CFrame.new(0, 0.22, 0),
		color = galvanized,
		material = Enum.Material.Metal,
		reflectance = 0.55,
		parent = parent,
	})

	for i, xPos in { -1.25, 1.35 } do
		addStaticPart({
			name = `CrushedSodaCan_{i}`,
			size = Vector3.new(0.78, 0.48, 0.48),
			cframe = cf
				* CFrame.new(xPos, 2.72, 0.55)
				* CFrame.Angles(math.rad(14), i * 1.1, math.rad(78)),
			color = if i == 1 then canRed else galvanized,
			material = Enum.Material.Metal,
			reflectance = 0.42,
			shape = Enum.PartType.Cylinder,
			parent = parent,
		})
	end
end

local function sculptRatSewerAltarTotem(cf: CFrame, parent: Instance)
	local sewerBrick = Color3.fromRGB(112, 68, 58)
	local dampStone = Color3.fromRGB(92, 96, 94)
	local brassDish = Color3.fromRGB(204, 168, 76)
	local swissCheese = Color3.fromRGB(252, 206, 64)
	local cheeseHole = Color3.fromRGB(214, 158, 34)
	local candleWax = Color3.fromRGB(244, 236, 214)
	local flameNeon = Color3.fromRGB(255, 184, 62)

	-- Raised mossy sewer-brick altar step & brick alcove arch backstop
	addStaticPart({
		name = "SewerAltarDais",
		size = Vector3.new(5.0, 0.75, 4.4),
		cframe = cf * CFrame.new(0, 0.38, 0),
		color = dampStone,
		material = Enum.Material.Cobblestone,
		parent = parent,
	})
	addStaticPart({
		name = "SewerAlcoveBackwall",
		size = Vector3.new(4.4, 2.85, 0.65),
		cframe = cf * CFrame.new(0, 1.8, -1.75),
		color = sewerBrick,
		material = Enum.Material.Brick,
		parent = parent,
	})

	-- Upturned giant bottle-cap offering platter
	addStaticPart({
		name = "BrassCapPlatter",
		size = Vector3.new(0.24, 2.65, 2.65),
		cframe = cf * CFrame.new(0, 0.88, 0.15) * CFrame.Angles(0, 0, math.rad(90)),
		color = brassDish,
		material = Enum.Material.Metal,
		reflectance = 0.45,
		shape = Enum.PartType.Cylinder,
		parent = parent,
	})

	-- Prized wedge of golden Swiss cheese + bread crumbs
	local cheeseCF = cf * CFrame.new(-0.1, 1.42, 0.15) * CFrame.Angles(0, math.rad(24), 0)
	local wedge = Instance.new("WedgePart")
	wedge.Name = "AltarSwissCheeseWedge"
	wedge.Size = Vector3.new(1.35, 0.92, 1.85)
	wedge.CFrame = cheeseCF * CFrame.Angles(0, 0, math.rad(90))
	wedge.Color = swissCheese
	wedge.Material = Enum.Material.SmoothPlastic
	wedge.Anchored = true
	wedge.CanCollide = false
	applySmoothSurfaces(wedge)
	wedge.Parent = parent

	for i, hOff in
		{
			Vector3.new(-0.25, 0.46, 0.25),
			Vector3.new(0.22, 0.46, -0.22),
			Vector3.new(0.05, 0.46, 0.48),
		}
	do
		addStaticPart({
			name = `SwissDimple_{i}`,
			size = Vector3.new(0.32, 0.14, 0.32),
			cframe = cheeseCF * CFrame.new(hOff),
			color = cheeseHole,
			material = Enum.Material.SmoothPlastic,
			meshType = Enum.MeshType.Sphere,
			parent = parent,
		})
	end

	-- Twin flickering wax candle stubs flanking the cheese altar
	for idx, side in { -1, 1 } do
		local cH = if side < 0 then 1.25 else 0.95
		local cx = side * 1.72
		addStaticPart({
			name = `SewerCandleStub_{idx}`,
			size = Vector3.new(cH, 0.46, 0.46),
			cframe = cf
				* CFrame.new(cx, 0.75 + cH * 0.5, -0.85)
				* CFrame.Angles(0, 0, math.rad(90)),
			color = candleWax,
			material = Enum.Material.SmoothPlastic,
			shape = Enum.PartType.Cylinder,
			parent = parent,
		})
		addStaticPart({
			name = `SewerCandleFlame_{idx}`,
			size = Vector3.new(0.24, 0.44, 0.24),
			cframe = cf * CFrame.new(cx, 0.75 + cH + 0.24, -0.85),
			color = flameNeon,
			material = Enum.Material.Neon,
			meshType = Enum.MeshType.Sphere,
			parent = parent,
		})
	end
end

function PropModels.buildSpeciesTotem(
	speciesId: SpeciesId,
	basePos: Vector3,
	yawDeg: number,
	parent: Instance,
	chunkKey: string?
): Part
	local def = TheftLogic.getTotemDef(speciesId)
	local baseCF = CFrame.new(basePos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local tint = Color3.fromRGB(def.beaconColor.r, def.beaconColor.g, def.beaconColor.b)

	local anchor = Instance.new("Part")
	anchor.Name = `Totem_{speciesId}`
	anchor.Size = Vector3.new(6.4, 3.6, 6.4)
	anchor.CFrame = baseCF * CFrame.new(0, 1.8, 0)
	anchor.Anchored = true
	anchor.CanCollide = true
	anchor.Transparency = 1
	applySmoothSurfaces(anchor)
	anchor:SetAttribute("IsTotem", true)
	anchor:SetAttribute("TotemSpecies", speciesId)
	anchor:SetAttribute("TotemName", def.totemName)
	anchor:SetAttribute("SurfaceKind", "Ledge")
	if speciesId == "Squirrel" then
		anchor:SetAttribute("Climbable", true)
	end
	if chunkKey ~= nil then
		anchor:SetAttribute("ChunkKey", chunkKey)
	end
	anchor.Parent = parent

	if speciesId == "Pigeon" then
		sculptPigeonBirdseedTotem(baseCF, anchor)
	elseif speciesId == "Crow" then
		sculptCrowTrinketTotem(baseCF, anchor)
	elseif speciesId == "Hawk" then
		sculptHawkEyrieTotem(baseCF, anchor)
	elseif speciesId == "Squirrel" then
		sculptSquirrelTreeNookTotem(baseCF, anchor)
	elseif speciesId == "Raccoon" then
		sculptRaccoonDumpsterShrineTotem(baseCF, anchor)
	else
		sculptRatSewerAltarTotem(baseCF, anchor)
	end

	-- Warm ambient totem aura & floating motes so players spot animal totems organically
	local light = Instance.new("PointLight")
	light.Name = "TotemAuraLight"
	light.Color = tint
	light.Brightness = 2.0
	light.Range = 20
	light.Shadows = false
	light.Parent = anchor

	local motes = Instance.new("ParticleEmitter")
	motes.Name = "TotemMotes"
	motes.Color = ColorSequence.new(tint)
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(1, 0.04),
	})
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	motes.Lifetime = NumberRange.new(1.6, 2.8)
	motes.Rate = 8
	motes.Speed = NumberRange.new(1.4, 3.0)
	motes.SpreadAngle = Vector2.new(45, 45)
	motes.LightEmission = 0.85
	motes.Parent = anchor

	-- Nearby world-space nameplate above totem
	local bb = Instance.new("BillboardGui")
	bb.Name = "TotemBillboard"
	bb.Size = UDim2.fromOffset(220, 48)
	bb.StudsOffset = Vector3.new(0, 3.6, 0)
	bb.MaxDistance = 95
	bb.AlwaysOnTop = false
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	lbl.BackgroundTransparency = 0.28
	lbl.BorderSizePixel = 0
	lbl.Text = `{def.totemName}\n[{speciesId} Totem — Press F]`
	lbl.TextColor3 = tint
	lbl.TextStrokeTransparency = 0.3
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = lbl

	return anchor
end

return PropModels
