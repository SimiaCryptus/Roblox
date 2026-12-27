--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GummyCatalog = require(ReplicatedStorage.Shared.GummyCatalog)
local GummyCrafting = require(ReplicatedStorage.Shared.GummyCrafting)

local GummyVisuals = {}

local function rgbToColor3(rgb: GummyCatalog.RGB): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function makeSubPart(
	parent: Model,
	primary: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	shape: Enum.PartType,
	material: Enum.Material,
	transparency: number,
	anchored: boolean
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = transparency
	part.Reflectance = 0.2
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.Massless = true
	part.Anchored = anchored
	part.CFrame = primary.CFrame * offset
	part.Parent = parent

	if not anchored then
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = primary
		weld.Part1 = part
		weld.Parent = part
	end

	return part
end

function GummyVisuals.buildGummyModel(
	item: GummyCrafting.GummyItem,
	spawnCFrame: CFrame,
	scaleOverride: number?,
	anchored: boolean
): Model
	local flavor = GummyCatalog.getFlavor(item.flavorId) or GummyCatalog.FLAVORS[1]
	local mold = GummyCatalog.getMold(item.moldId) or GummyCatalog.MOLDS[1]
	local coating = GummyCatalog.getCoating(item.coatingId) or GummyCatalog.COATINGS[1]
	local mutation = if item.mutationId then GummyCatalog.getMutation(item.mutationId) else nil

	local mainColor = rgbToColor3(flavor.color)
	local accentColor = rgbToColor3(flavor.accentColor)
	if mutation and mutation.id == "prismatic" then
		accentColor = Color3.fromRGB(255, 110, 240)
	end

	local scale = (scaleOverride or 1.0) * mold.sizeScale
	if item.sizeLabel == "COLOSSAL" then
		scale *= 1.45
	elseif item.sizeLabel == "Jumbo" then
		scale *= 1.2
	elseif item.sizeLabel == "Mini" then
		scale *= 0.8
	end

	local jellyMaterial = if mutation and (mutation.id == "neon" or mutation.id == "prismatic")
		then Enum.Material.Neon
		else Enum.Material.SmoothPlastic
	local jellyTransparency = if jellyMaterial == Enum.Material.Neon then 0.12 else 0.2

	local model = Instance.new("Model")
	model.Name = `Gummy_{item.id}`

	local root = Instance.new("Part")
	root.Name = "Body"
	root.Shape = Enum.PartType.Ball
	root.Size = Vector3.new(1.5, 1.7, 1.3) * scale
	root.Color = mainColor
	root.Material = jellyMaterial
	root.Transparency = jellyTransparency
	root.Reflectance = 0.25
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Anchored = anchored
	root.CanCollide = not anchored
	root.CFrame = spawnCFrame

	local elasticity = if mutation and mutation.id == "bouncy" then 0.98 else 0.82
	root.CustomPhysicalProperties = PhysicalProperties.new(0.55, 0.22, elasticity, 1, 1)
	root.Parent = model
	model.PrimaryPart = root

	local eyeColor = Color3.fromRGB(30, 22, 42)
	local function addEyes(headOffset: CFrame, spread: number, forward: number)
		makeSubPart(
			model,
			root,
			"EyeL",
			Vector3.new(0.18, 0.18, 0.18) * scale,
			headOffset * CFrame.new(-spread * scale, 0.1 * scale, -forward * scale),
			eyeColor,
			Enum.PartType.Ball,
			Enum.Material.SmoothPlastic,
			0,
			anchored
		)
		makeSubPart(
			model,
			root,
			"EyeR",
			Vector3.new(0.18, 0.18, 0.18) * scale,
			headOffset * CFrame.new(spread * scale, 0.1 * scale, -forward * scale),
			eyeColor,
			Enum.PartType.Ball,
			Enum.Material.SmoothPlastic,
			0,
			anchored
		)
	end

	if mold.id == "bear" or mold.id == "mega_bear" then
		-- Cute gummy bear silhouette
		local headOff = CFrame.new(0, 1.15 * scale, 0)
		makeSubPart(
			model,
			root,
			"Head",
			Vector3.new(1.25, 1.15, 1.15) * scale,
			headOff,
			mainColor,
			Enum.PartType.Ball,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"EarL",
			Vector3.new(0.45, 0.45, 0.35) * scale,
			headOff * CFrame.new(-0.48 * scale, 0.48 * scale, 0),
			accentColor,
			Enum.PartType.Ball,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"EarR",
			Vector3.new(0.45, 0.45, 0.35) * scale,
			headOff * CFrame.new(0.48 * scale, 0.48 * scale, 0),
			accentColor,
			Enum.PartType.Ball,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"Snout",
			Vector3.new(0.5, 0.38, 0.42) * scale,
			headOff * CFrame.new(0, -0.1 * scale, -0.5 * scale),
			accentColor,
			Enum.PartType.Ball,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"ArmL",
			Vector3.new(0.5, 0.55, 0.5) * scale,
			CFrame.new(-0.85 * scale, 0.2 * scale, -0.15 * scale),
			mainColor,
			Enum.PartType.Ball,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"ArmR",
			Vector3.new(0.5, 0.55, 0.5) * scale,
			CFrame.new(0.85 * scale, 0.2 * scale, -0.15 * scale),
			mainColor,
			Enum.PartType.Ball,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"LegL",
			Vector3.new(0.55, 0.55, 0.65) * scale,
			CFrame.new(-0.48 * scale, -0.78 * scale, -0.2 * scale),
			mainColor,
			Enum.PartType.Ball,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"LegR",
			Vector3.new(0.55, 0.55, 0.65) * scale,
			CFrame.new(0.48 * scale, -0.78 * scale, -0.2 * scale),
			mainColor,
			Enum.PartType.Ball,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		addEyes(headOff, 0.26, 0.52)
	elseif mold.id == "worm" then
		root.Size = Vector3.new(0.85, 0.85, 0.85) * scale
		local segOffsets = {
			Vector3.new(-1.1, 0.15, -0.35),
			Vector3.new(-0.55, 0.05, 0.25),
			Vector3.new(0.55, -0.05, -0.25),
			Vector3.new(1.1, 0.1, 0.35),
		}
		for i, vec in segOffsets do
			local segColor = if i % 2 == 0 then accentColor else mainColor
			makeSubPart(
				model,
				root,
				`Seg_{i}`,
				Vector3.new(0.82, 0.82, 0.82) * scale,
				CFrame.new(vec * scale),
				segColor,
				Enum.PartType.Ball,
				jellyMaterial,
				jellyTransparency,
				anchored
			)
		end
		addEyes(CFrame.new(Vector3.new(-1.1, 0.15, -0.35) * scale), 0.18, 0.38)
	elseif mold.id == "shark" then
		root.Size = Vector3.new(1.15, 0.95, 2.3) * scale
		-- White/accent gummy belly
		makeSubPart(
			model,
			root,
			"Belly",
			Vector3.new(0.95, 0.5, 1.9) * scale,
			CFrame.new(0, -0.28 * scale, 0),
			Color3.fromRGB(245, 250, 255),
			Enum.PartType.Ball,
			Enum.Material.SmoothPlastic,
			0.12,
			anchored
		)
		-- Dorsal fin
		makeSubPart(
			model,
			root,
			"DorsalFin",
			Vector3.new(0.22, 0.8, 0.75) * scale,
			CFrame.new(0, 0.65 * scale, 0.1 * scale) * CFrame.Angles(math.rad(-20), 0, 0),
			mainColor,
			Enum.PartType.Wedge,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		-- Tail fin
		makeSubPart(
			model,
			root,
			"TailFin",
			Vector3.new(0.22, 1.0, 0.7) * scale,
			CFrame.new(0, 0.15 * scale, 1.35 * scale) * CFrame.Angles(math.rad(15), 0, 0),
			accentColor,
			Enum.PartType.Wedge,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		-- Side fins
		makeSubPart(
			model,
			root,
			"FinL",
			Vector3.new(0.75, 0.18, 0.55) * scale,
			CFrame.new(-0.75 * scale, -0.15 * scale, -0.1 * scale)
				* CFrame.Angles(0, math.rad(25), math.rad(-15)),
			accentColor,
			Enum.PartType.Block,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"FinR",
			Vector3.new(0.75, 0.18, 0.55) * scale,
			CFrame.new(0.75 * scale, -0.15 * scale, -0.1 * scale)
				* CFrame.Angles(0, math.rad(-25), math.rad(15)),
			accentColor,
			Enum.PartType.Block,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		addEyes(CFrame.new(0, 0.08 * scale, -0.58 * scale), 0.36, 0.42)
	elseif mold.id == "star" then
		root.Size = Vector3.new(1.1, 0.55, 1.1) * scale
		for i = 0, 4 do
			local angle = (i / 5) * math.pi * 2
			local rayCFrame = CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -0.78 * scale)
			makeSubPart(
				model,
				root,
				`Point_{i}`,
				Vector3.new(0.55, 0.5, 0.9) * scale,
				rayCFrame,
				if i % 2 == 0 then mainColor else accentColor,
				Enum.PartType.Block,
				jellyMaterial,
				jellyTransparency,
				anchored
			)
		end
	elseif mold.id == "dino" then
		root.Size = Vector3.new(1.2, 1.5, 1.5) * scale
		local headOff = CFrame.new(0, 1.1 * scale, -0.55 * scale)
		makeSubPart(
			model,
			root,
			"Head",
			Vector3.new(0.95, 0.85, 1.25) * scale,
			headOff,
			mainColor,
			Enum.PartType.Block,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"Tail",
			Vector3.new(0.65, 0.65, 1.4) * scale,
			CFrame.new(0, -0.25 * scale, 1.15 * scale) * CFrame.Angles(math.rad(-12), 0, 0),
			accentColor,
			Enum.PartType.Block,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"Spike1",
			Vector3.new(0.22, 0.42, 0.38) * scale,
			CFrame.new(0, 0.8 * scale, 0.3 * scale),
			accentColor,
			Enum.PartType.Wedge,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"Spike2",
			Vector3.new(0.22, 0.36, 0.34) * scale,
			CFrame.new(0, 0.3 * scale, 0.72 * scale),
			accentColor,
			Enum.PartType.Wedge,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"LegL",
			Vector3.new(0.52, 0.65, 0.6) * scale,
			CFrame.new(-0.45 * scale, -0.82 * scale, 0),
			mainColor,
			Enum.PartType.Block,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		makeSubPart(
			model,
			root,
			"LegR",
			Vector3.new(0.52, 0.65, 0.6) * scale,
			CFrame.new(0.45 * scale, -0.82 * scale, 0),
			mainColor,
			Enum.PartType.Block,
			jellyMaterial,
			jellyTransparency,
			anchored
		)
		addEyes(headOff, 0.32, 0.48)
	elseif mold.id == "crown" then
		root.Shape = Enum.PartType.Cylinder
		root.Size = Vector3.new(0.7, 1.7, 1.7) * scale
		root.CFrame = spawnCFrame * CFrame.Angles(0, 0, math.rad(90))
		for i = 0, 4 do
			local angle = (i / 5) * math.pi * 2
			local spikeOff = CFrame.Angles(angle, 0, 0) * CFrame.new(0.65 * scale, 0.7 * scale, 0)
			makeSubPart(
				model,
				root,
				`Spike_{i}`,
				Vector3.new(0.55, 0.32, 0.32) * scale,
				spikeOff,
				mainColor,
				Enum.PartType.Block,
				jellyMaterial,
				jellyTransparency,
				anchored
			)
			makeSubPart(
				model,
				root,
				`Gem_{i}`,
				Vector3.new(0.3, 0.3, 0.3) * scale,
				spikeOff * CFrame.new(0.32 * scale, 0, 0),
				accentColor,
				Enum.PartType.Ball,
				Enum.Material.Neon,
				0.05,
				anchored
			)
		end
	end

	-- Coating visual trim & particles
	if coating.id ~= "none" then
		local pColor = rgbToColor3(coating.particleColor)
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "CoatingFX"
		emitter.Color = ColorSequence.new(pColor, Color3.fromRGB(255, 255, 255))
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.16 * scale),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Lifetime = NumberRange.new(0.5, 1.1)
		emitter.Rate = if coating.id == "gold_leaf" then 14 else 9
		emitter.Speed = NumberRange.new(0.8, 2.4)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.LightEmission = 0.65
		emitter.Parent = root

		if coating.id == "gold_leaf" then
			makeSubPart(
				model,
				root,
				"GoldRim",
				Vector3.new(1.55, 0.2, 1.38) * scale,
				CFrame.new(0, 0, 0),
				Color3.fromRGB(255, 212, 68),
				Enum.PartType.Block,
				Enum.Material.Metal,
				0.1,
				anchored
			)
		end
	end

	-- Mutation visual glow & sparkles
	if mutation then
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = rgbToColor3(mutation.color)
		sparkles.Parent = root

		local light = Instance.new("PointLight")
		light.Color = rgbToColor3(mutation.color)
		light.Range = 8 * scale
		light.Brightness = if mutation.id == "prismatic" then 1.1 else 0.7
		light.Parent = root
	end

	return model
end

return GummyVisuals
