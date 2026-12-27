--!strict

local Config = require("../src/shared/Config")
local Coordinates = require("../src/shared/math/Coordinates")
local PlatformerPhysics = require("../src/shared/physics/PlatformerPhysics")
local Types = require("../src/shared/Types")

type PlayerInput = Types.PlayerInput
type PlayerState = Types.PlayerState
type TileKind = Types.TileKind

export type TestCase = {
	name: string,
	fn: () -> (),
}

local function makeTestPlayer(s: number, y: number): PlayerState
	return {
		sliceId = Coordinates.horizontalSlice(0),
		s = s,
		y = y,
		vs = 0,
		vy = 0,
		width = Config.PLAYER_WIDTH,
		height = Config.PLAYER_HEIGHT,
		onGround = true,
		coyoteTimer = Config.COYOTE_TIME,
		jumpBufferTimer = 0,
		dropThroughTimer = 0,
		facingDir = 1,
		cameraFacing = 0,
		health = Config.PLAYER_MAX_HEALTH,
		maxHealth = Config.PLAYER_MAX_HEALTH,
		invulnTimer = 0,
		flagCooldownTimer = 0,
		coins = 0,
		score = 0,
		stompCombo = 0,
		mode = "Play2D",
		overlappingFlag = nil,
		lastSafeIx = 0,
		lastSafeIz = 0,
		lastSafeGroundY = 3,
		visitedIntersections = {},
		reachedLandmarks = {},
		powerups = {
			isBig = false,
			hasFireball = false,
			fireCooldownTimer = 0,
			invincibleTimer = 0,
			hasMultiJump = false,
			hasSuperSpeed = false,
		},
	}
end

local function neutralInput(): PlayerInput
	return {
		moveScreenX = 0,
		jumpHeld = false,
		jumpPressed = false,
		dropHeld = false,
		interactPressed = false,
		orbitDirectionPreference = nil,
	}
end

local tests: { TestCase } = {
	{
		name = "Holding jump reaches significantly higher apex than tapping jump",
		fn = function()
			local flatFloor = function(_col: number, row: number): TileKind
				if row <= 3 then
					return "Ground"
				end
				return "Empty"
			end

			-- Tap jump (hold for only 1 tick)
			local tapPlayer = makeTestPlayer(0, 4)
			local tapMaxY = tapPlayer.y
			for tick = 1, 60 do
				local inp = neutralInput()
				if tick == 1 then
					inp.jumpPressed = true
					inp.jumpHeld = true
				end
				PlatformerPhysics.stepPlayer(tapPlayer, inp, 1 / 60, flatFloor)
				tapMaxY = math.max(tapMaxY, tapPlayer.y)
			end

			-- Full hold jump
			local holdPlayer = makeTestPlayer(0, 4)
			local holdMaxY = holdPlayer.y
			for tick = 1, 60 do
				local inp = neutralInput()
				inp.jumpPressed = (tick == 1)
				inp.jumpHeld = true
				PlatformerPhysics.stepPlayer(holdPlayer, inp, 1 / 60, flatFloor)
				holdMaxY = math.max(holdMaxY, holdPlayer.y)
			end

			assert(
				holdMaxY > tapMaxY + 1.2,
				`Expected hold apex ({holdMaxY}) >> tap apex ({tapMaxY})`
			)
			assert(
				holdMaxY >= 7.8,
				`Expected full jump to clear ~4 tiles above y=4, got {holdMaxY}`
			)
		end,
	},
	{
		name = "Coyote time permits jumping briefly after walking off a ledge",
		fn = function()
			local ledgeWorld = function(col: number, row: number): TileKind
				if col <= 0 and row <= 3 then
					return "Ground"
				end
				return "Empty"
			end

			local player = makeTestPlayer(0.45, 4)
			-- Run off the ledge until airborne, then wait 2 airborne frames (< COYOTE_TIME)
			for _ = 1, 20 do
				local inp = neutralInput()
				inp.moveScreenX = 1
				PlatformerPhysics.stepPlayer(player, inp, 1 / 60, ledgeWorld)
				if not player.onGround then
					break
				end
			end
			assert(not player.onGround, "Player should be airborne past ledge")

			for _ = 1, 2 do
				local inp = neutralInput()
				inp.moveScreenX = 1
				PlatformerPhysics.stepPlayer(player, inp, 1 / 60, ledgeWorld)
			end
			assert(not player.onGround, "Player should remain airborne during coyote delay")

			-- Now press jump within coyote window
			local jumpInp = neutralInput()
			jumpInp.moveScreenX = 1
			jumpInp.jumpPressed = true
			jumpInp.jumpHeld = true
			local outcome = PlatformerPhysics.stepPlayer(player, jumpInp, 1 / 60, ledgeWorld)
			assert(outcome.jumped == true, "Expected coyote jump to succeed")
			assert(player.vy > 15, "Expected upward jump velocity")
		end,
	},
	{
		name = "Solid wall stops horizontal travel and OneWay platform supports landing + drop-through",
		fn = function()
			local testMap = function(col: number, row: number): TileKind
				if row <= 1 then
					return "Ground"
				end
				if col == 4 and row >= 2 and row <= 6 then
					return "Monolith"
				end
				if col >= -2 and col <= 2 and row == 4 then
					return "OneWay"
				end
				return "Empty"
			end

			-- Test landing on OneWay platform at row=4 (top = 5.0)
			local player = makeTestPlayer(0, 5.5)
			player.onGround = false
			for _ = 1, 30 do
				PlatformerPhysics.stepPlayer(player, neutralInput(), 1 / 60, testMap)
			end
			assert(
				player.onGround and math.abs(player.y - 5.0) < 1e-4,
				`Expected landing on OneWay y=5, got {player.y}`
			)

			-- Drop through OneWay platform with Down + Jump
			local dropInp = neutralInput()
			dropInp.dropHeld = true
			dropInp.jumpPressed = true
			PlatformerPhysics.stepPlayer(player, dropInp, 1 / 60, testMap)
			for _ = 1, 45 do
				PlatformerPhysics.stepPlayer(player, neutralInput(), 1 / 60, testMap)
			end
			assert(
				player.onGround and math.abs(player.y - 2.0) < 1e-4,
				`Expected drop to ground y=2, got {player.y}`
			)

			-- Run right into solid Monolith at col=4 (left face = 3.5)
			for _ = 1, 60 do
				local runInp = neutralInput()
				runInp.moveScreenX = 1
				PlatformerPhysics.stepPlayer(player, runInp, 1 / 60, testMap)
			end
			local expectedMaxS = 3.5 - (player.width * 0.5)
			assert(
				math.abs(player.s - expectedMaxS) < 0.02,
				`Expected stop at monolith {expectedMaxS}, got {player.s}`
			)
		end,
	},
}

return tests
