--!strict

local Rng = require("./Rng")
local TimeUtil = require("./TimeUtil")
local Types = require("./Types")

local CitizenGenerator = {}

local FIRST_NAMES: { string } = {
	"Alex",
	"Casey",
	"Jordan",
	"Morgan",
	"Riley",
	"Sam",
	"Taylor",
	"Avery",
	"Quinn",
	"Dana",
	"Robin",
	"Jamie",
	"Drew",
	"Skyler",
	"Frankie",
	"Logan",
	"Milo",
	"Nora",
	"Toby",
	"Hazel",
	"Felix",
	"Iris",
	"Oscar",
	"Cleo",
	"Gus",
	"Junie",
	"Otis",
	"Vera",
}

local LAST_NAMES: { string } = {
	"Mercer",
	"Vance",
	"Kim",
	"Patel",
	"Okafor",
	"Reyes",
	"Sato",
	"Bauer",
	"Lindqvist",
	"Kowalski",
	"Chen",
	"Finch",
	"Holloway",
	"Bell",
	"Pratt",
	"Gallagher",
	"Benson",
	"Soto",
	"Diaz",
	"Cho",
}

local OFFICE_JOB_TITLES: { string } = {
	"Spreadsheet Wrangler",
	"Packet Dispatcher",
	"Senior Widget Inspector",
	"Print Queue Marshal",
	"Sprocket Polisher",
	"Forecast Analyst",
	"Clipboard Auditor",
	"Supply Clerk",
	"Systems Gremlin",
}

local CAFE_JOB_TITLES: { string } = {
	"Head Barista",
	"Noodle Architect",
	"Short-Order Alchemist",
	"Pastry Engineer",
}

local SKIN_TONES: { Types.Rgb } = {
	{ r = 245, g = 212, b = 186 },
	{ r = 228, g = 184, b = 148 },
	{ r = 198, g = 146, b = 108 },
	{ r = 154, g = 104, b = 74 },
	{ r = 108, g = 72, b = 52 },
	{ r = 252, g = 224, b = 166 },
}

local SHIRT_COLORS: { Types.Rgb } = {
	{ r = 66, g = 128, b = 196 },
	{ r = 204, g = 82, b = 78 },
	{ r = 74, g = 156, b = 112 },
	{ r = 222, g = 168, b = 64 },
	{ r = 136, g = 98, b = 184 },
	{ r = 58, g = 152, b = 168 },
	{ r = 228, g = 228, b = 232 },
	{ r = 216, g = 116, b = 62 },
}

local PANTS_COLORS: { Types.Rgb } = {
	{ r = 46, g = 58, b = 78 },
	{ r = 64, g = 62, b = 60 },
	{ r = 88, g = 72, b = 56 },
	{ r = 38, g = 42, b = 48 },
	{ r = 72, g = 92, b = 116 },
}

local HAIR_COLORS: { Types.Rgb } = {
	{ r = 42, g = 34, b = 28 },
	{ r = 98, g = 64, b = 40 },
	{ r = 196, g = 158, b = 88 },
	{ r = 156, g = 68, b = 46 },
	{ r = 148, g = 152, b = 160 },
}

local ACCESSORIES: { Types.AccessoryKind } = {
	"None",
	"Cap",
	"Glasses",
	"Beanie",
	"Headphones",
}

local SHIFT_SPECS: {
	{
		archetype: Types.ShiftArchetype,
		shiftStart: number,
		shiftEnd: number,
		wake: number,
		sleep: number,
	}
} =
	{
		-- EarlyBird: 06:00 - 14:00, wakes 05:00, sleeps 21:00
		{ archetype = "EarlyBird", shiftStart = 360, shiftEnd = 840, wake = 300, sleep = 1260 },
		-- NineToFive: 09:00 - 17:00, wakes 07:15, sleeps 22:45
		{ archetype = "NineToFive", shiftStart = 540, shiftEnd = 1020, wake = 435, sleep = 1365 },
		-- NineToFive staggered: 08:30 - 16:30, wakes 07:00, sleeps 22:30
		{ archetype = "NineToFive", shiftStart = 510, shiftEnd = 990, wake = 420, sleep = 1350 },
		-- SwingShift: 13:00 - 21:00, wakes 09:30, sleeps 01:00
		{ archetype = "SwingShift", shiftStart = 780, shiftEnd = 1260, wake = 570, sleep = 60 },
		-- NightOwl: 21:00 - 05:00, wakes 19:15, sleeps 07:30
		{ archetype = "NightOwl", shiftStart = 1260, shiftEnd = 300, wake = 1155, sleep = 450 },
	}

local function capitalizeFirst(word: string): string
	if #word == 0 then
		return word
	end
	return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
end

local function chooseTraits(rng: Rng.Rng): { Types.CitizenTrait }
	local primaryPool: { Types.CitizenTrait } = {
		"MorningCoffee",
		"HeavySleeper",
		"IronStomach",
		"FrequentFlyer",
	}
	local secondaryPool: { Types.CitizenTrait } = {
		"Workaholic",
		"NightSnacker",
		"Punctual",
	}
	return {
		rng:pick(primaryPool),
		rng:pick(secondaryPool),
	}
end

local function hasTrait(traits: { Types.CitizenTrait }, target: Types.CitizenTrait): boolean
	for _, t in traits do
		if t == target then
			return true
		end
	end
	return false
end

function CitizenGenerator.generate(
	city: Types.City,
	seed: number,
	requestedCount: number,
	startMinuteOfDay: number,
	friends: { Types.FriendIdentity }?
): { Types.Citizen }
	local rng = Rng.new(seed + 7919)

	type HomeSlot = {
		buildingId: string,
		bedStationId: string,
		loungeStationId: string,
	}
	type WorkSlot = {
		buildingId: string,
		buildingKind: Types.BuildingKind,
		workStationId: string,
	}

	local homeSlots: { HomeSlot } = {}
	local workSlots: { WorkSlot } = {}

	for _, bldg in city.buildings do
		if bldg.kind == "Residential" then
			local beds: { string } = {}
			local lounges: { string } = {}
			for _, stId in bldg.stationIds do
				local st = city.stationsById[stId]
				if st ~= nil then
					if st.kind == "Bed" then
						table.insert(beds, st.id)
					elseif st.kind == "Lounge" then
						table.insert(lounges, st.id)
					end
				end
			end
			local count = math.min(#beds, #lounges)
			for i = 1, count do
				table.insert(homeSlots, {
					buildingId = bldg.id,
					bedStationId = beds[i],
					loungeStationId = lounges[i],
				})
			end
		elseif bldg.kind == "Workplace" or bldg.kind == "Cafe" then
			for _, stId in bldg.stationIds do
				local st = city.stationsById[stId]
				if st ~= nil and st.kind == "Workstation" then
					table.insert(workSlots, {
						buildingId = bldg.id,
						buildingKind = bldg.kind,
						workStationId = st.id,
					})
				end
			end
		end
	end

	rng:shuffle(homeSlots)
	rng:shuffle(workSlots)

	local maxPossible = math.min(#homeSlots, #workSlots)
	local count = math.clamp(requestedCount, 1, maxPossible)

	local friendList: { Types.FriendIdentity } = {}
	if friends ~= nil then
		for _, f in friends do
			table.insert(friendList, f)
		end
	end

	local usedNames: { [string]: boolean } = {}
	local citizens: { Types.Citizen } = {}

	for i = 1, count do
		local homeSlot = homeSlots[i]
		local homeBldg = city.buildingsById[homeSlot.buildingId]
		local chosenWorkIdx = 1
		for wIdx, candidate in workSlots do
			local workBldg = city.buildingsById[candidate.buildingId]
			if
				homeBldg ~= nil
				and workBldg ~= nil
				and (
					homeBldg.blockRow ~= workBldg.blockRow
					or homeBldg.blockCol ~= workBldg.blockCol
				)
			then
				chosenWorkIdx = wIdx
				break
			end
		end
		local workSlot = table.remove(workSlots, chosenWorkIdx) :: WorkSlot

		local friendEntry = friendList[i]
		local origin: Types.CitizenOrigin = "Procedural"
		local displayName: string
		local friendUserId: number? = nil
		local friendUsername: string? = nil

		if friendEntry ~= nil then
			origin = "Friend"
			friendUserId = friendEntry.userId
			friendUsername = friendEntry.username
			if #friendEntry.displayName > 0 then
				displayName = friendEntry.displayName
			else
				displayName = friendEntry.username
			end
		else
			local attempts = 0
			repeat
				attempts += 1
				local first = capitalizeFirst(rng:pick(FIRST_NAMES))
				local last = capitalizeFirst(rng:pick(LAST_NAMES))
				displayName = first .. " " .. last
			until not usedNames[displayName] or attempts > 20
			usedNames[displayName] = true
		end

		local shiftPickIndex = if i % 6 == 0
			then 5 -- NightOwl
			elseif i % 5 == 0 then 4 -- SwingShift
			elseif i % 4 == 0 then 1 -- EarlyBird
			elseif i % 2 == 0 then 2 -- NineToFive
			else 3 -- Staggered NineToFive
		local shiftSpec = SHIFT_SPECS[shiftPickIndex]
		local jitter = rng:nextInt(-15, 15)
		local plannedWake = TimeUtil.normalizeMinute(shiftSpec.wake + jitter)
		local plannedSleep = TimeUtil.normalizeMinute(shiftSpec.sleep + jitter)

		local traits = chooseTraits(rng)
		local oversleep = 0
		if hasTrait(traits, "HeavySleeper") and not hasTrait(traits, "Punctual") then
			oversleep = rng:nextInt(30, 70)
		elseif not hasTrait(traits, "Punctual") then
			oversleep = rng:nextInt(0, 15)
		end

		local hungerRate = rng:nextRange(0.13, 0.17)
		local comfortHunger = rng:nextRange(52, 62)
		local emergencyHunger = rng:nextRange(86, 92)
		local mealDuration = rng:nextInt(12, 18)
		local mealBowelBoost = rng:nextRange(15, 24)

		if hasTrait(traits, "NightSnacker") then
			hungerRate *= 1.15
		end

		local bowelRate = rng:nextRange(0.068, 0.095)
		local wakeSpike = rng:nextRange(8, 15)
		local comfortThreshold = rng:nextRange(54, 65)
		local emergencyThreshold = rng:nextRange(85, 91)

		if hasTrait(traits, "MorningCoffee") then
			wakeSpike += 22
			mealBowelBoost += 6
		end
		if hasTrait(traits, "IronStomach") then
			bowelRate *= 0.68
			mealBowelBoost *= 0.72
			comfortThreshold = math.min(75, comfortThreshold + 11)
		end
		if hasTrait(traits, "FrequentFlyer") then
			bowelRate *= 1.35
			comfortThreshold = math.max(43, comfortThreshold - 10)
		end

		local commuteLead = if hasTrait(traits, "Punctual") then 38 else 26
		local effectiveWake = TimeUtil.normalizeMinute(plannedWake + oversleep)

		local outfit: Types.ProceduralOutfit = {
			skinColor = rng:pick(SKIN_TONES),
			shirtColor = rng:pick(SHIRT_COLORS),
			pantsColor = rng:pick(PANTS_COLORS),
			hairColor = rng:pick(HAIR_COLORS),
			accessoryColor = rng:pick(SHIRT_COLORS),
			accessoryKind = rng:pick(ACCESSORIES),
		}

		local citizenId = string.format("NPC_%02d", i)
		local jobTitle = if workSlot.buildingKind == "Cafe"
			then rng:pick(CAFE_JOB_TITLES)
			else rng:pick(OFFICE_JOB_TITLES)

		local isSleepingAtStart =
			TimeUtil.isMinuteInWindow(startMinuteOfDay, plannedSleep, effectiveWake)
		local isWorkWindowAtStart = TimeUtil.isMinuteInWindow(
			startMinuteOfDay,
			TimeUtil.normalizeMinute(shiftSpec.shiftStart - commuteLead),
			shiftSpec.shiftEnd
		)

		local initialActivity: Types.ActivityKind
		local initialStation: Types.Station
		local initialFatigue: number
		local initialHunger: number
		local initialBowel: number
		local hasWoken = false

		if isSleepingAtStart then
			initialActivity = "Sleeping"
			initialStation = city.stationsById[homeSlot.bedStationId]
			initialFatigue = rng:nextRange(18, 48)
			initialHunger = rng:nextRange(32, 62)
			initialBowel = rng:nextRange(20, 56)
			hasWoken = false
		elseif isWorkWindowAtStart then
			initialActivity = "Working"
			initialStation = city.stationsById[workSlot.workStationId]
			initialFatigue = rng:nextRange(20, 45)
			initialHunger = rng:nextRange(25, 64)
			initialBowel = rng:nextRange(28, 68)
			hasWoken = true
		else
			initialActivity = "RelaxingAtHome"
			initialStation = city.stationsById[homeSlot.loungeStationId]
			initialFatigue = rng:nextRange(15, 40)
			initialHunger = rng:nextRange(35, 68)
			initialBowel = rng:nextRange(24, 62)
			hasWoken = true
		end

		initialStation.occupantId = citizenId

		local shiftDuration = TimeUtil.windowDuration(shiftSpec.shiftStart, shiftSpec.shiftEnd)
		local startLogSummary = if initialActivity == "Sleeping"
			then string.format("Sleeping at %s", initialStation.label)
			elseif initialActivity == "Working" then string.format(
				"Working shift at %s",
				initialStation.label
			)
			else string.format("Relaxing at home (%s)", initialStation.label)
		local startCategory: Types.LogCategory = if initialActivity == "Sleeping"
			then "Sleep"
			elseif initialActivity == "Working" then "Work"
			else "Home"

		local citizen: Types.Citizen = {
			id = citizenId,
			index = i,
			displayName = displayName,
			origin = origin,
			friendUserId = friendUserId,
			friendUsername = friendUsername,
			jobTitle = jobTitle,
			shiftArchetype = shiftSpec.archetype,
			shiftStartMinute = shiftSpec.shiftStart,
			shiftEndMinute = shiftSpec.shiftEnd,
			plannedWakeMinute = plannedWake,
			plannedSleepMinute = plannedSleep,
			effectiveWakeMinute = effectiveWake,
			oversleepMinutes = oversleep,
			commuteLeadMinutes = commuteLead,
			traits = traits,
			outfit = outfit,

			homeBuildingId = homeSlot.buildingId,
			bedStationId = homeSlot.bedStationId,
			homeLoungeStationId = homeSlot.loungeStationId,
			workBuildingId = workSlot.buildingId,
			workStationId = workSlot.workStationId,

			hungerRatePerMinute = hungerRate,
			comfortHungerThreshold = comfortHunger,
			emergencyHungerThreshold = emergencyHunger,
			mealDurationMinutes = mealDuration,
			mealBowelBoost = mealBowelBoost,

			bowelRatePerMinute = bowelRate,
			wakeBowelSpike = wakeSpike,
			comfortBowelThreshold = comfortThreshold,
			emergencyBowelThreshold = emergencyThreshold,
			fatigueRatePerMinute = rng:nextRange(0.052, 0.068),
			sleepRecoveryPerMinute = rng:nextRange(0.19, 0.24),
			walkSpeedStudsPerSimMinute = rng:nextRange(18.0, 22.5),
			poopDurationMinutes = rng:nextInt(7, 13),

			activity = initialActivity,
			resumeActivity = nil,
			interruptReason = nil,
			currentNodeId = initialStation.nodeId,
			position = {
				x = initialStation.position.x,
				y = initialStation.position.y,
				z = initialStation.position.z,
			},
			facingYawDeg = initialStation.facingYawDeg,
			occupiedStationId = initialStation.id,
			targetStationId = initialStation.id,
			targetBuildingId = initialStation.buildingId,
			pathNodeIds = {},
			pathIndex = 1,
			actionRemainingMinutes = 0,
			waitRetryMinutes = 0,

			needs = {
				fatigue = initialFatigue,
				hunger = initialHunger,
				bowel = initialBowel,
			},
			hasWokenThisCycle = hasWoken,
			skippedBreakfastDay = nil,
			skippedMorningToiletDay = nil,
			proactiveMealDoneShiftDay = nil,
			proactivePoopDoneShiftDay = nil,
			dailyStats = {
				wokeUpCount = if hasWoken then 1 else 0,
				workMinutesToday = 0,
				shiftTargetMinutes = shiftDuration,
				mealCountToday = 0,
				poopCountToday = 0,
				cameHomeCount = 0,
				sleepMinutesToday = 0,
				detoursToday = 0,
				interruptsToday = 0,
				milestonesOrder = if initialActivity == "Sleeping"
					then { "Sleep" }
					elseif initialActivity == "Working" then { "WakeUp", "Work" }
					else { "WakeUp" },
			},
			todayLogs = {
				{
					day = 1,
					startMinute = math.floor(startMinuteOfDay),
					endMinute = nil,
					category = startCategory,
					summary = startLogSummary,
					isInterrupt = false,
				},
			},
			activeLogIndex = 1,
			yesterdaySummary = nil,
		}

		table.insert(citizens, citizen)
	end

	return citizens
end

return CitizenGenerator
