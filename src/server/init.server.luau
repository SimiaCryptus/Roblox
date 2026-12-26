--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Hello = require(ReplicatedStorage.Shared.Hello)

print("[Server]", Hello.greet("Roblox Server"))
