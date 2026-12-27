--!strict

local SeedHash = {}

local function toUint32(n: number): number
	return bit32.band(math.floor(n), 0xFFFFFFFF)
end

local function mul32(a: number, b: number): number
	local aLo = bit32.band(a, 0xFFFF)
	local aHi = bit32.rshift(a, 16)
	local bLo = bit32.band(b, 0xFFFF)
	local bHi = bit32.rshift(b, 16)

	local lo = aLo * bLo
	local mid = bit32.band(aHi * bLo + aLo * bHi, 0xFFFF)
	return bit32.band(lo + bit32.lshift(mid, 16), 0xFFFFFFFF)
end

local function mix32(h: number): number
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = mul32(h, 0x85EBCA6B)
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = mul32(h, 0xC2B2AE35)
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h
end

function SeedHash.stringSalt(label: string): number
	local h = 0x811C9DC5
	for i = 1, #label do
		h = bit32.bxor(h, string.byte(label, i))
		h = mul32(h, 0x01000193)
	end
	return h
end

function SeedHash.hash3(seed: number, salt: number, a: number, b: number, c: number?): number
	local h = toUint32(seed)
	h = mix32(bit32.bxor(h, toUint32(salt)))
	h = mix32(bit32.bxor(h, mul32(toUint32(a), 0x9E3779B1)))
	h = mix32(bit32.bxor(h, mul32(toUint32(b), 0x85EBCA77)))
	if c ~= nil then
		h = mix32(bit32.bxor(h, mul32(toUint32(c), 0xC2B2AE3D)))
	end
	return h
end

-- Returns deterministic float in [0, 1)
function SeedHash.unitFloat(seed: number, salt: number, a: number, b: number, c: number?): number
	local h = SeedHash.hash3(seed, salt, a, b, c)
	return h / 4294967296.0
end

-- Returns deterministic integer in [minVal, maxVal] inclusive
function SeedHash.intRange(
	seed: number,
	salt: number,
	minVal: number,
	maxVal: number,
	a: number,
	b: number,
	c: number?
): number
	if maxVal <= minVal then
		return minVal
	end
	local span = (maxVal - minVal) + 1
	local u = SeedHash.unitFloat(seed, salt, a, b, c)
	return minVal + math.floor(u * span)
end

export type RngStream = {
	nextUint32: (self: RngStream) -> number,
	nextFloat: (self: RngStream) -> number,
	nextInt: (self: RngStream, minVal: number, maxVal: number) -> number,
	nextChance: (self: RngStream, probability: number) -> boolean,
}

function SeedHash.createStream(
	seed: number,
	salt: number,
	a: number,
	b: number,
	c: number?
): RngStream
	local state = SeedHash.hash3(seed, salt, a, b, c)
	local counter = 0

	local stream = {} :: any

	function stream.nextUint32(_self: RngStream): number
		counter += 1
		state = mix32(bit32.bxor(state, mul32(counter, 0x9E3779B9)))
		return state
	end

	function stream.nextFloat(self: RngStream): number
		return self:nextUint32() / 4294967296.0
	end

	function stream.nextInt(self: RngStream, minVal: number, maxVal: number): number
		if maxVal <= minVal then
			return minVal
		end
		local span = (maxVal - minVal) + 1
		return minVal + math.floor(self:nextFloat() * span)
	end

	function stream.nextChance(self: RngStream, probability: number): boolean
		if probability <= 0 then
			return false
		elseif probability >= 1 then
			return true
		end
		return self:nextFloat() < probability
	end

	return stream :: RngStream
end

return SeedHash
