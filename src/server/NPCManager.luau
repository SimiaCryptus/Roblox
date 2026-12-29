--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AttentionLogic = require(ReplicatedStorage.Shared.Simulation.AttentionLogic)
local CityLayout = require(ReplicatedStorage.Shared.Simulation.CityLayout)
local CombatLogic = require(ReplicatedStorage.Shared.Simulation.CombatLogic)
local FoodConfig = require(ReplicatedStorage.Shared.Config.FoodConfig)
local RatNPCAI = require(ReplicatedStorage.Shared.Simulation.RatNPCAI)
local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)
local WorldConfig = require(ReplicatedStorage.Shared.Config.WorldConfig)
local CityBuilder = require(script.Parent.CityBuilder)
local AnimalModels = require(script.Parent.Models.AnimalModels)
local NPCModels = require(script.Parent.Models.NPCModels)
local SpeciesManager = require(script.Parent.SpeciesManager)
local WorldManager = require(script.Parent.WorldManager)

export type DistrictId = WorldConfig.DistrictId

type HumanAgent = {
	chunkKey: string?,
	rig: NPCModels.HumanRig,
	model: Model,
	root: Part,
	mind: AttentionLogic.HumanMind,
	waypoints: { Vector3 },
	waypointIdx: number,
	crumbTimer: number,
	lunchDropCooldown: number,
	district: DistrictId,
	walkPhase: number,
}

type GlassDeliveryTeam = {
	chunkKey: string?,
	teamIdx: number,
	folder: Folder,
	workerARig: NPCModels.GlazierRig,
	workerBRig: NPCModels.GlazierRig,
	glassRig: NPCModels.CarriedGlassRig,
	pane: Part,
	uprightGlassCF: CFrame,
	workerABaseCF: CFrame,
	workerBBaseCF: CFrame,
	startPos: Vector3,
	endPos: Vector3,
	progress: number,
	dir: number,
	droppedTimer: number,
	district: DistrictId,
	walkPhase: number,
}

type PredatorAgent = {
	chunkKey: string?,
	kind: "Cat" | "Dog",
	rig: NPCModels.QuadrupedRig,
	root: Part,
	patrolPoints: { Vector3 },
	patrolIdx: number,
	combat: CombatLogic.PredatorCombatState,
	pounceHeightBoost: number,
	walkPhase: number,
}

type NPCRatAgent = {
	ratId: number,
	chunkKey: string?,
	model: Model,
	root: Part,
	thiefGui: BillboardGui,
	thiefLabel: TextLabel,
	rootHalfHeight: number,
	waypoints: { Vector3 },
	waypointIdx: number,
	ai: RatNPCAI.RatAIState,
	scurryPhase: number,
	scanAccum: number,
}

export type PredatorHitCallback = (
	victim: Player,
	predKind: "Cat" | "Dog",
	predPos: Vector3,
	knockbackVel: Vector3,
	hungerLoss: number,
	staminaLoss: number
) -> ()

local NPCManager = {}

local humans: { HumanAgent } = {}
local deliveryTeams: { GlassDeliveryTeam } = {}
local predators: { PredatorAgent } = {}
local npcRats: { NPCRatAgent } = {}
local cityRef: CityBuilder.CityData? = nil
local npcRootFolder: Folder? = nil
local nextHumanId = 100
local nextGlassTeamId = 100
local nextRatId = 0
local onFeedback: ((string, Vector3, string?) -> ())? = nil
local onPredatorHit: PredatorHitCallback? = nil
local animClock = 0
local coarseFrameCounter = 0

local DROP_DURATION = 4.5
local FULL_ANIM_RADIUS_SQ = 440 * 440 -- Full 60Hz articulated limb animation near players
local ACTIVE_SIM_RADIUS_SQ = 980 * 980 -- Coarse root updates mid-distance; dormant beyond 980 st

local function getGroundY(x: number, z: number): number
	local city = cityRef
	if city then
		return CityLayout.getInfiniteGroundY(city.seed, x, z)
	end
	return 0.0
end

local function animateHuman(
	rig: NPCModels.HumanRig,
	rootCF: CFrame,
	phase: number,
	speed: number,
	action: "Oblivious" | "Watch" | "Shoo" | "Chase" | "Flee",
	clock: number
)
	local stride = math.sin(phase)
	local legAmp = if speed > 14 then 0.66 else 0.42

	rig.leftLeg.model:PivotTo(
		rootCF * rig.leftLeg.restOffset * CFrame.Angles(stride * legAmp, 0, 0)
	)
	rig.rightLeg.model:PivotTo(
		rootCF * rig.rightLeg.restOffset * CFrame.Angles(-stride * legAmp, 0, 0)
	)

	if action == "Shoo" or action == "Chase" then
		-- Indignant overhead arm-waving & glaring upward at pests!
		local waveL = math.sin(clock * 13.0 + phase * 0.3)
		local waveR = math.sin(clock * 13.0 + phase * 0.3 + 0.9)
		local leftRot = CFrame.Angles(0, 0, math.rad(18) + waveL * 0.34)
			* CFrame.Angles(math.rad(152) + waveR * 0.22, 0, 0)
		local rightRot = CFrame.Angles(0, 0, math.rad(-18) - waveR * 0.34)
			* CFrame.Angles(math.rad(152) + waveL * 0.22, 0, 0)

		rig.leftArm.model:PivotTo(rootCF * rig.leftArm.restOffset * leftRot)
		rig.rightArm.model:PivotTo(rootCF * rig.rightArm.restOffset * rightRot)
		rig.head.model:PivotTo(
			rootCF
				* rig.head.restOffset
				* CFrame.Angles(math.rad(18), math.sin(clock * 9.0) * 0.24, 0)
		)
	elseif action == "Flee" then
		-- Panicked sprint arm-pump & ducked glance
		rig.leftArm.model:PivotTo(
			rootCF
				* rig.leftArm.restOffset
				* CFrame.Angles(0, 0, math.rad(12))
				* CFrame.Angles(math.rad(55) - stride * 0.72, 0, 0)
		)
		rig.rightArm.model:PivotTo(
			rootCF
				* rig.rightArm.restOffset
				* CFrame.Angles(0, 0, math.rad(-12))
				* CFrame.Angles(math.rad(55) + stride * 0.72, 0, 0)
		)
		rig.head.model:PivotTo(
			rootCF
				* rig.head.restOffset
				* CFrame.Angles(math.rad(-10), math.sin(clock * 11.0) * 0.32, 0)
		)
	else
		-- Natural stroll swing (steady carry angle on whichever hand holds coffee or lunch bag)
		local leftRot = if rig.holdsLeftProp
			then CFrame.Angles(0, 0, math.rad(-7)) * CFrame.Angles(
				math.rad(30) - stride * 0.08,
				0,
				0
			)
			else CFrame.Angles(-stride * 0.36, 0, 0)
		local rightRot = if rig.holdsRightProp
			then CFrame.Angles(0, 0, math.rad(7)) * CFrame.Angles(
				math.rad(30) + stride * 0.08,
				0,
				0
			)
			else CFrame.Angles(stride * 0.36, 0, 0)

		rig.leftArm.model:PivotTo(rootCF * rig.leftArm.restOffset * leftRot)
		rig.rightArm.model:PivotTo(rootCF * rig.rightArm.restOffset * rightRot)

		if action == "Watch" then
			rig.head.model:PivotTo(
				rootCF
					* rig.head.restOffset
					* CFrame.Angles(math.rad(14), math.sin(clock * 3.2) * 0.36, 0)
			)
		else
			rig.head.model:PivotTo(
				rootCF
					* rig.head.restOffset
					* CFrame.Angles(math.sin(phase) * 0.03, math.sin(phase * 0.5) * 0.08, 0)
			)
		end
	end
end

local function animateGlazier(
	rig: NPCModels.GlazierRig,
	rootCF: CFrame,
	phase: number,
	droppedTimer: number,
	clock: number
)
	if droppedTimer > 0 then
		-- Startled panic flail when a bird bonks the carried plate glass!
		local phaseSeed = if rig.side == "Right" then 0.0 else 1.7
		local flailA = math.sin(clock * 16.0 + phaseSeed)
		local flailB = math.cos(clock * 14.5 + phaseSeed)

		rig.leftLeg.model:PivotTo(
			rootCF * rig.leftLeg.restOffset * CFrame.Angles(flailA * 0.28, 0, 0)
		)
		rig.rightLeg.model:PivotTo(
			rootCF * rig.rightLeg.restOffset * CFrame.Angles(-flailA * 0.28, 0, 0)
		)
		rig.leftArm.model:PivotTo(
			rootCF
				* rig.leftArm.restOffset
				* CFrame.Angles(0, 0, math.rad(22) + flailA * 0.38)
				* CFrame.Angles(math.rad(148) + flailB * 0.34, 0, 0)
		)
		rig.rightArm.model:PivotTo(
			rootCF
				* rig.rightArm.restOffset
				* CFrame.Angles(0, 0, math.rad(-22) - flailB * 0.38)
				* CFrame.Angles(math.rad(148) - flailA * 0.34, 0, 0)
		)
		rig.head.model:PivotTo(
			rootCF
				* rig.head.restOffset
				* CFrame.Angles(math.rad(12) + flailB * 0.14, flailA * 0.34, 0)
		)
		return
	end

	-- Synchronized heavy-glass carrying stride, gripping vacuum lifter & corner bumper
	local stride = math.sin(phase)
	rig.leftLeg.model:PivotTo(rootCF * rig.leftLeg.restOffset * CFrame.Angles(stride * 0.35, 0, 0))
	rig.rightLeg.model:PivotTo(
		rootCF * rig.rightLeg.restOffset * CFrame.Angles(-stride * 0.35, 0, 0)
	)

	if rig.side == "Right" then
		-- Worker A (+right side): Left arm grips vacuum lifter, Right arm braces corner bumper
		rig.leftArm.model:PivotTo(
			rootCF
				* rig.leftArm.restOffset
				* CFrame.Angles(0, 0, math.rad(-14))
				* CFrame.Angles(math.rad(56) + stride * 0.04, 0, 0)
		)
		rig.rightArm.model:PivotTo(
			rootCF
				* rig.rightArm.restOffset
				* CFrame.Angles(0, 0, math.rad(30))
				* CFrame.Angles(math.rad(46) - stride * 0.04, 0, 0)
		)
		rig.head.model:PivotTo(
			rootCF * rig.head.restOffset * CFrame.Angles(math.rad(-3), math.rad(10), 0)
		)
	else
		-- Worker B (-right side): Right arm grips left vacuum lifter, Left arm braces corner bumper
		rig.rightArm.model:PivotTo(
			rootCF
				* rig.rightArm.restOffset
				* CFrame.Angles(0, 0, math.rad(14))
				* CFrame.Angles(math.rad(56) - stride * 0.04, 0, 0)
		)
		rig.leftArm.model:PivotTo(
			rootCF
				* rig.leftArm.restOffset
				* CFrame.Angles(0, 0, math.rad(-30))
				* CFrame.Angles(math.rad(46) + stride * 0.04, 0, 0)
		)
		rig.head.model:PivotTo(
			rootCF * rig.head.restOffset * CFrame.Angles(math.rad(-3), math.rad(-10), 0)
		)
	end
end

local function computeTeamTransforms(team: GlassDeliveryTeam): (CFrame, CFrame, CFrame)
	local pos = team.startPos:Lerp(team.endPos, team.progress)
	local gY = getGroundY(pos.X, pos.Z)
	local groundCenter = Vector3.new(pos.X, gY, pos.Z)
	local moveDir = (team.endPos - team.startPos).Unit * team.dir
	local right = moveDir:Cross(Vector3.yAxis).Unit

	local posA = groundCenter
		+ right * 9.6
		- moveDir * 0.75
		+ Vector3.new(0, team.workerARig.rootHalfHeight, 0)
	local posB = groundCenter
		- right * 9.6
		- moveDir * 0.75
		+ Vector3.new(0, team.workerBRig.rootHalfHeight, 0)
	local panePos = groundCenter + Vector3.new(0, team.glassRig.centerHeight, 0)

	local cfA = CFrame.lookAt(posA, posA + moveDir)
	local cfB = CFrame.lookAt(posB, posB + moveDir)
	local cfGlass = CFrame.lookAt(panePos, panePos + moveDir)
	return cfA, cfB, cfGlass
end

local function animateCat(
	rig: NPCModels.QuadrupedRig,
	rootCF: CFrame,
	phase: number,
	isStalking: boolean,
	clock: number
)
	local stride = math.sin(phase)
	local legAmp = if isStalking then 0.62 else 0.38

	rig.frontLeftLeg.model:PivotTo(
		rootCF * rig.frontLeftLeg.restOffset * CFrame.Angles(stride * legAmp, 0, 0)
	)
	rig.backRightLeg.model:PivotTo(
		rootCF * rig.backRightLeg.restOffset * CFrame.Angles(stride * legAmp, 0, 0)
	)
	rig.frontRightLeg.model:PivotTo(
		rootCF * rig.frontRightLeg.restOffset * CFrame.Angles(-stride * legAmp, 0, 0)
	)
	rig.backLeftLeg.model:PivotTo(
		rootCF * rig.backLeftLeg.restOffset * CFrame.Angles(-stride * legAmp, 0, 0)
	)

	if isStalking then
		-- Locked-on predatory stare crouched low toward prey
		rig.head.model:PivotTo(rootCF * rig.head.restOffset * CFrame.Angles(math.rad(-10), 0, 0))
	else
		rig.head.model:PivotTo(
			rootCF
				* rig.head.restOffset
				* CFrame.Angles(math.rad(4), math.sin(clock * 1.9) * 0.24, 0)
		)
	end

	-- Sinuous two-stage S-curved tail sway (lashes tensely low when stalking!)
	local tailFreq = if isStalking then 8.5 else 3.2
	local tailAmp = if isStalking then 0.52 else 0.36
	local basePitch = if isStalking then math.rad(-22) else math.rad(6)
	local baseYaw = math.sin(clock * tailFreq) * tailAmp
	local tipYaw = math.sin(clock * tailFreq - 1.35) * (tailAmp * 1.35)

	local tailBaseCF = rootCF * rig.tailBase.restOffset * CFrame.Angles(basePitch, baseYaw, 0)
	rig.tailBase.model:PivotTo(tailBaseCF)
	if rig.tailTip then
		rig.tailTip.model:PivotTo(
			tailBaseCF * rig.tailTip.restOffset * CFrame.Angles(math.rad(-10), tipYaw, 0)
		)
	end
end

local function animateDog(
	rig: NPCModels.QuadrupedRig,
	rootCF: CFrame,
	phase: number,
	isChasing: boolean,
	clock: number
)
	if isChasing then
		-- Enthusiastic bounding gallop!
		local frontL = math.sin(phase) * 0.72
		local frontR = math.sin(phase + 0.4) * 0.72
		local backL = -math.sin(phase + 0.2) * 0.74
		local backR = -math.sin(phase + 0.6) * 0.74

		rig.frontLeftLeg.model:PivotTo(
			rootCF * rig.frontLeftLeg.restOffset * CFrame.Angles(frontL, 0, 0)
		)
		rig.frontRightLeg.model:PivotTo(
			rootCF * rig.frontRightLeg.restOffset * CFrame.Angles(frontR, 0, 0)
		)
		rig.backLeftLeg.model:PivotTo(
			rootCF * rig.backLeftLeg.restOffset * CFrame.Angles(backL, 0, 0)
		)
		rig.backRightLeg.model:PivotTo(
			rootCF * rig.backRightLeg.restOffset * CFrame.Angles(backR, 0, 0)
		)
		rig.head.model:PivotTo(
			rootCF * rig.head.restOffset * CFrame.Angles(math.rad(8) + math.sin(phase) * 0.08, 0, 0)
		)
	else
		-- Happy park trot
		local stride = math.sin(phase)
		local amp = 0.46
		rig.frontLeftLeg.model:PivotTo(
			rootCF * rig.frontLeftLeg.restOffset * CFrame.Angles(stride * amp, 0, 0)
		)
		rig.backRightLeg.model:PivotTo(
			rootCF * rig.backRightLeg.restOffset * CFrame.Angles(stride * amp, 0, 0)
		)
		rig.frontRightLeg.model:PivotTo(
			rootCF * rig.frontRightLeg.restOffset * CFrame.Angles(-stride * amp, 0, 0)
		)
		rig.backLeftLeg.model:PivotTo(
			rootCF * rig.backLeftLeg.restOffset * CFrame.Angles(-stride * amp, 0, 0)
		)
		rig.head.model:PivotTo(
			rootCF
				* rig.head.restOffset
				* CFrame.Angles(
					math.rad(5) + math.sin(phase * 2) * 0.05,
					math.sin(clock * 2.4) * 0.16,
					math.sin(clock * 3.1) * 0.07
				)
		)
	end

	-- Rapidly wagging feathered golden tail!
	local wagSpeed = if isChasing then 20.0 else 10.5
	local wagAmp = if isChasing then 0.62 else 0.42
	local wagYaw = math.sin(clock * wagSpeed) * wagAmp
	local wagRoll = math.cos(clock * wagSpeed) * 0.18
	rig.tailBase.model:PivotTo(
		rootCF * rig.tailBase.restOffset * CFrame.Angles(math.rad(8), wagYaw, wagRoll)
	)
end

function NPCManager.init(
	city: CityBuilder.CityData,
	feedbackCallback: (string, Vector3, string?) -> (),
	predatorHitCallback: PredatorHitCallback?
)
	cityRef = city
	onFeedback = feedbackCallback
	onPredatorHit = predatorHitCallback
	animClock = 0
	nextHumanId = 100
	nextGlassTeamId = 100
	nextRatId = 0

	table.clear(humans)
	table.clear(deliveryTeams)
	table.clear(predators)
	table.clear(npcRats)

	local existing = Workspace:FindFirstChild("CityNPCs")
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "CityNPCs"
	folder.Parent = Workspace
	npcRootFolder = folder

	-- 1. Spawn Oblivious Human Pedestrians & Diners across all procedural parks & cafe quarters
	local humanCount = 18
	local loops = city.humanLoops
	for i = 1, humanCount do
		local loop = loops[((i - 1) % #loops) + 1]
		local wps = loop.waypoints
		local wpIdx = ((i - 1) % #wps) + 1
		local wp = wps[wpIdx]
		local nextIdx = (wpIdx % #wps) + 1
		local nextWp = wps[nextIdx]
		local distId: DistrictId = loop.district
		local groundPos = Vector3.new(wp.X, getGroundY(wp.X, wp.Z), wp.Z)

		local rig = NPCModels.buildHuman(i, groundPos, distId, folder)
		local rootPos = groundPos + Vector3.new(0, rig.rootHalfHeight, 0)
		local lookFlat = Vector3.new(nextWp.X - wp.X, 0, nextWp.Z - wp.Z)
		local initDir = if lookFlat.Magnitude > 0.01 then lookFlat.Unit else -Vector3.zAxis
		local initCF = CFrame.lookAt(rootPos, rootPos + initDir)
		rig.model:PivotTo(initCF)
		animateHuman(rig, initCF, i * 1.1, 10, "Oblivious", 0)

		table.insert(humans, {
			chunkKey = nil,
			rig = rig,
			model = rig.model,
			root = rig.root,
			mind = AttentionLogic.newHumanMind(),
			waypoints = wps,
			waypointIdx = nextIdx,
			crumbTimer = 10 + (i % 8) * 3,
			lunchDropCooldown = 0,
			district = distId,
			walkPhase = i * 1.1,
		})
	end

	-- 2. Spawn Statistically Improbable Plate-Glass Deliverymen Teams
	for idx, route in city.glassDeliveryRoutes do
		local teamFolder = Instance.new("Folder")
		teamFolder.Name = `GlassDeliveryTeam_{idx}`
		teamFolder.Parent = folder

		local startGround = Vector3.new(
			route.startPos.X,
			getGroundY(route.startPos.X, route.startPos.Z),
			route.startPos.Z
		)
		local workerARig = NPCModels.buildGlazier("Right", startGround, teamFolder)
		local workerBRig = NPCModels.buildGlazier("Left", startGround, teamFolder)
		local glassRig = NPCModels.buildCarriedGlass(idx, startGround, route.district, teamFolder)

		local team: GlassDeliveryTeam = {
			chunkKey = nil,
			teamIdx = idx,
			folder = teamFolder,
			workerARig = workerARig,
			workerBRig = workerBRig,
			glassRig = glassRig,
			pane = glassRig.pane,
			uprightGlassCF = glassRig.pane.CFrame,
			workerABaseCF = workerARig.root.CFrame,
			workerBBaseCF = workerBRig.root.CFrame,
			startPos = route.startPos,
			endPos = route.endPos,
			progress = (idx - 1) * 0.3,
			dir = 1,
			droppedTimer = 0,
			district = route.district,
			walkPhase = idx * 1.4,
		}

		local cfA, cfB, cfGlass = computeTeamTransforms(team)
		team.workerABaseCF = cfA
		team.workerBBaseCF = cfB
		team.uprightGlassCF = cfGlass
		workerARig.model:PivotTo(cfA)
		workerBRig.model:PivotTo(cfB)
		glassRig.model:PivotTo(cfGlass)
		animateGlazier(workerARig, cfA, team.walkPhase, 0, 0)
		animateGlazier(workerBRig, cfB, team.walkPhase + math.pi, 0, 0)

		table.insert(deliveryTeams, team)
	end

	-- 3. Spawn Aggressive Terrestrial Predators across procedural blocks (Cats + Dogs)
	local catCount = math.min(5, #city.catPatrolGroups)
	for c = 1, catCount do
		local grp = city.catPatrolGroups[c]
		local catStart = grp[1]
		local catGround = Vector3.new(catStart.X, getGroundY(catStart.X, catStart.Z), catStart.Z)
		local catRig = NPCModels.buildAlleyCat(catGround, folder)
		catRig.model.Name = `AlleyCat_{c}`
		animateCat(catRig, catRig.root.CFrame, c * 0.9, false, 0)
		table.insert(predators, {
			chunkKey = nil,
			kind = "Cat" :: "Cat" | "Dog",
			rig = catRig,
			root = catRig.root,
			patrolPoints = grp,
			patrolIdx = 1,
			combat = CombatLogic.newPredatorState("Cat"),
			pounceHeightBoost = 0,
			walkPhase = c * 0.9,
		})
	end

	local dogCount = math.min(5, #city.dogPatrolGroups)
	for d = 1, dogCount do
		local grp = city.dogPatrolGroups[d]
		local dogStart = grp[1]
		local dogGround = Vector3.new(dogStart.X, getGroundY(dogStart.X, dogStart.Z), dogStart.Z)
		local dogRig = NPCModels.buildParkDog(dogGround, folder)
		dogRig.model.Name = `ParkDog_{d}`
		animateDog(dogRig, dogRig.root.CFrame, d * 1.2, false, 0)
		table.insert(predators, {
			chunkKey = nil,
			kind = "Dog" :: "Cat" | "Dog",
			rig = dogRig,
			root = dogRig.root,
			patrolPoints = grp,
			patrolIdx = 1,
			combat = CombatLogic.newPredatorState("Dog"),
			pounceHeightBoost = 0,
			walkPhase = d * 1.2,
		})
	end

	-- 4. Spawn 16 Foraging & Food-Stealing NPC Street Rats across parks, cafe patios & alleys (Hawk prey!)
	local ratRoutes: { { Vector3 } } = {}
	for _, lp in city.humanLoops do
		ratRoutes[#ratRoutes + 1] = lp.waypoints
	end
	for _, cp in city.catPatrolGroups do
		ratRoutes[#ratRoutes + 1] = cp
	end
	if #ratRoutes > 0 then
		for r = 1, 16 do
			local route = ratRoutes[((r - 1) % #ratRoutes) + 1]
			NPCManager.spawnNPCRatOnRoute(nil, route, (r % #route) + 1, 2.5 + (r % 5) * 1.6)
		end
	end
end

function NPCManager.spawnNPCRatOnRoute(
	chunkKey: string?,
	route: { Vector3 },
	startIdx: number,
	initialStealDelay: number
)
	local folder = npcRootFolder
	if not folder or #route == 0 then
		return
	end
	nextRatId += 1
	local rId = nextRatId
	local ratDef = SpeciesConfig.get("Rat")
	local rootHalfH = 0.30

	local wp = route[((startIdx - 1) % #route) + 1]
	local spawnPos =
		Vector3.new(wp.X + 3.5, getGroundY(wp.X + 3.5, wp.Z - 3.5) + rootHalfH, wp.Z - 3.5)

	local model = Instance.new("Model")
	model.Name = `StreetRat_{rId}`

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(0.85, 0.65, 1.55)
	root.CFrame = CFrame.new(spawnPos)
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = true
	root.Transparency = 1
	root.CollisionGroup = "RatHull"
	root:SetAttribute("NPCRatId", rId)
	root:SetAttribute("RatAlive", true)
	root:SetAttribute("CarryingLoot", false)
	root:SetAttribute("LootName", "")
	root.Parent = model
	model.PrimaryPart = root

	AnimalModels.populateRigVisuals(model, root, ratDef)
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.CollisionGroup = "RatHull"
		end
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = "RatThiefBadge"
	bb.Size = UDim2.fromOffset(210, 42)
	bb.StudsOffset = Vector3.new(0, 2.0, 0)
	bb.MaxDistance = 165
	bb.AlwaysOnTop = false
	bb.Enabled = false
	bb.Parent = root

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(46, 22, 16)
	lbl.BackgroundTransparency = 0.18
	lbl.BorderSizePixel = 0
	lbl.Text = "RAT THIEF!"
	lbl.TextColor3 = Color3.fromRGB(255, 214, 96)
	lbl.TextStrokeTransparency = 0.3
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 12
	lbl.TextWrapped = true
	lbl.Parent = bb

	local crn = Instance.new("UICorner")
	crn.CornerRadius = UDim.new(0, 6)
	crn.Parent = lbl

	CollectionService:AddTag(model, "NPCRat")
	CollectionService:AddTag(root, "NPCRatRoot")
	model.Parent = folder

	local offsetRoute: { Vector3 } = {}
	local offAngle = (rId % 8) * (math.pi * 0.25)
	local offX = math.cos(offAngle) * 5.5
	local offZ = math.sin(offAngle) * 5.5
	for _, pt in route do
		offsetRoute[#offsetRoute + 1] = Vector3.new(pt.X + offX, pt.Y, pt.Z + offZ)
	end

	npcRats[#npcRats + 1] = {
		ratId = rId,
		chunkKey = chunkKey,
		model = model,
		root = root,
		thiefGui = bb,
		thiefLabel = lbl,
		rootHalfHeight = rootHalfH,
		waypoints = offsetRoute,
		waypointIdx = (startIdx % #offsetRoute) + 1,
		ai = RatNPCAI.newState(initialStealDelay),
		scurryPhase = rId * 1.3,
		scanAccum = (rId % 5) * 0.12,
	}
end

function NPCManager.spawnChunkNPCs(key: string, chunkPlan: CityLayout.InfiniteChunkPlan)
	local folder = npcRootFolder
	if not folder then
		return
	end

	if chunkPlan.humanLoop then
		nextHumanId += 1
		local wps: { Vector3 } = {}
		for _, v in chunkPlan.humanLoop.waypoints do
			table.insert(wps, Vector3.new(v.x, v.y, v.z))
		end
		local wp = wps[1]
		local groundPos = Vector3.new(wp.X, getGroundY(wp.X, wp.Z), wp.Z)
		local rig =
			NPCModels.buildHuman(nextHumanId, groundPos, chunkPlan.humanLoop.district, folder)
		table.insert(humans, {
			chunkKey = key,
			rig = rig,
			model = rig.model,
			root = rig.root,
			mind = AttentionLogic.newHumanMind(),
			waypoints = wps,
			waypointIdx = math.min(2, #wps),
			crumbTimer = 14,
			lunchDropCooldown = 0,
			district = chunkPlan.humanLoop.district,
			walkPhase = nextHumanId * 0.7,
		})
		NPCManager.spawnNPCRatOnRoute(key, wps, 1, 3.0)
	end

	if chunkPlan.glassRoute then
		nextGlassTeamId += 1
		local tId = nextGlassTeamId
		local rt = chunkPlan.glassRoute
		local teamFolder = Instance.new("Folder")
		teamFolder.Name = `GlassDeliveryTeam_{tId}`
		teamFolder.Parent = folder

		local sPos = Vector3.new(rt.startPos.x, rt.startPos.y, rt.startPos.z)
		local ePos = Vector3.new(rt.endPos.x, rt.endPos.y, rt.endPos.z)
		local startGround = Vector3.new(sPos.X, getGroundY(sPos.X, sPos.Z), sPos.Z)
		local workerARig = NPCModels.buildGlazier("Right", startGround, teamFolder)
		local workerBRig = NPCModels.buildGlazier("Left", startGround, teamFolder)
		local glassRig = NPCModels.buildCarriedGlass(tId, startGround, rt.district, teamFolder)

		local team: GlassDeliveryTeam = {
			chunkKey = key,
			teamIdx = tId,
			folder = teamFolder,
			workerARig = workerARig,
			workerBRig = workerBRig,
			glassRig = glassRig,
			pane = glassRig.pane,
			uprightGlassCF = glassRig.pane.CFrame,
			workerABaseCF = workerARig.root.CFrame,
			workerBBaseCF = workerBRig.root.CFrame,
			startPos = sPos,
			endPos = ePos,
			progress = 0.2,
			dir = 1,
			droppedTimer = 0,
			district = rt.district,
			walkPhase = 0,
		}
		local cfA, cfB, cfGlass = computeTeamTransforms(team)
		team.workerABaseCF = cfA
		team.workerBBaseCF = cfB
		team.uprightGlassCF = cfGlass
		workerARig.model:PivotTo(cfA)
		workerBRig.model:PivotTo(cfB)
		glassRig.model:PivotTo(cfGlass)
		table.insert(deliveryTeams, team)
	end

	if chunkPlan.catPatrol then
		local pts: { Vector3 } = {}
		for _, v in chunkPlan.catPatrol do
			table.insert(pts, Vector3.new(v.x, v.y, v.z))
		end
		local s = pts[1]
		local catRig = NPCModels.buildAlleyCat(Vector3.new(s.X, getGroundY(s.X, s.Z), s.Z), folder)
		catRig.model.Name = `AlleyCat_{key}`
		table.insert(predators, {
			chunkKey = key,
			kind = "Cat" :: "Cat" | "Dog",
			rig = catRig,
			root = catRig.root,
			patrolPoints = pts,
			patrolIdx = 1,
			combat = CombatLogic.newPredatorState("Cat"),
			pounceHeightBoost = 0,
			walkPhase = 0,
		})
		NPCManager.spawnNPCRatOnRoute(key, pts, 2, 4.0)
	end

	if chunkPlan.dogPatrol then
		local pts: { Vector3 } = {}
		for _, v in chunkPlan.dogPatrol do
			table.insert(pts, Vector3.new(v.x, v.y, v.z))
		end
		local s = pts[1]
		local dogRig = NPCModels.buildParkDog(Vector3.new(s.X, getGroundY(s.X, s.Z), s.Z), folder)
		dogRig.model.Name = `ParkDog_{key}`
		table.insert(predators, {
			chunkKey = key,
			kind = "Dog" :: "Cat" | "Dog",
			rig = dogRig,
			root = dogRig.root,
			patrolPoints = pts,
			patrolIdx = 1,
			combat = CombatLogic.newPredatorState("Dog"),
			pounceHeightBoost = 0,
			walkPhase = 0,
		})
	end
end

function NPCManager.despawnChunkNPCs(key: string)
	for i = #humans, 1, -1 do
		if humans[i].chunkKey == key then
			humans[i].model:Destroy()
			table.remove(humans, i)
		end
	end
	for i = #deliveryTeams, 1, -1 do
		if deliveryTeams[i].chunkKey == key then
			deliveryTeams[i].folder:Destroy()
			table.remove(deliveryTeams, i)
		end
	end
	for i = #predators, 1, -1 do
		if predators[i].chunkKey == key then
			predators[i].rig.model:Destroy()
			table.remove(predators, i)
		end
	end
	for i = #npcRats, 1, -1 do
		local rat = npcRats[i]
		if rat.chunkKey == key then
			if rat.ai.carriedFoodUid ~= nil then
				WorldManager.releaseFoodFromNPCRat(rat.ai.carriedFoodUid, nil)
			end
			rat.model:Destroy()
			table.remove(npcRats, i)
		end
	end
end

local function clearRatThiefVisuals(rat: NPCRatAgent)
	rat.thiefGui.Enabled = false
	rat.root:SetAttribute("CarryingLoot", false)
	rat.root:SetAttribute("LootName", "")
end

function NPCManager.onRatLootStolenByPlayer(ratId: number, _playerPos: Vector3)
	for _, rat in npcRats do
		if rat.ratId == ratId then
			local ratPos = rat.root.Position
			clearRatThiefVisuals(rat)
			RatNPCAI.onFoodStolenBack(rat.ai)
			local cb = onFeedback
			if cb then
				cb("RatTheft", ratPos, "SQUEAK!! Street Rat lost its stolen food!")
			end
			return
		end
	end
end

function NPCManager.tryHawkEatRat(ratId: number, hawkPos: Vector3): (boolean, number, string?)
	for _, rat in npcRats do
		if rat.ratId == ratId and rat.ai.mode ~= "Eaten" then
			local ratPos = rat.root.Position
			if (ratPos - hawkPos).Magnitude > 19.0 then
				return false, 0, nil
			end

			local prevLootName = rat.ai.carriedFoodName
			local pts, droppedUid = RatNPCAI.onEatenByHawk(rat.ai)
			clearRatThiefVisuals(rat)
			rat.root:SetAttribute("RatAlive", false)

			if droppedUid ~= nil then
				local dropPos =
					Vector3.new(ratPos.X, getGroundY(ratPos.X, ratPos.Z) + 1.5, ratPos.Z)
				WorldManager.releaseFoodFromNPCRat(droppedUid, dropPos)
			end

			-- Hide eaten rat underground until its respawn timer completes!
			rat.root.CFrame = CFrame.new(ratPos.X, -240, ratPos.Z)
			return true, pts, prevLootName
		end
	end
	return false, 0, nil
end

function NPCManager.handleRaccoonSwipe(player: Player, attackerPos: Vector3): (number, boolean)
	local sp = SpeciesConfig.get(SpeciesManager.getSpecies(player))
	if not sp.ground.canFightPredators then
		return 0, false
	end

	local atkVec = { x = attackerPos.X, y = attackerPos.Y, z = attackerPos.Z }
	local hitCount = 0
	local anyDefeated = false

	-- Hissing & swiping also frightens nearby humans!
	NPCManager.alertHumansNear(attackerPos, 28, 12, 75, sp.id)

	for _, pred in predators do
		local pPos = pred.root.Position
		local res = CombatLogic.applyRaccoonSwipe(
			sp,
			atkVec,
			{ x = pPos.X, y = pPos.Y, z = pPos.Z },
			pred.combat
		)
		if res.hit then
			hitCount += 1
			-- Knock the cat or dog backward visually!
			local kb = Vector3.new(res.knockbackDir.x * 7.5, 0, res.knockbackDir.z * 7.5)
			local newXZ = Vector3.new(pPos.X + kb.X, 0, pPos.Z + kb.Z)
			local newY = getGroundY(newXZ.X, newXZ.Z) + pred.rig.rootHalfHeight
			local knockedPos = Vector3.new(newXZ.X, newY, newXZ.Z)
			pred.rig.model:PivotTo(
				CFrame.lookAt(knockedPos, Vector3.new(attackerPos.X, newY, attackerPos.Z))
			)

			local cb = onFeedback
			if res.defeated then
				anyDefeated = true
				if cb then
					local fleeMsg = if pred.kind == "Dog"
						then "YELP! Raccoon sent the Dog retreating!"
						else "MEOWR! Raccoon fought off the Alley Cat!"
					cb("PredatorRetreat", knockedPos, fleeMsg)
				end
			elseif cb then
				local hitMsg = if pred.kind == "Dog"
					then "POW! Raccoon swiped the Dog!"
					else "SMACK! Raccoon swatted the Cat!"
				cb("RaccoonSwipe", knockedPos, hitMsg)
			end
		end
	end

	-- Raccoon swipe also startles any nearby food-carrying Street Rat into dropping its stolen loot!
	for _, rat in npcRats do
		if rat.ai.mode ~= "Eaten" and (rat.root.Position - attackerPos).Magnitude <= 12.5 then
			local ratPos = rat.root.Position
			if rat.ai.carriedFoodUid ~= nil then
				local droppedUid = rat.ai.carriedFoodUid
				local dropPos =
					Vector3.new(ratPos.X, getGroundY(ratPos.X, ratPos.Z) + 1.5, ratPos.Z)
				WorldManager.releaseFoodFromNPCRat(droppedUid, dropPos)
			end
			clearRatThiefVisuals(rat)
			RatNPCAI.onFoodStolenBack(rat.ai)
			hitCount += 1
			local cb = onFeedback
			if cb then
				cb("RaccoonSwipe", ratPos, "SQUEAK! Raccoon smacked the Thief Rat's loot loose!")
			end
		end
	end

	return hitCount, anyDefeated
end

function NPCManager.notifyGlassTeamHit(teamIdx: number)
	local team: GlassDeliveryTeam? = nil
	for _, t in deliveryTeams do
		if t.teamIdx == teamIdx then
			team = t
			break
		end
	end
	if not team or team.droppedTimer > 0 then
		return
	end
	team.droppedTimer = DROP_DURATION
	-- Tilt entire plate-glass assembly dramatically and drop a snack from the startled worker
	local tiltedCF = team.uprightGlassCF
		* CFrame.new(0, -2.4, 0)
		* CFrame.Angles(math.rad(68), 0, math.rad(18))
	team.glassRig.model:PivotTo(tiltedCF)
	WorldManager.spawnFood(
		"Sandwich",
		team.pane.Position + Vector3.new(0, 2, 0),
		team.district,
		{ isHumanFood = true }
	)
	WorldManager.addDistrictHeat(team.district, 12)
	if onFeedback then
		onFeedback("GlassDrop", team.pane.Position, "WHOA! Watch the glass—my lunch!")
	end
end

function NPCManager.getNearestHumanDistance(pos: Vector3): (number, Vector3?)
	local bestDist = 9999
	local bestPos: Vector3? = nil
	for _, h in humans do
		local d = (h.root.Position - pos).Magnitude
		if d < bestDist then
			bestDist = d
			bestPos = h.root.Position
		end
	end
	return bestDist, bestPos
end

local HUMAN_SNACK_POOL: { FoodConfig.FoodId } = {
	"FrenchFry",
	"Sandwich",
	"BagOfChips",
	"HotDog",
	"Crumb",
}

local STARTLED_LUNCH_POOL: { FoodConfig.FoodId } = {
	"Sandwich",
	"HotDog",
	"BagOfChips",
}

function NPCManager.alertHumansNear(
	pos: Vector3,
	radius: number,
	irritation: number,
	fear: number,
	speciesId: string
)
	for _, h in humans do
		local dist = (h.root.Position - pos).Magnitude
		if dist <= radius then
			AttentionLogic.applyStimulus(h.mind, 35, irritation, fear, speciesId)
			if dist <= 15 and (irritation >= 18 or fear >= 18) and h.lunchDropCooldown <= 0 then
				h.lunchDropCooldown = 32
				local droppedKind = STARTLED_LUNCH_POOL[math.random(1, #STARTLED_LUNCH_POOL)]
				local dropXZ = h.root.Position + Vector3.new(2.2, 0, 2.2)
				local dropPos =
					Vector3.new(dropXZ.X, getGroundY(dropXZ.X, dropXZ.Z) + 1.6, dropXZ.Z)
				WorldManager.spawnFood(droppedKind, dropPos, h.district, { isHumanFood = true })
				local cb = onFeedback
				if cb then
					cb(
						"HumanFumble",
						h.root.Position,
						"STARTLED! Human fumbled their food—steal it!"
					)
				end
			end
		end
	end
end

local function findNearestPlayerRoot(
	pos: Vector3,
	maxDist: number,
	maxAltitude: number
): (Player?, BasePart?)
	local bestPlr: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDist = maxDist
	for _, plr in Players:GetPlayers() do
		if not SpeciesManager.isSpawnProtected(plr) then
			local root = SpeciesManager.getRoot(plr)
			if root and root.Position.Y <= maxAltitude then
				local d = (root.Position - pos).Magnitude
				if d < bestDist then
					bestDist = d
					bestPlr = plr
					bestRoot = root
				end
			end
		end
	end
	return bestPlr, bestRoot
end

function NPCManager.step(dt: number)
	local city = cityRef
	if not city then
		return
	end
	animClock += dt
	coarseFrameCounter = (coarseFrameCounter + 1) % 4
	local runCoarseThisFrame = (coarseFrameCounter == 0)

	local playerPositions: { Vector3 } = {}
	for _, plr in Players:GetPlayers() do
		local root = SpeciesManager.getRoot(plr)
		if root then
			playerPositions[#playerPositions + 1] = root.Position
		end
	end

	local function nearestPlayerDistSq(worldPos: Vector3): number
		if #playerPositions == 0 then
			return 0
		end
		local best = math.huge
		for _, p in playerPositions do
			local dx = p.X - worldPos.X
			local dz = p.Z - worldPos.Z
			local dSq = dx * dx + dz * dz
			if dSq < best then
				best = dSq
			end
		end
		return best
	end

	-- 1. Update Moving Traffic Cars along nearby East-West Boulevards & North-South Avenues
	for _, spec in city.movingTraffic do
		local car = spec.model
		local piv = car:GetPivot()
		local pos = piv.Position
		local dSq = nearestPlayerDistSq(pos)
		if dSq > ACTIVE_SIM_RADIUS_SQ then
			continue
		end
		if dSq > FULL_ANIM_RADIUS_SQ and not runCoarseThisFrame then
			continue
		end
		local effDt = if dSq > FULL_ANIM_RADIUS_SQ then dt * 4 else dt
		if spec.axis == "X" then
			local nx = pos.X + spec.speed * effDt
			if nx > spec.maxCoord then
				nx = spec.minCoord
			elseif nx < spec.minCoord then
				nx = spec.maxCoord
			end
			pos = Vector3.new(nx, pos.Y, pos.Z)
		else
			local nz = pos.Z + spec.speed * effDt
			if nz > spec.maxCoord then
				nz = spec.minCoord
			elseif nz < spec.minCoord then
				nz = spec.maxCoord
			end
			pos = Vector3.new(pos.X, pos.Y, nz)
		end
		car:PivotTo(CFrame.new(pos) * piv.Rotation)
	end

	-- 2. Update Humans (Routine + Systemic Awareness/Irritation/Fear + Distance-Culled Limb Animation)
	for _, h in humans do
		local dSq = nearestPlayerDistSq(h.root.Position)
		if dSq > ACTIVE_SIM_RADIUS_SQ then
			continue
		end
		AttentionLogic.decayHumanMind(h.mind, dt)
		local action = AttentionLogic.getHumanAction(h.mind)
		if h.lunchDropCooldown > 0 then
			h.lunchDropCooldown = math.max(0, h.lunchDropCooldown - dt)
		end

		-- Periodically drop snacks/crumbs while walking & dining near active players
		h.crumbTimer -= dt
		if h.crumbTimer <= 0 then
			h.crumbTimer = 16 + math.random(0, 10)
			if action == "Oblivious" and dSq <= FULL_ANIM_RADIUS_SQ then
				local snack = HUMAN_SNACK_POOL[math.random(1, #HUMAN_SNACK_POOL)]
				local dropX = h.root.Position.X
				local dropZ = h.root.Position.Z + 2.8
				local dropPos = Vector3.new(dropX, getGroundY(dropX, dropZ) + 1.5, dropZ)
				WorldManager.spawnFood(snack, dropPos, h.district, { isHumanFood = true })
			end
		end

		if dSq > FULL_ANIM_RADIUS_SQ and not runCoarseThisFrame then
			continue
		end
		local effDt = if dSq > FULL_ANIM_RADIUS_SQ then dt * 4 else dt

		local targetPos = h.waypoints[h.waypointIdx]
		local speed = 10
		if action == "Chase" then
			local _, nearRoot = findNearestPlayerRoot(h.root.Position, 45, 16)
			if nearRoot then
				targetPos = Vector3.new(nearRoot.Position.X, 3, nearRoot.Position.Z)
				speed = 18
			end
		elseif action == "Flee" then
			speed = 20
		end

		local flatPos = Vector3.new(h.root.Position.X, 0, h.root.Position.Z)
		local goal = Vector3.new(targetPos.X, 0, targetPos.Z)
		local diff = goal - flatPos
		local targetCF = h.root.CFrame

		if diff.Magnitude < 4 then
			h.waypointIdx = (h.waypointIdx % #h.waypoints) + 1
		else
			local dir = diff.Unit
			local nextXZ = flatPos + dir * math.min(diff.Magnitude, speed * effDt)
			h.walkPhase += effDt * speed * 0.52
			local bob = if dSq <= FULL_ANIM_RADIUS_SQ
				then math.abs(math.sin(h.walkPhase)) * 0.16
				else 0
			local centerY = getGroundY(nextXZ.X, nextXZ.Z) + h.rig.rootHalfHeight + bob
			local stepPos = Vector3.new(nextXZ.X, centerY, nextXZ.Z)
			local forwardLean = if speed > 14 then math.rad(-5) else 0
			targetCF = CFrame.lookAt(stepPos, stepPos + dir) * CFrame.Angles(forwardLean, 0, 0)
			h.model:PivotTo(targetCF)
		end

		if dSq <= FULL_ANIM_RADIUS_SQ then
			animateHuman(h.rig, targetCF, h.walkPhase, speed, action, animClock)
		end
	end

	-- 3. Update Plate-Glass Deliverymen Teams
	for _, team in deliveryTeams do
		local dSq = nearestPlayerDistSq(team.pane.Position)
		if dSq > ACTIVE_SIM_RADIUS_SQ and team.droppedTimer <= 0 then
			continue
		end
		if dSq > FULL_ANIM_RADIUS_SQ and team.droppedTimer <= 0 and not runCoarseThisFrame then
			continue
		end
		local effDt = if dSq > FULL_ANIM_RADIUS_SQ and team.droppedTimer <= 0 then dt * 4 else dt

		if team.droppedTimer > 0 then
			team.droppedTimer = math.max(0, team.droppedTimer - dt)
			local recoverAlpha = math.clamp((0.65 - team.droppedTimer) / 0.65, 0, 1)
			local wobble = math.sin(animClock * 18.0)
				* 0.04
				* math.clamp(team.droppedTimer / 3, 0, 1)
			local droppedCF = team.uprightGlassCF
				* CFrame.new(0, -2.4, 0)
				* CFrame.Angles(math.rad(68) + wobble, 0, math.rad(18) - wobble)
			local paneCF = if recoverAlpha > 0
				then droppedCF:Lerp(team.uprightGlassCF, recoverAlpha)
				else droppedCF
			team.glassRig.model:PivotTo(paneCF)

			-- Startled glaziers hop and flail arms in panic while recovering the glass
			local hopA = math.abs(math.sin(animClock * 14.0)) * 0.36 * (1 - recoverAlpha)
			local hopB = math.abs(math.sin(animClock * 14.0 + 1.2)) * 0.36 * (1 - recoverAlpha)
			local panicCFA = team.workerABaseCF
				* CFrame.new(0, hopA, 0)
				* CFrame.Angles(0, math.rad(28) * (1 - recoverAlpha), 0)
			local panicCFB = team.workerBBaseCF
				* CFrame.new(0, hopB, 0)
				* CFrame.Angles(0, math.rad(-28) * (1 - recoverAlpha), 0)
			team.workerARig.model:PivotTo(panicCFA)
			team.workerBRig.model:PivotTo(panicCFB)
			animateGlazier(team.workerARig, panicCFA, team.walkPhase, team.droppedTimer, animClock)
			animateGlazier(
				team.workerBRig,
				panicCFB,
				team.walkPhase + math.pi,
				team.droppedTimer,
				animClock
			)
			continue
		end

		local prevProgress = team.progress
		team.progress += team.dir * effDt * 0.14
		if team.progress >= 1 then
			team.progress = 1
			team.dir = -1
		elseif team.progress <= 0 then
			team.progress = 0
			team.dir = 1
		end
		local movedStuds = math.abs(team.progress - prevProgress)
			* (team.endPos - team.startPos).Magnitude
		team.walkPhase += movedStuds * 0.55

		local cfA, cfB, cfGlass = computeTeamTransforms(team)
		team.workerABaseCF = cfA
		team.workerBBaseCF = cfB
		team.uprightGlassCF = cfGlass

		local bobA = if dSq <= FULL_ANIM_RADIUS_SQ
			then math.abs(math.sin(team.walkPhase)) * 0.12
			else 0
		local bobB = if dSq <= FULL_ANIM_RADIUS_SQ
			then math.abs(math.sin(team.walkPhase + math.pi)) * 0.12
			else 0
		local walkCFA = cfA * CFrame.new(0, bobA, 0)
		local walkCFB = cfB * CFrame.new(0, bobB, 0)
		local walkGlassCF = cfGlass * CFrame.new(0, (bobA + bobB) * 0.4, 0)

		team.workerARig.model:PivotTo(walkCFA)
		team.workerBRig.model:PivotTo(walkCFB)
		team.glassRig.model:PivotTo(walkGlassCF)
		if dSq <= FULL_ANIM_RADIUS_SQ then
			animateGlazier(team.workerARig, walkCFA, team.walkPhase, 0, animClock)
			animateGlazier(team.workerBRig, walkCFB, team.walkPhase + math.pi, 0, animClock)
		end
	end

	-- 4. Update Aggressive Terrestrial Predators (Cat Stalk/Pounce + Dog Pursuit + Raccoon Retreat!)
	for _, pred in predators do
		local dSq = nearestPlayerDistSq(pred.root.Position)
		local st = pred.combat
		CombatLogic.stepTimers(st, dt)
		if dSq > ACTIVE_SIM_RADIUS_SQ and st.retreatTimer <= 0 then
			continue
		end
		if dSq > FULL_ANIM_RADIUS_SQ and st.retreatTimer <= 0 and not runCoarseThisFrame then
			continue
		end
		local effDt = if dSq > FULL_ANIM_RADIUS_SQ and st.retreatTimer <= 0 then dt * 4 else dt

		if st.stunTimer > 0 then
			-- Stunned briefly after taking a heavy Raccoon paw swipe!
			continue
		end

		local curXZ = Vector3.new(pred.root.Position.X, 0, pred.root.Position.Z)
		local targetXZ: Vector3
		local speed: number
		local isChasing = false
		local chasedPlr: Player? = nil
		local chasedRoot: BasePart? = nil

		if st.retreatTimer > 0 then
			-- Sent packing by a Raccoon brawler! Sprint away in panic!
			local threatXZ = Vector3.new(st.retreatFrom.x, 0, st.retreatFrom.z)
			local away = curXZ - threatXZ
			local fleeDir = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
			targetXZ = curXZ + fleeDir * 50
			speed = 46
			isChasing = true
			pred.pounceHeightBoost = 0
		else
			-- Hunt nearest player within aggressive aggro range (skipping underground sewer Rats at Y < -3)
			local preyPlr, preyRoot =
				findNearestPlayerRoot(pred.root.Position, st.aggroRange, st.maxPreyAltitude)
			if preyRoot and preyRoot.Position.Y < -3 then
				preyPlr = nil
				preyRoot = nil
			end

			isChasing = preyRoot ~= nil and preyPlr ~= nil
			if preyRoot and preyPlr then
				chasedPlr = preyPlr
				chasedRoot = preyRoot
				targetXZ = Vector3.new(preyRoot.Position.X, 0, preyRoot.Position.Z)
				speed = st.chaseSpeed
				local horizDist = (targetXZ - curXZ).Magnitude

				-- Cat launches an airborne ambush pounce leap when within 8..18 studs!
				if
					pred.kind == "Cat"
					and horizDist <= 18
					and horizDist > st.attackRange
					and CombatLogic.canAttack(st)
					and st.pounceTimer <= 0
				then
					st.pounceTimer = 0.55
				end
				if st.pounceTimer > 0 then
					speed = 54
					local arc = math.sin((st.pounceTimer / 0.55) * math.pi)
					local targetLift =
						math.clamp(preyRoot.Position.Y - getGroundY(curXZ.X, curXZ.Z), 2.5, 16)
					pred.pounceHeightBoost = arc * targetLift
				else
					pred.pounceHeightBoost = 0
				end
			else
				pred.pounceHeightBoost = 0
				local wp = pred.patrolPoints[pred.patrolIdx]
				targetXZ = Vector3.new(wp.X, 0, wp.Z)
				speed = if pred.kind == "Cat" then 13 else 18
				if (targetXZ - curXZ).Magnitude < 4 then
					pred.patrolIdx = (pred.patrolIdx % #pred.patrolPoints) + 1
				end
			end
		end

		local diff = targetXZ - curXZ
		local rootCF = pred.root.CFrame
		local actualPredPos = pred.root.Position

		if diff.Magnitude > 0.5 then
			local dir = diff.Unit
			local nextXZ = curXZ + dir * math.min(diff.Magnitude, speed * effDt)
			local strideScale = if pred.kind == "Cat" then 0.85 else 0.72
			pred.walkPhase += effDt * speed * strideScale

			local baseGroundY = getGroundY(nextXZ.X, nextXZ.Z) + pred.rig.rootHalfHeight
			local yOffset = pred.pounceHeightBoost
			local pitchTilt = 0
			if pred.kind == "Cat" then
				if pred.pounceHeightBoost > 0.5 then
					pitchTilt = math.rad(18)
				else
					yOffset += if isChasing
						then -0.30 + math.abs(math.sin(pred.walkPhase)) * 0.14
						else math.abs(math.sin(pred.walkPhase)) * 0.07
					pitchTilt = if isChasing then math.rad(-5) else 0
				end
			else
				yOffset += if isChasing
					then math.abs(math.sin(pred.walkPhase)) * 0.34
					else math.abs(math.sin(pred.walkPhase)) * 0.10
				pitchTilt = if isChasing then math.sin(pred.walkPhase) * 0.12 else 0
			end

			actualPredPos = Vector3.new(nextXZ.X, baseGroundY + yOffset, nextXZ.Z)
			rootCF = CFrame.lookAt(actualPredPos, actualPredPos + dir)
				* CFrame.Angles(pitchTilt, 0, 0)
			pred.rig.model:PivotTo(rootCF)
		end

		-- Check close-quarters bite/claw contact against the predator's actual 3D body position!
		if chasedPlr and chasedRoot and CombatLogic.canAttack(st) then
			local predVec = { x = actualPredPos.X, y = actualPredPos.Y, z = actualPredPos.Z }
			local preyVec = {
				x = chasedRoot.Position.X,
				y = chasedRoot.Position.Y,
				z = chasedRoot.Position.Z,
			}
			if CombatLogic.isWithinAttackReach(st, predVec, preyVec) then
				st.pounceCooldown = if pred.kind == "Cat" then 1.65 else 1.80
				st.pounceTimer = 0
				pred.pounceHeightBoost = 0

				local kbVec, hungerLoss, staminaLoss =
					CombatLogic.computePredatorKnockback(pred.kind, predVec, preyVec)

				local cb = onFeedback
				if cb then
					local msg = if pred.kind == "Cat"
						then "HISSS-SLASH! Alley Cat pounced!"
						else "SNARL-CHOMP! Aggressive Dog attack!"
					cb("PredatorAlert", actualPredPos, msg)
				end

				WorldManager.removeCarrier(chasedPlr)
				SpeciesManager.setCarryMass(chasedPlr, 0)

				local hitCb = onPredatorHit
				if hitCb then
					hitCb(
						chasedPlr,
						pred.kind,
						actualPredPos,
						Vector3.new(kbVec.x, kbVec.y, kbVec.z),
						hungerLoss,
						staminaLoss
					)
				end
			end
		end

		if dSq <= FULL_ANIM_RADIUS_SQ then
			if pred.kind == "Cat" then
				animateCat(pred.rig, rootCF, pred.walkPhase, isChasing, animClock)
			else
				animateDog(pred.rig, rootCF, pred.walkPhase, isChasing, animClock)
			end
		end
	end

	-- 5. Update Foraging & Food-Stealing NPC Street Rats (Hawk Prey & Chaseable Loot Thieves!)
	for _, rat in npcRats do
		local timerRes = RatNPCAI.stepTimers(rat.ai, dt)
		if timerRes.respawned then
			local wp = rat.waypoints[rat.waypointIdx]
			local spawnPos = Vector3.new(wp.X, getGroundY(wp.X, wp.Z) + rat.rootHalfHeight, wp.Z)
			rat.root.CFrame = CFrame.new(spawnPos)
			rat.root:SetAttribute("RatAlive", true)
			clearRatThiefVisuals(rat)
		end
		if timerRes.dropExpiredFoodUid ~= nil then
			local rp = rat.root.Position
			WorldManager.releaseFoodFromNPCRat(
				timerRes.dropExpiredFoodUid,
				Vector3.new(rp.X, getGroundY(rp.X, rp.Z) + 1.4, rp.Z)
			)
			clearRatThiefVisuals(rat)
		end

		if rat.ai.mode == "Eaten" then
			continue
		end

		local dSq = nearestPlayerDistSq(rat.root.Position)
		if dSq > ACTIVE_SIM_RADIUS_SQ then
			continue
		end
		if dSq > FULL_ANIM_RADIUS_SQ and not runCoarseThisFrame then
			continue
		end
		local effDt = if dSq > FULL_ANIM_RADIUS_SQ then dt * 4 else dt

		local curPos = rat.root.Position
		local curXZ = Vector3.new(curPos.X, 0, curPos.Z)

		-- Verify carried food still exists and wasn't snatched away
		if rat.ai.mode == "CarryingLoot" then
			local cUid = rat.ai.carriedFoodUid
			local cItem = if cUid then WorldManager.getFoodByUid(cUid) else nil
			if not cItem or not cItem.part.Parent or cItem.npcRatCarrierId ~= rat.ratId then
				clearRatThiefVisuals(rat)
				rat.ai.carriedFoodUid = nil
				rat.ai.carriedFoodName = nil
				rat.ai.mode = "Scurry"
				rat.ai.stealCooldown = RatNPCAI.STEAL_COOLDOWN
			end
		end

		-- Periodically scan for nearby uncarried food to steal when players are in the area!
		if rat.ai.mode == "Scurry" and rat.ai.stealCooldown <= 0 and dSq <= FULL_ANIM_RADIUS_SQ then
			rat.scanAccum += effDt
			if rat.scanAccum >= 0.65 then
				rat.scanAccum = 0
				local candidates: { RatNPCAI.FoodCandidate } = {}
				for _, item in WorldManager.getAllFoods() do
					if item.part.Parent then
						local fp = item.part.Position
						local dx = fp.X - curPos.X
						local dz = fp.Z - curPos.Z
						if
							dx * dx + dz * dz
							<= RatNPCAI.STEAL_DETECT_RADIUS * RatNPCAI.STEAL_DETECT_RADIUS
						then
							candidates[#candidates + 1] = {
								uid = item.id,
								pos = { x = fp.X, y = fp.Y, z = fp.Z },
								foodDef = FoodConfig.get(item.foodId),
								isCarried = (#item.carriers > 0 or item.npcRatCarrierId ~= nil),
							}
						end
					end
				end

				local chosenUid = RatNPCAI.pickBestStealableFood(
					{ x = curPos.X, y = curPos.Y, z = curPos.Z },
					candidates
				)
				if chosenUid ~= nil then
					rat.ai.mode = "SeekFood"
					rat.ai.targetFoodUid = chosenUid
				else
					rat.ai.stealCooldown = 2.0
				end
			end
		end

		local targetXZ: Vector3
		if rat.ai.mode == "SeekFood" then
			local tUid = rat.ai.targetFoodUid
			local tItem = if tUid then WorldManager.getFoodByUid(tUid) else nil
			if
				not tItem
				or not tItem.part.Parent
				or #tItem.carriers > 0
				or tItem.npcRatCarrierId ~= nil
			then
				rat.ai.mode = "Scurry"
				rat.ai.targetFoodUid = nil
				rat.ai.stealCooldown = 2.5
				local wp = rat.waypoints[rat.waypointIdx]
				targetXZ = Vector3.new(wp.X, 0, wp.Z)
			else
				targetXZ = Vector3.new(tItem.part.Position.X, 0, tItem.part.Position.Z)
				if (targetXZ - curXZ).Magnitude <= RatNPCAI.STEAL_GRAB_RADIUS then
					if WorldManager.claimFoodForNPCRat(tItem.id, rat.ratId, rat.root) then
						local fDef = FoodConfig.get(tItem.foodId)
						RatNPCAI.onGrabbedFood(rat.ai, tItem.id, fDef.displayName)
						rat.thiefLabel.Text =
							`RAT THIEF! [{fDef.displayName}]\nChase & Press [F] to Steal!`
						rat.thiefGui.Enabled = true
						rat.root:SetAttribute("CarryingLoot", true)
						rat.root:SetAttribute("LootName", fDef.displayName)
						local cb = onFeedback
						if cb then
							cb(
								"RatTheft",
								curPos,
								`SQUEAK! A Street Rat stole a {fDef.displayName}—chase it!`
							)
						end
					else
						rat.ai.mode = "Scurry"
						rat.ai.targetFoodUid = nil
					end
				end
			end
		else
			local wp = rat.waypoints[rat.waypointIdx]
			targetXZ = Vector3.new(wp.X, 0, wp.Z)
			if (targetXZ - curXZ).Magnitude < 3.5 then
				rat.waypointIdx = (rat.waypointIdx % #rat.waypoints) + 1
				local nextWp = rat.waypoints[rat.waypointIdx]
				targetXZ = Vector3.new(nextWp.X, 0, nextWp.Z)
			end
		end

		local speed = RatNPCAI.getMoveSpeed(rat.ai)
		local diff = targetXZ - curXZ
		if diff.Magnitude > 0.25 then
			local dir = diff.Unit
			local nextXZ = curXZ + dir * math.min(diff.Magnitude, speed * effDt)
			rat.scurryPhase += effDt * speed * 1.15
			local hop = if dSq <= FULL_ANIM_RADIUS_SQ
				then math.abs(math.sin(rat.scurryPhase)) * 0.13
				else 0
			local pitchBob = if dSq <= FULL_ANIM_RADIUS_SQ
				then math.sin(rat.scurryPhase) * 0.09
				else 0
			local yawWiggle = if dSq <= FULL_ANIM_RADIUS_SQ
				then math.cos(rat.scurryPhase * 0.5) * 0.045
				else 0
			local stepY = getGroundY(nextXZ.X, nextXZ.Z) + rat.rootHalfHeight + hop
			local stepPos = Vector3.new(nextXZ.X, stepY, nextXZ.Z)
			rat.root.CFrame = CFrame.lookAt(stepPos, stepPos + dir)
				* CFrame.Angles(pitchBob, yawWiggle, 0)
		end
	end
end

return NPCManager
