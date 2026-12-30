--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)

local CarSpawner = {}

export type CarVisualEntry = {
	carId: string,
	model: Model,
	chassis: Part,
	headlightL: Part,
	headlightR: Part,
	headlightSpot: SpotLight,
	taillightL: Part,
	taillightR: Part,
	tagLabel: TextLabel,
	lastPos: Vector3?,
	lastYaw: number?,
	lastMoving: boolean?,
	lastBraking: boolean?,
	lastNightLights: boolean?,
}

local function toColor3(rgb: Types.Rgb): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function weldCarPart(
	parent: Instance,
	chassis: Part,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.CFrame = chassis.CFrame * offset
	part.Parent = parent

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = chassis
	weld.Part1 = part
	weld.Parent = part
	return part
end

function CarSpawner.createCarsFolder(): Folder
	local existing = Workspace:FindFirstChild("ProceduralCars")
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "ProceduralCars"
	folder.Parent = Workspace
	return folder
end

function CarSpawner.spawnCar(
	folder: Folder,
	car: Types.Car,
	onInspectOwner: (player: Player, ownerCitizenId: string) -> ()
): CarVisualEntry
	local model = Instance.new("Model")
	model.Name = car.id .. "_" .. car.ownerName
	model:SetAttribute("CitizenId", car.ownerId)

	local bodyColor = toColor3(car.color)
	local trimColor = Color3.fromRGB(36, 40, 48)

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(4.4, 1.35, 8.6)
	chassis.Color = bodyColor
	chassis.Material = Enum.Material.SmoothPlastic
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	chassis.Anchored = true
	chassis.CanCollide = true
	chassis.CFrame = CFrame.new(car.position.x, 1.45, car.position.z)
		* CFrame.Angles(0, math.rad(car.facingYawDeg), 0)
	chassis.Parent = model
	model.PrimaryPart = chassis

	-- Bumpers (proud by 0.12 studs so zero coplanar faces with chassis!)
	weldCarPart(
		model,
		chassis,
		"FrontBumper",
		Vector3.new(4.56, 0.52, 0.45),
		CFrame.new(0, -0.35, -4.25),
		trimColor,
		Enum.Material.Metal,
		0
	)
	weldCarPart(
		model,
		chassis,
		"RearBumper",
		Vector3.new(4.56, 0.52, 0.45),
		CFrame.new(0, -0.35, 4.25),
		trimColor,
		Enum.Material.Metal,
		0
	)

	-- Semi-transparent tinted glass cabin + painted roof cap so the driving NPC is visible inside!
	weldCarPart(
		model,
		chassis,
		"GlassCabin",
		Vector3.new(3.9, 1.35, 4.4),
		CFrame.new(0, 1.35, 0.25),
		Color3.fromRGB(145, 195, 230),
		Enum.Material.Glass,
		0.45
	)
	weldCarPart(
		model,
		chassis,
		"RoofCap",
		Vector3.new(4.0, 0.22, 4.1),
		CFrame.new(0, 2.13, 0.25),
		bodyColor,
		Enum.Material.SmoothPlastic,
		0
	)

	-- 4 Wheels proud of chassis sides
	local wheelOffsets = {
		{ name = "WheelFL", x = -2.25, z = -2.65 },
		{ name = "WheelFR", x = 2.25, z = -2.65 },
		{ name = "WheelRL", x = -2.25, z = 2.65 },
		{ name = "WheelRR", x = 2.25, z = 2.65 },
	}
	for _, wSpec in wheelOffsets do
		local tire = weldCarPart(
			model,
			chassis,
			wSpec.name,
			Vector3.new(0.45, 1.5, 1.5),
			CFrame.new(wSpec.x, -0.45, wSpec.z),
			Color3.fromRGB(26, 28, 32),
			Enum.Material.Rubber,
			0
		)
		local hubOffset = if wSpec.x < 0 then -0.24 else 0.24
		weldCarPart(
			model,
			tire,
			wSpec.name .. "_Rim",
			Vector3.new(0.08, 0.85, 0.85),
			CFrame.new(hubOffset, 0, 0),
			Color3.fromRGB(196, 204, 214),
			Enum.Material.Metal,
			0
		)
	end

	-- Headlights & Rear Brake Lights
	local headlightL = weldCarPart(
		model,
		chassis,
		"HeadlightL",
		Vector3.new(0.85, 0.4, 0.16),
		CFrame.new(-1.45, 0.15, -4.32),
		Color3.fromRGB(230, 226, 204),
		Enum.Material.SmoothPlastic,
		0
	)
	local headlightR = weldCarPart(
		model,
		chassis,
		"HeadlightR",
		Vector3.new(0.85, 0.4, 0.16),
		CFrame.new(1.45, 0.15, -4.32),
		Color3.fromRGB(230, 226, 204),
		Enum.Material.SmoothPlastic,
		0
	)

	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Range = 36
	spot.Angle = 58
	spot.Brightness = 1.8
	spot.Color = Color3.fromRGB(255, 244, 206)
	spot.Enabled = false
	spot.Parent = chassis

	local taillightL = weldCarPart(
		model,
		chassis,
		"TaillightL",
		Vector3.new(0.9, 0.36, 0.16),
		CFrame.new(-1.45, 0.15, 4.32),
		Color3.fromRGB(132, 34, 38),
		Enum.Material.SmoothPlastic,
		0
	)
	local taillightR = weldCarPart(
		model,
		chassis,
		"TaillightR",
		Vector3.new(0.9, 0.36, 0.16),
		CFrame.new(1.45, 0.15, 4.32),
		Color3.fromRGB(132, 34, 38),
		Enum.Material.SmoothPlastic,
		0
	)

	-- Clicking a car opens its owner's Diagnostic Report too!
	local click = Instance.new("ClickDetector")
	click.MaxActivationDistance = 28
	click.Parent = model
	click.MouseClick:Connect(function(player: Player)
		onInspectOwner(player, car.ownerId)
	end)

	-- Compact Car ID & Driver Tag
	local bGui = Instance.new("BillboardGui")
	bGui.Name = "CarTag"
	bGui.Adornee = chassis
	bGui.Size = UDim2.fromOffset(148, 24)
	bGui.StudsOffset = Vector3.new(0, 3.1, 0)
	bGui.MaxDistance = 46
	bGui.AlwaysOnTop = false
	bGui.Parent = model

	local tagLabel = Instance.new("TextLabel")
	tagLabel.Size = UDim2.fromScale(1, 1)
	tagLabel.BackgroundColor3 = Color3.fromRGB(18, 22, 30)
	tagLabel.BackgroundTransparency = 0.28
	tagLabel.BorderSizePixel = 0
	tagLabel.Font = Enum.Font.Code
	tagLabel.Text = string.format("%s • %s", car.id, car.ownerName)
	tagLabel.TextColor3 = Color3.fromRGB(212, 226, 244)
	tagLabel.TextSize = 10
	tagLabel.TextTruncate = Enum.TextTruncate.AtEnd
	tagLabel.Parent = bGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = tagLabel

	model.Parent = folder

	return {
		carId = car.id,
		model = model,
		chassis = chassis,
		headlightL = headlightL,
		headlightR = headlightR,
		headlightSpot = spot,
		taillightL = taillightL,
		taillightR = taillightR,
		tagLabel = tagLabel,
		lastPos = nil,
		lastYaw = nil,
		lastMoving = nil,
		lastBraking = nil,
		lastNightLights = nil,
	}
end

function CarSpawner.updateCarVisual(entry: CarVisualEntry, car: Types.Car, minuteOfDay: number)
	local targetPos = Vector3.new(car.position.x, 1.45, car.position.z)
	local yaw = car.facingYawDeg

	local needsMove = entry.lastPos == nil
		or entry.lastYaw == nil
		or (entry.lastPos - targetPos).Magnitude > 0.005
		or math.abs(entry.lastYaw - yaw) > 0.1

	if needsMove then
		entry.chassis.CFrame = CFrame.new(targetPos) * CFrame.Angles(0, math.rad(yaw), 0)
		entry.lastPos = targetPos
		entry.lastYaw = yaw
	end

	local isNight = (minuteOfDay >= 1110 or minuteOfDay < 375)
	local headlightsActive = car.isMoving and isNight

	if entry.lastMoving ~= car.isMoving or entry.lastNightLights ~= headlightsActive then
		entry.lastMoving = car.isMoving
		entry.lastNightLights = headlightsActive
		local hlMat = if car.isMoving then Enum.Material.Neon else Enum.Material.SmoothPlastic
		local hlColor = if car.isMoving
			then Color3.fromRGB(255, 248, 214)
			else Color3.fromRGB(210, 208, 196)
		entry.headlightL.Material = hlMat
		entry.headlightR.Material = hlMat
		entry.headlightL.Color = hlColor
		entry.headlightR.Color = hlColor
		entry.headlightSpot.Enabled = headlightsActive
	end

	if entry.lastBraking ~= car.isBraking or entry.lastMoving ~= car.isMoving then
		entry.lastBraking = car.isBraking
		local tlMat = if car.isMoving or car.isBraking
			then Enum.Material.Neon
			else Enum.Material.SmoothPlastic
		local tlColor = if car.isBraking
			then Color3.fromRGB(255, 58, 58)
			elseif car.isMoving then Color3.fromRGB(212, 64, 64)
			else Color3.fromRGB(118, 32, 36)
		entry.taillightL.Material = tlMat
		entry.taillightR.Material = tlMat
		entry.taillightL.Color = tlColor
		entry.taillightR.Color = tlColor
	end
end

return CarSpawner
