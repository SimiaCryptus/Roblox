--!strict

local EscherCamera = require(script.EscherCamera)
local GravityController = require(script.GravityController)

local cameraController = EscherCamera.new()
local gravityController = GravityController.new(cameraController)

cameraController:start()
gravityController:start()
