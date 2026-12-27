--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Coordinates = require(ReplicatedStorage.Shared.math.Coordinates)
local IntersectionRules = require(ReplicatedStorage.Shared.world.IntersectionRules)
local TransitionController = require(script.Parent.TransitionController)
local Types = require(ReplicatedStorage.Shared.Types)
local WorldSimulation = require(ReplicatedStorage.Shared.sim.WorldSimulation)

type SimEvent = Types.SimEvent
type TransitionBannerInfo = TransitionController.TransitionBannerInfo
type WorldSim = WorldSimulation.WorldSim

export type HudInstance = {
	update: (
		self: HudInstance,
		sim: WorldSim,
		banner: TransitionBannerInfo,
		events: { SimEvent },
		dt: number
	) -> (),
	destroy: (self: HudInstance) -> (),
}

local HudController = {}

local MINIMAP_RADIUS = 2 -- 5x5 lattice grid around player

local function addCorner(parent: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = 0.25
	s.Parent = parent
end

function HudController.new(): HudInstance
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("OrthogonalHud")
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "OrthogonalHud"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	-- 1. Top-Left Slice & Player Stats Card
	local statusCard = Instance.new("Frame")
	statusCard.Name = "StatusCard"
	statusCard.Position = UDim2.fromOffset(20, 48)
	statusCard.Size = UDim2.fromOffset(324, 144)
	statusCard.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
	statusCard.BackgroundTransparency = 0.18
	statusCard.BorderSizePixel = 0
	statusCard.Parent = gui
	addCorner(statusCard, 12)
	addStroke(statusCard, Color3.fromRGB(82, 102, 142), 1.5)

	local sliceBadge = Instance.new("TextLabel")
	sliceBadge.Position = UDim2.fromOffset(14, 10)
	sliceBadge.Size = UDim2.fromOffset(296, 28)
	sliceBadge.BackgroundColor3 = Color3.fromRGB(196, 102, 54)
	sliceBadge.BorderSizePixel = 0
	sliceBadge.Font = Enum.Font.GothamBlack
	sliceBadge.TextSize = 14
	sliceBadge.TextColor3 = Color3.new(1, 1, 1)
	sliceBadge.Text = "SLICE H(0)  ·  EAST / WEST"
	sliceBadge.Parent = statusCard
	addCorner(sliceBadge, 7)

	local coordsLabel = Instance.new("TextLabel")
	coordsLabel.Position = UDim2.fromOffset(14, 44)
	coordsLabel.Size = UDim2.fromOffset(296, 20)
	coordsLabel.BackgroundTransparency = 1
	coordsLabel.Font = Enum.Font.Code
	coordsLabel.TextSize = 14
	coordsLabel.TextXAlignment = Enum.TextXAlignment.Left
	coordsLabel.TextColor3 = Color3.fromRGB(192, 208, 234)
	coordsLabel.Text = "GRID (X: +0, Z: +0)  ALT: 4"
	coordsLabel.Parent = statusCard

	local statsRow = Instance.new("TextLabel")
	statsRow.Position = UDim2.fromOffset(14, 68)
	statsRow.Size = UDim2.fromOffset(296, 26)
	statsRow.BackgroundTransparency = 1
	statsRow.Font = Enum.Font.GothamBold
	statsRow.TextSize = 15
	statsRow.TextXAlignment = Enum.TextXAlignment.Left
	statsRow.TextColor3 = Color3.fromRGB(255, 238, 172)
	statsRow.Text = "♥♥♥   ● 00   ★ 0   000000"
	statsRow.Parent = statusCard

	local hubPointerBadge = Instance.new("TextLabel")
	hubPointerBadge.Name = "HubPointer"
	hubPointerBadge.Position = UDim2.fromOffset(14, 102)
	hubPointerBadge.Size = UDim2.fromOffset(296, 30)
	hubPointerBadge.BackgroundColor3 = Color3.fromRGB(36, 74, 62)
	hubPointerBadge.BorderSizePixel = 0
	hubPointerBadge.Font = Enum.Font.GothamBold
	hubPointerBadge.TextSize = 13
	hubPointerBadge.TextColor3 = Color3.fromRGB(224, 255, 234)
	hubPointerBadge.Text = "⌂ ORIGIN HUB · SAFE ZONE"
	hubPointerBadge.Parent = statusCard
	addCorner(hubPointerBadge, 7)

	-- Active Powerups Pill Strip directly below StatusCard
	local powerupBar = Instance.new("TextLabel")
	powerupBar.Name = "PowerupBar"
	powerupBar.Position = UDim2.fromOffset(20, 200)
	powerupBar.Size = UDim2.fromOffset(324, 30)
	powerupBar.BackgroundColor3 = Color3.fromRGB(22, 26, 42)
	powerupBar.BackgroundTransparency = 0.16
	powerupBar.BorderSizePixel = 0
	powerupBar.Font = Enum.Font.GothamBold
	powerupBar.TextSize = 12
	powerupBar.TextColor3 = Color3.fromRGB(255, 234, 152)
	powerupBar.Text = ""
	powerupBar.Visible = false
	powerupBar.Parent = gui
	addCorner(powerupBar, 8)
	addStroke(powerupBar, Color3.fromRGB(255, 198, 72), 1.4)

	-- 2. Top-Right 5x5 Topological Lattice Minimap
	local mapCard = Instance.new("Frame")
	mapCard.Name = "LatticeMap"
	mapCard.Position = UDim2.new(1, -176, 0, 48)
	mapCard.Size = UDim2.fromOffset(156, 172)
	mapCard.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
	mapCard.BackgroundTransparency = 0.18
	mapCard.BorderSizePixel = 0
	mapCard.Parent = gui
	addCorner(mapCard, 12)
	addStroke(mapCard, Color3.fromRGB(82, 102, 142), 1.5)

	local mapTitle = Instance.new("TextLabel")
	mapTitle.Position = UDim2.fromOffset(0, 6)
	mapTitle.Size = UDim2.new(1, 0, 0, 18)
	mapTitle.BackgroundTransparency = 1
	mapTitle.Font = Enum.Font.GothamBold
	mapTitle.TextSize = 11
	mapTitle.TextColor3 = Color3.fromRGB(166, 186, 218)
	mapTitle.Text = "2D SLICE TOPOLOGY (+N ↑)"
	mapTitle.Parent = mapCard

	local activeSliceLine = Instance.new("Frame")
	activeSliceLine.Name = "ActiveSliceHighlight"
	activeSliceLine.BackgroundColor3 = Color3.fromRGB(246, 152, 68)
	activeSliceLine.BackgroundTransparency = 0.45
	activeSliceLine.BorderSizePixel = 0
	activeSliceLine.Parent = mapCard
	addCorner(activeSliceLine, 3)

	type MapNodeWidget = {
		dot: Frame,
		hBar: Frame,
		vBar: Frame,
	}
	local mapGrid: { [string]: MapNodeWidget } = {}
	local gridOriginX = 24
	local gridOriginY = 36
	local cellStep = 27

	for dz = -MINIMAP_RADIUS, MINIMAP_RADIUS do
		for dx = -MINIMAP_RADIUS, MINIMAP_RADIUS do
			-- Screen Y increases downward, so +Z (North) is placed toward top (-dz)
			local px = gridOriginX + (dx + MINIMAP_RADIUS) * cellStep
			local py = gridOriginY + (MINIMAP_RADIUS - dz) * cellStep

			local hBar = Instance.new("Frame")
			hBar.Position = UDim2.fromOffset(px + 5, py + 2)
			hBar.Size = UDim2.fromOffset(cellStep - 4, 3)
			hBar.BackgroundColor3 = Color3.fromRGB(72, 88, 118)
			hBar.BorderSizePixel = 0
			hBar.Visible = (dx < MINIMAP_RADIUS)
			hBar.Parent = mapCard

			local vBar = Instance.new("Frame")
			vBar.Position = UDim2.fromOffset(px + 2, py - cellStep + 7)
			vBar.Size = UDim2.fromOffset(3, cellStep - 4)
			vBar.BackgroundColor3 = Color3.fromRGB(72, 88, 118)
			vBar.BorderSizePixel = 0
			vBar.Visible = (dz < MINIMAP_RADIUS)
			vBar.Parent = mapCard

			local dot = Instance.new("Frame")
			dot.Position = UDim2.fromOffset(px - 3, py - 3)
			dot.Size = UDim2.fromOffset(12, 12)
			dot.BackgroundColor3 = Color3.fromRGB(110, 124, 152)
			dot.BorderSizePixel = 0
			dot.Parent = mapCard
			addCorner(dot, 6)

			mapGrid[`{dx},{dz}`] = {
				dot = dot,
				hBar = hBar,
				vBar = vBar,
			}
		end
	end

	-- 3. Bottom-Center Flag Interaction Prompt
	local promptFrame = Instance.new("Frame")
	promptFrame.Position = UDim2.new(0.5, -210, 1, -88)
	promptFrame.Size = UDim2.fromOffset(420, 48)
	promptFrame.BackgroundColor3 = Color3.fromRGB(16, 22, 36)
	promptFrame.BackgroundTransparency = 0.14
	promptFrame.BorderSizePixel = 0
	promptFrame.Visible = false
	promptFrame.Parent = gui
	addCorner(promptFrame, 24)
	addStroke(promptFrame, Color3.fromRGB(110, 214, 255), 2)

	local promptLabel = Instance.new("TextLabel")
	promptLabel.Size = UDim2.fromScale(1, 1)
	promptLabel.BackgroundTransparency = 1
	promptLabel.Font = Enum.Font.GothamBold
	promptLabel.TextSize = 15
	promptLabel.TextColor3 = Color3.fromRGB(235, 248, 255)
	promptLabel.Text = "[W / ↑] Switch Orthogonal Slice"
	promptLabel.Parent = promptFrame

	-- 4. Top-Center Cinematic / Event Banner Toast
	local bannerFrame = Instance.new("Frame")
	bannerFrame.Position = UDim2.new(0.5, -220, 0, 52)
	bannerFrame.Size = UDim2.fromOffset(440, 58)
	bannerFrame.BackgroundColor3 = Color3.fromRGB(18, 24, 38)
	bannerFrame.BackgroundTransparency = 0.15
	bannerFrame.BorderSizePixel = 0
	bannerFrame.Visible = false
	bannerFrame.Parent = gui
	addCorner(bannerFrame, 12)
	addStroke(bannerFrame, Color3.fromRGB(255, 206, 84), 1.8)

	local bannerTitle = Instance.new("TextLabel")
	bannerTitle.Position = UDim2.fromOffset(12, 6)
	bannerTitle.Size = UDim2.new(1, -24, 0, 26)
	bannerTitle.BackgroundTransparency = 1
	bannerTitle.Font = Enum.Font.GothamBlack
	bannerTitle.TextSize = 18
	bannerTitle.TextColor3 = Color3.fromRGB(255, 228, 122)
	bannerTitle.Text = ""
	bannerTitle.Parent = bannerFrame

	local bannerSub = Instance.new("TextLabel")
	bannerSub.Position = UDim2.fromOffset(12, 32)
	bannerSub.Size = UDim2.new(1, -24, 0, 18)
	bannerSub.BackgroundTransparency = 1
	bannerSub.Font = Enum.Font.GothamBold
	bannerSub.TextSize = 12
	bannerSub.TextColor3 = Color3.fromRGB(188, 214, 245)
	bannerSub.Text = ""
	bannerSub.Parent = bannerFrame

	local toastTimer = 0
	local toastTitleText = ""
	local toastSubText = ""
	local toastColor = Color3.fromRGB(255, 228, 122)

	local hud = {} :: any

	function hud.update(
		_self: HudInstance,
		sim: WorldSim,
		banner: TransitionBannerInfo,
		events: { SimEvent },
		dt: number
	)
		local p = sim.player

		-- Process high-priority event toasts (Landmark discoveries & Hunter ambushes!)
		for _, ev in events do
			if ev.kind == "LandmarkReached" then
				toastTimer = 3.2
				toastTitleText = `★ {ev.detail or "LANDMARK"} REACHED!`
				toastSubText = "TOPOLOGICAL BEACON SYNCHRONIZED (+500 SCORE)"
				toastColor = Color3.fromRGB(98, 246, 255)
			elseif ev.kind == "PowerupCollected" then
				toastTimer = 2.4
				local detail = ev.detail or "Powerup"
				if detail == "Fireball" then
					toastTitleText = "🔥 FIREBALLS ACTIVE!"
					toastSubText = "PRESS [F / SHIFT / CLICK] TO THROW BOUNCING FIREBALLS"
					toastColor = Color3.fromRGB(255, 138, 64)
				elseif detail == "BigSize" then
					toastTitleText = "🍄 BIG SIZE ACTIVE!"
					toastSubText = "SMASH BRICKS FROM BELOW & ABSORB 1 EXTRA HIT"
					toastColor = Color3.fromRGB(255, 108, 108)
				elseif detail == "Invincible" then
					toastTitleText = "★ STAR INVINCIBILITY!"
					toastSubText = "DASH STRAIGHT THROUGH ENEMIES FOR COMBO POINTS"
					toastColor = Color3.fromRGB(255, 238, 92)
				elseif detail == "MultiJump" then
					toastTitleText = "🪽 UNLIMITED MULTI-JUMP!"
					toastSubText = "PRESS [SPACE] REPEATEDLY IN MID-AIR TO FLY"
					toastColor = Color3.fromRGB(110, 244, 255)
				elseif detail == "SuperSpeed" then
					toastTitleText = "⚡ SUPER SPEED ACTIVE!"
					toastSubText = "TURBO SPRINT & BOOSTED JUMP MOMENTUM"
					toastColor = Color3.fromRGB(255, 242, 102)
				end
			elseif ev.kind == "PowerupDropped" then
				toastTimer = 1.6
				toastTitleText = "✦ POWERUP DROPPED!"
				toastSubText = `INTERDIMENSIONAL REWARD: {string.upper(ev.detail or "BONUS")}`
				toastColor = Color3.fromRGB(142, 248, 255)
			elseif
				ev.kind == "EnemyEmerging" and Coordinates.slicesEqual(ev.sliceId, p.sliceId)
			then
				if ev.detail == "Hunter" or ev.detail == "Wanderer" then
					toastTimer = 1.6
					toastTitleText =
						`⚠ {string.upper(ev.detail or "ENTITY")} CROSSING INTO SLICE!`
					toastSubText = "INTERSECTION FLAG TELEGRAPH ACTIVE"
					toastColor = Color3.fromRGB(255, 92, 108)
				end
			end
		end
		if toastTimer > 0 then
			toastTimer = math.max(0, toastTimer - dt)
		end

		-- Update Top-Left Status Card & Origin Hub Pointer
		local sliceName = Coordinates.sliceDisplayName(p.sliceId)
		local inOriginHub = Coordinates.isOriginHubSlice(p.sliceId)
		if inOriginHub then
			local axisLabel = if p.sliceId.axis == "X" then "EAST / WEST" else "NORTH / SOUTH"
			sliceBadge.Text = `⌂ HUB {sliceName}  ·  {axisLabel} PROMENADE`
			sliceBadge.BackgroundColor3 = Color3.fromRGB(184, 138, 38)
		elseif p.sliceId.axis == "X" then
			sliceBadge.Text = `SLICE {sliceName}  ·  EAST / WEST`
			sliceBadge.BackgroundColor3 = Color3.fromRGB(192, 98, 52)
		else
			sliceBadge.Text = `SLICE {sliceName}  ·  NORTH / SOUTH`
			sliceBadge.BackgroundColor3 = Color3.fromRGB(52, 122, 184)
		end

		local hubPtr = Coordinates.getHubPointer(p.sliceId, p.s, p.cameraFacing)
		if hubPtr.atOriginPlaza then
			hubPointerBadge.Text = "⌂ ORIGIN PLAZA (0, 0)  ·  SOCIAL HUB"
			hubPointerBadge.BackgroundColor3 = Color3.fromRGB(44, 112, 78)
			hubPointerBadge.TextColor3 = Color3.fromRGB(235, 255, 240)
		elseif hubPtr.inHub then
			local arrow = if hubPtr.screenDir < 0
				then "◀"
				elseif hubPtr.screenDir > 0 then "▶"
				else "●"
			hubPointerBadge.Text =
				`⌂ SAFE HUB (LEVEL SELECT) · Plaza {arrow} {hubPtr.distanceTiles}t`
			hubPointerBadge.BackgroundColor3 = Color3.fromRGB(44, 102, 74)
			hubPointerBadge.TextColor3 = Color3.fromRGB(232, 255, 238)
		else
			if hubPtr.worldDirS == 0 then
				hubPointerBadge.Text =
					`⌂ AT {string.upper(hubPtr.targetHubName)} GATE  ([W / ↑] ENTER)`
				hubPointerBadge.BackgroundColor3 = Color3.fromRGB(164, 122, 34)
				hubPointerBadge.TextColor3 = Color3.fromRGB(255, 248, 214)
			else
				local arrow = if hubPtr.screenDir < 0 then "◀" else "▶"
				hubPointerBadge.Text =
					`⌂ {string.upper(hubPtr.targetHubName)} POINTER:  {arrow} {hubPtr.distanceTiles} TILES`
				hubPointerBadge.BackgroundColor3 = Color3.fromRGB(46, 62, 98)
				hubPointerBadge.TextColor3 = Color3.fromRGB(255, 232, 148)
			end
		end

		local grid3 = Coordinates.toGrid3D(p.sliceId, p.s, p.y)
		coordsLabel.Text = string.format(
			"GRID (X: %+d, Z: %+d)   ALT: %.1f",
			math.floor(grid3.x + 0.5),
			math.floor(grid3.z + 0.5),
			grid3.y
		)

		local hearts = string.rep("♥", math.max(0, p.health))
			.. string.rep("♡", math.max(0, p.maxHealth - p.health))
		local landmarkCount = 0
		for _ in p.reachedLandmarks do
			landmarkCount += 1
		end
		statsRow.Text =
			string.format("%s   ● %02d   ★ %d   %06d", hearts, p.coins, landmarkCount, p.score)

		-- Update Active Powerups Strip
		local pw = p.powerups
		local activeTags: { string } = {}
		if pw.isBig then
			table.insert(activeTags, "🍄 BIG")
		end
		if pw.fireballTimer > 0 then
			table.insert(
				activeTags,
				string.format("🔥 FIRE %ds [F]", math.ceil(pw.fireballTimer))
			)
		end
		if pw.invincibleTimer > 0 then
			table.insert(activeTags, string.format("★ STAR %ds", math.ceil(pw.invincibleTimer)))
		end
		if pw.multiJumpTimer > 0 then
			table.insert(activeTags, string.format("🪽 FLY %ds", math.ceil(pw.multiJumpTimer)))
		end
		if pw.superSpeedTimer > 0 then
			table.insert(activeTags, string.format("⚡ SPD %ds", math.ceil(pw.superSpeedTimer)))
		end
		if #activeTags > 0 then
			powerupBar.Visible = true
			powerupBar.Text = table.concat(activeTags, "  ·  ")
		else
			powerupBar.Visible = false
		end

		-- Update Top-Right 5x5 Topological Lattice Minimap
		local centerIx = if p.sliceId.axis == "X"
			then Coordinates.tileToNearestLattice(p.s)
			else Coordinates.tileToNearestLattice(p.sliceId.index)
		local centerIz = if p.sliceId.axis == "Z"
			then Coordinates.tileToNearestLattice(p.s)
			else Coordinates.tileToNearestLattice(p.sliceId.index)

		if p.sliceId.axis == "X" then
			local midY = gridOriginY + MINIMAP_RADIUS * cellStep
			activeSliceLine.Position = UDim2.fromOffset(gridOriginX - 8, midY)
			activeSliceLine.Size = UDim2.fromOffset(cellStep * (MINIMAP_RADIUS * 2) + 22, 6)
			activeSliceLine.BackgroundColor3 = Color3.fromRGB(242, 134, 64)
		else
			local midX = gridOriginX + MINIMAP_RADIUS * cellStep
			activeSliceLine.Position = UDim2.fromOffset(midX, gridOriginY - 8)
			activeSliceLine.Size = UDim2.fromOffset(6, cellStep * (MINIMAP_RADIUS * 2) + 22)
			activeSliceLine.BackgroundColor3 = Color3.fromRGB(72, 178, 246)
		end

		for dz = -MINIMAP_RADIUS, MINIMAP_RADIUS do
			for dx = -MINIMAP_RADIUS, MINIMAP_RADIUS do
				local ix = centerIx + dx
				local iz = centerIz + dz
				local widget = mapGrid[`{dx},{dz}`]
				local spec = IntersectionRules.getAt(sim.worldSeed, ix, iz)
				local iKey = Coordinates.intersectionKey(ix, iz)

				if dx == 0 and dz == 0 then
					widget.dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
					widget.dot.BackgroundTransparency = 0
				elseif ix == 0 and iz == 0 then
					widget.dot.BackgroundTransparency = 0
					widget.dot.BackgroundColor3 = Color3.fromRGB(255, 214, 72)
				elseif not spec.exists then
					widget.dot.BackgroundTransparency = 0.82
					widget.dot.BackgroundColor3 = Color3.fromRGB(58, 66, 84)
				elseif ix == 0 or iz == 0 then
					-- Origin Hub level-selection gates highlighted in warm gold
					widget.dot.BackgroundTransparency = 0
					widget.dot.BackgroundColor3 = Color3.fromRGB(242, 192, 78)
				elseif spec.isLandmark then
					widget.dot.BackgroundTransparency = 0
					widget.dot.BackgroundColor3 = if p.reachedLandmarks[iKey]
						then Color3.fromRGB(72, 248, 255)
						else Color3.fromRGB(255, 214, 64)
				elseif p.visitedIntersections[iKey] then
					widget.dot.BackgroundTransparency = 0
					widget.dot.BackgroundColor3 = Color3.fromRGB(162, 224, 148)
				else
					widget.dot.BackgroundTransparency = 0.25
					widget.dot.BackgroundColor3 = Color3.fromRGB(122, 138, 172)
				end

				if dx < MINIMAP_RADIUS then
					local isBarrierH = IntersectionRules.isBarrierSpan(sim.worldSeed, "X", iz, ix)
					widget.hBar.BackgroundColor3 = if isBarrierH
						then Color3.fromRGB(238, 64, 82)
						elseif iz == 0 then Color3.fromRGB(218, 172, 62)
						else Color3.fromRGB(76, 94, 126)
				end
				if dz < MINIMAP_RADIUS then
					local isBarrierV = IntersectionRules.isBarrierSpan(sim.worldSeed, "Z", ix, iz)
					widget.vBar.BackgroundColor3 = if isBarrierV
						then Color3.fromRGB(238, 64, 82)
						elseif ix == 0 then Color3.fromRGB(218, 172, 62)
						else Color3.fromRGB(76, 94, 126)
				end
			end
		end

		-- Update Flag Prompt (with Level Selection & Hub Sanctuary labels!)
		if p.mode == "Play2D" and p.overlappingFlag ~= nil then
			local destSlice, _ = Coordinates.switchAtIntersection(
				p.sliceId,
				p.overlappingFlag.gx,
				p.overlappingFlag.gz
			)
			local destName = Coordinates.sliceDisplayName(destSlice)
			if Coordinates.isOriginHubSlice(destSlice) then
				promptLabel.Text =
					`[W / ↑] Return to Origin Hub {destName} (Safe Zone)   ·   [Q / E] Orbit`
			elseif
				Coordinates.isOriginHubSlice(p.sliceId)
				and p.overlappingFlag.hubGateLabel ~= nil
				and not (p.overlappingFlag.ix == 0 and p.overlappingFlag.iz == 0)
			then
				promptLabel.Text = `[W / ↑] Enter {p.overlappingFlag.hubGateLabel}`
			else
				promptLabel.Text =
					`[W / ↑] Rotate into {destName}    ·    [Q / E] Orbit Left / Right`
			end
			promptFrame.Visible = true
		else
			promptFrame.Visible = false
		end

		-- Update Banner (Transition takes precedence, then Event Toast)
		if banner.active then
			bannerFrame.Visible = true
			bannerTitle.Text = banner.title
			bannerTitle.TextColor3 = Color3.fromRGB(255, 228, 122)
			bannerSub.Text = banner.subtitle
		elseif toastTimer > 0 then
			bannerFrame.Visible = true
			bannerTitle.Text = toastTitleText
			bannerTitle.TextColor3 = toastColor
			bannerSub.Text = toastSubText
		else
			bannerFrame.Visible = false
		end
	end

	function hud.destroy(_self: HudInstance)
		gui:Destroy()
	end

	return hud :: HudInstance
end

return HudController
