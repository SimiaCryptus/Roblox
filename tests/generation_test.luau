--!strict

local Config = require("../src/shared/Config")
local Coordinates = require("../src/shared/math/Coordinates")
local IntersectionRules = require("../src/shared/world/IntersectionRules")
local NavigationGraph = require("../src/shared/world/NavigationGraph")
local SliceGenerator = require("../src/shared/world/SliceGenerator")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "Horizontal and vertical spans produce identical ground height and clear air at shared flags",
		fn = function()
			local seed = Config.DEFAULT_WORLD_SEED
			local checkedFlags = 0

			for ix = -5, 5 do
				for iz = -5, 5 do
					local spec = IntersectionRules.getAt(seed, ix, iz)
					if spec.exists then
						checkedFlags += 1
						local hSlice = Coordinates.horizontalSlice(spec.gz)
						local vSlice = Coordinates.verticalSlice(spec.gx)

						local hSpan = SliceGenerator.generateSpan(seed, hSlice, ix)
						local vSpan = SliceGenerator.generateSpan(seed, vSlice, iz)

						assert(
							SliceGenerator.getTile(hSpan, spec.gx, spec.groundY) == "Ground",
							`H({iz}) missing ground at flag ({ix}, {iz})`
						)
						assert(
							SliceGenerator.getTile(vSpan, spec.gz, spec.groundY) == "Ground",
							`V({ix}) missing ground at flag ({ix}, {iz})`
						)

						for airY = spec.groundY + 1, spec.groundY + 6 do
							assert(
								SliceGenerator.getTile(hSpan, spec.gx, airY) == "Empty",
								`H({iz}) obstructed flagpole air at ({ix}, {iz}) y={airY}`
							)
							assert(
								SliceGenerator.getTile(vSpan, spec.gz, airY) == "Empty",
								`V({ix}) obstructed flagpole air at ({ix}, {iz}) y={airY}`
							)
						end
					end
				end
			end

			assert(checkedFlags > 50, `Expected >50 flags in 11x11 lattice, got {checkedFlags}`)
		end,
	},
	{
		name = "Origin Hub planes H(0) and V(0) have zero enemies, zero barriers, level gates, and working hub pointers",
		fn = function()
			local seed = Config.DEFAULT_WORLD_SEED
			local hHub = Coordinates.horizontalSlice(0)
			local vHub = Coordinates.verticalSlice(0)

			for k = -8, 8 do
				assert(
					IntersectionRules.isBarrierSpan(seed, "X", 0, k) == false,
					`H(0) must have no barriers at span {k}`
				)
				assert(
					IntersectionRules.isBarrierSpan(seed, "Z", 0, k) == false,
					`V(0) must have no barriers at span {k}`
				)

				local gateX = IntersectionRules.getAt(seed, k, 0)
				local gateZ = IntersectionRules.getAt(seed, 0, k)
				assert(
					gateX.exists and gateX.isHubGate and gateX.hubGateLabel ~= nil,
					"Missing H(0) level gate"
				)
				assert(
					gateZ.exists and gateZ.isHubGate and gateZ.hubGateLabel ~= nil,
					"Missing V(0) level gate"
				)

				local hSpan = SliceGenerator.generateSpan(seed, hHub, k)
				local vSpan = SliceGenerator.generateSpan(seed, vHub, k)
				assert(#hSpan.enemySpawns == 0, `H(0) hub span {k} must spawn 0 enemies`)
				assert(#vSpan.enemySpawns == 0, `V(0) hub span {k} must spawn 0 enemies`)
			end

			-- Verify hub pointer from adventure slice H(2) at s = +30 (camera facing 0 -> screen left toward V(0))
			local ptr = Coordinates.getHubPointer(
				Coordinates.horizontalSlice(Coordinates.latticeToTile(2)),
				30,
				0
			)
			assert(not ptr.inHub, "H(2) should not report inHub")
			assert(ptr.targetHubName == "Hub V(0)", `Expected Hub V(0), got {ptr.targetHubName}`)
			assert(
				ptr.screenDir == -1 and ptr.distanceTiles == 30,
				"Expected pointer 30 tiles left toward s=0"
			)
		end,
	},
	{
		name = "Adventure slices include frequent quiet reprieve spans and bypassable barriers on H(2)",
		fn = function()
			local seed = Config.DEFAULT_WORLD_SEED
			assert(
				IntersectionRules.isBarrierSpan(seed, "X", 2, 1) == true,
				"Expected signature barrier on H(2) span 1"
			)

			local path = NavigationGraph.findPath(seed, 1, 2, 2, 2, 6, nil, true)
			assert(
				path ~= nil and #(path :: any) >= 4,
				"Expected non-hub orthogonal detour around H(2) barrier"
			)

			local totalAdventureSpans = 0
			local quietReprieveSpans = 0
			for iz = 1, 4 do
				local slice = Coordinates.horizontalSlice(Coordinates.latticeToTile(iz))
				for ix = -6, 5 do
					local span = SliceGenerator.generateSpan(seed, slice, ix)
					if not span.isBarrier then
						totalAdventureSpans += 1
						if #span.enemySpawns == 0 then
							quietReprieveSpans += 1
						end
					end
				end
			end
			local reprieveRatio = quietReprieveSpans / math.max(1, totalAdventureSpans)
			assert(
				reprieveRatio >= 0.35,
				`Expected >=35% quiet reprieve spans on adventure levels, got {reprieveRatio}`
			)
		end,
	},
	{
		name = "Every existing flag in an 11x11 neighborhood around origin is reachable across multiple seeds",
		fn = function()
			for _, seed in { 20261227, 42, 1337, 987654321 } do
				local visited: { [string]: boolean } = {}
				local queue = { { ix = 0, iz = 0 } }
				visited[Coordinates.intersectionKey(0, 0)] = true

				while #queue > 0 do
					local cur = table.remove(queue, 1) :: { ix: number, iz: number }
					for _, edge in NavigationGraph.getNeighbors(seed, cur.ix, cur.iz) do
						if math.abs(edge.toIx) <= 6 and math.abs(edge.toIz) <= 6 then
							local k = Coordinates.intersectionKey(edge.toIx, edge.toIz)
							if not visited[k] then
								visited[k] = true
								table.insert(queue, { ix = edge.toIx, iz = edge.toIz })
							end
						end
					end
				end

				for ix = -4, 4 do
					for iz = -4, 4 do
						local spec = IntersectionRules.getAt(seed, ix, iz)
						if spec.exists then
							local k = Coordinates.intersectionKey(ix, iz)
							assert(
								visited[k] == true,
								`Flag ({ix}, {iz}) unreachable from (0, 0) under seed {seed}`
							)
						end
					end
				end
			end
		end,
	},
}

return tests
