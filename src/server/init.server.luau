--!strict

local Players = game:GetService("Players")

local CombatService = require(script.CombatService)
local CorpseService = require(script.CorpseService)
local KingdomAIService = require(script.KingdomAIService)
local MerchantService = require(script.MerchantService)
local NetServer = require(script.NetServer)
local PeaceDirectorService = require(script.PeaceDirectorService)
local PlayerDataService = require(script.PlayerDataService)
local WorldBuilderService = require(script.WorldBuilderService)

-- Deterministic MONKEYLANDER Server Bootstrap
NetServer.init()
WorldBuilderService.buildWorld()
PlayerDataService.init()
CorpseService.init()
CombatService.init()
PeaceDirectorService.init()
MerchantService.init()
KingdomAIService.init()

for _, player in Players:GetPlayers() do
	task.spawn(PlayerDataService.loadPlayer, player)
end
Players.PlayerAdded:Connect(function(player: Player)
	PlayerDataService.loadPlayer(player)
end)

print("[MONKEYLANDER] Facility 07 initialized. FARMER-7 status: PRODUCTION SATISFACTORY.")
