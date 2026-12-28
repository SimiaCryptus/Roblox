--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local EscherCamera = require(script.EscherCamera)
local GravityController = require(script.GravityController)
local HudController = require(script.HudController)
local PerceptionFX = require(script.PerceptionFX)
local Types = require(ReplicatedStorage.Shared.Types)

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
end)

local localPlayer = Players.LocalPlayer
local cameraController = EscherCamera.new()
local perceptionController = PerceptionFX.new()

local function firePlayerAction(actionName: string, payload: any?)
	local remotes = ReplicatedStorage:FindFirstChild("RelativityRemotes")
	if remotes then
		local actionRemote = remotes:FindFirstChild("PlayerAction")
		if actionRemote and actionRemote:IsA("RemoteEvent") then
			actionRemote:FireServer(actionName, payload)
		end
	end
end

local gravityController = GravityController.new(cameraController, function(newDown: Types.UnitAxis)
	perceptionController:playGravityShiftCue()
	firePlayerAction("SyncDownAxis", newDown)
end)

local hudController = HudController.new(cameraController, gravityController)

-- Bridge canonical Roblox Tool activations (both native Tool.Activated and left-click while equipped in Physics state)
local lastAbilityFireClock = 0.0

local function triggerEquippedAbilityTool(tool: Tool)
	local now = os.clock()
	if now - lastAbilityFireClock < 0.25 then
		return
	end
	lastAbilityFireClock = now

	local abilityId = tool:GetAttribute("AbilityId")
	if typeof(abilityId) ~= "string" then
		return
	end

	local aimPos: Vector3? = nil
	local aimNormal: Vector3? = nil
	local cam = Workspace.CurrentCamera
	local char = localPlayer.Character
	if cam and char then
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		local exclude: { Instance } = { char }
		local fx = Workspace:FindFirstChild("PerceptionFX")
		if fx then
			table.insert(exclude, fx)
		end
		rayParams.FilterDescendantsInstances = exclude
		rayParams.IgnoreWater = true

		local hit = Workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 68.0, rayParams)
		if hit then
			aimPos = hit.Position
			aimNormal = hit.Normal
		end
	end

	firePlayerAction("ActivateAbilityTool", {
		abilityId = abilityId,
		aimPos = aimPos,
		aimNormal = aimNormal,
	})
end

local function bindCharacterTools(character: Model)
	local function connectTool(inst: Instance)
		if inst:IsA("Tool") and inst:GetAttribute("IsRelativityAbility") == true then
			inst.Activated:Connect(function()
				triggerEquippedAbilityTool(inst)
			end)
		end
	end
	for _, child in character:GetChildren() do
		connectTool(child)
	end
	character.ChildAdded:Connect(connectTool)
end

if localPlayer.Character then
	bindCharacterTools(localPlayer.Character)
end
localPlayer.CharacterAdded:Connect(bindCharacterTools)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if
		input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		local char = localPlayer.Character
		if char then
			local equippedTool = char:FindFirstChildOfClass("Tool")
			if equippedTool and equippedTool:GetAttribute("IsRelativityAbility") == true then
				triggerEquippedAbilityTool(equippedTool)
			end
		end
	end
end)

cameraController:start()
gravityController:start()
perceptionController:start()
hudController:start()
