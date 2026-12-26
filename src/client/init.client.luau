--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Hello = require(ReplicatedStorage.Shared.Hello)

print("[Client]", Hello.greet("Roblox Client"))
