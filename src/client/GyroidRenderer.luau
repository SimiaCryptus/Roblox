--!strict

local AssetService = game:GetService("AssetService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GyroidConfig = require(ReplicatedStorage.Shared.GyroidConfig)
local GyroidField = require(ReplicatedStorage.Shared.GyroidField)
local MarchingCubes = require(ReplicatedStorage.Shared.MarchingCubes)
local Types = require(ReplicatedStorage.Shared.Types)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)

type Vec3 = Types.Vec3
type ColorRGB = Types.ColorRGB
type FieldParams = Types.FieldParams
type MeshBuffer = Types.MeshBuffer

export type GyroidRendererHandle = {
	rebuild: (self: GyroidRendererHandle, params: FieldParams) -> (),
	requestAsyncRebuild: (self: GyroidRendererHandle, params: FieldParams) -> (),
	updateFocus: (
		self: GyroidRendererHandle,
		focusPos: Vec3,
		surfaceNormal: Vec3,
		grounded: boolean,
		params: FieldParams
	) -> (),
	destroy: (self: GyroidRendererHandle) -> (),
}

type CanonicalTemplate = {
	isMeshPart: boolean,
	meshPart: MeshPart?,
	fixedMesh: EditableMesh?,
	centerOffset: Vector3,
	fallbackModel: Model?,
}

local GyroidRenderer = {}

local function toVector3(v: Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

local function toColor3(c: ColorRGB): Color3
	return Color3.new(c.r, c.g, c.b)
end

-- Fallback wedge triangle builder used only if EditableMesh creation is disabled in a restricted environment
local function addTriangleWedges(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	color: Color3
)
	local ab = b - a
	local ac = c - a
	local bc = c - b

	local abd = ab:Dot(ab)
	local acd = ac:Dot(ac)
	local bcd = bc:Dot(bc)

	if abd > acd and abd > bcd then
		a, c = c, a
	elseif bcd > abd and bcd > acd then
		a, b = b, a
	end

	ab = b - a
	ac = c - a
	bc = c - b

	local normal = ac:Cross(ab)
	if normal.Magnitude < 1e-5 then
		return
	end
	local right = normal.Unit
	local up = bc:Cross(right)
	if up.Magnitude < 1e-5 then
		return
	end
	up = up.Unit
	local back = bc.Unit

	local height = math.abs(ab:Dot(up))
	local len1 = math.abs(ab:Dot(back))
	local len2 = math.abs(ac:Dot(back))

	if height > 1e-3 and len1 > 1e-3 then
		local w1 = Instance.new("WedgePart")
		w1.Anchored = true
		w1.CanCollide = false
		w1.CanQuery = false
		w1.CanTouch = false
		w1.Material = Enum.Material.SmoothPlastic
		w1.Color = color
		w1.Size = Vector3.new(0.25, height, len1)
		w1.CFrame = CFrame.fromMatrix((a + b) * 0.5, right, up, back)
		w1.Parent = parent
	end

	if height > 1e-3 and len2 > 1e-3 then
		local w2 = Instance.new("WedgePart")
		w2.Anchored = true
		w2.CanCollide = false
		w2.CanQuery = false
		w2.CanTouch = false
		w2.Material = Enum.Material.SmoothPlastic
		w2.Color = color
		w2.Size = Vector3.new(0.25, height, len2)
		w2.CFrame = CFrame.fromMatrix((a + c) * 0.5, -right, up, -back)
		w2.Parent = parent
	end
end

local function buildEditableMeshTemplate(mesh: MeshBuffer): (MeshPart?, EditableMesh?, Vector3)
	if #mesh.triangles < 3 then
		return nil, nil, Vector3.zero
	end

	local tempMutable: EditableMesh? = nil
	local tempFixed: EditableMesh? = nil

	local ok, resultPart, resultFixed, centerVec = pcall(function()
		local em: EditableMesh? = AssetService:CreateEditableMesh()
		if em == nil then
			error("AssetService:CreateEditableMesh() returned nil (EditableMesh budget exhausted)")
		end
		local mutable = em :: EditableMesh
		tempMutable = mutable

		local vertexIds = table.create(#mesh.vertices, 0)
		local normalIds = table.create(#mesh.normals, 0)
		local colorIds = table.create(#mesh.colors, 0)

		for i = 1, #mesh.vertices do
			vertexIds[i] = mutable:AddVertex(toVector3(mesh.vertices[i]))
			normalIds[i] = mutable:AddNormal(toVector3(mesh.normals[i]))
			colorIds[i] = mutable:AddColor(toColor3(mesh.colors[i]), 1)
		end

		local triCount = #mesh.triangles // 3
		for t = 0, triCount - 1 do
			local base = t * 3
			local i0 = mesh.triangles[base + 1]
			local i1 = mesh.triangles[base + 2]
			local i2 = mesh.triangles[base + 3]
			local faceId = mutable:AddTriangle(vertexIds[i0], vertexIds[i1], vertexIds[i2])
			mutable:SetFaceNormals(faceId, { normalIds[i0], normalIds[i1], normalIds[i2] })
			mutable:SetFaceColors(faceId, { colorIds[i0], colorIds[i1], colorIds[i2] })
		end

		local center = mutable:GetCenter()

		-- Freeze into a compact FixedSize EditableMesh and immediately destroy the heavy unbounded builder
		local fixed: EditableMesh? =
			AssetService:CreateEditableMeshAsync(Content.fromObject(mutable), { FixedSize = true })
		mutable:Destroy()
		tempMutable = nil

		if fixed == nil then
			error("AssetService:CreateEditableMeshAsync({ FixedSize = true }) returned nil")
		end
		local frozen = fixed :: EditableMesh
		tempFixed = frozen

		local meshPart = AssetService:CreateMeshPartAsync(Content.fromObject(frozen), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
		})
		meshPart.Anchored = true
		meshPart.CanCollide = false
		meshPart.CanTouch = false
		meshPart.CanQuery = true
		meshPart.CastShadow = true
		meshPart.Material = Enum.Material.SmoothPlastic
		meshPart.Reflectance = 0.08
		return meshPart, frozen, center
	end)

	if tempMutable ~= nil then
		(tempMutable :: EditableMesh):Destroy()
	end

	if ok and resultPart ~= nil then
		return resultPart, resultFixed, centerVec
	end

	if tempFixed ~= nil then
		(tempFixed :: EditableMesh):Destroy()
	end
	warn(
		"[GyroidRenderer] EditableMesh unavailable, falling back to WedgePart triangles:",
		resultPart
	)
	return nil, nil, Vector3.zero
end

local function buildFallbackTemplate(mesh: MeshBuffer): Model
	local model = Instance.new("Model")
	local triCount = #mesh.triangles // 3
	for t = 0, triCount - 1 do
		local base = t * 3
		local i0 = mesh.triangles[base + 1]
		local i1 = mesh.triangles[base + 2]
		local i2 = mesh.triangles[base + 3]
		local c0 = mesh.colors[i0]
		addTriangleWedges(
			model,
			toVector3(mesh.vertices[i0]),
			toVector3(mesh.vertices[i1]),
			toVector3(mesh.vertices[i2]),
			toColor3(c0)
		)
	end
	return model
end

function GyroidRenderer.configureAtmosphere()
	Lighting.Ambient = Color3.fromRGB(78, 86, 122)
	Lighting.OutdoorAmbient = Color3.fromRGB(108, 122, 165)
	Lighting.Brightness = 2.4
	Lighting.ColorShift_Top = Color3.fromRGB(220, 242, 255)
	Lighting.ClockTime = 14.5

	local existingAtmo = Lighting:FindFirstChild("GyroidAtmosphere")
	local atmo: Atmosphere
	if existingAtmo and existingAtmo:IsA("Atmosphere") then
		atmo = existingAtmo
	else
		atmo = Instance.new("Atmosphere")
		atmo.Name = "GyroidAtmosphere"
		atmo.Parent = Lighting
	end
	-- Softly blends the outer edge of the 3x3x3 sliding chunk lattice (radius 200-400 studs)
	atmo.Density = 0.34
	atmo.Offset = 0.15
	atmo.Color = Color3.fromRGB(24, 30, 58)
	atmo.Decay = Color3.fromRGB(48, 26, 82)
	atmo.Glare = 0.2
	atmo.Haze = 1.6
end

function GyroidRenderer.new(initialParams: FieldParams): GyroidRendererHandle
	GyroidRenderer.configureAtmosphere()

	local rootFolder = Instance.new("Folder")
	rootFolder.Name = "GyroidClientWorld"
	rootFolder.Parent = Workspace

	local latticeFolder = Instance.new("Folder")
	latticeFolder.Name = "ToroidalLattice"
	latticeFolder.Parent = rootFolder

	-- Projected drop-shadow ring on the nearest surface below an airborne player
	local dropRing = Instance.new("Part")
	dropRing.Name = "AirDropRing"
	dropRing.Shape = Enum.PartType.Cylinder
	dropRing.Anchored = true
	dropRing.CanCollide = false
	dropRing.CanQuery = false
	dropRing.CanTouch = false
	dropRing.Material = Enum.Material.Neon
	dropRing.Color = Color3.fromRGB(90, 245, 255)
	dropRing.Size = Vector3.new(0.22, 5.2, 5.2)
	dropRing.Transparency = 1
	dropRing.Parent = rootFolder

	local chunksPerAxis = GyroidConfig.CanonicalChunksPerAxis
	local torusSize = initialParams.torusSize
	local chunkSize = torusSize / chunksPerAxis

	local templates: { [string]: CanonicalTemplate } = {}
	local activeUniqueX = 1
	local activeUniqueY = 1
	local activeUniqueZ = 1
	local activeClones: { Instance } = {}
	local currentCenterCellX: number? = nil
	local currentCenterCellY: number? = nil
	local currentCenterCellZ: number? = nil
	local rebuildGeneration = 0
	local asyncRebuildBusy = false
	local destroyed = false

	local function uniqueCountsForParams(params: FieldParams): (number, number, number)
		local ux = if params.harmonicsX % chunksPerAxis == 0 then 1 else chunksPerAxis
		local uy = if params.harmonicsY % chunksPerAxis == 0 then 1 else chunksPerAxis
		local uz = if params.harmonicsZ % chunksPerAxis == 0 then 1 else chunksPerAxis
		return ux, uy, uz
	end

	local function templateKey(ix: number, iy: number, iz: number): string
		local cx = ix % activeUniqueX
		local cy = iy % activeUniqueY
		local cz = iz % activeUniqueZ
		return `{cx},{cy},{cz}`
	end

	local function clearLattice()
		for _, inst in activeClones do
			inst:Destroy()
		end
		table.clear(activeClones)
	end

	local function destroyTemplateMap(map: { [string]: CanonicalTemplate })
		for _, tpl in map do
			if tpl.meshPart then
				tpl.meshPart:Destroy()
			end
			if tpl.fixedMesh then
				tpl.fixedMesh:Destroy()
			end
			if tpl.fallbackModel then
				tpl.fallbackModel:Destroy()
			end
		end
		table.clear(map)
	end

	local function clearTemplates()
		destroyTemplateMap(templates)
	end

	local function populateLatticeAround(cellX: number, cellY: number, cellZ: number)
		clearLattice()
		currentCenterCellX = cellX
		currentCenterCellY = cellY
		currentCenterCellZ = cellZ

		-- 3x3x3 sliding window of 200-stud chunks = seamless 600x600x600 view volume centered on player
		for dz = -1, 1 do
			for dy = -1, 1 do
				for dx = -1, 1 do
					local gx = cellX + dx
					local gy = cellY + dy
					local gz = cellZ + dz
					local tpl = templates[templateKey(gx, gy, gz)]
					if tpl ~= nil then
						local cellWorldMin =
							Vector3.new(gx * chunkSize, gy * chunkSize, gz * chunkSize)
						if tpl.isMeshPart and tpl.meshPart ~= nil then
							local clone = tpl.meshPart:Clone()
							clone.Name = `GyroidChunk_{gx}_{gy}_{gz}`
							clone.CFrame = CFrame.new(cellWorldMin + tpl.centerOffset)
							clone.Parent = latticeFolder
							table.insert(activeClones, clone)
						elseif tpl.fallbackModel ~= nil then
							local clone = tpl.fallbackModel:Clone()
							clone.Name = `GyroidFallback_{gx}_{gy}_{gz}`
							for _, desc in clone:GetDescendants() do
								if desc:IsA("BasePart") then
									desc.CFrame = desc.CFrame + cellWorldMin
								end
							end
							clone.Parent = latticeFolder
							table.insert(activeClones, clone)
						end
					end
				end
			end
		end
	end

	local function generateTemplateMap(
		params: FieldParams
	): ({ [string]: CanonicalTemplate }, number, number, number)
		local targetChunkSize = params.torusSize / chunksPerAxis
		local ux, uy, uz = uniqueCountsForParams(params)
		local newTemplates: { [string]: CanonicalTemplate } = {}
		local useEditableMesh = true

		-- Only build unique periodic cells (1 mesh for symmetric 2x2x2 harmonics, 2 meshes for Cathedral!)
		for cz = 0, uz - 1 do
			for cy = 0, uy - 1 do
				for cx = 0, ux - 1 do
					local minCorner: Vec3 = {
						x = cx * targetChunkSize,
						y = cy * targetChunkSize,
						z = cz * targetChunkSize,
					}
					local subdiv = if useEditableMesh
						then GyroidConfig.ChunkSubdivisions
						else GyroidConfig.FallbackChunkSubdivisions
					local meshBuf =
						MarchingCubes.extractChunk(minCorner, targetChunkSize, subdiv, params)

					local key = `{cx},{cy},{cz}`
					if useEditableMesh then
						local mp, frozenMesh, centerOffset = buildEditableMeshTemplate(meshBuf)
						if mp ~= nil then
							newTemplates[key] = {
								isMeshPart = true,
								meshPart = mp,
								fixedMesh = frozenMesh,
								centerOffset = centerOffset,
								fallbackModel = nil,
							}
						else
							useEditableMesh = false
							local coarseBuf = MarchingCubes.extractChunk(
								minCorner,
								targetChunkSize,
								GyroidConfig.FallbackChunkSubdivisions,
								params
							)
							newTemplates[key] = {
								isMeshPart = false,
								meshPart = nil,
								fixedMesh = nil,
								centerOffset = Vector3.zero,
								fallbackModel = buildFallbackTemplate(coarseBuf),
							}
						end
					else
						newTemplates[key] = {
							isMeshPart = false,
							meshPart = nil,
							fixedMesh = nil,
							centerOffset = Vector3.zero,
							fallbackModel = buildFallbackTemplate(meshBuf),
						}
					end
				end
			end
		end

		return newTemplates, ux, uy, uz
	end

	local function commitTemplateMap(
		newTemplates: { [string]: CanonicalTemplate },
		ux: number,
		uy: number,
		uz: number,
		params: FieldParams
	)
		local oldTemplates = templates
		templates = newTemplates
		activeUniqueX = ux
		activeUniqueY = uy
		activeUniqueZ = uz
		torusSize = params.torusSize
		chunkSize = torusSize / chunksPerAxis

		local cx = currentCenterCellX or -1
		local cy = currentCenterCellY or -1
		local cz = currentCenterCellZ or -1
		populateLatticeAround(cx, cy, cz)
		destroyTemplateMap(oldTemplates)
	end

	local handle = {} :: GyroidRendererHandle

	function handle:rebuild(params: FieldParams)
		rebuildGeneration += 1
		local myGen = rebuildGeneration
		local built, ux, uy, uz = generateTemplateMap(params)
		if destroyed or myGen ~= rebuildGeneration then
			destroyTemplateMap(built)
			return
		end
		commitTemplateMap(built, ux, uy, uz, params)
	end

	-- Non-blocking background rebuild safe to call from RenderStepped (used by Breathing Manifold)
	function handle:requestAsyncRebuild(params: FieldParams)
		if asyncRebuildBusy or destroyed then
			return
		end
		asyncRebuildBusy = true
		rebuildGeneration += 1
		local myGen = rebuildGeneration
		task.spawn(function()
			local built, ux, uy, uz = generateTemplateMap(params)
			asyncRebuildBusy = false
			if destroyed or myGen ~= rebuildGeneration then
				destroyTemplateMap(built)
				return
			end
			commitTemplateMap(built, ux, uy, uz, params)
		end)
	end

	function handle:updateFocus(
		focusPos: Vec3,
		surfaceNormal: Vec3,
		grounded: boolean,
		params: FieldParams
	)
		local cellX = math.floor(focusPos.x / chunkSize)
		local cellY = math.floor(focusPos.y / chunkSize)
		local cellZ = math.floor(focusPos.z / chunkSize)

		if
			cellX ~= currentCenterCellX
			or cellY ~= currentCenterCellY
			or cellZ ~= currentCenterCellZ
		then
			populateLatticeAround(cellX, cellY, cellZ)
		end

		if grounded then
			dropRing.Transparency = 1
		else
			local projected, projNormal =
				GyroidField.projectToSurface(focusPos, params, surfaceNormal, 4)
			local nearSurface = GyroidField.unwrapNear(projected, focusPos, params.torusSize)
			local airGap = Vec3.dist(focusPos, nearSurface)
			local ringPos = toVector3(Vec3.addScaled(nearSurface, projNormal, 0.2))
			local upVec = toVector3(projNormal)
			local refAxis = if math.abs(upVec.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
			local forward = refAxis:Cross(upVec).Unit
			local back = -forward
			-- Cylinder X axis is cylinder height
			dropRing.CFrame = CFrame.fromMatrix(ringPos, upVec, forward, back)
			local scale = math.clamp(5.6 - airGap * 0.06, 2.2, 5.6)
			dropRing.Size = Vector3.new(0.22, scale, scale)
			dropRing.Transparency = math.clamp(0.2 + airGap * 0.01, 0.2, 0.78)
		end
	end

	function handle:destroy()
		destroyed = true
		rebuildGeneration += 1
		clearLattice()
		clearTemplates()
		rootFolder:Destroy()
	end

	handle:rebuild(initialParams)
	return handle
end

return GyroidRenderer
