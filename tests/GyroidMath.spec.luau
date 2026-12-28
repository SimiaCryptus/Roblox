--!strict

local GyroidConfig = require("../src/shared/GyroidConfig")
local GyroidField = require("../src/shared/GyroidField")
local MarchingCubes = require("../src/shared/MarchingCubes")
local Vec3 = require("../src/shared/Vec3")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "Toroidal wrapping and minimum-image distance are exact across positive and negative seams",
		fn = function()
			local w = 400
			assert(math.abs(GyroidField.wrapCoord(201, w) - -199) < 1e-9, "Expected +201 -> -199")
			assert(math.abs(GyroidField.wrapCoord(-201, w) - 199) < 1e-9, "Expected -201 -> +199")

			local a = Vec3.new(198, -197, 10)
			local b = Vec3.new(-199, 198, 14)
			local delta = GyroidField.torusDelta(a, b, w)
			assert(
				Vec3.approxEq(delta, Vec3.new(3, -5, 4), 1e-9),
				"Unexpected torus minimum-image delta"
			)

			local unwrapped = GyroidField.unwrapNear(b, a, w)
			assert(
				Vec3.approxEq(unwrapped, Vec3.new(201, -202, 14), 1e-9),
				"unwrapNear failed across seam"
			)
		end,
	},
	{
		name = "Gyroid field and analytical gradient are 100% periodic across all torus axes",
		fn = function()
			for _, mutId in GyroidConfig.MutatorOrder do
				local params = GyroidConfig.fieldParamsForMutator(mutId, 12.5)
				local w = params.torusSize
				local p = Vec3.new(37.4, -83.2, 141.9)
				local f0 = GyroidField.evaluate(p, params)
				local g0 = GyroidField.gradient(p, params)

				local shifted = Vec3.new(p.x + w, p.y - w, p.z + 2 * w)
				local f1 = GyroidField.evaluate(shifted, params)
				local g1 = GyroidField.gradient(shifted, params)

				assert(math.abs(f0 - f1) < 1e-9, `Field periodicity failed for mutator {mutId}`)
				assert(
					Vec3.approxEq(g0, g1, 1e-9),
					`Gradient periodicity failed for mutator {mutId}`
				)
			end
		end,
	},
	{
		name = "Analytical gradient matches central finite differences and normal handles critical points",
		fn = function()
			local params = GyroidField.defaultParams()
			local eps = 1e-4
			local samples = {
				Vec3.new(12, 45, -77),
				Vec3.new(-155, 19, 102),
				Vec3.new(0, 0, 0),
				Vec3.new(199.9, -199.9, 50),
			}

			for _, p in samples do
				local analytic = GyroidField.gradient(p, params)
				local dfdx = (
					GyroidField.evaluate(Vec3.new(p.x + eps, p.y, p.z), params)
					- GyroidField.evaluate(Vec3.new(p.x - eps, p.y, p.z), params)
				) / (2 * eps)
				local dfdy = (
					GyroidField.evaluate(Vec3.new(p.x, p.y + eps, p.z), params)
					- GyroidField.evaluate(Vec3.new(p.x, p.y - eps, p.z), params)
				) / (2 * eps)
				local dfdz = (
					GyroidField.evaluate(Vec3.new(p.x, p.y, p.z + eps), params)
					- GyroidField.evaluate(Vec3.new(p.x, p.y, p.z - eps), params)
				) / (2 * eps)

				assert(
					Vec3.approxEq(analytic, Vec3.new(dfdx, dfdy, dfdz), 1e-5),
					"Gradient mismatch vs finite diff"
				)
			end

			-- Critical maximum of sin(x)cos(y)+sin(y)cos(z)+sin(z)cos(x) occurs where grad = 0
			-- Check safe fallback when gradient is zero or near-zero
			local critScale = params.torusSize / (2 * math.pi * params.harmonicsX)
			-- At u = (pi/4, -pi/4, ...)? Check an exact critical point u = (3*pi/4, 7*pi/4, 3*pi/4)?
			-- Even simpler: check u = (pi/2, 0, -pi/2) -> grad_x = 0 - (-1)(1) = 1; check u = (pi/4, 7*pi/4, ...):
			-- At u = (pi/4, -pi/4, pi/4) no; at u where sin=cos: u = (pi/4, pi/4, pi/4): cx*cy - sz*sx = 0.5 - 0.5 = 0!
			local critPoint = Vec3.new(
				(math.pi * 0.25) * critScale,
				(math.pi * 0.25) * critScale,
				(math.pi * 0.25) * critScale
			)
			local critGrad = GyroidField.gradient(critPoint, params)
			assert(
				Vec3.mag(critGrad) < 1e-9,
				"Expected (pi/4, pi/4, pi/4) to be an exact critical point"
			)
			local fallback = Vec3.new(0, 0, 1)
			local safeN = GyroidField.normal(critPoint, params, fallback)
			assert(
				Vec3.isFinite(safeN) and math.abs(Vec3.mag(safeN) - 1) < 1e-6,
				"Critical normal must stay unit/finite"
			)
		end,
	},
	{
		name = "Newton surface projection converges onto f(p) = 0 within tolerance",
		fn = function()
			local params = GyroidField.defaultParams()
			for i = 1, 25 do
				local seed =
					Vec3.new((i * 73) % 400 - 200, (i * 137) % 400 - 200, (i * 199) % 400 - 200)
				local projected, unitNormal =
					GyroidField.projectToSurface(seed, params, Vec3.yAxis, 7)
				local residual = math.abs(GyroidField.evaluate(projected, params))
				assert(residual < 1e-5, `Newton projection residual too large: {residual}`)
				assert(
					math.abs(Vec3.mag(unitNormal) - 1) < 1e-6,
					"Projected normal is not unit length"
				)
				assert(
					projected.x >= -200 and projected.x < 200,
					"Projected point was not wrapped into canonical torus domain"
				)
			end
		end,
	},
	{
		name = "MarchingCubes extracts valid, outward-wound, surface-accurate triangles",
		fn = function()
			local params = GyroidField.defaultParams()
			local minCorner = Vec3.new(0, 0, 0)
			local mesh = MarchingCubes.extractChunk(minCorner, 200, 10, params)

			assert(
				#mesh.vertices > 200,
				`Expected non-trivial gyroid chunk mesh, got {#mesh.vertices} vertices`
			)
			assert(
				#mesh.triangles >= 600 and #mesh.triangles % 3 == 0,
				"Invalid triangle index buffer"
			)

			for i = 1, #mesh.vertices do
				local worldPos = Vec3.add(minCorner, mesh.vertices[i])
				local residual = math.abs(GyroidField.evaluate(worldPos, params))
				assert(residual < 1e-3, `Mesh vertex {i} drifted off f=0: residual={residual}`)
				local n = mesh.normals[i]
				assert(
					Vec3.isFinite(n) and math.abs(Vec3.mag(n) - 1) < 1e-5,
					"Invalid vertex normal"
				)
			end

			local triCount = #mesh.triangles // 3
			for t = 0, triCount - 1 do
				local i0 = mesh.triangles[t * 3 + 1]
				local i1 = mesh.triangles[t * 3 + 2]
				local i2 = mesh.triangles[t * 3 + 3]
				assert(i0 >= 1 and i0 <= #mesh.vertices, "Triangle index out of bounds")
				assert(i1 >= 1 and i1 <= #mesh.vertices, "Triangle index out of bounds")
				assert(i2 >= 1 and i2 <= #mesh.vertices, "Triangle index out of bounds")

				local v0 = mesh.vertices[i0]
				local v1 = mesh.vertices[i1]
				local v2 = mesh.vertices[i2]
				local faceNormal = Vec3.cross(Vec3.sub(v1, v0), Vec3.sub(v2, v0))
				local avgNormal =
					Vec3.add(Vec3.add(mesh.normals[i0], mesh.normals[i1]), mesh.normals[i2])
				assert(
					Vec3.dot(faceNormal, avgNormal) >= -1e-7,
					"Triangle winding faces inward instead of outward"
				)
			end
		end,
	},
}

return tests
