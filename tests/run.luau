--!strict

local process = require("@lune/process")
local Hello = require("../src/shared/Hello")
local coordinatesTests = require("./coordinates_test")
local enemyGraphTests = require("./enemy_graph_test")
local generationTests = require("./generation_test")
local physicsTests = require("./physics_test")
local powerupsTests = require("./powerups_test")

type TestCase = {
	name: string,
	fn: () -> (),
}

local suites: { { TestCase } } = {
	{
		{
			name = "Hello.greet formats greeting",
			fn = function()
				local actual = Hello.greet("World")
				assert(actual == "Hello, World!", `Expected "Hello, World!", got "{actual}"`)
			end,
		},
	},
	coordinatesTests,
	generationTests,
	physicsTests,
	enemyGraphTests,
	powerupsTests,
}

local passed = 0
local failed = 0

for _, suite in suites do
	for _, test in suite do
		local ok, err = pcall(test.fn)
		if ok then
			passed += 1
			print(`[PASS] {test.name}`)
		else
			failed += 1
			print(`[FAIL] {test.name}: {err}`)
		end
	end
end

print(`\nResults: {passed} passed, {failed} failed`)

if failed > 0 then
	process.exit(1)
end
