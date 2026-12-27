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

						-- Span starting at ix/iz has its left pad centered on spec.gx / spec.gz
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
		name = "Starter barrier on H(0) [1->2] requires and has an open orthogonal bypass to (2, 0)",
		fn = function()
			local seed = Config.DEFAULT_WORLD_SEED
			assert(
				IntersectionRules.isBarrierSpan(seed, "X", 0, 1) == true,
				"Expected signature barrier on H(0) span 1"
			)

			local path = NavigationGraph.findPath(seed, 1, 0, 2, 0, 6)
			assert(path ~= nil, "Expected orthogonal detour path around H(0) starter barrier")
			assert(
				#(path :: any) >= 4,
				"Detour around barrier must use at least 3 orthogonal edges (4 nodes)"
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
