--!strict

local CombatController = require(script.CombatController)
local HUDController = require(script.HUDController)
local LocomotionController = require(script.LocomotionController)
local NetClient = require(script.NetClient)
local PrimateCamera = require(script.PrimateCamera)
local RigAnimator = require(script.RigAnimator)
local TerminalUIController = require(script.TerminalUIController)

-- Deterministic MONKEYLANDER Client Bootstrap
NetClient.init()
PrimateCamera.init()
LocomotionController.init()
CombatController.init()
RigAnimator.init()
HUDController.init()
TerminalUIController.init()

print(
	"[MONKEYLANDER Client] Primate locomotion, 6-limb sword channels, and FARMER-7 terminal link online."
)
