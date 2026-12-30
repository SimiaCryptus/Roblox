--!strict

local TimeUtil = {}

export type TimeUtilModule = typeof(TimeUtil)

TimeUtil.MINUTES_PER_DAY = 1440

function TimeUtil.normalizeMinute(minute: number): number
	local wrapped = minute % TimeUtil.MINUTES_PER_DAY
	if wrapped < 0 then
		wrapped += TimeUtil.MINUTES_PER_DAY
	end
	return wrapped
end

function TimeUtil.formatClock(minuteOfDay: number): string
	local normalized = math.floor(TimeUtil.normalizeMinute(minuteOfDay))
	local hours = math.floor(normalized / 60)
	local mins = normalized % 60
	return string.format("%02d:%02d", hours, mins)
end

function TimeUtil.formatDuration(minutes: number): string
	local rounded = math.max(0, math.floor(minutes + 0.5))
	local hours = math.floor(rounded / 60)
	local mins = rounded % 60
	if hours > 0 then
		return string.format("%dh %02dm", hours, mins)
	end
	return string.format("%dm", mins)
end

function TimeUtil.isMinuteInWindow(
	minuteOfDay: number,
	startMinute: number,
	endMinute: number
): boolean
	local m = TimeUtil.normalizeMinute(minuteOfDay)
	local s = TimeUtil.normalizeMinute(startMinute)
	local e = TimeUtil.normalizeMinute(endMinute)
	if s == e then
		return false
	elseif s < e then
		return m >= s and m < e
	else
		return m >= s or m < e
	end
end

function TimeUtil.minutesUntil(fromMinute: number, targetMinute: number): number
	local fromNorm = TimeUtil.normalizeMinute(fromMinute)
	local targetNorm = TimeUtil.normalizeMinute(targetMinute)
	local diff = targetNorm - fromNorm
	if diff < 0 then
		diff += TimeUtil.MINUTES_PER_DAY
	end
	return diff
end

function TimeUtil.windowDuration(startMinute: number, endMinute: number): number
	local diff = TimeUtil.minutesUntil(startMinute, endMinute)
	if diff == 0 then
		return TimeUtil.MINUTES_PER_DAY
	end
	return diff
end

return TimeUtil
