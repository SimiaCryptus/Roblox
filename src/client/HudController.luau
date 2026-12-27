--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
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

local MINIMAP_POOL_RADIUS = 3 -- 7x7 pooled lattice grid smoothly clipped inside a 5x5 window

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

	-- 2. Top-Right Smooth-Scrolling 2D Slice Minimap + Rotating Origin (0,0) Arrow
	local mapCard = Instance.new("Frame")
	mapCard.Name = "LatticeMap"
	mapCard.Position = UDim2.new(1, -184, 0, 48)
	mapCard.Size = UDim2.fromOffset(164, 196)
	mapCard.BackgroundColor3 = Color3.fromRGB(16, 20, 30)
	mapCard.BackgroundTransparency = 0.16
	mapCard.BorderSizePixel = 0
	mapCard.Parent = gui
	addCorner(mapCard, 12)
	addStroke(mapCard, Color3.fromRGB(82, 102, 142), 1.5)

	local mapTitle = Instance.new("TextLabel")
	mapTitle.Position = UDim2.fromOffset(0, 5)
	mapTitle.Size = UDim2.new(1, 0, 0, 18)
	mapTitle.BackgroundTransparency = 1
	mapTitle.Font = Enum.Font.GothamBold
	mapTitle.TextSize = 11
	mapTitle.TextColor3 = Color3.fromRGB(166, 186, 218)
	mapTitle.Text = "2D SLICE MAP (+N ↑)"
	mapTitle.Parent = mapCard

	-- Clipped viewport for smooth sub-pixel scrolling
	local mapViewport = Instance.new("Frame")
	mapViewport.Name = "Viewport"
	mapViewport.Position = UDim2.fromOffset(10, 26)
	mapViewport.Size = UDim2.fromOffset(144, 140)
	mapViewport.BackgroundColor3 = Color3.fromRGB(12, 16, 25)
	mapViewport.BackgroundTransparency = 0.25
	mapViewport.BorderSizePixel = 0
	mapViewport.ClipsDescendants = true
	mapViewport.Parent = mapCard
	addCorner(mapViewport, 8)

	local mapCenterX = 72
	local mapCenterY = 70
	local cellStep = 28

	local activeSliceLine = Instance.new("Frame")
	activeSliceLine.Name = "ActiveSliceHighlight"
	activeSliceLine.BackgroundColor3 = Color3.fromRGB(246, 152, 68)
	activeSliceLine.BackgroundTransparency = 0.48
	activeSliceLine.BorderSizePixel = 0
	activeSliceLine.ZIndex = 1
	activeSliceLine.Parent = mapViewport

	type MapNodeWidget = {
		dot: Frame,
		hBar: Frame,
		vBar: Frame,
	}
	local mapGrid: { [string]: MapNodeWidget } = {}

	for dz = -MINIMAP_POOL_RADIUS, MINIMAP_POOL_RADIUS do
		for dx = -MINIMAP_POOL_RADIUS, MINIMAP_POOL_RADIUS do
			local hBar = Instance.new("Frame")
			hBar.Size = UDim2.fromOffset(cellStep, 3)
			hBar.AnchorPoint = Vector2.new(0, 0.5)
			hBar.BackgroundColor3 = Color3.fromRGB(72, 88, 118)
			hBar.BorderSizePixel = 0
			hBar.ZIndex = 2
			hBar.Parent = mapViewport

			local vBar = Instance.new("Frame")
			vBar.Size = UDim2.fromOffset(3, cellStep)
			vBar.AnchorPoint = Vector2.new(0.5, 1)
			vBar.BackgroundColor3 = Color3.fromRGB(72, 88, 118)
			vBar.BorderSizePixel = 0
			vBar.ZIndex = 2
			vBar.Parent = mapViewport

			local dot = Instance.new("Frame")
			dot.Size = UDim2.fromOffset(10, 10)
			dot.AnchorPoint = Vector2.new(0.5, 0.5)
			dot.BackgroundColor3 = Color3.fromRGB(110, 124, 152)
			dot.BorderSizePixel = 0
			dot.ZIndex = 3
			dot.Parent = mapViewport
			addCorner(dot, 5)

			mapGrid[`{dx},{dz}`] = {
				dot = dot,
				hBar = hBar,
				vBar = vBar,
			}
		end
	end

	-- Fixed center Player Marker (the world scrolls smoothly underneath!)
	local playerDot = Instance.new("Frame")
	playerDot.Name = "PlayerMarker"
	playerDot.Position = UDim2.fromOffset(mapCenterX, mapCenterY)
	playerDot.Size = UDim2.fromOffset(12, 12)
	playerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	playerDot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	playerDot.BorderSizePixel = 0
	playerDot.ZIndex = 6
	playerDot.Parent = mapViewport
	addCorner(playerDot, 6)
	addStroke(playerDot, Color3.fromRGB(24, 32, 48), 2)

	-- Rotating Golden Arrow on the Minimap Rim pointing directly back to Origin (0, 0)
	local originArrow = Instance.new("TextLabel")
	originArrow.Name = "OriginArrow"
	originArrow.Size = UDim2.fromOffset(22, 22)
	originArrow.AnchorPoint = Vector2.new(0.5, 0.5)
	originArrow.BackgroundTransparency = 1
	originArrow.Font = Enum.Font.GothamBlack
	originArrow.TextSize = 18
	originArrow.TextColor3 = Color3.fromRGB(255, 220, 68)
	originArrow.TextStrokeTransparency = 0.25
	originArrow.TextStrokeColor3 = Color3.fromRGB(24, 18, 8)
	originArrow.Text = "➤"
	originArrow.ZIndex = 8
	originArrow.Visible = false
	originArrow.Parent = mapViewport

	local originFooter = Instance.new("TextLabel")
	originFooter.Name = "OriginFooter"
	originFooter.Position = UDim2.fromOffset(6, 170)
	originFooter.Size = UDim2.new(1, -12, 0, 20)
	originFooter.BackgroundTransparency = 1
	originFooter.Font = Enum.Font.GothamBold
	originFooter.TextSize = 11
	originFooter.TextColor3 = Color3.fromRGB(255, 222, 108)
	originFooter.Text = "⌂ AT ORIGIN (0, 0)"
	originFooter.Parent = mapCard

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

		-- Process high-priority event toasts
		for _, ev in events do
			if ev.kind == "LandmarkReached" then
				toastTimer = 3.2
				toastTitleText = `★ {ev.detail or "LANDMARK"} REACHED!`
				toastSubText = "TOPOLOGICAL BEACON SYNCHRONIZED (+500 SCORE)"
				toastColor = Color3.fromRGB(98, 246, 255)
			elseif ev.kind == "PlayerRespawned" then
				toastTimer = 3.0
				toastTitleText = `⌂ WARPED TO ORIGIN HUB {ev.detail or "H(0)"}`
				toastSubText = "OUT OF LIVES — RESTORED AT CLOSEST ORIGIN PLANE"
				toastColor = Color3.fromRGB(255, 224, 112)
			elseif ev.kind == "PowerupCollected" then
				toastTimer = 2.4
				local detail = ev.detail or "Powerup"
				if detail == "Fireball" then
					toastTitleText = "🔥 FIREBALLS ACTIVE!"
					toastSubText = "PRESS [F / SHIFT / CLICK] · KEPT UNTIL DAMAGED"
					toastColor = Color3.fromRGB(255, 138, 64)
				elseif detail == "BigSize" then
					toastTitleText = "🍄 BIG SIZE SHIELD!"
					toastSubText = "SMASH BRICKS & ABSORB 1 HIT WITHOUT LOSING BUFFS"
					toastColor = Color3.fromRGB(255, 108, 108)
				elseif detail == "Invincible" then
					toastTitleText = "★ STAR INVINCIBILITY!"
					toastSubText = "DASH STRAIGHT THROUGH ENEMIES FOR COMBO POINTS"
					toastColor = Color3.fromRGB(255, 238, 92)
				elseif detail == "MultiJump" then
					toastTitleText = "🪽 UNLIMITED MULTI-JUMP!"
					toastSubText = "PRESS [SPACE] REPEATEDLY IN MID-AIR · KEPT UNTIL DAMAGED"
					toastColor = Color3.fromRGB(110, 244, 255)
				elseif detail == "SuperSpeed" then
					toastTitleText = "⚡ SUPER SPEED ACTIVE!"
					toastSubText = "TURBO SPRINT & BOOSTED JUMP · KEPT UNTIL DAMAGED"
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
				`⌂ SAFE HUB (LEVEL SELECT) · Origin {arrow} {hubPtr.distanceTiles}t`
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

		-- Update Active Powerups Strip (persistent buffs + timed Starman)
		local pw = p.powerups
		local activeTags: { string } = {}
		if pw.isBig then
			table.insert(activeTags, "🍄 BIG")
		end
		if pw.hasFireball then
			table.insert(activeTags, "🔥 FIRE [F]")
		end
		if pw.hasMultiJump then
			table.insert(activeTags, "🪽 MULTI-JUMP")
		end
		if pw.hasSuperSpeed then
			table.insert(activeTags, "⚡ SPEED")
		end
		if pw.invincibleTimer > 0 then
			table.insert(activeTags, string.format("★ STAR %ds", math.ceil(pw.invincibleTimer)))
		end
		if #activeTags > 0 then
			powerupBar.Visible = true
			powerupBar.Text = table.concat(activeTags, " · ")
		else
			powerupBar.Visible = false
		end

		-- Update Smooth-Scrolling 2D Slice Minimap
		local fracIx = grid3.x / Config.LATTICE_SPACING
		local fracIz = grid3.z / Config.LATTICE_SPACING
		local baseIx = math.floor(fracIx + 0.5)
		local baseIz = math.floor(fracIz + 0.5)
		local subX = fracIx - baseIx
		local subZ = fracIz - baseIz

		if p.sliceId.axis == "X" then
			activeSliceLine.Position = UDim2.fromOffset(0, mapCenterY - 3)
			activeSliceLine.Size = UDim2.fromOffset(144, 6)
			activeSliceLine.BackgroundColor3 = if inOriginHub
				then Color3.fromRGB(246, 204, 72)
				else Color3.fromRGB(242, 134, 64)
		else
			activeSliceLine.Position = UDim2.fromOffset(mapCenterX - 3, 0)
			activeSliceLine.Size = UDim2.fromOffset(6, 140)
			activeSliceLine.BackgroundColor3 = if inOriginHub
				then Color3.fromRGB(246, 204, 72)
				else Color3.fromRGB(72, 178, 246)
		end

		for dz = -MINIMAP_POOL_RADIUS, MINIMAP_POOL_RADIUS do
			for dx = -MINIMAP_POOL_RADIUS, MINIMAP_POOL_RADIUS do
				local ix = baseIx + dx
				local iz = baseIz + dz
				local widget = mapGrid[`{dx},{dz}`]
				local spec = IntersectionRules.getAt(sim.worldSeed, ix, iz)
				local iKey = Coordinates.intersectionKey(ix, iz)

				local px = mapCenterX + (dx - subX) * cellStep
				local py = mapCenterY - (dz - subZ) * cellStep

				widget.dot.Position = UDim2.fromOffset(px, py)
				widget.hBar.Position = UDim2.fromOffset(px, py)
				widget.vBar.Position = UDim2.fromOffset(px, py)

				if ix == 0 and iz == 0 then
					widget.dot.BackgroundTransparency = 0
					widget.dot.BackgroundColor3 = Color3.fromRGB(255, 224, 76)
					widget.dot.Size = UDim2.fromOffset(13, 13)
				else
					widget.dot.Size = UDim2.fromOffset(10, 10)
					if not spec.exists then
						widget.dot.BackgroundTransparency = 0.84
						widget.dot.BackgroundColor3 = Color3.fromRGB(58, 66, 84)
					elseif ix == 0 or iz == 0 then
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
				end

				local isBarrierH = IntersectionRules.isBarrierSpan(sim.worldSeed, "X", iz, ix)
				widget.hBar.BackgroundColor3 = if isBarrierH
					then Color3.fromRGB(238, 64, 82)
					elseif iz == 0 then Color3.fromRGB(218, 172, 62)
					else Color3.fromRGB(76, 94, 126)

				local isBarrierV = IntersectionRules.isBarrierSpan(sim.worldSeed, "Z", ix, iz)
				widget.vBar.BackgroundColor3 = if isBarrierV
					then Color3.fromRGB(238, 64, 82)
					elseif ix == 0 then Color3.fromRGB(218, 172, 62)
					else Color3.fromRGB(76, 94, 126)
			end
		end

		-- Rotating Golden Arrow back to Origin (0, 0)
		local distToOrigin = math.sqrt(grid3.x * grid3.x + grid3.z * grid3.z)
		if distToOrigin > 2.5 then
			local angleRad = math.atan2(grid3.z, -grid3.x)
			local rimRadius = 56
			originArrow.Visible = true
			originArrow.Position = UDim2.fromOffset(
				mapCenterX + math.cos(angleRad) * rimRadius,
				mapCenterY + math.sin(angleRad) * rimRadius
			)
			originArrow.Rotation = math.deg(angleRad)
			originFooter.Text =
				string.format("➤ ORIGIN (0,0): %d TILES", math.floor(distToOrigin + 0.5))
		else
			originArrow.Visible = false
			originFooter.Text = "⌂ AT ORIGIN PLAZA (0, 0)"
		end

		-- Update Flag Prompt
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
