--!strict

local GyroidConfig = require("./GyroidConfig")
local Types = require("./Types")
local Vec3 = require("./Vec3")

type Vec3 = Types.Vec3
type Role = Types.Role
type MutatorId = Types.MutatorId
type MatchPhase = Types.MatchPhase

export type CodecParticipant = {
	id: string,
	name: string,
	isBot: boolean,
	role: Role,
	score: number,
	streak: number,
	mult: number,
	jackpot: number,
	immune: boolean,
	grounded: boolean,
	pos: Vec3,
	vel: Vec3,
	up: Vec3,
	fwd: Vec3,
}

export type WorldSnapshotData = {
	phase: MatchPhase,
	mutatorId: MutatorId,
	phaseTimer: number,
	elapsedRoundTime: number,
	trackSeed: number,
	totalCoins: number,
	inactiveCoins: { [number]: boolean },
	participants: { CodecParticipant },
}

local SnapshotCodec = {}

local function mutatorToIndex(mutId: MutatorId): number
	for i, candidate in GyroidConfig.MutatorOrder do
		if candidate == mutId then
			return i
		end
	end
	return 1
end

local function indexToMutator(idx: number): MutatorId
	return GyroidConfig.MutatorOrder[idx] or "Standard"
end

local function parseCompactId(id: string): (number, number, string)
	local botNum = string.match(id, "^bot_(%d+)$")
	if botNum ~= nil then
		local parsed = tonumber(botNum)
		if parsed ~= nil then
			return 0, parsed, ""
		end
	end

	local playerNum = string.match(id, "^player_(%-?%d+)$")
	if playerNum ~= nil then
		local parsed = tonumber(playerNum)
		if parsed ~= nil then
			return 1, parsed, ""
		end
	end

	local trimmed = string.sub(id, 1, 16)
	return 2, 0, trimmed
end

local function quantizeI8Unit(x: number): number
	return math.clamp(math.round(x * 127), -127, 127)
end

local function quantizeVelI16(v: number): number
	return math.clamp(math.round(v * 20), -32767, 32767)
end

type PreparedId = {
	kind: number,
	num: number,
	str: string,
}

-- Packs a full world snapshot into a compact binary buffer (< 400 bytes for 6 participants,
-- < 800 bytes for 12 participants) so UnreliableRemoteEvent never exceeds its 900-byte MTU limit.
function SnapshotCodec.encode(snapshot: WorldSnapshotData): buffer
	local coinBytes = math.ceil(math.max(0, snapshot.totalCoins) / 8)
	local count = math.min(#snapshot.participants, 12)

	-- Compute exact buffer byte size first
	local preparedIds: { PreparedId } = {}
	local preparedNames: { string } = {}
	local totalBytes = 16 + coinBytes

	for i = 1, count do
		local p = snapshot.participants[i]
		local kind, numId, rawStr = parseCompactId(p.id)
		local shortName = string.sub(p.name, 1, 16)
		preparedIds[i] = { kind = kind, num = numId, str = rawStr }
		preparedNames[i] = shortName

		local idBytes = if kind == 2 then (2 + #rawStr) else 9
		totalBytes += idBytes + (1 + #shortName) + 35
	end

	local buf = buffer.create(totalBytes)
	local cursor = 0

	local phaseBit = if snapshot.phase == "Intermission" then 1 else 0
	local mutIdx = mutatorToIndex(snapshot.mutatorId)
	buffer.writeu8(buf, cursor, phaseBit + mutIdx * 4)
	cursor += 1

	buffer.writeu8(buf, cursor, count)
	cursor += 1

	buffer.writeu16(buf, cursor, snapshot.totalCoins)
	cursor += 2

	buffer.writef32(buf, cursor, snapshot.phaseTimer)
	cursor += 4

	buffer.writef32(buf, cursor, snapshot.elapsedRoundTime)
	cursor += 4

	buffer.writeu32(buf, cursor, math.clamp(math.floor(snapshot.trackSeed), 0, 4294967295))
	cursor += 4

	-- Pack inactive coin flags into a 1-bit-per-coin bitset (140 coins = 18 bytes!)
	for b = 0, coinBytes - 1 do
		local byteVal = 0
		for bit = 0, 7 do
			local coinId = b * 8 + bit + 1
			if snapshot.inactiveCoins[coinId] then
				byteVal += bit32.lshift(1, bit)
			end
		end
		buffer.writeu8(buf, cursor, byteVal)
		cursor += 1
	end

	for i = 1, count do
		local p = snapshot.participants[i]
		local idRec = preparedIds[i]
		local shortName = preparedNames[i]

		buffer.writeu8(buf, cursor, idRec.kind)
		cursor += 1
		if idRec.kind == 2 then
			buffer.writeu8(buf, cursor, #idRec.str)
			cursor += 1
			if #idRec.str > 0 then
				buffer.writestring(buf, cursor, idRec.str)
				cursor += #idRec.str
			end
		else
			buffer.writef64(buf, cursor, idRec.num)
			cursor += 8
		end

		buffer.writeu8(buf, cursor, #shortName)
		cursor += 1
		if #shortName > 0 then
			buffer.writestring(buf, cursor, shortName)
			cursor += #shortName
		end

		local flags = 0
		if p.isBot then
			flags += 1
		end
		if p.role == "Chaser" then
			flags += 2
		end
		if p.immune then
			flags += 4
		end
		if p.grounded then
			flags += 8
		end
		buffer.writeu8(buf, cursor, flags)
		cursor += 1

		buffer.writeu32(buf, cursor, math.clamp(math.floor(p.score + 0.5), 0, 4294967295))
		cursor += 4
		buffer.writeu16(buf, cursor, math.clamp(math.floor(p.streak + 0.5), 0, 65535))
		cursor += 2
		buffer.writeu16(buf, cursor, math.clamp(math.round(p.mult * 100), 100, 65535))
		cursor += 2
		buffer.writeu16(buf, cursor, math.clamp(math.floor(p.jackpot + 0.5), 0, 65535))
		cursor += 2

		buffer.writef32(buf, cursor, p.pos.x)
		buffer.writef32(buf, cursor + 4, p.pos.y)
		buffer.writef32(buf, cursor + 8, p.pos.z)
		cursor += 12

		buffer.writei16(buf, cursor, quantizeVelI16(p.vel.x))
		buffer.writei16(buf, cursor + 2, quantizeVelI16(p.vel.y))
		buffer.writei16(buf, cursor + 4, quantizeVelI16(p.vel.z))
		cursor += 6

		buffer.writei8(buf, cursor, quantizeI8Unit(p.up.x))
		buffer.writei8(buf, cursor + 1, quantizeI8Unit(p.up.y))
		buffer.writei8(buf, cursor + 2, quantizeI8Unit(p.up.z))
		cursor += 3

		buffer.writei8(buf, cursor, quantizeI8Unit(p.fwd.x))
		buffer.writei8(buf, cursor + 1, quantizeI8Unit(p.fwd.y))
		buffer.writei8(buf, cursor + 2, quantizeI8Unit(p.fwd.z))
		cursor += 3
	end

	return buf
end

function SnapshotCodec.decode(buf: buffer): WorldSnapshotData
	local cursor = 0
	local headerByte = buffer.readu8(buf, cursor)
	cursor += 1

	local phase: MatchPhase = if bit32.band(headerByte, 1) == 1 then "Intermission" else "Active"
	local mutIdx = bit32.rshift(headerByte, 2)
	local mutatorId = indexToMutator(mutIdx)

	local count = buffer.readu8(buf, cursor)
	cursor += 1

	local totalCoins = buffer.readu16(buf, cursor)
	cursor += 2

	local phaseTimer = buffer.readf32(buf, cursor)
	cursor += 4

	local elapsedRoundTime = buffer.readf32(buf, cursor)
	cursor += 4

	local trackSeed = buffer.readu32(buf, cursor)
	cursor += 4

	local coinBytes = math.ceil(totalCoins / 8)
	local inactiveCoins: { [number]: boolean } = {}
	for b = 0, coinBytes - 1 do
		local byteVal = buffer.readu8(buf, cursor)
		cursor += 1
		if byteVal ~= 0 then
			for bit = 0, 7 do
				if bit32.band(byteVal, bit32.lshift(1, bit)) ~= 0 then
					local coinId = b * 8 + bit + 1
					if coinId <= totalCoins then
						inactiveCoins[coinId] = true
					end
				end
			end
		end
	end

	local participants: { CodecParticipant } = {}
	for i = 1, count do
		local idKind = buffer.readu8(buf, cursor)
		cursor += 1
		local idStr: string
		if idKind == 0 then
			local num = buffer.readf64(buf, cursor)
			cursor += 8
			idStr = `bot_{math.floor(num + 0.5)}`
		elseif idKind == 1 then
			local num = buffer.readf64(buf, cursor)
			cursor += 8
			idStr = string.format("player_%.0f", num)
		else
			local sLen = buffer.readu8(buf, cursor)
			cursor += 1
			idStr = if sLen > 0 then buffer.readstring(buf, cursor, sLen) else ""
			cursor += sLen
		end

		local nameLen = buffer.readu8(buf, cursor)
		cursor += 1
		local nameStr = if nameLen > 0 then buffer.readstring(buf, cursor, nameLen) else ""
		cursor += nameLen

		local flags = buffer.readu8(buf, cursor)
		cursor += 1
		local isBot = bit32.band(flags, 1) ~= 0
		local role: Role = if bit32.band(flags, 2) ~= 0 then "Chaser" else "Runner"
		local immune = bit32.band(flags, 4) ~= 0
		local grounded = bit32.band(flags, 8) ~= 0

		local score = buffer.readu32(buf, cursor)
		cursor += 4
		local streak = buffer.readu16(buf, cursor)
		cursor += 2
		local mult = buffer.readu16(buf, cursor) / 100
		cursor += 2
		local jackpot = buffer.readu16(buf, cursor)
		cursor += 2

		local pos: Vec3 = {
			x = buffer.readf32(buf, cursor),
			y = buffer.readf32(buf, cursor + 4),
			z = buffer.readf32(buf, cursor + 8),
		}
		cursor += 12

		local vel: Vec3 = {
			x = buffer.readi16(buf, cursor) / 20,
			y = buffer.readi16(buf, cursor + 2) / 20,
			z = buffer.readi16(buf, cursor + 4) / 20,
		}
		cursor += 6

		local up = Vec3.safeUnit({
			x = buffer.readi8(buf, cursor) / 127,
			y = buffer.readi8(buf, cursor + 1) / 127,
			z = buffer.readi8(buf, cursor + 2) / 127,
		}, Vec3.yAxis)
		cursor += 3

		local fwd = Vec3.safeUnit({
			x = buffer.readi8(buf, cursor) / 127,
			y = buffer.readi8(buf, cursor + 1) / 127,
			z = buffer.readi8(buf, cursor + 2) / 127,
		}, Vec3.zAxis)
		cursor += 3

		participants[i] = {
			id = idStr,
			name = nameStr,
			isBot = isBot,
			role = role,
			score = score,
			streak = streak,
			mult = mult,
			jackpot = jackpot,
			immune = immune,
			grounded = grounded,
			pos = pos,
			vel = vel,
			up = up,
			fwd = fwd,
		}
	end

	return {
		phase = phase,
		mutatorId = mutatorId,
		phaseTimer = phaseTimer,
		elapsedRoundTime = elapsedRoundTime,
		trackSeed = trackSeed,
		totalCoins = totalCoins,
		inactiveCoins = inactiveCoins,
		participants = participants,
	}
end

return SnapshotCodec
