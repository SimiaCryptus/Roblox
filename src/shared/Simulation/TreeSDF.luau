--!strict

local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3

export type TaperedCapsule = {
	kind: "Root" | "Trunk" | "Branch" | "SubBranch",
	a: Vec3,
	b: Vec3,
	rA: number,
	rB: number,
}

export type CanopyCluster = {
	name: string,
	center: Vec3,
	size: Vec3,
	paletteIndex: number,
}

export type TreeSkeleton = {
	basePos: Vec3,
	height: number,
	boundRadius: number,
	boundMaxY: number,
	smoothK: number,
	capsules: { TaperedCapsule },
	canopies: { CanopyCluster },
	perchTips: { Vec3 },
}

export type SDFSample = {
	distance: number,
	normal: Vec3,
	surfacePoint: Vec3,
}

export type ControlAxes = {
	forward: Vec3,
	right: Vec3,
	up: Vec3,
}

local TreeSDF = {}

-- Polynomial smooth-minimum (C1-continuous smooth union across trunk & branch forks)
function TreeSDF.smin(a: number, b: number, k: number): number
	if k <= 1e-5 then
		return math.min(a, b)
	end
	local h = math.clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return b + (a - b) * h - k * h * (1.0 - h)
end

-- Exact/tight signed distance to a tapered capsule from point `a` (radius `rA`) to `b` (radius `rB`)
function TreeSDF.sdTaperedCapsule(p: Vec3, a: Vec3, b: Vec3, rA: number, rB: number): number
	local ba = Vec3.sub(b, a)
	local pa = Vec3.sub(p, a)
	local baLenSq = Vec3.dot(ba, ba)
	if baLenSq < 1e-6 then
		return Vec3.magnitude(pa) - rA
	end
	local t = math.clamp(Vec3.dot(pa, ba) / baLenSq, 0.0, 1.0)
	local closest = Vec3.add(a, Vec3.scale(ba, t))
	local radius = rA + (rB - rA) * t
	return Vec3.distance(p, closest) - radius
end

-- Signed distance to an axis-aligned box centered at origin with half-extents `halfSize`
function TreeSDF.sdBoxLocal(localPos: Vec3, halfSize: Vec3): number
	local qx = math.abs(localPos.x) - halfSize.x
	local qy = math.abs(localPos.y) - halfSize.y
	local qz = math.abs(localPos.z) - halfSize.z
	local outX = math.max(qx, 0)
	local outY = math.max(qy, 0)
	local outZ = math.max(qz, 0)
	local outside = math.sqrt(outX * outX + outY * outY + outZ * outZ)
	local inside = math.min(math.max(qx, math.max(qy, qz)), 0)
	return outside + inside
end

-- Deterministic hash from tree position so server 3D meshes and client SDF match identically
local function treeAngleSeed(basePos: Vec3, height: number): number
	local h = math.sin(basePos.x * 12.9898 + basePos.z * 78.233 + height * 3.17) * 43758.5453
	return (h - math.floor(h)) * math.pi * 2
end

-- Builds a monumental 10x-scale multi-branch tree skeleton shared by server visuals & client SDF
function TreeSDF.buildSkeleton(basePos: Vec3, height: number): TreeSkeleton
	local h = math.max(65, height)
	local scale = h / 95.0 -- Normalized around a 95-stud base; 235-stud titan oaks reach ~2.47x scale!
	local isTitan = h >= 145
	local rot0 = treeAngleSeed(basePos, h)

	local capsules: { TaperedCapsule } = {}
	local canopies: { CanopyCluster } = {}
	local perchTips: { Vec3 } = {}

	local rBase = 5.4 * scale
	local rMid = 4.1 * scale
	local rUpper = 2.9 * scale
	local rTop = 1.7 * scale

	-- 1. 6 Flared root buttresses radiating smoothly into the park lawn for effortless trunk entry
	local rootCount = 6
	for r = 1, rootCount do
		local rAngle = rot0 + (r - 1) * (math.pi * 2 / rootCount)
		local rootOut = 11.5 * scale
		local rootTop = Vec3.new(basePos.x, basePos.y + 9.5 * scale, basePos.z)
		local rootTip = Vec3.new(
			basePos.x + math.cos(rAngle) * rootOut,
			basePos.y + 0.8,
			basePos.z + math.sin(rAngle) * rootOut
		)
		capsules[#capsules + 1] = {
			kind = "Root",
			a = rootTop,
			b = rootTip,
			rA = rBase * 0.64,
			rB = 1.45 * scale,
		}
	end

	-- 2. 3-stage tapered trunk rising high into the cathedral crown
	local p0 = basePos
	local p1 = Vec3.new(basePos.x, basePos.y + h * 0.34, basePos.z)
	local p2 = Vec3.new(
		basePos.x + math.cos(rot0) * 1.8 * scale,
		basePos.y + h * 0.64,
		basePos.z + math.sin(rot0) * 1.8 * scale
	)
	local p3 = Vec3.new(basePos.x, basePos.y + h * 0.90, basePos.z)

	capsules[#capsules + 1] = { kind = "Trunk", a = p0, b = p1, rA = rBase, rB = rMid }
	capsules[#capsules + 1] = { kind = "Trunk", a = p1, b = p2, rA = rMid, rB = rUpper }
	capsules[#capsules + 1] = { kind = "Trunk", a = p2, b = p3, rA = rUpper, rB = rTop }

	-- 3. Sweeping walkable primary boughs (8 staggered boughs on titan oaks, 6 on standard giants)
	local maxReach = 26 * scale
	local limbCount = if isTitan then 8 else 6
	for i = 1, limbCount do
		local angle = rot0 + (i - 1) * (math.pi * 2 / limbCount) + ((i % 2) * 0.22)
		local fracY = 0.36 + ((i - 1) / (limbCount - 1)) * 0.48 -- Staggered 36% .. 84% up the trunk!
		local trunkX = basePos.x + math.cos(rot0) * (1.4 * scale * fracY)
		local trunkZ = basePos.z + math.sin(rot0) * (1.4 * scale * fracY)
		local startPos = Vec3.new(trunkX, basePos.y + h * fracY, trunkZ)

		-- Lower boughs sweep wide horizontally to bridge tree-to-tree; upper boughs arch high
		local crownTaper = 1.08 - fracY * 0.32
		local pitchUp = 0.22 + fracY * 0.24
		local dir = Vec3.unit(Vec3.new(math.cos(angle), pitchUp, math.sin(angle)))
		local limbLen = (40 + (i % 2) * 8) * scale * crownTaper
		local tipPos = Vec3.add(startPos, Vec3.scale(dir, limbLen))

		local rLimbStart = (2.55 - fracY * 0.55) * scale
		local rLimbEnd = 1.40 * scale
		capsules[#capsules + 1] = {
			kind = "Branch",
			a = startPos,
			b = tipPos,
			rA = rLimbStart,
			rB = rLimbEnd,
		}
		perchTips[#perchTips + 1] = tipPos

		-- Outer limb canopy sphere
		canopies[#canopies + 1] = {
			name = `Canopy_{i}`,
			center = Vec3.add(tipPos, Vec3.new(0, 4.0 * scale, 0)),
			size = Vec3.new(38 * scale, 23 * scale, 38 * scale),
			paletteIndex = ((i - 1) % 4) + 1,
		}

		-- Two secondary fork boughs per primary limb for a lush 3D highway inside the leaves!
		for sIdx, sideSign in { -1, 1 } do
			local forkT = if sIdx == 1 then 0.46 else 0.74
			local subOrigin = Vec3.lerp(startPos, tipPos, forkT)
			local subAngle = angle + sideSign * (0.52 + sIdx * 0.12)
			local subDir =
				Vec3.unit(Vec3.new(math.cos(subAngle), pitchUp + 0.16, math.sin(subAngle)))
			local subLen = (21 + sIdx * 3.5) * scale * crownTaper
			local subTip = Vec3.add(subOrigin, Vec3.scale(subDir, subLen))

			capsules[#capsules + 1] = {
				kind = "SubBranch",
				a = subOrigin,
				b = subTip,
				rA = 1.50 * scale,
				rB = 0.95 * scale,
			}

			local distHoriz = Vec3.horizontalSpeed(Vec3.sub(subTip, basePos)) + 22 * scale
			if distHoriz > maxReach then
				maxReach = distHoriz
			end

			if sIdx == 1 or isTitan then
				canopies[#canopies + 1] = {
					name = `SubCanopy_{i}_{sIdx}`,
					center = Vec3.add(subTip, Vec3.new(0, 3.2 * scale, 0)),
					size = Vec3.new(29 * scale, 19 * scale, 29 * scale),
					paletteIndex = ((i + sIdx) % 4) + 1,
				}
			end
		end

		local tipHoriz = Vec3.horizontalSpeed(Vec3.sub(tipPos, basePos)) + 24 * scale
		if tipHoriz > maxReach then
			maxReach = tipHoriz
		end
	end

	-- Central inner canopy & majestic high crown dome
	canopies[#canopies + 1] = {
		name = "CanopyHeart",
		center = Vec3.new(basePos.x, basePos.y + h * 0.64, basePos.z),
		size = Vec3.new(48 * scale, 30 * scale, 48 * scale),
		paletteIndex = 1,
	}
	canopies[#canopies + 1] = {
		name = "CanopyCrown",
		center = Vec3.new(basePos.x, basePos.y + h * 0.95, basePos.z),
		size = Vec3.new(52 * scale, 28 * scale, 52 * scale),
		paletteIndex = 3,
	}

	return {
		basePos = basePos,
		height = h,
		boundRadius = maxReach + 10,
		boundMaxY = basePos.y + h * 1.20 + 10,
		smoothK = 2.6 * math.clamp(scale, 0.8, 2.2),
		capsules = capsules,
		canopies = canopies,
		perchTips = perchTips,
	}
end

-- Evaluates raw smooth-union signed distance to a single TreeSkeleton
function TreeSDF.distanceToTree(tree: TreeSkeleton, p: Vec3): number
	-- Fast bounding cylinder reject
	local dx = p.x - tree.basePos.x
	local dz = p.z - tree.basePos.z
	if math.abs(dx) > tree.boundRadius or math.abs(dz) > tree.boundRadius then
		return math.sqrt(dx * dx + dz * dz) - tree.boundRadius + 10
	end
	if p.y < tree.basePos.y - 6 or p.y > tree.boundMaxY then
		return 50
	end

	local d = math.huge
	local k = tree.smoothK
	for idx, cap in tree.capsules do
		local dc = TreeSDF.sdTaperedCapsule(p, cap.a, cap.b, cap.rA, cap.rB)
		if idx == 1 then
			d = dc
		else
			d = TreeSDF.smin(d, dc, k)
		end
	end
	return d
end

-- Computes exact smooth SDF distance, outward normal (via 4-tap tetrahedral gradient), and closest surface point
function TreeSDF.sampleTree(tree: TreeSkeleton, p: Vec3, surfaceOffset: number?): SDFSample
	local offset = surfaceOffset or 0
	local d = TreeSDF.distanceToTree(tree, p)
	local eps = 0.06

	-- IQ 4-tap tetrahedral SDF gradient: (1,-1,-1), (-1,-1,1), (-1,1,-1), (1,1,1)
	local d1 = TreeSDF.distanceToTree(tree, { x = p.x + eps, y = p.y - eps, z = p.z - eps })
	local d2 = TreeSDF.distanceToTree(tree, { x = p.x - eps, y = p.y - eps, z = p.z + eps })
	local d3 = TreeSDF.distanceToTree(tree, { x = p.x - eps, y = p.y + eps, z = p.z - eps })
	local d4 = TreeSDF.distanceToTree(tree, { x = p.x + eps, y = p.y + eps, z = p.z + eps })

	local grad = {
		x = d1 - d2 - d3 + d4,
		y = -d1 - d2 + d3 + d4,
		z = -d1 + d2 - d3 + d4,
	}
	local normal = Vec3.unit(grad)
	if Vec3.magnitudeSq(normal) < 1e-4 then
		normal = Vec3.UP
	end

	local signedToOffset = d - offset
	local surfacePoint = Vec3.sub(p, Vec3.scale(normal, signedToOffset))

	return {
		distance = signedToOffset,
		normal = normal,
		surfacePoint = surfacePoint,
	}
end

-- Samples the nearest tree across a list of TreeSkeletons within `maxSearchDist`
function TreeSDF.sampleForest(
	trees: { TreeSkeleton },
	p: Vec3,
	surfaceOffset: number,
	maxSearchDist: number
): (SDFSample?, TreeSkeleton?)
	local bestTree: TreeSkeleton? = nil
	local bestRawDist = maxSearchDist + surfaceOffset + 1.0

	for _, tree in trees do
		local dx = p.x - tree.basePos.x
		local dz = p.z - tree.basePos.z
		if
			math.abs(dx) <= tree.boundRadius
			and math.abs(dz) <= tree.boundRadius
			and p.y >= tree.basePos.y - 4
			and p.y <= tree.boundMaxY
		then
			local d = TreeSDF.distanceToTree(tree, p)
			if d < bestRawDist then
				bestRawDist = d
				bestTree = tree
			end
		end
	end

	if bestTree == nil then
		return nil, nil
	end

	local sample = TreeSDF.sampleTree(bestTree, p, surfaceOffset)
	if sample.distance > maxSearchDist then
		return nil, nil
	end
	return sample, bestTree
end

-- Projects a point onto the smooth grasp iso-surface `d(p) = surfaceOffset` using 2 gradient steps
function TreeSDF.projectToTreeSurface(tree: TreeSkeleton, p: Vec3, surfaceOffset: number): SDFSample
	local s1 = TreeSDF.sampleTree(tree, p, surfaceOffset)
	return TreeSDF.sampleTree(tree, s1.surfacePoint, surfaceOffset)
end

-- Computes a topologically consistent, gimbal-free tangent-plane control frame on ANY surface orientation
-- (vertical bark, angled branch, top of bough, or upside-down under a limb!)
function TreeSDF.computeControlAxes(
	surfaceNormal: Vec3,
	camLook: Vec3,
	camRight: Vec3,
	camUp: Vec3
): ControlAxes
	local n = Vec3.unit(surfaceNormal)
	if Vec3.magnitudeSq(n) < 1e-4 then
		n = Vec3.UP
	end

	-- Blending camLook with camUp * 0.72 ensures that looking straight horizontally into a
	-- vertical tree trunk maps W cleanly to climbing UP the trunk, looking down maps W to
	-- running DOWN the trunk, and looking along a horizontal/angled branch maps W ALONG the branch!
	local biasedLook = Vec3.add(camLook, Vec3.scale(camUp, 0.72))
	local projFwd = Vec3.projectOnPlane(biasedLook, n)

	if Vec3.magnitudeSq(projFwd) < 1e-4 then
		projFwd = Vec3.projectOnPlane(camUp, n)
	end
	if Vec3.magnitudeSq(projFwd) < 1e-4 then
		-- Fallback orthogonal to normal via camRight
		local r = Vec3.unit(Vec3.projectOnPlane(camRight, n))
		if Vec3.magnitudeSq(r) < 1e-4 then
			r = if math.abs(n.x) < 0.9
				then Vec3.unit(Vec3.projectOnPlane(Vec3.RIGHT, n))
				else Vec3.FORWARD
		end
		projFwd = Vec3.cross(n, r)
	end

	local tangentFwd = Vec3.unit(projFwd)
	-- Right-handed tangent right: Fwd x Normal = Right!
	local tangentRight = Vec3.unit(Vec3.cross(tangentFwd, n))

	return {
		forward = tangentFwd,
		right = tangentRight,
		up = n,
	}
end

-- Finds the exact top-ridge perch point on the nearest Branch or SubBranch capsule within `maxDist`
function TreeSDF.findNearestBranchPerch(trees: { TreeSkeleton }, p: Vec3, maxDist: number): Vec3?
	local bestPt: Vec3? = nil
	local bestDist = maxDist

	for _, tree in trees do
		local dx = p.x - tree.basePos.x
		local dz = p.z - tree.basePos.z
		if
			math.abs(dx) <= tree.boundRadius
			and math.abs(dz) <= tree.boundRadius
			and p.y >= tree.basePos.y
			and p.y <= tree.boundMaxY
		then
			for _, cap in tree.capsules do
				if cap.kind == "Branch" or cap.kind == "SubBranch" then
					local ba = Vec3.sub(cap.b, cap.a)
					local pa = Vec3.sub(p, cap.a)
					local baLenSq = Vec3.dot(ba, ba)
					if baLenSq > 1e-5 then
						local t = math.clamp(Vec3.dot(pa, ba) / baLenSq, 0.05, 0.98)
						local axisPt = Vec3.add(cap.a, Vec3.scale(ba, t))
						local r = cap.rA + (cap.rB - cap.rA) * t
						local surfDist = Vec3.distance(p, axisPt) - r
						if surfDist < bestDist then
							bestDist = surfDist
							bestPt = Vec3.new(axisPt.x, axisPt.y + r, axisPt.z)
						end
					end
				end
			end
		end
	end

	return bestPt
end

return TreeSDF
