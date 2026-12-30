--!strict

local CitizenGenerator = require("./CitizenGenerator")
local CityGenerator = require("./CityGenerator")
local Navigation = require("./Navigation")
local Rng = require("./Rng")
local TimeUtil = require("./TimeUtil")
local Types = require("./Types")

local Simulation = {}

local MAX_SUBSTEP_MINUTES = 0.5

local function hasTrait(citizen: Types.Citizen, trait: Types.CitizenTrait): boolean
	for _, t in citizen.traits do
		if t == trait then
			return true
		end
	end
	return false
end

local function recordMilestone(citizen: Types.Citizen, tag: string)
	local list = citizen.dailyStats.milestonesOrder
	if #list == 0 or list[#list] ~= tag then
		table.insert(list, tag)
	end
end

local function closeActiveLog(citizen: Types.Citizen, minuteOfDay: number)
	local idx = citizen.activeLogIndex
	if idx ~= nil then
		local entry = citizen.todayLogs[idx]
		if entry ~= nil and entry.endMinute == nil then
			entry.endMinute = math.floor(minuteOfDay)
		end
		citizen.activeLogIndex = nil
	end
end

local function pushLog(
	sim: Types.SimulationState,
	citizen: Types.Citizen,
	category: Types.LogCategory,
	summary: string,
	isInterrupt: boolean,
	keepOpen: boolean
)
	local nowMin = math.floor(sim.minuteOfDay)
	closeActiveLog(citizen, nowMin)
	local entry: Types.LogEntry = {
		day = sim.day,
		startMinute = nowMin,
		endMinute = if keepOpen then nil else nowMin,
		category = category,
		summary = summary,
		isInterrupt = isInterrupt,
	}
	table.insert(citizen.todayLogs, entry)
	if keepOpen then
		citizen.activeLogIndex = #citizen.todayLogs
	end
end

local function pushInstantNote(
	sim: Types.SimulationState,
	citizen: Types.Citizen,
	category: Types.LogCategory,
	summary: string,
	isInterrupt: boolean
)
	local nowMin = math.floor(sim.minuteOfDay)
	local entry: Types.LogEntry = {
		day = sim.day,
		startMinute = nowMin,
		endMinute = nowMin,
		category = category,
		summary = summary,
		isInterrupt = isInterrupt,
	}
	-- Insert right before active open entry if one exists so timeline stays chronological
	local activeIdx = citizen.activeLogIndex
	if activeIdx ~= nil and activeIdx <= #citizen.todayLogs then
		table.insert(citizen.todayLogs, activeIdx, entry)
		citizen.activeLogIndex = activeIdx + 1
	else
		table.insert(citizen.todayLogs, entry)
	end
end

local function releaseStation(city: Types.City, citizen: Types.Citizen)
	local stId = citizen.occupiedStationId
	if stId ~= nil then
		local st = city.stationsById[stId]
		if st ~= nil and st.occupantId == citizen.id then
			st.occupantId = nil
		end
		citizen.occupiedStationId = nil
	end
end

local function occupyStation(city: Types.City, citizen: Types.Citizen, station: Types.Station)
	releaseStation(city, citizen)
	station.occupantId = citizen.id
	citizen.occupiedStationId = station.id
	citizen.currentNodeId = station.nodeId
	citizen.position = {
		x = station.position.x,
		y = station.position.y,
		z = station.position.z,
	}
	citizen.facingYawDeg = station.facingYawDeg
	citizen.pathNodeIds = {}
	citizen.pathIndex = 1
end

local function isInWorkWindow(citizen: Types.Citizen, minuteOfDay: number): boolean
	local departMinute =
		TimeUtil.normalizeMinute(citizen.shiftStartMinute - citizen.commuteLeadMinutes)
	return TimeUtil.isMinuteInWindow(minuteOfDay, departMinute, citizen.shiftEndMinute)
end

local function isInShiftHours(citizen: Types.Citizen, minuteOfDay: number): boolean
	return TimeUtil.isMinuteInWindow(minuteOfDay, citizen.shiftStartMinute, citizen.shiftEndMinute)
end

local function isInSleepWindow(citizen: Types.Citizen, minuteOfDay: number): boolean
	return TimeUtil.isMinuteInWindow(
		minuteOfDay,
		citizen.plannedSleepMinute,
		citizen.effectiveWakeMinute
	)
end

local function currentBuildingIdOfCitizen(city: Types.City, citizen: Types.Citizen): string?
	local node = city.navNodes[citizen.currentNodeId]
	if node ~= nil and node.buildingId ~= nil then
		return node.buildingId
	end
	return nil
end

local function ensureCurrentNodeValid(city: Types.City, citizen: Types.Citizen)
	if city.navNodes[citizen.currentNodeId] == nil then
		citizen.currentNodeId = Navigation.findNearestNodeId(city.navNodes, citizen.position)
	end
end

local function setRouteToStation(city: Types.City, citizen: Types.Citizen, station: Types.Station)
	ensureCurrentNodeValid(city, citizen)
	local startNodeId = Navigation.findNearestNodeId(city.navNodes, citizen.position)
	if startNodeId ~= "" then
		citizen.currentNodeId = startNodeId
	end
	local path, _ = Navigation.findPath(city.navNodes, citizen.currentNodeId, station.nodeId)
	citizen.targetStationId = station.id
	citizen.targetBuildingId = station.buildingId
	citizen.pathNodeIds = path
	citizen.pathIndex = 1
end

local function advanceMovement(city: Types.City, citizen: Types.Citizen, dtMinutes: number): boolean
	if #citizen.pathNodeIds == 0 or citizen.pathIndex > #citizen.pathNodeIds then
		return true
	end
	local remaining = citizen.walkSpeedStudsPerSimMinute * dtMinutes
	while remaining > 0 and citizen.pathIndex <= #citizen.pathNodeIds do
		local nodeId = citizen.pathNodeIds[citizen.pathIndex]
		local node = city.navNodes[nodeId]
		if node == nil then
			citizen.pathIndex += 1
		else
			local dist = Navigation.distance(citizen.position, node.position)
			if dist > 0.05 then
				citizen.facingYawDeg = Navigation.yawDegreesBetween(citizen.position, node.position)
			end
			if dist <= remaining then
				citizen.position = {
					x = node.position.x,
					y = node.position.y,
					z = node.position.z,
				}
				citizen.currentNodeId = node.id
				remaining -= dist
				citizen.pathIndex += 1
			else
				local ratio = remaining / dist
				citizen.position = {
					x = citizen.position.x + (node.position.x - citizen.position.x) * ratio,
					y = citizen.position.y + (node.position.y - citizen.position.y) * ratio,
					z = citizen.position.z + (node.position.z - citizen.position.z) * ratio,
				}
				remaining = 0
			end
		end
	end
	return citizen.pathIndex > #citizen.pathNodeIds
end

local function chooseBestToilet(
	sim: Types.SimulationState,
	citizen: Types.Citizen
): (Types.Station?, Types.Station?)
	local city = sim.city
	ensureCurrentNodeValid(city, citizen)
	local currentBldgId = currentBuildingIdOfCitizen(city, citizen)

	local bestFree: Types.Station? = nil
	local bestFreeScore = math.huge
	local occupiedLocal: Types.Station? = nil
	local fallbackClosest: Types.Station? = nil
	local fallbackClosestDist = math.huge

	for _, st in city.stations do
		if st.kind == "Toilet" then
			local _, dist = Navigation.findPath(city.navNodes, citizen.currentNodeId, st.nodeId)
			if dist < fallbackClosestDist then
				fallbackClosestDist = dist
				fallbackClosest = st
			end

			local isFree = (st.occupantId == nil or st.occupantId == citizen.id)
			if not isFree then
				if currentBldgId ~= nil and st.buildingId == currentBldgId then
					occupiedLocal = st
				end
			else
				-- Slight preference for toilet in the same building so citizens use their own bathroom first
				local sameBldgBonus = if currentBldgId ~= nil
						and st.buildingId == currentBldgId
					then -18
					else 0
				local score = dist + sameBldgBonus
				if score < bestFreeScore then
					bestFreeScore = score
					bestFree = st
				end
			end
		end
	end

	if bestFree ~= nil then
		return bestFree, occupiedLocal
	end
	return fallbackClosest, occupiedLocal
end

local function beginSeekingToilet(
	sim: Types.SimulationState,
	citizen: Types.Citizen,
	isInterrupt: boolean,
	reason: string,
	resumeAfter: Types.ActivityKind
)
	local city = sim.city
	local chosenToilet, occupiedLocal = chooseBestToilet(sim, citizen)
	if chosenToilet == nil then
		return
	end

	if occupiedLocal ~= nil and occupiedLocal.id ~= chosenToilet.id then
		local occupantName = "another citizen"
		if occupiedLocal.occupantId ~= nil then
			local occ = sim.citizensById[occupiedLocal.occupantId]
			if occ ~= nil then
				occupantName = occ.displayName
			end
		end
		citizen.dailyStats.detoursToday += 1
		pushInstantNote(
			sim,
			citizen,
			"Detour",
			string.format(
				"%s occupied by %s -> rerouted to %s",
				occupiedLocal.label,
				occupantName,
				chosenToilet.label
			),
			false
		)
	end

	if isInterrupt then
		citizen.dailyStats.interruptsToday += 1
		citizen.interruptReason = reason
	else
		citizen.interruptReason = nil
	end

	releaseStation(city, citizen)
	citizen.resumeActivity = resumeAfter
	citizen.activity = "SeekingToilet"
	citizen.waitRetryMinutes = 0
	setRouteToStation(city, citizen, chosenToilet)

	local prefix = if isInterrupt then "INTERRUPT: " else ""
	pushLog(
		sim,
		citizen,
		if isInterrupt then "Interrupt" else "Toilet",
		string.format("%s%s -> heading to %s", prefix, reason, chosenToilet.label),
		isInterrupt,
		true
	)
end

local function beginCommuteToWork(sim: Types.SimulationState, citizen: Types.Citizen, note: string?)
	local city = sim.city
	local workStation = city.stationsById[citizen.workStationId]
	local workBldg = city.buildingsById[citizen.workBuildingId]
	releaseStation(city, citizen)
	citizen.activity = "CommutingToWork"
	citizen.interruptReason = nil
	setRouteToStation(city, citizen, workStation)

	local destName = if workBldg ~= nil then workBldg.name else workStation.label
	local extra = if note ~= nil and #note > 0 then " (" .. note .. ")" else ""
	pushLog(
		sim,
		citizen,
		"Commute",
		string.format("Commuting to %s%s", destName, extra),
		false,
		true
	)
end

local function beginWorkingAtDesk(sim: Types.SimulationState, citizen: Types.Citizen)
	local city = sim.city
	local workStation = city.stationsById[citizen.workStationId]
	occupyStation(city, citizen, workStation)
	citizen.activity = "Working"
	citizen.interruptReason = nil
	citizen.targetStationId = workStation.id
	citizen.targetBuildingId = workStation.buildingId
	recordMilestone(citizen, "Work")

	local lateness = 0
	if isInShiftHours(citizen, sim.minuteOfDay) then
		local minsSinceStart = TimeUtil.minutesUntil(citizen.shiftStartMinute, sim.minuteOfDay)
		if
			minsSinceStart > 10
			and minsSinceStart < 360
			and citizen.dailyStats.workMinutesToday < 1
		then
			lateness = math.floor(minsSinceStart)
		end
	end
	local lateSuffix = if lateness > 0 then string.format(" (%dm late)", lateness) else ""
	pushLog(
		sim,
		citizen,
		"Work",
		string.format("Working as %s at %s%s", citizen.jobTitle, workStation.label, lateSuffix),
		false,
		true
	)
end

local function beginCommuteHome(
	sim: Types.SimulationState,
	citizen: Types.Citizen,
	directToBed: boolean
)
	local city = sim.city
	local targetStId = if directToBed then citizen.bedStationId else citizen.homeLoungeStationId
	local homeStation = city.stationsById[targetStId]
	local homeBldg = city.buildingsById[citizen.homeBuildingId]
	releaseStation(city, citizen)
	citizen.activity = "CommutingHome"
	citizen.interruptReason = nil
	setRouteToStation(city, citizen, homeStation)

	local homeName = if homeBldg ~= nil then homeBldg.name else homeStation.label
	pushLog(sim, citizen, "Commute", string.format("Heading home to %s", homeName), false, true)
end

local function beginSleeping(sim: Types.SimulationState, citizen: Types.Citizen)
	local city = sim.city
	local bedStation = city.stationsById[citizen.bedStationId]
	occupyStation(city, citizen, bedStation)
	citizen.activity = "Sleeping"
	citizen.interruptReason = nil
	citizen.hasWokenThisCycle = false
	citizen.targetStationId = bedStation.id
	citizen.targetBuildingId = bedStation.buildingId
	recordMilestone(citizen, "Sleep")
	pushLog(sim, citizen, "Sleep", string.format("Sleeping at %s", bedStation.label), false, true)
end

local function beginRelaxingAtHome(sim: Types.SimulationState, citizen: Types.Citizen)
	local city = sim.city
	local loungeStation = city.stationsById[citizen.homeLoungeStationId]
	occupyStation(city, citizen, loungeStation)
	citizen.activity = "RelaxingAtHome"
	citizen.interruptReason = nil
	citizen.targetStationId = loungeStation.id
	citizen.targetBuildingId = loungeStation.buildingId
	pushLog(
		sim,
		citizen,
		"Home",
		string.format("Unwinding at home (%s)", loungeStation.label),
		false,
		true
	)
end

local function routeAfterToilet(sim: Types.SimulationState, citizen: Types.Citizen)
	local city = sim.city
	local now = sim.minuteOfDay
	local currentBldgId = currentBuildingIdOfCitizen(city, citizen)

	if isInWorkWindow(citizen, now) then
		if currentBldgId == citizen.workBuildingId then
			beginWorkingAtDesk(sim, citizen)
		else
			beginCommuteToWork(sim, citizen, "after bathroom stop")
		end
	elseif isInSleepWindow(citizen, now) or citizen.needs.fatigue >= 93 then
		if currentBldgId == citizen.homeBuildingId then
			beginSleeping(sim, citizen)
		else
			beginCommuteHome(sim, citizen, true)
		end
	else
		if currentBldgId == citizen.homeBuildingId then
			beginRelaxingAtHome(sim, citizen)
		else
			beginCommuteHome(sim, citizen, false)
		end
	end
end

local function rollDailyOversleep(sim: Types.SimulationState, citizen: Types.Citizen)
	local rng = Rng.new(sim.seed + sim.day * 1009 + citizen.index * 37)
	local oversleep = 0
	if hasTrait(citizen, "HeavySleeper") and not hasTrait(citizen, "Punctual") then
		oversleep = rng:nextInt(28, 72)
	elseif not hasTrait(citizen, "Punctual") and rng:chance(0.35) then
		oversleep = rng:nextInt(10, 32)
	end
	citizen.oversleepMinutes = oversleep
	citizen.effectiveWakeMinute = TimeUtil.normalizeMinute(citizen.plannedWakeMinute + oversleep)
end

local function handleMidnightRollover(sim: Types.SimulationState)
	for _, citizen in sim.citizens do
		closeActiveLog(citizen, TimeUtil.MINUTES_PER_DAY)

		local orderStr = if #citizen.dailyStats.milestonesOrder > 0
			then table.concat(citizen.dailyStats.milestonesOrder, " -> ")
			else "None"
		citizen.yesterdaySummary = string.format(
			"Day %d: Worked %s, Pooped %dx, Order: [%s]",
			sim.day - 1,
			TimeUtil.formatDuration(citizen.dailyStats.workMinutesToday),
			citizen.dailyStats.poopCountToday,
			orderStr
		)

		citizen.dailyStats = {
			wokeUpCount = 0,
			workMinutesToday = 0,
			shiftTargetMinutes = TimeUtil.windowDuration(
				citizen.shiftStartMinute,
				citizen.shiftEndMinute
			),
			poopCountToday = 0,
			cameHomeCount = 0,
			sleepMinutesToday = 0,
			detoursToday = 0,
			interruptsToday = 0,
			milestonesOrder = {},
		}
		citizen.todayLogs = {}
		citizen.activeLogIndex = nil
		rollDailyOversleep(sim, citizen)

		-- Re-open ongoing activity log at 00:00 of new day
		local cat: Types.LogCategory = if citizen.activity == "Sleeping"
			then "Sleep"
			elseif citizen.activity == "Working" then "Work"
			elseif citizen.activity == "Pooping" then "Poop"
			elseif citizen.activity == "SeekingToilet" then "Toilet"
			elseif
				citizen.activity == "CommutingToWork" or citizen.activity == "CommutingHome"
			then "Commute"
			else "Home"
		pushLog(
			sim,
			citizen,
			cat,
			string.format("Continuing %s into Day %d", citizen.activity, sim.day),
			false,
			true
		)
		if citizen.activity == "Sleeping" then
			recordMilestone(citizen, "Sleep")
		elseif citizen.activity == "Working" then
			recordMilestone(citizen, "Work")
		elseif citizen.activity == "Pooping" then
			recordMilestone(citizen, "Poop")
		end
	end
end

local function stepCitizen(sim: Types.SimulationState, citizen: Types.Citizen, dt: number)
	local city = sim.city
	local now = sim.minuteOfDay

	-- 1. Update biological needs
	if citizen.activity == "Sleeping" then
		citizen.needs.fatigue =
			math.max(0, citizen.needs.fatigue - citizen.sleepRecoveryPerMinute * dt)
		local sleepBowelMult = if hasTrait(citizen, "NightSnacker") then 0.95 else 0.52
		citizen.needs.bowel =
			math.min(100, citizen.needs.bowel + citizen.bowelRatePerMinute * sleepBowelMult * dt)
		citizen.dailyStats.sleepMinutesToday += dt
	elseif citizen.activity == "Pooping" then
		citizen.needs.fatigue =
			math.min(100, citizen.needs.fatigue + citizen.fatigueRatePerMinute * 0.5 * dt)
		local drainPerMin = 100 / math.max(4, citizen.poopDurationMinutes)
		citizen.needs.bowel = math.max(0, citizen.needs.bowel - drainPerMin * dt)
	else
		citizen.needs.fatigue =
			math.min(100, citizen.needs.fatigue + citizen.fatigueRatePerMinute * dt)
		citizen.needs.bowel = math.min(100, citizen.needs.bowel + citizen.bowelRatePerMinute * dt)
	end

	-- 2. Emergency bowel interrupt check (can preempt ANY non-bathroom state!)
	if
		citizen.needs.bowel >= citizen.emergencyBowelThreshold
		and citizen.activity ~= "SeekingToilet"
		and citizen.activity ~= "Pooping"
	then
		local resumeTarget: Types.ActivityKind = if citizen.activity == "WakingUp"
			then "RelaxingAtHome"
			else citizen.activity
		local reason = string.format(
			"Bowel urgency hit %d%% while %s",
			math.floor(citizen.needs.bowel + 0.5),
			citizen.activity
		)
		beginSeekingToilet(sim, citizen, true, reason, resumeTarget)
		return
	end

	-- 3. Activity state transitions
	if citizen.activity == "Sleeping" then
		local shouldStayAsleep = isInSleepWindow(citizen, now)
		if not shouldStayAsleep and citizen.needs.fatigue < 70 then
			releaseStation(city, citizen)
			citizen.activity = "WakingUp"
			citizen.actionRemainingMinutes = 4
			citizen.hasWokenThisCycle = true
			citizen.needs.bowel = math.min(100, citizen.needs.bowel + citizen.wakeBowelSpike)
			citizen.dailyStats.wokeUpCount += 1
			recordMilestone(citizen, "WakeUp")

			local lateText = if citizen.oversleepMinutes >= 15
				then string.format(
					" (overslept planned %s by %dm!)",
					TimeUtil.formatClock(citizen.plannedWakeMinute),
					citizen.oversleepMinutes
				)
				else ""
			local coffeeText = if hasTrait(citizen, "MorningCoffee")
				then " + downed morning coffee"
				else ""
			pushLog(sim, citizen, "WakeUp", "Woke up" .. lateText .. coffeeText, false, true)
		end
	elseif citizen.activity == "WakingUp" then
		citizen.actionRemainingMinutes -= dt
		if citizen.actionRemainingMinutes <= 0 then
			local inWork = isInWorkWindow(citizen, now)
			local runningLateForShift = inWork and citizen.oversleepMinutes >= 20
			if runningLateForShift and citizen.needs.bowel < citizen.emergencyBowelThreshold then
				if citizen.needs.bowel >= citizen.comfortBowelThreshold * 0.85 then
					citizen.skippedMorningToiletDay = sim.day
					pushInstantNote(
						sim,
						citizen,
						"WakeUp",
						string.format(
							"Late for shift! Skipped morning bathroom at %d%% bowel urgency",
							math.floor(citizen.needs.bowel + 0.5)
						),
						false
					)
				end
				beginCommuteToWork(sim, citizen, "rushing after oversleeping")
			elseif citizen.needs.bowel >= citizen.comfortBowelThreshold then
				local nextAct: Types.ActivityKind = if inWork
					then "CommutingToWork"
					else "RelaxingAtHome"
				beginSeekingToilet(
					sim,
					citizen,
					false,
					string.format(
						"Morning routine bathroom visit (%d%%)",
						math.floor(citizen.needs.bowel + 0.5)
					),
					nextAct
				)
			elseif inWork then
				beginCommuteToWork(sim, citizen, nil)
			else
				beginRelaxingAtHome(sim, citizen)
			end
		end
	elseif citizen.activity == "CommutingToWork" then
		if not isInWorkWindow(citizen, now) then
			beginCommuteHome(sim, citizen, isInSleepWindow(citizen, now))
			return
		end
		local arrived = advanceMovement(city, citizen, dt)
		if arrived then
			beginWorkingAtDesk(sim, citizen)
		end
	elseif citizen.activity == "Working" then
		citizen.dailyStats.workMinutesToday += dt

		-- Check if shift ended
		if not isInWorkWindow(citizen, now) then
			releaseStation(city, citizen)
			if citizen.needs.bowel >= citizen.comfortBowelThreshold then
				beginSeekingToilet(
					sim,
					citizen,
					false,
					string.format(
						"Post-shift bathroom break (%d%%)",
						math.floor(citizen.needs.bowel + 0.5)
					),
					"CommutingHome"
				)
			else
				beginCommuteHome(sim, citizen, isInSleepWindow(citizen, now))
			end
			return
		end

		-- Non-workaholics take a proactive bathroom break mid-shift when moderately urgent
		if
			not hasTrait(citizen, "Workaholic")
			and citizen.proactivePoopDoneShiftDay ~= sim.day
			and citizen.needs.bowel >= citizen.comfortBowelThreshold + 12
		then
			citizen.proactivePoopDoneShiftDay = sim.day
			beginSeekingToilet(
				sim,
				citizen,
				false,
				string.format(
					"Mid-shift bathroom break (%d%%)",
					math.floor(citizen.needs.bowel + 0.5)
				),
				"Working"
			)
		end
	elseif citizen.activity == "SeekingToilet" then
		if citizen.waitRetryMinutes > 0 then
			citizen.waitRetryMinutes -= dt
			if citizen.waitRetryMinutes <= 0 then
				local chosen, _ = chooseBestToilet(sim, citizen)
				if chosen ~= nil then
					setRouteToStation(city, citizen, chosen)
				end
			end
			return
		end

		local arrived = advanceMovement(city, citizen, dt)
		if arrived then
			local targetId = citizen.targetStationId
			local toilet = if targetId ~= nil then city.stationsById[targetId] else nil
			if toilet ~= nil and (toilet.occupantId == nil or toilet.occupantId == citizen.id) then
				occupyStation(city, citizen, toilet)
				citizen.activity = "Pooping"
				citizen.actionRemainingMinutes = citizen.poopDurationMinutes
				citizen.dailyStats.poopCountToday += 1
				recordMilestone(citizen, "Poop")
				pushLog(
					sim,
					citizen,
					"Poop",
					string.format("Using restroom (%s)", toilet.label),
					citizen.interruptReason ~= nil,
					true
				)
			else
				-- Stall became occupied while walking! Reroute to another free toilet or wait briefly
				local altToilet, _ = chooseBestToilet(sim, citizen)
				if
					altToilet ~= nil
					and (altToilet.occupantId == nil or altToilet.occupantId == citizen.id)
					and (toilet == nil or altToilet.id ~= toilet.id)
				then
					citizen.dailyStats.detoursToday += 1
					pushInstantNote(
						sim,
						citizen,
						"Detour",
						string.format(
							"Stall %s taken right on arrival -> rerouting to %s",
							if toilet ~= nil then toilet.label else "restroom",
							altToilet.label
						),
						false
					)
					setRouteToStation(city, citizen, altToilet)
				else
					citizen.waitRetryMinutes = 2.0
				end
			end
		end
	elseif citizen.activity == "Pooping" then
		citizen.actionRemainingMinutes -= dt
		if citizen.actionRemainingMinutes <= 0 then
			citizen.needs.bowel = 0
			releaseStation(city, citizen)
			citizen.interruptReason = nil
			citizen.resumeActivity = nil
			routeAfterToilet(sim, citizen)
		end
	elseif citizen.activity == "CommutingHome" then
		local arrived = advanceMovement(city, citizen, dt)
		if arrived then
			citizen.dailyStats.cameHomeCount += 1
			recordMilestone(citizen, "ComeHome")
			local exhausted = citizen.needs.fatigue >= 90
			local sleepTime = isInSleepWindow(citizen, now)

			if citizen.needs.bowel >= citizen.comfortBowelThreshold and not exhausted then
				local afterAct: Types.ActivityKind = if sleepTime
					then "Sleeping"
					else "RelaxingAtHome"
				beginSeekingToilet(
					sim,
					citizen,
					false,
					string.format(
						"Got home & headed to bathroom (%d%%)",
						math.floor(citizen.needs.bowel + 0.5)
					),
					afterAct
				)
			elseif sleepTime or exhausted then
				beginSleeping(sim, citizen)
			else
				beginRelaxingAtHome(sim, citizen)
			end
		end
	elseif citizen.activity == "RelaxingAtHome" then
		if isInWorkWindow(citizen, now) then
			if citizen.needs.bowel >= citizen.comfortBowelThreshold then
				beginSeekingToilet(
					sim,
					citizen,
					false,
					string.format(
						"Pre-commute bathroom stop (%d%%)",
						math.floor(citizen.needs.bowel + 0.5)
					),
					"CommutingToWork"
				)
			else
				beginCommuteToWork(sim, citizen, nil)
			end
		elseif isInSleepWindow(citizen, now) or citizen.needs.fatigue >= 93 then
			if
				citizen.needs.bowel >= citizen.comfortBowelThreshold
				and citizen.needs.fatigue < 88
			then
				beginSeekingToilet(
					sim,
					citizen,
					false,
					string.format(
						"Pre-bedtime bathroom visit (%d%%)",
						math.floor(citizen.needs.bowel + 0.5)
					),
					"Sleeping"
				)
			else
				beginSleeping(sim, citizen)
			end
		elseif citizen.needs.bowel >= citizen.comfortBowelThreshold + 6 then
			beginSeekingToilet(
				sim,
				citizen,
				false,
				string.format(
					"At-home bathroom break (%d%%)",
					math.floor(citizen.needs.bowel + 0.5)
				),
				"RelaxingAtHome"
			)
		end
	end
end

function Simulation.new(config: Types.SimulationConfig): Types.SimulationState
	local cityCfg = CityGenerator.defaultConfig(config.seed)
	if config.gridRows ~= nil then
		cityCfg.gridRows = config.gridRows
	end
	if config.gridCols ~= nil then
		cityCfg.gridCols = config.gridCols
	end

	local city = CityGenerator.generate(cityCfg)
	local startMinute = if config.startMinuteOfDay ~= nil
		then TimeUtil.normalizeMinute(config.startMinuteOfDay)
		else 390 -- 06:30 AM default
	local requestedPop = if config.population ~= nil then config.population else 24
	local citizens =
		CitizenGenerator.generate(city, config.seed, requestedPop, startMinute, config.friends)

	local citizensById: { [string]: Types.Citizen } = {}
	for _, c in citizens do
		citizensById[c.id] = c
	end

	return {
		seed = config.seed,
		day = 1,
		minuteOfDay = startMinute,
		totalElapsedMinutes = 0,
		city = city,
		citizens = citizens,
		citizensById = citizensById,
	}
end

function Simulation.step(sim: Types.SimulationState, deltaSimMinutes: number)
	if deltaSimMinutes <= 0 then
		return
	end
	local remaining = deltaSimMinutes
	while remaining > 0 do
		local dt = math.min(MAX_SUBSTEP_MINUTES, remaining)
		remaining -= dt

		sim.minuteOfDay += dt
		sim.totalElapsedMinutes += dt
		if sim.minuteOfDay >= TimeUtil.MINUTES_PER_DAY then
			sim.minuteOfDay -= TimeUtil.MINUTES_PER_DAY
			sim.day += 1
			handleMidnightRollover(sim)
		end

		for _, citizen in sim.citizens do
			stepCitizen(sim, citizen, dt)
		end
	end
end

function Simulation.applyFriends(
	sim: Types.SimulationState,
	friends: { Types.FriendIdentity }
): { Types.Citizen }
	local updated: { Types.Citizen } = {}
	local assignedUserIds: { [number]: boolean } = {}
	for _, c in sim.citizens do
		if c.friendUserId ~= nil then
			assignedUserIds[c.friendUserId] = true
		end
	end

	local friendIdx = 1
	for _, citizen in sim.citizens do
		while friendIdx <= #friends and assignedUserIds[friends[friendIdx].userId] do
			friendIdx += 1
		end
		if friendIdx > #friends then
			break
		end
		if citizen.origin == "Procedural" then
			local f = friends[friendIdx]
			friendIdx += 1
			assignedUserIds[f.userId] = true
			citizen.origin = "Friend"
			citizen.friendUserId = f.userId
			citizen.friendUsername = f.username
			citizen.displayName = if #f.displayName > 0 then f.displayName else f.username
			table.insert(updated, citizen)
		end
	end
	return updated
end

function Simulation.triggerCoffeeRush(sim: Types.SimulationState, boostAmount: number?)
	local amount = if boostAmount ~= nil then boostAmount else 32
	for _, citizen in sim.citizens do
		if citizen.activity ~= "Pooping" then
			citizen.needs.bowel = math.min(96, citizen.needs.bowel + amount)
			pushInstantNote(
				sim,
				citizen,
				"Interrupt",
				string.format(
					"City-wide espresso cart sampled (+%d%% bowel urgency)",
					math.floor(amount)
				),
				false
			)
		end
	end
end

function Simulation.captureRenderSnapshots(
	sim: Types.SimulationState
): { Types.CitizenRenderSnapshot }
	local out: { Types.CitizenRenderSnapshot } = {}
	for _, c in sim.citizens do
		table.insert(out, {
			id = c.id,
			displayName = c.displayName,
			origin = c.origin,
			activity = c.activity,
			position = { x = c.position.x, y = c.position.y, z = c.position.z },
			facingYawDeg = c.facingYawDeg,
			bowel = c.needs.bowel,
			fatigue = c.needs.fatigue,
			isInterrupted = c.interruptReason ~= nil,
		})
	end
	return out
end

return Simulation
