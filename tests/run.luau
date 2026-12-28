--!strict

local process = require("@lune/process")
local GyroidMathTests = require("./GyroidMath.spec")
local MutatorTests = require("./Mutators.spec")
local SnapshotCodecTests = require("./SnapshotCodec.spec")
local SurfaceControllerTests = require("./SurfaceController.spec")
local TagGameStateTests = require("./TagGameState.spec")
local TrackAndStreakTests = require("./TrackAndStreak.spec")

type TestCase = {
	name: string,
	fn: () -> (),
}

local suites: { { TestCase } } = {
	GyroidMathTests,
	SurfaceControllerTests,
	TrackAndStreakTests,
	TagGameStateTests,
	MutatorTests,
	SnapshotCodecTests,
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
