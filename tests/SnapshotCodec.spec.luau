--!strict

local SnapshotCodec = require("../src/shared/SnapshotCodec")
local Vec3 = require("../src/shared/Vec3")

export type TestCase = {
	name: string,
	fn: () -> (),
}

local tests: { TestCase } = {
	{
		name = "SnapshotCodec binary buffer fits comfortably under Roblox 900-byte UnreliableRemoteEvent MTU even for 12 players",
		fn = function()
			local inactive: { [number]: boolean } = {}
			for i = 1, 140, 2 do
				inactive[i] = true
			end

			local participants: { SnapshotCodec.CodecParticipant } = {}
			for i = 1, 12 do
				local isBot = i > 6
				table.insert(participants, {
					id = if isBot then `bot_{i}` else `player_{1000000000 + i}`,
					name = `RunnerPlayerName_{i}`,
					isBot = isBot,
					role = if i <= 2 then "Chaser" else "Runner",
					score = i * 345,
					streak = i * 2,
					mult = 1.0 + i * 0.15,
					jackpot = i * 42,
					immune = (i % 3 == 0),
					grounded = (i % 2 == 1),
					pos = Vec3.new(-185.25 + i * 22, 94.5 - i * 11, 140.125 - i * 15),
					vel = Vec3.new(64.5, -22.3, 41.8),
					up = Vec3.safeUnit(Vec3.new(0.4, 0.7, -0.58), Vec3.yAxis),
					fwd = Vec3.safeUnit(Vec3.new(-0.8, 0.45, 0.12), Vec3.zAxis),
				})
			end

			local encoded = SnapshotCodec.encode({
				phase = "Active",
				mutatorId = "Breathing",
				phaseTimer = 114.25,
				elapsedRoundTime = 35.75,
				trackSeed = 20261227,
				totalCoins = 140,
				inactiveCoins = inactive,
				participants = participants,
			})

			local byteLen = buffer.len(encoded)
			assert(
				byteLen < 820,
				`Expected binary snapshot < 820 bytes for 12 participants, got {byteLen} bytes`
			)

			local decoded = SnapshotCodec.decode(encoded)
			assert(decoded.phase == "Active", "Phase mismatch")
			assert(decoded.mutatorId == "Breathing", `Mutator mismatch: {decoded.mutatorId}`)
			assert(math.abs(decoded.phaseTimer - 114.25) < 1e-3, "phaseTimer mismatch")
			assert(decoded.trackSeed == 20261227, "trackSeed mismatch")
			assert(
				decoded.inactiveCoins[1] == true and decoded.inactiveCoins[2] == nil,
				"Coin bitset mismatch"
			)
			assert(
				decoded.inactiveCoins[139] == true and decoded.inactiveCoins[140] == nil,
				"Coin bitset tail mismatch"
			)
			assert(#decoded.participants == 12, "Decoded participant count mismatch")

			local p1 = decoded.participants[1]
			assert(p1.id == "player_1000000001", `Unexpected decoded human id: {p1.id}`)
			assert(p1.role == "Chaser" and not p1.isBot, "Role/isBot flags mismatch")
			assert(p1.score == 345 and p1.jackpot == 42, "Score/jackpot mismatch")
			assert(Vec3.approxEq(p1.pos, participants[1].pos, 1e-3), "Position precision mismatch")
			assert(
				Vec3.approxEq(p1.vel, participants[1].vel, 0.06),
				"Velocity quantization mismatch"
			)
			assert(Vec3.approxEq(p1.up, participants[1].up, 0.02), "Up unit quantization mismatch")

			local p8 = decoded.participants[8]
			assert(p8.id == "bot_8" and p8.isBot and p8.role == "Runner", "Bot decode mismatch")
		end,
	},
}

return tests
