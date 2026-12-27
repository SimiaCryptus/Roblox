--!strict

local NetProtocol = {
	REMOTES_FOLDER = "SingularityRemotes",
	EVENT_REQUEST_ACTION = "RequestAction",
	EVENT_STATE_SYNC = "StateSync",

	COURSE_FOLDER = "SingularityCourse",
	FOLDER_CHECKPOINTS = "Checkpoints",
	FOLDER_STATIC = "StaticGeometry",
	FOLDER_MOVING = "MovingPlatforms",
	FOLDER_TRAMPOLINES = "Trampolines",
	FOLDER_DECOR = "CosmicDecor",

	INPUT_CONTEXT_NAME = "SingularityInputContext",
	ACTION_MOVE = "MoveAction",
	ACTION_JUMP = "JumpAction",
	ACTION_RESPAWN = "RespawnAction",
	ACTION_CAMERA_MODE = "CameraModeAction",
	ACTION_PREV_STAGE = "PrevStageAction",
	ACTION_NEXT_STAGE = "NextStageAction",

	ATTR_CHECKPOINT_STAGE = "CheckpointStage",
	ATTR_MOVING_PLATFORM_ID = "MovingPlatformId",
	ATTR_TRAMPOLINE_ID = "TrampolineId",
	ATTR_IS_HAZARD = "IsHazard",
	ATTR_STABILIZES_POLARITY = "StabilizesPolarity",
}

return table.freeze(NetProtocol)
