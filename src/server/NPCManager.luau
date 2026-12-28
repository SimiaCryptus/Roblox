--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AttentionLogic = require(ReplicatedStorage.Shared.Simulation.AttentionLogic)
local CityLayout = require(ReplicatedStorage.Shared.Simulation.CityLayout)
local WorldConfig = require(ReplicatedStorage.Shared.Config.WorldConfig)
local CityBuilder = require(script.Parent.CityBuilder)
local NPCModels = require(script.Parent.Models.NPCModels)
local SpeciesManager = require(script.Parent.SpeciesManager)
local WorldManager = require(script.Parent.WorldManager)

export type DistrictId = WorldConfig.DistrictId

type HumanAgent = {
	rig: NPCModels.HumanRig,
	model: Model,
	root: Part,
	mind: AttentionLogic.HumanMind,
	waypoints: { Vector3 },
	waypointIdx: number,
	crumbTimer: number,
	district: DistrictId,
	walkPhase: number,
}

type GlassDeliveryTeam = {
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
	kind: "Cat" | "Dog",
	rig: NPCModels.QuadrupedRig,
	root: Part,
	patrolPoints: { Vector3 },
	patrolIdx: number,
	pounceCooldown: number,
	walkPhase: number,
}

local NPCManager = {}

local humans: { HumanAgent } = {}
local deliveryTeams: { GlassDeliveryTeam } = {}
local predators: { PredatorAgent } = {}
local cityRef: CityBuilder.CityData? = nil
local onFeedback: ((string, Vector3, string?) -> ())? = nil
local animClock = 0

local DROP_DURATION = 4.5

local function getGroundY(x: number, z: number): number
	local city = cityRef
	if city and city.plan then
		return CityLayout.getGroundY(city.plan, x, z)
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
	feedbackCallback: (string, Vector3, string?) -> ()
)
	cityRef = city
	onFeedback = feedbackCallback
	animClock = 0

	table.clear(humans)
	table.clear(deliveryTeams)
	table.clear(predators)

	local existing = Workspace:FindFirstChild("CityNPCs")
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "CityNPCs"
	folder.Parent = Workspace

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
			rig = rig,
			model = rig.model,
			root = rig.root,
			mind = AttentionLogic.newHumanMind(),
			waypoints = wps,
			waypointIdx = nextIdx,
			crumbTimer = 10 + (i % 8) * 3,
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

	-- 3. Spawn Terrestrial Predators across procedural blocks (4 Ambush Cats + 4 Chasing Dogs)
	local catCount = math.min(4, #city.catPatrolGroups)
	for c = 1, catCount do
		local grp = city.catPatrolGroups[c]
		local catStart = grp[1]
		local catGround = Vector3.new(catStart.X, getGroundY(catStart.X, catStart.Z), catStart.Z)
		local catRig = NPCModels.buildAlleyCat(catGround, folder)
		catRig.model.Name = `AlleyCat_{c}`
		animateCat(catRig, catRig.root.CFrame, c * 0.9, false, 0)
		table.insert(predators, {
			kind = "Cat" :: "Cat" | "Dog",
			rig = catRig,
			root = catRig.root,
			patrolPoints = grp,
			patrolIdx = 1,
			pounceCooldown = 0,
			walkPhase = c * 0.9,
		})
	end

	local dogCount = math.min(4, #city.dogPatrolGroups)
	for d = 1, dogCount do
		local grp = city.dogPatrolGroups[d]
		local dogStart = grp[1]
		local dogGround = Vector3.new(dogStart.X, getGroundY(dogStart.X, dogStart.Z), dogStart.Z)
		local dogRig = NPCModels.buildParkDog(dogGround, folder)
		dogRig.model.Name = `ParkDog_{d}`
		animateDog(dogRig, dogRig.root.CFrame, d * 1.2, false, 0)
		table.insert(predators, {
			kind = "Dog" :: "Cat" | "Dog",
			rig = dogRig,
			root = dogRig.root,
			patrolPoints = grp,
			patrolIdx = 1,
			pounceCooldown = 0,
			walkPhase = d * 1.2,
		})
	end
end

function NPCManager.notifyGlassTeamHit(teamIdx: number)
	local team = deliveryTeams[teamIdx]
	if not team or team.droppedTimer > 0 then
		return
	end
	team.droppedTimer = DROP_DURATION
	-- Tilt entire plate-glass assembly dramatically and drop a snack from the startled worker
	local tiltedCF = team.uprightGlassCF
		* CFrame.new(0, -2.4, 0)
		* CFrame.Angles(math.rad(68), 0, math.rad(18))
	team.glassRig.model:PivotTo(tiltedCF)
	WorldManager.spawnFood("Crumb", team.pane.Position + Vector3.new(0, 2, 0), team.district)
	WorldManager.addDistrictHeat(team.district, 12)
	if onFeedback then
		onFeedback("GlassDrop", team.pane.Position, "WHOA! Watch the glass!")
	end
end

function NPCManager.alertHumansNear(
	pos: Vector3,
	radius: number,
	irritation: number,
	fear: number,
	speciesId: string
)
	for _, h in humans do
		if (h.root.Position - pos).Magnitude <= radius then
			AttentionLogic.applyStimulus(h.mind, 35, irritation, fear, speciesId)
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
	return bestPlr, bestRoot
end

function NPCManager.step(dt: number)
	local city = cityRef
	if not city then
		return
	end
	animClock += dt

	-- 1. Update Moving Traffic Cars along all East-West Boulevards & North-South Avenues
	for _, spec in city.movingTraffic do
		local car = spec.model
		local piv = car:GetPivot()
		local pos = piv.Position
		if spec.axis == "X" then
			local nx = pos.X + spec.speed * dt
			if nx > spec.maxCoord then
				nx = spec.minCoord
			elseif nx < spec.minCoord then
				nx = spec.maxCoord
			end
			pos = Vector3.new(nx, pos.Y, pos.Z)
		else
			local nz = pos.Z + spec.speed * dt
			if nz > spec.maxCoord then
				nz = spec.minCoord
			elseif nz < spec.minCoord then
				nz = spec.maxCoord
			end
			pos = Vector3.new(pos.X, pos.Y, nz)
		end
		car:PivotTo(CFrame.new(pos) * piv.Rotation)
	end

	-- 2. Update Humans (Routine + Systemic Awareness/Irritation/Fear + Limb Animation)
	for _, h in humans do
		AttentionLogic.decayHumanMind(h.mind, dt)
		local action = AttentionLogic.getHumanAction(h.mind)

		-- Occasionally drop crumbs while walking/eating
		h.crumbTimer -= dt
		if h.crumbTimer <= 0 then
			h.crumbTimer = 18 + math.random(0, 12)
			if action == "Oblivious" then
				WorldManager.spawnFood("Crumb", h.root.Position + Vector3.new(0, -4, 3), h.district)
			end
		end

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
			local nextXZ = flatPos + dir * math.min(diff.Magnitude, speed * dt)
			h.walkPhase += dt * speed * 0.52
			local bob = math.abs(math.sin(h.walkPhase)) * 0.16
			local centerY = getGroundY(nextXZ.X, nextXZ.Z) + h.rig.rootHalfHeight + bob
			local stepPos = Vector3.new(nextXZ.X, centerY, nextXZ.Z)
			local forwardLean = if speed > 14 then math.rad(-5) else 0
			targetCF = CFrame.lookAt(stepPos, stepPos + dir) * CFrame.Angles(forwardLean, 0, 0)
			h.model:PivotTo(targetCF)
		end

		animateHuman(h.rig, targetCF, h.walkPhase, speed, action, animClock)
	end

	-- 3. Update Plate-Glass Deliverymen Teams
	for _, team in deliveryTeams do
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
		team.progress += team.dir * dt * 0.14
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

		local bobA = math.abs(math.sin(team.walkPhase)) * 0.12
		local bobB = math.abs(math.sin(team.walkPhase + math.pi)) * 0.12
		local walkCFA = cfA * CFrame.new(0, bobA, 0)
		local walkCFB = cfB * CFrame.new(0, bobB, 0)
		local walkGlassCF = cfGlass * CFrame.new(0, (bobA + bobB) * 0.4, 0)

		team.workerARig.model:PivotTo(walkCFA)
		team.workerBRig.model:PivotTo(walkCFB)
		team.glassRig.model:PivotTo(walkGlassCF)
		animateGlazier(team.workerARig, walkCFA, team.walkPhase, 0, animClock)
		animateGlazier(team.workerBRig, walkCFB, team.walkPhase + math.pi, 0, animClock)
	end

	-- 4. Update Terrestrial Predators (Cat Ambush + Dog Pursuit)
	for _, pred in predators do
		if pred.pounceCooldown > 0 then
			pred.pounceCooldown = math.max(0, pred.pounceCooldown - dt)
		end

		local chaseRadius = if pred.kind == "Cat" then 34 else 55
		-- Cats can ambush low perches; dogs stay grounded
		local maxAlt = if pred.kind == "Cat" then 14 else 8
		local preyPlr, preyRoot = findNearestPlayerRoot(pred.root.Position, chaseRadius, maxAlt)
		local isChasing = preyRoot ~= nil and preyPlr ~= nil

		local targetXZ: Vector3
		local speed: number
		if preyRoot and preyPlr then
			targetXZ = Vector3.new(preyRoot.Position.X, 0, preyRoot.Position.Z)
			speed = if pred.kind == "Cat" then 27 else 30

			-- Ambush / bark disruption if close
			if
				(preyRoot.Position - pred.root.Position).Magnitude < 6.5
				and pred.pounceCooldown <= 0
			then
				pred.pounceCooldown = 3.5
				local cb = onFeedback
				if cb then
					local msg = if pred.kind == "Cat"
						then "HISS! Cat pounce!"
						else "WOOF! Dog chase!"
					cb("PredatorAlert", pred.root.Position, msg)
				end
				-- Drop carried food on startle
				WorldManager.removeCarrier(preyPlr)
				SpeciesManager.setCarryMass(preyPlr, 0)
			end
		else
			local wp = pred.patrolPoints[pred.patrolIdx]
			targetXZ = Vector3.new(wp.X, 0, wp.Z)
			speed = if pred.kind == "Cat" then 10 else 15
			local curXZ = Vector3.new(pred.root.Position.X, 0, pred.root.Position.Z)
			if (targetXZ - curXZ).Magnitude < 4 then
				pred.patrolIdx = (pred.patrolIdx % #pred.patrolPoints) + 1
			end
		end

		local curXZ = Vector3.new(pred.root.Position.X, 0, pred.root.Position.Z)
		local diff = targetXZ - curXZ
		local rootCF = pred.root.CFrame

		if diff.Magnitude > 0.5 then
			local dir = diff.Unit
			local nextXZ = curXZ + dir * math.min(diff.Magnitude, speed * dt)
			local strideScale = if pred.kind == "Cat" then 0.85 else 0.72
			pred.walkPhase += dt * speed * strideScale

			local baseGroundY = getGroundY(nextXZ.X, nextXZ.Z) + pred.rig.rootHalfHeight
			local yOffset = 0
			local pitchTilt = 0
			if pred.kind == "Cat" then
				-- Alley cat crouches low when stalking nearby prey!
				yOffset = if isChasing
					then -0.30 + math.abs(math.sin(pred.walkPhase)) * 0.12
					else math.abs(math.sin(pred.walkPhase)) * 0.07
				pitchTilt = if isChasing then math.rad(-4) else 0
			else
				-- Park dog bounds joyfully when chasing!
				yOffset = if isChasing
					then math.abs(math.sin(pred.walkPhase)) * 0.30
					else math.abs(math.sin(pred.walkPhase)) * 0.10
				pitchTilt = if isChasing then math.sin(pred.walkPhase) * 0.10 else 0
			end

			local stepPos = Vector3.new(nextXZ.X, baseGroundY + yOffset, nextXZ.Z)
			rootCF = CFrame.lookAt(stepPos, stepPos + dir) * CFrame.Angles(pitchTilt, 0, 0)
			pred.rig.model:PivotTo(rootCF)
		end

		if pred.kind == "Cat" then
			animateCat(pred.rig, rootCF, pred.walkPhase, isChasing, animClock)
		else
			animateDog(pred.rig, rootCF, pred.walkPhase, isChasing, animClock)
		end
	end
end

return NPCManager
