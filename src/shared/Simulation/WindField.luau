--!strict

local Vec3 = require("./Vec3")

export type Vec3 = Vec3.Vec3

export type WindVolumeKind = "Thermal" | "AlleyTunnel" | "RooftopGust"

export type WindVolume = {
	id: string,
	kind: WindVolumeKind,
	center: Vec3,
	halfSize: Vec3,
	windVector: Vec3,
}

local WindField = {}

function WindField.isInside(pos: Vec3, vol: WindVolume): boolean
	return math.abs(pos.x - vol.center.x) <= vol.halfSize.x
		and math.abs(pos.y - vol.center.y) <= vol.halfSize.y
		and math.abs(pos.z - vol.center.z) <= vol.halfSize.z
end

function WindField.sample(
	pos: Vec3,
	timeSeconds: number,
	baseWind: Vec3,
	volumes: { WindVolume }
): Vec3
	-- Gentle ambient gusting that varies smoothly with time and altitude
	local altitudeFactor = math.clamp(pos.y / 80, 0.25, 1.6)
	local gust = math.sin(timeSeconds * 0.45 + pos.x * 0.01) * 0.35
	local total = Vec3.scale(baseWind, (1.0 + gust) * altitudeFactor)

	for _, vol in volumes do
		if WindField.isInside(pos, vol) then
			total = Vec3.add(total, vol.windVector)
		end
	end

	return total
end

return WindField
