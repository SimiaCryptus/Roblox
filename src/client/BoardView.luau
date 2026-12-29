--!strict

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)

type Color = Types.Color
type Piece = Types.Piece
type PieceType = Types.PieceType
type Move = Types.Move
type AssistantSuggestion = Types.AssistantSuggestion

export type ArrowSpec = {
	from: number,
	to: number,
	color: Color3,
}

local BoardView = {}

local PIECE_SYMBOL: { [PieceType]: string } = {
	Pawn = "P",
	Knight = "N",
	Bishop = "B",
	Rook = "R",
	Queen = "Q",
	King = "K",
}

local function makeSubPart(
	parent: Instance,
	name: string,
	size: Vector3,
	offset: Vector3,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	if shape ~= nil then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("OffsetX", offset.X)
	p:SetAttribute("OffsetY", offset.Y)
	p:SetAttribute("OffsetZ", offset.Z)
	p.Parent = parent
	return p
end

local function positionPieceModel(model: Model, worldBase: Vector3)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			local ox = (child:GetAttribute("OffsetX") :: number?) or 0
			local oy = (child:GetAttribute("OffsetY") :: number?) or 0
			local oz = (child:GetAttribute("OffsetZ") :: number?) or 0
			child.CFrame = CFrame.new(worldBase + Vector3.new(ox, oy, oz))
		end
	end
end

local function tweenPieceModel(model: Model, targetBase: Vector3)
	local info = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			local ox = (child:GetAttribute("OffsetX") :: number?) or 0
			local oy = (child:GetAttribute("OffsetY") :: number?) or 0
			local oz = (child:GetAttribute("OffsetZ") :: number?) or 0
			TweenService:Create(child, info, {
				CFrame = CFrame.new(targetBase + Vector3.new(ox, oy, oz)),
			}):Play()
		end
	end
end

local function createSculptedPieceModel(piece: Piece, square: number, parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = `Piece_{piece.id}_{piece.pieceType}`
	model:SetAttribute("PieceId", piece.id)
	model:SetAttribute("SquareIndex", square)

	local bodyColor = if piece.color == "White"
		then Color3.fromRGB(242, 238, 226)
		else Color3.fromRGB(36, 40, 54)
	local trimColor = if piece.color == "White"
		then Color3.fromRGB(218, 174, 78)
		else Color3.fromRGB(214, 92, 98)

	-- Pedestal base
	local base = makeSubPart(
		model,
		"Base",
		Vector3.new(2.9, 0.55, 2.9),
		Vector3.new(0, 0.28, 0),
		bodyColor,
		Enum.Material.Marble,
		nil
	)

	makeSubPart(
		model,
		"TrimRing",
		Vector3.new(2.4, 0.24, 2.4),
		Vector3.new(0, 0.68, 0),
		trimColor,
		Enum.Material.Metal,
		nil
	)

	local pt = piece.pieceType
	local badgeHeight = 4.2
	if pt == "Pawn" then
		badgeHeight = 3.5
		makeSubPart(
			model,
			"Column",
			Vector3.new(1.4, 1.3, 1.4),
			Vector3.new(0, 1.4, 0),
			bodyColor,
			Enum.Material.Marble,
			nil
		)
		makeSubPart(
			model,
			"Head",
			Vector3.new(1.5, 1.5, 1.5),
			Vector3.new(0, 2.45, 0),
			bodyColor,
			Enum.Material.Marble,
			Enum.PartType.Ball
		)
	elseif pt == "Rook" then
		badgeHeight = 4.1
		makeSubPart(
			model,
			"Tower",
			Vector3.new(2.0, 2.0, 2.0),
			Vector3.new(0, 1.8, 0),
			bodyColor,
			Enum.Material.Marble,
			nil
		)
		makeSubPart(
			model,
			"Crown",
			Vector3.new(2.5, 0.65, 2.5),
			Vector3.new(0, 3.05, 0),
			trimColor,
			Enum.Material.Metal,
			nil
		)
	elseif pt == "Knight" then
		badgeHeight = 4.2
		makeSubPart(
			model,
			"Neck",
			Vector3.new(1.5, 2.0, 1.9),
			Vector3.new(0, 1.8, 0),
			bodyColor,
			Enum.Material.Marble,
			nil
		)
		local snoutZ = if piece.color == "White" then -0.5 else 0.5
		makeSubPart(
			model,
			"Snout",
			Vector3.new(1.3, 1.0, 2.0),
			Vector3.new(0, 2.95, snoutZ),
			bodyColor,
			Enum.Material.Marble,
			nil
		)
		makeSubPart(
			model,
			"Mane",
			Vector3.new(0.55, 1.8, 0.7),
			Vector3.new(0, 2.55, -snoutZ * 0.85),
			trimColor,
			Enum.Material.Metal,
			nil
		)
	elseif pt == "Bishop" then
		badgeHeight = 4.4
		makeSubPart(
			model,
			"Body",
			Vector3.new(1.55, 2.1, 1.55),
			Vector3.new(0, 1.85, 0),
			bodyColor,
			Enum.Material.Marble,
			nil
		)
		makeSubPart(
			model,
			"Miter",
			Vector3.new(1.65, 1.65, 1.65),
			Vector3.new(0, 3.15, 0),
			bodyColor,
			Enum.Material.Marble,
			Enum.PartType.Ball
		)
		makeSubPart(
			model,
			"Orb",
			Vector3.new(0.6, 0.6, 0.6),
			Vector3.new(0, 4.05, 0),
			trimColor,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
	elseif pt == "Queen" then
		badgeHeight = 4.8
		makeSubPart(
			model,
			"Gown",
			Vector3.new(1.75, 2.6, 1.75),
			Vector3.new(0, 2.1, 0),
			bodyColor,
			Enum.Material.Marble,
			nil
		)
		makeSubPart(
			model,
			"Coronet",
			Vector3.new(2.2, 0.55, 2.2),
			Vector3.new(0, 3.6, 0),
			trimColor,
			Enum.Material.Metal,
			nil
		)
		makeSubPart(
			model,
			"CrownJewel",
			Vector3.new(0.95, 0.95, 0.95),
			Vector3.new(0, 4.15, 0),
			Color3.fromRGB(255, 222, 98),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
	elseif pt == "King" then
		badgeHeight = 5.1
		makeSubPart(
			model,
			"Robe",
			Vector3.new(1.9, 2.8, 1.9),
			Vector3.new(0, 2.2, 0),
			bodyColor,
			Enum.Material.Marble,
			nil
		)
		makeSubPart(
			model,
			"CrownBand",
			Vector3.new(2.3, 0.55, 2.3),
			Vector3.new(0, 3.75, 0),
			trimColor,
			Enum.Material.Metal,
			nil
		)
		makeSubPart(
			model,
			"CrossV",
			Vector3.new(0.45, 1.25, 0.45),
			Vector3.new(0, 4.55, 0),
			Color3.fromRGB(255, 224, 108),
			Enum.Material.Neon,
			nil
		)
		makeSubPart(
			model,
			"CrossH",
			Vector3.new(1.1, 0.42, 0.45),
			Vector3.new(0, 4.62, 0),
			Color3.fromRGB(255, 224, 108),
			Enum.Material.Neon,
			nil
		)
	end

	-- Floating class & fatigue badge
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PieceBadge"
	billboard.Size = UDim2.fromOffset(48, 20)
	billboard.StudsOffset = Vector3.new(0, badgeHeight, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 120
	billboard.Adornee = base
	billboard.Parent = model

	local label = Instance.new("TextLabel")
	label.Name = "BadgeText"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.25
	label.BackgroundColor3 = if piece.color == "White"
		then Color3.fromRGB(240, 236, 222)
		else Color3.fromRGB(28, 32, 46)
	label.TextColor3 = if piece.color == "White"
		then Color3.fromRGB(24, 28, 38)
		else Color3.fromRGB(245, 242, 230)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.Text = PIECE_SYMBOL[piece.pieceType]
	label.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = label

	model.PrimaryPart = base
	model.Parent = parent
	return model
end

function BoardView.new(onSquareClicked: (square: number) -> ())
	local piecesFolder = Instance.new("Folder")
	piecesFolder.Name = "ClientChessPieces"
	piecesFolder.Parent = Workspace

	local overlaysFolder = Instance.new("Folder")
	overlaysFolder.Name = "ClientBoardOverlays"
	overlaysFolder.Parent = Workspace

	local arrowsFolder = Instance.new("Folder")
	arrowsFolder.Name = "ClientBoardArrows"
	arrowsFolder.Parent = Workspace

	local modelsById: { [number]: { model: Model, square: number, pieceType: PieceType } } = {}
	local boardCameraEnabled = true
	local inObbyMode = false
	local perspectiveColor: Color = "White"

	local function applyCamera()
		local cam = Workspace.CurrentCamera
		if cam == nil then
			return
		end
		if inObbyMode or not boardCameraEnabled then
			cam.CameraType = Enum.CameraType.Custom
			local localPlayer = Players.LocalPlayer
			local char = if localPlayer ~= nil then localPlayer.Character else nil
			local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
			if hum ~= nil then
				cam.CameraSubject = hum
			end
			return
		end

		cam.CameraType = Enum.CameraType.Scriptable
		local zOffset = if perspectiveColor == "White" then 24 else -24
		local camPos = Vector3.new(0, 52, zOffset)
		local lookTarget = Vector3.new(0, 4.5, 0)
		cam.CFrame = CFrame.lookAt(camPos, lookTarget)
	end

	local localPlayer = Players.LocalPlayer
	if localPlayer ~= nil then
		localPlayer.CharacterAdded:Connect(function()
			task.delay(0.15, applyCamera)
		end)
	end
	local currentCam = Workspace.CurrentCamera
	if currentCam ~= nil then
		currentCam:GetPropertyChangedSignal("CameraType"):Connect(function()
			if
				boardCameraEnabled
				and not inObbyMode
				and currentCam.CameraType ~= Enum.CameraType.Scriptable
			then
				task.defer(applyCamera)
			end
		end)
	end

	local hasActiveSelection = false

	local function extractSquareFromHit(hit: RaycastResult?): number?
		if hit == nil or hit.Instance == nil then
			return nil
		end
		local inst: Instance? = hit.Instance
		while inst ~= nil and inst ~= Workspace do
			local sq = inst:GetAttribute("SquareIndex")
			if type(sq) == "number" then
				return sq
			end
			inst = inst.Parent
		end
		return nil
	end

	-- Raycast click handler using exact Viewport cursor coordinates (fixes GuiInset 1-rank Y shift!)
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or inObbyMode then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end

		local cam = Workspace.CurrentCamera
		if cam == nil then
			return
		end

		local unitRay: Ray
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			local mouseLoc = UserInputService:GetMouseLocation()
			unitRay = cam:ViewportPointToRay(mouseLoc.X, mouseLoc.Y)
		else
			unitRay = cam:ScreenPointToRay(input.Position.X, input.Position.Y)
		end

		-- When a piece is already selected, prioritize legal destination markers first so tall pieces never block move targets
		if hasActiveSelection then
			local overlayParams = RaycastParams.new()
			overlayParams.FilterType = Enum.RaycastFilterType.Include
			overlayParams.FilterDescendantsInstances = { overlaysFolder }
			local overlaySq = extractSquareFromHit(
				Workspace:Raycast(unitRay.Origin, unitRay.Direction * 250, overlayParams)
			)
			if overlaySq ~= nil then
				onSquareClicked(overlaySq)
				return
			end
		end

		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		local filterList: { Instance } = { piecesFolder, overlaysFolder }
		local plaza = Workspace:FindFirstChild("ChessPlaza")
		if plaza ~= nil then
			local tiles = plaza:FindFirstChild("BoardTiles")
			if tiles ~= nil then
				table.insert(filterList, tiles)
			end
		end
		params.FilterDescendantsInstances = filterList

		local clickedSq =
			extractSquareFromHit(Workspace:Raycast(unitRay.Origin, unitRay.Direction * 250, params))
		if clickedSq ~= nil then
			onSquareClicked(clickedSq)
		end
	end)

	local self = {}

	function self.setPerspective(color: Color)
		perspectiveColor = color
		applyCamera()
	end

	function self.setObbyMode(active: boolean)
		inObbyMode = active
		applyCamera()
	end

	function self.toggleBoardCamera(): boolean
		boardCameraEnabled = not boardCameraEnabled
		applyCamera()
		return boardCameraEnabled
	end

	function self.isBoardCameraActive(): boolean
		return boardCameraEnabled
	end

	function self.syncPieces(squares: { [number]: Piece? }, inCheckKingSquare: number?)
		local seenIds: { [number]: boolean } = {}

		for sq = 1, 64 do
			local piece = squares[sq]
			if piece ~= nil then
				seenIds[piece.id] = true
				local wx, wy, wz = NetProtocol.squareToWorldPosition(sq, 0.45)
				local targetBase = Vector3.new(wx, wy, wz)
				local existing = modelsById[piece.id]

				if existing == nil or existing.pieceType ~= piece.pieceType then
					if existing ~= nil then
						existing.model:Destroy()
					end
					local created = createSculptedPieceModel(piece, sq, piecesFolder)
					positionPieceModel(created, targetBase)
					modelsById[piece.id] = {
						model = created,
						square = sq,
						pieceType = piece.pieceType,
					}
					existing = modelsById[piece.id]
				else
					existing.model:SetAttribute("SquareIndex", sq)
					if existing.square ~= sq then
						existing.square = sq
						tweenPieceModel(existing.model, targetBase)
					end
				end

				-- Update fatigue badge text
				if existing ~= nil then
					local bb = existing.model:FindFirstChild("PieceBadge")
					local lbl = if bb ~= nil then bb:FindFirstChild("BadgeText") else nil
					if lbl ~= nil and lbl:IsA("TextLabel") then
						local sym = PIECE_SYMBOL[piece.pieceType]
						if piece.fatigue > 0 then
							lbl.Text = `{sym} ⚡{piece.fatigue}`
							lbl.BackgroundColor3 = Color3.fromRGB(235, 138, 62)
							lbl.TextColor3 = Color3.fromRGB(20, 20, 24)
						else
							lbl.Text = sym
						end
					end
				end
			end
		end

		for id, entry in modelsById do
			if not seenIds[id] then
				entry.model:Destroy()
				modelsById[id] = nil
			end
		end

		-- Check ring highlight
		local oldCheck = overlaysFolder:FindFirstChild("CheckAlertTile")
		if oldCheck ~= nil then
			oldCheck:Destroy()
		end
		if inCheckKingSquare ~= nil then
			local cx, cy, cz = NetProtocol.squareToWorldPosition(inCheckKingSquare, 0.44)
			local ring = Instance.new("Part")
			ring.Name = "CheckAlertTile"
			ring.Size = Vector3.new(NetProtocol.TILE_SIZE - 0.2, 0.18, NetProtocol.TILE_SIZE - 0.2)
			ring.CFrame = CFrame.new(cx, cy, cz)
			ring.Color = Color3.fromRGB(255, 72, 72)
			ring.Material = Enum.Material.Neon
			ring.Transparency = 0.25
			ring.Anchored = true
			ring.CanCollide = false
			ring:SetAttribute("SquareIndex", inCheckKingSquare)
			ring.Parent = overlaysFolder
		end
	end

	function self.showSelectionAndMoves(selectedSquare: number?, legalDestinations: { Move })
		hasActiveSelection = (selectedSquare ~= nil)
		for _, child in overlaysFolder:GetChildren() do
			if child.Name ~= "CheckAlertTile" then
				child:Destroy()
			end
		end

		if selectedSquare ~= nil then
			local sx, sy, sz = NetProtocol.squareToWorldPosition(selectedSquare, 0.46)
			local sel = Instance.new("Part")
			sel.Name = "SelectedTile"
			sel.Size = Vector3.new(NetProtocol.TILE_SIZE - 0.3, 0.16, NetProtocol.TILE_SIZE - 0.3)
			sel.CFrame = CFrame.new(sx, sy, sz)
			sel.Color = Color3.fromRGB(98, 198, 255)
			sel.Material = Enum.Material.Neon
			sel.Transparency = 0.35
			sel.Anchored = true
			sel.CanCollide = false
			sel:SetAttribute("SquareIndex", selectedSquare)
			sel.Parent = overlaysFolder
		end

		local drawnTargets: { [number]: boolean } = {}
		for _, move in legalDestinations do
			if not drawnTargets[move.to] then
				drawnTargets[move.to] = true
				local mx, my, mz = NetProtocol.squareToWorldPosition(move.to, 0.48)
				local marker = Instance.new("Part")
				marker.Name = `MoveTarget_{move.to}`
				if move.isCapture then
					marker.Size = Vector3.new(
						NetProtocol.TILE_SIZE - 0.35,
						0.22,
						NetProtocol.TILE_SIZE - 0.35
					)
					marker.Color = Color3.fromRGB(255, 148, 66)
					marker.Transparency = 0.25
				else
					marker.Size = Vector3.new(2.6, 0.24, 2.6)
					marker.Color = Color3.fromRGB(96, 238, 148)
					marker.Transparency = 0.22
				end
				marker.CFrame = CFrame.new(mx, my, mz)
				marker.Material = Enum.Material.Neon
				marker.Anchored = true
				marker.CanCollide = false
				marker:SetAttribute("SquareIndex", move.to)
				marker.Parent = overlaysFolder
			end
		end
	end

	function self.setArrows(arrows: { ArrowSpec })
		arrowsFolder:ClearAllChildren()
		for idx, spec in arrows do
			local x1, y1, z1 = NetProtocol.squareToWorldPosition(spec.from, 0.72 + idx * 0.05)
			local x2, y2, z2 = NetProtocol.squareToWorldPosition(spec.to, 0.72 + idx * 0.05)
			local p1 = Vector3.new(x1, y1, z1)
			local p2 = Vector3.new(x2, y2, z2)
			local delta = p2 - p1
			local dist = delta.Magnitude
			if dist > 0.5 then
				local shaftLen = math.max(0.5, dist - 1.3)
				local mid = p1 + delta.Unit * (shaftLen * 0.5)
				local shaft = Instance.new("Part")
				shaft.Name = `ArrowShaft_{idx}`
				shaft.Size = Vector3.new(0.65, 0.18, shaftLen)
				shaft.CFrame = CFrame.lookAt(mid, p2)
				shaft.Color = spec.color
				shaft.Material = Enum.Material.Neon
				shaft.Transparency = 0.2
				shaft.Anchored = true
				shaft.CanCollide = false
				shaft.Parent = arrowsFolder

				local head = Instance.new("Part")
				head.Name = `ArrowHead_{idx}`
				head.Size = Vector3.new(1.55, 0.22, 1.55)
				head.CFrame = CFrame.lookAt(p2 - delta.Unit * 0.55, p2)
					* CFrame.Angles(0, math.rad(45), 0)
				head.Color = spec.color
				head.Material = Enum.Material.Neon
				head.Transparency = 0.12
				head.Anchored = true
				head.CanCollide = false
				head.Parent = arrowsFolder
			end
		end
	end

	function self.showSuggestionArrows(suggestions: { AssistantSuggestion })
		local palette = {
			Color3.fromRGB(82, 238, 152),
			Color3.fromRGB(92, 186, 255),
			Color3.fromRGB(255, 206, 88),
		}
		local specs: { ArrowSpec } = {}
		for i, s in suggestions do
			table.insert(specs, {
				from = s.move.from,
				to = s.move.to,
				color = palette[((i - 1) % #palette) + 1],
			})
		end
		self.setArrows(specs)
	end

	applyCamera()
	return self
end

return BoardView
