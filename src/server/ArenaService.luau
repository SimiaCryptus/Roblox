--!strict

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)

type CourseBlueprint = Types.CourseBlueprint
type CourseSegment = Types.CourseSegment
type EffectiveObbyLoadout = Types.EffectiveObbyLoadout

export type LaneInstance = {
	laneX: number,
	startCFrame: CFrame,
	startZ: number,
	finishZ: number,
	minY: number,
	gatePart: BasePart,
	finishPart: BasePart,
	checkpoints: { CFrame },
	checkpointZThresholds: { number },
	botModel: Model?,
}

export type ActiveArena = {
	folder: Folder,
	attackerLane: LaneInstance,
	defenderLane: LaneInstance,
	cleanup: () -> (),
}

local ArenaService = {}

local function makePart(props: {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	canCollide: boolean?,
	parent: Instance,
}): Part
	local part = Instance.new("Part")
	part.Name = props.name
	part.Size = props.size
	part.CFrame = props.cframe
	part.Color = props.color
	part.Material = props.material or Enum.Material.SmoothPlastic
	part.Transparency = props.transparency or 0
	part.CanCollide = if props.canCollide == nil then true else props.canCollide
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.parent
	return part
end

function ArenaService.buildChessPlaza(): Folder
	local existing = Workspace:FindFirstChild("ChessPlaza")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end

	-- Hide default template baseplate/spawn if present so our sky amphitheater stands cleanly
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate ~= nil and baseplate:IsA("BasePart") then
		baseplate.CFrame = CFrame.new(0, -40, 0)
		baseplate.Transparency = 1
		baseplate.CanCollide = false
	end

	local folder = Instance.new("Folder")
	folder.Name = "ChessPlaza"
	folder.Parent = Workspace

	-- Main marble amphitheater floor
	makePart({
		name = "PlazaDeck",
		size = Vector3.new(112, 4, 112),
		cframe = CFrame.new(0, 2, 0),
		color = Color3.fromRGB(28, 32, 44),
		material = Enum.Material.Marble,
		parent = folder,
	})

	-- Raised board frame
	local frameSize = NetProtocol.TILE_SIZE * 8 + 3.5
	makePart({
		name = "BoardPedestal",
		size = Vector3.new(frameSize, 1.0, frameSize),
		cframe = CFrame.new(0, 4.1, 0),
		color = Color3.fromRGB(196, 158, 84),
		material = Enum.Material.Metal,
		parent = folder,
	})

	-- 64 Chess Tiles
	local tilesFolder = Instance.new("Folder")
	tilesFolder.Name = "BoardTiles"
	tilesFolder.Parent = folder

	for sq = 1, 64 do
		local file = ((sq - 1) % 8) + 1
		local rank = math.floor((sq - 1) / 8) + 1
		local isDark = ((file + rank) % 2 == 0)
		local wx, wy, wz = NetProtocol.squareToWorldPosition(sq, 0)
		local tileColor = if isDark
			then Color3.fromRGB(56, 68, 92)
			else Color3.fromRGB(232, 228, 216)

		local tile = makePart({
			name = `Tile_{sq}`,
			size = Vector3.new(NetProtocol.TILE_SIZE - 0.08, 0.8, NetProtocol.TILE_SIZE - 0.08),
			cframe = CFrame.new(wx, wy, wz),
			color = tileColor,
			material = Enum.Material.SmoothPlastic,
			parent = tilesFolder,
		})
		tile:SetAttribute("SquareIndex", sq)
	end

	-- White & Black Royal Podiums
	makePart({
		name = "WhitePodium",
		size = Vector3.new(16, 1.5, 10),
		cframe = CFrame.new(0, 4.75, 34),
		color = Color3.fromRGB(230, 232, 240),
		material = Enum.Material.Marble,
		parent = folder,
	})
	makePart({
		name = "BlackPodium",
		size = Vector3.new(16, 1.5, 10),
		cframe = CFrame.new(0, 4.75, -34),
		color = Color3.fromRGB(45, 48, 62),
		material = Enum.Material.Marble,
		parent = folder,
	})

	-- Corner pillars with warm beacons
	for _, corner in
		{
			Vector3.new(-48, 12, -48),
			Vector3.new(48, 12, -48),
			Vector3.new(-48, 12, 48),
			Vector3.new(48, 12, 48),
		}
	do
		makePart({
			name = "PlazaPillar",
			size = Vector3.new(4, 20, 4),
			cframe = CFrame.new(corner),
			color = Color3.fromRGB(46, 52, 70),
			material = Enum.Material.Slate,
			parent = folder,
		})
		local orb = makePart({
			name = "PillarBeacon",
			size = Vector3.new(2.8, 2.8, 2.8),
			cframe = CFrame.new(corner + Vector3.new(0, 11.5, 0)),
			color = Color3.fromRGB(255, 214, 128),
			material = Enum.Material.Neon,
			parent = folder,
		})
		orb.Shape = Enum.PartType.Ball
		local light = Instance.new("PointLight")
		light.Range = 36
		light.Brightness = 1.4
		light.Color = Color3.fromRGB(255, 224, 168)
		light.Parent = orb
	end

	-- Clean SpawnLocation on the spectator terrace
	local existingSpawn = Workspace:FindFirstChildOfClass("SpawnLocation")
	if existingSpawn ~= nil then
		existingSpawn:Destroy()
	end
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "PlazaSpawn"
	spawnLoc.Size = Vector3.new(10, 1, 10)
	spawnLoc.CFrame = CFrame.new(36, 4.5, 0)
	spawnLoc.Anchored = true
	spawnLoc.Color = Color3.fromRGB(82, 140, 215)
	spawnLoc.Material = Enum.Material.Neon
	spawnLoc.Transparency = 0.35
	spawnLoc.Neutral = true
	spawnLoc.Parent = folder

	return folder
end

local function createBotRunnerModel(parent: Instance, color: Color3, label: string): Model
	local model = Instance.new("Model")
	model.Name = label

	local torso = makePart({
		name = "Torso",
		size = Vector3.new(2.2, 3.0, 1.4),
		cframe = CFrame.new(0, 3.0, 0),
		color = color,
		material = Enum.Material.Neon,
		transparency = 0.15,
		canCollide = false,
		parent = model,
	})
	local head = makePart({
		name = "Head",
		size = Vector3.new(1.6, 1.6, 1.6),
		cframe = CFrame.new(0, 5.4, 0),
		color = Color3.fromRGB(255, 245, 210),
		material = Enum.Material.Neon,
		transparency = 0.1,
		canCollide = false,
		parent = model,
	})
	head.Shape = Enum.PartType.Ball

	model.PrimaryPart = torso
	model.Parent = parent
	return model
end

local function markHazardPart(part: BasePart)
	part.Touched:Connect(function(hit: BasePart)
		local character = hit.Parent
		if character ~= nil and character:FindFirstChildOfClass("Humanoid") ~= nil then
			character:SetAttribute("ObbyHazardTripped", true)
		end
	end)
end

type AnimatedItem = {
	kind: "Sweeper" | "Hammer" | "PhaseTileA" | "PhaseTileB",
	part: BasePart,
	origin: CFrame,
	speed: number,
	phaseOffset: number,
}

local function buildSingleLane(
	arenaFolder: Folder,
	laneName: string,
	laneX: number,
	course: CourseBlueprint,
	loadout: EffectiveObbyLoadout,
	isBotLane: boolean,
	animatedItems: { AnimatedItem }
): LaneInstance
	local laneFolder = Instance.new("Folder")
	laneFolder.Name = laneName
	laneFolder.Parent = arenaFolder

	local accent = Color3.fromRGB(
		course.accentColor[1] or 120,
		course.accentColor[2] or 200,
		course.accentColor[3] or 255
	)
	local baseFloorColor = Color3.fromRGB(44, 52, 72)

	local baseY = NetProtocol.ARENA_ORIGIN.y
	local curY = baseY
	local curZ = NetProtocol.ARENA_ORIGIN.z
	local minY = baseY

	-- Start platform (16 studs long along -Z)
	makePart({
		name = "StartPad",
		size = Vector3.new(14, 2, 16),
		cframe = CFrame.new(laneX, curY, curZ - 6),
		color = baseFloorColor,
		material = Enum.Material.SmoothPlastic,
		parent = laneFolder,
	})

	-- Side guard rails on start pad
	local gatePart = makePart({
		name = "StartGate",
		size = Vector3.new(14, 9, 1.0),
		cframe = CFrame.new(laneX, curY + 5.5, curZ - 13.5),
		color = Color3.fromRGB(255, 92, 92),
		material = Enum.Material.ForceField,
		transparency = 0.25,
		canCollide = true,
		parent = laneFolder,
	})

	local startCFrame = CFrame.lookAt(
		Vector3.new(laneX, curY + 4.2, curZ - 6),
		Vector3.new(laneX, curY + 4.2, curZ - 30)
	)
	local checkpoints: { CFrame } = { startCFrame }
	local checkpointZThresholds: { number } = { curZ - 6 }

	curZ -= 14

	for segIdx, seg: CourseSegment in course.segments do
		local effWidth = math.max(3.8, seg.width * loadout.platformWidthScale)
		local effSpeed = seg.hazardSpeed * loadout.hazardSpeedScale
		local segStartZ = curZ
		local segLen = seg.length

		if seg.kind == "SprintHurdles" then
			local numPads = 3
			local padLen = (segLen - (numPads * seg.maxGapDistance)) / numPads
			for i = 1, numPads do
				local padCenterZ = curZ - (padLen * 0.5)
				curY += (seg.heightDelta / numPads)
				makePart({
					name = `SprintPad_{segIdx}_{i}`,
					size = Vector3.new(effWidth, 1.6, padLen),
					cframe = CFrame.new(laneX, curY, padCenterZ),
					color = baseFloorColor,
					parent = laneFolder,
				})
				-- Hurdle bar across middle of each sprint pad
				local hurdle = makePart({
					name = `Hurdle_{segIdx}_{i}`,
					size = Vector3.new(effWidth - 0.6, 2.1, 1.0),
					cframe = CFrame.new(laneX, curY + 1.85, padCenterZ),
					color = accent,
					material = Enum.Material.Neon,
					parent = laneFolder,
				})
				markHazardPart(hurdle)
				curZ -= (padLen + seg.maxGapDistance)
			end
		elseif seg.kind == "DisappearingTiles" then
			local rows = 5
			local stepZ = segLen / rows
			local tileLen = math.max(4.5, stepZ - seg.maxGapDistance * 0.65)
			for r = 1, rows do
				local zPos = curZ - (r - 0.5) * stepZ
				local leftTile = makePart({
					name = `PhaseLeft_{segIdx}_{r}`,
					size = Vector3.new(effWidth * 0.46, 1.4, tileLen),
					cframe = CFrame.new(laneX - effWidth * 0.27, curY, zPos),
					color = accent,
					material = Enum.Material.Neon,
					parent = laneFolder,
				})
				local rightTile = makePart({
					name = `PhaseRight_{segIdx}_{r}`,
					size = Vector3.new(effWidth * 0.46, 1.4, tileLen),
					cframe = CFrame.new(laneX + effWidth * 0.27, curY, zPos),
					color = Color3.fromRGB(240, 240, 255),
					material = Enum.Material.SmoothPlastic,
					parent = laneFolder,
				})
				local leftKind: "PhaseTileA" | "PhaseTileB" = if r % 2 == 1
					then "PhaseTileA"
					else "PhaseTileB"
				local rightKind: "PhaseTileA" | "PhaseTileB" = if r % 2 == 1
					then "PhaseTileB"
					else "PhaseTileA"
				table.insert(animatedItems, {
					kind = leftKind,
					part = leftTile,
					origin = leftTile.CFrame,
					speed = effSpeed,
					phaseOffset = r * 0.4,
				})
				table.insert(animatedItems, {
					kind = rightKind,
					part = rightTile,
					origin = rightTile.CFrame,
					speed = effSpeed,
					phaseOffset = r * 0.4,
				})
			end
			curZ -= segLen
		elseif seg.kind == "VerticalPillars" then
			local pillars = 3
			local stepZ = segLen / pillars
			for p = 1, pillars do
				local nextY = curY + math.min(seg.maxStepHeight, seg.heightDelta / pillars + 2.2)
				local pZ = curZ - (p - 0.5) * stepZ
				-- Direct high pillar for Knights/Queens
				makePart({
					name = `HighPillar_{segIdx}_{p}`,
					size = Vector3.new(effWidth * 0.6, 2.2, stepZ - seg.maxGapDistance * 0.7),
					cframe = CFrame.new(laneX, nextY, pZ),
					color = accent,
					parent = laneFolder,
				})
				-- Low-step outer bypass stone so low-jump classes always have a clearable slower route
				if seg.hasLowBypass then
					local sideSign = if p % 2 == 1 then 1 else -1
					local midY = (curY + nextY) * 0.5
					makePart({
						name = `BypassStep_{segIdx}_{p}`,
						size = Vector3.new(4.2, 1.4, 5.2),
						cframe = CFrame.new(
							laneX + sideSign * (effWidth * 0.55),
							midY,
							pZ + stepZ * 0.25
						),
						color = Color3.fromRGB(92, 104, 132),
						parent = laneFolder,
					})
				end
				curY = nextY
			end
			curZ -= segLen
		elseif seg.kind == "WrapJump" then
			-- Runway deck with alternating lateral barrier walls requiring 90-degree wrap-around jumps
			makePart({
				name = `WrapDeck_{segIdx}`,
				size = Vector3.new(effWidth, 1.6, segLen - 3.5),
				cframe = CFrame.new(laneX, curY + 1.5, curZ - segLen * 0.5),
				color = baseFloorColor,
				parent = laneFolder,
			})
			for w = 1, 2 do
				local side = if w % 2 == 1 then -1 else 1
				local wallZ = curZ - (w * (segLen / 3))
				makePart({
					name = `WrapBarrier_{segIdx}_{w}`,
					size = Vector3.new(effWidth * 0.75, 6.2, 1.8),
					cframe = CFrame.new(laneX + side * (effWidth * 0.14), curY + 5.2, wallZ),
					color = accent,
					parent = laneFolder,
				})
				-- Outer wrap foothold ledge
				makePart({
					name = `WrapLedge_{segIdx}_{w}`,
					size = Vector3.new(3.6, 1.4, 6.5),
					cframe = CFrame.new(laneX - side * (effWidth * 0.58), curY + 2.0, wallZ),
					color = accent,
					material = Enum.Material.Neon,
					parent = laneFolder,
				})
			end
			curY += 1.5
			curZ -= segLen
		elseif seg.kind == "DiagonalBeams" then
			local spans = 2
			local spanLen = (segLen - 3.0) / spans
			for s = 1, spans do
				local angle = if s % 2 == 1 then math.rad(16) else math.rad(-16)
				local zMid = curZ - (s - 0.5) * (segLen / spans)
				local beamLength = spanLen / math.cos(math.abs(angle))
				makePart({
					name = `DiagBeam_{segIdx}_{s}`,
					size = Vector3.new(math.max(3.6, effWidth * 0.78), 1.4, beamLength),
					cframe = CFrame.new(laneX, curY, zMid) * CFrame.Angles(0, angle, 0),
					color = accent,
					material = Enum.Material.Glass,
					transparency = 0.15,
					parent = laneFolder,
				})
			end
			curZ -= segLen
		elseif seg.kind == "SweeperLasers" then
			makePart({
				name = `SweeperCatwalk_{segIdx}`,
				size = Vector3.new(effWidth, 1.6, segLen - 3.5),
				cframe = CFrame.new(laneX, curY, curZ - segLen * 0.5),
				color = baseFloorColor,
				parent = laneFolder,
			})
			for l = 1, 2 do
				local zPos = curZ - (l * (segLen / 3))
				local originCf = CFrame.new(laneX, curY + 2.1, zPos)
				local laser = makePart({
					name = `LaserBar_{segIdx}_{l}`,
					size = Vector3.new(effWidth + 3.0, 0.9, 0.9),
					cframe = originCf,
					color = Color3.fromRGB(255, 72, 118),
					material = Enum.Material.Neon,
					canCollide = false,
					parent = laneFolder,
				})
				markHazardPart(laser)
				local sweeperItem: AnimatedItem = {
					kind = "Sweeper",
					part = laser,
					origin = originCf,
					speed = effSpeed * (if l % 2 == 1 then 1.8 else -1.8),
					phaseOffset = l * 1.1,
				}
				table.insert(animatedItems, sweeperItem)
			end
			curZ -= segLen
		elseif seg.kind == "ConveyorHeadwind" then
			local conveyor = makePart({
				name = `HeadwindBridge_{segIdx}`,
				size = Vector3.new(effWidth, 1.6, segLen - 3.5),
				cframe = CFrame.new(laneX, curY, curZ - segLen * 0.5),
				color = Color3.fromRGB(64, 76, 98),
				material = Enum.Material.DiamondPlate,
				parent = laneFolder,
			})
			-- Opposing +Z wind push reduced by class knockbackResistance (Rook's 75% Unstoppable Mass!)
			local rawPush = 10.5 * effSpeed
			local resistedPush = rawPush * (1.0 - loadout.knockbackResistance * 0.78)
			conveyor.AssemblyLinearVelocity = Vector3.new(0, 0, resistedPush)

			-- Side wind chevrons for visual feedback
			makePart({
				name = `WindTrim_{segIdx}`,
				size = Vector3.new(0.6, 0.6, segLen - 6),
				cframe = CFrame.new(laneX, curY + 0.9, curZ - segLen * 0.5),
				color = accent,
				material = Enum.Material.Neon,
				canCollide = false,
				parent = laneFolder,
			})
			curZ -= segLen
		elseif seg.kind == "SwingingHammers" then
			makePart({
				name = `HammerBridge_{segIdx}`,
				size = Vector3.new(effWidth, 1.6, segLen - 3.5),
				cframe = CFrame.new(laneX, curY, curZ - segLen * 0.5),
				color = baseFloorColor,
				parent = laneFolder,
			})
			for h = 1, 2 do
				local zPos = curZ - (h * (segLen / 3))
				local pivotCf = CFrame.new(laneX, curY + 13.0, zPos)
				local hammer = makePart({
					name = `HammerHead_{segIdx}_{h}`,
					size = Vector3.new(3.6, 3.6, 3.6),
					cframe = pivotCf * CFrame.new(0, -10.2, 0),
					color = accent,
					material = Enum.Material.Metal,
					parent = laneFolder,
				})
				-- Only lightly trips classes with low knockbackResistance; Rook powers through!
				if loadout.knockbackResistance < 0.60 then
					markHazardPart(hammer)
				end
				local hammerItem: AnimatedItem = {
					kind = "Hammer",
					part = hammer,
					origin = pivotCf,
					speed = effSpeed * 2.3,
					phaseOffset = h * 1.57,
				}
				table.insert(animatedItems, hammerItem)
			end
			curZ -= segLen
		elseif seg.kind == "FallingGrid" then
			local rows = 5
			local cols = 3
			local rowStep = (segLen - 3.0) / rows
			local colWidth = (effWidth - 1.2) / cols
			for r = 1, rows do
				local safeCol = ((r + segIdx) % cols) + 1
				local zPos = curZ - (r - 0.5) * rowStep
				for c = 1, cols do
					local xPos = laneX + (c - 2) * (colWidth + 0.4)
					local isFirm = (c == safeCol)
					local tile = makePart({
						name = `GridTile_{segIdx}_{r}_{c}`,
						size = Vector3.new(colWidth, 1.2, rowStep - 0.9),
						cframe = CFrame.new(xPos, curY, zPos),
						color = if isFirm then accent else Color3.fromRGB(84, 92, 114),
						parent = laneFolder,
					})
					if not isFirm then
						local dropping = false
						tile.Touched:Connect(function(hit: BasePart)
							if dropping then
								return
							end
							local char = hit.Parent
							if char ~= nil and char:FindFirstChildOfClass("Humanoid") ~= nil then
								dropping = true
								tile.Color = Color3.fromRGB(255, 115, 92)
								task.delay(0.55 / math.max(0.6, effSpeed), function()
									if tile.Parent ~= nil then
										tile.CanCollide = false
										tile.Transparency = 0.82
									end
								end)
								task.delay(2.2, function()
									if tile.Parent ~= nil then
										tile.CanCollide = true
										tile.Transparency = 0
										tile.Color = Color3.fromRGB(84, 92, 114)
										dropping = false
									end
								end)
							end
						end)
					end
				end
			end
			curZ -= segLen
		end

		if curY < minY then
			minY = curY
		end

		-- Checkpoint platform between segments
		local cpCenterZ = curZ - 4.5
		makePart({
			name = `Checkpoint_{segIdx}`,
			size = Vector3.new(math.max(9.5, effWidth), 1.8, 8.0),
			cframe = CFrame.new(laneX, curY, cpCenterZ),
			color = Color3.fromRGB(58, 86, 118),
			parent = laneFolder,
		})
		makePart({
			name = `CheckpointStrip_{segIdx}`,
			size = Vector3.new(math.max(8.5, effWidth - 1), 0.25, 1.2),
			cframe = CFrame.new(laneX, curY + 1.0, cpCenterZ),
			color = Color3.fromRGB(110, 245, 168),
			material = Enum.Material.Neon,
			canCollide = false,
			parent = laneFolder,
		})

		local cpCf = CFrame.lookAt(
			Vector3.new(laneX, curY + 4.2, cpCenterZ),
			Vector3.new(laneX, curY + 4.2, cpCenterZ - 20)
		)
		table.insert(checkpoints, cpCf)
		table.insert(checkpointZThresholds, cpCenterZ)

		curZ -= 9.5
		local _ = segStartZ
	end

	-- Finish Crown Platform
	local finishCenterZ = curZ - 7.0
	local finishPart = makePart({
		name = "FinishPad",
		size = Vector3.new(14, 2.2, 14),
		cframe = CFrame.new(laneX, curY, finishCenterZ),
		color = Color3.fromRGB(255, 212, 82),
		material = Enum.Material.Neon,
		parent = laneFolder,
	})
	makePart({
		name = "FinishArchLeft",
		size = Vector3.new(1.5, 12, 1.5),
		cframe = CFrame.new(laneX - 6, curY + 7, finishCenterZ),
		color = accent,
		material = Enum.Material.Neon,
		parent = laneFolder,
	})
	makePart({
		name = "FinishArchRight",
		size = Vector3.new(1.5, 12, 1.5),
		cframe = CFrame.new(laneX + 6, curY + 7, finishCenterZ),
		color = accent,
		material = Enum.Material.Neon,
		parent = laneFolder,
	})
	makePart({
		name = "FinishArchTop",
		size = Vector3.new(13.5, 1.8, 1.8),
		cframe = CFrame.new(laneX, curY + 13, finishCenterZ),
		color = Color3.fromRGB(255, 225, 110),
		material = Enum.Material.Neon,
		parent = laneFolder,
	})

	local botModel: Model? = nil
	if isBotLane then
		botModel = createBotRunnerModel(laneFolder, accent, `{laneName}_BotRunner`)
		botModel:PivotTo(startCFrame)
	end

	return {
		laneX = laneX,
		startCFrame = startCFrame,
		startZ = NetProtocol.ARENA_ORIGIN.z - 6,
		finishZ = finishCenterZ + 4.5,
		minY = minY,
		gatePart = gatePart,
		finishPart = finishPart,
		checkpoints = checkpoints,
		checkpointZThresholds = checkpointZThresholds,
		botModel = botModel,
	}
end

function ArenaService.spawnDualLaneArena(
	course: CourseBlueprint,
	attackerLoadout: EffectiveObbyLoadout,
	defenderLoadout: EffectiveObbyLoadout,
	isBotAttacker: boolean,
	isBotDefender: boolean
): ActiveArena
	local old = Workspace:FindFirstChild("ActiveObbyArena")
	if old ~= nil then
		old:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "ActiveObbyArena"
	folder.Parent = Workspace

	local animatedItems: { AnimatedItem } = {}
	local sep = NetProtocol.LANE_HALF_SEPARATION

	local attackerLane = buildSingleLane(
		folder,
		"AttackerLane",
		-sep,
		course,
		attackerLoadout,
		isBotAttacker,
		animatedItems
	)
	local defenderLane = buildSingleLane(
		folder,
		"DefenderLane",
		sep,
		course,
		defenderLoadout,
		isBotDefender,
		animatedItems
	)

	local elapsed = 0.0
	local heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		for _, item in animatedItems do
			if item.part.Parent == nil then
				continue
			end
			if item.kind == "Sweeper" then
				local angle = elapsed * item.speed + item.phaseOffset
				item.part.CFrame = item.origin * CFrame.Angles(0, angle, 0)
			elseif item.kind == "Hammer" then
				local swing = math.sin(elapsed * item.speed + item.phaseOffset) * math.rad(55)
				item.part.CFrame = item.origin
					* CFrame.Angles(0, 0, swing)
					* CFrame.new(0, -10.2, 0)
			elseif item.kind == "PhaseTileA" or item.kind == "PhaseTileB" then
				local cycle = (elapsed * item.speed * 0.65 + item.phaseOffset) % 2.0
				local active = if item.kind == "PhaseTileA" then (cycle < 1.15) else (cycle >= 0.85)
				item.part.CanCollide = active
				item.part.Transparency = if active then 0.05 else 0.84
			end
		end
	end)

	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		heartbeatConn:Disconnect()
		if folder.Parent ~= nil then
			folder:Destroy()
		end
	end

	return {
		folder = folder,
		attackerLane = attackerLane,
		defenderLane = defenderLane,
		cleanup = cleanup,
	}
end

return ArenaService
