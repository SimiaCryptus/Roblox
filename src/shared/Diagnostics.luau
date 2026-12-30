--!strict

local Navigation = require("./Navigation")
local TimeUtil = require("./TimeUtil")
local Types = require("./Types")

local Diagnostics = {}

local ACTIVITY_LABELS: { [Types.ActivityKind]: string } = {
	Sleeping = "Sleeping",
	WakingUp = "Waking Up",
	CommutingToWork = "Commuting to Work",
	Working = "Working Shift",
	SeekingFood = "Heading to Eat",
	Eating = "Eating Meal",
	SeekingToilet = "Heading to Restroom",
	Pooping = "Using Restroom (Pooping)",
	CommutingHome = "Commuting Home",
	RelaxingAtHome = "Relaxing at Home",
}

local function describeCurrentLocation(sim: Types.SimulationState, citizen: Types.Citizen): string
	local city = sim.city
	if citizen.isDriving and citizen.carId ~= nil then
		local closestName = "City Avenue"
		local closestDist = math.huge
		for _, bldg in city.buildings do
			local d = Navigation.distanceXZ(citizen.position, bldg.center)
			if d < closestDist then
				closestDist = d
				closestName = "Driving past " .. bldg.name
			end
		end
		return string.format("In Car %s (%s)", citizen.carId, closestName)
	end

	if citizen.occupiedStationId ~= nil then
		local st = city.stationsById[citizen.occupiedStationId]
		if st ~= nil then
			local bldg = city.buildingsById[st.buildingId]
			if bldg ~= nil then
				return string.format("%s — %s", bldg.name, st.label)
			end
			return st.label
		end
	end

	local floorNum = math.max(1, math.floor((citizen.position.y + 2) / city.floorHeight) + 1)
	local node = city.navNodes[citizen.currentNodeId]
	if node ~= nil and node.buildingId ~= nil then
		local bldg = city.buildingsById[node.buildingId]
		if bldg ~= nil then
			local floorTag = if bldg.stories > 1 then string.format(" (%dF)", floorNum) else ""
			return "Inside / near " .. bldg.name .. floorTag
		end
	end

	local closestName = "City Sidewalk"
	local closestDist = math.huge
	for _, bldg in city.buildings do
		local d = Navigation.distanceXZ(citizen.position, bldg.center)
		if d < closestDist then
			closestDist = d
			closestName = "Sidewalk near " .. bldg.name
		end
	end
	return closestName
end

local function describeVehicleStatus(sim: Types.SimulationState, citizen: Types.Citizen): string
	if not citizen.hasCar or citizen.carId == nil then
		return "Pedestrian Commuter (no car)"
	end
	local car = sim.carsById[citizen.carId]
	if car == nil then
		return "Pedestrian Commuter"
	end
	if citizen.isDriving then
		local brakeNote = if car.isBraking then " [yielding to traffic]" else ""
		return string.format("Driving Personal Car %s%s", car.id, brakeNote)
	elseif citizen.travelMode == "WalkToCar" then
		return string.format("Walking to parked Car %s at curb", car.id)
	elseif car.currentBuildingId ~= nil then
		local bldg = sim.city.buildingsById[car.currentBuildingId]
		local bName = if bldg ~= nil then bldg.name else car.currentBuildingId
		return string.format("Personal Car %s (parked outside %s)", car.id, bName)
	end
	return string.format("Personal Car %s", car.id)
end

local function estimateTransitRemainingMinutes(
	sim: Types.SimulationState,
	citizen: Types.Citizen
): number
	local city = sim.city
	local totalMins = 0

	if
		citizen.travelMode == "WalkToCar"
		or citizen.travelMode == "Walking"
		or citizen.travelMode == "WalkFromCar"
	then
		if #citizen.pathNodeIds > 0 and citizen.pathIndex <= #citizen.pathNodeIds then
			local pedDist = 0
			local cursor = citizen.position
			for i = citizen.pathIndex, #citizen.pathNodeIds do
				local node = city.navNodes[citizen.pathNodeIds[i]]
				if node ~= nil then
					pedDist += Navigation.distance(cursor, node.position)
					cursor = node.position
				end
			end
			totalMins += pedDist / math.max(1, citizen.walkSpeedStudsPerSimMinute)
		end
	end

	if citizen.travelMode == "WalkToCar" or citizen.travelMode == "Driving" then
		local car = if citizen.carId ~= nil then sim.carsById[citizen.carId] else nil
		local carSpeed = if car ~= nil then car.speedStudsPerSimMinute else 72
		if
			#citizen.drivePathNodeIds > 0
			and citizen.drivePathIndex <= #citizen.drivePathNodeIds
		then
			local driveDist = 0
			local cursor = if car ~= nil then car.position else citizen.position
			for i = citizen.drivePathIndex, #citizen.drivePathNodeIds do
				local rNode = city.roadNodes[citizen.drivePathNodeIds[i]]
				if rNode ~= nil then
					driveDist += Navigation.distanceXZ(cursor, rNode.position)
					cursor = rNode.position
				end
			end
			totalMins += (driveDist / math.max(10, carSpeed)) + 1.0 -- +1m for parking & walking inside
		end
	end

	return totalMins
end

local function describeDestination(sim: Types.SimulationState, citizen: Types.Citizen): string
	local city = sim.city
	if
		citizen.activity == "CommutingToWork"
		or citizen.activity == "CommutingHome"
		or citizen.activity == "SeekingFood"
		or citizen.activity == "SeekingToilet"
	then
		local eta = estimateTransitRemainingMinutes(sim, citizen)
		local targetLabel = "Destination"
		if citizen.targetStationId ~= nil then
			local st = city.stationsById[citizen.targetStationId]
			if st ~= nil then
				local bldg = city.buildingsById[st.buildingId]
				targetLabel = if bldg ~= nil
					then string.format("%s (%s)", bldg.name, st.label)
					else st.label
			end
		end
		local modeTag = if citizen.isDriving
			then "Driving to"
			elseif citizen.travelMode == "WalkToCar" then "Heading to car ->"
			else "Walking to"
		return string.format("%s %s (ETA ~%s)", modeTag, targetLabel, TimeUtil.formatDuration(eta))
	elseif
		citizen.activity == "Pooping"
		or citizen.activity == "Eating"
		or citizen.activity == "WakingUp"
	then
		local actLabel = if citizen.activity == "Pooping"
			then "Using Restroom (Pooping)"
			elseif citizen.activity == "Eating" then "Eating Meal"
			else "Waking Up"
		return string.format(
			"Completing %s (~%s left)",
			actLabel,
			TimeUtil.formatDuration(citizen.actionRemainingMinutes)
		)
	elseif citizen.activity == "Working" then
		return string.format(
			"Scheduled at desk until %s",
			TimeUtil.formatClock(citizen.shiftEndMinute)
		)
	elseif citizen.activity == "Sleeping" then
		return string.format(
			"Asleep until ~%s (planned %s)",
			TimeUtil.formatClock(citizen.effectiveWakeMinute),
			TimeUtil.formatClock(citizen.plannedWakeMinute)
		)
	else
		return "At home (no active transit)"
	end
end

local function buildProjectedPlan(
	sim: Types.SimulationState,
	citizen: Types.Citizen
): { Types.PlannedStep }
	local city = sim.city
	local now = math.floor(sim.minuteOfDay)
	local homeBldg = city.buildingsById[citizen.homeBuildingId]
	local workBldg = city.buildingsById[citizen.workBuildingId]
	local homeName = if homeBldg ~= nil then homeBldg.name else "Home"
	local workName = if workBldg ~= nil then workBldg.name else "Workplace"
	local commuteNoun = if citizen.hasCar then "Drive car" else "Walk"

	local steps: { Types.PlannedStep } = {}

	local function addStep(
		startMin: number,
		endMin: number,
		activity: string,
		loc: string,
		note: string?
	)
		local label =
			string.format("%s - %s", TimeUtil.formatClock(startMin), TimeUtil.formatClock(endMin))
		table.insert(steps, {
			startMinute = startMin,
			endMinute = endMin,
			timeLabel = label,
			activity = activity,
			locationName = loc,
			note = note,
		})
	end

	local cursor = now
	if citizen.activity == "Eating" or citizen.activity == "SeekingFood" then
		local transitEta = if citizen.activity == "SeekingFood"
			then math.ceil(estimateTransitRemainingMinutes(sim, citizen))
			else 0
		local finishOffset = transitEta
			+ (
				if citizen.activity == "Eating"
					then math.ceil(citizen.actionRemainingMinutes)
					else citizen.mealDurationMinutes
			)
		local endMin = TimeUtil.normalizeMinute(cursor + math.max(2, finishOffset))
		addStep(
			cursor,
			endMin,
			"Finish eating meal & reset hunger to 0%",
			describeCurrentLocation(sim, citizen),
			string.format("Digestion adds ~%d%% bowel urgency", math.floor(citizen.mealBowelBoost))
		)
		cursor = endMin
	elseif citizen.activity == "Pooping" or citizen.activity == "SeekingToilet" then
		local transitEta = if citizen.activity == "SeekingToilet"
			then math.ceil(estimateTransitRemainingMinutes(sim, citizen))
			else 0
		local finishOffset = transitEta
			+ (
				if citizen.activity == "Pooping"
					then math.ceil(citizen.actionRemainingMinutes)
					else citizen.poopDurationMinutes
			)
		local endMin = TimeUtil.normalizeMinute(cursor + math.max(2, finishOffset))
		local resumeAct = citizen.resumeActivity
		addStep(
			cursor,
			endMin,
			"Finish restroom stop & reset bowel need to 0%",
			describeCurrentLocation(sim, citizen),
			if resumeAct ~= nil
				then "Then resume " .. (ACTIVITY_LABELS[resumeAct] or resumeAct)
				else nil
		)
		cursor = endMin
	end

	type EventMarker = {
		offsetFromCursor: number,
		minuteOfDay: number,
		kind: "Wake"
			| "DepartWork"
			| "ShiftStart"
			| "ShiftEnd"
			| "ArriveHome"
			| "Bedtime"
			| "EstMeal"
			| "EstPoop",
	}

	local departWorkMin =
		TimeUtil.normalizeMinute(citizen.shiftStartMinute - citizen.commuteLeadMinutes)
	local arriveHomeMin = TimeUtil.normalizeMinute(citizen.shiftEndMinute + 18)

	local markers: { EventMarker } = {
		{
			offsetFromCursor = TimeUtil.minutesUntil(cursor, citizen.effectiveWakeMinute),
			minuteOfDay = citizen.effectiveWakeMinute,
			kind = "Wake",
		},
		{
			offsetFromCursor = TimeUtil.minutesUntil(cursor, departWorkMin),
			minuteOfDay = departWorkMin,
			kind = "DepartWork",
		},
		{
			offsetFromCursor = TimeUtil.minutesUntil(cursor, citizen.shiftEndMinute),
			minuteOfDay = citizen.shiftEndMinute,
			kind = "ShiftEnd",
		},
		{
			offsetFromCursor = TimeUtil.minutesUntil(cursor, citizen.plannedSleepMinute),
			minuteOfDay = citizen.plannedSleepMinute,
			kind = "Bedtime",
		},
	}

	local currentHunger = if citizen.activity == "Eating"
			or citizen.activity == "SeekingFood"
		then 0
		else citizen.needs.hunger
	local targetHunger = citizen.comfortHungerThreshold
	local remainingHungerMargin = math.max(12, targetHunger - currentHunger)
	local estMinsToMeal =
		math.floor(remainingHungerMargin / math.max(0.04, citizen.hungerRatePerMinute))
	if estMinsToMeal > 5 and estMinsToMeal <= 1080 then
		local mealMarker: EventMarker = {
			offsetFromCursor = estMinsToMeal,
			minuteOfDay = TimeUtil.normalizeMinute(cursor + estMinsToMeal),
			kind = "EstMeal",
		}
		table.insert(markers, mealMarker)
	end

	local currentBowel = if citizen.activity == "Pooping"
			or citizen.activity == "SeekingToilet"
		then 0
		else citizen.needs.bowel
	local targetThreshold = citizen.comfortBowelThreshold
	local remainingBowelMargin = math.max(10, targetThreshold - currentBowel)
	local estMinsToPoop =
		math.floor(remainingBowelMargin / math.max(0.03, citizen.bowelRatePerMinute))
	if estMinsToPoop > 5 and estMinsToPoop <= 1080 then
		local poopMarker: EventMarker = {
			offsetFromCursor = estMinsToPoop,
			minuteOfDay = TimeUtil.normalizeMinute(cursor + estMinsToPoop),
			kind = "EstPoop",
		}
		table.insert(markers, poopMarker)
	end

	table.sort(markers, function(a: EventMarker, b: EventMarker): boolean
		return a.offsetFromCursor < b.offsetFromCursor
	end)

	local inWorkNow = TimeUtil.isMinuteInWindow(cursor, departWorkMin, citizen.shiftEndMinute)
	local inSleepNow =
		TimeUtil.isMinuteInWindow(cursor, citizen.plannedSleepMinute, citizen.effectiveWakeMinute)

	if inWorkNow then
		addStep(
			cursor,
			citizen.shiftEndMinute,
			string.format("Work shift as %s", citizen.jobTitle),
			workName,
			if citizen.needs.hunger >= citizen.comfortHungerThreshold
				then "Lunch break imminent"
				elseif
					citizen.needs.bowel >= citizen.comfortBowelThreshold
				then "Restroom break likely"
				else nil
		)
	elseif inSleepNow then
		local wakeNote = if citizen.oversleepMinutes >= 15
			then string.format(
				"Planned %s, projected oversleep +%dm",
				TimeUtil.formatClock(citizen.plannedWakeMinute),
				citizen.oversleepMinutes
			)
			else "On-time wake projected"
		addStep(cursor, citizen.effectiveWakeMinute, "Sleep & recover energy", homeName, wakeNote)
	end

	for _, m in markers do
		if m.offsetFromCursor > 0 and m.offsetFromCursor <= 1080 then
			if m.kind == "Wake" and not inWorkNow then
				local wakeEnd = TimeUtil.normalizeMinute(m.minuteOfDay + 20)
				addStep(
					m.minuteOfDay,
					wakeEnd,
					"Wake up, breakfast & morning routine",
					homeName,
					string.format(
						"Morning bowel spike +%d%% expected",
						math.floor(citizen.wakeBowelSpike)
					)
				)
			elseif m.kind == "DepartWork" then
				addStep(
					m.minuteOfDay,
					citizen.shiftStartMinute,
					commuteNoun .. " to workplace",
					workName,
					nil
				)
				addStep(
					citizen.shiftStartMinute,
					citizen.shiftEndMinute,
					string.format("Work shift (%s)", citizen.jobTitle),
					workName,
					nil
				)
			elseif m.kind == "ShiftEnd" then
				addStep(
					m.minuteOfDay,
					arriveHomeMin,
					"Clock out & " .. string.lower(commuteNoun) .. " home",
					homeName,
					nil
				)
				if TimeUtil.minutesUntil(arriveHomeMin, citizen.plannedSleepMinute) < 600 then
					addStep(
						arriveHomeMin,
						citizen.plannedSleepMinute,
						"Dinner & unwind at home",
						homeName,
						nil
					)
				end
			elseif m.kind == "Bedtime" then
				addStep(
					m.minuteOfDay,
					citizen.effectiveWakeMinute,
					"Go to bed & sleep",
					homeName,
					nil
				)
			elseif m.kind == "EstMeal" then
				local mealEnd =
					TimeUtil.normalizeMinute(m.minuteOfDay + citizen.mealDurationMinutes)
				addStep(
					m.minuteOfDay,
					mealEnd,
					"Projected meal break (eat)",
					"Home kitchen / Cafe / Breakroom",
					string.format("Est. hunger threshold (~%d%%)", math.floor(targetHunger))
				)
			elseif m.kind == "EstPoop" then
				local poopEnd =
					TimeUtil.normalizeMinute(m.minuteOfDay + citizen.poopDurationMinutes)
				addStep(
					m.minuteOfDay,
					poopEnd,
					"Projected bathroom break (poop)",
					"Nearest available restroom",
					string.format("Est. bowel threshold (~%d%%)", math.floor(targetThreshold))
				)
			end
		end
	end

	return steps
end

function Diagnostics.buildReport(
	sim: Types.SimulationState,
	citizenId: string
): Types.DiagnosticReport?
	local citizen = sim.citizensById[citizenId]
	if citizen == nil then
		return nil
	end

	local city = sim.city
	local clockText = TimeUtil.formatClock(sim.minuteOfDay)
	local homeBldg = city.buildingsById[citizen.homeBuildingId]
	local workBldg = city.buildingsById[citizen.workBuildingId]
	local bedStation = city.stationsById[citizen.bedStationId]
	local workStation = city.stationsById[citizen.workStationId]

	local originLabel = if citizen.origin == "Friend"
		then string.format(
			"Friend (@%s, UserId #%d)",
			citizen.friendUsername or citizen.displayName,
			citizen.friendUserId or 0
		)
		else "Procedural Citizen"

	local homeSummary = string.format(
		"%s (%s)",
		if homeBldg ~= nil then homeBldg.name else citizen.homeBuildingId,
		if bedStation ~= nil then bedStation.label else citizen.bedStationId
	)
	local vehicleSummary = describeVehicleStatus(sim, citizen)
	local shiftWindowText = string.format(
		"%s - %s (%s)",
		TimeUtil.formatClock(citizen.shiftStartMinute),
		TimeUtil.formatClock(citizen.shiftEndMinute),
		citizen.shiftArchetype
	)
	local jobSummary = string.format(
		"%s @ %s [%s]",
		citizen.jobTitle,
		if workBldg ~= nil then workBldg.name else citizen.workBuildingId,
		if workStation ~= nil then workStation.label else citizen.workStationId
	)

	local traitStrings: { string } = {}
	for _, t in citizen.traits do
		table.insert(traitStrings, t)
	end
	local traitsText = table.concat(traitStrings, ", ")

	local baseStatus = ACTIVITY_LABELS[citizen.activity] or citizen.activity
	local currentStatusText = if citizen.isDriving
		then baseStatus .. " (Driving " .. (citizen.carId or "Car") .. ")"
		else baseStatus
	if citizen.interruptReason ~= nil then
		currentStatusText = currentStatusText .. " [INTERRUPTED]"
	end

	local locationText = describeCurrentLocation(sim, citizen)
	local destinationText = describeDestination(sim, citizen)

	local fatiguePct = math.clamp(math.floor(citizen.needs.fatigue + 0.5), 0, 100)
	local energyPct = 100 - fatiguePct
	local hungerPct = math.clamp(math.floor(citizen.needs.hunger + 0.5), 0, 100)
	local bowelPct = math.clamp(math.floor(citizen.needs.bowel + 0.5), 0, 100)

	local shiftTarget = math.max(1, citizen.dailyStats.shiftTargetMinutes)
	local workCompletionPct = math.clamp(
		math.floor((citizen.dailyStats.workMinutesToday / shiftTarget) * 100 + 0.5),
		0,
		100
	)
	local workProgressText = string.format(
		"%s / %s (%d%%)",
		TimeUtil.formatDuration(citizen.dailyStats.workMinutesToday),
		TimeUtil.formatDuration(shiftTarget),
		workCompletionPct
	)

	local routineOrderText = if #citizen.dailyStats.milestonesOrder > 0
		then table.concat(citizen.dailyStats.milestonesOrder, " -> ")
		else "Day just started"

	local completedLogs: { string } = {}
	for _, entry in citizen.todayLogs do
		local startStr = TimeUtil.formatClock(entry.startMinute)
		local endStr = if entry.endMinute ~= nil
			then TimeUtil.formatClock(entry.endMinute)
			else "NOW  "
		local tag = if entry.isInterrupt
			then "[!]"
			elseif entry.category == "Detour" then "[~]"
			elseif entry.category == "Drive" then "[C]"
			elseif entry.category == "Eat" or entry.category == "Food" then "[E]"
			elseif entry.category == "Poop" then "[P]"
			else "   "
		table.insert(
			completedLogs,
			string.format("%s - %s | %s %s", startStr, endStr, tag, entry.summary)
		)
	end

	local projectedPlan = buildProjectedPlan(sim, citizen)
	local nextStepSummary = if #projectedPlan > 0
		then string.format("Next: %s (%s)", projectedPlan[1].activity, projectedPlan[1].timeLabel)
		else "Continuing routine"

	local speechSummary = string.format(
		"[%s] %s! Energy %d%%, Hunger %d%%, Bowel %d%%. Today: %dx meals, %dx poops, %dx drives, %s worked. %s.",
		clockText,
		currentStatusText,
		energyPct,
		hungerPct,
		bowelPct,
		citizen.dailyStats.mealCountToday,
		citizen.dailyStats.poopCountToday,
		citizen.dailyStats.carTripsToday,
		TimeUtil.formatDuration(citizen.dailyStats.workMinutesToday),
		nextStepSummary
	)

	local lines: { string } = {
		"============================================================",
		string.format("CITIZEN DIAGNOSTIC REPORT — DAY %d @ %s", sim.day, clockText),
		"============================================================",
		string.format("Citizen    : %s (%s)", citizen.displayName, citizen.id),
		string.format("Origin     : %s", originLabel),
		string.format("Traits     : %s", traitsText),
		string.format("Residence  : %s", homeSummary),
		string.format("Employment : %s", jobSummary),
		string.format("Vehicle    : %s", vehicleSummary),
		string.format("Shift      : %s", shiftWindowText),
		"",
		"[CURRENT LIVE STATUS]",
		string.format("Activity   : %s", currentStatusText),
		string.format("Location   : %s", locationText),
		string.format("Progress   : %s", destinationText),
	}
	if citizen.interruptReason ~= nil then
		table.insert(lines, string.format("Interrupt  : %s", citizen.interruptReason))
	end

	table.insert(lines, "")
	table.insert(lines, "[VITALS & DAILY TALLY]")
	table.insert(lines, string.format("Energy     : %d%% (Fatigue: %d/100)", energyPct, fatiguePct))
	table.insert(
		lines,
		string.format(
			"Hunger     : %d/100 (Comfort: %d%%, Emergency: %d%%)",
			hungerPct,
			math.floor(citizen.comfortHungerThreshold + 0.5),
			math.floor(citizen.emergencyHungerThreshold + 0.5)
		)
	)
	table.insert(
		lines,
		string.format(
			"Bowel Need : %d/100 (Comfort: %d%%, Emergency: %d%%)",
			bowelPct,
			math.floor(citizen.comfortBowelThreshold + 0.5),
			math.floor(citizen.emergencyBowelThreshold + 0.5)
		)
	)
	table.insert(lines, string.format("Work Today : %s", workProgressText))
	table.insert(
		lines,
		string.format(
			"Meals: %d | Poops: %d | Car Trips: %d | Detours: %d | Interrupts: %d",
			citizen.dailyStats.mealCountToday,
			citizen.dailyStats.poopCountToday,
			citizen.dailyStats.carTripsToday,
			citizen.dailyStats.detoursToday,
			citizen.dailyStats.interruptsToday
		)
	)
	table.insert(lines, string.format("Order Today: %s", routineOrderText))
	if citizen.yesterdaySummary ~= nil then
		table.insert(lines, string.format("Yesterday  : %s", citizen.yesterdaySummary))
	end

	table.insert(lines, "")
	table.insert(lines, "[TODAY'S DIAGNOSTIC TIMELINE]")
	for _, logLine in completedLogs do
		table.insert(lines, logLine)
	end

	table.insert(lines, "")
	table.insert(lines, "[PROJECTED PLAN & NEXT ROUTINE STEPS]")
	for _, step in projectedPlan do
		local noteSuffix = if step.note ~= nil then " — " .. step.note else ""
		table.insert(
			lines,
			string.format(
				"%s | %s @ %s%s",
				step.timeLabel,
				step.activity,
				step.locationName,
				noteSuffix
			)
		)
	end
	table.insert(lines, "============================================================")

	return {
		citizenId = citizen.id,
		day = sim.day,
		minuteOfDay = sim.minuteOfDay,
		clockText = clockText,
		displayName = citizen.displayName,
		originLabel = originLabel,
		jobSummary = jobSummary,
		homeSummary = homeSummary,
		vehicleSummary = vehicleSummary,
		shiftWindowText = shiftWindowText,
		traitsText = traitsText,
		currentActivity = citizen.activity,
		currentStatusText = currentStatusText,
		locationText = locationText,
		destinationText = destinationText,
		interruptText = citizen.interruptReason,
		speechSummary = speechSummary,
		energyPercent = energyPct,
		fatiguePercent = fatiguePct,
		hungerPercent = hungerPct,
		bowelPercent = bowelPct,
		workProgressText = workProgressText,
		workCompletionPercent = workCompletionPct,
		mealCountToday = citizen.dailyStats.mealCountToday,
		poopCountToday = citizen.dailyStats.poopCountToday,
		carTripsToday = citizen.dailyStats.carTripsToday,
		detoursToday = citizen.dailyStats.detoursToday,
		interruptsToday = citizen.dailyStats.interruptsToday,
		routineOrderText = routineOrderText,
		yesterdaySummary = citizen.yesterdaySummary,
		completedLogs = completedLogs,
		projectedPlan = projectedPlan,
		formattedText = table.concat(lines, "\n"),
	}
end

return Diagnostics
