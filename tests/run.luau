--!strict

local process = require("@lune/process")

local combatTests = require("./combat_resolver_test")
local essenceTests = require("./essence_calculator_test")
local limbTests = require("./limb_budget_test")
local merchantTests = require("./merchant_economy_test")

type TestCase = {
	name: string,
	fn: () -> (),
}

local suites: { { suiteName: string, cases: { TestCase } } } = {
	{ suiteName = "LimbBudget & LocomotionRules", cases = limbTests },
	{ suiteName = "CombatResolver", cases = combatTests },
	{ suiteName = "EssenceCalculator", cases = essenceTests },
	{ suiteName = "MerchantEconomy & TerminalDialogue", cases = merchantTests },
}

local passed = 0
local failed = 0

for _, suite in suites do
	print(`\n=== {suite.suiteName} ===`)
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
