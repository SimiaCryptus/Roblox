--!strict

local CitizenGenerator = require("./CitizenGenerator")
local CityGenerator = require("./CityGenerator")
local Navigation = require("./Navigation")
local Rng = require("./Rng")
local TimeUtil = require("./TimeUtil")
local Types = require("./Types")

local Simulation = {}

local MAX_SUBSTEP_MINUTES = 0.5
local MIN_DRIVE_DISTANCE_STUDS = 140

local MEAL_MENUS: { string } = {
	"avocado toast & espresso",
	"spicy miso ramen",
	"double smashburger",
	"breakfast burrito",
	"club sandwich & soup",
	"street tacos",
	"garlic noodles",
	"waffle platter",
}

local function pickMealDescription(sim: Types.SimulationState, citizen: Types.Citizen): string
	local idx = (
		(sim.day * 7 + citizen.index * 3 + citizen.dailyStats.mealCountToday) % #MEAL_MENUS
	) + 1
	return MEAL_MENUS[idx]
end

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
	citizen.travelMode = "None"
	citizen.isDriving = false
	citizen.pathNodeIds = {}
	citizen.pathIndex = 1
	citizen.drivePathNodeIds = {}
	citizen.drivePathIndex = 1
end

local function releaseCarParkingSpot(city: Types.City, car: Types.Car)
	local spotId = car.parkedSpotId
	if spotId ~= nil then
		local spot = city.parkingSpotsById[spotId]
		if spot ~= nil and spot.occupantCarId == car.id then
			spot.occupantCarId = nil
		end
		car.parkedSpotId = nil
	end
end

local function parkCarAtSpot(city: Types.City, car: Types.Car, spot: Types.ParkingSpot)
	releaseCarParkingSpot(city, car)
	spot.occupantCarId = car.id
	car.parkedSpotId = spot.id
	car.currentBuildingId = spot.buildingId
	car.currentRoadNodeId = spot.roadNodeId
	car.isMoving = false
	car.isBraking = false
	car.position = {
		x = spot.position.x,
		y = spot.position.y,
		z = spot.position.z,
	}
	car.facingYawDeg = spot.facingYawDeg
end

local function chooseParkingSpotForBuilding(
	city: Types.City,
	buildingId: string,
	carId: string
): Types.ParkingSpot?
	local bldg = city.buildingsById[buildingId]
	if bldg ~= nil then
		for _, spotId in bldg.parkingSpotIds do
			local spot = city.parkingSpotsById[spotId]
			if spot ~= nil and (spot.occupantCarId == nil or spot.occupantCarId == carId) then
				return spot
			end
		end
	end
	-- Find nearest free curbside spot in town
	local refPos = if bldg ~= nil then bldg.center else { x = 0, y = 0, z = 0 }
	local bestSpot: Types.ParkingSpot? = nil
	local bestDist = math.huge
	for _, spot in city.parkingSpots do
		if spot.occupantCarId == nil or spot.occupantCarId == carId then
			local d = Navigation.distanceXZ(refPos, spot.position)
			if d < bestDist then
				bestDist = d
				bestSpot = spot
			end
		end
	end
	if bestSpot ~= nil then
		return bestSpot
	end
	-- Ultimate fallback: first spot on destination building
	if bldg ~= nil and #bldg.parkingSpotIds > 0 then
		return city.parkingSpotsById[bldg.parkingSpotIds[1]]
	end
	return city.parkingSpots[1]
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

-- Plans either a pedestrian route OR a multi-modal car route (WalkToCar -> Driving -> WalkFromCar)
local function setRouteToStation(
	sim: Types.SimulationState,
	citizen: Types.Citizen,
	station: Types.Station
): boolean
	local city = sim.city
	citizen.targetStationId = station.id
	citizen.targetBuildingId = station.buildingId

	local carId = citizen.carId
	local car = if citizen.hasCar and carId ~= nil then sim.carsById[carId] else nil

	-- Case 1: Citizen is ALREADY driving their car right now (e.g. mid-commute redirect or emergency!)
	if citizen.isDriving and car ~= nil then
		local destSpot = chooseParkingSpotForBuilding(city, station.buildingId, car.id)
		if destSpot ~= nil then
			local startRoadId = if city.roadNodes[car.currentRoadNodeId] ~= nil
				then car.currentRoadNodeId
				else Navigation.findNearestRoadNodeId(city.roadNodes, car.position)
			local roadPath, _ =
				Navigation.findRoadPath(city.roadNodes, startRoadId, destSpot.roadNodeId)
			citizen.travelMode = "Driving"
			citizen.destinationParkingSpotId = destSpot.id
			citizen.drivePathNodeIds = roadPath
			citizen.drivePathIndex = 1
			citizen.pathNodeIds = {}
			citizen.pathIndex = 1
			return true
		end
	end

	-- Case 2: Citizen is on foot; compare pedestrian walk vs walking to parked car & driving
	ensureCurrentNodeValid(city, citizen)
	local startNodeId = Navigation.findNearestNodeId(city.navNodes, citizen.position)
	if startNodeId ~= "" then
		citizen.currentNodeId = startNodeId
	end

	local pedPath, pedDist =
		Navigation.findPath(city.navNodes, citizen.currentNodeId, station.nodeId)
	local currentBldgId = currentBuildingIdOfCitizen(city, citizen)

	if
		car ~= nil
		and car.parkedSpotId ~= nil
		and station.buildingId ~= currentBldgId
		and pedDist >= MIN_DRIVE_DISTANCE_STUDS
	then
		local carSpot = city.parkingSpotsById[car.parkedSpotId]
		local destSpot = chooseParkingSpotForBuilding(city, station.buildingId, car.id)
		if carSpot ~= nil and destSpot ~= nil and carSpot.id ~= destSpot.id then
			local walkToCarPath, walkToCarDist =
				Navigation.findPath(city.navNodes, citizen.currentNodeId, carSpot.sidewalkNodeId)
			if #walkToCarPath > 0 and walkToCarDist < pedDist * 0.72 then
				local roadPath, roadCost =
					Navigation.findRoadPath(city.roadNodes, carSpot.roadNodeId, destSpot.roadNodeId)
				if #roadPath > 0 and roadCost < math.huge then
					citizen.travelMode = "WalkToCar"
					citizen.isDriving = false
					citizen.destinationParkingSpotId = destSpot.id
					citizen.pathNodeIds = walkToCarPath
					citizen.pathIndex = 1
					citizen.drivePathNodeIds = roadPath
					citizen.drivePathIndex = 1
					return true
				end
			end
		end
	end

	-- Default: Pedestrian sidewalk & staircase travel
	citizen.travelMode = "Walking"
	citizen.isDriving = false
	citizen.destinationParkingSpotId = nil
	citizen.pathNodeIds = pedPath
	citizen.pathIndex = 1
	citizen.drivePathNodeIds = {}
	citizen.drivePathIndex = 1
	return false
end

local function advancePedestrianPath(
	city: Types.City,
	citizen: Types.Citizen,
	dtMinutes: number
): boolean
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

local function computeTrafficSpeedMultiplier(sim: Types.SimulationState, car: Types.Car): number
	local yawRad = math.rad(car.facingYawDeg)
	-- Forward direction in Roblox (-sin(yaw), -cos(yaw))
	local fwdX = -math.sin(yawRad)
	local fwdZ = -math.cos(yawRad)

	local minSpeedMult = 1.0
	for _, other in sim.cars do
		if other.id ~= car.id and other.isMoving then
			local dx = other.position.x - car.position.x
			local dz = other.position.z - car.position.z
			local distSq = dx * dx + dz * dz
			if distSq > 0.01 and distSq < 256 then -- within 16 studs
				local ahead = dx * fwdX + dz * fwdZ
				local lateral = math.abs(-dx * fwdZ + dz * fwdX)
				if ahead > 1.5 and ahead < 16 and lateral < 3.4 then
					-- Check other car is travelling in roughly the same lane direction
					local otherRad = math.rad(other.facingYawDeg)
					local otherFwdX = -math.sin(otherRad)
					local otherFwdZ = -math.cos(otherRad)
					local headingDot = fwdX * otherFwdX + fwdZ * otherFwdZ
					if headingDot > 0.55 then
						if ahead < 9.5 then
							minSpeedMult = math.min(minSpeedMult, 0.18)
						else
							minSpeedMult = math.min(minSpeedMult, 0.5)
						end
					end
				end
			end
		end
	end
	return minSpeedMult
end

local function advanceCarPath(
	sim: Types.SimulationState,
	citizen: Types.Citizen,
	car: Types.Car,
	dtMinutes: number
): boolean
	local city = sim.city
	if #citizen.drivePathNodeIds == 0 or citizen.drivePathIndex > #citizen.drivePathNodeIds then
		return true
	end

	local speedMult = computeTrafficSpeedMultiplier(sim, car)
	car.isMoving = true
	car.isBraking = (speedMult < 0.8)

	local remaining = car.speedStudsPerSimMinute * speedMult * dtMinutes
	while remaining > 0 and citizen.drivePathIndex <= #citizen.drivePathNodeIds do
		local nodeId = citizen.drivePathNodeIds[citizen.drivePathIndex]
		local node = city.roadNodes[nodeId]
		if node == nil then
			citizen.drivePathIndex += 1
		else
			local dist = Navigation.distanceXZ(car.position, node.position)
			if dist > 0.05 then
				car.facingYawDeg = Navigation.yawDegreesBetween(car.position, node.position)
			end
			if dist <= remaining then
				car.position = {
					x = node.position.x,
					y = 0,
					z = node.position.z,
				}
				car.currentRoadNodeId = node.id
				remaining -= dist
				citizen.drivePathIndex += 1
			else
				local ratio = remaining / dist
				car.position = {
					x = car.position.x + (node.position.x - car.position.x) * ratio,
					y = 0,
					z = car.position.z + (node.position.z - car.position.z) * ratio,
				}
				remaining = 0
			end
		end
	end

	citizen.position = {
		x = car.position.x,
		y = car.position.y,
		z = car.position.z,
	}
	citizen.facingYawDeg = car.facingYawDeg
	return citizen.drivePathIndex > #citizen.drivePathNodeIds
end

local function advanceTravel(
	sim: Types.SimulationState,
	citizen: Types.Citizen,
	dtMinutes: number
): boolean
	local city = sim.city
	local carId = citizen.carId
	local car = if carId ~= nil then sim.carsById[carId] else nil

	if citizen.travelMode == "WalkToCar" then
		local reachedCar = advancePedestrianPath(city, citizen, dtMinutes)
		if reachedCar then
			if car ~= nil then
				releaseCarParkingSpot(city, car)
				car.isMoving = true
				car.isBraking = false
				citizen.isDriving = true
				citizen.travelMode = "Driving"
				citizen.dailyStats.carTripsToday += 1
				citizen.position = {
					x = car.position.x,
					y = car.position.y,
					z = car.position.z,
				}
				citizen.facingYawDeg = car.facingYawDeg
				return false
			else
				-- Fallback to walking if car missing
				local targetSt = if citizen.targetStationId ~= nil
					then city.stationsById[citizen.targetStationId]
					else nil
				if targetSt ~= nil then
					local path, _ =
						Navigation.findPath(city.navNodes, citizen.currentNodeId, targetSt.nodeId)
					citizen.travelMode = "Walking"
					citizen.pathNodeIds = path
					citizen.pathIndex = 1
					return false
				end
				return true
			end
		end
		return false
	elseif citizen.travelMode == "Driving" then
		if car == nil then
			citizen.isDriving = false
			citizen.travelMode = "Walking"
			return advancePedestrianPath(city, citizen, dtMinutes)
		end

		local reachedCurb = advanceCarPath(sim, citizen, car, dtMinutes)
		if reachedCurb then
			-- Park car cleanly at destination curbside parking spot
			local destBldgId = citizen.targetBuildingId
				or car.currentBuildingId
				or city.buildings[1].id
			local finalSpot: Types.ParkingSpot? = nil
			if citizen.destinationParkingSpotId ~= nil then
				local candidate = city.parkingSpotsById[citizen.destinationParkingSpotId]
				if
					candidate ~= nil
					and (candidate.occupantCarId == nil or candidate.occupantCarId == car.id)
				then
					finalSpot = candidate
				end
			end
			if finalSpot == nil then
				finalSpot = chooseParkingSpotForBuilding(city, destBldgId, car.id)
			end

			local walkStartNodeId: string
			if finalSpot ~= nil then
				parkCarAtSpot(city, car, finalSpot)
				walkStartNodeId = finalSpot.sidewalkNodeId
				local swNode = city.navNodes[walkStartNodeId]
				if swNode ~= nil then
					citizen.position = {
						x = swNode.position.x,
						y = swNode.position.y,
						z = swNode.position.z,
					}
				end
			else
				car.isMoving = false
				car.isBraking = false
				walkStartNodeId = Navigation.findNearestNodeId(city.navNodes, car.position)
			end

			citizen.isDriving = false
			citizen.currentNodeId = walkStartNodeId
			local targetSt = if citizen.targetStationId ~= nil
				then city.stationsById[citizen.targetStationId]
				else nil
			if targetSt ~= nil then
				local walkInPath, _ =
					Navigation.findPath(city.navNodes, citizen.currentNodeId, targetSt.nodeId)
				citizen.travelMode = "WalkFromCar"
				citizen.pathNodeIds = walkInPath
				citizen.pathIndex = 1
				return #walkInPath == 0
			end
			citizen.travelMode = "None"
			return true
		end
		return false
	else
		-- "Walking", "WalkFromCar", or "None"
		local arrived = advancePedestrianPath(city, citizen, dtMinutes)
		if arrived then
			citizen.travelMode = "None"
		end
		return arrived
	end
end

local function chooseBestToilet(
	sim: Types.SimulationState,
	citizen: Types.Citizen
): (Types.Station?, Types.Station?)
	local city = sim.city
	local searchPos = citizen.position
	local searchNodeId = Navigation.findNearestNodeId(city.navNodes, searchPos)
	local currentBldgId = if not citizen.isDriving
		then currentBuildingIdOfCitizen(city, citizen)
		else nil

	local bestFree: Types.Station? = nil
	local bestFreeScore = math.huge
	local occupiedLocal: Types.Station? = nil
	local fallbackClosest: Types.Station? = nil
	local fallbackClosestDist = math.huge

	for _, st in city.stations do
		if st.kind == "Toilet" then
			local bldg = city.buildingsById[st.buildingId]
			-- Don't enter strangers' private homes for restroom; use own home, own workplace, cafes, or public restrooms
			local isAllowed = (st.buildingId == citizen.homeBuildingId)
				or (st.buildingId == citizen.workBuildingId)
				or (
					bldg ~= nil
					and (
						bldg.kind == "Cafe"
						or bldg.kind == "PublicRestroom"
						or bldg.kind == "Plaza"
					)
				)

			if isAllowed then
				local dist = Navigation.distance(searchPos, st.position)
				if currentBldgId ~= nil and st.buildingId == currentBldgId then
					local _, pathDist = Navigation.findPath(city.navNodes, searchNodeId, st.nodeId)
					dist = pathDist
				end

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
					local sameBldgBonus = if currentBldgId ~= nil
							and st.buildingId == currentBldgId
						then -35
						else 0
					local score = dist + sameBldgBonus
					if score < bestFreeScore then
						bestFreeScore = score
						bestFree = st
					end
				end
			end
		end
	end

	if bestFree ~= nil then
		return bestFree, occupiedLocal
	end
	return fallbackClosest, occupiedLocal
end

local function chooseBestDiningSpot(
	sim: Types.SimulationState,
	citizen: Types.Citizen
): (Types.Station?, Types.Station?)
	local city = sim.city
	local searchPos = citizen.position
	local searchNodeId = Navigation.findNearestNodeId(city.navNodes, searchPos)
	local currentBldgId = if not citizen.isDriving
		then currentBuildingIdOfCitizen(city, citizen)
		else nil

	local bestFree: Types.Station? = nil
	local bestFreeScore = math.huge
	local occupiedLocal: Types.Station? = nil
	local fallbackClosest: Types.Station? = nil
	local fallbackClosestDist = math.huge

	for _, st in city.stations do
		if st.kind == "Dining" then
			local bldg = city.buildingsById[st.buildingId]
			local isAllowed = (st.buildingId == citizen.homeBuildingId)
				or (st.buildingId == citizen.workBuildingId)
				or (
					bldg ~= nil
					and (
						bldg.kind == "Cafe"
						or bldg.kind == "PublicRestroom"
						or bldg.kind == "Plaza"
					)
				)

			if isAllowed then
				local dist = Navigation.distance(searchPos, st.position)
				if currentBldgId ~= nil and st.buildingId == currentBldgId then
					local _, pathDist = Navigation.findPath(city.navNodes, searchNodeId, st.nodeId)
					dist = pathDist
				end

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
					local sameBldgBonus = if currentBldgId ~= nil
							and st.buildingId == currentBldgId
						then -28
						else 0
					local cafeBonus = if bldg ~= nil and bldg.kind == "Cafe" then -16 else 0
					local score = dist + sameBldgBonus + cafeBonus
					if score < bestFreeScore then
						bestFreeScore = score
						bestFree = st
					end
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
	local willDrive = setRouteToStation(sim, citizen, chosenToilet)
	local modeVerb = if willDrive then "driving to" else "heading to"

	local prefix = if isInterrupt then "INTERRUPT: " else ""
	pushLog(
		sim,
		citizen,
		if isInterrupt then "Interrupt" else "Toilet",
		string.format("%s%s -> %s %s", prefix, reason, modeVerb, chosenToilet.label),
		isInterrupt,
		true
	)
end

local function beginSeekingFood(
	sim: Types.SimulationState,
	citizen: Types.Citizen,
	isInterrupt: boolean,
	reason: string,
	resumeAfter: Types.ActivityKind
)
	local city = sim.city
	local chosenTable, occupiedLocal = chooseBestDiningSpot(sim, citizen)
	if chosenTable == nil then
		return
	end

	if occupiedLocal ~= nil and occupiedLocal.id ~= chosenTable.id then
		local occupantName = "another diner"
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
				"%s taken by %s -> heading to %s",
				occupiedLocal.label,
				occupantName,
				chosenTable.label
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
	citizen.activity = "SeekingFood"
	citizen.waitRetryMinutes = 0
	local willDrive = setRouteToStation(sim, citizen, chosenTable)
	local modeVerb = if willDrive then "driving to" else "walking to"

	local prefix = if isInterrupt then "INTERRUPT: " else ""
	pushLog(
		sim,
		citizen,
		if isInterrupt then "Interrupt" else "Food",
		string.format("%s%s -> %s %s", prefix, reason, modeVerb, chosenTable.label),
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
	local willDrive = setRouteToStation(sim, citizen, workStation)

	local destName = if workBldg ~= nil then workBldg.name else workStation.label
	local extra = if note ~= nil and #note > 0 then " (" .. note .. ")" else ""
	if willDrive and citizen.carId ~= nil then
		pushLog(
			sim,
			citizen,
			"Drive",
			string.format("Driving %s to %s%s", citizen.carId, destName, extra),
			false,
			true
		)
	else
		pushLog(
			sim,
			citizen,
			"Commute",
			string.format("Walking to %s%s", destName, extra),
			false,
			true
		)
	end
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
	local willDrive = setRouteToStation(sim, citizen, homeStation)

	local homeName = if homeBldg ~= nil then homeBldg.name else homeStation.label
	if willDrive and citizen.carId ~= nil then
		pushLog(
			sim,
			citizen,
			"Drive",
			string.format("Driving %s home to %s", citizen.carId, homeName),
			false,
			true
		)
	else
		pushLog(sim, citizen, "Commute", string.format("Walking home to %s", homeName), false, true)
	end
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

local function routeToScheduleDefault(
	sim: Types.SimulationState,
	citizen: Types.Citizen,
	reasonTag: string?
)
	local city = sim.city
	local now = sim.minuteOfDay
	local currentBldgId = if not citizen.isDriving
		then currentBuildingIdOfCitizen(city, citizen)
		else nil

	if isInWorkWindow(citizen, now) then
		local workSt = city.stationsById[citizen.workStationId]
		if
			currentBldgId == citizen.workBuildingId
			and Navigation.distance(citizen.position, workSt.position) < 4
		then
			beginWorkingAtDesk(sim, citizen)
		else
			beginCommuteToWork(sim, citizen, reasonTag)
		end
	elseif isInSleepWindow(citizen, now) or citizen.needs.fatigue >= 93 then
		local bedSt = city.stationsById[citizen.bedStationId]
		if
			currentBldgId == citizen.homeBuildingId
			and Navigation.distance(citizen.position, bedSt.position) < 4
		then
			beginSleeping(sim, citizen)
		else
			beginCommuteHome(sim, citizen, true)
		end
	else
		local loungeSt = city.stationsById[citizen.homeLoungeStationId]
		if
			currentBldgId == citizen.homeBuildingId
			and Navigation.distance(citizen.position, loungeSt.position) < 4
		then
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
			"Day %d: Worked %s, Ate %dx, Pooped %dx, Drove %dx, Order: [%s]",
			sim.day - 1,
			TimeUtil.formatDuration(citizen.dailyStats.workMinutesToday),
			citizen.dailyStats.mealCountToday,
			citizen.dailyStats.poopCountToday,
			citizen.dailyStats.carTripsToday,
			orderStr
		)

		citizen.dailyStats = {
			wokeUpCount = 0,
			workMinutesToday = 0,
			shiftTargetMinutes = TimeUtil.windowDuration(
				citizen.shiftStartMinute,
				citizen.shiftEndMinute
			),
			mealCountToday = 0,
			poopCountToday = 0,
			cameHomeCount = 0,
			carTripsToday = 0,
			sleepMinutesToday = 0,
			detoursToday = 0,
			interruptsToday = 0,
			milestonesOrder = {},
		}
		citizen.todayLogs = {}
		citizen.activeLogIndex = nil
		rollDailyOversleep(sim, citizen)

		local cat: Types.LogCategory = if citizen.activity == "Sleeping"
			then "Sleep"
			elseif citizen.activity == "Working" then "Work"
			elseif citizen.activity == "Eating" then "Eat"
			elseif citizen.activity == "SeekingFood" then "Food"
			elseif citizen.activity == "Pooping" then "Poop"
			elseif citizen.activity == "SeekingToilet" then "Toilet"
			elseif citizen.isDriving then "Drive"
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
		elseif citizen.activity == "Eating" then
			recordMilestone(citizen, "Eat")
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
		local nightMult = if hasTrait(citizen, "NightSnacker") then 0.88 else 0.45
		citizen.needs.hunger =
			math.min(100, citizen.needs.hunger + citizen.hungerRatePerMinute * nightMult * dt)
		citizen.needs.bowel =
			math.min(100, citizen.needs.bowel + citizen.bowelRatePerMinute * nightMult * dt)
		citizen.dailyStats.sleepMinutesToday += dt
	elseif citizen.activity == "Eating" then
		citizen.needs.fatigue = math.max(0, citizen.needs.fatigue - 0.25 * dt)
		local hungerDrain = 100 / math.max(5, citizen.mealDurationMinutes)
		citizen.needs.hunger = math.max(0, citizen.needs.hunger - hungerDrain * dt)
		citizen.needs.bowel =
			math.min(100, citizen.needs.bowel + citizen.bowelRatePerMinute * 0.8 * dt)
	elseif citizen.activity == "Pooping" then
		citizen.needs.fatigue =
			math.min(100, citizen.needs.fatigue + citizen.fatigueRatePerMinute * 0.5 * dt)
		citizen.needs.hunger =
			math.min(100, citizen.needs.hunger + citizen.hungerRatePerMinute * 0.6 * dt)
		local bowelDrain = 100 / math.max(4, citizen.poopDurationMinutes)
		citizen.needs.bowel = math.max(0, citizen.needs.bowel - bowelDrain * dt)
	else
		citizen.needs.fatigue =
			math.min(100, citizen.needs.fatigue + citizen.fatigueRatePerMinute * dt)
		citizen.needs.hunger =
			math.min(100, citizen.needs.hunger + citizen.hungerRatePerMinute * dt)
		citizen.needs.bowel = math.min(100, citizen.needs.bowel + citizen.bowelRatePerMinute * dt)
	end

	-- 2A. Emergency bowel interrupt
	if
		citizen.needs.bowel >= citizen.emergencyBowelThreshold
		and citizen.activity ~= "SeekingToilet"
		and citizen.activity ~= "Pooping"
		and citizen.activity ~= "Eating"
	then
		if citizen.activity == "Sleeping" then
			citizen.dailyStats.wokeUpCount += 1
			recordMilestone(citizen, "WakeUp")
		end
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

	-- 2B. Emergency hunger interrupt
	if
		citizen.needs.hunger >= citizen.emergencyHungerThreshold
		and citizen.activity ~= "SeekingFood"
		and citizen.activity ~= "Eating"
		and citizen.activity ~= "SeekingToilet"
		and citizen.activity ~= "Pooping"
	then
		if citizen.activity == "Sleeping" then
			citizen.dailyStats.wokeUpCount += 1
			recordMilestone(citizen, "WakeUp")
		end
		local resumeTarget: Types.ActivityKind = if citizen.activity == "WakingUp"
			then "RelaxingAtHome"
			else citizen.activity
		local reason = string.format(
			"Starving (%d%% hunger) interrupted %s",
			math.floor(citizen.needs.hunger + 0.5),
			citizen.activity
		)
		beginSeekingFood(sim, citizen, true, reason, resumeTarget)
		return
	end

	-- 3. Activity state machine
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
				then " + brewed morning coffee"
				else ""
			pushLog(sim, citizen, "WakeUp", "Woke up" .. lateText .. coffeeText, false, true)
		end
	elseif citizen.activity == "WakingUp" then
		citizen.actionRemainingMinutes -= dt
		if citizen.actionRemainingMinutes <= 0 then
			local inWork = isInWorkWindow(citizen, now)
			local runningLateForShift = inWork and citizen.oversleepMinutes >= 20
			if runningLateForShift and citizen.needs.bowel < citizen.emergencyBowelThreshold then
				if citizen.needs.hunger >= citizen.comfortHungerThreshold * 0.85 then
					citizen.skippedBreakfastDay = sim.day
					pushInstantNote(
						sim,
						citizen,
						"WakeUp",
						string.format(
							"Overslept! Skipped breakfast (%d%% hunger) to rush to work",
							math.floor(citizen.needs.hunger + 0.5)
						),
						false
					)
				end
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
			elseif
				citizen.needs.bowel >= citizen.comfortBowelThreshold
				and citizen.needs.bowel >= citizen.needs.hunger
			then
				local nextAct: Types.ActivityKind = if inWork
					then "CommutingToWork"
					else "RelaxingAtHome"
				beginSeekingToilet(
					sim,
					citizen,
					false,
					string.format(
						"Morning bathroom routine (%d%%)",
						math.floor(citizen.needs.bowel + 0.5)
					),
					nextAct
				)
			elseif citizen.needs.hunger >= citizen.comfortHungerThreshold then
				local nextAct: Types.ActivityKind = if inWork
					then "CommutingToWork"
					else "RelaxingAtHome"
				beginSeekingFood(
					sim,
					citizen,
					false,
					string.format(
						"Morning breakfast (%d%% hunger)",
						math.floor(citizen.needs.hunger + 0.5)
					),
					nextAct
				)
			elseif inWork then
				beginCommuteToWork(sim, citizen, nil)
			else
				beginCommuteHome(sim, citizen, false)
			end
		end
	elseif citizen.activity == "CommutingToWork" then
		if not isInWorkWindow(citizen, now) then
			beginCommuteHome(sim, citizen, isInSleepWindow(citizen, now))
			return
		end
		local arrived = advanceTravel(sim, citizen, dt)
		if arrived then
			beginWorkingAtDesk(sim, citizen)
		end
	elseif citizen.activity == "Working" then
		citizen.dailyStats.workMinutesToday += dt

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
			elseif citizen.needs.hunger >= citizen.comfortHungerThreshold + 10 then
				beginSeekingFood(
					sim,
					citizen,
					false,
					string.format(
						"Post-shift meal stop (%d%% hunger)",
						math.floor(citizen.needs.hunger + 0.5)
					),
					"CommutingHome"
				)
			else
				beginCommuteHome(sim, citizen, isInSleepWindow(citizen, now))
			end
			return
		end

		if
			citizen.proactiveMealDoneShiftDay ~= sim.day
			and citizen.needs.hunger >= citizen.comfortHungerThreshold + 8
			and (
				not hasTrait(citizen, "Workaholic")
				or citizen.needs.hunger >= citizen.comfortHungerThreshold + 18
			)
		then
			citizen.proactiveMealDoneShiftDay = sim.day
			beginSeekingFood(
				sim,
				citizen,
				false,
				string.format(
					"Mid-shift lunch break (%d%% hunger)",
					math.floor(citizen.needs.hunger + 0.5)
				),
				"Working"
			)
			return
		end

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
	elseif citizen.activity == "SeekingFood" then
		if citizen.waitRetryMinutes > 0 then
			citizen.waitRetryMinutes -= dt
			if citizen.waitRetryMinutes <= 0 then
				local chosen, _ = chooseBestDiningSpot(sim, citizen)
				if chosen ~= nil then
					setRouteToStation(sim, citizen, chosen)
				end
			end
			return
		end

		local arrived = advanceTravel(sim, citizen, dt)
		if arrived then
			local targetId = citizen.targetStationId
			local tableSpot = if targetId ~= nil then city.stationsById[targetId] else nil
			if
				tableSpot ~= nil
				and (tableSpot.occupantId == nil or tableSpot.occupantId == citizen.id)
			then
				occupyStation(city, citizen, tableSpot)
				citizen.activity = "Eating"
				citizen.actionRemainingMinutes = citizen.mealDurationMinutes
				citizen.dailyStats.mealCountToday += 1
				recordMilestone(citizen, "Eat")
				local dish = pickMealDescription(sim, citizen)
				pushLog(
					sim,
					citizen,
					"Eat",
					string.format("Eating %s at %s", dish, tableSpot.label),
					citizen.interruptReason ~= nil,
					true
				)
			else
				local altTable, _ = chooseBestDiningSpot(sim, citizen)
				if
					altTable ~= nil
					and (altTable.occupantId == nil or altTable.occupantId == citizen.id)
					and (tableSpot == nil or altTable.id ~= tableSpot.id)
				then
					citizen.dailyStats.detoursToday += 1
					pushInstantNote(
						sim,
						citizen,
						"Detour",
						string.format(
							"Seat %s taken on arrival -> rerouting to %s",
							if tableSpot ~= nil then tableSpot.label else "table",
							altTable.label
						),
						false
					)
					setRouteToStation(sim, citizen, altTable)
				else
					citizen.waitRetryMinutes = 2.0
				end
			end
		end
	elseif citizen.activity == "Eating" then
		citizen.actionRemainingMinutes -= dt
		if citizen.actionRemainingMinutes <= 0 then
			citizen.needs.hunger = 0
			citizen.needs.bowel = math.min(100, citizen.needs.bowel + citizen.mealBowelBoost)
			releaseStation(city, citizen)
			citizen.interruptReason = nil
			citizen.resumeActivity = nil

			if citizen.needs.bowel >= citizen.comfortBowelThreshold + 6 then
				local fallbackAct: Types.ActivityKind = if isInWorkWindow(citizen, now)
					then "CommutingToWork"
					elseif isInSleepWindow(citizen, now) then "Sleeping"
					else "RelaxingAtHome"
				beginSeekingToilet(
					sim,
					citizen,
					false,
					string.format(
						"Post-meal digestion hit %d%% bowel",
						math.floor(citizen.needs.bowel + 0.5)
					),
					fallbackAct
				)
			else
				routeToScheduleDefault(sim, citizen, "after meal")
			end
		end
	elseif citizen.activity == "SeekingToilet" then
		if citizen.waitRetryMinutes > 0 then
			citizen.waitRetryMinutes -= dt
			if citizen.waitRetryMinutes <= 0 then
				local chosen, _ = chooseBestToilet(sim, citizen)
				if chosen ~= nil then
					setRouteToStation(sim, citizen, chosen)
				end
			end
			return
		end

		local arrived = advanceTravel(sim, citizen, dt)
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
					setRouteToStation(sim, citizen, altToilet)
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

			if
				citizen.needs.hunger >= citizen.comfortHungerThreshold + 6
				and not isInSleepWindow(citizen, now)
			then
				local fallbackAct: Types.ActivityKind = if isInWorkWindow(citizen, now)
					then "CommutingToWork"
					else "RelaxingAtHome"
				beginSeekingFood(
					sim,
					citizen,
					false,
					string.format(
						"Grabbing meal after restroom stop (%d%% hunger)",
						math.floor(citizen.needs.hunger + 0.5)
					),
					fallbackAct
				)
			else
				routeToScheduleDefault(sim, citizen, "after bathroom stop")
			end
		end
	elseif citizen.activity == "CommutingHome" then
		local arrived = advanceTravel(sim, citizen, dt)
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
			elseif citizen.needs.hunger >= citizen.comfortHungerThreshold and not exhausted then
				local afterAct: Types.ActivityKind = if sleepTime
					then "Sleeping"
					else "RelaxingAtHome"
				beginSeekingFood(
					sim,
					citizen,
					false,
					string.format(
						"Got home & making dinner (%d%% hunger)",
						math.floor(citizen.needs.hunger + 0.5)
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
			elseif citizen.needs.hunger >= citizen.comfortHungerThreshold then
				beginSeekingFood(
					sim,
					citizen,
					false,
					string.format(
						"Quick meal before work (%d%% hunger)",
						math.floor(citizen.needs.hunger + 0.5)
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
			elseif
				citizen.needs.hunger >= citizen.comfortHungerThreshold + 8
				and citizen.needs.fatigue < 88
			then
				beginSeekingFood(
					sim,
					citizen,
					false,
					string.format(
						"Late supper before bed (%d%% hunger)",
						math.floor(citizen.needs.hunger + 0.5)
					),
					"Sleeping"
				)
			else
				beginSleeping(sim, citizen)
			end
		elseif citizen.needs.hunger >= citizen.comfortHungerThreshold then
			beginSeekingFood(
				sim,
				citizen,
				false,
				string.format(
					"Eating meal at home (%d%% hunger)",
					math.floor(citizen.needs.hunger + 0.5)
				),
				"RelaxingAtHome"
			)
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
	local requestedPop = if config.population ~= nil then config.population else 44
	local citizens, cars =
		CitizenGenerator.generate(city, config.seed, requestedPop, startMinute, config.friends)

	local citizensById: { [string]: Types.Citizen } = {}
	for _, c in citizens do
		citizensById[c.id] = c
	end

	local carsById: { [string]: Types.Car } = {}
	for _, car in cars do
		carsById[car.id] = car
	end

	return {
		seed = config.seed,
		day = 1,
		minuteOfDay = startMinute,
		totalElapsedMinutes = 0,
		city = city,
		citizens = citizens,
		citizensById = citizensById,
		cars = cars,
		carsById = carsById,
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
			if citizen.carId ~= nil then
				local car = sim.carsById[citizen.carId]
				if car ~= nil then
					car.ownerName = citizen.displayName
				end
			end
			table.insert(updated, citizen)
		end
	end
	return updated
end

function Simulation.triggerMealRush(sim: Types.SimulationState, boostAmount: number?)
	local amount = if boostAmount ~= nil then boostAmount else 36
	for _, citizen in sim.citizens do
		if citizen.activity ~= "Eating" then
			citizen.needs.hunger = math.min(96, citizen.needs.hunger + amount)
			pushInstantNote(
				sim,
				citizen,
				"Food",
				string.format(
					"Fresh bakery aroma swept the city (+%d%% hunger)",
					math.floor(amount)
				),
				false
			)
		end
	end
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
			isDriving = c.isDriving,
			position = { x = c.position.x, y = c.position.y, z = c.position.z },
			facingYawDeg = c.facingYawDeg,
			hunger = c.needs.hunger,
			bowel = c.needs.bowel,
			fatigue = c.needs.fatigue,
			isInterrupted = c.interruptReason ~= nil,
		})
	end
	return out
end

return Simulation
