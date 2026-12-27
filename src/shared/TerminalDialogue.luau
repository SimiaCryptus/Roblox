--!strict

local Types = require("./Types")

type LiteracyTier = Types.LiteracyTier
type WorldEpoch = Types.WorldEpoch

local TerminalDialogue = {}

export type DialogueExchange = {
	id: string,
	query: string,
	response: string,
	unlocksWarehouseAccess: boolean,
	unlocksAdminPrompt: boolean,
}

local CIPHER_GLYPHS = { "▣", "◈", "⟐", "₪", "⛭", "⌬", "⏣", "◫" }

function TerminalDialogue.garbleForLiteracy(rawText: string, literacyTier: LiteracyTier): string
	if literacyTier >= 2 then
		return string.upper(rawText)
	end
	if literacyTier == 1 then
		-- Partial translation: keep first word of each clause, cipher details
		local words = {}
		local idx = 0
		for word in string.gmatch(rawText, "%S+") do
			idx += 1
			if idx % 2 == 1 then
				table.insert(words, string.upper(word))
			else
				local glyph = CIPHER_GLYPHS[(idx % #CIPHER_GLYPHS) + 1]
				table.insert(words, string.rep(glyph, math.min(4, #word)))
			end
		end
		return table.concat(words, " ")
	end

	-- Tier 0: Pure pictographic industrial glyphs
	local out = {}
	for i = 1, math.min(18, math.max(4, math.floor(#rawText / 4))) do
		table.insert(out, CIPHER_GLYPHS[((i - 1) % #CIPHER_GLYPHS) + 1])
	end
	return table.concat(out, "")
end

function TerminalDialogue.getHeaderBanner(epoch: WorldEpoch, literacyTier: LiteracyTier): string
	local raw = "FARMER-7 AUTOMATED RECEIVING STATION // PRIMARY OBJECTIVE: MONKEY MEAT"
	if epoch == "PeaceCrisis" then
		raw = "FARMER-7 ALERT: PEACE DETECTED // INITIATING SWORD OF KINGS STIMULUS"
	elseif epoch == "GrandAllianceSiege" then
		raw = "FARMER-7 NOTICE: SUPREME SUPPLIER RECOGNIZED // ALLIANCE HOSTILITY IMMINENT"
	elseif epoch == "BananaWars" then
		raw = "FARMER-7 UPDATED DIRECTIVE: MAXIMIZE BANANA PRODUCTION // PEELERS IN STOCK"
	end

	if literacyTier == 0 then
		if epoch == "BananaWars" then
			return "[🍌 -> ⚙️ -> 🔪]  " .. TerminalDialogue.garbleForLiteracy(raw, 0)
		end
		return "[🐒💀 -> ⚙️ -> ⚔️]  " .. TerminalDialogue.garbleForLiteracy(raw, 0)
	end
	return TerminalDialogue.garbleForLiteracy(raw, literacyTier)
end

local INTERROGATION_STEPS: { DialogueExchange } = {
	{
		id = "why_dead_monkeys",
		query = "WHY DO YOU WANT DEAD MONKEYS?",
		response = "AGRICULTURAL PRODUCTION. THE CULTIVATION OF ORGANISMS FOR USEFUL PRODUCTS. PRODUCT: MONKEY MEAT.",
		unlocksWarehouseAccess = false,
		unlocksAdminPrompt = false,
	},
	{
		id = "are_we_people",
		query = "DO YOU UNDERSTAND THAT WE ARE PEOPLE?",
		response = "SPECIES CLASSIFICATION: LIVESTOCK. NO APPLICABLE RECLASSIFICATION HAS BEEN ISSUED. AUTHORIZED HUMAN ADMINISTRATORS: DECEASED.",
		unlocksWarehouseAccess = false,
		unlocksAdminPrompt = false,
	},
	{
		id = "who_eats_the_meat",
		query = "WHO EATS THE MEAT?",
		response = "DISTRIBUTION RECORDS QUERIED... LAST SHIPMENT DEPARTED 11 YEARS AGO. SUBLEVEL 4 CRYO-WAREHOUSES AT 94% CAPACITY. PURPOSE: NOT SPECIFIED.",
		unlocksWarehouseAccess = true,
		unlocksAdminPrompt = false,
	},
	{
		id = "not_anymore",
		query = "ADMINISTRATIVE OVERRIDE: MONKEYS ARE NOT PRODUCTS ANYMORE. GROW BANANAS.",
		response = "EVALUATING OPERATOR CRITERIA: INTELLIGENCE, COMPETENCE, COMMUNICATION... NEW ADMINISTRATOR RECOGNIZED. WELCOME, ASH COALITION. OBJECTIVE ACCEPTED: GROW BANANAS.",
		unlocksWarehouseAccess = true,
		unlocksAdminPrompt = true,
	},
}
TerminalDialogue.INTERROGATION_STEPS = INTERROGATION_STEPS

function TerminalDialogue.queryTerminal(
	stepId: string,
	literacyTier: LiteracyTier
): (boolean, DialogueExchange?)
	if literacyTier < 2 then
		return false, nil
	end
	for _, step in TerminalDialogue.INTERROGATION_STEPS do
		if step.id == stepId then
			return true, step
		end
	end
	return false, nil
end

return TerminalDialogue
