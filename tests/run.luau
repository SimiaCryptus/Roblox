--!strict

local process = require("@lune/process")
local gravitySpecs = require("./gravity_math.spec")
local matchSpecs = require("./match_rules.spec")
local wardenSpecs = require("./warden_brain.spec")
local worldSpecs = require("./world_generator.spec")

type TestCase = {
	name: string,
	fn: () -> (),
}

local suites: { { suiteName: string, cases: { TestCase } } } = {
	{ suiteName = "GravityMath & Rng", cases = gravitySpecs },
	{ suiteName = "WorldGenerator & StateGraph (200 Seeds)", cases = worldSpecs },
	{
		suiteName = "MatchRules (Coins, Shrines, Vaults, Group Modes & Gadgets)",
		cases = matchSpecs,
	},
	{
		suiteName = "WardenBrain (Solo AI Graph Patrol, Sound Pings & Cross-Axis Pursuit)",
		cases = wardenSpecs,
	},
}

local passed = 0
local failed = 0

for _, suite in suites do
	print(`=== {suite.suiteName} ===`)
	for _, test in suite.cases do
		local ok, err = pcall(test.fn)
		if ok then
			passed += 1
			print(`  [PASS] {test.name}`)
		else
			failed += 1
			print(`  [FAIL] {test.name}: {err}`)
		end
	end
end

print(`\nResults: {passed} passed, {failed} failed`)

if failed > 0 then
	process.exit(1)
end
