--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

type EffectiveObbyLoadout = Types.EffectiveObbyLoadout

local ObbyController = {}

function ObbyController.new()
	local localPlayer = Players.LocalPlayer
	local activeLoadout: EffectiveObbyLoadout? = nil
	local airJumpsRemaining = 0
	local lastDoubleJumpClock = 0.0
	local savedFogEnd = Lighting.FogEnd
	local savedFogStart = Lighting.FogStart
	local savedFogColor = Lighting.FogColor
	local fogOverridden = false
	local tremorClock = 0.0

	local function restoreLightingAndCamera()
		if fogOverridden then
			Lighting.FogEnd = savedFogEnd
			Lighting.FogStart = savedFogStart
			Lighting.FogColor = savedFogColor
			fogOverridden = false
		end
		local char = if localPlayer ~= nil then localPlayer.Character else nil
		local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
		if hum ~= nil then
			hum.CameraOffset = Vector3.zero
		end
	end

	-- Knight's L-Vault Double-Hop passive
	UserInputService.JumpRequest:Connect(function()
		local loadout = activeLoadout
		if loadout == nil or loadout.extraAirJumps <= 0 then
			return
		end
		local char = if localPlayer ~= nil then localPlayer.Character else nil
		local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
		local root = if char ~= nil then char:FindFirstChild("HumanoidRootPart") else nil
		if hum == nil or root == nil or not root:IsA("BasePart") then
			return
		end

		local state = hum:GetState()
		local airborne = (
			state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
		)
		local now = os.clock()
		if airborne and airJumpsRemaining > 0 and (now - lastDoubleJumpClock) > 0.22 then
			airJumpsRemaining -= 1
			lastDoubleJumpClock = now
			local curVel = root.AssemblyLinearVelocity
			local moveDir = hum.MoveDirection
			local boostY = math.sqrt(2 * 196.2 * (loadout.jumpHeight * 0.62))
			root.AssemblyLinearVelocity = Vector3.new(
				curVel.X * 0.5 + moveDir.X * (loadout.walkSpeed * 1.15),
				math.max(curVel.Y, boostY),
				curVel.Z * 0.5 + moveDir.Z * (loadout.walkSpeed * 1.15)
			)
		end
	end)

	-- RenderStepped loop for air-jump recharge, Bishop/Queen Feather Glide, and TremorStep debuff
	RunService.RenderStepped:Connect(function(dt: number)
		local loadout = activeLoadout
		if loadout == nil then
			return
		end
		local char = if localPlayer ~= nil then localPlayer.Character else nil
		local hum = if char ~= nil then char:FindFirstChildOfClass("Humanoid") else nil
		local root = if char ~= nil then char:FindFirstChild("HumanoidRootPart") else nil
		if hum == nil or root == nil or not root:IsA("BasePart") then
			return
		end

		if hum.FloorMaterial ~= Enum.Material.Air then
			airJumpsRemaining = loadout.extraAirJumps
		else
			-- Feather Glide when descending and holding Jump
			if
				loadout.glideFallMultiplier < 0.98
				and UserInputService:IsKeyDown(Enum.KeyCode.Space)
			then
				local vel = root.AssemblyLinearVelocity
				local maxSink = -26.0 * loadout.glideFallMultiplier
				if vel.Y < maxSink then
					root.AssemblyLinearVelocity = Vector3.new(vel.X, maxSink, vel.Z)
				end
			end
		end

		-- TremorStep debuff subtle camera shake
		if loadout.cameraTremor > 0 then
			tremorClock += dt * 16.0
			local amp = loadout.cameraTremor
			hum.CameraOffset = Vector3.new(
				math.sin(tremorClock * 1.3) * amp * 0.45,
				math.cos(tremorClock * 1.9) * amp * 0.35,
				0
			)
		end
	end)

	local self = {}

	function self.activateLoadout(loadout: EffectiveObbyLoadout)
		activeLoadout = loadout
		airJumpsRemaining = loadout.extraAirJumps

		if loadout.fogMaxDistance ~= nil then
			if not fogOverridden then
				savedFogEnd = Lighting.FogEnd
				savedFogStart = Lighting.FogStart
				savedFogColor = Lighting.FogColor
				fogOverridden = true
			end
			Lighting.FogStart = 12
			Lighting.FogEnd = loadout.fogMaxDistance
			Lighting.FogColor = Color3.fromRGB(32, 36, 52)
		else
			restoreLightingAndCamera()
		end
	end

	function self.deactivate()
		activeLoadout = nil
		airJumpsRemaining = 0
		restoreLightingAndCamera()
	end

	return self
end

return ObbyController
