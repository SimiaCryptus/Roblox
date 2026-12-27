--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

type EnemyArchetype = Types.EnemyArchetype
type PowerupKind = Types.PowerupKind

export type PartSpec = {
	part: Part,
	baseTransparency: number,
	localOffset: CFrame,
	animTag: string?,
}

export type RigVisual = {
	model: Model,
	parts: { PartSpec },
}

local EnemyModels = {}

local function addPart(
	model: Model,
	parts: { PartSpec },
	name: string,
	size: Vector3,
	localOffset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	baseTransparency: number?,
	animTag: string?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape ~= nil then
		p.Shape = shape
	end
	p.Parent = model

	table.insert(parts, {
		part = p,
		baseTransparency = baseTransparency or 0,
		localOffset = localOffset,
		animTag = animTag,
	})
	return p
end

-- Builds stylized Hybrid-Roblox multi-part enemy rigs (origin at entity feet center, facing -Z)
function EnemyModels.buildEnemy(archetype: EnemyArchetype, id: number, parent: Instance): RigVisual
	local model = Instance.new("Model")
	model.Name = `{archetype}_{id}`
	model.Parent = parent

	local parts: { PartSpec } = {}

	if archetype == "Goomba" then
		-- Angry Chestnut Shroom-Walker (spotted cap, cream stalk, furrowed brows, fangs, waddling boots)
		local capCol = Color3.fromRGB(168, 86, 44)
		local spotCol = Color3.fromRGB(224, 178, 126)
		local stalkCol = Color3.fromRGB(246, 224, 186)
		local bootCol = Color3.fromRGB(64, 42, 30)

		addPart(
			model,
			parts,
			"Stalk",
			Vector3.new(1.8, 1.5, 1.7),
			CFrame.new(0, 1.25, 0),
			stalkCol,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"CapBase",
			Vector3.new(3.1, 1.35, 3.0),
			CFrame.new(0, 2.35, 0),
			capCol,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"CapCrown",
			Vector3.new(2.2, 0.9, 2.2),
			CFrame.new(0, 3.25, 0),
			capCol,
			Enum.Material.SmoothPlastic
		)
		-- Cap spots
		addPart(
			model,
			parts,
			"SpotL",
			Vector3.new(0.65, 0.28, 0.65),
			CFrame.new(-0.85, 3.05, -0.55),
			spotCol,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"SpotR",
			Vector3.new(0.75, 0.28, 0.75),
			CFrame.new(0.75, 3.15, 0.45),
			spotCol,
			Enum.Material.SmoothPlastic
		)
		-- Eyes, furrowed V-brows, fangs (facing -Z)
		addPart(
			model,
			parts,
			"EyeL",
			Vector3.new(0.55, 0.68, 0.2),
			CFrame.new(-0.52, 2.25, -1.52),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"EyeR",
			Vector3.new(0.55, 0.68, 0.2),
			CFrame.new(0.52, 2.25, -1.52),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"PupilL",
			Vector3.new(0.24, 0.38, 0.24),
			CFrame.new(-0.46, 2.22, -1.58),
			Color3.fromRGB(22, 22, 28),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"PupilR",
			Vector3.new(0.24, 0.38, 0.24),
			CFrame.new(0.46, 2.22, -1.58),
			Color3.fromRGB(22, 22, 28),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"BrowL",
			Vector3.new(0.78, 0.24, 0.26),
			CFrame.new(-0.5, 2.66, -1.56) * CFrame.Angles(0, 0, -0.32),
			Color3.fromRGB(40, 26, 20),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"BrowR",
			Vector3.new(0.78, 0.24, 0.26),
			CFrame.new(0.5, 2.66, -1.56) * CFrame.Angles(0, 0, 0.32),
			Color3.fromRGB(40, 26, 20),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"FangL",
			Vector3.new(0.22, 0.28, 0.18),
			CFrame.new(-0.36, 1.62, -0.92),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"FangR",
			Vector3.new(0.22, 0.28, 0.18),
			CFrame.new(0.36, 1.62, -0.92),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		-- Striding Boots
		addPart(
			model,
			parts,
			"BootL",
			Vector3.new(0.95, 0.72, 1.25),
			CFrame.new(-0.72, 0.36, -0.1),
			bootCol,
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"FootL"
		)
		addPart(
			model,
			parts,
			"BootR",
			Vector3.new(0.95, 0.72, 1.25),
			CFrame.new(0.72, 0.36, 0.1),
			bootCol,
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"FootR"
		)
	elseif archetype == "LocalKoopa" or archetype == "DimensionalKoopa" then
		-- Stylized Hybrid-Roblox Armored Shell-Turtle (Classic Emerald OR Crystalline Rift-Turtle)
		local isDim = archetype == "DimensionalKoopa"
		local shellMain = if isDim
			then Color3.fromRGB(46, 152, 224)
			else Color3.fromRGB(48, 166, 72)
		local shellAccent = if isDim
			then Color3.fromRGB(110, 245, 255)
			else Color3.fromRGB(76, 204, 96)
		local rimCol = if isDim
			then Color3.fromRGB(224, 242, 255)
			else Color3.fromRGB(246, 242, 228)
		local skinCol = if isDim
			then Color3.fromRGB(186, 214, 246)
			else Color3.fromRGB(248, 206, 72)
		local bootCol = if isDim then Color3.fromRGB(84, 72, 184) else Color3.fromRGB(218, 118, 42)

		-- Belly & Shell Dome
		addPart(
			model,
			parts,
			"Plastron",
			Vector3.new(1.7, 1.4, 2.0),
			CFrame.new(0, 1.55, 0.15),
			skinCol,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"ShellRim",
			Vector3.new(2.25, 0.45, 2.65),
			CFrame.new(0, 1.75, 0.35),
			rimCol,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"ShellDome",
			Vector3.new(2.05, 1.45, 2.45),
			CFrame.new(0, 2.45, 0.45),
			shellMain,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"ShellRidge",
			Vector3.new(1.2, 0.45, 1.85),
			CFrame.new(0, 3.25, 0.5),
			shellAccent,
			if isDim then Enum.Material.Neon else Enum.Material.SmoothPlastic
		)
		-- Head & Snout extending forward (-Z)
		addPart(
			model,
			parts,
			"Neck",
			Vector3.new(0.95, 1.15, 0.9),
			CFrame.new(0, 2.45, -0.95),
			skinCol,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"Head",
			Vector3.new(1.35, 1.2, 1.3),
			CFrame.new(0, 3.35, -1.25),
			skinCol,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"Snout",
			Vector3.new(1.1, 0.72, 0.85),
			CFrame.new(0, 3.12, -1.95),
			skinCol,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"EyeL",
			Vector3.new(0.28, 0.52, 0.44),
			CFrame.new(-0.62, 3.65, -1.45),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"EyeR",
			Vector3.new(0.28, 0.52, 0.44),
			CFrame.new(0.62, 3.65, -1.45),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"PupilL",
			Vector3.new(0.32, 0.28, 0.22),
			CFrame.new(-0.64, 3.62, -1.58),
			Color3.fromRGB(20, 20, 26),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"PupilR",
			Vector3.new(0.32, 0.28, 0.22),
			CFrame.new(0.64, 3.62, -1.58),
			Color3.fromRGB(20, 20, 26),
			Enum.Material.SmoothPlastic
		)
		-- Boots
		addPart(
			model,
			parts,
			"BootL",
			Vector3.new(0.82, 0.85, 1.25),
			CFrame.new(-0.62, 0.42, -0.15),
			bootCol,
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"FootL"
		)
		addPart(
			model,
			parts,
			"BootR",
			Vector3.new(0.82, 0.85, 1.25),
			CFrame.new(0.62, 0.42, 0.15),
			bootCol,
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"FootR"
		)

		if isDim then
			-- Orbiting prismatic dimensional ring signaling cross-slice mobility!
			addPart(
				model,
				parts,
				"RiftRing",
				Vector3.new(0.26, 3.6, 3.6),
				CFrame.new(0, 2.2, 0.2) * CFrame.Angles(0.35, 0, math.pi * 0.5),
				Color3.fromRGB(92, 244, 255),
				Enum.Material.Neon,
				Enum.PartType.Cylinder,
				0.25,
				"OrbitRing"
			)
		end
	elseif archetype == "Shell" then
		-- Low armored spinning turtle shell with clear center stripe to show rotation
		addPart(
			model,
			parts,
			"Rim",
			Vector3.new(2.75, 0.55, 2.75),
			CFrame.new(0, 0.55, 0),
			Color3.fromRGB(246, 242, 226),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"Dome",
			Vector3.new(2.45, 1.35, 2.45),
			CFrame.new(0, 1.35, 0),
			Color3.fromRGB(46, 176, 78),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"Crown",
			Vector3.new(1.75, 0.48, 1.75),
			CFrame.new(0, 2.15, 0),
			Color3.fromRGB(76, 212, 102),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"Stripe",
			Vector3.new(0.55, 1.55, 2.6),
			CFrame.new(0, 1.45, 0),
			Color3.fromRGB(255, 224, 92),
			Enum.Material.SmoothPlastic
		)
	elseif archetype == "Hunter" then
		-- Crimson Rift-Stalker: obsidian/crimson horned cyber-predator with glowing visor & floating claws
		local armorDark = Color3.fromRGB(36, 30, 44)
		local crimson = Color3.fromRGB(228, 42, 68)
		local neonGold = Color3.fromRGB(255, 214, 62)

		addPart(
			model,
			parts,
			"CoreTorso",
			Vector3.new(2.0, 2.1, 1.9),
			CFrame.new(0, 2.0, 0),
			armorDark,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"ChestPlate",
			Vector3.new(2.25, 1.25, 1.3),
			CFrame.new(0, 2.35, -0.45),
			crimson,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"Head",
			Vector3.new(1.65, 1.35, 1.85),
			CFrame.new(0, 3.55, -0.4),
			armorDark,
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"Visor",
			Vector3.new(1.5, 0.42, 0.35),
			CFrame.new(0, 3.58, -1.28),
			neonGold,
			Enum.Material.Neon
		)
		-- Swept Crimson Horns
		addPart(
			model,
			parts,
			"HornL",
			Vector3.new(0.38, 1.35, 0.45),
			CFrame.new(-0.78, 4.35, 0.15) * CFrame.Angles(0.45, 0, -0.35),
			crimson,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"HornR",
			Vector3.new(0.38, 1.35, 0.45),
			CFrame.new(0.78, 4.35, 0.15) * CFrame.Angles(0.45, 0, 0.35),
			crimson,
			Enum.Material.Neon
		)
		-- Floating Neon Claw-Gauntlets & Tail Fin
		addPart(
			model,
			parts,
			"ClawL",
			Vector3.new(0.65, 0.85, 1.25),
			CFrame.new(-1.45, 1.95, -0.85),
			crimson,
			Enum.Material.Neon,
			nil,
			0,
			"FootL"
		)
		addPart(
			model,
			parts,
			"ClawR",
			Vector3.new(0.65, 0.85, 1.25),
			CFrame.new(1.45, 1.95, -0.85),
			crimson,
			Enum.Material.Neon,
			nil,
			0,
			"FootR"
		)
		addPart(
			model,
			parts,
			"TailFin",
			Vector3.new(0.42, 1.4, 1.35),
			CFrame.new(0, 2.35, 1.35) * CFrame.Angles(-0.4, 0, 0),
			crimson,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"FootL",
			Vector3.new(0.85, 0.9, 1.2),
			CFrame.new(-0.65, 0.45, -0.1),
			armorDark,
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"FootL"
		)
		addPart(
			model,
			parts,
			"FootR",
			Vector3.new(0.85, 0.9, 1.2),
			CFrame.new(0.65, 0.45, 0.1),
			armorDark,
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"FootR"
		)
	elseif archetype == "Wanderer" then
		-- Cloaked Royal-Violet Interdimensional Nomad with glowing eyes & orbiting brass cross-compass
		local robeDark = Color3.fromRGB(82, 42, 148)
		local robeTrim = Color3.fromRGB(168, 92, 246)
		local gold = Color3.fromRGB(246, 198, 72)

		addPart(
			model,
			parts,
			"RobeSkirt",
			Vector3.new(2.1, 1.75, 1.95),
			CFrame.new(0, 1.35, 0),
			robeDark,
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"RobeUpper",
			Vector3.new(1.85, 1.3, 1.65),
			CFrame.new(0, 2.65, 0),
			robeTrim,
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"Hood",
			Vector3.new(1.75, 1.55, 1.85),
			CFrame.new(0, 3.75, -0.1),
			robeDark,
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"FaceVoid",
			Vector3.new(1.25, 1.0, 0.35),
			CFrame.new(0, 3.65, -0.92),
			Color3.fromRGB(18, 12, 32),
			Enum.Material.SmoothPlastic,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"LanternEyeL",
			Vector3.new(0.28, 0.28, 0.2),
			CFrame.new(-0.34, 3.72, -1.08),
			Color3.fromRGB(120, 248, 255),
			Enum.Material.Neon,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"LanternEyeR",
			Vector3.new(0.28, 0.28, 0.2),
			CFrame.new(0.34, 3.72, -1.08),
			Color3.fromRGB(120, 248, 255),
			Enum.Material.Neon,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"PauldronL",
			Vector3.new(0.65, 0.55, 1.15),
			CFrame.new(-1.18, 3.05, 0),
			gold,
			Enum.Material.Metal,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"PauldronR",
			Vector3.new(0.65, 0.55, 1.15),
			CFrame.new(1.18, 3.05, 0),
			gold,
			Enum.Material.Metal,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"CompassRing",
			Vector3.new(0.24, 3.8, 3.8),
			CFrame.new(0, 2.35, 0) * CFrame.Angles(0.25, 0, math.pi * 0.5),
			gold,
			Enum.Material.Neon,
			Enum.PartType.Cylinder,
			0.25,
			"OrbitRing"
		)
	else
		-- Guardian: Gilded Clockwork Temple Sentinel with glowing cyan core & floating shoulder shields
		local gold = Color3.fromRGB(234, 182, 54)
		local teal = Color3.fromRGB(42, 134, 146)
		local coreCyan = Color3.fromRGB(98, 248, 255)

		addPart(
			model,
			parts,
			"Chassis",
			Vector3.new(2.5, 2.1, 2.0),
			CFrame.new(0, 2.15, 0),
			gold,
			Enum.Material.Metal
		)
		addPart(
			model,
			parts,
			"CoreCrystal",
			Vector3.new(0.95, 0.95, 0.45),
			CFrame.new(0, 2.25, -0.95) * CFrame.Angles(0, 0, math.pi * 0.25),
			coreCyan,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"Helm",
			Vector3.new(1.75, 1.35, 1.65),
			CFrame.new(0, 3.7, -0.05),
			teal,
			Enum.Material.Metal
		)
		addPart(
			model,
			parts,
			"HelmCrest",
			Vector3.new(0.38, 0.95, 1.8),
			CFrame.new(0, 4.45, 0.05),
			gold,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"Visor",
			Vector3.new(1.3, 0.32, 0.3),
			CFrame.new(0, 3.72, -0.82),
			coreCyan,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"ShieldL",
			Vector3.new(0.45, 1.85, 1.65),
			CFrame.new(-1.75, 2.3, -0.15),
			teal,
			Enum.Material.Metal,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"ShieldR",
			Vector3.new(0.45, 1.85, 1.65),
			CFrame.new(1.75, 2.3, -0.15),
			teal,
			Enum.Material.Metal,
			nil,
			0,
			"HoverBob"
		)
		addPart(
			model,
			parts,
			"LegL",
			Vector3.new(0.92, 1.1, 1.25),
			CFrame.new(-0.72, 0.55, 0),
			teal,
			Enum.Material.Metal,
			nil,
			0,
			"FootL"
		)
		addPart(
			model,
			parts,
			"LegR",
			Vector3.new(0.92, 1.1, 1.25),
			CFrame.new(0.72, 0.55, 0),
			teal,
			Enum.Material.Metal,
			nil,
			0,
			"FootR"
		)
	end

	return {
		model = model,
		parts = parts,
	}
end

-- Builds distinct 3D Hybrid-Roblox Powerup pickup models (centered at local origin)
function EnemyModels.buildPowerup(kind: PowerupKind, name: string, parent: Instance): RigVisual
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local parts: { PartSpec } = {}

	if kind == "BigSize" then
		-- Classic spotted Super Mushroom
		addPart(
			model,
			parts,
			"Stem",
			Vector3.new(1.45, 1.1, 1.45),
			CFrame.new(0, -0.55, 0),
			Color3.fromRGB(252, 232, 198),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"Cap",
			Vector3.new(2.5, 1.35, 2.5),
			CFrame.new(0, 0.45, 0),
			Color3.fromRGB(232, 46, 52),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"Spot1",
			Vector3.new(0.72, 0.72, 0.72),
			CFrame.new(0, 1.0, 0),
			Color3.new(1, 1, 1),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		addPart(
			model,
			parts,
			"Spot2",
			Vector3.new(0.58, 0.58, 0.58),
			CFrame.new(-0.95, 0.55, 0.6),
			Color3.new(1, 1, 1),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		addPart(
			model,
			parts,
			"Spot3",
			Vector3.new(0.58, 0.58, 0.58),
			CFrame.new(0.95, 0.55, -0.6),
			Color3.new(1, 1, 1),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
	elseif kind == "Fireball" then
		-- Glowing Fire Blossom
		addPart(
			model,
			parts,
			"Stem",
			Vector3.new(0.45, 1.25, 0.45),
			CFrame.new(0, -0.7, 0),
			Color3.fromRGB(58, 186, 76),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"LeafL",
			Vector3.new(0.95, 0.28, 0.48),
			CFrame.new(-0.55, -0.85, 0) * CFrame.Angles(0, 0, 0.35),
			Color3.fromRGB(58, 186, 76),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"LeafR",
			Vector3.new(0.95, 0.28, 0.48),
			CFrame.new(0.55, -0.85, 0) * CFrame.Angles(0, 0, -0.35),
			Color3.fromRGB(58, 186, 76),
			Enum.Material.SmoothPlastic
		)
		addPart(
			model,
			parts,
			"OuterPetal",
			Vector3.new(2.3, 1.7, 0.85),
			CFrame.new(0, 0.5, 0),
			Color3.fromRGB(255, 76, 36),
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"MidPetal",
			Vector3.new(1.65, 1.15, 1.05),
			CFrame.new(0, 0.5, 0),
			Color3.fromRGB(255, 178, 38),
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"Core",
			Vector3.new(0.85, 0.65, 1.22),
			CFrame.new(0, 0.5, 0),
			Color3.fromRGB(255, 250, 212),
			Enum.Material.Neon
		)
	elseif kind == "Invincible" then
		-- Gleaming Rotating Prism Star
		local starGold = Color3.fromRGB(255, 224, 56)
		addPart(
			model,
			parts,
			"SpikeA",
			Vector3.new(2.4, 0.82, 0.82),
			CFrame.new(0, 0.1, 0),
			starGold,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"SpikeB",
			Vector3.new(0.82, 2.4, 0.82),
			CFrame.new(0, 0.1, 0),
			starGold,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"SpikeC",
			Vector3.new(1.9, 1.9, 0.72),
			CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi * 0.25),
			Color3.fromRGB(255, 246, 152),
			Enum.Material.Neon
		)
	elseif kind == "MultiJump" then
		-- Sky Wing / Feather Emblem
		local wingCyan = Color3.fromRGB(98, 236, 255)
		local featherWhite = Color3.fromRGB(240, 252, 255)
		addPart(
			model,
			parts,
			"WingCore",
			Vector3.new(0.75, 1.5, 0.75),
			CFrame.new(0, 0, 0),
			wingCyan,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"WingL",
			Vector3.new(1.55, 0.75, 0.35),
			CFrame.new(-1.05, 0.35, 0) * CFrame.Angles(0, 0, 0.35),
			featherWhite,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"WingR",
			Vector3.new(1.55, 0.75, 0.35),
			CFrame.new(1.05, 0.35, 0) * CFrame.Angles(0, 0, -0.35),
			featherWhite,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"WingL2",
			Vector3.new(1.2, 0.45, 0.3),
			CFrame.new(-0.85, -0.25, 0) * CFrame.Angles(0, 0, 0.18),
			wingCyan,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"WingR2",
			Vector3.new(1.2, 0.45, 0.3),
			CFrame.new(0.85, -0.25, 0) * CFrame.Angles(0, 0, -0.18),
			wingCyan,
			Enum.Material.Neon
		)
	else
		-- SuperSpeed: Electric Volt Bolt Crystal
		local boltYellow = Color3.fromRGB(255, 238, 62)
		local voltCyan = Color3.fromRGB(64, 212, 255)
		addPart(
			model,
			parts,
			"BoltTop",
			Vector3.new(0.85, 1.45, 0.65),
			CFrame.new(0.28, 0.55, 0) * CFrame.Angles(0, 0, -0.35),
			boltYellow,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"BoltBot",
			Vector3.new(0.85, 1.45, 0.65),
			CFrame.new(-0.28, -0.55, 0) * CFrame.Angles(0, 0, -0.35),
			boltYellow,
			Enum.Material.Neon
		)
		addPart(
			model,
			parts,
			"SpeedRing",
			Vector3.new(0.25, 2.7, 2.7),
			CFrame.new(0, 0, 0) * CFrame.Angles(0.4, 0, math.pi * 0.5),
			voltCyan,
			Enum.Material.Neon,
			Enum.PartType.Cylinder,
			0.25
		)
	end

	return {
		model = model,
		parts = parts,
	}
end

function EnemyModels.updateRigPose(
	rig: RigVisual,
	rootCf: CFrame,
	opacity: number,
	animClock: number,
	isMoving: boolean,
	entitySeed: number
)
	local clamped = math.clamp(opacity, 0, 1)
	local castShadow = clamped > 0.85
	local stride = if isMoving then math.sin(animClock * 13 + entitySeed) * 0.45 else 0
	local hover = math.sin(animClock * 4.5 + entitySeed) * 0.35

	for _, spec in rig.parts do
		spec.part.Transparency = 1 - (1 - spec.baseTransparency) * clamped
		spec.part.CastShadow = castShadow

		if clamped > 0.005 then
			local offset = spec.localOffset
			if spec.animTag == "FootL" then
				offset = offset * CFrame.new(0, math.max(0, stride * 0.45), -stride)
			elseif spec.animTag == "FootR" then
				offset = offset * CFrame.new(0, math.max(0, -stride * 0.45), stride)
			elseif spec.animTag == "HoverBob" then
				offset = CFrame.new(0, hover, 0) * offset
			elseif spec.animTag == "OrbitRing" then
				offset = CFrame.new(offset.Position)
					* CFrame.Angles(0.32, animClock * 2.6 + entitySeed, math.pi * 0.5)
			end
			spec.part.CFrame = rootCf * offset
		end
	end
end

return EnemyModels
