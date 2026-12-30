--!strict

export type Vec3 = {
	x: number,
	y: number,
	z: number,
}

export type Rgb = {
	r: number,
	g: number,
	b: number,
}

export type BuildingKind = "Residential" | "Workplace" | "Cafe" | "PublicRestroom" | "Plaza"

export type StationKind = "Bed" | "Workstation" | "Toilet" | "Dining" | "Lounge"

export type Station = {
	id: string,
	buildingId: string,
	kind: StationKind,
	label: string,
	position: Vec3,
	facingYawDeg: number,
	nodeId: string,
	occupantId: string?,
}

export type Building = {
	id: string,
	name: string,
	kind: BuildingKind,
	blockRow: number,
	blockCol: number,
	lotLabel: string,
	center: Vec3,
	size: Vec3,
	doorPosition: Vec3,
	doorFacingYawDeg: number,
	frontageNodeId: string,
	doorNodeId: string,
	interiorNodeId: string,
	wallColor: Rgb,
	accentColor: Rgb,
	stationIds: { string },
}

export type NavNodeKind = "Corner" | "Frontage" | "Door" | "Interior" | "Station"

export type NavNode = {
	id: string,
	position: Vec3,
	kind: NavNodeKind,
	buildingId: string?,
	neighbors: { string },
}

export type RoadSegment = {
	id: string,
	center: Vec3,
	size: Vec3,
	orientation: "Horizontal" | "Vertical" | "Intersection",
}

export type BlockPlot = {
	row: number,
	col: number,
	center: Vec3,
	size: Vec3,
	isPlaza: boolean,
}

export type CityConfig = {
	seed: number,
	gridRows: number,
	gridCols: number,
	blockSize: number,
	roadWidth: number,
}

export type City = {
	seed: number,
	gridRows: number,
	gridCols: number,
	blockSize: number,
	roadWidth: number,
	worldWidth: number,
	worldDepth: number,
	spawnPosition: Vec3,
	blocks: { BlockPlot },
	roads: { RoadSegment },
	buildings: { Building },
	buildingsById: { [string]: Building },
	stations: { Station },
	stationsById: { [string]: Station },
	navNodes: { [string]: NavNode },
}

export type ShiftArchetype = "EarlyBird" | "NineToFive" | "SwingShift" | "NightOwl"

export type CitizenOrigin = "Friend" | "Procedural"

export type AccessoryKind = "None" | "Cap" | "Glasses" | "Beanie" | "Headphones"

export type ProceduralOutfit = {
	skinColor: Rgb,
	shirtColor: Rgb,
	pantsColor: Rgb,
	hairColor: Rgb,
	accessoryColor: Rgb,
	accessoryKind: AccessoryKind,
}

export type FriendIdentity = {
	userId: number,
	username: string,
	displayName: string,
}

export type ActivityKind =
	"Sleeping"
	| "WakingUp"
	| "CommutingToWork"
	| "Working"
	| "SeekingFood"
	| "Eating"
	| "SeekingToilet"
	| "Pooping"
	| "CommutingHome"
	| "RelaxingAtHome"

export type CitizenTrait =
	"MorningCoffee"
	| "HeavySleeper"
	| "IronStomach"
	| "FrequentFlyer"
	| "Workaholic"
	| "NightSnacker"
	| "Punctual"

export type LogCategory =
	"WakeUp"
	| "Commute"
	| "Work"
	| "Food"
	| "Eat"
	| "Toilet"
	| "Poop"
	| "Home"
	| "Sleep"
	| "Interrupt"
	| "Detour"

export type LogEntry = {
	day: number,
	startMinute: number,
	endMinute: number?,
	category: LogCategory,
	summary: string,
	isInterrupt: boolean,
}

export type PlannedStep = {
	startMinute: number,
	endMinute: number,
	timeLabel: string,
	activity: string,
	locationName: string,
	note: string?,
}

export type DailyStats = {
	wokeUpCount: number,
	workMinutesToday: number,
	shiftTargetMinutes: number,
	mealCountToday: number,
	poopCountToday: number,
	cameHomeCount: number,
	sleepMinutesToday: number,
	detoursToday: number,
	interruptsToday: number,
	milestonesOrder: { string },
}

export type Citizen = {
	id: string,
	index: number,
	displayName: string,
	origin: CitizenOrigin,
	friendUserId: number?,
	friendUsername: string?,
	jobTitle: string,
	shiftArchetype: ShiftArchetype,
	shiftStartMinute: number,
	shiftEndMinute: number,
	plannedWakeMinute: number,
	plannedSleepMinute: number,
	effectiveWakeMinute: number,
	oversleepMinutes: number,
	commuteLeadMinutes: number,
	traits: { CitizenTrait },
	outfit: ProceduralOutfit,

	homeBuildingId: string,
	bedStationId: string,
	homeLoungeStationId: string,
	workBuildingId: string,
	workStationId: string,

	hungerRatePerMinute: number,
	comfortHungerThreshold: number,
	emergencyHungerThreshold: number,
	mealDurationMinutes: number,
	mealBowelBoost: number,

	bowelRatePerMinute: number,
	wakeBowelSpike: number,
	comfortBowelThreshold: number,
	emergencyBowelThreshold: number,
	fatigueRatePerMinute: number,
	sleepRecoveryPerMinute: number,
	walkSpeedStudsPerSimMinute: number,
	poopDurationMinutes: number,

	activity: ActivityKind,
	resumeActivity: ActivityKind?,
	interruptReason: string?,
	currentNodeId: string,
	position: Vec3,
	facingYawDeg: number,
	occupiedStationId: string?,
	targetStationId: string?,
	targetBuildingId: string?,
	pathNodeIds: { string },
	pathIndex: number,
	actionRemainingMinutes: number,
	waitRetryMinutes: number,

	needs: {
		fatigue: number,
		hunger: number,
		bowel: number,
	},
	hasWokenThisCycle: boolean,
	skippedBreakfastDay: number?,
	skippedMorningToiletDay: number?,
	proactiveMealDoneShiftDay: number?,
	proactivePoopDoneShiftDay: number?,
	dailyStats: DailyStats,
	todayLogs: { LogEntry },
	activeLogIndex: number?,
	yesterdaySummary: string?,
}

export type SimulationConfig = {
	seed: number,
	population: number?,
	startMinuteOfDay: number?,
	friends: { FriendIdentity }?,
	gridRows: number?,
	gridCols: number?,
}

export type SimulationState = {
	seed: number,
	day: number,
	minuteOfDay: number,
	totalElapsedMinutes: number,
	city: City,
	citizens: { Citizen },
	citizensById: { [string]: Citizen },
}

export type CitizenRenderSnapshot = {
	id: string,
	displayName: string,
	origin: CitizenOrigin,
	activity: ActivityKind,
	position: Vec3,
	facingYawDeg: number,
	hunger: number,
	bowel: number,
	fatigue: number,
	isInterrupted: boolean,
}

export type DiagnosticReport = {
	citizenId: string,
	day: number,
	minuteOfDay: number,
	clockText: string,
	displayName: string,
	originLabel: string,
	jobSummary: string,
	homeSummary: string,
	shiftWindowText: string,
	traitsText: string,
	currentActivity: ActivityKind,
	currentStatusText: string,
	locationText: string,
	destinationText: string,
	interruptText: string?,
	speechSummary: string,
	energyPercent: number,
	fatiguePercent: number,
	hungerPercent: number,
	bowelPercent: number,
	workProgressText: string,
	workCompletionPercent: number,
	mealCountToday: number,
	poopCountToday: number,
	detoursToday: number,
	interruptsToday: number,
	routineOrderText: string,
	yesterdaySummary: string?,
	completedLogs: { string },
	projectedPlan: { PlannedStep },
	formattedText: string,
}

return {}
