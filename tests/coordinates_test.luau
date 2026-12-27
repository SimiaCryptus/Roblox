--!strict

local Config = require("../src/shared/Config")
local Coordinates = require("../src/shared/math/Coordinates")
local SeedHash = require("../src/shared/math/SeedHash")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local function assertNear(actual: number, expected: number, eps: number, label: string)
	assert(math.abs(actual - expected) <= eps, `{label}: expected {expected}, got {actual}`)
end

local tests: { TestCase } = {
	{
		name = "SeedHash is deterministic across repeated calls and streams",
		fn = function()
			local salt = SeedHash.stringSalt("intersection")
			local a1 = SeedHash.hash3(12345, salt, 42, -17, 3)
			local a2 = SeedHash.hash3(12345, salt, 42, -17, 3)
			local b1 = SeedHash.hash3(12345, salt, 42, -18, 3)
			assert(a1 == a2, "Identical inputs must produce identical hashes")
			assert(a1 ~= b1, "Different coordinates must produce distinct hashes")

			local s1 = SeedHash.createStream(999, salt, 1, 2)
			local s2 = SeedHash.createStream(999, salt, 1, 2)
			for i = 1, 25 do
				local v1 = s1:nextInt(-10, 10)
				local v2 = s2:nextInt(-10, 10)
				assert(v1 == v2, `Stream mismatch at step {i}`)
				assert(v1 >= -10 and v1 <= 10, `Out of bounds intRange value {v1}`)
			end
		end,
	},
	{
		name = "Horizontal and vertical slices map shared intersections to identical 3D world points",
		fn = function()
			local gx = Coordinates.latticeToTile(3)
			local gz = Coordinates.latticeToTile(-2)
			local y = 5

			local hSlice = Coordinates.horizontalSlice(gz)
			local vSlice = Coordinates.verticalSlice(gx)

			local fromH = Coordinates.toWorldStuds(hSlice, gx, y)
			local fromV = Coordinates.toWorldStuds(vSlice, gz, y)

			assert(
				fromH.x == fromV.x and fromH.y == fromV.y and fromH.z == fromV.z,
				"3D intersection mismatch"
			)
			assert(fromH.x == gx * Config.TILE_SIZE, "Unexpected world X")
			assert(fromH.y == y * Config.TILE_SIZE, "Unexpected world Y")
			assert(fromH.z == gz * Config.TILE_SIZE, "Unexpected world Z")

			local nextSlice, nextS = Coordinates.switchAtIntersection(hSlice, gx, gz)
			assert(
				Coordinates.slicesEqual(nextSlice, vSlice),
				"Expected switch from H(gz) to V(gx)"
			)
			assert(nextS == gz, "Expected local s in V(gx) to equal gz")
		end,
	},
	{
		name = "Camera facing right-hand cross product matches screenRightSign across all 4 orientations",
		fn = function()
			-- Up = (0, 1, 0); Look = -Normal; Right = Look x Up = (-Lz, 0, Lx) -> (-(-Nz), 0, -Nx) = (Nz, 0, -Nx)
			for facing = 0, 3 do
				local yaw = Coordinates.facingToYawRadians(facing)
				local normal = Coordinates.cameraNormalFromYaw(yaw)
				local cardinal = Coordinates.cameraNormalForFacing(facing)
				assertNear(normal.x, cardinal.x, 1e-6, `Normal X at facing {facing}`)
				assertNear(normal.z, cardinal.z, 1e-6, `Normal Z at facing {facing}`)

				local rightVec = {
					x = cardinal.z,
					y = 0,
					z = -cardinal.x,
				}
				local axis = Coordinates.axisForFacing(facing)
				local axisUnit = Coordinates.sliceAxisUnit(axis)
				local dot = rightVec.x * axisUnit.x + rightVec.z * axisUnit.z
				local sign = Coordinates.screenRightSign(facing)
				assert(
					dot == sign,
					`Screen-right sign mismatch at facing {facing}: dot={dot}, sign={sign}`
				)
			end
		end,
	},
}

return tests
