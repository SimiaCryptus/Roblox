--!strict

local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local FeedbackFX = {}

local function spawnFloatingCallout(position: Vector3, text: string, color: Color3)
	local anchor = Instance.new("Part")
	anchor.Name = "CalloutAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(position + Vector3.new(0, 3, 0))
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.Transparency = 1
	anchor.Parent = Workspace

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(220, 42)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 160
	bb.Parent = anchor

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.25
	lbl.Font = Enum.Font.GothamBold
	lbl.TextScaled = true
	lbl.Parent = bb

	Debris:AddItem(anchor, 2.2)
end

local function spawnBurst(position: Vector3, color: Color3, count: number)
	local anchor = Instance.new("Part")
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(position)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.Transparency = 1
	anchor.Parent = Workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new(0.6, 0.1)
	emitter.Speed = NumberRange.new(8, 22)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Lifetime = NumberRange.new(0.6, 1.3)
	emitter.Rate = 0
	emitter.Parent = anchor
	emitter:Emit(count)

	Debris:AddItem(anchor, 1.8)
end

function FeedbackFX.play(kind: string, position: Vector3, message: string?)
	if kind == "GlassBonk" then
		spawnBurst(position, Color3.fromRGB(235, 240, 248), 18)
		spawnFloatingCallout(position, message or "BONK!", Color3.fromRGB(255, 196, 86))
	elseif kind == "GlassDrop" then
		spawnBurst(position, Color3.fromRGB(184, 228, 248), 22)
		spawnFloatingCallout(position, message or "GLASS!", Color3.fromRGB(162, 224, 255))
	elseif kind == "PoopHit" then
		spawnBurst(position, Color3.fromRGB(248, 248, 240), 12)
		if message then
			spawnFloatingCallout(position, message, Color3.fromRGB(246, 232, 128))
		end
	elseif kind == "CarAlarm" then
		spawnFloatingCallout(position, message or "BEEP! BEEP!", Color3.fromRGB(255, 92, 76))
	elseif kind == "HawkStrike" or kind == "PredatorAlert" then
		spawnBurst(position, Color3.fromRGB(245, 210, 180), 16)
		if message then
			spawnFloatingCallout(position, message, Color3.fromRGB(255, 118, 92))
		end
	elseif message then
		spawnFloatingCallout(position, message, Color3.fromRGB(236, 244, 255))
	end
end

return FeedbackFX
