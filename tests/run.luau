--!strict

local process = require("@lune/process")
local Hello = require("../src/shared/Hello")

type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "Hello.greet formats greeting",
		fn = function()
			local actual = Hello.greet("World")
			assert(actual == "Hello, World!", `Expected "Hello, World!", got "{actual}"`)
		end,
	},
}

local passed = 0
local failed = 0

for _, test in tests do
	local ok, err = pcall(test.fn)
	if ok then
		passed += 1
		print(`[PASS] {test.name}`)
	else
		failed += 1
		print(`[FAIL] {test.name}: {err}`)
	end
end

print(`\nResults: {passed} passed, {failed} failed`)

if failed > 0 then
	process.exit(1)
end
