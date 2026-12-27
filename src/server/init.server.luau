--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GravityMath = require(ReplicatedStorage.Shared.GravityMath)

print(
	`[Relativity Server] Gravity kernel initialized ({#GravityMath.CUBE_ROTATIONS} cube orientations).`
)
