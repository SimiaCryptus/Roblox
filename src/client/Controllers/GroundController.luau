--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ClimbLogic = require(ReplicatedStorage.Shared.Simulation.ClimbLogic)
local SpeciesConfig = require(ReplicatedStorage.Shared.Config.SpeciesConfig)
local TreeSDF = require(ReplicatedStorage.Shared.Simulation.TreeSDF)
local Vec3 = require(ReplicatedStorage.Shared.Simulation.Vec3)
local WorldConfig = require(ReplicatedStorage.Shared.Config.WorldConfig)

export type SpeciesDef = SpeciesConfig.SpeciesDef

export type GroundTelemetry = {
	modeLabel: string,
	speed: number,
	stamina: number,
	maxStamina: number,
	statusMessage: string,
	ridingBird: boolean,
}

export type GroundCallbacks = {
	onMountBird: (targetUserId: number) -> (),
	onDismountBird: () -> (),
}

type GraspTarget = {
	sample: TreeSDF.SDFSample,
	tree: TreeSDF.TreeSkeleton?,
	part: BasePart?,
	label: string,
}

local GroundController = {}
GroundController.__index = GroundController

export type GroundControllerInstance = typeof(setmetatable(
	{} :: {
		rig: Model,
		root: BasePart,
		simCFrame: CFrame,
		species: SpeciesDef,
		velocity: Vec3.Vec3,
		stamina: number,
		isGrounded: boolean,
		isGrasping: boolean,
		graspNormal: Vec3.Vec3,
		facingTangent: Vec3.Vec3,
		activeTree: TreeSDF.TreeSkeleton?,
		activePart: BasePart?,
		graspLabel: string,
		grabReleaseCooldown: number,
		releaseOrigin: Vec3.Vec3,
		lastReleasedTree: TreeSDF.TreeSkeleton?,
		lastReleasedPart: BasePart?,
		mountedBirdRoot: BasePart?,
		jumpQueued: boolean,
		swipeCooldown: number,
		statusMessage: string,
		statusTimer: number,
		callbacks: GroundCallbacks,
	},
	GroundController
))

local function toVec3(v: Vector3): Vec3.Vec3
	return { x = v.X, y = v.Y, z = v.Z }
end

local function toVector3(v: Vec3.Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

-- Client-side cache of procedural TreeSDF skeletons via O(N_trees) CollectionService tag (zero GetDescendants stalls!)
local cachedTrees: { TreeSDF.TreeSkeleton } = {}
local groundSkelByInst: { [Instance]: TreeSDF.TreeSkeleton } = {}
local cachedCityRef: Instance? = nil
local cachedTreeEpoch = -1

local function getForestSkeletons(): { TreeSDF.TreeSkeleton }
	local city = Workspace:FindFirstChild("City")
	if not city then
		return {}
	end
	local epoch = (city:GetAttribute("StreamedChunkEpoch") or 0) :: number
	if city ~= cachedCityRef or epoch ~= cachedTreeEpoch or #cachedTrees == 0 then
		if city ~= cachedCityRef then
			table.clear(groundSkelByInst)
		end
		cachedCityRef = city
		cachedTreeEpoch = epoch
		table.clear(cachedTrees)
		local seen: { [Instance]: boolean } = {}
		for _, inst in CollectionService:GetTagged("SDFTree") do
			if inst:IsDescendantOf(city) then
				seen[inst] = true
				local skel = groundSkelByInst[inst]
				if not skel then
					local basePos = inst:GetAttribute("TreeBasePos")
					local height = inst:GetAttribute("TreeHeight")
					if typeof(basePos) == "Vector3" and typeof(height) == "number" then
						skel = TreeSDF.buildSkeleton(toVec3(basePos), height)
						groundSkelByInst[inst] = skel
					end
				end
				if skel then
					cachedTrees[#cachedTrees + 1] = skel
				end
			end
		end
		for inst in groundSkelByInst do
			if not seen[inst] then
				groundSkelByInst[inst] = nil
			end
		end
	end
	return cachedTrees
end

-- Analytic SDF sample against a single non-tree climbable BasePart (wires, poles, conduits, brick walls)
local function samplePartSDF(
	part: BasePart,
	worldPos: Vec3.Vec3,
	surfaceOffset: number
): TreeSDF.SDFSample
	local cf = part.CFrame
	local lpV3 = cf:PointToObjectSpace(toVector3(worldPos))
	local lp = toVec3(lpV3)
	local hs = {
		x = part.Size.X * 0.5,
		y = part.Size.Y * 0.5,
		z = part.Size.Z * 0.5,
	}

	local dRaw: number
	local localNormal: Vector3

	if part:IsA("Part") and part.Shape == Enum.PartType.Cylinder then
		-- Roblox cylinders align their length along local X, circular radius = min(Y, Z) * 0.5
		local r = math.min(hs.y, hs.z)
		local radial = math.sqrt(lp.y * lp.y + lp.z * lp.z)
		local dRadial = radial - r
		local dAxial = math.abs(lp.x) - hs.x
		local outR = math.max(dRadial, 0)
		local outX = math.max(dAxial, 0)
		dRaw = math.sqrt(outR * outR + outX * outX) + math.min(math.max(dRadial, dAxial), 0)

		if dRadial >= dAxial and radial > 1e-4 then
			localNormal = Vector3.new(0, lp.y / radial, lp.z / radial)
		else
			localNormal = Vector3.new(if lp.x >= 0 then 1 else -1, 0, 0)
		end
	elseif part:GetAttribute("SurfaceKind") == "Wire" then
		-- Power-line wires & string wires: treat as smooth cylindrical cable along local Z
		local r = math.max(hs.x, hs.y)
		local clampedZ = math.clamp(lp.z, -hs.z, hs.z)
		local diff = Vector3.new(lp.x, lp.y, lp.z - clampedZ)
		local dist = diff.Magnitude
		dRaw = dist - r
		localNormal = if dist > 1e-4 then diff / dist else Vector3.yAxis
	else
		-- Oriented Box SDF (brick facades, pilasters, cornices, fire escapes, dumpsters)
		dRaw = TreeSDF.sdBoxLocal(lp, hs)
		local dx = math.abs(lp.x) - hs.x
		local dy = math.abs(lp.y) - hs.y
		local dz = math.abs(lp.z) - hs.z
		if dx > 0 or dy > 0 or dz > 0 then
			local outVec = Vector3.new(
				math.max(dx, 0) * (if lp.x >= 0 then 1 else -1),
				math.max(dy, 0) * (if lp.y >= 0 then 1 else -1),
				math.max(dz, 0) * (if lp.z >= 0 then 1 else -1)
			)
			localNormal = if outVec.Magnitude > 1e-4 then outVec.Unit else Vector3.yAxis
		else
			if dx >= dy and dx >= dz then
				localNormal = Vector3.new(if lp.x >= 0 then 1 else -1, 0, 0)
			elseif dy >= dx and dy >= dz then
				localNormal = Vector3.new(0, if lp.y >= 0 then 1 else -1, 0)
			else
				localNormal = Vector3.new(0, 0, if lp.z >= 0 then 1 else -1)
			end
		end
	end

	local worldNormalV3 = cf:VectorToWorldSpace(localNormal)
	local worldNormal = Vec3.unit(toVec3(worldNormalV3))
	local signedDist = dRaw - surfaceOffset
	local surfPt = Vec3.sub(worldPos, Vec3.scale(worldNormal, signedDist))

	return {
		distance = signedDist,
		normal = worldNormal,
		surfacePoint = surfPt,
	}
end

local function isPartInsideSDFTree(part: BasePart): boolean
	local cur: Instance? = part.Parent
	while cur and cur ~= Workspace do
		if cur:GetAttribute("IsSDFTree") == true then
			return true
		end
		cur = cur.Parent
	end
	return false
end

-- Unified SDF query across all monumental SDF Trees AND nearby climbable urban structures
local function findBestGraspTarget(
	rig: Model,
	species: SpeciesDef,
	worldPos: Vec3.Vec3,
	bellyOffset: number,
	maxSearchDist: number
): GraspTarget?
	local best: GraspTarget? = nil
	local bestAbsDist = maxSearchDist

	-- 1. Smooth-union analytic Tree SDFs
	local forest = getForestSkeletons()
	local treeSample, hitTree = TreeSDF.sampleForest(forest, worldPos, bellyOffset, maxSearchDist)
	if treeSample and hitTree then
		local absD = math.abs(treeSample.distance)
		if absD <= bestAbsDist then
			bestAbsDist = absD
			local inCanopy = worldPos.y >= hitTree.basePos.y + hitTree.height * 0.42
			best = {
				sample = treeSample,
				tree = hitTree,
				part = nil,
				label = if inCanopy then "TREE CANOPY" else "TREE TRUNK",
			} :: GraspTarget
		end
	end

	-- 2. Nearby non-tree Climbable urban structures (wires, poles, conduits, brick walls)
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { rig }

	local nearbyParts = Workspace:GetPartBoundsInRadius(
		toVector3(worldPos),
		maxSearchDist + bellyOffset + 1.0,
		overlap
	)
	for _, part in nearbyParts do
		if
			part:GetAttribute("Climbable") == true
			and part:GetAttribute("Foliage") ~= true
			and not isPartInsideSDFTree(part)
		then
			local surfKind = part:GetAttribute("SurfaceKind")
			if surfKind == "Wire" and not species.ground.canPowerLineRun then
				continue
			end
			local s = samplePartSDF(part, worldPos, bellyOffset)
			local absD = math.abs(s.distance)
			if absD < bestAbsDist then
				bestAbsDist = absD
				local lbl = if surfKind == "Wire" then "POWER LINE" else "CLIMBING"
				best = {
					sample = s,
					tree = nil,
					part = part,
					label = lbl,
				} :: GraspTarget
			end
		end
	end

	return best
end

function GroundController.new(
	rig: Model,
	species: SpeciesDef,
	callbacks: GroundCallbacks
): GroundControllerInstance
	local root = rig.PrimaryPart :: BasePart
	root.Anchored = true

	local intro = if species.id == "Squirrel"
		then "Auto-grab trees, branches, walls & wires! Space to leap (or mount birds)!"
		elseif
			species.id == "Raccoon"
		then "Press E or Left-Click to fight off Cats & Dogs! Press F to raid dumpsters!"
		else "Press Q near storm grates to enter/exit the underground sewer network!"

	return setmetatable({
		rig = rig,
		root = root,
		simCFrame = root.CFrame,
		species = species,
		velocity = Vec3.ZERO,
		stamina = species.maxStamina,
		isGrounded = false,
		isGrasping = false,
		graspNormal = Vec3.UP,
		facingTangent = Vec3.FORWARD,
		activeTree = nil :: TreeSDF.TreeSkeleton?,
		activePart = nil :: BasePart?,
		graspLabel = "CLIMBING",
		grabReleaseCooldown = 0,
		releaseOrigin = Vec3.ZERO,
		lastReleasedTree = nil :: TreeSDF.TreeSkeleton?,
		lastReleasedPart = nil :: BasePart?,
		mountedBirdRoot = nil :: BasePart?,
		jumpQueued = false,
		swipeCooldown = 0,
		statusMessage = intro,
		statusTimer = 4.5,
		callbacks = callbacks,
	}, GroundController)
end

function GroundController.queueJump(self: GroundControllerInstance)
	self.jumpQueued = true
end

function GroundController.addStamina(self: GroundControllerInstance, amount: number)
	self.stamina = math.min(self.species.maxStamina, self.stamina + amount)
end

function GroundController.applyPredatorHit(
	self: GroundControllerInstance,
	predKind: string,
	knockbackVel: Vector3,
	staminaLoss: number
)
	self.stamina = math.max(0, self.stamina - staminaLoss)
	if self.isGrasping then
		self:releaseGrasp()
	end
	self.isGrounded = false
	self.velocity = toVec3(knockbackVel)
	self.simCFrame = self.simCFrame + Vector3.new(0, 1.4, 0)
	self.root.CFrame = self.simCFrame
	if self.species.ground.canFightPredators then
		self.statusMessage = `{predKind} attacked! Press E or Click to FIGHT BACK!`
	else
		self.statusMessage = `ATTACKED BY {string.upper(predKind)}! Climb or hide!`
	end
	self.statusTimer = 2.8
end

function GroundController.tryRaccoonSwipe(
	self: GroundControllerInstance,
	cameraCFrame: CFrame
): boolean
	if not self.species.ground.canFightPredators or self.swipeCooldown > 0 then
		return false
	end
	self.swipeCooldown = 0.55
	local lungeDir = Vector3.new(cameraCFrame.LookVector.X, 0, cameraCFrame.LookVector.Z)
	if lungeDir.Magnitude > 1e-3 then
		lungeDir = lungeDir.Unit
		self.velocity = Vec3.new(lungeDir.X * 26, math.max(self.velocity.y, 8), lungeDir.Z * 26)
		self.simCFrame = CFrame.lookAt(self.simCFrame.Position, self.simCFrame.Position + lungeDir)
		self.root.CFrame = self.simCFrame
	end
	self.statusMessage = "BANDIT SWIPE!"
	self.statusTimer = 1.0
	return true
end

local function findNearestStormGrate(origin: Vector3, maxHorizDist: number): BasePart?
	local city = Workspace:FindFirstChild("City")
	local sewer = if city then city:FindFirstChild("SewerNetwork") else nil
	if not sewer then
		return nil
	end
	local best: BasePart? = nil
	local bestDist = maxHorizDist
	for _, child in sewer:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("SewerGrate") == true then
			local dx = child.Position.X - origin.X
			local dz = child.Position.Z - origin.Z
			local hDist = math.sqrt(dx * dx + dz * dz)
			if hDist < bestDist then
				bestDist = hDist
				best = child
			end
		end
	end
	return best
end

function GroundController.tryToggleSewer(self: GroundControllerInstance): boolean
	if not self.species.ground.canUseSewerGrates then
		return false
	end
	local grate = findNearestStormGrate(self.simCFrame.Position, 16)
	if not grate then
		self.statusMessage = "Move closer to a storm grate to enter/exit sewers!"
		self.statusTimer = 2.0
		return false
	end

	local inSewer = self.simCFrame.Position.Y < -3
	if inSewer then
		local surfacePos = Vector3.new(grate.Position.X, grate.Position.Y + 1.8, grate.Position.Z)
		self.simCFrame = CFrame.new(surfacePos) * (self.simCFrame - self.simCFrame.Position)
		self.root.CFrame = self.simCFrame
		self.velocity = Vec3.ZERO
		self.isGrounded = true
		self.statusMessage = "Emerged from storm drain!"
		self.statusTimer = 2.0
	else
		local sewerPos = Vector3.new(grate.Position.X, -11.8, grate.Position.Z)
		self.simCFrame = CFrame.new(sewerPos) * (self.simCFrame - self.simCFrame.Position)
		self.root.CFrame = self.simCFrame
		self.velocity = Vec3.ZERO
		self.isGrounded = true
		self.statusMessage = "Slipped into the sewer! (Press Q near grate to exit)"
		self.statusTimer = 2.5
	end
	return true
end

function GroundController.releaseGrasp(self: GroundControllerInstance)
	self.isGrasping = false
	self.grabReleaseCooldown = 0.24
	self.releaseOrigin = toVec3(self.root.Position)
	self.lastReleasedTree = self.activeTree
	self.lastReleasedPart = self.activePart
	self.activeTree = nil
	self.activePart = nil
end

function GroundController.step(
	self: GroundControllerInstance,
	dt: number,
	cameraCFrame: CFrame
): GroundTelemetry
	-- Ignore delayed server CFrame echo packets; client kinematic simulation is authoritative locally!
	self.root.CFrame = self.simCFrame

	local safeDt = math.clamp(dt, 1 / 240, 0.08)
	if self.statusTimer > 0 then
		self.statusTimer = math.max(0, self.statusTimer - safeDt)
		if self.statusTimer == 0 then
			self.statusMessage = ""
		end
	end
	if self.grabReleaseCooldown > 0 then
		self.grabReleaseCooldown = math.max(0, self.grabReleaseCooldown - safeDt)
	end
	if self.swipeCooldown > 0 then
		self.swipeCooldown = math.max(0, self.swipeCooldown - safeDt)
	end

	local jumpPressed = self.jumpQueued
	self.jumpQueued = false

	local fwdInput = (if UserInputService:IsKeyDown(Enum.KeyCode.W) then 1 else 0)
		- (if UserInputService:IsKeyDown(Enum.KeyCode.S) then 1 else 0)
	local rightInput = (if UserInputService:IsKeyDown(Enum.KeyCode.D) then 1 else 0)
		- (if UserInputService:IsKeyDown(Enum.KeyCode.A) then 1 else 0)
	local sprintHeld = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)

	-- 1. Riding a passing bird (Airborne Squirrel Cavalry!)
	if self.mountedBirdRoot then
		if not self.mountedBirdRoot.Parent or jumpPressed then
			self.mountedBirdRoot = nil
			self.callbacks.onDismountBird()
			self.velocity = toVec3(
				cameraCFrame.LookVector * self.species.ground.jumpSpeed + Vector3.new(0, 18, 0)
			)
			self.statusMessage = "Dismounted bird!"
			self.statusTimer = 1.8
		else
			local mountCF = self.mountedBirdRoot.CFrame
				* CFrame.new(0, self.mountedBirdRoot.Size.Y * 0.6 + self.root.Size.Y * 0.5, 0)
			self.root.CFrame = mountCF
			self.simCFrame = mountCF
			return {
				modeLabel = "AIRBORNE CAVALRY",
				speed = 40,
				stamina = self.stamina,
				maxStamina = self.species.maxStamina,
				statusMessage = self.statusMessage,
				ridingBird = true,
			}
		end
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { self.rig }
	rayParams.CollisionGroup = self.species.visual.collisionGroup

	local camForward = Vector3.new(cameraCFrame.LookVector.X, 0, cameraCFrame.LookVector.Z)
	if camForward.Magnitude > 1e-3 then
		camForward = camForward.Unit
	else
		camForward = Vector3.new(0, 0, -1)
	end
	local camRight = camForward:Cross(Vector3.yAxis).Unit
	local wishVec = camForward * fwdInput + camRight * rightInput

	-- Rat proximity prompt for storm grates
	if self.species.ground.canUseSewerGrates and self.statusTimer <= 0 then
		if findNearestStormGrate(self.root.Position, 14) ~= nil then
			self.statusMessage = if self.root.Position.Y < -3
				then "Press Q to exit sewer grate"
				else "Press Q to enter sewer grate"
		end
	end

	local bellyOffset = self.root.Size.Y * 0.48
	local autoGrabRadius = if self.species.id == "Squirrel" then 4.4 else 1.8

	-- ========================================================================
	-- 2. TOLERANT SDF AUTO-GRAB (when not currently grasping)
	-- ========================================================================
	if self.species.ground.canClimb and not self.isGrasping then
		local curPos = toVec3(self.root.Position)
		local candidate =
			findBestGraspTarget(self.rig, self.species, curPos, bellyOffset, autoGrabRadius)
		if candidate then
			local isNewSurface = (candidate.tree ~= nil and candidate.tree ~= self.lastReleasedTree)
				or (candidate.part ~= nil and candidate.part ~= self.lastReleasedPart)
				or Vec3.distance(curPos, self.releaseOrigin) > 6.0

			local cooldownClear = self.grabReleaseCooldown <= 0 or isNewSurface

			-- When running on flat ground, only auto-grab when moving toward the trunk/wall;
			-- when airborne, auto-grab ANY climbable surface within the tolerant capture shell!
			local wantsGrab = not self.isGrounded
			if self.isGrounded and wishVec.Magnitude > 0.1 then
				local moveDotNormal = Vec3.dot(toVec3(wishVec.Unit), candidate.sample.normal)
				if
					moveDotNormal < -0.15
					or candidate.sample.normal.y < 0.75
						and math.abs(candidate.sample.distance) < 1.8
				then
					wantsGrab = true
				end
			end

			if cooldownClear and wantsGrab and not jumpPressed then
				self.isGrasping = true
				self.isGrounded = false
				self.activeTree = candidate.tree
				self.activePart = candidate.part
				self.graspNormal = candidate.sample.normal
				self.graspLabel = candidate.label
				self.velocity = Vec3.ZERO

				-- Align initial facing tangent smoothly with incoming motion or surface-up
				local axes = TreeSDF.computeControlAxes(
					self.graspNormal,
					toVec3(cameraCFrame.LookVector),
					toVec3(cameraCFrame.RightVector),
					toVec3(cameraCFrame.UpVector)
				)
				self.facingTangent = axes.forward
			end
		end
	end

	-- ========================================================================
	-- 3. SDF SURFACE-GRASP NAVIGATION (Topologically Consistent Manifold!)
	-- ========================================================================
	if self.isGrasping then
		self.stamina = math.min(
			self.species.maxStamina,
			self.stamina + self.species.staminaRegenGround * safeDt
		)

		if jumpPressed then
			-- Release SDF grasp immediately on jump and launch along camera aim!
			local launchNormal = self.graspNormal
			self:releaseGrasp()
			self.velocity = ClimbLogic.computeLeapVelocity(
				self.species,
				launchNormal,
				toVec3(cameraCFrame.LookVector)
			)
			self.statusMessage = "Leap!"
			self.statusTimer = 0.9
		else
			-- Compute consistent tangent-plane control axes from smooth SDF normal + camera view
			local axes = TreeSDF.computeControlAxes(
				self.graspNormal,
				toVec3(cameraCFrame.LookVector),
				toVec3(cameraCFrame.RightVector),
				toVec3(cameraCFrame.UpVector)
			)

			local moveTangent =
				Vec3.add(Vec3.scale(axes.forward, fwdInput), Vec3.scale(axes.right, rightInput))
			local climbSpeed = self.species.ground.climbSpeed
			if sprintHeld then
				climbSpeed *= 1.32
			end
			local carryMass = (self.rig:GetAttribute("CarryMass") or 0) :: number
			if carryMass > 0 then
				climbSpeed *= math.clamp(
					1 - (carryMass / math.max(0.2, self.species.carryCapacity)) * 0.35,
					0.5,
					1.0
				)
			end

			local curPos = toVec3(self.root.Position)
			local candidatePos = curPos
			if Vec3.magnitudeSq(moveTangent) > 1e-4 then
				local moveDir = Vec3.unit(moveTangent)
				self.velocity = Vec3.scale(moveDir, climbSpeed)
				candidatePos = Vec3.add(curPos, Vec3.scale(self.velocity, safeDt))
				self.facingTangent =
					Vec3.unit(Vec3.lerp(self.facingTangent, moveDir, math.min(1, safeDt * 16)))
			else
				-- Zero slip when idle: squirrel clings effortlessly at any angle!
				self.velocity = Vec3.ZERO
				-- Keep facingTangent strictly tangent to current normal
				local projFace = Vec3.projectOnPlane(self.facingTangent, self.graspNormal)
				if Vec3.magnitudeSq(projFace) > 1e-4 then
					self.facingTangent = Vec3.unit(projFace)
				else
					self.facingTangent = axes.forward
				end
			end

			-- Project candidatePos back onto the smooth SDF iso-surface!
			local projected: GraspTarget? = nil
			local tree = self.activeTree
			if tree ~= nil then
				local s = TreeSDF.projectToTreeSurface(tree, candidatePos, bellyOffset)
				if math.abs(s.distance) <= autoGrabRadius + 1.5 then
					local inCanopy = s.surfacePoint.y >= tree.basePos.y + tree.height * 0.42
					projected = {
						sample = s,
						tree = tree,
						part = nil,
						label = if inCanopy then "TREE CANOPY" else "TREE TRUNK",
					}
				end
			end

			-- Also check if transitioning onto (or currently clinging to) a nearby wire/wall/adjacent tree
			local worldTarget = findBestGraspTarget(
				self.rig,
				self.species,
				if projected then projected.sample.surfacePoint else candidatePos,
				bellyOffset,
				autoGrabRadius + 1.2
			)
			if
				worldTarget
				and (
					projected == nil
					or worldTarget.tree ~= tree and math.abs(worldTarget.sample.distance) < 0.8
				)
			then
				projected = worldTarget
			end

			if projected == nil then
				-- Ran past the end of a wire/ledge -> release cleanly into midair momentum!
				self:releaseGrasp()
			else
				self.activeTree = projected.tree
				self.activePart = projected.part
				self.graspLabel = projected.label
				-- Smoothly blend grasp normal so bark/branch curvature feels silky
				self.graspNormal = Vec3.unit(
					Vec3.lerp(self.graspNormal, projected.sample.normal, math.min(1, safeDt * 22))
				)
				local finalPos =
					Vec3.lerp(candidatePos, projected.sample.surfacePoint, math.min(1, safeDt * 28))

				-- Seamless step-off onto ground when climbing down the base of a trunk/wall
				local downGround = Workspace:Raycast(
					toVector3(finalPos) + Vector3.new(0, 1.0, 0),
					Vector3.new(0, -bellyOffset - 1.4, 0),
					rayParams
				)
				if
					downGround
					and downGround.Instance
					and downGround.Instance:GetAttribute("Climbable") ~= true
					and self.velocity.y < -1.5
					and (finalPos.y - downGround.Position.Y) <= bellyOffset + 0.45
				then
					self:releaseGrasp()
					self.isGrounded = true
					local standPos = Vector3.new(
						finalPos.x,
						downGround.Position.Y + self.root.Size.Y * 0.52,
						finalPos.z
					)
					local flatFwd = Vector3.new(self.facingTangent.x, 0, self.facingTangent.z)
					if flatFwd.Magnitude < 1e-3 then
						flatFwd = camForward
					end
					self.root.CFrame = CFrame.lookAt(standPos, standPos + flatFwd.Unit)
				else
					-- Build orthonormal right-handed surface CFrame flush with the SDF manifold!
					local upV3 = toVector3(self.graspNormal).Unit
					local fwdProj = Vec3.projectOnPlane(self.facingTangent, self.graspNormal)
					local fwdV3 = if Vec3.magnitudeSq(fwdProj) > 1e-4
						then toVector3(Vec3.unit(fwdProj))
						else toVector3(axes.forward)
					local rightV3 = fwdV3:Cross(upV3)
					if rightV3.Magnitude < 1e-4 then
						rightV3 = Vector3.xAxis
					else
						rightV3 = rightV3.Unit
					end
					local orthoFwd = upV3:Cross(rightV3).Unit
					self.root.CFrame =
						CFrame.fromMatrix(toVector3(finalPos), rightV3, upV3, -orthoFwd)
				end
			end
		end

		if self.isGrasping then
			self.simCFrame = self.root.CFrame
			return {
				modeLabel = self.graspLabel,
				speed = Vec3.magnitude(self.velocity),
				stamina = self.stamina,
				maxStamina = self.species.maxStamina,
				statusMessage = self.statusMessage,
				ridingBird = false,
			}
		end
	end

	-- ========================================================================
	-- 4. GROUND & MIDAIR PARKOUR (Pure Newtonian Gravity + Tail Air Control!)
	-- ========================================================================
	local moveSpeed = if sprintHeld
		then self.species.ground.sprintSpeed
		else self.species.ground.walkSpeed
	local carryMass = (self.rig:GetAttribute("CarryMass") or 0) :: number
	if carryMass > 0 then
		moveSpeed *= math.clamp(
			1 - (carryMass / math.max(0.2, self.species.carryCapacity)) * 0.35,
			0.45,
			1.0
		)
	end

	if self.isGrounded then
		self.stamina = math.min(
			self.species.maxStamina,
			self.stamina + self.species.staminaRegenGround * safeDt
		)
		if wishVec.Magnitude > 0.05 then
			local dir = wishVec.Unit
			self.velocity = Vec3.new(dir.X * moveSpeed, 0, dir.Z * moveSpeed)
		else
			self.velocity = Vec3.new(self.velocity.x * 0.7, 0, self.velocity.z * 0.7)
		end
		if jumpPressed then
			self.isGrounded = false
			self.velocity =
				Vec3.new(self.velocity.x, self.species.ground.jumpSpeed * 0.78, self.velocity.z)
		end
	else
		-- Pure gravity (unaffected by SDF!) + Squirrel tail air-stabilization
		self.velocity = Vec3.new(
			self.velocity.x,
			self.velocity.y - WorldConfig.GRAVITY * safeDt,
			self.velocity.z
		)
		if wishVec.Magnitude > 0.05 then
			self.velocity = ClimbLogic.applyTailStabilization(
				self.species,
				self.velocity,
				toVec3(wishVec.Unit),
				safeDt
			)
		end

		-- Check if airborne Squirrel leaps onto a passing bird!
		if self.species.ground.canMountBirds then
			for _, plr in Players:GetPlayers() do
				if plr ~= Players.LocalPlayer and plr.Character and plr.Character.PrimaryPart then
					local spAttr = plr.Character:GetAttribute("SpeciesId")
					if spAttr == "Pigeon" or spAttr == "Crow" or spAttr == "Hawk" then
						local birdRoot = plr.Character.PrimaryPart
						if
							ClimbLogic.canMountBird(
								self.species,
								toVec3(self.root.Position),
								toVec3(birdRoot.Position),
								birdRoot.Size.Z
							)
						then
							self.mountedBirdRoot = birdRoot
							self.callbacks.onMountBird(plr.UserId)
							self.statusMessage = `Mounted {plr.DisplayName}! (Space to leap off)`
							self.statusTimer = 3.0
							break
						end
					end
				end
			end
		end
	end

	-- Sweep horizontal & vertical displacement
	local disp = toVector3(self.velocity) * safeDt
	local horizDisp = Vector3.new(disp.X, 0, disp.Z)
	local pos = self.root.Position
	if horizDisp.Magnitude > 0.005 then
		local hHit = Workspace:Raycast(
			pos,
			horizDisp + horizDisp.Unit * (self.root.Size.Z * 0.55),
			rayParams
		)
		if not hHit then
			pos += horizDisp
		end
	end

	local downCheck = Workspace:Raycast(
		pos + Vector3.new(0, 0.8, 0),
		Vector3.new(0, math.min(-self.root.Size.Y * 0.65 - 1.2, disp.Y - 1.0), 0),
		rayParams
	)
	if downCheck and self.velocity.y <= 0 then
		pos = Vector3.new(pos.X, downCheck.Position.Y + self.root.Size.Y * 0.52, pos.Z)
		self.velocity = Vec3.new(self.velocity.x, 0, self.velocity.z)
		self.isGrounded = true
	else
		pos += Vector3.new(0, disp.Y, 0)
		self.isGrounded = false
	end

	if pos.Y < -28 then
		pos = Vector3.new(0, 8, 40)
		self.velocity = Vec3.ZERO
	end

	local faceDir = Vector3.new(self.velocity.x, 0, self.velocity.z)
	if faceDir.Magnitude > 0.5 then
		self.root.CFrame = CFrame.lookAt(pos, pos + faceDir.Unit)
	else
		local curLook = self.root.CFrame.LookVector
		local flatLook = Vector3.new(curLook.X, 0, curLook.Z)
		if flatLook.Magnitude > 1e-3 then
			self.root.CFrame = CFrame.lookAt(pos, pos + flatLook.Unit)
		else
			self.root.CFrame = CFrame.new(pos)
		end
	end

	self.simCFrame = self.root.CFrame

	local modeLabel = if not self.isGrounded
		then "LEAPING"
		elseif self.root.Position.Y < -4 then "SEWER TUNNEL"
		elseif sprintHeld then "SPRINTING"
		else "GROUND"

	return {
		modeLabel = modeLabel,
		speed = Vec3.magnitude(self.velocity),
		stamina = self.stamina,
		maxStamina = self.species.maxStamina,
		statusMessage = self.statusMessage,
		ridingBird = false,
	}
end

return GroundController
