--!strict

local GravityMath = require("./GravityMath")
local Rng = require("./Rng")
local RoomArchetypes = require("./RoomArchetypes")
local StateGraph = require("./StateGraph")
local Types = require("./Types")

type UnitAxis = Types.UnitAxis
type Int3 = Types.Int3
type Vec3 = Types.Vec3
type Basis3 = Types.Basis3
type PlacedRoom = Types.PlacedRoom
type PlacedSocket = Types.PlacedSocket
type WorldConnection = Types.WorldConnection
type GeneratedWorld = Types.GeneratedWorld
type LandmarkKind = Types.LandmarkKind

export type GeneratorOptions = {
	targetRooms: number?,
	numAtriums: number?,
	cellSize: number?,
}

local WorldGenerator = {}

WorldGenerator.DEFAULT_CELL_SIZE = 44

local LANDMARKS: { LandmarkKind } = {
	"Astrolabe",
	"Tribar",
	"Sundial",
	"Belltower",
}

local THREE_PLANE_EXPANSION_ARCHETYPES: { string } = {
	"GrandVaultHall",
	"CloisterGallery",
	"DoubleHelixLanding",
	"TriAxisCrossing",
	"SundialShrineNode",
}

local ALL_BRIDGE_ARCHETYPES: { string } = {
	"FoldedStairwell",
	"MobiusBridge",
	"CloisterGallery",
	"DoubleHelixLanding",
	"GrandVaultHall",
	"TwistArchway",
	"TriAxisCrossing",
	"SundialShrineNode",
}

local function transformLocalPointToWorld(
	originCell: Int3,
	basis: Basis3,
	localPointInCells: Vec3,
	cellSize: number
): Vec3
	local rotated = GravityMath.rotateVec3(basis, localPointInCells)
	return {
		x = (originCell.x + rotated.x) * cellSize,
		y = (originCell.y + rotated.y) * cellSize,
		z = (originCell.z + rotated.z) * cellSize,
	}
end

local function buildSingleAttempt(
	seed: number,
	targetRooms: number,
	numAtriums: number,
	cellSize: number
): GeneratedWorld
	local rng = Rng.new(seed)
	local rooms: { PlacedRoom } = {}
	local connections: { WorldConnection } = {}
	local occupiedCells: { [string]: number } = {}
	local flatDegree: { [string]: number } = {}

	local function flatKey(roomId: number, axis: UnitAxis): string
		return `{roomId}:{axis}`
	end

	local function canConnectSockets(sA: PlacedSocket, sB: PlacedSocket): boolean
		if sA.connectedRoomId ~= nil or sB.connectedRoomId ~= nil then
			return false
		end
		if sA.roomId == sB.roomId then
			return false
		end
		if not GravityMath.int3Equals(sA.neighborCell, sB.worldCell) then
			return false
		end
		if not GravityMath.int3Equals(sB.neighborCell, sA.worldCell) then
			return false
		end
		if GravityMath.oppositeAxis(sA.exitNormal) ~= sB.exitNormal then
			return false
		end
		if sA.localDown == sB.localDown then
			local degA = flatDegree[flatKey(sA.roomId, sA.localDown)] or 0
			local degB = flatDegree[flatKey(sB.roomId, sB.localDown)] or 0
			if degA >= 1 or degB >= 1 then
				return false
			end
		end
		return true
	end

	local function linkSockets(sA: PlacedSocket, sB: PlacedSocket)
		local kind = GravityMath.classifyTransition(sA.localDown, sB.localDown)
		sA.connectedRoomId = sB.roomId
		sA.connectedSocketId = sB.socketId
		sA.connectorKind = kind

		sB.connectedRoomId = sA.roomId
		sB.connectedSocketId = sA.socketId
		sB.connectorKind = kind

		if kind == "Flat" then
			local kA = flatKey(sA.roomId, sA.localDown)
			local kB = flatKey(sB.roomId, sB.localDown)
			flatDegree[kA] = (flatDegree[kA] or 0) + 1
			flatDegree[kB] = (flatDegree[kB] or 0) + 1
		end

		local mid: Vec3 = {
			x = (sA.worldCell.x + sB.worldCell.x) * 0.5 * cellSize,
			y = (sA.worldCell.y + sB.worldCell.y) * 0.5 * cellSize,
			z = (sA.worldCell.z + sB.worldCell.z) * 0.5 * cellSize,
		}

		table.insert(connections, {
			fromRoomId = sA.roomId,
			fromSocketId = sA.socketId,
			fromDown = sA.localDown,
			toRoomId = sB.roomId,
			toSocketId = sB.socketId,
			toDown = sB.localDown,
			kind = kind,
			worldMidpoint = mid,
		})
	end

	local function canPlaceArchetype(archetypeId: string, originCell: Int3, rotIdx: number): boolean
		local arch = RoomArchetypes.getById(archetypeId)
		local basis = GravityMath.CUBE_ROTATIONS[rotIdx]
		for _, localCell in arch.cells do
			local wc = GravityMath.addInt3(originCell, GravityMath.rotateInt3(basis, localCell))
			if occupiedCells[GravityMath.int3Key(wc)] ~= nil then
				return false
			end
		end
		return true
	end

	local function placeRoom(
		archetypeId: string,
		originCell: Int3,
		rotIdx: number,
		landmarkOverride: LandmarkKind?
	): PlacedRoom
		local arch = RoomArchetypes.getById(archetypeId)
		local basis = GravityMath.CUBE_ROTATIONS[rotIdx]
		local roomId = #rooms + 1

		local worldCells: { Int3 } = {}
		for _, localCell in arch.cells do
			local wc = GravityMath.addInt3(originCell, GravityMath.rotateInt3(basis, localCell))
			table.insert(worldCells, wc)
			occupiedCells[GravityMath.int3Key(wc)] = roomId
		end

		local walkableDowns: { UnitAxis } = {}
		for _, ld in arch.walkableDowns do
			table.insert(walkableDowns, GravityMath.rotateAxis(basis, ld))
		end

		local placedSockets: { PlacedSocket } = {}
		for _, sock in arch.sockets do
			local wc =
				GravityMath.addInt3(originCell, GravityMath.rotateInt3(basis, sock.cellOffset))
			local exitAxis = GravityMath.rotateAxis(basis, sock.exitNormal)
			local downAxis = GravityMath.rotateAxis(basis, sock.localDown)
			local neighbor = GravityMath.addInt3(wc, GravityMath.axisToInt3(exitAxis))
			table.insert(placedSockets, {
				socketId = sock.id,
				roomId = roomId,
				worldCell = wc,
				neighborCell = neighbor,
				exitNormal = exitAxis,
				localDown = downAxis,
				widthClass = sock.widthClass,
				connectedRoomId = nil,
				connectedSocketId = nil,
				connectorKind = nil,
			})
		end

		local room: PlacedRoom = {
			id = roomId,
			archetypeId = archetypeId,
			category = arch.category,
			originCell = originCell,
			rotationIndex = rotIdx,
			basis = basis,
			worldCells = worldCells,
			walkableDowns = walkableDowns,
			sockets = placedSockets,
			landmark = if landmarkOverride ~= nil then landmarkOverride else arch.landmark,
			hasShrine = arch.hasShrine,
			hasVault = arch.hasVault,
		}
		table.insert(rooms, room)
		return room
	end

	local function getSocketById(room: PlacedRoom, sockId: string): PlacedSocket
		for _, s in room.sockets do
			if s.socketId == sockId then
				return s
			end
		end
		error(`Socket {sockId} not found on room {room.id}`)
	end

	local function computeAxisCounts(): { [UnitAxis]: number }
		local counts: { [UnitAxis]: number } = {
			PosX = 0,
			NegX = 0,
			PosY = 0,
			NegY = 0,
			PosZ = 0,
			NegZ = 0,
		}
		for _, r in rooms do
			for _, d in r.walkableDowns do
				counts[d] += 1
			end
		end
		return counts
	end

	local function pickBestSingleCellRotation(
		archetypeId: string,
		cell: Int3,
		requiredFaces: {
			{
				exitAxis: UnitAxis,
				disallowFlatAxis: UnitAxis?,
			}
		}
	): number?
		local arch = RoomArchetypes.getById(archetypeId)
		local axisCounts = computeAxisCounts()
		local rotOrder: { number } = {}
		for i = 1, 24 do
			table.insert(rotOrder, i)
		end
		rng:shuffle(rotOrder)

		local bestRot: number? = nil
		local bestScore = -math.huge

		for _, rotIdx in rotOrder do
			if canPlaceArchetype(archetypeId, cell, rotIdx) then
				local basis = GravityMath.CUBE_ROTATIONS[rotIdx]
				local allMatched = true
				local foldBonus = 0

				for _, req in requiredFaces do
					local matchedDown: UnitAxis? = nil
					for _, s in arch.sockets do
						if GravityMath.rotateAxis(basis, s.exitNormal) == req.exitAxis then
							matchedDown = GravityMath.rotateAxis(basis, s.localDown)
							break
						end
					end
					if matchedDown == nil then
						allMatched = false
						break
					end
					if req.disallowFlatAxis ~= nil and matchedDown == req.disallowFlatAxis then
						allMatched = false
						break
					end
					if req.disallowFlatAxis ~= nil and matchedDown ~= req.disallowFlatAxis then
						foldBonus += 3
					end
				end

				if allMatched then
					-- Score underrepresented axes highly
					local score = foldBonus
					for _, ld in arch.walkableDowns do
						local wd = GravityMath.rotateAxis(basis, ld)
						score -= axisCounts[wd] * 2.5
					end
					if score > bestScore then
						bestScore = score
						bestRot = rotIdx
					end
				end
			end
		end

		return bestRot
	end

	-- STEP 1 & 3: Place Atriums with distinct orientations AND immediate external Holonomy Loops
	local atriums: { PlacedRoom } = {}
	local atriumOffsets: { Int3 } = {
		GravityMath.int3(0, 0, 0),
		GravityMath.int3(6, rng:nextInt(-1, 1), rng:nextInt(-1, 1)),
		GravityMath.int3(-5, 5, rng:nextInt(-1, 1)),
	}

	local usedRotations: { [number]: boolean } = {}
	for i = 1, math.clamp(numAtriums, 1, 3) do
		local rotIdx = rng:nextInt(1, 24)
		while usedRotations[rotIdx] do
			rotIdx = (rotIdx % 24) + 1
		end
		usedRotations[rotIdx] = true

		local landmark = LANDMARKS[((i - 1) % #LANDMARKS) + 1]
		local atrium = placeRoom("RelativityAtrium", atriumOffsets[i], rotIdx, landmark)
		table.insert(atriums, atrium)

		-- Attach guaranteed 2-room external holonomy cycle across sockets A_W0 and A_W1!
		local s1 = getSocketById(atrium, "A_W0")
		local s2 = getSocketById(atrium, "A_W1")
		local e1 = s1.neighborCell
		local e2 = s2.neighborCell
		local delta = GravityMath.int3(e2.x - e1.x, e2.y - e1.y, e2.z - e1.z)
		local stepAxis = GravityMath.snapToUnitAxis({ x = delta.x, y = delta.y, z = delta.z })

		local arch1 = if i == 1 then "SundialShrineNode" else "TriAxisCrossing"
		local rot1 = pickBestSingleCellRotation(arch1, e1, {
			{ exitAxis = GravityMath.oppositeAxis(s1.exitNormal), disallowFlatAxis = s1.localDown },
			{ exitAxis = stepAxis, disallowFlatAxis = nil },
		})
		assert(rot1 ~= nil, "Failed to orient holonomy loop room 1")
		local loopRoom1 = placeRoom(arch1, e1, rot1)

		local sLoop1ToAtrium: PlacedSocket? = nil
		local sLoop1ToLoop2: PlacedSocket? = nil
		for _, ls in loopRoom1.sockets do
			if ls.exitNormal == GravityMath.oppositeAxis(s1.exitNormal) then
				sLoop1ToAtrium = ls
			elseif ls.exitNormal == stepAxis then
				sLoop1ToLoop2 = ls
			end
		end
		assert(sLoop1ToAtrium ~= nil and sLoop1ToLoop2 ~= nil, "Missing holonomy loopRoom1 sockets")
		linkSockets(s1, sLoop1ToAtrium)

		-- Can also use TwistArchway (2-plane) or TriAxisCrossing for loopRoom2 because BOTH ends connect!
		local arch2Candidates = { "TwistArchway", "TriAxisCrossing", "SundialShrineNode" }
		local chosenArch2 = "TriAxisCrossing"
		local rot2: number? = nil
		for _, candArch in arch2Candidates do
			local r = pickBestSingleCellRotation(candArch, e2, {
				{
					exitAxis = GravityMath.oppositeAxis(stepAxis),
					disallowFlatAxis = sLoop1ToLoop2.localDown,
				},
				{
					exitAxis = GravityMath.oppositeAxis(s2.exitNormal),
					disallowFlatAxis = s2.localDown,
				},
			})
			if r ~= nil then
				-- If 2-plane TwistArchway, verify the two sockets use its 2 distinct walkableDowns!
				if candArch == "TwistArchway" then
					local archDef = RoomArchetypes.getById(candArch)
					local b = GravityMath.CUBE_ROTATIONS[r]
					local dA: UnitAxis? = nil
					local dB: UnitAxis? = nil
					for _, asock in archDef.sockets do
						local ex = GravityMath.rotateAxis(b, asock.exitNormal)
						if ex == GravityMath.oppositeAxis(stepAxis) then
							dA = GravityMath.rotateAxis(b, asock.localDown)
						elseif ex == GravityMath.oppositeAxis(s2.exitNormal) then
							dB = GravityMath.rotateAxis(b, asock.localDown)
						end
					end
					if dA ~= nil and dB ~= nil and dA ~= dB then
						chosenArch2 = candArch
						rot2 = r
						break
					end
				else
					chosenArch2 = candArch
					rot2 = r
					break
				end
			end
		end
		assert(rot2 ~= nil, "Failed to orient holonomy loop room 2")
		local loopRoom2 = placeRoom(chosenArch2, e2, rot2)

		for _, ls in loopRoom2.sockets do
			if
				ls.exitNormal == GravityMath.oppositeAxis(stepAxis)
				and canConnectSockets(sLoop1ToLoop2, ls)
			then
				linkSockets(sLoop1ToLoop2, ls)
			elseif
				ls.exitNormal == GravityMath.oppositeAxis(s2.exitNormal)
				and canConnectSockets(s2, ls)
			then
				linkSockets(s2, ls)
			end
		end
	end

	-- STEP 2: Backbone Spanning Tree connecting Atrium clusters via 3D A* empty-cell paths
	local function manhattan(a: Int3, b: Int3): number
		return math.abs(a.x - b.x) + math.abs(a.y - b.y) + math.abs(a.z - b.z)
	end

	local function findEmptyCellPath(startSocket: PlacedSocket, goalSocket: PlacedSocket): { Int3 }?
		local startCell = startSocket.neighborCell
		local goalCell = goalSocket.neighborCell
		local startKey = GravityMath.int3Key(startCell)
		local goalKey = GravityMath.int3Key(goalCell)
		if occupiedCells[startKey] ~= nil or occupiedCells[goalKey] ~= nil then
			return nil
		end

		local open: { Int3 } = { startCell }
		local gScore: { [string]: number } = { [startKey] = 0 }
		local closed: { [string]: boolean } = {}
		local parent: { [string]: Int3 } = {}
		local cellByKey: { [string]: Int3 } = { [startKey] = startCell }

		local expanded = 0
		while #open > 0 and expanded < 3000 do
			expanded += 1
			local bestIdx = 1
			local bestCell = open[1]
			local bestKey = GravityMath.int3Key(bestCell)
			local bestF = (gScore[bestKey] or 0) + manhattan(bestCell, goalCell)

			for i = 2, #open do
				local c = open[i]
				local ck = GravityMath.int3Key(c)
				local f = (gScore[ck] or 0) + manhattan(c, goalCell)
				if f < bestF then
					bestF = f
					bestIdx = i
					bestCell = c
					bestKey = ck
				end
			end

			table.remove(open, bestIdx)
			if bestKey == goalKey then
				local rev: { Int3 } = {}
				local k: string? = goalKey
				while k ~= nil do
					local c = cellByKey[k]
					table.insert(rev, c)
					local p = parent[k]
					k = if p ~= nil then GravityMath.int3Key(p) else nil
				end
				local path: { Int3 } = {}
				for idx = #rev, 1, -1 do
					table.insert(path, rev[idx])
				end
				return path
			end

			if not closed[bestKey] then
				closed[bestKey] = true
				local currG = gScore[bestKey] or 0
				for _, axis in GravityMath.ALL_AXES do
					local nxt = GravityMath.addInt3(bestCell, GravityMath.axisToInt3(axis))
					local nk = GravityMath.int3Key(nxt)
					if
						not closed[nk]
						and occupiedCells[nk] == nil
						and math.abs(nxt.x) <= 14
						and math.abs(nxt.y) <= 14
						and math.abs(nxt.z) <= 14
					then
						local candG = currG + 1
						local prevG = gScore[nk]
						if prevG == nil or candG < prevG then
							gScore[nk] = candG
							parent[nk] = bestCell
							cellByKey[nk] = nxt
							table.insert(open, nxt)
						end
					end
				end
			end
		end
		return nil
	end

	for clusterIdx = 2, #atriums do
		local prevAtrium = atriums[clusterIdx - 1]
		local currAtrium = atriums[clusterIdx]

		local chosenStart: PlacedSocket? = nil
		local chosenGoal: PlacedSocket? = nil
		local chosenPath: { Int3 }? = nil

		for _, sA in prevAtrium.sockets do
			if
				sA.connectedRoomId == nil
				and occupiedCells[GravityMath.int3Key(sA.neighborCell)] == nil
			then
				for _, sB in currAtrium.sockets do
					if
						sB.connectedRoomId == nil
						and occupiedCells[GravityMath.int3Key(sB.neighborCell)] == nil
					then
						local p = findEmptyCellPath(sA, sB)
						if p ~= nil and (chosenPath == nil or #p < #chosenPath) then
							chosenStart = sA
							chosenGoal = sB
							chosenPath = p
						end
					end
				end
			end
		end

		assert(
			chosenStart ~= nil and chosenGoal ~= nil and chosenPath ~= nil,
			"Failed to route backbone path"
		)
		local prevSocket: PlacedSocket = chosenStart
		local path = chosenPath

		for step = 1, #path do
			local cell = path[step]
			local inAxis = GravityMath.oppositeAxis(prevSocket.exitNormal)
			local outAxis: UnitAxis
			local disallowOutFlat: UnitAxis? = nil

			if step < #path then
				local nxt = path[step + 1]
				outAxis = GravityMath.snapToUnitAxis({
					x = nxt.x - cell.x,
					y = nxt.y - cell.y,
					z = nxt.z - cell.z,
				})
			else
				outAxis = GravityMath.oppositeAxis(chosenGoal.exitNormal)
				disallowOutFlat = chosenGoal.localDown
			end

			local useShrine = (step == math.ceil(#path / 2))
			local archId = if useShrine then "SundialShrineNode" else "TriAxisCrossing"
			local rot = pickBestSingleCellRotation(archId, cell, {
				{ exitAxis = inAxis, disallowFlatAxis = prevSocket.localDown },
				{ exitAxis = outAxis, disallowFlatAxis = disallowOutFlat },
			})
			assert(rot ~= nil, "Failed to place backbone step room")
			local stepRoom = placeRoom(archId, cell, rot)

			local stepInSock: PlacedSocket? = nil
			local stepOutSock: PlacedSocket? = nil
			for _, ss in stepRoom.sockets do
				if ss.exitNormal == inAxis then
					stepInSock = ss
				elseif ss.exitNormal == outAxis then
					stepOutSock = ss
				end
			end
			assert(stepInSock ~= nil and stepOutSock ~= nil, "Missing backbone step sockets")
			linkSockets(prevSocket, stepInSock)

			if step == #path then
				linkSockets(stepOutSock, chosenGoal)
			else
				prevSocket = stepOutSock
			end
		end
	end

	-- Helper to place any multi-cell or single-cell expansion room attached to an open socket
	-- while strictly preserving OutDegree >= 2 (2-plane rooms must connect to >= 2 existing sockets!)
	local function tryPlaceExpansionRoom(
		targetAxis: UnitAxis,
		candidateArchetypes: { string },
		requireLoopForTwoPlane: boolean
	): boolean
		local openSockets: { PlacedSocket } = {}
		for _, r in rooms do
			for _, s in r.sockets do
				if
					s.connectedRoomId == nil
					and occupiedCells[GravityMath.int3Key(s.neighborCell)] == nil
				then
					table.insert(openSockets, s)
				end
			end
		end
		rng:shuffle(openSockets)

		local rotList: { number } = {}
		for i = 1, 24 do
			table.insert(rotList, i)
		end

		for _, anchorSock in openSockets do
			local reqExit = GravityMath.oppositeAxis(anchorSock.exitNormal)
			for _, archId in candidateArchetypes do
				local arch = RoomArchetypes.getById(archId)
				local isTwoPlane = #arch.walkableDowns < 3
				rng:shuffle(rotList)

				for _, rotIdx in rotList do
					local basis = GravityMath.CUBE_ROTATIONS[rotIdx]
					-- Does this rotation include targetAxis among its walkableDowns?
					local hasTargetAxis = false
					for _, ld in arch.walkableDowns do
						if GravityMath.rotateAxis(basis, ld) == targetAxis then
							hasTargetAxis = true
							break
						end
					end

					if hasTargetAxis then
						for _, candSock in arch.sockets do
							local worldExit = GravityMath.rotateAxis(basis, candSock.exitNormal)
							local worldDown = GravityMath.rotateAxis(basis, candSock.localDown)
							if worldExit == reqExit and worldDown ~= anchorSock.localDown then
								local rotatedOffset =
									GravityMath.rotateInt3(basis, candSock.cellOffset)
								local originCell = GravityMath.int3(
									anchorSock.neighborCell.x - rotatedOffset.x,
									anchorSock.neighborCell.y - rotatedOffset.y,
									anchorSock.neighborCell.z - rotatedOffset.z
								)

								if canPlaceArchetype(archId, originCell, rotIdx) then
									-- If 2-plane room, verify a second socket on its OTHER walkableDown also links to an existing open socket!
									local validPlacement = true
									if isTwoPlane and requireLoopForTwoPlane then
										validPlacement = false
										for _, otherSock in arch.sockets do
											if otherSock.id ~= candSock.id then
												local otherDown = GravityMath.rotateAxis(
													basis,
													otherSock.localDown
												)
												if otherDown ~= worldDown then
													local otherCell = GravityMath.addInt3(
														originCell,
														GravityMath.rotateInt3(
															basis,
															otherSock.cellOffset
														)
													)
													local otherExit = GravityMath.rotateAxis(
														basis,
														otherSock.exitNormal
													)
													local neighborCell = GravityMath.addInt3(
														otherCell,
														GravityMath.axisToInt3(otherExit)
													)
													local occRoomId =
														occupiedCells[GravityMath.int3Key(
															neighborCell
														)]
													if occRoomId ~= nil then
														local occRoom = rooms[occRoomId]
														for _, occSock in occRoom.sockets do
															if
																occSock.connectedRoomId == nil
																and GravityMath.int3Equals(
																	occSock.worldCell,
																	neighborCell
																)
																and occSock.exitNormal == GravityMath.oppositeAxis(
																	otherExit
																)
																and occSock.localDown
																	~= otherDown
															then
																validPlacement = true
																break
															end
														end
													end
												end
											end
											if validPlacement then
												break
											end
										end
									end

									if validPlacement then
										local newRoom = placeRoom(archId, originCell, rotIdx)
										local primaryNewSock = getSocketById(newRoom, candSock.id)
										linkSockets(anchorSock, primaryNewSock)

										-- Auto-close any bonus adjacent sockets into cross-loops!
										for _, ns in newRoom.sockets do
											if ns.connectedRoomId == nil then
												local occId = occupiedCells[GravityMath.int3Key(
													ns.neighborCell
												)]
												if occId ~= nil and occId ~= newRoom.id then
													for _, es in rooms[occId].sockets do
														if canConnectSockets(ns, es) then
															linkSockets(ns, es)
															break
														end
													end
												end
											end
										end
										return true
									end
								end
							end
						end
					end
				end
			end
		end
		return false
	end

	-- STEP 4: Axis Balancing & Feature Variety Pass
	-- First try placing multi-cell Escher stairs, Mobius bridges, vaults, and cloisters!
	local safetyCounter = 0
	while safetyCounter < 45 do
		safetyCounter += 1
		local counts = computeAxisCounts()
		local totalNodes = 0
		local lowestAxis: UnitAxis = "PosY"
		local lowestCount = math.huge
		for _, axis in GravityMath.ALL_AXES do
			local c = counts[axis]
			totalNodes += c
			if c < lowestCount then
				lowestCount = c
				lowestAxis = axis
			end
		end

		local minShare = if totalNodes > 0 then lowestCount / totalNodes else 0
		if #rooms >= targetRooms and minShare >= 0.125 then
			break
		end

		-- Try loop-closing 2-plane stairs/twists first, then guaranteed 3-plane Escher chambers
		local placed = tryPlaceExpansionRoom(lowestAxis, ALL_BRIDGE_ARCHETYPES, true)
		if not placed then
			placed = tryPlaceExpansionRoom(lowestAxis, THREE_PLANE_EXPANSION_ARCHETYPES, true)
		end
		if not placed then
			break
		end
	end

	-- STEP 5: Cross-Loop Closure across any remaining mutually facing open sockets
	for i = 1, #rooms do
		for _, sA in rooms[i].sockets do
			if sA.connectedRoomId == nil then
				local occId = occupiedCells[GravityMath.int3Key(sA.neighborCell)]
				if occId ~= nil and occId > i then
					for _, sB in rooms[occId].sockets do
						if canConnectSockets(sA, sB) then
							linkSockets(sA, sB)
							break
						end
					end
				end
			end
		end
	end

	-- Populate Coins, Sundial Shrines, Relativity Vaults, Prism Cages, and Exit Prisms
	local coins: { Types.SpawnedCoin } = {}
	local shrines: { Types.ShrineNode } = {}
	local vaults: { Types.RelativityVault } = {}
	local cages: { Types.PrismCage } = {}
	local exits: { Types.ExitPrism } = {}

	for _, room in rooms do
		local arch = RoomArchetypes.getById(room.archetypeId)
		for _, slot in arch.coinSlots do
			local rawWorld =
				transformLocalPointToWorld(room.originCell, room.basis, slot.localPos, cellSize)
			local wd = GravityMath.rotateAxis(room.basis, slot.localDown)
			local surfaceAnchor = StateGraph.surfaceWorldPos(room, wd, cellSize)
			local upVec = GravityMath.scale(GravityMath.axisToVec3(wd), -1)
			local tangentDelta =
				GravityMath.projectOntoPlane(GravityMath.sub(rawWorld, surfaceAnchor), upVec)
			local hoverHeight = if slot.kind == "Keystone" then 5.6 else 2.25
			local wp = GravityMath.add(
				GravityMath.add(surfaceAnchor, GravityMath.scale(tangentDelta, 0.55)),
				GravityMath.scale(upVec, hoverHeight)
			)
			local val = if slot.kind == "Keystone"
				then 5
				elseif slot.kind == "VaultReward" then 15
				else 1
			table.insert(coins, {
				id = #coins + 1,
				roomId = room.id,
				worldPos = wp,
				downAxis = wd,
				kind = slot.kind,
				value = val,
				collected = false,
			})
		end

		if room.hasShrine then
			local shrineDown = room.walkableDowns[1]
			local shrinePos = StateGraph.surfaceWorldPos(room, shrineDown, cellSize)
			table.insert(shrines, {
				id = #shrines + 1,
				roomId = room.id,
				worldPos = shrinePos,
				downAxis = shrineDown,
			})
		end

		if room.hasVault and #room.walkableDowns >= 2 then
			local d1 = room.walkableDowns[1]
			local d2 = room.walkableDowns[2]
			local p1 = StateGraph.surfaceWorldPos(room, d1, cellSize)
			local p2 = StateGraph.surfaceWorldPos(room, d2, cellSize)
			local center = GravityMath.scale(GravityMath.add(p1, p2), 0.5)
			table.insert(vaults, {
				id = #vaults + 1,
				roomId = room.id,
				worldPos = center,
				rewardValue = 15,
				unlocked = false,
				plates = {
					{
						plateIndex = 1,
						worldPos = p1,
						downAxis = d1,
						activatedAt = nil,
						activatedBy = nil,
					},
					{
						plateIndex = 2,
						worldPos = p2,
						downAxis = d2,
						activatedAt = nil,
						activatedBy = nil,
					},
				},
			})
		end

		if room.category == "Atrium" and #room.walkableDowns >= 3 then
			local cageDown = room.walkableDowns[3]
			local releaseDown = room.walkableDowns[4] or room.walkableDowns[1]
			local cage: Types.PrismCage = {
				id = #cages + 1,
				roomId = room.id,
				cagePos = StateGraph.surfaceWorldPos(room, cageDown, cellSize),
				cageDown = cageDown,
				releasePlatePos = StateGraph.surfaceWorldPos(room, releaseDown, cellSize),
				releasePlateDown = releaseDown,
				occupantIds = {} :: { string },
			}
			table.insert(cages, cage)
		end
	end

	-- Guarantee at least 2 Sundial Shrines even if random expansions picked non-shrine rooms
	if #shrines < 2 then
		for _, room in rooms do
			if not room.hasShrine and room.category ~= "Atrium" then
				local d = room.walkableDowns[1]
				table.insert(shrines, {
					id = #shrines + 1,
					roomId = room.id,
					worldPos = StateGraph.surfaceWorldPos(room, d, cellSize),
					downAxis = d,
				})
				if #shrines >= 2 then
					break
				end
			end
		end
	end

	-- Place 2 Exit Prisms on opposing gravity axes in distant rooms
	local firstRoom = rooms[1]
	local lastRoom = rooms[#rooms]
	local exitDown1 = firstRoom.walkableDowns[1]
	local exitDown2 = lastRoom.walkableDowns[#lastRoom.walkableDowns]
	if exitDown2 == exitDown1 and #lastRoom.walkableDowns > 1 then
		exitDown2 = lastRoom.walkableDowns[1]
	end
	table.insert(exits, {
		id = 1,
		roomId = firstRoom.id,
		worldPos = StateGraph.surfaceWorldPos(firstRoom, exitDown1, cellSize),
		downAxis = exitDown1,
		open = false,
	})
	table.insert(exits, {
		id = 2,
		roomId = lastRoom.id,
		worldPos = StateGraph.surfaceWorldPos(lastRoom, exitDown2, cellSize),
		downAxis = exitDown2,
		open = false,
	})

	-- STEP 6: Independent 5-Invariant Audit
	local report, _ = StateGraph.auditWorld(rooms, connections, cellSize)

	return {
		seed = seed,
		cellSize = cellSize,
		rooms = rooms,
		connections = connections,
		coins = coins,
		shrines = shrines,
		vaults = vaults,
		cages = cages,
		exits = exits,
		report = report,
	}
end

function WorldGenerator.generate(seed: number, options: GeneratorOptions?): GeneratedWorld
	local targetRooms = if options and options.targetRooms then options.targetRooms else 16
	local numAtriums = if options and options.numAtriums then options.numAtriums else 2
	local cellSize = if options and options.cellSize
		then options.cellSize
		else WorldGenerator.DEFAULT_CELL_SIZE

	-- Deterministic sub-seed fallback in the rare event a dense cluster needs a clean layout
	for attempt = 0, 7 do
		local derivedSeed = seed + attempt * 7919
		local world = buildSingleAttempt(derivedSeed, targetRooms, numAtriums, cellSize)
		if world.report.valid then
			world.seed = seed
			return world
		end
	end

	return buildSingleAttempt(seed, targetRooms, numAtriums, cellSize)
end

return WorldGenerator
