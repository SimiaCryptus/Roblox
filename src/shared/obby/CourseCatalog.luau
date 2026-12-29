--!strict

local Types = require("../Types")
local ClassStats = require("./ClassStats")
local MirrorDebuffs = require("./MirrorDebuffs")
local HandicapCalc = require("./HandicapCalc")

type PieceType = Types.PieceType
type CourseBlueprint = Types.CourseBlueprint

local CourseCatalog = {}

-- 12 Signature Courses (2 distinct selectable courses per piece class)
CourseCatalog.COURSES = {
	-- PAWN (Dash & Hurdle Lanes)
	{
		id = "pawn_hurdle_blitz",
		name = "Pawn's Hurdle Blitz",
		ownerClass = "Pawn",
		category = "Dash & Hurdle Lanes",
		description = "Snappy sprint lane packed with low rhythm hurdles and short split pads.",
		accentColor = { 92, 214, 140 },
		timeLimitSeconds = 35,
		botBaseTimeSeconds = 15.5,
		segments = {
			{
				kind = "SprintHurdles",
				length = 56,
				width = 10,
				heightDelta = 2,
				maxGapDistance = 5.0,
				maxStepHeight = 3.2,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
			{
				kind = "DisappearingTiles",
				length = 44,
				width = 9,
				heightDelta = 2,
				maxGapDistance = 5.2,
				maxStepHeight = 2.5,
				hasLowBypass = true,
				hazardSpeed = 1.1,
			},
			{
				kind = "SprintHurdles",
				length = 48,
				width = 9,
				heightDelta = 3,
				maxGapDistance = 5.4,
				maxStepHeight = 3.4,
				hasLowBypass = true,
				hazardSpeed = 1.15,
			},
		},
	},
	{
		id = "pawn_fading_causeway",
		name = "Fading Tile Causeway",
		ownerClass = "Pawn",
		category = "Dash & Hurdle Lanes",
		description = "Alternating phase tiles that reward fast acceleration and instant fall recovery.",
		accentColor = { 120, 232, 176 },
		timeLimitSeconds = 35,
		botBaseTimeSeconds = 16.5,
		segments = {
			{
				kind = "DisappearingTiles",
				length = 52,
				width = 9,
				heightDelta = 2,
				maxGapDistance = 5.2,
				maxStepHeight = 2.5,
				hasLowBypass = true,
				hazardSpeed = 1.2,
			},
			{
				kind = "SprintHurdles",
				length = 44,
				width = 9,
				heightDelta = 2,
				maxGapDistance = 5.0,
				maxStepHeight = 3.2,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
			{
				kind = "DisappearingTiles",
				length = 48,
				width = 8,
				heightDelta = 3,
				maxGapDistance = 5.4,
				maxStepHeight = 2.8,
				hasLowBypass = true,
				hazardSpeed = 1.25,
			},
		},
	},

	-- KNIGHT (Vertical Pillars & Gap Vaults)
	{
		id = "knight_sky_pillars",
		name = "Sky-Vault Pillars",
		ownerClass = "Knight",
		category = "Vertical Pillars & Gap Vaults",
		description = "Towering floating columns with direct high-vault shortcuts (slower side steps for heavy classes).",
		accentColor = { 112, 168, 255 },
		timeLimitSeconds = 40,
		botBaseTimeSeconds = 17.5,
		segments = {
			{
				kind = "VerticalPillars",
				length = 48,
				width = 10,
				heightDelta = 14,
				maxGapDistance = 5.8,
				maxStepHeight = 6.4,
				hasLowBypass = true,
				hazardSpeed = 0.9,
			},
			{
				kind = "WrapJump",
				length = 42,
				width = 10,
				heightDelta = 8,
				maxGapDistance = 5.5,
				maxStepHeight = 5.6,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
			{
				kind = "VerticalPillars",
				length = 48,
				width = 9,
				heightDelta = 14,
				maxGapDistance = 5.8,
				maxStepHeight = 6.5,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
		},
	},
	{
		id = "knight_l_turn_citadel",
		name = "L-Turn Citadel",
		ownerClass = "Knight",
		category = "Vertical Pillars & Gap Vaults",
		description = "90-degree L-shaped wall wraps where mid-air L-Vault steering shines.",
		accentColor = { 145, 132, 255 },
		timeLimitSeconds = 40,
		botBaseTimeSeconds = 18.0,
		segments = {
			{
				kind = "WrapJump",
				length = 46,
				width = 10,
				heightDelta = 10,
				maxGapDistance = 5.6,
				maxStepHeight = 5.8,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
			{
				kind = "VerticalPillars",
				length = 46,
				width = 9,
				heightDelta = 12,
				maxGapDistance = 5.6,
				maxStepHeight = 6.2,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
			{
				kind = "WrapJump",
				length = 46,
				width = 9,
				heightDelta = 10,
				maxGapDistance = 5.8,
				maxStepHeight = 6.0,
				hasLowBypass = true,
				hazardSpeed = 1.1,
			},
		},
	},

	-- BISHOP (Diagonal Tightropes & Sweepers)
	{
		id = "bishop_prism_beams",
		name = "Prism Tightropes",
		ownerClass = "Bishop",
		category = "Diagonal Tightropes & Sweepers",
		description = "Angled crystal catwalks favoring Feather Glide descent and zero-slide traction.",
		accentColor = { 235, 145, 255 },
		timeLimitSeconds = 38,
		botBaseTimeSeconds = 16.5,
		segments = {
			{
				kind = "DiagonalBeams",
				length = 52,
				width = 5.5,
				heightDelta = 3,
				maxGapDistance = 5.4,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
			{
				kind = "SweeperLasers",
				length = 46,
				width = 7.5,
				heightDelta = 2,
				maxGapDistance = 5.2,
				maxStepHeight = 3.2,
				hasLowBypass = true,
				hazardSpeed = 1.15,
			},
			{
				kind = "DiagonalBeams",
				length = 52,
				width = 5.0,
				heightDelta = 2,
				maxGapDistance = 5.5,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.1,
			},
		},
	},
	{
		id = "bishop_laser_sanctum",
		name = "Sweeper Laser Sanctum",
		ownerClass = "Bishop",
		category = "Diagonal Tightropes & Sweepers",
		description = "Crisscrossing sweeper beams over narrow diagonal bridges.",
		accentColor = { 255, 128, 213 },
		timeLimitSeconds = 38,
		botBaseTimeSeconds = 17.0,
		segments = {
			{
				kind = "SweeperLasers",
				length = 50,
				width = 7.5,
				heightDelta = 2,
				maxGapDistance = 5.0,
				maxStepHeight = 3.2,
				hasLowBypass = true,
				hazardSpeed = 1.25,
			},
			{
				kind = "DiagonalBeams",
				length = 48,
				width = 5.2,
				heightDelta = 2,
				maxGapDistance = 5.4,
				maxStepHeight = 2.8,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
			{
				kind = "SweeperLasers",
				length = 50,
				width = 7.0,
				heightDelta = 3,
				maxGapDistance = 5.2,
				maxStepHeight = 3.4,
				hasLowBypass = true,
				hazardSpeed = 1.3,
			},
		},
	},

	-- ROOK (Crusher & Conveyor Gauntlets)
	{
		id = "rook_gale_bridge",
		name = "Gale-Force Rampart",
		ownerClass = "Rook",
		category = "Crusher & Conveyor Gauntlets",
		description = "Fierce headwind conveyors where Rook's 75% Unstoppable Mass charges straight ahead.",
		accentColor = { 255, 152, 82 },
		timeLimitSeconds = 38,
		botBaseTimeSeconds = 16.0,
		segments = {
			{
				kind = "ConveyorHeadwind",
				length = 56,
				width = 10,
				heightDelta = 2,
				maxGapDistance = 4.6,
				maxStepHeight = 2.8,
				hasLowBypass = true,
				hazardSpeed = 1.25,
			},
			{
				kind = "SwingingHammers",
				length = 48,
				width = 9.5,
				heightDelta = 2,
				maxGapDistance = 4.8,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.15,
			},
			{
				kind = "ConveyorHeadwind",
				length = 54,
				width = 9.5,
				heightDelta = 2,
				maxGapDistance = 4.8,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.35,
			},
		},
	},
	{
		id = "rook_crusher_foundry",
		name = "Iron Crusher Foundry",
		ownerClass = "Rook",
		category = "Crusher & Conveyor Gauntlets",
		description = "Heavy pendulum hammers and straightaway momentum bridges.",
		accentColor = { 235, 108, 75 },
		timeLimitSeconds = 38,
		botBaseTimeSeconds = 16.8,
		segments = {
			{
				kind = "SwingingHammers",
				length = 54,
				width = 9.5,
				heightDelta = 2,
				maxGapDistance = 4.8,
				maxStepHeight = 2.8,
				hasLowBypass = true,
				hazardSpeed = 1.3,
			},
			{
				kind = "ConveyorHeadwind",
				length = 50,
				width = 10,
				heightDelta = 2,
				maxGapDistance = 4.6,
				maxStepHeight = 2.8,
				hasLowBypass = true,
				hazardSpeed = 1.2,
			},
			{
				kind = "SwingingHammers",
				length = 52,
				width = 9.0,
				heightDelta = 3,
				maxGapDistance = 4.8,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.35,
			},
		},
	},

	-- QUEEN (Grand Medley Courses)
	{
		id = "queen_grand_medley",
		name = "Sovereign Grand Medley",
		ownerClass = "Queen",
		category = "Grand Medley Courses",
		description = "Four-phase championship gauntlet combining beams, vaults, sweepers, and hammers.",
		accentColor = { 255, 212, 84 },
		timeLimitSeconds = 45,
		botBaseTimeSeconds = 19.5,
		segments = {
			{
				kind = "DiagonalBeams",
				length = 42,
				width = 5.8,
				heightDelta = 3,
				maxGapDistance = 5.4,
				maxStepHeight = 3.2,
				hasLowBypass = true,
				hazardSpeed = 1.1,
			},
			{
				kind = "VerticalPillars",
				length = 42,
				width = 9.0,
				heightDelta = 10,
				maxGapDistance = 5.6,
				maxStepHeight = 5.8,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
			{
				kind = "SweeperLasers",
				length = 42,
				width = 7.5,
				heightDelta = 2,
				maxGapDistance = 5.2,
				maxStepHeight = 3.2,
				hasLowBypass = true,
				hazardSpeed = 1.2,
			},
			{
				kind = "SwingingHammers",
				length = 42,
				width = 9.0,
				heightDelta = 3,
				maxGapDistance = 5.0,
				maxStepHeight = 3.2,
				hasLowBypass = true,
				hazardSpeed = 1.2,
			},
		},
	},
	{
		id = "queen_starlight_gauntlet",
		name = "Starlight Crown Gauntlet",
		ownerClass = "Queen",
		category = "Grand Medley Courses",
		description = "High-tempo medley from fading tiles into L-wraps and headwind sprints.",
		accentColor = { 255, 190, 112 },
		timeLimitSeconds = 45,
		botBaseTimeSeconds = 20.0,
		segments = {
			{
				kind = "DisappearingTiles",
				length = 42,
				width = 8.5,
				heightDelta = 2,
				maxGapDistance = 5.4,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.2,
			},
			{
				kind = "WrapJump",
				length = 42,
				width = 9.0,
				heightDelta = 9,
				maxGapDistance = 5.6,
				maxStepHeight = 5.6,
				hasLowBypass = true,
				hazardSpeed = 1.1,
			},
			{
				kind = "ConveyorHeadwind",
				length = 42,
				width = 9.5,
				heightDelta = 2,
				maxGapDistance = 4.8,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.2,
			},
			{
				kind = "SprintHurdles",
				length = 42,
				width = 8.5,
				heightDelta = 3,
				maxGapDistance = 5.4,
				maxStepHeight = 3.4,
				hasLowBypass = true,
				hazardSpeed = 1.2,
			},
		},
	},

	-- KING (Fortress Timing Courses)
	{
		id = "king_royal_bastion",
		name = "Royal Bastion Grid",
		ownerClass = "King",
		category = "Fortress Timing Courses",
		description = "Tactical falling-tile grids and measured sweeper gates built for steady royal footing.",
		accentColor = { 245, 224, 142 },
		timeLimitSeconds = 40,
		botBaseTimeSeconds = 18.0,
		segments = {
			{
				kind = "FallingGrid",
				length = 48,
				width = 10,
				heightDelta = 2,
				maxGapDistance = 4.8,
				maxStepHeight = 2.8,
				hasLowBypass = true,
				hazardSpeed = 1.1,
			},
			{
				kind = "SweeperLasers",
				length = 46,
				width = 8.0,
				heightDelta = 2,
				maxGapDistance = 4.8,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.1,
			},
			{
				kind = "FallingGrid",
				length = 48,
				width = 9.5,
				heightDelta = 2,
				maxGapDistance = 5.0,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.15,
			},
		},
	},
	{
		id = "king_endurance_keep",
		name = "Crown Endurance Keep",
		ownerClass = "King",
		category = "Fortress Timing Courses",
		description = "High-traction fortress beams paired with rhythmic trapdoor grids.",
		accentColor = { 224, 206, 165 },
		timeLimitSeconds = 40,
		botBaseTimeSeconds = 18.5,
		segments = {
			{
				kind = "DiagonalBeams",
				length = 46,
				width = 6.2,
				heightDelta = 2,
				maxGapDistance = 5.0,
				maxStepHeight = 2.8,
				hasLowBypass = true,
				hazardSpeed = 1.0,
			},
			{
				kind = "FallingGrid",
				length = 50,
				width = 9.5,
				heightDelta = 2,
				maxGapDistance = 4.8,
				maxStepHeight = 2.8,
				hasLowBypass = true,
				hazardSpeed = 1.15,
			},
			{
				kind = "SprintHurdles",
				length = 46,
				width = 9.0,
				heightDelta = 2,
				maxGapDistance = 5.0,
				maxStepHeight = 3.0,
				hasLowBypass = true,
				hazardSpeed = 1.05,
			},
		},
	},
} :: { CourseBlueprint }

function CourseCatalog.getById(courseId: string): CourseBlueprint?
	for _, course in CourseCatalog.COURSES do
		if course.id == courseId then
			return course
		end
	end
	return nil
end

function CourseCatalog.getCoursesForClass(pieceType: PieceType): { CourseBlueprint }
	local out: { CourseBlueprint } = {}
	for _, course in CourseCatalog.COURSES do
		if course.ownerClass == pieceType then
			table.insert(out, course)
		end
	end
	return out
end

function CourseCatalog.getCourseIdsForClass(pieceType: PieceType): { string }
	local out: { string } = {}
	for _, course in CourseCatalog.COURSES do
		if course.ownerClass == pieceType then
			table.insert(out, course.id)
		end
	end
	return out
end

-- Verifies the Section 5.2 Hard Fairness Invariant:
-- Every segment of every course is physically clearable (directly or via its low-step bypass)
-- by EVERY piece class even under 3 Fatigue stacks, any single Mirror Debuff, and -3 challenge handicap.
function CourseCatalog.validateAllCoursesReachable(): (boolean, string?)
	local bypassMaxStep = 3.5

	for _, pieceType in ClassStats.ALL_CLASSES do
		for _, debuffId in MirrorDebuffs.ORDER do
			local worstLoadout = HandicapCalc.buildLoadout(pieceType, 3, debuffId, "Master", -3)
			local maxStep = HandicapCalc.estimateMaxStepHeight(worstLoadout)
			local maxGap = HandicapCalc.estimateMaxClearableGap(worstLoadout)

			for _, course in CourseCatalog.COURSES do
				for segIndex, seg in course.segments do
					local requiredStep = if seg.hasLowBypass
						then math.min(seg.maxStepHeight, bypassMaxStep)
						else seg.maxStepHeight
					if requiredStep > maxStep then
						return false,
							`Course "{course.id}" seg #{segIndex} requires step {requiredStep}, exceeds {pieceType}+{debuffId} maxStep {maxStep}`
					end
					if seg.maxGapDistance > maxGap then
						return false,
							`Course "{course.id}" seg #{segIndex} requires gap {seg.maxGapDistance}, exceeds {pieceType}+{debuffId} maxGap {maxGap}`
					end
				end
			end
		end
	end

	return true, nil
end

return CourseCatalog
