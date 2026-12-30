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
		name = "5x5 CityGenerator builds 1-, 2-, and 3-story buildings with reachable stairs and road lanes",
		fn = function()
			local cfg = CityGenerator.defaultConfig(424242)
			assert(cfg.gridRows == 5 and cfg.gridCols == 5, "Default city should be 5x5 blocks")

			local cityA = CityGenerator.generate(cfg)
			local cityB = CityGenerator.generate(cfg)

			assert(#cityA.buildings == #cityB.buildings, "Building count must be deterministic")
			assert(
				#cityA.buildings >= 30,
				`Expected >= 30 buildings in 5x5 city, got {#cityA.buildings}`
			)
			assert(
				#cityA.parkingSpots >= 150,
				`Expected >= 150 curbside parking spots, got {#cityA.parkingSpots}`
			)

			local storyCounts: { [number]: number } = { [1] = 0, [2] = 0, [3] = 0 }
			for _, b in cityA.buildings do
				storyCounts[b.stories] = (storyCounts[b.stories] or 0) + 1
			end
			assert(storyCounts[1] >= 4, "Expected multiple 1-story buildings")
			assert(storyCounts[2] >= 6, "Expected multiple 2-story buildings")
			assert(storyCounts[3] >= 4, "Expected multiple 3-story buildings")

			-- Every station across Floors 1, 2, and 3 must be reachable via A* pedestrian/staircase graph
			local floorStations: { [number]: number } = { [1] = 0, [2] = 0, [3] = 0 }
			local anchorNodeId = cityA.stations[1].nodeId
			for _, st in cityA.stations do
				floorStations[st.floor] = (floorStations[st.floor] or 0) + 1
				local path, cost = Navigation.findPath(cityA.navNodes, anchorNodeId, st.nodeId)
				assert(
					#path >= 1 and cost < math.huge,
					`Station {st.id} ({st.label}) on floor {st.floor} is unreachable!`
				)
			end
			assert(floorStations[2] >= 20, "Expected >= 20 stations on 2nd floors")
			assert(floorStations[3] >= 15, "Expected >= 15 stations on 3rd floors")

			-- Directed right-hand-traffic road graph must connect every building's road stop to every other building!
			local anchorRoadId = cityA.buildings[1].roadNodeId
			for _, b in cityA.buildings do
				local fwdPath, fwdCost =
					Navigation.findRoadPath(cityA.roadNodes, anchorRoadId, b.roadNodeId)
				assert(#fwdPath >= 1 and fwdCost < math.huge, `Road path to {b.name} unreachable`)
				local backPath, backCost =
					Navigation.findRoadPath(cityA.roadNodes, b.roadNodeId, anchorRoadId)
				assert(
					#backPath >= 1 and backCost < math.huge,
					`Return road path from {b.name} unreachable`
				)
			end
		end,
	},
	{
		name = "Citizens mix friend models with procedural citizens and own parked commuter cars",
		fn = function()
			local initialFriends: { Types.FriendIdentity } = {
				{ userId = 101, username = "builder_pal", displayName = "BuilderPal" },
				{ userId = 202, username = "luau_wizard", displayName = "LuauWizard" },
			}
			local sim = Simulation.new({
				seed = 9001,
				population = 44,
				friends = initialFriends,
			})

			assert(#sim.citizens == 44, `Expected 44 citizens, got {#sim.citizens}`)
			assert(#sim.cars >= 25, `Expected >= 25 personal cars for 44 citizens, got {#sim.cars}`)
			assert(sim.citizens[1].origin == "Friend", "Slot 1 should be Friend")
			assert(sim.citizens[3].origin == "Procedural", "Slot 3 should be Procedural fallback")

			local newlyHydrated = Simulation.applyFriends(sim, {
				{ userId = 101, username = "builder_pal", displayName = "BuilderPal" },
				{ userId = 303, username = "late_join_friend", displayName = "LateFriend" },
			})
			assert(#newlyHydrated == 1, "Should hydrate exactly 1 new unique friend")
		end,
	},
	{
		name = "Multi-day 44-citizen simulation runs multi-floor routines and car commutes without deadlocks",
		fn = function()
			local sim = Simulation.new({
				seed = 1337,
				population = 44,
				startMinuteOfDay = 0,
			})

			local totalWakes: { [string]: number } = {}
			local totalWorkMins: { [string]: number } = {}
			local totalMeals: { [string]: number } = {}
			local totalPoops: { [string]: number } = {}
			local totalHomeArrivals: { [string]: number } = {}
			local totalSleepMins: { [string]: number } = {}
			local totalCarTripsAcrossCity = 0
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
					totalCarTripsAcrossCity += c.dailyStats.carTripsToday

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
						assert(
							not c.isDriving,
							`Citizen {c.id} cannot occupy a station while driving!`
						)
					end
				end

				Simulation.step(sim, 5)
			end

			assert(
				totalCarTripsAcrossCity >= 50,
				`Expected >= 50 car commute trips across 2 days, got {totalCarTripsAcrossCity}`
			)

			for _, c in sim.citizens do
				assert(
					totalWakes[c.id] >= 1,
					`Citizen {c.id} ({c.displayName}) never woke up across 2 days`
				)
				assert(
					totalWorkMins[c.id] >= 260,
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
					totalSleepMins[c.id] >= 260,
					`Citizen {c.id} ({c.displayName}) slept too little: {totalSleepMins[c.id]}m`
				)
			end

			local patternCount = 0
			for _ in distinctOrderPatterns do
				patternCount += 1
			end
			assert(
				patternCount >= 3,
				`Expected at least 3 distinct daily routine orderings, got {patternCount}`
			)
		end,
	},
	{
		name = "Diagnostics.buildReport includes vehicle status, car trips, spoken summary, and future plan",
		fn = function()
			local sim = Simulation.new({
				seed = 2026,
				population = 24,
				startMinuteOfDay = 390,
				friends = {
					{ userId = 555, username = "best_buddy", displayName = "BestBuddy" },
				},
			})

			Simulation.step(sim, 180)
			Simulation.triggerMealRush(sim, 35)
			Simulation.step(sim, 120)
			Simulation.triggerCoffeeRush(sim, 30)
			Simulation.step(sim, 180)

			local report = Diagnostics.buildReport(sim, sim.citizens[1].id)
			assert(report ~= nil, "Expected non-nil diagnostic report")
			if report ~= nil then
				assert(report.clockText == "14:30", `Expected clock 14:30, got {report.clockText}`)
				assert(#report.vehicleSummary > 5, "Expected vehicleSummary in report")
				assert(
					string.find(report.formattedText, "Vehicle    :", 1, true) ~= nil,
					"Expected Vehicle line in formattedText"
				)
				assert(
					string.find(report.formattedText, "Car Trips:", 1, true) ~= nil,
					"Expected Car Trips tally in formattedText"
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
