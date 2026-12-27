--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EscherCamera = require(script.EscherCamera)
local GravityController = require(script.GravityController)
local HudController = require(script.HudController)
local PerceptionFX = require(script.PerceptionFX)
local Types = require(ReplicatedStorage.Shared.Types)

local cameraController = EscherCamera.new()
local perceptionController = PerceptionFX.new()

local gravityController = GravityController.new(cameraController, function(newDown: Types.UnitAxis)
	perceptionController:playGravityShiftCue()
	local remotes = ReplicatedStorage:FindFirstChild("RelativityRemotes")
	if remotes then
		local actionRemote = remotes:FindFirstChild("PlayerAction")
		if actionRemote and actionRemote:IsA("RemoteEvent") then
			actionRemote:FireServer("SyncDownAxis", newDown)
		end
	end
end)

local hudController = HudController.new(cameraController, gravityController)

cameraController:start()
gravityController:start()
perceptionController:start()
hudController:start()
