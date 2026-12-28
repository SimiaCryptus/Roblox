--!strict

local GyroidConfig = require("./GyroidConfig")
local GyroidField = require("./GyroidField")
local ParallelFrame = require("./ParallelFrame")
local Types = require("./Types")
local Vec3 = require("./Vec3")

type Vec3 = Types.Vec3
type FieldParams = Types.FieldParams
type CoinNode = Types.CoinNode
type BoostPad = Types.BoostPad

export type GeneratedTrack = {
	coins: { CoinNode },
	boostPads: { BoostPad },
	spawns: { Vec3 },
}

local TrackGenerator = {}

-- Deterministic cross-platform LCG PRNG (identical output in Lune, Roblox Server, and Roblox Client)
local function makeRng(seed: number): () -> number
	local state = (math.abs(math.floor(seed)) % 2147483647)
	if state == 0 then
		state = 133742069
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function randomPointInTorus(nextRand: () -> number, torusSize: number): Vec3
	local half = torusSize * 0.5
	return {
		x = (nextRand() - 0.5) * 2 * half,
		y = (nextRand() - 0.5) * 2 * half,
		z = (nextRand() - 0.5) * 2 * half,
	}
end

local function isFarFromList(
	candidate: Vec3,
	list: { Vec3 },
	minDist: number,
	torusSize: number
): boolean
	local minSq = minDist * minDist
	for _, item in list do
		if GyroidField.torusDistanceSq(candidate, item, torusSize) < minSq then
			return false
		end
	end
	return true
end

-- Advances a point `distance` studs along a surface geodesic using parallel frame transport
local function stepGeodesic(
	startPos: Vec3,
	startFrame: Types.TangentFrame,
	distance: number,
	params: FieldParams
): (Vec3, Types.TangentFrame)
	local subSteps = math.max(2, math.ceil(distance / 3.5))
	local ds = distance / subSteps
	local pos = startPos
	local frame = startFrame

	for _ = 1, subSteps do
		local raw = Vec3.addScaled(pos, frame.forward, ds)
		local projected, newUp = GyroidField.projectToSurface(raw, params, frame.up, 4)
		pos = projected
		frame = ParallelFrame.transport(frame, newUp)
	end

	return pos, frame
end

function TrackGenerator.generateTrack(params: FieldParams, seed: number): GeneratedTrack
	local nextRand = makeRng(seed)
	local torusSize = params.torusSize

	local coins: { CoinNode } = {}
	local boostPads: { BoostPad } = {}
	local ribbonAnchors: { Vec3 } = {}
	local boostAnchors: { Vec3 } = {}

	local coinId = 0
	local padId = 0

	for ribbonIdx = 1, GyroidConfig.CoinRibbonCount do
		local startPos = Vec3.zero
		local startUp = Vec3.yAxis
		for _ = 1, 24 do
			local candidateSeed = randomPointInTorus(nextRand, torusSize)
			local proj, up = GyroidField.projectToSurface(candidateSeed, params, Vec3.yAxis, 6)
			if isFarFromList(proj, ribbonAnchors, 48, torusSize) then
				startPos = proj
				startUp = up
				break
			end
			startPos = proj
			startUp = up
		end
		table.insert(ribbonAnchors, startPos)

		local dirHint = Vec3.new(nextRand() - 0.5, nextRand() - 0.5, nextRand() - 0.5)
		local frame = ParallelFrame.fromUpAndHint(startUp, dirHint)

		-- Place a lead-in Boost Strip right before every 2nd coin ribbon so boosts launch into sweeping trails
		if ribbonIdx % 2 == 1 and #boostPads < GyroidConfig.BoostPadCount then
			if isFarFromList(startPos, boostAnchors, 52, torusSize) then
				padId += 1
				table.insert(boostAnchors, startPos)
				table.insert(boostPads, {
					id = padId,
					pos = startPos,
					up = frame.up,
					forward = frame.forward,
					radius = GyroidConfig.BoostPadRadius,
					boostSpeed = GyroidConfig.BoostPadSpeed,
				})
				startPos, frame =
					stepGeodesic(startPos, frame, GyroidConfig.CoinSpacing * 1.15, params)
			end
		end

		local curPos = startPos
		local curFrame = frame
		for c = 1, GyroidConfig.CoinsPerRibbon do
			coinId += 1
			table.insert(coins, {
				id = coinId,
				pos = curPos,
				up = curFrame.up,
				ribbonId = ribbonIdx,
				active = true,
				respawnTimer = 0,
			})
			if c < GyroidConfig.CoinsPerRibbon then
				curPos, curFrame = stepGeodesic(curPos, curFrame, GyroidConfig.CoinSpacing, params)
			end
		end
	end

	-- Fill remaining standalone boost strips on high-flow saddles
	local guard = 0
	while #boostPads < GyroidConfig.BoostPadCount and guard < 120 do
		guard += 1
		local seedPt = randomPointInTorus(nextRand, torusSize)
		local proj, up = GyroidField.projectToSurface(seedPt, params, Vec3.yAxis, 6)
		if isFarFromList(proj, boostAnchors, 55, torusSize) then
			local hint = Vec3.new(nextRand() - 0.5, nextRand() - 0.5, nextRand() - 0.5)
			local frame = ParallelFrame.fromUpAndHint(up, hint)
			padId += 1
			table.insert(boostAnchors, proj)
			table.insert(boostPads, {
				id = padId,
				pos = proj,
				up = frame.up,
				forward = frame.forward,
				radius = GyroidConfig.BoostPadRadius,
				boostSpeed = GyroidConfig.BoostPadSpeed,
			})
		end
	end

	-- Generate 12 well-separated spawn anchors across the 3-torus
	local spawns: { Vec3 } = {}
	local spawnAttempts = 0
	while #spawns < 12 and spawnAttempts < 200 do
		spawnAttempts += 1
		local seedPt = randomPointInTorus(nextRand, torusSize)
		local proj, _ = GyroidField.projectToSurface(seedPt, params, Vec3.yAxis, 6)
		local minSep = if spawnAttempts < 120 then 78 else 42
		if isFarFromList(proj, spawns, minSep, torusSize) then
			table.insert(spawns, proj)
		end
	end

	return {
		coins = coins,
		boostPads = boostPads,
		spawns = spawns,
	}
end

-- Smoothly re-anchors track elements onto f(p) = 0 when a Breathing mutator shifts levelOffset
function TrackGenerator.reprojectTrack(track: GeneratedTrack, params: FieldParams)
	for _, coin in track.coins do
		local proj, up = GyroidField.projectToSurface(coin.pos, params, coin.up, 3)
		coin.pos = proj
		coin.up = up
	end
	for _, pad in track.boostPads do
		local proj, up = GyroidField.projectToSurface(pad.pos, params, pad.up, 3)
		local frame = ParallelFrame.fromUpAndHint(up, pad.forward)
		pad.pos = proj
		pad.up = frame.up
		pad.forward = frame.forward
	end
end

return TrackGenerator
