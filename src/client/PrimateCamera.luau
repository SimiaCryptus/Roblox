--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Constants = require(ReplicatedStorage.Shared.Constants)

local PrimateCamera = {}

local localPlayer = Players.LocalPlayer
local lockedTarget: Model? = nil
local lockHighlight: Highlight? = nil

local function getRoot(model: Model?): BasePart?
	if not model then
		return nil
	end
	local hrp = model:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp
	end
	return model.PrimaryPart
end

function PrimateCamera.getLockedTarget(): Model?
	if lockedTarget then
		local hp = (lockedTarget:GetAttribute("HP") :: number?) or 1
		if not lockedTarget.Parent or hp <= 0 then
			PrimateCamera.clearLockOn()
		end
	end
	return lockedTarget
end

function PrimateCamera.clearLockOn()
	lockedTarget = nil
	if lockHighlight then
		lockHighlight:Destroy()
		lockHighlight = nil
	end
end

function PrimateCamera.toggleLockOn(): Model?
	if lockedTarget then
		PrimateCamera.clearLockOn()
		return nil
	end

	local myRoot = getRoot(localPlayer.Character)
	local cam = Workspace.CurrentCamera
	if not myRoot or not cam then
		return nil
	end

	local candidates: { Model } = {}
	for _, npc in CollectionService:GetTagged(Constants.TAGS.NPCWarrior) do
		if npc:IsA("Model") then
			table.insert(candidates, npc)
		end
	end
	for _, plr in Players:GetPlayers() do
		if plr ~= localPlayer and plr.Character then
			table.insert(candidates, plr.Character)
		end
	end

	local bestModel: Model? = nil
	local bestScore = math.huge

	for _, cand in candidates do
		local cRoot = getRoot(cand)
		local hp = (cand:GetAttribute("HP") :: number?) or 100
		if cRoot and hp > 0 then
			local delta = cRoot.Position - myRoot.Position
			local dist = delta.Magnitude
			if dist <= 95 then
				local align = cam.CFrame.LookVector:Dot(delta.Unit)
				if align > 0.15 then
					local score = dist * (1.5 - align)
					if score < bestScore then
						bestScore = score
						bestModel = cand
					end
				end
			end
		end
	end

	if bestModel then
		lockedTarget = bestModel
		local hl = Instance.new("Highlight")
		hl.Name = "PrimateLockHighlight"
		hl.FillTransparency = 0.82
		hl.OutlineTransparency = 0.05
		hl.FillColor = Color3.fromRGB(255, 195, 65)
		hl.OutlineColor = Color3.fromRGB(255, 210, 75)
		hl.Adornee = bestModel
		hl.Parent = bestModel
		lockHighlight = hl
	end

	return lockedTarget
end

function PrimateCamera.init()
	RunService.RenderStepped:Connect(function(dt: number)
		local char = localPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local myRoot = getRoot(char)
		local cam = Workspace.CurrentCamera
		if not char or not hum or not myRoot or not cam then
			return
		end

		local state = (char:GetAttribute("LocomotionState") :: string?) or "GroundedBipedal"
		local targetOffset = Vector3.new(1.75, 1.4, 0)
		if state == "TailHang" then
			targetOffset = Vector3.new(1.75, -1.6, 0)
		elseif state == "SurfaceCling" or state == "BladeAnchorClimb" then
			targetOffset = Vector3.new(2.2, 1.8, 0)
		elseif state == "CartwheelBlitz" then
			targetOffset = Vector3.new(0, 1.6, 0)
		end
		hum.CameraOffset = hum.CameraOffset:Lerp(targetOffset, math.clamp(dt * 10, 0, 1))

		-- Soft camera tracking + character orientation toward lock-on target
		local target = PrimateCamera.getLockedTarget()
		local targetRoot = getRoot(target)
		if targetRoot then
			if (targetRoot.Position - myRoot.Position).Magnitude > 110 then
				PrimateCamera.clearLockOn()
				return
			end
			local camPos = cam.CFrame.Position
			local aimPoint = targetRoot.Position + Vector3.new(0, 1.2, 0)
			local desiredCam = CFrame.lookAt(camPos, aimPoint)
			cam.CFrame = cam.CFrame:Lerp(desiredCam, math.clamp(dt * 7.5, 0, 1))
		end
	end)
end

return PrimateCamera
