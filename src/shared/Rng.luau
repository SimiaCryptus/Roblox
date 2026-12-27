--!strict

export type Rng = {
	state: number,
	nextU32: (self: Rng) -> number,
	nextFloat: (self: Rng) -> number,
	nextInt: (self: Rng, minVal: number, maxVal: number) -> number,
	pick: <T>(self: Rng, items: { T }) -> T,
	shuffle: <T>(self: Rng, items: { T }) -> (),
}

local RngModule = {}

local function sanitizeSeed(seed: number): number
	local normalized = math.floor(math.abs(seed)) % 2147483647
	if normalized == 0 then
		normalized = 0x6D2B79F5
	end
	return bit32.bor(normalized, 1)
end

function RngModule.new(seed: number): Rng
	local self: any = {
		state = sanitizeSeed(seed),
	}

	function self.nextU32(rng: Rng): number
		local x = rng.state
		x = bit32.bxor(x, bit32.lshift(x, 13))
		x = bit32.bxor(x, bit32.rshift(x, 17))
		x = bit32.bxor(x, bit32.lshift(x, 5))
		if x == 0 then
			x = 0x9E3779B9
		end
		rng.state = x
		return x
	end

	function self.nextFloat(rng: Rng): number
		return rng:nextU32() / 4294967296
	end

	function self.nextInt(rng: Rng, minVal: number, maxVal: number): number
		assert(maxVal >= minVal, "maxVal must be >= minVal")
		local span = maxVal - minVal + 1
		local raw = rng:nextU32()
		return minVal + (raw % span)
	end

	function self.pick<T>(rng: Rng, items: { T }): T
		assert(#items > 0, "Cannot pick from empty list")
		local idx = rng:nextInt(1, #items)
		return items[idx]
	end

	function self.shuffle<T>(rng: Rng, items: { T })
		for i = #items, 2, -1 do
			local j = rng:nextInt(1, i)
			items[i], items[j] = items[j], items[i]
		end
	end

	return self :: Rng
end

return RngModule
