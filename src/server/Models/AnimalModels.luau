--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)

export type SpeciesDef = SpeciesConfig.SpeciesDef

local AnimalModels = {}

local WHITE_GLINT = Color3.fromRGB(250, 252, 255)
local PUPIL_BLACK = Color3.fromRGB(10, 10, 14)

local function attachPart(anchor: BasePart, part: BasePart, offset: CFrame, parent: Instance)
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.CFrame = anchor.CFrame * offset
	part.Parent = parent

	local weld = Instance.new("Weld")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = anchor
end

local function addEllipsoid(
	parent: Instance,
	anchor: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	reflectance: number?,
	transparency: number?
): Part
	local part = Instance.new("Part")
	part.Name = name
	local px = math.max(0.1, size.X)
	local py = math.max(0.1, size.Y)
	local pz = math.max(0.1, size.Z)
	part.Size = Vector3.new(px, py, pz)
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Reflectance = reflectance or 0
	part.Transparency = transparency or 0

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(size.X / px, size.Y / py, size.Z / pz)
	mesh.Parent = part

	attachPart(anchor, part, offset, parent)
	return part
end

local function addWedge(
	parent: Instance,
	anchor: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	reflectance: number?,
	transparency: number?
): BasePart
	if size.X >= 0.06 and size.Y >= 0.06 and size.Z >= 0.06 then
		local wedge = Instance.new("WedgePart")
		wedge.Name = name
		wedge.Size = size
		wedge.Material = Enum.Material.SmoothPlastic
		wedge.Color = color
		wedge.Reflectance = reflectance or 0
		wedge.Transparency = transparency or 0
		attachPart(anchor, wedge, offset, parent)
		return wedge
	end

	local part = Instance.new("Part")
	part.Name = name
	local px = math.max(0.1, size.X)
	local py = math.max(0.1, size.Y)
	local pz = math.max(0.1, size.Z)
	part.Size = Vector3.new(px, py, pz)
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Reflectance = reflectance or 0
	part.Transparency = transparency or 0

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Wedge
	mesh.Scale = Vector3.new(size.X / px, size.Y / py, size.Z / pz)
	mesh.Parent = part

	attachPart(anchor, part, offset, parent)
	return part
end

local function segmentCF(p0: Vector3, p1: Vector3, up: Vector3?): (CFrame, number)
	local diff = p1 - p0
	local len = diff.Magnitude
	if len < 1e-4 then
		return CFrame.new(p0), 0.05
	end
	local dir = diff / len
	local upVec = up or Vector3.yAxis
	if math.abs(dir:Dot(upVec)) > 0.97 then
		upVec = Vector3.zAxis
	end
	return CFrame.lookAt((p0 + p1) * 0.5, p1, upVec), len
end

local function addSegmentEllipsoid(
	parent: Instance,
	anchor: BasePart,
	name: string,
	p0: Vector3,
	p1: Vector3,
	width: number,
	height: number,
	overlap: number,
	color: Color3,
	up: Vector3?,
	reflectance: number?,
	transparency: number?
): Part
	local cf, len = segmentCF(p0, p1, up)
	return addEllipsoid(
		parent,
		anchor,
		name,
		Vector3.new(width, height, math.max(0.015, len * overlap)),
		cf,
		color,
		reflectance,
		transparency
	)
end

local function addCylinderSegment(
	parent: Instance,
	anchor: BasePart,
	name: string,
	p0: Vector3,
	p1: Vector3,
	diameter: number,
	overlap: number,
	color: Color3,
	reflectance: number?
): Part
	local cf, len = segmentCF(p0, p1, Vector3.yAxis)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	local sx = math.max(0.06, len * overlap)
	local d = math.max(0.06, diameter)
	part.Size = Vector3.new(sx, d, d)
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Reflectance = reflectance or 0
	attachPart(anchor, part, cf * CFrame.Angles(0, math.rad(90), 0), parent)
	return part
end

local function addPointedCone(
	parent: Instance,
	anchor: BasePart,
	name: string,
	pBase: Vector3,
	pTip: Vector3,
	width: number,
	height: number,
	color: Color3,
	up: Vector3?,
	reflectance: number?
)
	local cf, len = segmentCF(pBase, pTip, up)
	local halfH = math.max(0.012, height * 0.5)
	local safeLen = math.max(0.02, len)
	addWedge(
		parent,
		anchor,
		`{name}Upper`,
		Vector3.new(width, halfH, safeLen),
		cf * CFrame.new(0, halfH * 0.5, 0),
		color,
		reflectance
	)
	addWedge(
		parent,
		anchor,
		`{name}Lower`,
		Vector3.new(width, halfH, safeLen),
		cf * CFrame.new(0, -halfH * 0.5, 0) * CFrame.Angles(0, 0, math.rad(180)),
		color,
		reflectance
	)
end

local function addEyePair(
	parent: Instance,
	anchor: BasePart,
	xAbs: number,
	y: number,
	z: number,
	irisSize: number,
	irisColor: Color3,
	rimColor: Color3?,
	rimScale: number?
)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		if rimColor then
			local rs = irisSize * (rimScale or 1.26)
			addEllipsoid(
				parent,
				anchor,
				`EyeRim_{tag}`,
				Vector3.new(rs * 0.72, rs, rs * 1.05),
				CFrame.new(side * (xAbs - irisSize * 0.08), y, z),
				rimColor
			)
		end

		addEllipsoid(
			parent,
			anchor,
			`EyeIris_{tag}`,
			Vector3.new(irisSize * 0.78, irisSize, irisSize),
			CFrame.new(side * xAbs, y, z),
			irisColor,
			0.12
		)

		local pupilD = irisSize * 0.60
		addEllipsoid(
			parent,
			anchor,
			`EyePupil_{tag}`,
			Vector3.new(pupilD * 0.70, pupilD, pupilD),
			CFrame.new(side * (xAbs + irisSize * 0.14), y, z - irisSize * 0.04),
			PUPIL_BLACK,
			0.18
		)

		local glintD = irisSize * 0.25
		addEllipsoid(
			parent,
			anchor,
			`EyeGlint_{tag}`,
			Vector3.new(glintD, glintD, glintD),
			CFrame.new(side * (xAbs + irisSize * 0.24), y + irisSize * 0.18, z - irisSize * 0.16),
			WHITE_GLINT,
			0.25
		)
	end
end

local function createBirdWingRoots(model: Model, root: BasePart, def: SpeciesDef): (Part, Part)
	local vis = def.visual
	local wingLen = vis.wingSpan / 2
	local leftWing: Part? = nil
	local rightWing: Part? = nil

	for _, side in { -1, 1 } do
		local wing = Instance.new("Part")
		wing.Name = if side == -1 then "LeftWing" else "RightWing"
		wing.Size = Vector3.new(wingLen, 0.12, vis.bodySize.z * 0.55)
		wing.Color = Color3.fromRGB(vis.primaryColor.r, vis.primaryColor.g, vis.primaryColor.b)
		wing.Material = Enum.Material.SmoothPlastic
		wing.Transparency = 1
		wing.Anchored = false
		wing.CanCollide = false
		wing.Massless = true

		local c0 = CFrame.new(side * (vis.bodySize.x * 0.48), vis.bodySize.y * 0.15, 0)
		local c1 = CFrame.new(-side * (wingLen * 0.48), 0, 0)
		wing.CFrame = root.CFrame * c0 * c1:Inverse()
		wing.Parent = model

		local motor = Instance.new("Motor6D")
		motor.Name = if side == -1 then "LeftWingJoint" else "RightWingJoint"
		motor.Part0 = root
		motor.Part1 = wing
		motor.C0 = c0
		motor.C1 = c1
		motor.Parent = root

		if side == -1 then
			leftWing = wing
		else
			rightWing = wing
		end
	end

	return leftWing :: Part, rightWing :: Part
end

local function wingLocalPoint(
	side: number,
	wingLen: number,
	chord: number,
	u: number,
	y: number,
	v: number
): Vector3
	return Vector3.new(side * (u - 0.48) * wingLen, y, v * chord)
end

local function addBirdFoot(
	visuals: Instance,
	root: BasePart,
	side: number,
	hipPos: Vector3,
	kneePos: Vector3,
	anklePos: Vector3,
	thighWidth: number,
	tarsusRadius: number,
	toeLen: number,
	thighColor: Color3,
	footColor: Color3,
	clawColor: Color3,
	raptorTalons: boolean
)
	local tag = if side == -1 then "L" else "R"

	-- Feathered drumstick / thigh
	addSegmentEllipsoid(
		visuals,
		root,
		`Thigh_{tag}`,
		hipPos,
		kneePos,
		thighWidth,
		thighWidth * 1.1,
		1.25,
		thighColor
	)

	-- Scaled lower tarsus
	addSegmentEllipsoid(
		visuals,
		root,
		`Tarsus_{tag}`,
		kneePos,
		anklePos,
		tarsusRadius * 2,
		tarsusRadius * 2,
		1.2,
		footColor
	)

	-- Ankle pad
	addEllipsoid(
		visuals,
		root,
		`Ankle_{tag}`,
		Vector3.new(tarsusRadius * 2.5, tarsusRadius * 2.0, tarsusRadius * 2.5),
		CFrame.new(anklePos),
		footColor
	)

	-- 3 forward splayed toes
	local spreadAngles = { -26, 0, 26 }
	for idx, deg in spreadAngles do
		local rad = math.rad(deg * side)
		local dir = Vector3.new(math.sin(rad), -0.04, -math.cos(rad)).Unit
		local toeScale = if idx == 2 then 1.08 else 0.92
		local toeEnd = anklePos + dir * (toeLen * toeScale)
		addSegmentEllipsoid(
			visuals,
			root,
			`Toe_{tag}_{idx}`,
			anklePos,
			toeEnd,
			tarsusRadius * 1.45,
			tarsusRadius * 1.30,
			1.18,
			footColor
		)

		if raptorTalons then
			local talonMid = toeEnd + dir * (toeLen * 0.30) + Vector3.new(0, -toeLen * 0.06, 0)
			local talonTip = talonMid
				+ dir * (toeLen * 0.16)
				+ Vector3.new(0, -toeLen * 0.28, toeLen * 0.05)
			addSegmentEllipsoid(
				visuals,
				root,
				`TalonBase_{tag}_{idx}`,
				toeEnd,
				talonMid,
				tarsusRadius * 1.25,
				tarsusRadius * 1.35,
				1.22,
				clawColor,
				nil,
				0.18
			)
			addPointedCone(
				visuals,
				root,
				`TalonTip_{tag}_{idx}`,
				talonMid,
				talonTip,
				tarsusRadius * 1.05,
				tarsusRadius * 1.15,
				clawColor,
				nil,
				0.18
			)
		else
			local clawTip = toeEnd + dir * (toeLen * 0.30) + Vector3.new(0, -toeLen * 0.12, 0)
			addPointedCone(
				visuals,
				root,
				`Claw_{tag}_{idx}`,
				toeEnd,
				clawTip,
				tarsusRadius * 0.95,
				tarsusRadius * 0.95,
				clawColor,
				nil,
				0.12
			)
		end
	end

	-- Rear hallux toe + claw/talon
	local halluxEnd = anklePos + Vector3.new(0, -0.01, toeLen * 0.68)
	addSegmentEllipsoid(
		visuals,
		root,
		`Hallux_{tag}`,
		anklePos,
		halluxEnd,
		tarsusRadius * 1.5,
		tarsusRadius * 1.35,
		1.18,
		footColor
	)
	local halluxClawTip = halluxEnd
		+ Vector3.new(
			0,
			if raptorTalons then -toeLen * 0.28 else -toeLen * 0.12,
			if raptorTalons then toeLen * 0.24 else toeLen * 0.22
		)
	addPointedCone(
		visuals,
		root,
		`HalluxClaw_{tag}`,
		halluxEnd,
		halluxClawTip,
		tarsusRadius * (if raptorTalons then 1.2 else 0.95),
		tarsusRadius * (if raptorTalons then 1.3 else 0.95),
		clawColor,
		nil,
		0.16
	)
end

-- ============================================================================
-- 1. PIGEON (Columba livia)
-- ============================================================================
local function buildPigeon(model: Model, root: BasePart, visuals: Instance, def: SpeciesDef)
	local slateBody = Color3.fromRGB(122, 132, 148)
	local paleShield = Color3.fromRGB(172, 180, 192)
	local paleRump = Color3.fromRGB(194, 202, 212)
	local underwingPale = Color3.fromRGB(198, 204, 214)
	local darkSlatePrimary = Color3.fromRGB(56, 62, 72)
	local primaryTipDark = Color3.fromRGB(34, 38, 46)
	local blackBar = Color3.fromRGB(22, 24, 30)
	local headSlate = Color3.fromRGB(102, 112, 128)
	local emeraldIridescent = Color3.fromRGB(40, 168, 112)
	local magentaIridescent = Color3.fromRGB(148, 60, 138)
	local whiteCere = Color3.fromRGB(242, 240, 236)
	local charcoalBeak = Color3.fromRGB(40, 42, 48)
	local amberIris = Color3.fromRGB(246, 118, 22)
	local coralLeg = Color3.fromRGB(214, 72, 80)

	-- Plump aerodynamic slate-blue breast & tapered torso
	addEllipsoid(
		visuals,
		root,
		"TorsoCore",
		Vector3.new(1.02, 0.84, 1.38),
		CFrame.new(0, 0.04, 0.04) * CFrame.Angles(math.rad(9), 0, 0),
		slateBody
	)
	addEllipsoid(
		visuals,
		root,
		"PlumpBreast",
		Vector3.new(0.96, 0.82, 0.96),
		CFrame.new(0, 0.00, -0.32) * CFrame.Angles(math.rad(14), 0, 0),
		slateBody
	)
	addEllipsoid(
		visuals,
		root,
		"BellyContour",
		Vector3.new(0.80, 0.54, 1.04),
		CFrame.new(0, -0.15, 0.14) * CFrame.Angles(math.rad(6), 0, 0),
		Color3.fromRGB(140, 148, 162)
	)
	addEllipsoid(
		visuals,
		root,
		"PaleRump",
		Vector3.new(0.74, 0.54, 0.78),
		CFrame.new(0, 0.06, 0.56) * CFrame.Angles(math.rad(-6), 0, 0),
		paleRump
	)

	-- Neck & dual iridescent emerald-green + magenta-violet collar bands
	addSegmentEllipsoid(
		visuals,
		root,
		"NeckBase",
		Vector3.new(0, 0.12, -0.46),
		Vector3.new(0, 0.44, -0.62),
		0.58,
		0.58,
		1.28,
		headSlate
	)
	addEllipsoid(
		visuals,
		root,
		"CollarEmeraldUpper",
		Vector3.new(0.57, 0.22, 0.56),
		CFrame.new(0, 0.33, -0.57) * CFrame.Angles(math.rad(18), 0, 0),
		emeraldIridescent,
		0.22
	)
	addEllipsoid(
		visuals,
		root,
		"CollarMagentaLower",
		Vector3.new(0.63, 0.22, 0.62),
		CFrame.new(0, 0.22, -0.53) * CFrame.Angles(math.rad(16), 0, 0),
		magentaIridescent,
		0.22
	)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		addEllipsoid(
			visuals,
			root,
			`ShimmerPatch_{tag}`,
			Vector3.new(0.14, 0.24, 0.28),
			CFrame.new(side * 0.25, 0.29, -0.55) * CFrame.Angles(0, side * math.rad(18), 0),
			emeraldIridescent,
			0.24
		)
	end

	-- Smooth rounded dove/pigeon head
	addEllipsoid(
		visuals,
		root,
		"HeadSkull",
		Vector3.new(0.50, 0.48, 0.56),
		CFrame.new(0, 0.50, -0.66) * CFrame.Angles(math.rad(6), 0, 0),
		headSlate
	)
	addEllipsoid(
		visuals,
		root,
		"ForeheadCrown",
		Vector3.new(0.40, 0.34, 0.40),
		CFrame.new(0, 0.54, -0.78) * CFrame.Angles(math.rad(18), 0, 0),
		headSlate
	)

	-- Vivid orange-amber iris + black pupil + white glint
	addEyePair(
		visuals,
		root,
		0.215,
		0.52,
		-0.74,
		0.118,
		amberIris,
		Color3.fromRGB(72, 78, 90),
		1.24
	)

	-- White fleshy cere lobes + slender charcoal beak
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		addEllipsoid(
			visuals,
			root,
			`Cere_{tag}`,
			Vector3.new(0.095, 0.088, 0.13),
			CFrame.new(side * 0.044, 0.495, -0.94) * CFrame.Angles(math.rad(12), 0, 0),
			whiteCere
		)
	end
	addPointedCone(
		visuals,
		root,
		"Beak",
		Vector3.new(0, 0.47, -0.91),
		Vector3.new(0, 0.44, -1.21),
		0.13,
		0.11,
		charcoalBeak,
		nil,
		0.08
	)

	-- Fanned tail with crisp black subterminal band & pale terminal rim
	addEllipsoid(
		visuals,
		root,
		"UpperTailCovert",
		Vector3.new(0.56, 0.20, 0.52),
		CFrame.new(0, 0.07, 0.84) * CFrame.Angles(math.rad(-8), 0, 0),
		slateBody
	)
	local numTail = 7
	for i = 1, numTail do
		local t = ((i - 1) / (numTail - 1)) * 2 - 1
		local fanAngle = t * math.rad(23)
		local dir = Vector3.new(math.sin(fanAngle), -0.05, math.cos(fanAngle)).Unit
		local yStack = 0.04 + (1 - math.abs(t)) * 0.022 + (if t < 0 then 0.0015 else 0)
		local pRoot = Vector3.new(t * 0.12, yStack, 0.78)
		local pBandStart = pRoot + dir * 0.48
		local pBandEnd = pRoot + dir * 0.64
		local pTip = pRoot + dir * 0.74
		local upTilt = CFrame.Angles(0, 0, -t * math.rad(8)).UpVector

		addSegmentEllipsoid(
			visuals,
			root,
			`TailBase_{i}`,
			pRoot,
			pBandStart,
			0.22,
			0.036,
			1.18,
			slateBody,
			upTilt
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`TailBlackBand_{i}`,
			pBandStart,
			pBandEnd,
			0.23,
			0.041,
			1.24,
			blackBar,
			upTilt
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`TailTip_{i}`,
			pBandEnd,
			pTip,
			0.20,
			0.035,
			1.28,
			paleShield,
			upTilt
		)
	end

	-- Tucked coral-red legs & splayed toes (soles at y = -0.49)
	for _, side in { -1, 1 } do
		addBirdFoot(
			visuals,
			root,
			side,
			Vector3.new(side * 0.21, -0.20, 0.06),
			Vector3.new(side * 0.21, -0.34, -0.02),
			Vector3.new(side * 0.21, -0.47, -0.01),
			0.19,
			0.034,
			0.20,
			slateBody,
			coralLeg,
			charcoalBeak,
			false
		)
	end

	-- Articulated Wings: pale-gray shield, TWO crisp black wing-bars, splayed dark-slate primaries
	local leftWing, rightWing = createBirdWingRoots(model, root, def)
	local wingLen = def.visual.wingSpan / 2
	local chord = 1.10

	for _, side in { -1, 1 } do
		local wing = if side == -1 then leftWing else rightWing
		local tag = if side == -1 then "L" else "R"

		-- Pale-gray upper wing shield & leading edge propatagium
		addSegmentEllipsoid(
			visuals,
			wing,
			`WingLeadingInner_{tag}`,
			wingLocalPoint(side, wingLen, chord, -0.05, 0.01, -0.16),
			wingLocalPoint(side, wingLen, chord, 0.44, 0.015, -0.30),
			0.28,
			0.11,
			1.18,
			paleShield
		)
		addSegmentEllipsoid(
			visuals,
			wing,
			`WingLeadingOuter_{tag}`,
			wingLocalPoint(side, wingLen, chord, 0.42, 0.012, -0.30),
			wingLocalPoint(side, wingLen, chord, 0.74, 0.008, -0.18),
			0.20,
			0.085,
			1.16,
			darkSlatePrimary
		)
		addSegmentEllipsoid(
			visuals,
			wing,
			`WingCovertShield_{tag}`,
			wingLocalPoint(side, wingLen, chord, -0.04, 0.022, -0.02),
			wingLocalPoint(side, wingLen, chord, 0.54, 0.018, 0.02),
			0.54,
			0.095,
			1.16,
			paleShield
		)
		addSegmentEllipsoid(
			visuals,
			wing,
			`UnderwingLining_{tag}`,
			wingLocalPoint(side, wingLen, chord, 0.00, -0.018, -0.03),
			wingLocalPoint(side, wingLen, chord, 0.52, -0.015, 0.02),
			0.48,
			0.065,
			1.12,
			underwingPale
		)

		-- TWO crisp black wing-bars across the pale-gray wing shield
		addSegmentEllipsoid(
			visuals,
			wing,
			`BlackWingBarInner_{tag}`,
			wingLocalPoint(side, wingLen, chord, 0.08, 0.052, -0.06),
			wingLocalPoint(side, wingLen, chord, 0.34, 0.048, 0.18),
			0.105,
			0.048,
			1.14,
			blackBar
		)
		addSegmentEllipsoid(
			visuals,
			wing,
			`BlackWingBarOuter_{tag}`,
			wingLocalPoint(side, wingLen, chord, 0.24, 0.048, -0.11),
			wingLocalPoint(side, wingLen, chord, 0.50, 0.044, 0.15),
			0.105,
			0.048,
			1.14,
			blackBar
		)

		-- 6 layered secondary flight feathers
		for s = 1, 6 do
			local frac = (s - 1) / 5
			local u0 = 0.04 + frac * 0.42
			local u1 = u0 + 0.04
			local yOff = 0.008 - frac * 0.004
			addSegmentEllipsoid(
				visuals,
				wing,
				`Secondary_{tag}_{s}`,
				wingLocalPoint(side, wingLen, chord, u0, yOff, -0.04),
				wingLocalPoint(side, wingLen, chord, u1, yOff - 0.005, 0.44 - frac * 0.04),
				0.20,
				0.036,
				1.15,
				if s >= 5 then darkSlatePrimary else paleShield
			)
		end

		-- 6 dark-slate splayed primary flight feathers
		for p = 1, 6 do
			local pf = (p - 1) / 5
			local uRoot = 0.50 + pf * 0.14
			local vRoot = -0.12 - pf * 0.03
			local uTip = 0.68 + math.sin(pf * math.pi * 0.58) * 0.35
			local vTip = 0.40 - pf * 0.34
			local yTip = 0.01 + pf * 0.045
			local p0 = wingLocalPoint(side, wingLen, chord, uRoot, 0.006, vRoot)
			local pMid = wingLocalPoint(
				side,
				wingLen,
				chord,
				(uRoot + uTip) * 0.52,
				yTip * 0.45,
				(vRoot + vTip) * 0.52
			)
			local p1 = wingLocalPoint(side, wingLen, chord, uTip, yTip, vTip)
			addSegmentEllipsoid(
				visuals,
				wing,
				`PrimaryBase_{tag}_{p}`,
				p0,
				pMid,
				0.155 - pf * 0.025,
				0.034,
				1.20,
				darkSlatePrimary
			)
			addSegmentEllipsoid(
				visuals,
				wing,
				`PrimaryTip_{tag}_{p}`,
				pMid,
				p1,
				0.125 - pf * 0.025,
				0.028,
				1.22,
				primaryTipDark
			)
		end
	end
end

-- ============================================================================
-- 2. CROW (Corvus brachyrhynchos)
-- ============================================================================
local function buildCrow(model: Model, root: BasePart, visuals: Instance, def: SpeciesDef)
	local midnightBlack = Color3.fromRGB(20, 22, 28)
	local glossySheen = Color3.fromRGB(36, 42, 64)
	local violetCovert = Color3.fromRGB(42, 46, 72)
	local billBlack = Color3.fromRGB(30, 32, 38)
	local bristleDark = Color3.fromRGB(14, 15, 18)
	local legScaleDark = Color3.fromRGB(26, 28, 34)
	local corvidIris = Color3.fromRGB(44, 34, 32)

	-- Sleek glossy corvid torso & iridescent blue-violet mantle sheen
	addEllipsoid(
		visuals,
		root,
		"TorsoCore",
		Vector3.new(1.08, 0.90, 1.68),
		CFrame.new(0, 0.06, 0.06) * CFrame.Angles(math.rad(8), 0, 0),
		midnightBlack,
		0.05
	)
	addEllipsoid(
		visuals,
		root,
		"BreastContour",
		Vector3.new(1.00, 0.84, 1.12),
		CFrame.new(0, 0.04, -0.38) * CFrame.Angles(math.rad(13), 0, 0),
		midnightBlack,
		0.06
	)
	addEllipsoid(
		visuals,
		root,
		"IridescentMantle",
		Vector3.new(0.98, 0.56, 1.38),
		CFrame.new(0, 0.24, 0.00) * CFrame.Angles(math.rad(6), 0, 0),
		glossySheen,
		0.10
	)
	addEllipsoid(
		visuals,
		root,
		"TailRump",
		Vector3.new(0.76, 0.56, 0.88),
		CFrame.new(0, 0.06, 0.78) * CFrame.Angles(math.rad(-5), 0, 0),
		midnightBlack,
		0.05
	)

	-- Muscular neck + shaggy corvid throat hackles
	addSegmentEllipsoid(
		visuals,
		root,
		"Neck",
		Vector3.new(0, 0.16, -0.56),
		Vector3.new(0, 0.48, -0.78),
		0.64,
		0.64,
		1.30,
		midnightBlack,
		nil,
		0.06
	)
	for i = -1, 1 do
		addPointedCone(
			visuals,
			root,
			`ThroatHackle_{i + 2}`,
			Vector3.new(i * 0.11, 0.34, -0.86),
			Vector3.new(i * 0.13, 0.17, -0.78),
			0.14,
			0.10,
			glossySheen,
			nil,
			0.08
		)
	end

	-- Flat-crowned intelligent corvid head
	addEllipsoid(
		visuals,
		root,
		"HeadSkull",
		Vector3.new(0.60, 0.52, 0.74),
		CFrame.new(0, 0.54, -0.84) * CFrame.Angles(math.rad(4), 0, 0),
		midnightBlack,
		0.07
	)
	addEllipsoid(
		visuals,
		root,
		"FlatCrown",
		Vector3.new(0.50, 0.28, 0.62),
		CFrame.new(0, 0.66, -0.86) * CFrame.Angles(math.rad(5), 0, 0),
		glossySheen,
		0.10
	)

	-- Alert dark eyes with specular glint
	addEyePair(visuals, root, 0.245, 0.57, -0.96, 0.125, corvidIris, bristleDark, 1.22)

	-- Stout slightly arched black bill + nasal bristle ridge
	addSegmentEllipsoid(
		visuals,
		root,
		"BillCulmenArch",
		Vector3.new(0, 0.55, -1.12),
		Vector3.new(0, 0.51, -1.44),
		0.22,
		0.18,
		1.16,
		billBlack,
		nil,
		0.09
	)
	addPointedCone(
		visuals,
		root,
		"BillUpperTip",
		Vector3.new(0, 0.51, -1.36),
		Vector3.new(0, 0.43, -1.70),
		0.19,
		0.15,
		billBlack,
		nil,
		0.10
	)
	addPointedCone(
		visuals,
		root,
		"BillLower",
		Vector3.new(0, 0.46, -1.14),
		Vector3.new(0, 0.44, -1.64),
		0.17,
		0.11,
		billBlack,
		nil,
		0.08
	)

	-- Nasal bristle ridge sweeping over base of upper mandible
	addSegmentEllipsoid(
		visuals,
		root,
		"NasalBristleRidge",
		Vector3.new(0, 0.58, -1.10),
		Vector3.new(0, 0.55, -1.34),
		0.23,
		0.09,
		1.15,
		bristleDark
	)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		for b = 1, 3 do
			addSegmentEllipsoid(
				visuals,
				root,
				`NasalBristle_{tag}_{b}`,
				Vector3.new(side * 0.08, 0.56 - b * 0.02, -1.12),
				Vector3.new(side * 0.105, 0.53 - b * 0.022, -1.34 - b * 0.02),
				0.022,
				0.018,
				1.1,
				bristleDark
			)
		end
	end

	-- Wedge-shaped fanned tail feathers (graduated central rectrices longest)
	addEllipsoid(
		visuals,
		root,
		"UpperTailCoverts",
		Vector3.new(0.62, 0.24, 0.66),
		CFrame.new(0, 0.08, 1.02) * CFrame.Angles(math.rad(-6), 0, 0),
		glossySheen,
		0.09
	)
	local numTail = 7
	for i = 1, numTail do
		local t = ((i - 1) / (numTail - 1)) * 2 - 1
		local fanAngle = t * math.rad(20)
		local dir = Vector3.new(math.sin(fanAngle), -0.04, math.cos(fanAngle)).Unit
		-- Graduated wedge shape: central feathers noticeably longer than outer feathers
		local featherLen = 1.04 - math.abs(t) * 0.24
		local yStack = 0.05 + (1 - math.abs(t)) * 0.026 + (if t < 0 then 0.0015 else 0)
		local pRoot = Vector3.new(t * 0.14, yStack, 0.96)
		local pTip = pRoot + dir * featherLen
		local upTilt = CFrame.Angles(0, 0, -t * math.rad(7)).UpVector

		addSegmentEllipsoid(
			visuals,
			root,
			`TailRectrix_{i}`,
			pRoot,
			pTip,
			0.25,
			0.040,
			1.14,
			if i % 2 == 0 then glossySheen else midnightBlack,
			upTilt,
			0.08
		)
	end

	-- Dark scaled legs & gripping talons (soles at y = -0.59)
	for _, side in { -1, 1 } do
		addBirdFoot(
			visuals,
			root,
			side,
			Vector3.new(side * 0.24, -0.22, 0.08),
			Vector3.new(side * 0.24, -0.40, -0.02),
			Vector3.new(side * 0.24, -0.57, -0.02),
			0.22,
			0.040,
			0.25,
			midnightBlack,
			legScaleDark,
			bristleDark,
			false
		)
	end

	-- Articulated Corvid Wings: blue-violet metallic sheen + fingered primary tips
	local leftWing, rightWing = createBirdWingRoots(model, root, def)
	local wingLen = def.visual.wingSpan / 2
	local chord = 1.34

	for _, side in { -1, 1 } do
		local wing = if side == -1 then leftWing else rightWing
		local tag = if side == -1 then "L" else "R"

		addSegmentEllipsoid(
			visuals,
			wing,
			`WingLeadingInner_{tag}`,
			wingLocalPoint(side, wingLen, chord, -0.05, 0.012, -0.18),
			wingLocalPoint(side, wingLen, chord, 0.45, 0.016, -0.31),
			0.32,
			0.12,
			1.18,
			midnightBlack,
			nil,
			0.06
		)
		addSegmentEllipsoid(
			visuals,
			wing,
			`WingLeadingOuter_{tag}`,
			wingLocalPoint(side, wingLen, chord, 0.43, 0.012, -0.31),
			wingLocalPoint(side, wingLen, chord, 0.72, 0.008, -0.20),
			0.24,
			0.09,
			1.16,
			midnightBlack,
			nil,
			0.06
		)
		addSegmentEllipsoid(
			visuals,
			wing,
			`CovertSheenPlate_{tag}`,
			wingLocalPoint(side, wingLen, chord, -0.04, 0.026, -0.04),
			wingLocalPoint(side, wingLen, chord, 0.56, 0.022, 0.00),
			0.58,
			0.10,
			1.16,
			violetCovert,
			nil,
			0.11
		)
		addSegmentEllipsoid(
			visuals,
			wing,
			`UnderwingCovert_{tag}`,
			wingLocalPoint(side, wingLen, chord, 0.00, -0.018, -0.02),
			wingLocalPoint(side, wingLen, chord, 0.54, -0.015, 0.02),
			0.52,
			0.07,
			1.12,
			midnightBlack,
			nil,
			0.04
		)

		-- 6 layered secondary flight feathers
		for s = 1, 6 do
			local frac = (s - 1) / 5
			local u0 = 0.04 + frac * 0.44
			local yOff = 0.008 - frac * 0.004
			addSegmentEllipsoid(
				visuals,
				wing,
				`Secondary_{tag}_{s}`,
				wingLocalPoint(side, wingLen, chord, u0, yOff, -0.04),
				wingLocalPoint(side, wingLen, chord, u0 + 0.03, yOff - 0.005, 0.46 - frac * 0.04),
				0.24,
				0.038,
				1.15,
				if s % 2 == 0 then glossySheen else midnightBlack,
				nil,
				0.07
			)
		end

		-- 6 fingered corvid primary flight feathers with distinct wingtip slotting
		for p = 1, 6 do
			local pf = (p - 1) / 5
			local uRoot = 0.52 + pf * 0.14
			local vRoot = -0.10 - pf * 0.025
			local uTip = if p == 1
				then 0.72
				elseif p == 2 then 0.84
				elseif p == 3 then 0.95
				elseif p == 4 then 1.02
				elseif p == 5 then 1.00
				else 0.91
			local vTip = 0.42 - pf * 0.56
			local yTip = 0.015 + pf * 0.055
			addSegmentEllipsoid(
				visuals,
				wing,
				`Primary_{tag}_{p}`,
				wingLocalPoint(side, wingLen, chord, uRoot, 0.006, vRoot),
				wingLocalPoint(side, wingLen, chord, uTip, yTip, vTip),
				0.165 - pf * 0.038,
				0.034,
				1.14,
				midnightBlack,
				nil,
				0.07
			)
		end
	end
end

-- ============================================================================
-- 3. RED-TAILED HAWK (Buteo jamaicensis)
-- ============================================================================
local function buildHawk(model: Model, root: BasePart, visuals: Instance, def: SpeciesDef)
	local umberBack = Color3.fromRGB(104, 66, 40)
	local tawnyMottle = Color3.fromRGB(146, 100, 60)
	local creamBreast = Color3.fromRGB(236, 222, 194)
	local underwingCream = Color3.fromRGB(230, 214, 186)
	local bellyStreakDark = Color3.fromRGB(74, 44, 28)
	local patagialDark = Color3.fromRGB(38, 24, 18)
	local rustRedTail = Color3.fromRGB(184, 70, 36)
	local tailSubBand = Color3.fromRGB(40, 24, 18)
	local tailTipBuff = Color3.fromRGB(232, 216, 190)
	local crownBrown = Color3.fromRGB(88, 54, 34)
	local browDark = Color3.fromRGB(68, 42, 26)
	local goldenEye = Color3.fromRGB(244, 180, 32)
	local yellowCereFoot = Color3.fromRGB(238, 194, 40)
	local hornBeakBase = Color3.fromRGB(82, 86, 94)
	local blackHookTalon = Color3.fromRGB(16, 16, 20)

	-- Powerful broad-chested raptor torso: umber back + warm cream breast
	addEllipsoid(
		visuals,
		root,
		"DorsalMantle",
		Vector3.new(1.50, 1.04, 2.22),
		CFrame.new(0, 0.18, 0.04) * CFrame.Angles(math.rad(8), 0, 0),
		umberBack
	)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		addEllipsoid(
			visuals,
			root,
			`ScapularCape_{tag}`,
			Vector3.new(0.62, 0.56, 1.32),
			CFrame.new(side * 0.52, 0.28, -0.14)
				* CFrame.Angles(math.rad(8), 0, side * math.rad(-14)),
			tawnyMottle
		)
	end
	addEllipsoid(
		visuals,
		root,
		"BroadCreamBreast",
		Vector3.new(1.42, 1.10, 1.48),
		CFrame.new(0, 0.02, -0.48) * CFrame.Angles(math.rad(14), 0, 0),
		creamBreast
	)
	addEllipsoid(
		visuals,
		root,
		"CreamUnderbelly",
		Vector3.new(1.24, 0.88, 1.62),
		CFrame.new(0, -0.18, 0.16) * CFrame.Angles(math.rad(5), 0, 0),
		creamBreast
	)

	-- Diagnostic Red-Tailed Hawk dark belly-band streaks across mid-lower breast/belly
	local streakOffsets = { -0.46, -0.31, -0.16, 0.0, 0.16, 0.31, 0.46 }
	for idx, sx in streakOffsets do
		local curveY = -0.34 + (sx * sx) * 0.62
		local zMid = 0.04 + math.abs(sx) * 0.18
		addSegmentEllipsoid(
			visuals,
			root,
			`BellyBandStreak_{idx}`,
			Vector3.new(sx * 0.96, curveY + 0.08, zMid - 0.18),
			Vector3.new(sx * 1.02, curveY - 0.08, zMid + 0.18),
			0.082,
			0.075,
			1.10,
			bellyStreakDark
		)
	end

	-- Tapered rump & tail coverts
	addEllipsoid(
		visuals,
		root,
		"UpperRump",
		Vector3.new(1.04, 0.72, 1.06),
		CFrame.new(0, 0.12, 1.04) * CFrame.Angles(math.rad(-6), 0, 0),
		umberBack
	)
	addEllipsoid(
		visuals,
		root,
		"UnderTailCovert",
		Vector3.new(0.84, 0.50, 0.94),
		CFrame.new(0, -0.10, 0.98) * CFrame.Angles(math.rad(12), 0, 0),
		creamBreast
	)

	-- Powerful raptor neck + cream throat bib
	addSegmentEllipsoid(
		visuals,
		root,
		"RaptorNeck",
		Vector3.new(0, 0.24, -0.78),
		Vector3.new(0, 0.66, -1.08),
		0.88,
		0.86,
		1.28,
		crownBrown
	)
	addEllipsoid(
		visuals,
		root,
		"CreamThroatBib",
		Vector3.new(0.58, 0.52, 0.54),
		CFrame.new(0, 0.48, -1.16) * CFrame.Angles(math.rad(22), 0, 0),
		creamBreast
	)

	-- Broad flat-crowned raptor head
	addEllipsoid(
		visuals,
		root,
		"RaptorSkull",
		Vector3.new(0.82, 0.70, 0.94),
		CFrame.new(0, 0.72, -1.14) * CFrame.Angles(math.rad(4), 0, 0),
		crownBrown
	)
	addEllipsoid(
		visuals,
		root,
		"FlatRaptorCrown",
		Vector3.new(0.72, 0.34, 0.82),
		CFrame.new(0, 0.90, -1.16) * CFrame.Angles(math.rad(6), 0, 0),
		umberBack
	)

	-- Fierce overhanging supraorbital brow ridges + piercing golden-amber eyes
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		addSegmentEllipsoid(
			visuals,
			root,
			`SupraorbitalBrow_{tag}`,
			Vector3.new(side * 0.24, 0.85, -1.46),
			Vector3.new(side * 0.38, 0.82, -1.10),
			0.16,
			0.095,
			1.12,
			browDark,
			CFrame.Angles(0, 0, side * math.rad(-22)).UpVector
		)
	end
	addEyePair(visuals, root, 0.32, 0.74, -1.28, 0.165, goldenEye, browDark, 1.25)

	-- Bright yellow cere + gape + sharp hooked black-tipped raptor beak
	addEllipsoid(
		visuals,
		root,
		"YellowCere",
		Vector3.new(0.30, 0.24, 0.24),
		CFrame.new(0, 0.73, -1.56) * CFrame.Angles(math.rad(14), 0, 0),
		yellowCereFoot
	)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		addEllipsoid(
			visuals,
			root,
			`YellowGape_{tag}`,
			Vector3.new(0.08, 0.07, 0.18),
			CFrame.new(side * 0.14, 0.65, -1.54),
			yellowCereFoot
		)
	end
	addSegmentEllipsoid(
		visuals,
		root,
		"BeakBridgeHorn",
		Vector3.new(0, 0.72, -1.58),
		Vector3.new(0, 0.67, -1.86),
		0.24,
		0.21,
		1.16,
		hornBeakBase,
		nil,
		0.10
	)
	addPointedCone(
		visuals,
		root,
		"BeakHookBlack",
		Vector3.new(0, 0.69, -1.80),
		Vector3.new(0, 0.45, -1.94),
		0.19,
		0.20,
		blackHookTalon,
		Vector3.new(0, 0, -1),
		0.18
	)
	addPointedCone(
		visuals,
		root,
		"LowerMandible",
		Vector3.new(0, 0.61, -1.56),
		Vector3.new(0, 0.58, -1.82),
		0.19,
		0.12,
		hornBeakBase,
		nil,
		0.08
	)

	-- Iconic RUST-RED fanned tail feathers (9 broad Buteo rectrices + dark subterminal bar + buff rim)
	addEllipsoid(
		visuals,
		root,
		"TailBaseCoverts",
		Vector3.new(0.86, 0.30, 0.74),
		CFrame.new(0, 0.14, 1.30) * CFrame.Angles(math.rad(-6), 0, 0),
		umberBack
	)
	local numTail = 9
	for i = 1, numTail do
		local t = ((i - 1) / (numTail - 1)) * 2 - 1
		local fanAngle = t * math.rad(27)
		local dir = Vector3.new(math.sin(fanAngle), -0.04, math.cos(fanAngle)).Unit
		local totalLen = 1.36 - (t * t) * 0.10
		local yStack = 0.09 + (1 - math.abs(t)) * 0.032 + (if t < 0 then 0.0018 else 0)
		local pRoot = Vector3.new(t * 0.18, yStack, 1.24)
		local pSubStart = pRoot + dir * (totalLen * 0.80)
		local pSubEnd = pRoot + dir * (totalLen * 0.91)
		local pTip = pRoot + dir * totalLen
		local upTilt = CFrame.Angles(0, 0, -t * math.rad(8)).UpVector

		addSegmentEllipsoid(
			visuals,
			root,
			`RustTailVane_{i}`,
			pRoot,
			pSubStart,
			0.34,
			0.048,
			1.14,
			rustRedTail,
			upTilt
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`RustTailSubBand_{i}`,
			pSubStart,
			pSubEnd,
			0.35,
			0.053,
			1.24,
			tailSubBand,
			upTilt
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`RustTailBuffTip_{i}`,
			pSubEnd,
			pTip,
			0.31,
			0.046,
			1.28,
			tailTipBuff,
			upTilt
		)
	end

	-- Feathered thighs ("flags"), yellow feet & curved black talons (ground at y = -0.79)
	for _, side in { -1, 1 } do
		addBirdFoot(
			visuals,
			root,
			side,
			Vector3.new(side * 0.36, -0.24, 0.10),
			Vector3.new(side * 0.36, -0.52, -0.02),
			Vector3.new(side * 0.36, -0.74, -0.04),
			0.34,
			0.056,
			0.34,
			creamBreast,
			yellowCereFoot,
			blackHookTalon,
			true
		)
	end

	-- High-Aspect Soaring Wings: dark patagial bars, pale underwing lining, 5 splayed black-tipped finger primaries
	local leftWing, rightWing = createBirdWingRoots(model, root, def)
	local wingLen = def.visual.wingSpan / 2
	local chord = 1.92

	for _, side in { -1, 1 } do
		local wing = if side == -1 then leftWing else rightWing
		local tag = if side == -1 then "L" else "R"

		-- Dark chocolate-black leading patagial bar (diagnostic Red-Tailed Hawk field mark!)
		addSegmentEllipsoid(
			visuals,
			wing,
			`DarkPatagialBar_{tag}`,
			wingLocalPoint(side, wingLen, chord, -0.02, -0.004, -0.24),
			wingLocalPoint(side, wingLen, chord, 0.46, -0.002, -0.34),
			0.26,
			0.145,
			1.16,
			patagialDark
		)
		addSegmentEllipsoid(
			visuals,
			wing,
			`OuterCarpalLeading_{tag}`,
			wingLocalPoint(side, wingLen, chord, 0.44, 0.010, -0.34),
			wingLocalPoint(side, wingLen, chord, 0.68, 0.012, -0.24),
			0.24,
			0.11,
			1.15,
			umberBack
		)

		-- Umber & tawny dorsal wing coverts
		addSegmentEllipsoid(
			visuals,
			wing,
			`DorsalCovertsUmber_{tag}`,
			wingLocalPoint(side, wingLen, chord, -0.04, 0.036, -0.08),
			wingLocalPoint(side, wingLen, chord, 0.56, 0.028, -0.04),
			0.78,
			0.125,
			1.16,
			umberBack
		)
		addSegmentEllipsoid(
			visuals,
			wing,
			`MedianCovertsTawny_{tag}`,
			wingLocalPoint(side, wingLen, chord, 0.04, 0.056, 0.02),
			wingLocalPoint(side, wingLen, chord, 0.50, 0.046, 0.06),
			0.44,
			0.082,
			1.12,
			tawnyMottle
		)

		-- Pale cream underwing lining
		addSegmentEllipsoid(
			visuals,
			wing,
			`PaleUnderwingLining_{tag}`,
			wingLocalPoint(side, wingLen, chord, -0.02, -0.032, -0.05),
			wingLocalPoint(side, wingLen, chord, 0.56, -0.026, 0.00),
			0.76,
			0.090,
			1.14,
			underwingCream
		)

		-- 7 broad barred secondary flight feathers with dark trailing edge
		for s = 1, 7 do
			local frac = (s - 1) / 6
			local u0 = 0.03 + frac * 0.45
			local yOff = 0.012 - frac * 0.005
			local pStart = wingLocalPoint(side, wingLen, chord, u0, yOff, -0.04)
			local pDarkStart =
				wingLocalPoint(side, wingLen, chord, u0 + 0.015, yOff - 0.004, 0.34 - frac * 0.03)
			local pEnd =
				wingLocalPoint(side, wingLen, chord, u0 + 0.022, yOff - 0.006, 0.48 - frac * 0.035)
			addSegmentEllipsoid(
				visuals,
				wing,
				`SecondaryVane_{tag}_{s}`,
				pStart,
				pDarkStart,
				0.30,
				0.046,
				1.16,
				if s % 2 == 0 then tawnyMottle else umberBack
			)
			addSegmentEllipsoid(
				visuals,
				wing,
				`SecondaryTrailingTip_{tag}_{s}`,
				pDarkStart,
				pEnd,
				0.28,
				0.044,
				1.24,
				tailSubBand
			)
		end

		-- 2 inner transitional primaries bridging secondaries to fingered outer hand
		for ip = 1, 2 do
			local u0 = 0.50 + (ip - 1) * 0.06
			local pStart = wingLocalPoint(side, wingLen, chord, u0, 0.008, -0.08)
			local pMid = wingLocalPoint(side, wingLen, chord, u0 + 0.12, 0.014, 0.24 - ip * 0.04)
			local pEnd = wingLocalPoint(side, wingLen, chord, u0 + 0.18, 0.020, 0.40 - ip * 0.05)
			addSegmentEllipsoid(
				visuals,
				wing,
				`InnerPrimaryBase_{tag}_{ip}`,
				pStart,
				pMid,
				0.26,
				0.042,
				1.16,
				tawnyMottle
			)
			addSegmentEllipsoid(
				visuals,
				wing,
				`InnerPrimaryTip_{tag}_{ip}`,
				pMid,
				pEnd,
				0.22,
				0.038,
				1.22,
				blackHookTalon
			)
		end

		-- 5 SPLAYED SLOTTED BLACK-TIPPED FINGER PRIMARIES at each wingtip!
		local fingerSpecs = {
			{ uR = 0.64, vR = -0.22, uT = 0.89, vT = -0.25, yT = 0.10, w = 0.145 },
			{ uR = 0.63, vR = -0.18, uT = 0.99, vT = -0.10, yT = 0.12, w = 0.155 },
			{ uR = 0.62, vR = -0.14, uT = 1.04, vT = 0.06, yT = 0.11, w = 0.160 },
			{ uR = 0.60, vR = -0.10, uT = 0.98, vT = 0.22, yT = 0.08, w = 0.155 },
			{ uR = 0.58, vR = -0.06, uT = 0.88, vT = 0.35, yT = 0.05, w = 0.150 },
		}
		for f, spec in fingerSpecs do
			local pRoot = wingLocalPoint(side, wingLen, chord, spec.uR, 0.010, spec.vR)
			local pTip = wingLocalPoint(side, wingLen, chord, spec.uT, spec.yT, spec.vT)
			local pBlackBreak = pRoot:Lerp(pTip, 0.64)
			addSegmentEllipsoid(
				visuals,
				wing,
				`FingerPrimaryVane_{tag}_{f}`,
				pRoot,
				pBlackBreak,
				spec.w,
				0.038,
				1.14,
				tawnyMottle
			)
			addSegmentEllipsoid(
				visuals,
				wing,
				`FingerPrimaryBlackTip_{tag}_{f}`,
				pBlackBreak,
				pTip,
				spec.w * 0.78,
				0.034,
				1.18,
				blackHookTalon
			)
		end
	end
end

-- ============================================================================
-- 4. GRAY SQUIRREL (Sciurus carolinensis)
-- ============================================================================
local function buildSquirrel(root: BasePart, visuals: Instance)
	local russetGray = Color3.fromRGB(136, 116, 100)
	local russetFlank = Color3.fromRGB(160, 114, 78)
	local dorsalGrizzle = Color3.fromRGB(116, 98, 86)
	local creamBelly = Color3.fromRGB(236, 226, 210)
	local innerEarPink = Color3.fromRGB(196, 146, 138)
	local noseDark = Color3.fromRGB(56, 40, 42)
	local darkEye = Color3.fromRGB(18, 14, 14)
	local clawDark = Color3.fromRGB(36, 32, 32)
	local plumeCore = Color3.fromRGB(132, 110, 92)
	local plumeFrost = Color3.fromRGB(214, 204, 192)

	-- Agile arched russet-gray torso + soft cream belly
	addEllipsoid(
		visuals,
		root,
		"ChestShoulders",
		Vector3.new(0.72, 0.64, 0.80),
		CFrame.new(0, -0.02, -0.44) * CFrame.Angles(math.rad(-10), 0, 0),
		russetGray
	)
	addEllipsoid(
		visuals,
		root,
		"ArchedMidTorso",
		Vector3.new(0.78, 0.74, 0.96),
		CFrame.new(0, 0.10, 0.02),
		dorsalGrizzle
	)
	addEllipsoid(
		visuals,
		root,
		"RoundedRump",
		Vector3.new(0.82, 0.74, 0.82),
		CFrame.new(0, 0.05, 0.50) * CFrame.Angles(math.rad(12), 0, 0),
		russetGray
	)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		addEllipsoid(
			visuals,
			root,
			`RussetFlank_{tag}`,
			Vector3.new(0.24, 0.48, 1.08),
			CFrame.new(side * 0.31, -0.01, 0.02),
			russetFlank
		)
	end
	addEllipsoid(
		visuals,
		root,
		"SoftCreamBelly",
		Vector3.new(0.60, 0.48, 1.32),
		CFrame.new(0, -0.14, -0.02),
		creamBelly
	)

	-- Neck & sculpted head with chubby cheeks, twitchy nose & whisker accents
	addSegmentEllipsoid(
		visuals,
		root,
		"Neck",
		Vector3.new(0, 0.06, -0.66),
		Vector3.new(0, 0.28, -0.88),
		0.52,
		0.52,
		1.30,
		russetGray
	)
	addEllipsoid(
		visuals,
		root,
		"CreamThroat",
		Vector3.new(0.40, 0.36, 0.46),
		CFrame.new(0, 0.10, -0.84) * CFrame.Angles(math.rad(28), 0, 0),
		creamBelly
	)
	addEllipsoid(
		visuals,
		root,
		"HeadSkull",
		Vector3.new(0.58, 0.52, 0.68),
		CFrame.new(0, 0.34, -0.94) * CFrame.Angles(math.rad(-4), 0, 0),
		russetGray
	)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		addEllipsoid(
			visuals,
			root,
			`CheekPouch_{tag}`,
			Vector3.new(0.24, 0.26, 0.34),
			CFrame.new(side * 0.20, 0.26, -1.04),
			russetFlank
		)
	end
	addEllipsoid(
		visuals,
		root,
		"MuzzleUpper",
		Vector3.new(0.34, 0.28, 0.38),
		CFrame.new(0, 0.28, -1.22) * CFrame.Angles(math.rad(-8), 0, 0),
		russetFlank
	)
	addEllipsoid(
		visuals,
		root,
		"MuzzleCreamChin",
		Vector3.new(0.28, 0.20, 0.32),
		CFrame.new(0, 0.21, -1.18),
		creamBelly
	)
	addEllipsoid(
		visuals,
		root,
		"TwitchyNose",
		Vector3.new(0.11, 0.095, 0.10),
		CFrame.new(0, 0.29, -1.40),
		noseDark,
		0.16
	)

	-- Glossy dark eyes with pale cream eye-rings & bright highlight
	addEyePair(visuals, root, 0.24, 0.37, -1.04, 0.135, darkEye, creamBelly, 1.28)

	-- Upright tufted ears + 6 fine whiskers
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		local earCF = CFrame.new(side * 0.20, 0.62, -0.84)
			* CFrame.Angles(math.rad(-8), side * math.rad(-18), side * math.rad(-12))
		addEllipsoid(
			visuals,
			root,
			`EarOuter_{tag}`,
			Vector3.new(0.16, 0.30, 0.11),
			earCF,
			russetFlank
		)
		addEllipsoid(
			visuals,
			root,
			`EarInner_{tag}`,
			Vector3.new(0.10, 0.21, 0.09),
			earCF * CFrame.new(0, -0.01, -0.025),
			innerEarPink
		)
		addPointedCone(
			visuals,
			root,
			`EarTuft_{tag}`,
			Vector3.new(side * 0.22, 0.72, -0.83),
			Vector3.new(side * 0.25, 0.85, -0.80),
			0.075,
			0.065,
			plumeFrost
		)

		for w = 1, 3 do
			local wy = 0.29 - (w - 2) * 0.035
			addSegmentEllipsoid(
				visuals,
				root,
				`Whisker_{tag}_{w}`,
				Vector3.new(side * 0.12, wy, -1.28),
				Vector3.new(side * 0.42, wy + (2 - w) * 0.03, -1.22 + w * 0.04),
				0.016,
				0.016,
				1.05,
				plumeFrost
			)
		end
	end

	-- Muscular hind haunches + 4 paws with tiny claws (ground plane at y = -0.50)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"

		-- Muscular hind haunch -> hock -> elongated hind paw + 4 clawed digits
		addEllipsoid(
			visuals,
			root,
			`HindHaunch_{tag}`,
			Vector3.new(0.30, 0.52, 0.54),
			CFrame.new(side * 0.35, -0.06, 0.44) * CFrame.Angles(math.rad(20), 0, 0),
			russetFlank
		)
		local hock = Vector3.new(side * 0.36, -0.34, 0.56)
		local ankle = Vector3.new(side * 0.36, -0.45, 0.44)
		addSegmentEllipsoid(
			visuals,
			root,
			`HindShin_{tag}`,
			Vector3.new(side * 0.35, -0.18, 0.42),
			hock,
			0.18,
			0.20,
			1.24,
			russetGray
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`HindFoot_{tag}`,
			hock,
			Vector3.new(side * 0.36, -0.46, 0.20),
			0.19,
			0.095,
			1.12,
			russetFlank
		)
		for t = 1, 4 do
			local tx = side * 0.36 + (t - 2.5) * 0.042
			local toeStart = Vector3.new(tx, -0.46, 0.22)
			local toeEnd = Vector3.new(tx, -0.475, 0.09)
			addSegmentEllipsoid(
				visuals,
				root,
				`HindToe_{tag}_{t}`,
				toeStart,
				toeEnd,
				0.038,
				0.038,
				1.15,
				russetFlank
			)
			addPointedCone(
				visuals,
				root,
				`HindClaw_{tag}_{t}`,
				toeEnd,
				toeEnd + Vector3.new(0, -0.02, -0.055),
				0.024,
				0.026,
				clawDark
			)
		end

		-- Agile forelimbs + forepaws with tiny claws
		local shoulder = Vector3.new(side * 0.26, -0.10, -0.48)
		local elbow = Vector3.new(side * 0.28, -0.28, -0.44)
		local wrist = Vector3.new(side * 0.27, -0.45, -0.56)
		addSegmentEllipsoid(
			visuals,
			root,
			`UpperArm_{tag}`,
			shoulder,
			elbow,
			0.18,
			0.20,
			1.25,
			russetGray
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`Forearm_{tag}`,
			elbow,
			wrist,
			0.14,
			0.15,
			1.25,
			russetFlank
		)
		addEllipsoid(
			visuals,
			root,
			`ForePaw_{tag}`,
			Vector3.new(0.16, 0.085, 0.18),
			CFrame.new(side * 0.27, -0.46, -0.60),
			russetFlank
		)
		for t = 1, 4 do
			local tx = side * 0.27 + (t - 2.5) * 0.036
			local toeStart = Vector3.new(tx, -0.465, -0.66)
			local toeEnd = Vector3.new(tx, -0.48, -0.76)
			addSegmentEllipsoid(
				visuals,
				root,
				`ForeToe_{tag}_{t}`,
				toeStart,
				toeEnd,
				0.034,
				0.034,
				1.15,
				russetFlank
			)
			addPointedCone(
				visuals,
				root,
				`ForeClaw_{tag}_{t}`,
				toeEnd,
				toeEnd + Vector3.new(0, -0.018, -0.048),
				0.022,
				0.024,
				clawDark
			)
		end
		-- Keep ankle variable referenced cleanly via subtle heel pad
		addEllipsoid(
			visuals,
			root,
			`HindHeel_{tag}`,
			Vector3.new(0.15, 0.09, 0.15),
			CFrame.new(ankle),
			russetFlank
		)
	end

	-- Iconic LUSH MULTI-SEGMENT S-CURVED PLUME TAIL rising behind back
	local tailNodes = {
		Vector3.new(0, 0.04, 0.78),
		Vector3.new(0, 0.16, 1.12),
		Vector3.new(0, 0.46, 1.32),
		Vector3.new(0, 0.84, 1.26),
		Vector3.new(0, 1.16, 1.12),
		Vector3.new(0, 1.38, 1.18),
		Vector3.new(0, 1.42, 1.44),
		Vector3.new(0, 1.28, 1.66),
	}
	local coreWidths = { 0.36, 0.50, 0.62, 0.68, 0.66, 0.58, 0.44 }
	local coreHeights = { 0.34, 0.46, 0.54, 0.58, 0.56, 0.48, 0.38 }

	for idx = 1, #tailNodes - 1 do
		local p0 = tailNodes[idx]
		local p1 = tailNodes[idx + 1]
		local cw = coreWidths[idx]
		local ch = coreHeights[idx]

		-- Inner russet-gray plume core
		addSegmentEllipsoid(
			visuals,
			root,
			`PlumeCore_{idx}`,
			p0,
			p1,
			cw,
			ch,
			1.45,
			plumeCore,
			Vector3.zAxis
		)

		-- Frosted silvery-cream outer fur halo puffs
		if idx >= 2 then
			local cf, segLen = segmentCF(p0, p1, Vector3.zAxis)
			for _, side in { -1, 1 } do
				local tag = if side == -1 then "L" else "R"
				addEllipsoid(
					visuals,
					root,
					`PlumeFrost_{idx}_{tag}`,
					Vector3.new(cw * 0.62, ch * 0.92, segLen * 1.42),
					cf
						* CFrame.new(side * cw * 0.28, 0.02, 0)
						* CFrame.Angles(0, side * math.rad(10), 0),
					plumeFrost
				)
			end
		end
	end
end

-- ============================================================================
-- 5. RACCOON (Procyon lotor)
-- ============================================================================
local function buildRaccoon(root: BasePart, visuals: Instance)
	local grizzledBody = Color3.fromRGB(104, 98, 96)
	local darkSaddle = Color3.fromRGB(58, 54, 56)
	local buffFlank = Color3.fromRGB(142, 134, 126)
	local maskJetBlack = Color3.fromRGB(16, 16, 20)
	local crispWhite = Color3.fromRGB(242, 240, 236)
	local pawCharcoal = Color3.fromRGB(34, 32, 36)
	local ringCharcoal = Color3.fromRGB(26, 24, 28)
	local ringWarmTaupe = Color3.fromRGB(172, 154, 132)
	local darkIris = Color3.fromRGB(48, 36, 30)

	-- Stocky high-rumped arched grizzled-gray/brown bandit body
	addEllipsoid(
		visuals,
		root,
		"SlopedShoulders",
		Vector3.new(1.40, 1.14, 1.28),
		CFrame.new(0, -0.02, -0.82) * CFrame.Angles(math.rad(-10), 0, 0),
		grizzledBody
	)
	addEllipsoid(
		visuals,
		root,
		"StockyBarrelTorso",
		Vector3.new(1.70, 1.38, 1.74),
		CFrame.new(0, 0.16, -0.04),
		grizzledBody
	)
	addEllipsoid(
		visuals,
		root,
		"HighArchedRump",
		Vector3.new(1.76, 1.42, 1.44),
		CFrame.new(0, 0.22, 0.78) * CFrame.Angles(math.rad(12), 0, 0),
		grizzledBody
	)
	addEllipsoid(
		visuals,
		root,
		"DarkDorsalSaddle",
		Vector3.new(1.06, 0.88, 2.34),
		CFrame.new(0, 0.44, 0.04) * CFrame.Angles(math.rad(4), 0, 0),
		darkSaddle
	)
	addEllipsoid(
		visuals,
		root,
		"SoftBuffBelly",
		Vector3.new(1.36, 0.96, 2.18),
		CFrame.new(0, -0.18, -0.04),
		buffFlank
	)

	-- Thick neck + broad triangular cheek-ruffed head
	addSegmentEllipsoid(
		visuals,
		root,
		"ThickNeck",
		Vector3.new(0, 0.06, -1.14),
		Vector3.new(0, 0.18, -1.48),
		1.08,
		0.96,
		1.32,
		grizzledBody
	)
	addEllipsoid(
		visuals,
		root,
		"HeadSkull",
		Vector3.new(1.00, 0.86, 0.94),
		CFrame.new(0, 0.22, -1.56),
		grizzledBody
	)
	addSegmentEllipsoid(
		visuals,
		root,
		"DarkForeheadStripe",
		Vector3.new(0, 0.56, -1.44),
		Vector3.new(0, 0.26, -1.98),
		0.20,
		0.18,
		1.12,
		darkSaddle
	)

	-- Wide fluffy cheek ruffs, crisp white eyebrow & cheek markings, and JET-BLACK BANDIT EYE MASK
	addEllipsoid(
		visuals,
		root,
		"BanditMaskBridge",
		Vector3.new(0.42, 0.26, 0.30),
		CFrame.new(0, 0.20, -1.88),
		maskJetBlack
	)

	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"

		-- Fluffy outer cheek ruff
		addEllipsoid(
			visuals,
			root,
			`CheekRuff_{tag}`,
			Vector3.new(0.56, 0.54, 0.64),
			CFrame.new(side * 0.40, 0.08, -1.58)
				* CFrame.Angles(0, side * math.rad(-18), side * math.rad(-10)),
			grizzledBody
		)

		-- Crisp white lower cheek border below mask
		addEllipsoid(
			visuals,
			root,
			`WhiteCheekTrim_{tag}`,
			Vector3.new(0.42, 0.24, 0.48),
			CFrame.new(side * 0.36, 0.02, -1.72)
				* CFrame.Angles(0, side * math.rad(-20), side * math.rad(-8)),
			crispWhite
		)

		-- Crisp white eyebrow arch outlining top of bandit mask
		addSegmentEllipsoid(
			visuals,
			root,
			`WhiteEyebrow_{tag}`,
			Vector3.new(side * 0.10, 0.42, -1.92),
			Vector3.new(side * 0.46, 0.34, -1.70),
			0.15,
			0.13,
			1.16,
			crispWhite
		)

		-- Signature jet-black bandit eye mask sweeping across eyes onto cheeks
		addSegmentEllipsoid(
			visuals,
			root,
			`BanditMaskPatch_{tag}`,
			Vector3.new(side * 0.08, 0.21, -1.92),
			Vector3.new(side * 0.49, 0.14, -1.66),
			0.26,
			0.25,
			1.24,
			maskJetBlack
		)

		-- Rounded white-rimmed ears
		local earCF = CFrame.new(side * 0.42, 0.64, -1.48)
			* CFrame.Angles(math.rad(-6), side * math.rad(-16), side * math.rad(-16))
		addEllipsoid(
			visuals,
			root,
			`EarWhiteRim_{tag}`,
			Vector3.new(0.38, 0.40, 0.14),
			earCF,
			crispWhite
		)
		addEllipsoid(
			visuals,
			root,
			`EarBackCharcoal_{tag}`,
			Vector3.new(0.31, 0.33, 0.14),
			earCF * CFrame.new(0, -0.02, 0.02),
			darkSaddle
		)
		addEllipsoid(
			visuals,
			root,
			`EarInnerHollow_{tag}`,
			Vector3.new(0.24, 0.26, 0.12),
			earCF * CFrame.new(0, -0.03, -0.025),
			pawCharcoal
		)

		-- Fine white muzzle whiskers
		for w = 1, 3 do
			local wy = 0.05 - (w - 2) * 0.045
			addSegmentEllipsoid(
				visuals,
				root,
				`Whisker_{tag}_{w}`,
				Vector3.new(side * 0.16, wy, -2.14),
				Vector3.new(side * 0.56, wy + (2 - w) * 0.04, -2.02 + w * 0.05),
				0.020,
				0.020,
				1.05,
				crispWhite
			)
		end
	end

	-- Expressive mischievous dark eyes gleaming inside the black mask
	addEyePair(visuals, root, 0.27, 0.23, -1.91, 0.155, darkIris, nil, nil)

	-- Pointed white-sided dark-tipped muzzle
	addPointedCone(
		visuals,
		root,
		"PointedMuzzleWhite",
		Vector3.new(0, 0.06, -1.78),
		Vector3.new(0, 0.04, -2.34),
		0.48,
		0.36,
		crispWhite
	)
	addSegmentEllipsoid(
		visuals,
		root,
		"MuzzleBridgeDark",
		Vector3.new(0, 0.16, -1.86),
		Vector3.new(0, 0.08, -2.32),
		0.16,
		0.11,
		1.10,
		pawCharcoal
	)
	addEllipsoid(
		visuals,
		root,
		"WetBlackNose",
		Vector3.new(0.16, 0.14, 0.15),
		CFrame.new(0, 0.06, -2.36),
		maskJetBlack,
		0.22
	)

	-- Dark dexterous 5-fingered forepaws & plantigrade hind legs (soles at y = -0.84)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"

		-- Forelimbs + dexterous 5-fingered bandit hands
		local fShoulder = Vector3.new(side * 0.52, -0.14, -0.84)
		local fElbow = Vector3.new(side * 0.54, -0.46, -0.78)
		local fWrist = Vector3.new(side * 0.52, -0.76, -0.92)
		addSegmentEllipsoid(
			visuals,
			root,
			`ForeShoulder_{tag}`,
			fShoulder,
			fElbow,
			0.38,
			0.40,
			1.26,
			grizzledBody
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`ForearmDark_{tag}`,
			fElbow,
			fWrist,
			0.27,
			0.28,
			1.24,
			pawCharcoal
		)
		addEllipsoid(
			visuals,
			root,
			`DexterousPalm_{tag}`,
			Vector3.new(0.28, 0.13, 0.28),
			CFrame.new(side * 0.52, -0.79, -0.98),
			pawCharcoal
		)
		for f = 1, 5 do
			local spread = math.rad((f - 3) * 15)
			local dir = Vector3.new(math.sin(spread), -0.08, -math.cos(spread)).Unit
			local fBase = Vector3.new(side * 0.52 + (f - 3) * 0.042, -0.80, -1.06)
			local fTip = fBase + dir * 0.18
			addSegmentEllipsoid(
				visuals,
				root,
				`DexFinger_{tag}_{f}`,
				fBase,
				fTip,
				0.046,
				0.044,
				1.16,
				pawCharcoal
			)
			addPointedCone(
				visuals,
				root,
				`ForeClaw_{tag}_{f}`,
				fTip,
				fTip + dir * 0.065,
				0.030,
				0.030,
				maskJetBlack
			)
		end

		-- Heavy muscular hind legs + dark plantigrade feet
		local hHip = Vector3.new(side * 0.60, 0.04, 0.78)
		local hKnee = Vector3.new(side * 0.64, -0.34, 0.62)
		local hHock = Vector3.new(side * 0.62, -0.66, 0.86)
		local hFootFront = Vector3.new(side * 0.62, -0.79, 0.48)
		addSegmentEllipsoid(
			visuals,
			root,
			`HindThigh_{tag}`,
			hHip,
			hKnee,
			0.50,
			0.54,
			1.28,
			grizzledBody
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`HindShin_{tag}`,
			hKnee,
			hHock,
			0.34,
			0.36,
			1.26,
			darkSaddle
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`HindPlantigradeFoot_{tag}`,
			Vector3.new(side * 0.62, -0.78, 0.84),
			hFootFront,
			0.30,
			0.14,
			1.16,
			pawCharcoal
		)
		for t = 1, 5 do
			local tx = side * 0.62 + (t - 3) * 0.050
			local tStart = Vector3.new(tx, -0.80, 0.48)
			local tEnd = Vector3.new(tx, -0.82, 0.31)
			addSegmentEllipsoid(
				visuals,
				root,
				`HindToe_{tag}_{t}`,
				tStart,
				tEnd,
				0.050,
				0.046,
				1.15,
				pawCharcoal
			)
			addPointedCone(
				visuals,
				root,
				`HindClaw_{tag}_{t}`,
				tEnd,
				tEnd + Vector3.new(0, -0.015, -0.065),
				0.032,
				0.032,
				maskJetBlack
			)
		end
	end

	-- PLUMP BUSHY TAIL WITH 6 ALTERNATING DARK-CHARCOAL AND WARM-TAUPE RINGS
	addSegmentEllipsoid(
		visuals,
		root,
		"TailBaseCollar",
		Vector3.new(0, 0.22, 1.32),
		Vector3.new(0, 0.16, 1.66),
		0.62,
		0.60,
		1.25,
		grizzledBody
	)

	local ringPoints = {
		Vector3.new(0, 0.16, 1.64),
		Vector3.new(0, 0.07, 1.98),
		Vector3.new(0, -0.03, 2.32),
		Vector3.new(0, -0.12, 2.66),
		Vector3.new(0, -0.19, 2.98),
		Vector3.new(0, -0.22, 3.28),
		Vector3.new(0, -0.20, 3.56),
	}
	local ringDiameters = { 0.72, 0.78, 0.80, 0.76, 0.68, 0.54 }

	for r = 1, 6 do
		local p0 = ringPoints[r]
		local p1 = ringPoints[r + 1]
		local diam = ringDiameters[r]
		local isDarkRing = (r % 2 == 0)
		local ringColor = if isDarkRing then ringCharcoal else ringWarmTaupe

		-- Crisp cylindrical ring boundary + plump furry contour bulge
		addCylinderSegment(visuals, root, `TailRingCore_{r}`, p0, p1, diam * 0.94, 1.04, ringColor)
		addSegmentEllipsoid(
			visuals,
			root,
			`TailRingPuff_{r}`,
			p0,
			p1,
			diam * 1.04,
			diam * 1.00,
			1.12,
			ringColor
		)
	end

	-- Rounded dark-charcoal bushy tail tip cap
	addEllipsoid(
		visuals,
		root,
		"TailDarkTipCap",
		Vector3.new(0.46, 0.44, 0.48),
		CFrame.new(0, -0.19, 3.58),
		ringCharcoal
	)
end

-- ============================================================================
-- 6. CITY RAT (Rattus norvegicus)
-- ============================================================================
local function buildRat(root: BasePart, visuals: Instance)
	local agoutiBody = Color3.fromRGB(88, 78, 74)
	local charcoalSpine = Color3.fromRGB(62, 56, 54)
	local paleUnderbelly = Color3.fromRGB(188, 180, 174)
	local softPink = Color3.fromRGB(214, 152, 156)
	local innerRosePink = Color3.fromRGB(190, 118, 126)
	local tailRingPinkA = Color3.fromRGB(204, 146, 150)
	local tailRingPinkB = Color3.fromRGB(186, 130, 136)
	local whiskerSilver = Color3.fromRGB(210, 204, 200)
	local beadyBlack = Color3.fromRGB(10, 10, 12)

	-- Low, sleek tapered agouti-brown/charcoal body + pale underbelly
	addEllipsoid(
		visuals,
		root,
		"SleekShoulders",
		Vector3.new(0.42, 0.34, 0.52),
		CFrame.new(0, -0.04, -0.34) * CFrame.Angles(math.rad(-8), 0, 0),
		agoutiBody
	)
	addEllipsoid(
		visuals,
		root,
		"MidTorso",
		Vector3.new(0.52, 0.42, 0.70),
		CFrame.new(0, 0.01, 0.02),
		agoutiBody
	)
	addEllipsoid(
		visuals,
		root,
		"Hindquarters",
		Vector3.new(0.56, 0.45, 0.58),
		CFrame.new(0, 0.02, 0.36) * CFrame.Angles(math.rad(10), 0, 0),
		agoutiBody
	)
	addEllipsoid(
		visuals,
		root,
		"CharcoalGuardHair",
		Vector3.new(0.38, 0.28, 0.94),
		CFrame.new(0, 0.11, 0.05) * CFrame.Angles(math.rad(3), 0, 0),
		charcoalSpine
	)
	addEllipsoid(
		visuals,
		root,
		"PaleUnderbelly",
		Vector3.new(0.42, 0.25, 0.98),
		CFrame.new(0, -0.10, 0.00),
		paleUnderbelly
	)

	-- Tapered cone head + pointed muzzle + pink nose + fine whiskers
	addEllipsoid(
		visuals,
		root,
		"HeadBase",
		Vector3.new(0.36, 0.30, 0.44),
		CFrame.new(0, 0.02, -0.58) * CFrame.Angles(math.rad(-5), 0, 0),
		agoutiBody
	)
	addPointedCone(
		visuals,
		root,
		"PointedMuzzle",
		Vector3.new(0, 0.01, -0.66),
		Vector3.new(0, -0.02, -1.03),
		0.26,
		0.22,
		agoutiBody
	)
	addEllipsoid(
		visuals,
		root,
		"PaleChin",
		Vector3.new(0.18, 0.11, 0.30),
		CFrame.new(0, -0.06, -0.78) * CFrame.Angles(math.rad(8), 0, 0),
		paleUnderbelly
	)
	addEllipsoid(
		visuals,
		root,
		"PinkNose",
		Vector3.new(0.076, 0.068, 0.078),
		CFrame.new(0, -0.015, -1.04),
		innerRosePink,
		0.14
	)

	-- Beady glossy black eyes with pinpoint specular glints
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"
		addEllipsoid(
			visuals,
			root,
			`BeadyEye_{tag}`,
			Vector3.new(0.078, 0.086, 0.088),
			CFrame.new(side * 0.142, 0.065, -0.70),
			beadyBlack,
			0.22
		)
		addEllipsoid(
			visuals,
			root,
			`EyeGlint_{tag}`,
			Vector3.new(0.022, 0.022, 0.022),
			CFrame.new(side * 0.172, 0.082, -0.715),
			WHITE_GLINT,
			0.25
		)

		-- Translucent-pink rounded ears
		local earCF = CFrame.new(side * 0.175, 0.19, -0.49)
			* CFrame.Angles(math.rad(-12), side * math.rad(-26), side * math.rad(-18))
		addEllipsoid(
			visuals,
			root,
			`TranslucentPinkEar_{tag}`,
			Vector3.new(0.20, 0.22, 0.048),
			earCF,
			softPink,
			0.04,
			0.14
		)
		addEllipsoid(
			visuals,
			root,
			`InnerEarConcha_{tag}`,
			Vector3.new(0.13, 0.15, 0.044),
			earCF * CFrame.new(0, -0.015, -0.012),
			innerRosePink,
			0.02,
			0.08
		)

		-- 4 fine whiskers per side
		for w = 1, 4 do
			local wy = -0.005 - (w - 2.5) * 0.018
			addSegmentEllipsoid(
				visuals,
				root,
				`Whisker_{tag}_{w}`,
				Vector3.new(side * 0.065, wy, -0.95),
				Vector3.new(side * 0.30, wy + (2.5 - w) * 0.022, -0.88 + w * 0.032),
				0.011,
				0.011,
				1.04,
				whiskerSilver
			)
		end
	end

	-- Nimble pink paws (resting at y = -0.27)
	for _, side in { -1, 1 } do
		local tag = if side == -1 then "L" else "R"

		-- Forelimbs + nimble pink forepaws
		addSegmentEllipsoid(
			visuals,
			root,
			`ForeLeg_{tag}`,
			Vector3.new(side * 0.16, -0.10, -0.36),
			Vector3.new(side * 0.16, -0.235, -0.42),
			0.10,
			0.11,
			1.24,
			agoutiBody
		)
		addEllipsoid(
			visuals,
			root,
			`PinkForePaw_{tag}`,
			Vector3.new(0.082, 0.042, 0.10),
			CFrame.new(side * 0.16, -0.252, -0.46),
			softPink
		)
		for t = 1, 4 do
			local tx = side * 0.16 + (t - 2.5) * 0.018
			addSegmentEllipsoid(
				visuals,
				root,
				`ForeDigit_{tag}_{t}`,
				Vector3.new(tx, -0.256, -0.49),
				Vector3.new(tx, -0.266, -0.55),
				0.016,
				0.015,
				1.15,
				softPink
			)
		end

		-- Hind haunches + elongated nimble pink hind feet
		addEllipsoid(
			visuals,
			root,
			`HindHaunch_{tag}`,
			Vector3.new(0.16, 0.25, 0.28),
			CFrame.new(side * 0.22, -0.06, 0.34) * CFrame.Angles(math.rad(18), 0, 0),
			agoutiBody
		)
		addSegmentEllipsoid(
			visuals,
			root,
			`PinkHindFoot_{tag}`,
			Vector3.new(side * 0.22, -0.23, 0.42),
			Vector3.new(side * 0.22, -0.255, 0.22),
			0.086,
			0.046,
			1.14,
			softPink
		)
		for t = 1, 4 do
			local tx = side * 0.22 + (t - 2.5) * 0.020
			addSegmentEllipsoid(
				visuals,
				root,
				`HindDigit_{tag}_{t}`,
				Vector3.new(tx, -0.258, 0.23),
				Vector3.new(tx, -0.268, 0.15),
				0.018,
				0.016,
				1.15,
				softPink
			)
		end
	end

	-- Multi-segment tapered pink tail
	addSegmentEllipsoid(
		visuals,
		root,
		"TailFurRoot",
		Vector3.new(0, -0.02, 0.58),
		Vector3.new(0, -0.05, 0.72),
		0.16,
		0.15,
		1.25,
		agoutiBody
	)

	local tailNodes = {
		Vector3.new(0, -0.05, 0.70),
		Vector3.new(0, -0.10, 0.88),
		Vector3.new(0.02, -0.15, 1.06),
		Vector3.new(0.04, -0.19, 1.24),
		Vector3.new(0.03, -0.21, 1.42),
		Vector3.new(0.00, -0.21, 1.60),
		Vector3.new(-0.03, -0.20, 1.77),
		Vector3.new(-0.04, -0.17, 1.93),
		Vector3.new(-0.02, -0.13, 2.07),
	}

	for idx = 1, #tailNodes - 1 do
		local frac = (idx - 1) / (#tailNodes - 2)
		local diam = 0.105 * (1 - frac * 0.76)
		addSegmentEllipsoid(
			visuals,
			root,
			`PinkTailSeg_{idx}`,
			tailNodes[idx],
			tailNodes[idx + 1],
			diam,
			diam,
			1.28,
			if idx % 2 == 1 then tailRingPinkA else tailRingPinkB
		)
	end
end

-- ============================================================================
-- PUBLIC DISPATCHER
-- ============================================================================
function AnimalModels.populateRigVisuals(model: Model, root: BasePart, def: SpeciesDef)
	local visuals = Instance.new("Folder")
	visuals.Name = "Visuals"
	visuals.Parent = model

	if def.id == "Pigeon" then
		buildPigeon(model, root, visuals, def)
	elseif def.id == "Crow" then
		buildCrow(model, root, visuals, def)
	elseif def.id == "Hawk" then
		buildHawk(model, root, visuals, def)
	elseif def.id == "Squirrel" then
		buildSquirrel(root, visuals)
	elseif def.id == "Raccoon" then
		buildRaccoon(root, visuals)
	else
		buildRat(root, visuals)
	end
end

return AnimalModels
