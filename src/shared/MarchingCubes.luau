--!strict

local GyroidField = require("./GyroidField")
local Types = require("./Types")
local Vec3 = require("./Vec3")

type Vec3 = Types.Vec3
type ColorRGB = Types.ColorRGB
type FieldParams = Types.FieldParams
type MeshBuffer = Types.MeshBuffer

-- Kuhn 6-tetrahedra decomposition of a unit cube [0,1]^3 sharing the main diagonal (0 -> 7).
-- Cube corner numbering:
--   0:(0,0,0), 1:(1,0,0), 2:(1,1,0), 3:(0,1,0),
--   4:(0,0,1), 5:(1,0,1), 6:(1,1,1), 7:(0,1,1)
-- wait: let main diagonal be 0:(0,0,0) -> 6:(1,1,1) so all 6 permutations of (+x, +y, +z) match!
-- Path 1 (+x,+y,+z): 0 -> 1 -> 2 -> 6
-- Path 2 (+x,+z,+y): 0 -> 1 -> 5 -> 6
-- Path 3 (+y,+x,+z): 0 -> 3 -> 2 -> 6
-- Path 4 (+y,+z,+x): 0 -> 3 -> 7 -> 6
-- Path 5 (+z,+x,+y): 0 -> 4 -> 5 -> 6
-- Path 6 (+z,+y,+x): 0 -> 4 -> 7 -> 6
-- Every cube face diagonal is split identically across adjacent cubes and periodic chunk seams!
local CORNER_OFFSETS = {
	{ 0, 0, 0 }, -- 1 (idx 0)
	{ 1, 0, 0 }, -- 2 (idx 1)
	{ 1, 1, 0 }, -- 3 (idx 2)
	{ 0, 1, 0 }, -- 4 (idx 3)
	{ 0, 0, 1 }, -- 5 (idx 4)
	{ 1, 0, 1 }, -- 6 (idx 5)
	{ 1, 1, 1 }, -- 7 (idx 6)
	{ 0, 1, 1 }, -- 8 (idx 7)
}

local TETRAHEDRA = {
	{ 1, 2, 3, 7 },
	{ 1, 2, 6, 7 },
	{ 1, 4, 3, 7 },
	{ 1, 4, 8, 7 },
	{ 1, 5, 6, 7 },
	{ 1, 5, 8, 7 },
}

local MarchingCubes = {}

local function edgeVertexKey(
	ax: number,
	ay: number,
	az: number,
	bx: number,
	by: number,
	bz: number
): string
	if ax > bx or (ax == bx and (ay > by or (ay == by and az > bz))) then
		ax, bx = bx, ax
		ay, by = by, ay
		az, bz = bz, az
	end
	return `{ax},{ay},{az}:{bx},{by},{bz}`
end

-- Polishes an edge-interpolated isosurface crossing onto f(p) = 0 along the gradient (2 Newton steps)
local function polishCrossing(p: Vec3, params: FieldParams): Vec3
	local cur = p
	for _ = 1, 2 do
		local val = GyroidField.evaluate(cur, params)
		if math.abs(val) < 1e-6 then
			break
		end
		local g = GyroidField.gradient(cur, params)
		local gMagSq = Vec3.magSq(g)
		if gMagSq > 1e-10 then
			cur = Vec3.addScaled(cur, g, -val / gMagSq)
		end
	end
	return cur
end

-- Extracts a watertight, outward-wound isosurface mesh for the axis-aligned box
-- [minCorner, minCorner + Vector3(chunkSize, chunkSize, chunkSize)] in chunk-local coordinates [0, chunkSize]^3.
function MarchingCubes.extractChunk(
	minCornerWorld: Vec3,
	chunkSize: number,
	subdivisions: number,
	params: FieldParams
): MeshBuffer
	local n = math.max(2, math.floor(subdivisions))
	local step = chunkSize / n
	local stride = n + 1
	local strideSq = stride * stride

	-- Pre-sample scalar field at (n + 1)^3 lattice points
	local gridValues = table.create(stride * stride * stride, 0)
	for iz = 0, n do
		local wz = minCornerWorld.z + iz * step
		for iy = 0, n do
			local wy = minCornerWorld.y + iy * step
			for ix = 0, n do
				local wx = minCornerWorld.x + ix * step
				local flatIdx = iz * strideSq + iy * stride + ix + 1
				gridValues[flatIdx] = GyroidField.evaluate({ x = wx, y = wy, z = wz }, params)
			end
		end
	end

	local vertices: { Vec3 } = {}
	local normals: { Vec3 } = {}
	local colors: { ColorRGB } = {}
	local triangles: { number } = {}
	local edgeCache: { [string]: number } = {}

	local function getOrCreateEdgeVertex(
		ax: number,
		ay: number,
		az: number,
		va: number,
		bx: number,
		by: number,
		bz: number,
		vb: number
	): number
		local key = edgeVertexKey(ax, ay, az, bx, by, bz)
		local existing = edgeCache[key]
		if existing ~= nil then
			return existing
		end

		local denom = va - vb
		local t = if math.abs(denom) > 1e-9 then math.clamp(va / denom, 0, 1) else 0.5

		local localPos: Vec3 = {
			x = (ax + (bx - ax) * t) * step,
			y = (ay + (by - ay) * t) * step,
			z = (az + (bz - az) * t) * step,
		}
		local worldRaw = Vec3.add(minCornerWorld, localPos)
		local worldPolished = polishCrossing(worldRaw, params)
		local polishedLocal = Vec3.sub(worldPolished, minCornerWorld)

		local unitNormal = GyroidField.normal(worldPolished, params, Vec3.yAxis)
		local color = GyroidField.surfaceColor(worldPolished, unitNormal, params.torusSize)

		local newIndex = #vertices + 1
		vertices[newIndex] = polishedLocal
		normals[newIndex] = unitNormal
		colors[newIndex] = color
		edgeCache[key] = newIndex
		return newIndex
	end

	local function emitTriangle(i0: number, i1: number, i2: number)
		if i0 == i1 or i1 == i2 or i0 == i2 then
			return
		end
		local v0 = vertices[i0]
		local v1 = vertices[i1]
		local v2 = vertices[i2]
		local faceNormal = Vec3.cross(Vec3.sub(v1, v0), Vec3.sub(v2, v0))
		local avgAnalyticNormal = Vec3.add(Vec3.add(normals[i0], normals[i1]), normals[i2])

		-- Enforce outward winding aligned with +grad(f) (pointing from f < 0 solid into f > 0 air)
		if Vec3.dot(faceNormal, avgAnalyticNormal) < 0 then
			i1, i2 = i2, i1
		end

		local base = #triangles
		triangles[base + 1] = i0
		triangles[base + 2] = i1
		triangles[base + 3] = i2
	end

	local cornerCoordsX = table.create(8, 0)
	local cornerCoordsY = table.create(8, 0)
	local cornerCoordsZ = table.create(8, 0)
	local cornerVals = table.create(8, 0)

	local insideList = table.create(4, 0)
	local outsideList = table.create(4, 0)

	for iz = 0, n - 1 do
		for iy = 0, n - 1 do
			for ix = 0, n - 1 do
				local allPos = true
				local allNeg = true
				for c = 1, 8 do
					local off = CORNER_OFFSETS[c]
					local gx = ix + off[1]
					local gy = iy + off[2]
					local gz = iz + off[3]
					local val = gridValues[gz * strideSq + gy * stride + gx + 1]
					cornerCoordsX[c] = gx
					cornerCoordsY[c] = gy
					cornerCoordsZ[c] = gz
					cornerVals[c] = val
					if val <= 0 then
						allPos = false
					else
						allNeg = false
					end
				end

				if not allPos and not allNeg then
					for tIdx = 1, 6 do
						local tet = TETRAHEDRA[tIdx]
						local inCount = 0
						local outCount = 0
						for k = 1, 4 do
							local c = tet[k]
							if cornerVals[c] <= 0 then
								inCount += 1
								insideList[inCount] = c
							else
								outCount += 1
								outsideList[outCount] = c
							end
						end

						if inCount == 1 and outCount == 3 then
							local a = insideList[1]
							local b0, b1, b2 = outsideList[1], outsideList[2], outsideList[3]
							local e0 = getOrCreateEdgeVertex(
								cornerCoordsX[a],
								cornerCoordsY[a],
								cornerCoordsZ[a],
								cornerVals[a],
								cornerCoordsX[b0],
								cornerCoordsY[b0],
								cornerCoordsZ[b0],
								cornerVals[b0]
							)
							local e1 = getOrCreateEdgeVertex(
								cornerCoordsX[a],
								cornerCoordsY[a],
								cornerCoordsZ[a],
								cornerVals[a],
								cornerCoordsX[b1],
								cornerCoordsY[b1],
								cornerCoordsZ[b1],
								cornerVals[b1]
							)
							local e2 = getOrCreateEdgeVertex(
								cornerCoordsX[a],
								cornerCoordsY[a],
								cornerCoordsZ[a],
								cornerVals[a],
								cornerCoordsX[b2],
								cornerCoordsY[b2],
								cornerCoordsZ[b2],
								cornerVals[b2]
							)
							emitTriangle(e0, e1, e2)
						elseif inCount == 3 and outCount == 1 then
							local b = outsideList[1]
							local a0, a1, a2 = insideList[1], insideList[2], insideList[3]
							local e0 = getOrCreateEdgeVertex(
								cornerCoordsX[a0],
								cornerCoordsY[a0],
								cornerCoordsZ[a0],
								cornerVals[a0],
								cornerCoordsX[b],
								cornerCoordsY[b],
								cornerCoordsZ[b],
								cornerVals[b]
							)
							local e1 = getOrCreateEdgeVertex(
								cornerCoordsX[a1],
								cornerCoordsY[a1],
								cornerCoordsZ[a1],
								cornerVals[a1],
								cornerCoordsX[b],
								cornerCoordsY[b],
								cornerCoordsZ[b],
								cornerVals[b]
							)
							local e2 = getOrCreateEdgeVertex(
								cornerCoordsX[a2],
								cornerCoordsY[a2],
								cornerCoordsZ[a2],
								cornerVals[a2],
								cornerCoordsX[b],
								cornerCoordsY[b],
								cornerCoordsZ[b],
								cornerVals[b]
							)
							emitTriangle(e0, e1, e2)
						elseif inCount == 2 and outCount == 2 then
							local a0, a1 = insideList[1], insideList[2]
							local b0, b1 = outsideList[1], outsideList[2]
							local e00 = getOrCreateEdgeVertex(
								cornerCoordsX[a0],
								cornerCoordsY[a0],
								cornerCoordsZ[a0],
								cornerVals[a0],
								cornerCoordsX[b0],
								cornerCoordsY[b0],
								cornerCoordsZ[b0],
								cornerVals[b0]
							)
							local e01 = getOrCreateEdgeVertex(
								cornerCoordsX[a0],
								cornerCoordsY[a0],
								cornerCoordsZ[a0],
								cornerVals[a0],
								cornerCoordsX[b1],
								cornerCoordsY[b1],
								cornerCoordsZ[b1],
								cornerVals[b1]
							)
							local e10 = getOrCreateEdgeVertex(
								cornerCoordsX[a1],
								cornerCoordsY[a1],
								cornerCoordsZ[a1],
								cornerVals[a1],
								cornerCoordsX[b0],
								cornerCoordsY[b0],
								cornerCoordsZ[b0],
								cornerVals[b0]
							)
							local e11 = getOrCreateEdgeVertex(
								cornerCoordsX[a1],
								cornerCoordsY[a1],
								cornerCoordsZ[a1],
								cornerVals[a1],
								cornerCoordsX[b1],
								cornerCoordsY[b1],
								cornerCoordsZ[b1],
								cornerVals[b1]
							)
							emitTriangle(e00, e01, e11)
							emitTriangle(e00, e11, e10)
						end
					end
				end
			end
		end
	end

	return {
		vertices = vertices,
		normals = normals,
		colors = colors,
		triangles = triangles,
	}
end

return MarchingCubes
