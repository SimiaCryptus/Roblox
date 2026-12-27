--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local NetClient = require(script.Parent.NetClient)

type AttackDirection = Types.AttackDirection
type CombatActionKind = Types.CombatActionKind
type LimbSlot = Types.LimbSlot

local RigAnimator = {}

local localPlayer = Players.LocalPlayer
local spinPhase = 0

local function playSwingOnModel(
	model: Model,
	slot: LimbSlot,
	action: CombatActionKind,
	direction: AttackDirection
)
	local equipFolder = model:FindFirstChild("EquippedPrimateGear")
	if not equipFolder then
		return
	end

	-- Find matching GripMotor on limb
	local motorName = `{slot}GripMotor`
	local motor = model:FindFirstChild(motorName, true)
	if motor and motor:IsA("Motor6D") then
		local origC1 = CFrame.identity
		local windup: CFrame
		local followThrough: CFrame

		if action == "Parry" or action == "Guard" then
			local tilt = if direction == "Left"
				then math.rad(42)
				elseif direction == "Right" then math.rad(-42)
				else math.rad(75)
			windup = CFrame.new(0, 0.3, -0.35) * CFrame.Angles(math.rad(35), tilt, math.rad(48))
			followThrough = origC1
		elseif action == "Signature" then
			windup = CFrame.Angles(math.rad(-80), math.rad(160), 0)
			followThrough = CFrame.Angles(math.rad(80), math.rad(-160), 0)
		else
			if direction == "Left" then
				windup = CFrame.Angles(0, math.rad(65), math.rad(35))
				followThrough = CFrame.Angles(math.rad(-55), math.rad(-75), math.rad(-25))
			elseif direction == "Right" then
				windup = CFrame.Angles(0, math.rad(-65), math.rad(-35))
				followThrough = CFrame.Angles(math.rad(-55), math.rad(75), math.rad(25))
			else
				windup = CFrame.Angles(math.rad(75), 0, 0)
				followThrough = CFrame.Angles(math.rad(-95), 0, 0)
			end
		end

		local t1 = TweenService:Create(
			motor,
			TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ C1 = windup }
		)
		t1:Play()
		task.delay(0.11, function()
			if motor.Parent then
				local t2 = TweenService:Create(
					motor,
					TweenInfo.new(0.13, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ C1 = followThrough }
				)
				t2:Play()
				task.delay(0.16, function()
					if motor.Parent then
						TweenService:Create(
							motor,
							TweenInfo.new(0.14, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
							{ C1 = origC1 }
						):Play()
					end
				end)
			end
		end)
	end

	-- Signature tornado spin visual ring (*The Monkey Blender* / *Sixfold Banana Judgment*)
	local root = model:FindFirstChild("HumanoidRootPart")
	if action == "Signature" and root and root:IsA("BasePart") then
		local ring = Instance.new("Part")
		ring.Name = "BladeVortexFX"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.45, 13, 13)
		ring.CFrame = root.CFrame * CFrame.Angles(0, 0, math.rad(90))
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.Material = Enum.Material.Neon
		ring.Color = Color3.fromRGB(255, 206, 84)
		ring.Transparency = 0.35
		ring.Parent = Workspace
		TweenService:Create(
			ring,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.2, 22, 22), Transparency = 1 }
		):Play()
		Debris:AddItem(ring, 0.5)
	end
end

local function spawnImpactCallout(
	pos: Vector3,
	outcome: string,
	damage: number,
	poiseBroken: boolean
)
	local anchor = Instance.new("Part")
	anchor.Name = "CombatFXAnchor"
	anchor.Size = Vector3.new(0.5, 0.5, 0.5)
	anchor.Position = pos + Vector3.new(0, 2.6, 0)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Parent = Workspace

	-- Metallic clash / parry flash sphere
	if outcome == "PerfectParry" or outcome == "Guarded" or poiseBroken then
		local spark = Instance.new("Part")
		spark.Shape = Enum.PartType.Ball
		spark.Size = Vector3.new(1.5, 1.5, 1.5)
		spark.Position = anchor.Position
		spark.Anchored = true
		spark.CanCollide = false
		spark.CanQuery = false
		spark.Material = Enum.Material.Neon
		spark.Color = if outcome == "PerfectParry"
			then Color3.fromRGB(255, 220, 75)
			elseif poiseBroken then Color3.fromRGB(255, 95, 55)
			else Color3.fromRGB(180, 210, 255)
		spark.Transparency = 0.2
		spark.Parent = Workspace
		local targetSize = if outcome == "PerfectParry" then 7.5 else 4.5
		TweenService:Create(
			spark,
			TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(targetSize, targetSize, targetSize), Transparency = 1 }
		):Play()
		Debris:AddItem(spark, 0.3)
	end

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(180, 42)
	bb.AlwaysOnTop = true
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.RobotoMono
	lbl.TextScaled = true

	if outcome == "PerfectParry" then
		lbl.Text = "⚔ PERFECT PARRY!"
		lbl.TextColor3 = Color3.fromRGB(255, 225, 75)
	elseif outcome == "Dodged" then
		lbl.Text = "VAULT DODGE"
		lbl.TextColor3 = Color3.fromRGB(140, 235, 255)
	elseif outcome == "Guarded" then
		lbl.Text = if damage > 0 then `GUARD (-{damage} CHIP)` else "GUARDED"
		lbl.TextColor3 = Color3.fromRGB(185, 205, 230)
	else
		lbl.Text = if poiseBroken then `-{damage} [POISE BREAK!]` else `-{damage}`
		lbl.TextColor3 = if poiseBroken
			then Color3.fromRGB(255, 110, 55)
			else Color3.fromRGB(255, 235, 215)
	end
	lbl.Parent = bb

	TweenService:Create(
		anchor,
		TweenInfo.new(0.75, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = anchor.Position + Vector3.new(0, 3.8, 0) }
	):Play()
	Debris:AddItem(anchor, 0.8)
end

function RigAnimator.init()
	local remotes = NetClient.init()

	remotes.CombatFeedback.OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		if payload.kind == "SwingTelegraph" and typeof(payload.attackerModel) == "Instance" then
			playSwingOnModel(
				payload.attackerModel :: Model,
				payload.slot :: LimbSlot,
				payload.action :: CombatActionKind,
				payload.direction :: AttackDirection
			)
		elseif payload.kind == "HitConfirm" and typeof(payload.position) == "Vector3" then
			spawnImpactCallout(
				payload.position,
				tostring(payload.outcome),
				tonumber(payload.damage) or 0,
				payload.poiseBroken == true
			)
		end
	end)

	-- Continuous procedural prehensile tail sway & Cartwheel/Handstand posture on local character
	RunService.RenderStepped:Connect(function(dt: number)
		spinPhase += dt * 11
		local char = localPlayer.Character
		if not char then
			return
		end

		local state = (char:GetAttribute("LocomotionState") :: string?) or "GroundedBipedal"

		-- Animate articulated 3-segment prehensile tail
		local anatomy = char:FindFirstChild("PrimateAnatomyFolder")
		if anatomy then
			local j1 = char:FindFirstChild("TailJoint1", true)
			local j2 = char:FindFirstChild("TailJoint2", true)
			local j3 = char:FindFirstChild("TailJoint3", true)
			if
				j1
				and j1:IsA("Motor6D")
				and j2
				and j2:IsA("Motor6D")
				and j3
				and j3:IsA("Motor6D")
			then
				if state == "TailHang" then
					j1.C1 = CFrame.Angles(math.rad(-75), 0, 0)
					j2.C1 = CFrame.Angles(math.rad(-25), 0, 0)
					j3.C1 = CFrame.Angles(math.rad(-35), 0, 0)
				else
					local sway = math.sin(spinPhase * 0.55) * math.rad(16)
					local lift = math.cos(spinPhase * 0.35) * math.rad(8)
					j1.C1 = CFrame.Angles(lift, sway, 0)
					j2.C1 = CFrame.Angles(lift * 0.8, sway * 1.2, 0)
					j3.C1 = CFrame.Angles(0, sway * 1.4, 0)
				end
			end
		end

		-- Procedural CartwheelBlitz & HandstandWalk root joint spin
		local lowerTorso = char:FindFirstChild("LowerTorso")
		local rootJoint = lowerTorso and lowerTorso:FindFirstChild("Root")
		if rootJoint and rootJoint:IsA("Motor6D") then
			if state == "CartwheelBlitz" then
				rootJoint.C1 = CFrame.Angles(0, 0, spinPhase * 1.35)
			elseif state == "HandstandWalk" or state == "TailHang" then
				rootJoint.C1 =
					rootJoint.C1:Lerp(CFrame.Angles(0, 0, math.rad(180)), math.clamp(dt * 12, 0, 1))
			else
				rootJoint.C1 = rootJoint.C1:Lerp(CFrame.identity, math.clamp(dt * 12, 0, 1))
			end
		end
	end)
end

return RigAnimator
