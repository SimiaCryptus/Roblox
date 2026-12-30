--!strict

local Types = require("./Types")

local Remotes = {
	FOLDER_NAME = "CitySimRemotes",
	GET_CITIZEN_REPORT = "GetCitizenReport",
	GET_CITY_OVERVIEW = "GetCityOverview",
	OPEN_CITIZEN_REPORT = "OpenCitizenReport",
	TALK_TO_CITIZEN = "TalkToCitizen",
	CLOCK_SYNC = "ClockSync",
	ADMIN_COMMAND = "AdminCommand",
}

export type ClockSyncPayload = {
	day: number,
	minuteOfDay: number,
	clockText: string,
	timeScale: number,
	seed: number,
	population: number,
	friendCount: number,
	carCount: number,
	buildingCount: number,
}

export type CitizenDirectoryItem = {
	id: string,
	displayName: string,
	origin: Types.CitizenOrigin,
	jobTitle: string,
	activity: Types.ActivityKind,
	hasCar: boolean,
	isDriving: boolean,
	hungerPercent: number,
	bowelPercent: number,
	energyPercent: number,
	isInterrupted: boolean,
}

export type AdminCommandPayload = {
	action: "Speed0x"
		| "Speed1x"
		| "Speed5x"
		| "Speed20x"
		| "MealRush"
		| "CoffeeRush"
		| "FocusCitizen",
	citizenId: string?,
}

return Remotes
