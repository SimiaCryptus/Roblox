--!strict

local GyroidConfig = require("./GyroidConfig")
local Types = require("./Types")
local Vec3 = require("./Vec3")

type Vec3 = Types.Vec3
type ColorRGB = Types.ColorRGB
type FieldParams = Types.FieldParams

local TWO_PI = math.pi * 2

local GyroidField = {}

function GyroidField.defaultParams(): FieldParams
	return GyroidConfig.fieldParamsForMutator("Standard", 0)
end

-- Maps a scalar coordinate into the centered periodic interval [-period/2, period/2)
function GyroidField.wrapCoord(x: number, period: number): number
	local half = period * 0.5
	return ((x + half) % period) - half
end

function GyroidField.wrapPoint(p: Vec3, torusSize: number): Vec3
	local half = torusSize * 0.5
	return {
		x = ((p.x + half) % torusSize) - half,
		y = ((p.y + half) % torusSize) - half,
		z = ((p.z + half) % torusSize) - half,
	}
end

-- Minimum-image displacement vector from `fromPos` to `toPos` on the 3-torus
function GyroidField.torusDelta(fromPos: Vec3, toPos: Vec3, torusSize: number): Vec3
	local half = torusSize * 0.5
	return {
		x = ((toPos.x - fromPos.x + half) % torusSize) - half,
		y = ((toPos.y - fromPos.y + half) % torusSize) - half,
		z = ((toPos.z - fromPos.z + half) % torusSize) - half,
	}
end

function GyroidField.torusDistanceSq(a: Vec3, b: Vec3, torusSize: number): number
	local d = GyroidField.torusDelta(a, b, torusSize)
	return d.x * d.x + d.y * d.y + d.z * d.z
end

function GyroidField.torusDistance(a: Vec3, b: Vec3, torusSize: number): number
	return math.sqrt(GyroidField.torusDistanceSq(a, b, torusSize))
end

-- Returns the periodic image of `target` closest in 3D space to `reference`
function GyroidField.unwrapNear(target: Vec3, reference: Vec3, torusSize: number): Vec3
	local delta = GyroidField.torusDelta(reference, target, torusSize)
	return {
		x = reference.x + delta.x,
		y = reference.y + delta.y,
		z = reference.z + delta.z,
	}
end

-- Implicit gyroid level-set function f(p) = sin(ux)cos(uy) + sin(uy)cos(uz) + sin(uz)cos(ux) - c
-- Convention: f <= 0 is solid sculpted structure; f > 0 is playable open air; f = 0 is the walkable surface.
function GyroidField.evaluate(p: Vec3, params: FieldParams): number
	local invW = TWO_PI / params.torusSize
	local ux = p.x * (invW * params.harmonicsX)
	local uy = p.y * (invW * params.harmonicsY)
	local uz = p.z * (invW * params.harmonicsZ)

	return math.sin(ux) * math.cos(uy)
		+ math.sin(uy) * math.cos(uz)
		+ math.sin(uz) * math.cos(ux)
		- params.levelOffset
end

function GyroidField.gradient(p: Vec3, params: FieldParams): Vec3
	local invW = TWO_PI / params.torusSize
	local kx = invW * params.harmonicsX
	local ky = invW * params.harmonicsY
	local kz = invW * params.harmonicsZ

	local ux = p.x * kx
	local uy = p.y * ky
	local uz = p.z * kz

	local sx, cx = math.sin(ux), math.cos(ux)
	local sy, cy = math.sin(uy), math.cos(uy)
	local sz, cz = math.sin(uz), math.cos(uz)

	return {
		x = kx * (cx * cy - sz * sx),
		y = ky * (-sx * sy + cy * cz),
		z = kz * (-sy * sz + cz * cx),
	}
end

-- Outward unit normal pointing from solid (f < 0) into playable air (f > 0)
function GyroidField.normal(p: Vec3, params: FieldParams, fallbackUp: Vec3?): Vec3
	local g = GyroidField.gradient(p, params)
	return Vec3.safeUnit(g, fallbackUp or Vec3.yAxis)
end

-- Damped Newton-Raphson projection onto f(q) = 0, returning (wrappedSurfacePoint, unitNormal)
function GyroidField.projectToSurface(
	p: Vec3,
	params: FieldParams,
	fallbackUp: Vec3?,
	maxIterations: number?
): (Vec3, Vec3)
	local iters = maxIterations or 5
	local maxStep = params.torusSize * 0.12
	local cur = p

	for _ = 1, iters do
		local val = GyroidField.evaluate(cur, params)
		if math.abs(val) < 1e-7 then
			break
		end
		local g = GyroidField.gradient(cur, params)
		local gMagSq = Vec3.magSq(g)
		if gMagSq < 1e-12 then
			-- Nudge slightly off degenerate critical point so the next iteration finds slope
			local nudge = fallbackUp or Vec3.yAxis
			cur = Vec3.addScaled(cur, nudge, 1.5)
		else
			local stepScale = -val / gMagSq
			local stepVec = Vec3.clampMag(Vec3.scale(g, stepScale), maxStep)
			cur = Vec3.add(cur, stepVec)
		end
	end

	local wrapped = GyroidField.wrapPoint(cur, params.torusSize)
	local unitNormal = GyroidField.normal(wrapped, params, fallbackUp)
	return wrapped, unitNormal
end

-- Checks whether the shortest toroidal chord between two elevated positions passes through open air
-- (prevents tagging an opponent through a solid gyroid wall).
function GyroidField.hasFieldLineOfSight(
	posA: Vec3,
	upA: Vec3,
	posB: Vec3,
	upB: Vec3,
	params: FieldParams,
	hoverHeight: number?
): boolean
	local h = hoverHeight or GyroidConfig.HipHeight
	local aCenter = Vec3.addScaled(posA, upA, h)
	local bCenter = Vec3.addScaled(posB, upB, h)
	local delta = GyroidField.torusDelta(aCenter, bCenter, params.torusSize)

	local samples = 5
	for i = 1, samples do
		local t = i / (samples + 1)
		local samplePos = Vec3.addScaled(aCenter, delta, t)
		if GyroidField.evaluate(samplePos, params) < -0.06 then
			return false
		end
	end
	return true
end

-- Vivid tri-directional roller-coaster palette mapped smoothly from surface normal + periodic shimmer
function GyroidField.surfaceColor(pos: Vec3, unitNormal: Vec3, torusSize: number): ColorRGB
	-- Blend 6 directional accent hues so walls, arches, floors, and inverted ceilings read distinctly
	local wxPos = math.max(0, unitNormal.x)
	local wxNeg = math.max(0, -unitNormal.x)
	local wyPos = math.max(0, unitNormal.y)
	local wyNeg = math.max(0, -unitNormal.y)
	local wzPos = math.max(0, unitNormal.z)
	local wzNeg = math.max(0, -unitNormal.z)

	local weightSum = wxPos + wxNeg + wyPos + wyNeg + wzPos + wzNeg + 1e-6

	-- +Y: Electric Cyan/Mint | -Y: Sunset Magenta/Coral (upside-down loops pop immediately!)
	-- +X: Solar Gold        | -X: Cobalt Violet
	-- +Z: Hyper Turquoise   | -Z: Tangerine Pink
	local r = (
		wyPos * 0.16
		+ wyNeg * 0.94
		+ wxPos * 0.98
		+ wxNeg * 0.34
		+ wzPos * 0.12
		+ wzNeg * 0.96
	) / weightSum
	local g = (
		wyPos * 0.88
		+ wyNeg * 0.24
		+ wxPos * 0.78
		+ wxNeg * 0.36
		+ wzPos * 0.72
		+ wzNeg * 0.44
	) / weightSum
	local b = (
		wyPos * 0.96
		+ wyNeg * 0.66
		+ wxPos * 0.22
		+ wxNeg * 0.98
		+ wzPos * 0.92
		+ wzNeg * 0.36
	) / weightSum

	-- Periodic flow stripe harmonic (exact torus periodicity, zero seam discontinuity)
	local invW = TWO_PI / torusSize
	local stripe = 0.5 + 0.5 * math.sin((pos.x + pos.y + pos.z) * invW * 4)
	local boost = 0.88 + 0.16 * stripe

	return {
		r = math.clamp(r * boost, 0, 1),
		g = math.clamp(g * boost, 0, 1),
		b = math.clamp(b * boost, 0, 1),
	}
end

return GyroidField
