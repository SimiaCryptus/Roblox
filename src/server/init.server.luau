--!strict

local MatchService = require(script.MatchService)
local WardenService = require(script.WardenService)

local matchService = MatchService.new(20261227)
matchService:setWardenHooks(WardenService.createHooks())
matchService:start()
