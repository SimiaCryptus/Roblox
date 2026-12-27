--!strict

local Remotes = {}

Remotes.FOLDER_NAME = "GummyRemotes"

Remotes.FUNCTIONS = {
	GetSnapshot = "GetSnapshot",
	CraftBatch = "CraftBatch",
	SellGummy = "SellGummy",
	SellAll = "SellAll",
	ToggleFavorite = "ToggleFavorite",
	EatGummy = "EatGummy",
	FulfillOrder = "FulfillOrder",
	BuyUnlock = "BuyUnlock",
	BuyUpgrade = "BuyUpgrade",
	SelectLoadout = "SelectLoadout",
	PerformRebirth = "PerformRebirth",
	SetShowcase = "SetShowcase",
}

Remotes.EVENTS = {
	StateUpdated = "StateUpdated",
	GummyPopped = "GummyPopped",
	FeverStarted = "FeverStarted",
	FeverEnded = "FeverEnded",
	ToastMessage = "ToastMessage",
	OpenStation = "OpenStation",
}

export type StationId = "Craft" | "Orders" | "Upgrades" | "Jar" | "Codex"

return Remotes
