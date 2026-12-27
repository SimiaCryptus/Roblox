--!strict

local AABB = require("./AABB")
local Config = require("../Config")
local Coordinates = require("../math/Coordinates")
local Types = require("../Types")

type Box2D = AABB.Box2D
type PlayerInput = Types.PlayerInput
type PlayerState = Types.PlayerState
type TileKind = Types.TileKind

export type TileLookup = (colS: number, rowY: number) -> TileKind

export type BumpedBlock = {
	colS: number,
	rowY: number,
	kind: TileKind,
}

export type KinematicStepResult = {
	s: number,
	y: number,
	vs: number,
	vy: number,
	onGround: boolean,
	hitWallLeft: boolean,
	hitWallRight: boolean,
	hitHazard: boolean,
	standingOnOneWayOnly: boolean,
	bumpedBlocks: { BumpedBlock },
}

local PlatformerPhysics = {}

function PlatformerPhysics.isSolidTile(kind: TileKind): boolean
	return kind == "Ground"
		or kind == "Brick"
		or kind == "Question"
		or kind == "UsedBlock"
		or kind == "Monolith"
		or kind == "Hazard"
end

local function moveToward(current: number, target: number, maxDelta: number): number
	if current < target then
		return math.min(target, current + maxDelta)
	elseif current > target then
		return math.max(target, current - maxDelta)
	end
	return target
end

-- Pure 2D AABB tile collision solver shared by both the player and slice entities
function PlatformerPhysics.stepBody(
	s: number,
	y: number,
	vs: number,
	vy: number,
	width: number,
	height: number,
	dt: number,
	allowOneWay: boolean,
	getTile: TileLookup
): KinematicStepResult
	local halfW = width * 0.5
	local hitWallLeft = false
	local hitWallRight = false
	local hitHazard = false
	local bumpedBlocks: { BumpedBlock } = {}

	-- 1. Horizontal movement & solid tile resolution
	local nextS = s + vs * dt
	local eps = 0.02
	local minRowH = math.floor(y + eps)
	local maxRowH = math.floor(y + height - eps)

	if vs > 0 then
		local minCol = math.floor((s - halfW) + 0.5)
		local maxCol = math.floor((nextS + halfW) + 0.5)
		for col = minCol, maxCol do
			local tileLeft = col - 0.5
			if nextS + halfW > tileLeft and s + halfW <= tileLeft + 0.25 then
				for row = minRowH, maxRowH do
					local kind = getTile(col, row)
					if PlatformerPhysics.isSolidTile(kind) then
						nextS = tileLeft - halfW
						vs = 0
						hitWallRight = true
						if kind == "Hazard" then
							hitHazard = true
						end
						break
					end
				end
			end
			if hitWallRight then
				break
			end
		end
	elseif vs < 0 then
		local minCol = math.floor((nextS - halfW) + 0.5)
		local maxCol = math.floor((s + halfW) + 0.5)
		for col = maxCol, minCol, -1 do
			local tileRight = col + 0.5
			if nextS - halfW < tileRight and s - halfW >= tileRight - 0.25 then
				for row = minRowH, maxRowH do
					local kind = getTile(col, row)
					if PlatformerPhysics.isSolidTile(kind) then
						nextS = tileRight + halfW
						vs = 0
						hitWallLeft = true
						if kind == "Hazard" then
							hitHazard = true
						end
						break
					end
				end
			end
			if hitWallLeft then
				break
			end
		end
	end

	-- 2. Vertical movement & floor / one-way / ceiling resolution
	local nextY = y + vy * dt
	local onGround = false
	local standingOnSolid = false
	local standingOnOneWay = false

	local minColV = math.floor((nextS - halfW + eps) + 0.5)
	local maxColV = math.floor((nextS + halfW - eps) + 0.5)

	if vy <= 0 then
		local startRow = math.floor(y + 0.05)
		local endRow = math.floor(nextY - 0.05)
		local bestFloorTop: number? = nil

		for row = startRow, endRow, -1 do
			local tileTop = row + 1.0
			if y >= tileTop - 0.20 and nextY <= tileTop then
				for col = minColV, maxColV do
					local kind = getTile(col, row)
					if PlatformerPhysics.isSolidTile(kind) then
						if bestFloorTop == nil or tileTop >= bestFloorTop then
							bestFloorTop = tileTop
							standingOnSolid = true
							if kind == "Hazard" then
								hitHazard = true
							end
						end
					elseif allowOneWay and kind == "OneWay" and y >= tileTop - 0.08 then
						if bestFloorTop == nil or tileTop >= bestFloorTop then
							bestFloorTop = tileTop
							standingOnOneWay = true
						end
					end
				end
			end
			if bestFloorTop ~= nil then
				break
			end
		end

		if bestFloorTop ~= nil then
			nextY = bestFloorTop
			vy = 0
			onGround = true
		end
	else
		local headPrev = y + height
		local headNext = nextY + height
		local startRow = math.floor(headPrev - 0.05)
		local endRow = math.floor(headNext)
		local lowestCeilingBottom: number? = nil

		for row = startRow, endRow do
			local tileBottom = row
			if headPrev <= tileBottom + 0.25 and headNext > tileBottom then
				for col = minColV, maxColV do
					local kind = getTile(col, row)
					if PlatformerPhysics.isSolidTile(kind) then
						if lowestCeilingBottom == nil or tileBottom <= lowestCeilingBottom then
							lowestCeilingBottom = tileBottom
							table.insert(bumpedBlocks, {
								colS = col,
								rowY = row,
								kind = kind,
							})
							if kind == "Hazard" then
								hitHazard = true
							end
						end
					end
				end
			end
			if lowestCeilingBottom ~= nil then
				break
			end
		end

		if lowestCeilingBottom ~= nil then
			nextY = lowestCeilingBottom - height
			vy = 0
		end
	end

	return {
		s = nextS,
		y = nextY,
		vs = vs,
		vy = vy,
		onGround = onGround,
		hitWallLeft = hitWallLeft,
		hitWallRight = hitWallRight,
		hitHazard = hitHazard,
		standingOnOneWayOnly = onGround and standingOnOneWay and not standingOnSolid,
		bumpedBlocks = bumpedBlocks,
	}
end

-- Checks whether there is supporting ground or a OneWay tile just below (s, footY)
function PlatformerPhysics.hasGroundAt(s: number, footY: number, getTile: TileLookup): boolean
	local col = math.floor(s + 0.5)
	local rowBelow = math.floor(footY - 0.15)
	local kind = getTile(col, rowBelow)
	return PlatformerPhysics.isSolidTile(kind) or kind == "OneWay"
end

-- Checks whether there is any floor within maxDropTiles below footY (false = open pit/chasm)
function PlatformerPhysics.hasFloorWithinDrop(
	s: number,
	footY: number,
	maxDropTiles: number,
	getTile: TileLookup
): boolean
	local col = math.floor(s + 0.5)
	local topRow = math.floor(footY - 0.15)
	for row = topRow, topRow - maxDropTiles, -1 do
		local kind = getTile(col, row)
		if PlatformerPhysics.isSolidTile(kind) or kind == "OneWay" then
			return true
		end
	end
	return false
end

export type PlayerStepOutcome = {
	jumped: boolean,
	usedMultiJump: boolean,
	hitHazard: boolean,
	fellInPit: boolean,
	bumpedBlocks: { BumpedBlock },
}

-- Advances the player's Mario-style 2D platforming state by dt seconds
function PlatformerPhysics.stepPlayer(
	player: PlayerState,
	input: PlayerInput,
	dt: number,
	getTile: TileLookup
): PlayerStepOutcome
	-- Timers
	if player.invulnTimer > 0 then
		player.invulnTimer = math.max(0, player.invulnTimer - dt)
	end
	if player.flagCooldownTimer > 0 then
		player.flagCooldownTimer = math.max(0, player.flagCooldownTimer - dt)
	end
	if player.dropThroughTimer > 0 then
		player.dropThroughTimer = math.max(0, player.dropThroughTimer - dt)
	end

	if player.onGround then
		player.coyoteTimer = Config.COYOTE_TIME
	else
		player.coyoteTimer = math.max(0, player.coyoteTimer - dt)
	end

	if input.jumpPressed then
		player.jumpBufferTimer = Config.JUMP_BUFFER_TIME
	else
		player.jumpBufferTimer = math.max(0, player.jumpBufferTimer - dt)
	end

	-- Screen-relative horizontal movement along active slice s
	local screenSign = Coordinates.screenRightSign(player.cameraFacing)
	local clampedInput = math.clamp(input.moveScreenX, -1, 1)
	local moveDirS = clampedInput * screenSign
	if math.abs(moveDirS) > 0.05 then
		player.facingDir = if moveDirS > 0 then 1 else -1
	end

	-- Speed & jump modifiers from active powerups (SuperSpeed & Invincible)
	local speedMult = 1.0
	local accelMult = 1.0
	local jumpMult = 1.0
	if player.powerups.superSpeedTimer > 0 then
		speedMult *= Config.SUPERSPEED_MULTIPLIER
		accelMult *= 1.6
		jumpMult *= 1.12
	end
	if player.powerups.invincibleTimer > 0 then
		speedMult *= Config.INVINCIBLE_SPEED_MULTIPLIER
		accelMult *= 1.2
	end

	local targetSpeed = moveDirS * (Config.MAX_RUN_SPEED * speedMult)
	if player.onGround then
		if math.abs(moveDirS) < 0.01 then
			player.vs = moveToward(player.vs, 0, Config.MOVE_DECEL_GROUND * dt)
		elseif (player.vs * targetSpeed) < 0 then
			player.vs = moveToward(player.vs, targetSpeed, Config.MOVE_SKID_ACCEL * accelMult * dt)
		else
			player.vs =
				moveToward(player.vs, targetSpeed, Config.MOVE_ACCEL_GROUND * accelMult * dt)
		end
	else
		if math.abs(moveDirS) < 0.01 then
			player.vs = moveToward(player.vs, 0, Config.MOVE_DECEL_AIR * dt)
		else
			player.vs = moveToward(player.vs, targetSpeed, Config.MOVE_ACCEL_AIR * accelMult * dt)
		end
	end

	-- Probe if standing exclusively on a OneWay platform for Down+Jump drop-through
	local jumped = false
	local usedMultiJump = false
	if input.dropHeld and input.jumpPressed and player.onGround then
		local col = math.floor(player.s + 0.5)
		local rowBelow = math.floor(player.y - 0.1)
		if getTile(col, rowBelow) == "OneWay" then
			player.dropThroughTimer = 0.20
			player.onGround = false
			player.coyoteTimer = 0
			player.jumpBufferTimer = 0
		end
	end

	-- Coyote + Jump-Buffered Jump, OR Unlimited Mid-Air Multi-Jump when MultiJump powerup is active!
	if player.jumpBufferTimer > 0 and player.coyoteTimer > 0 then
		player.vy = Config.JUMP_VELOCITY * jumpMult
		player.onGround = false
		player.coyoteTimer = 0
		player.jumpBufferTimer = 0
		jumped = true
	elseif input.jumpPressed and not player.onGround and player.powerups.multiJumpTimer > 0 then
		player.vy = Config.JUMP_VELOCITY * 0.92 * jumpMult
		player.jumpBufferTimer = 0
		jumped = true
		usedMultiJump = true
	end

	-- Variable-height gravity (faster descent & early jump-release cut)
	local gravity = Config.GRAVITY_DOWN
	if player.vy > 0 then
		if input.jumpHeld then
			gravity = Config.GRAVITY_UP
		else
			gravity = Config.GRAVITY_DOWN * 2.15
		end
	end
	player.vy = math.max(-Config.MAX_FALL_SPEED, player.vy - gravity * dt)

	local step = PlatformerPhysics.stepBody(
		player.s,
		player.y,
		player.vs,
		player.vy,
		player.width,
		player.height,
		dt,
		player.dropThroughTimer <= 0,
		getTile
	)

	player.s = step.s
	player.y = step.y
	player.vs = step.vs
	player.vy = step.vy
	player.onGround = step.onGround

	if player.onGround then
		player.stompCombo = 0
	end

	return {
		jumped = jumped,
		usedMultiJump = usedMultiJump,
		hitHazard = step.hitHazard,
		fellInPit = player.y < Config.PIT_DEATH_Y,
		bumpedBlocks = step.bumpedBlocks,
	}
end

function PlatformerPhysics.getPlayerBox(player: PlayerState): Box2D
	return AABB.fromFootCenter(player.s, player.y, player.width, player.height)
end

return PlatformerPhysics
