--!strict

export type Box2D = {
	minS: number,
	maxS: number,
	minY: number,
	maxY: number,
}

local AABB = {}

function AABB.fromFootCenter(s: number, footY: number, width: number, height: number): Box2D
	local halfW = width * 0.5
	return {
		minS = s - halfW,
		maxS = s + halfW,
		minY = footY,
		maxY = footY + height,
	}
end

function AABB.fromTile(colS: number, rowY: number): Box2D
	return {
		minS = colS - 0.5,
		maxS = colS + 0.5,
		minY = rowY,
		maxY = rowY + 1.0,
	}
end

function AABB.overlaps(a: Box2D, b: Box2D): boolean
	return a.minS < b.maxS and a.maxS > b.minS and a.minY < b.maxY and a.maxY > b.minY
end

function AABB.overlapsPointRadius(box: Box2D, s: number, y: number, radius: number): boolean
	local clampedS = math.clamp(s, box.minS, box.maxS)
	local clampedY = math.clamp(y, box.minY, box.maxY)
	local ds = s - clampedS
	local dy = y - clampedY
	return (ds * ds + dy * dy) <= (radius * radius)
end

return AABB
