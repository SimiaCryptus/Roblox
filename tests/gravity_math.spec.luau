--!strict

local GravityMath = require("../src/shared/GravityMath")
local Rng = require("../src/shared/Rng")
local Types = require("../src/shared/Types")

type TestCase = {
	name: string,
	fn: () -> (),
}

local function assertNear(actual: number, expected: number, eps: number, label: string)
	assert(
		math.abs(actual - expected) <= eps,
		`{label}: expected {expected}, got {actual} (diff {math.abs(actual - expected)})`
	)
end

local specs: { TestCase } = {
	{
		name = "Cube rotations generate 24 unique right-handed orthonormal bases",
		fn = function()
			assert(
				#GravityMath.CUBE_ROTATIONS == 24,
				`Expected 24 rotations, got {#GravityMath.CUBE_ROTATIONS}`
			)
			local seenKeys: { [string]: boolean } = {}
			for idx, b in GravityMath.CUBE_ROTATIONS do
				assertNear(GravityMath.length(b.right), 1, 1e-6, `rot {idx} right len`)
				assertNear(GravityMath.length(b.up), 1, 1e-6, `rot {idx} up len`)
				assertNear(GravityMath.length(b.back), 1, 1e-6, `rot {idx} back len`)
				assertNear(GravityMath.dot(b.right, b.up), 0, 1e-6, `rot {idx} right.up`)
				assertNear(GravityMath.dot(b.up, b.back), 0, 1e-6, `rot {idx} up.back`)

				-- Determinant +1 check: (right x up) == back
				local cross = GravityMath.cross(b.right, b.up)
				assertNear(GravityMath.distance(cross, b.back), 0, 1e-6, `rot {idx} right-handed`)

				local key =
					`{b.right.x},{b.right.y},{b.right.z}|{b.up.x},{b.up.y},{b.up.z}|{b.back.x},{b.back.y},{b.back.z}`
				assert(not seenKeys[key], `Duplicate rotation at index {idx}`)
				seenKeys[key] = true
			end
		end,
	},
	{
		name = "24 cube rotations are closed under composition and inverse",
		fn = function()
			for i = 1, 24 do
				local a = GravityMath.CUBE_ROTATIONS[i]
				local inv = GravityMath.inverseBasis(a)
				local ident = GravityMath.composeBasis(a, inv)
				assertNear(
					GravityMath.distance(ident.right, { x = 1, y = 0, z = 0 }),
					0,
					1e-5,
					"inv right"
				)
				assertNear(
					GravityMath.distance(ident.up, { x = 0, y = 1, z = 0 }),
					0,
					1e-5,
					"inv up"
				)

				local b = GravityMath.CUBE_ROTATIONS[(i * 7) % 24 + 1]
				local composed = GravityMath.composeBasis(a, b)
				local found = GravityMath.findRotationIndex(composed)
				local matched = GravityMath.CUBE_ROTATIONS[found]
				assertNear(GravityMath.distance(composed.up, matched.up), 0, 1e-5, "closure up")
				assertNear(
					GravityMath.distance(composed.right, matched.right),
					0,
					1e-5,
					"closure right"
				)
			end
		end,
	},
	{
		name = "Horizon transport across 90-degree Escher stair climb preserves W-forward continuity",
		fn = function()
			-- Walking North (0, 0, -1) on standard floor (up = +Y, down = -Y)
			-- Climbing onto North wall makes down = -Z, so newUp = +Z (0, 0, 1)
			local startBasis = GravityMath.identityBasis() -- forward = -back = (0, 0, -1), up = (0, 1, 0)
			local newUp = GravityMath.vec3(0, 0, 1)
			local nextBasis = GravityMath.transportBasis(startBasis, newUp)

			local nextForward = GravityMath.scale(nextBasis.back, -1)
			-- Moving North onto the North wall should smoothly pitch forward upward (+Y)!
			assertNear(nextForward.x, 0, 1e-5, "forward.x")
			assertNear(nextForward.y, 1, 1e-5, "forward.y climbs wall")
			assertNear(nextForward.z, 0, 1e-5, "forward.z")
			assertNear(
				GravityMath.distance(nextBasis.right, startBasis.right),
				0,
				1e-5,
				"right preserved"
			)
		end,
	},
	{
		name = "Quaternion round-trip and slerp midpoint remain orthonormal",
		fn = function()
			local a = GravityMath.CUBE_ROTATIONS[1]
			local b = GravityMath.CUBE_ROTATIONS[14]
			local mid = GravityMath.slerpBasis(a, b, 0.5)
			assertNear(GravityMath.length(mid.up), 1, 1e-5, "mid up unit")
			assertNear(GravityMath.length(mid.right), 1, 1e-5, "mid right unit")
			assertNear(GravityMath.dot(mid.up, mid.right), 0, 1e-5, "mid orthogonal")

			local endBasis = GravityMath.slerpBasis(a, b, 1.0)
			assertNear(GravityMath.distance(endBasis.up, b.up), 0, 1e-4, "slerp t=1 up")
			assertNear(GravityMath.distance(endBasis.right, b.right), 0, 1e-4, "slerp t=1 right")
		end,
	},
	{
		name = "Gravity Leap eligibility enforces cooldown, range, and distinct down axis",
		fn = function()
			local ok = GravityMath.evaluateGravityLeap("NegY", 0, 6.0, {
				hitDistance = 4.2,
				surfaceNormal = { x = -1, y = 0, z = 0 }, -- East wall facing -X => claiming sets down = PosX
				isClaimable = true,
			})
			assert(ok.canLeap and ok.targetDown == "PosX", "Should claim PosX wall")

			local onCooldown = GravityMath.evaluateGravityLeap("NegY", 1.5, 6.0, {
				hitDistance = 3.0,
				surfaceNormal = { x = -1, y = 0, z = 0 },
				isClaimable = true,
			})
			assert(not onCooldown.canLeap, "Cooldown must block Gravity Leap")

			local samePlane = GravityMath.evaluateGravityLeap("NegY", 0, 6.0, {
				hitDistance = 2.0,
				surfaceNormal = { x = 0, y = 1, z = 0 }, -- Floor normal +Y => down = NegY
				isClaimable = true,
			})
			assert(not samePlane.canLeap, "Same down axis must not trigger Gravity Leap")
		end,
	},
	{
		name = "Seeded Rng is deterministic across runs",
		fn = function()
			local r1 = Rng.new(424242)
			local r2 = Rng.new(424242)
			for i = 1, 25 do
				local a = r1:nextInt(1, 1000)
				local b = r2:nextInt(1, 1000)
				assert(a == b, `Mismatch at step {i}: {a} vs {b}`)
			end
		end,
	},
}

return specs
