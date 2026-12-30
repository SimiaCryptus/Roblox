--!strict

local Rng = {}
Rng.__index = Rng

export type Rng = typeof(setmetatable({} :: { state: number }, Rng))

function Rng.new(seed: number): Rng
	local normalized = bit32.band(math.floor(math.abs(seed)), 0xFFFFFFFF)
	if normalized == 0 then
		normalized = 0x6D2B79F5
	end
	local self = setmetatable({
		state = normalized,
	}, Rng)
	-- Warm up initial state
	for _ = 1, 4 do
		self:nextU32()
	end
	return self
end

function Rng.nextU32(self: Rng): number
	local x = self.state
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	if x == 0 then
		x = 0x9E3779B9
	end
	self.state = x
	return x
end

function Rng.nextFloat(self: Rng): number
	return self:nextU32() / 4294967296
end

function Rng.nextInt(self: Rng, minVal: number, maxVal: number): number
	if maxVal <= minVal then
		return minVal
	end
	local span = maxVal - minVal + 1
	return minVal + math.floor(self:nextFloat() * span)
end

function Rng.nextRange(self: Rng, minVal: number, maxVal: number): number
	return minVal + self:nextFloat() * (maxVal - minVal)
end

function Rng.chance(self: Rng, probability: number): boolean
	return self:nextFloat() < probability
end

function Rng.pick<T>(self: Rng, items: { T }): T
	assert(#items > 0, "Rng.pick requires a non-empty array")
	local idx = self:nextInt(1, #items)
	return items[idx]
end

function Rng.shuffle<T>(self: Rng, items: { T })
	for i = #items, 2, -1 do
		local j = self:nextInt(1, i)
		items[i], items[j] = items[j], items[i]
	end
end

return Rng
