--!strict

export type PlayerRunState = {
	currentStage: number,
	highestStageReached: number,
	totalStages: number,
	deaths: number,
	runStartTimeSec: number,
	completedTimeSec: number?,
	bestTimeSec: number?,
	usedPracticeSkip: boolean,
	polarity: number,
	phaseInvertedUntilSec: number?,
	resonanceCombo: number,
	lastBounceTimeSec: number,
	lastTrampolineId: string?,
}

local RunState = {}

function RunState.new(totalStages: number, nowSec: number): PlayerRunState
	return {
		currentStage = 1,
		highestStageReached = 1,
		totalStages = math.max(1, totalStages),
		deaths = 0,
		runStartTimeSec = nowSec,
		completedTimeSec = nil,
		bestTimeSec = nil,
		usedPracticeSkip = false,
		polarity = 1,
		phaseInvertedUntilSec = nil,
		resonanceCombo = 0,
		lastBounceTimeSec = -100,
		lastTrampolineId = nil,
	}
end

function RunState.reachCheckpoint(
	state: PlayerRunState,
	stageIndex: number,
	nowSec: number
): (boolean, boolean)
	local clamped = math.clamp(stageIndex, 1, state.totalStages)
	-- Touching any checkpoint stabilizes personal phase polarity back to +1
	state.polarity = 1
	state.phaseInvertedUntilSec = nil

	-- Sequential progression (+1 stage at a time, or revisiting an unlocked stage)
	if clamped > state.highestStageReached + 1 then
		return false, false
	end

	local advanced = false
	local finishedCourse = false

	if clamped > state.currentStage then
		state.currentStage = clamped
		advanced = true
	end
	if clamped > state.highestStageReached then
		state.highestStageReached = clamped
		advanced = true
	end

	if clamped == state.totalStages and state.completedTimeSec == nil then
		local elapsed = math.max(0, nowSec - state.runStartTimeSec)
		state.completedTimeSec = elapsed
		finishedCourse = true
		if not state.usedPracticeSkip then
			if state.bestTimeSec == nil or elapsed < state.bestTimeSec then
				state.bestTimeSec = elapsed
			end
		end
	end

	return advanced, finishedCourse
end

function RunState.practiceWarpToStage(state: PlayerRunState, targetStage: number, nowSec: number)
	local clamped = math.clamp(targetStage, 1, state.totalStages)
	if clamped == 1 then
		-- Resetting back to Stage 1 starts a fresh legitimate speedrun!
		state.currentStage = 1
		state.highestStageReached = 1
		state.deaths = 0
		state.runStartTimeSec = nowSec
		state.completedTimeSec = nil
		state.usedPracticeSkip = false
	else
		if clamped > state.highestStageReached then
			state.usedPracticeSkip = true
			state.highestStageReached = clamped
		end
		state.currentStage = clamped
	end
	state.polarity = 1
	state.phaseInvertedUntilSec = nil
	state.resonanceCombo = 0
end

function RunState.recordRespawn(state: PlayerRunState, countAsDeath: boolean)
	if countAsDeath then
		state.deaths += 1
	end
	state.polarity = 1
	state.phaseInvertedUntilSec = nil
	state.resonanceCombo = 0
	state.lastTrampolineId = nil
end

function RunState.stepTimers(state: PlayerRunState, nowSec: number, resonanceWindowSec: number)
	if state.phaseInvertedUntilSec ~= nil and nowSec >= state.phaseInvertedUntilSec then
		state.polarity = 1
		state.phaseInvertedUntilSec = nil
	end
	if state.resonanceCombo > 0 and (nowSec - state.lastBounceTimeSec) > resonanceWindowSec then
		state.resonanceCombo = 0
	end
end

return RunState
