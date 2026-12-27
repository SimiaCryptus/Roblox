--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Constants = require(ReplicatedStorage.Shared.Constants)
local LocomotionRules = require(ReplicatedStorage.Shared.LocomotionRules)
local Types = require(ReplicatedStorage.Shared.Types)
local NetClient = require(script.Parent.NetClient)

type LocomotionState = Types.LocomotionState

local LocomotionController = {}

local localPlayer = Players.LocalPlayer
local currentState: LocomotionState = "GroundedBipedal"
local handstandToggled = false
local jumpPressedAt: number? = nil
local activeAnchorVelocity: LinearVelocity? = nil
local activeAnchorAlign: AlignOrientation? = nil
local activeClimbNormal: Vector3 = Vector3.new(0, 0, 1)
local activeSwingBar: BasePart? = nil
local swingPhase = 0
local lastSyncedAt = 0

local function getCharParts(): (Model?, Humanoid?, BasePart?)
	local char = localPlayer.Character
	if not char then
		return nil, nil, nil
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart")
	if hum and root and root:IsA("BasePart") then
		return char, hum, root
	end
	return char, hum, nil
end

local function clearCustomPhysics()
	if activeAnchorVelocity then
		activeAnchorVelocity:Destroy()
		activeAnchorVelocity = nil
	end
	if activeAnchorAlign then
		activeAnchorAlign:Destroy()
		activeAnchorAlign = nil
	end
	activeSwingBar = nil
end

local function ensureCustomPhysics(root: BasePart): (LinearVelocity, AlignOrientation)
	local att = root:FindFirstChild("PrimateLocomotionAttachment") :: Attachment?
	if not att then
		local created = Instance.new("Attachment")
		created.Name = "PrimateLocomotionAttachment"
		created.Parent = root
		att = created
	end
	local validAtt = att :: Attachment

	if not activeAnchorVelocity or not activeAnchorVelocity.Parent then
		local lv = Instance.new("LinearVelocity")
		lv.Name = "PrimateClimbVelocity"
		lv.Attachment0 = validAtt
		lv.MaxForce = 65000
		lv.VectorVelocity = Vector3.zero
		lv.Parent = root
		activeAnchorVelocity = lv
	end

	if not activeAnchorAlign or not activeAnchorAlign.Parent then
		local ao = Instance.new("AlignOrientation")
		ao.Name = "PrimateClimbAlign"
		ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
		ao.Attachment0 = validAtt
		ao.MaxTorque = 50000
		ao.Responsiveness = 22
		ao.CFrame = root.CFrame
		ao.Parent = root
		activeAnchorAlign = ao
	end

	return activeAnchorVelocity :: LinearVelocity, activeAnchorAlign :: AlignOrientation
end

local function setState(newState: LocomotionState)
	if currentState == newState then
		return
	end
	currentState = newState
	local char = localPlayer.Character
	if char then
		char:SetAttribute("LocomotionState", newState)
	end
	if
		newState ~= "SurfaceCling"
		and newState ~= "BladeAnchorClimb"
		and newState ~= "WallRun"
		and newState ~= "BrachiationSwing"
		and newState ~= "TailHang"
	then
		clearCustomPhysics()
	end

	local remotes = NetClient.init()
	remotes.LocomotionSync:FireServer({ state = newState })
	lastSyncedAt = os.clock()
end

function LocomotionController.getState(): LocomotionState
	return currentState
end

local function findNearbyOverheadBar(origin: Vector3, maxRadius: number): BasePart?
	local best: BasePart? = nil
	local bestDist = maxRadius
	local function scanTag(tag: string)
		for _, inst in CollectionService:GetTagged(tag) do
			if inst:IsA("BasePart") then
				-- Project player position onto bar's local bounding box!
				local localPos = inst.CFrame:PointToObjectSpace(origin)
				local clampedLocal = Vector3.new(
					math.clamp(localPos.X, -inst.Size.X * 0.5, inst.Size.X * 0.5),
					math.clamp(localPos.Y, -inst.Size.Y * 0.5, inst.Size.Y * 0.5),
					math.clamp(localPos.Z, -inst.Size.Z * 0.5, inst.Size.Z * 0.5)
				)
				local closestWorld = inst.CFrame:PointToWorldSpace(clampedLocal)
				local d = (closestWorld - origin).Magnitude
				if d <= bestDist and closestWorld.Y >= origin.Y - 2.5 then
					bestDist = d
					best = inst
				end
			end
		end
	end
	scanTag(Constants.TAGS.BrachiationBar)
	scanTag(Constants.TAGS.DynamicSwingLine)
	return best
end

local function probeClimbableWall(char: Model, root: BasePart): (BasePart?, Vector3?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }

	local dirs = {
		root.CFrame.LookVector * 4.6,
		(root.CFrame.LookVector + Vector3.new(0, -0.25, 0)).Unit * 4.6,
	}
	for _, rayVec in dirs do
		local res = Workspace:Raycast(root.Position, rayVec, params)
		if
			res
			and res.Instance
			and CollectionService:HasTag(res.Instance, Constants.TAGS.ClimbableSurface)
		then
			return res.Instance, res.Normal
		end
	end
	return nil, nil
end

local function executeEssenceLeap(holdSec: number)
	local char, hum, root = getCharParts()
	local cam = Workspace.CurrentCamera
	if not char or not hum or not root or not cam then
		return
	end

	local tier = NetClient.getTier()
	local budget = NetClient.getBudget()
	local prof = NetClient.getProfile()
	local leapStuds = LocomotionRules.computeLeapDistance(holdSec, tier.chargedLeapStuds)

	local wasSwinging = (currentState == "BrachiationSwing" or currentState == "TailHang")
	local wasWall = (
		currentState == "SurfaceCling"
		or currentState == "BladeAnchorClimb"
		or currentState == "WallRun"
	)

	clearCustomPhysics()
	setState("AirborneLeap")
	hum:ChangeState(Enum.HumanoidStateType.Jumping)

	if holdSec >= Constants.LOCOMOTION.CHARGE_JUMP_HOLD_SEC * 0.65 or wasSwinging or wasWall then
		local aimDir = cam.CFrame.LookVector
		local boostMult = 1.0
		if wasSwinging then
			boostMult = if prof.unlockedTechniques[Constants.TECHNIQUES.ApexSwingBoost]
				then Constants.LOCOMOTION.SWING_APEX_BOOST_ACROBAT
				else Constants.LOCOMOTION.SWING_APEX_BOOST_BASE
		end
		local horizontalSpeed = math.clamp(leapStuds * 1.35 * boostMult, 26, 78)
		local verticalBoost = math.clamp(38 + leapStuds * 0.55, 42, 74)
		local pushNormal = if wasWall then activeClimbNormal * 16 else Vector3.zero
		local forward = Vector3.new(aimDir.X, math.max(0.15, aimDir.Y * 0.65), aimDir.Z).Unit

		root.AssemblyLinearVelocity = forward * horizontalSpeed
			+ Vector3.new(0, verticalBoost * 0.55, 0)
			+ pushNormal
	else
		-- Crisp quick hop
		if budget.forcesCartwheel then
			root.AssemblyLinearVelocity =
				Vector3.new(root.AssemblyLinearVelocity.X, 52, root.AssemblyLinearVelocity.Z)
		end
	end
end

function LocomotionController.init()
	NetClient.init()

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end

		local budget = NetClient.getBudget()
		local _, _, root = getCharParts()

		if input.KeyCode == Enum.KeyCode.Space then
			jumpPressedAt = os.clock()
			-- Instant release when swinging or clinging!
			if LocomotionRules.isVerticalGripState(currentState) then
				executeEssenceLeap(Constants.LOCOMOTION.CHARGE_JUMP_HOLD_SEC)
				jumpPressedAt = nil
			end
		elseif input.KeyCode == Enum.KeyCode.C then
			-- Grab overhead BrachiationBar / Chain!
			if root and budget.canBrachiate then
				local bar = findNearbyOverheadBar(root.Position, 13.5)
				if bar then
					activeSwingBar = bar
					swingPhase = 0
					setState("BrachiationSwing")
				end
			end
		elseif input.KeyCode == Enum.KeyCode.X then
			-- Invert into Prehensile Tail Hang (or drop out of hang)!
			if currentState == "TailHang" then
				clearCustomPhysics()
				setState("AirborneLeap")
			elseif root and budget.canTailHang then
				local bar = activeSwingBar or findNearbyOverheadBar(root.Position, 12.5)
				if bar then
					activeSwingBar = bar
					setState("TailHang")
				end
			end
		elseif input.KeyCode == Enum.KeyCode.V then
			-- Toggle Handstand Combat Stance when feet are armed & hands are free!
			if budget.armedFeet == 2 and budget.freeHands == 2 then
				handstandToggled = not handstandToggled
			else
				handstandToggled = false
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject, _gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.Space and jumpPressedAt then
			local held = os.clock() - jumpPressedAt
			jumpPressedAt = nil
			if held >= 0.16 then
				executeEssenceLeap(held)
			end
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		local char, hum, root = getCharParts()
		local cam = Workspace.CurrentCamera
		if not char or not hum or not root or not cam then
			return
		end

		local serverState = char:GetAttribute("LocomotionState") :: string?
		if serverState == "Staggered" then
			clearCustomPhysics()
			currentState = "Staggered"
			hum.WalkSpeed = 4
			return
		end

		local budget = NetClient.getBudget()
		local stamina = (char:GetAttribute("Stamina") :: number?) or 100
		local carrying = (localPlayer:GetAttribute("CarryingCorpse") == true)
		local carryMode: LocomotionRules.CarryMode = if not carrying
			then "None"
			elseif budget.tailDragCorpseOnly then "TailDrag"
			else "SingleHand"

		local moveDir = hum.MoveDirection
		local isSprinting = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)

		-- 1. Brachiation Swing or Inverted Tail-Hang logic
		if
			(currentState == "BrachiationSwing" or currentState == "TailHang") and activeSwingBar
		then
			if not activeSwingBar.Parent then
				clearCustomPhysics()
				setState("AirborneLeap")
				return
			end
			local lv, ao = ensureCustomPhysics(root)
			local localPt = activeSwingBar.CFrame:PointToObjectSpace(root.Position)
			local clampedBarLocal = Vector3.new(
				math.clamp(localPt.X, -activeSwingBar.Size.X * 0.5, activeSwingBar.Size.X * 0.5),
				0,
				math.clamp(localPt.Z, -activeSwingBar.Size.Z * 0.5, activeSwingBar.Size.Z * 0.5)
			)
			local anchorWorld = activeSwingBar.CFrame:PointToWorldSpace(clampedBarLocal)
				- Vector3.new(0, 3.6, 0)

			if currentState == "TailHang" then
				-- Suspended upside-down beneath branch/beam while free to duel 360 degrees!
				lv.VectorVelocity = (anchorWorld - root.Position) * 8 + moveDir * 6
				local flatLook = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
				if flatLook.Magnitude > 0.05 then
					ao.CFrame = CFrame.lookAt(Vector3.zero, flatLook.Unit)
						* CFrame.Angles(0, 0, math.rad(180))
				end
			else
				-- High-momentum primate brachiation travel along overhead branches/gantries!
				swingPhase += dt * 5.5
				local maxSwingSpeed = LocomotionRules.computeMaxAllowedSpeed(
					"BrachiationSwing",
					budget,
					carryMode,
					false
				)
				local forwardTravel = if moveDir.Magnitude > 0.1
					then moveDir.Unit * (maxSwingSpeed * 0.85)
					else Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z).Unit
						* (maxSwingSpeed * 0.55)
				local verticalPull = (anchorWorld.Y + math.sin(swingPhase) * 1.6 - root.Position.Y)
					* 6
				lv.VectorVelocity = Vector3.new(forwardTravel.X, verticalPull, forwardTravel.Z)
				if forwardTravel.Magnitude > 0.5 then
					ao.CFrame = CFrame.lookAt(Vector3.zero, forwardTravel.Unit)
						* CFrame.Angles(math.rad(-18), 0, 0)
				end
			end
			return
		end

		-- 2. Wall Climbing / Blade-Anchor Climbing / Wall-Running
		local canClimbAny = (budget.canFreeClimb or budget.canBladeAnchorClimb)
			and not budget.forcesCartwheel
		if
			canClimbAny
			and (moveDir.Magnitude > 0.1 or LocomotionRules.isVerticalGripState(currentState))
		then
			local wallPart, wallNormal = probeClimbableWall(char, root)
			if wallPart and wallNormal then
				activeClimbNormal = wallNormal
				local lv, ao = ensureCustomPhysics(root)

				local climbMode: LocomotionState = if isSprinting and stamina > 8
					then "WallRun"
					elseif budget.canFreeClimb then "SurfaceCling"
					else "BladeAnchorClimb"
				setState(climbMode)

				local speed =
					LocomotionRules.computeMaxAllowedSpeed(climbMode, budget, carryMode, false)
				local wDown = UserInputService:IsKeyDown(Enum.KeyCode.W)
				local sDown = UserInputService:IsKeyDown(Enum.KeyCode.S)
				local aDown = UserInputService:IsKeyDown(Enum.KeyCode.A)
				local dDown = UserInputService:IsKeyDown(Enum.KeyCode.D)

				local wallRight = Vector3.new(0, 1, 0):Cross(wallNormal)
				if wallRight.Magnitude < 0.05 then
					wallRight = Vector3.new(1, 0, 0)
				else
					wallRight = wallRight.Unit
				end

				local climbUp = (if wDown then 1 else 0) - (if sDown then 1 else 0)
				local climbLat = (if dDown then 1 else 0) - (if aDown then 1 else 0)
				if climbUp == 0 and climbLat == 0 and moveDir.Magnitude > 0.1 then
					climbUp = 1
				end

				local desiredVel = Vector3.new(0, climbUp * speed, 0)
					+ wallRight * (climbLat * speed * 0.9)
					- wallNormal * 4.5
				lv.VectorVelocity = desiredVel
				ao.CFrame = CFrame.lookAt(Vector3.zero, -wallNormal)
				return
			elseif LocomotionRules.isVerticalGripState(currentState) then
				-- Topped out over ledge -> vault cleanly onto roof!
				clearCustomPhysics()
				root.AssemblyLinearVelocity = root.CFrame.LookVector * 18 + Vector3.new(0, 22, 0)
				setState("AirborneLeap")
				return
			end
		end

		-- 3. Airborne auto-grab when pressing C or falling past an overhead branch while holding W+Space
		local floorMat = hum.FloorMaterial
		if floorMat == Enum.Material.Air then
			if currentState ~= "AirborneLeap" and not budget.forcesCartwheel then
				setState("AirborneLeap")
			end
			return
		end

		-- 4. Grounded / Narrow-Rafter Primate Modes
		if budget.forcesCartwheel then
			if moveDir.Magnitude > 0.1 and stamina > 2 then
				setState("CartwheelBlitz")
				hum.WalkSpeed = LocomotionRules.computeMaxAllowedSpeed(
					"CartwheelBlitz",
					budget,
					carryMode,
					false
				)
			else
				setState("GroundedBipedal")
				hum.WalkSpeed = 12
			end
		elseif handstandToggled and budget.armedFeet == 2 and budget.freeHands == 2 then
			setState("HandstandWalk")
			hum.WalkSpeed =
				LocomotionRules.computeMaxAllowedSpeed("HandstandWalk", budget, carryMode, false)
		elseif
			isSprinting
			and budget.freeHands >= 1
			and budget.freeFeet == 2
			and moveDir.Magnitude > 0.1
		then
			setState("QuadrupedGallop")
			hum.WalkSpeed =
				LocomotionRules.computeMaxAllowedSpeed("QuadrupedGallop", budget, carryMode, false)
		else
			setState("GroundedBipedal")
			hum.WalkSpeed =
				LocomotionRules.computeMaxAllowedSpeed("GroundedBipedal", budget, carryMode, false)
		end

		-- Periodic heartbeat state sync
		if (os.clock() - lastSyncedAt) > 0.5 then
			NetClient.init().LocomotionSync:FireServer({ state = currentState })
			lastSyncedAt = os.clock()
		end
	end)
end

return LocomotionController
