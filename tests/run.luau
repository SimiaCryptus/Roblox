--!strict

local process = require("@lune/process")

local CityGenerator = require("../src/shared/CityGenerator")
local Diagnostics = require("../src/shared/Diagnostics")
local Hello = require("../src/shared/Hello")
local Navigation = require("../src/shared/Navigation")
local Simulation = require("../src/shared/Simulation")
local TimeUtil = require("../src/shared/TimeUtil")
local Types = require("../src/shared/Types")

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
	{
		name = "TimeUtil handles midnight wrap-around windows",
		fn = function()
			assert(TimeUtil.isMinuteInWindow(1320, 1260, 300), "22:00 should be inside 21:00-05:00")
			assert(TimeUtil.isMinuteInWindow(120, 1260, 300), "02:00 should be inside 21:00-05:00")
			assert(
				not TimeUtil.isMinuteInWindow(720, 1260, 300),
				"12:00 should be outside 21:00-05:00"
			)
			assert(TimeUtil.formatClock(390) == "06:30", "390 should format as 06:30")
			assert(TimeUtil.minutesUntil(1380, 60) == 120, "23:00 to 01:00 should be 120 mins")
		end,
	},
	{
		name = "CityGenerator produces deterministic homes, workplaces, cafes, and reachable dining/toilet stations",
		fn = function()
			local cfg = CityGenerator.defaultConfig(424242)
			local cityA = CityGenerator.generate(cfg)
			local cityB = CityGenerator.generate(cfg)

			assert(#cityA.buildings == #cityB.buildings, "Building count must be deterministic")
			assert(#cityA.stations == #cityB.stations, "Station count must be deterministic")
			for i = 1, #cityA.buildings do
				assert(
					cityA.buildings[i].name == cityB.buildings[i].name,
					"Building names/order must match for identical seed"
				)
			end

			local residentialCount = 0
			local workplaceCount = 0
			local cafeCount = 0
			local publicRestroomCount = 0
			for _, b in cityA.buildings do
				if b.kind == "Residential" then
					residentialCount += 1
				elseif b.kind == "Workplace" then
					workplaceCount += 1
				elseif b.kind == "Cafe" then
					cafeCount += 1
				elseif b.kind == "PublicRestroom" then
					publicRestroomCount += 1
				end
			end
			assert(residentialCount >= 6, "Expected at least 6 residential buildings")
			assert(workplaceCount >= 4, "Expected at least 4 workplace buildings")
			assert(cafeCount >= 2, "Expected at least 2 dedicated cafes/diners")
			assert(publicRestroomCount >= 1, "Expected at least 1 public plaza pavilion")

			local diningStationCount = 0
			local toiletStationCount = 0
			local anchorNodeId = cityA.stations[1].nodeId
			for _, st in cityA.stations do
				if st.kind == "Dining" then
					diningStationCount += 1
				elseif st.kind == "Toilet" then
					toiletStationCount += 1
				end
				local path, cost = Navigation.findPath(cityA.navNodes, anchorNodeId, st.nodeId)
				assert(
					#path >= 1 and cost < math.huge,
					`Station {st.id} ({st.label}) is unreachable!`
				)
			end
			assert(
				diningStationCount >= 20,
				`Expected >= 20 dining stations, got {diningStationCount}`
			)
			assert(
				toiletStationCount >= 15,
				`Expected >= 15 toilet stations, got {toiletStationCount}`
			)
		end,
	},
	{
		name = "Citizens mix friend models with procedural citizens and support dynamic friend hydration",
		fn = function()
			local initialFriends: { Types.FriendIdentity } = {
				{ userId = 101, username = "builder_pal", displayName = "BuilderPal" },
				{ userId = 202, username = "luau_wizard", displayName = "LuauWizard" },
			}
			local sim = Simulation.new({
				seed = 9001,
				population = 12,
				friends = initialFriends,
			})

			assert(#sim.citizens == 12, `Expected 12 citizens, got {#sim.citizens}`)
			assert(sim.citizens[1].origin == "Friend", "Slot 1 should be Friend")
			assert(sim.citizens[1].friendUserId == 101, "Slot 1 friendUserId mismatch")
			assert(sim.citizens[2].origin == "Friend", "Slot 2 should be Friend")
			assert(sim.citizens[3].origin == "Procedural", "Slot 3 should be Procedural fallback")

			local newlyHydrated = Simulation.applyFriends(sim, {
				{ userId = 101, username = "builder_pal", displayName = "BuilderPal" },
				{ userId = 303, username = "late_join_friend", displayName = "LateFriend" },
			})
			assert(#newlyHydrated == 1, "Should hydrate exactly 1 new unique friend")
			assert(newlyHydrated[1].friendUserId == 303, "New friend userId should be 303")
		end,
	},
	{
		name = "Multi-day simulation runs waking, eating, working, pooping, coming home, and sleeping in varied orders",
		fn = function()
			local sim = Simulation.new({
				seed = 1337,
				population = 24,
				startMinuteOfDay = 0,
			})

			local totalWakes: { [string]: number } = {}
			local totalWorkMins: { [string]: number } = {}
			local totalMeals: { [string]: number } = {}
			local totalPoops: { [string]: number } = {}
			local totalHomeArrivals: { [string]: number } = {}
			local totalSleepMins: { [string]: number } = {}
			local distinctOrderPatterns: { [string]: boolean } = {}

			for _, c in sim.citizens do
				totalWakes[c.id] = 0
				totalWorkMins[c.id] = 0
				totalMeals[c.id] = 0
				totalPoops[c.id] = 0
				totalHomeArrivals[c.id] = 0
				totalSleepMins[c.id] = 0
			end

			for dayIdx = 1, 2 do
				for _ = 1, 95 do
					Simulation.step(sim, 15)
				end
				Simulation.step(sim, 10) -- 23:55

				for _, c in sim.citizens do
					totalWakes[c.id] += c.dailyStats.wokeUpCount
					totalWorkMins[c.id] += c.dailyStats.workMinutesToday
					totalMeals[c.id] += c.dailyStats.mealCountToday
					totalPoops[c.id] += c.dailyStats.poopCountToday
					totalHomeArrivals[c.id] += c.dailyStats.cameHomeCount
					totalSleepMins[c.id] += c.dailyStats.sleepMinutesToday

					local pattern = table.concat(c.dailyStats.milestonesOrder, "->")
					if
						string.find(pattern, "Eat", 1, true)
						and string.find(pattern, "Poop", 1, true)
						and string.find(pattern, "Work", 1, true)
					then
						distinctOrderPatterns[pattern] = true
					end

					if c.occupiedStationId ~= nil then
						local st = sim.city.stationsById[c.occupiedStationId]
						assert(
							st ~= nil and st.occupantId == c.id,
							`Broken station occupancy invariant for {c.id} on Day {dayIdx}`
						)
					end
				end

				Simulation.step(sim, 5)
			end

			for _, c in sim.citizens do
				assert(
					totalWakes[c.id] >= 1,
					`Citizen {c.id} ({c.displayName}) never woke up across 2 days`
				)
				assert(
					totalWorkMins[c.id] >= 280,
					`Citizen {c.id} ({c.displayName}) worked too little: {totalWorkMins[c.id]}m`
				)
				assert(
					totalMeals[c.id] >= 3,
					`Citizen {c.id} ({c.displayName}) did not eat regularly: {totalMeals[c.id]} meals`
				)
				assert(
					totalPoops[c.id] >= 2,
					`Citizen {c.id} ({c.displayName}) did not poop regularly`
				)
				assert(
					totalHomeArrivals[c.id] >= 1,
					`Citizen {c.id} ({c.displayName}) never commuted home`
				)
				assert(
					totalSleepMins[c.id] >= 280,
					`Citizen {c.id} ({c.displayName}) slept too little: {totalSleepMins[c.id]}m`
				)
			end

			local patternCount = 0
			for _ in distinctOrderPatterns do
				patternCount += 1
			end
			assert(
				patternCount >= 3,
				`Expected at least 3 distinct daily routine orderings with Eat/Poop/Work, got {patternCount}`
			)
		end,
	},
	{
		name = "Diagnostics.buildReport includes spoken summary, hunger/meal vitals, timeline, and future plan",
		fn = function()
			local sim = Simulation.new({
				seed = 2026,
				population = 16,
				startMinuteOfDay = 390,
				friends = {
					{ userId = 555, username = "best_buddy", displayName = "BestBuddy" },
				},
			})

			Simulation.step(sim, 180) -- 09:30
			Simulation.triggerMealRush(sim, 35)
			Simulation.step(sim, 120) -- 11:30
			Simulation.triggerCoffeeRush(sim, 30)
			Simulation.step(sim, 180) -- 14:30

			local report = Diagnostics.buildReport(sim, sim.citizens[1].id)
			assert(report ~= nil, "Expected non-nil diagnostic report")
			if report ~= nil then
				assert(report.clockText == "14:30", `Expected clock 14:30, got {report.clockText}`)
				assert(
					#report.speechSummary > 15,
					"Expected spoken summary line for NPC talk bubble"
				)
				assert(
					string.find(report.speechSummary, "Hunger", 1, true) ~= nil,
					"Expected Hunger in speechSummary"
				)
				assert(
					string.find(report.formattedText, "Meals Today:", 1, true) ~= nil,
					"Expected Meals Today in formattedText"
				)
				assert(#report.completedLogs >= 2, "Expected multiple diagnostic timeline entries")
				assert(#report.projectedPlan >= 2, "Expected multiple projected plan steps")
			end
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
