--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local CourseData = require(ReplicatedStorage.Shared.CourseData)
local GravityField = require(ReplicatedStorage.Shared.GravityField)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)

type Vec3 = Vec3.Vec3

local GravityVisualizer = {}

local MOTE_COUNT = 26
local FIELD_RADIUS = 44

type StreamMote = {
	part: Part,
	pos: Vec3,
	life: number,
	maxLife: number,
}

local vfxFolder: Folder? = nil
local motes: { StreamMote } = {}
local compassStem: Part? = nil
local compassHead: WedgePart? = nil

type TransientRing = {
	part: Part,
	age: number,
	duration: number,
	startRadius: number,
	endRadius: number,
	baseCFrame: CFrame,
}

local rings: { TransientRing } = {}

-- Modular Audio API players wired to AudioDeviceOutput
local audioOutput: AudioDeviceOutput? = nil
local bounceAudio: AudioPlayer? = nil
local chimeAudio: AudioPlayer? = nil
local phaseAudio: AudioPlayer? = nil

local function toV3(v: Vec3): Vector3
	return Vector3.new(v.x, v.y, v.z)
end

local function randomOffsetInSphere(radius: number): Vec3
	local u = math.random() * 2 - 1
	local theta = math.random() * math.pi * 2
	local r = radius * (0.25 + 0.75 * (math.random() ^ 0.5))
	local s = math.sqrt(math.max(0, 1 - u * u))
	return {
		x = r * s * math.cos(theta),
		y = r * u,
		z = r * s * math.sin(theta),
	}
end

local function colorForGravity(gMultiple: number, polarity: number): Color3
	if polarity < 0 then
		return Color3.fromRGB(245, 70, 255)
	elseif gMultiple < 0.58 then
		return Color3.fromRGB(50, 245, 255)
	elseif gMultiple < 1.32 then
		return Color3.fromRGB(75, 165, 255)
	else
		return Color3.fromRGB(255, 145, 45)
	end
end

local function createWiredAudioPlayer(
	parent: Instance,
	assetId: string,
	volume: number
): AudioPlayer?
	local ok, playerOrErr = pcall(function(): AudioPlayer
		local out = audioOutput
		if not out then
			local newOut = Instance.new("AudioDeviceOutput")
			newOut.Player = Players.LocalPlayer
			newOut.Parent = SoundService
			audioOutput = newOut
			out = newOut
		end

		local ap = Instance.new("AudioPlayer")
		ap.Asset = assetId
		ap.Volume = volume
		ap.AutoLoad = true
		ap.Parent = parent

		local wire = Instance.new("Wire")
		wire.SourceInstance = ap
		wire.TargetInstance = out
		wire.Parent = ap

		return ap
	end)
	if ok then
		return playerOrErr
	end
	return nil
end

function GravityVisualizer.getIgnoreFolder(): Folder?
	return vfxFolder
end

function GravityVisualizer.init()
	local existing = Workspace:FindFirstChild("ClientGravityVFX")
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "ClientGravityVFX"
	folder.Parent = Workspace
	vfxFolder = folder

	-- Build 3D streamline vector motes
	for i = 1, MOTE_COUNT do
		local p = Instance.new("Part")
		p.Name = `FieldMote_{i}`
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Color = Color3.fromRGB(75, 175, 255)
		p.Transparency = 0.35
		p.Size = Vector3.new(0.16, 0.16, 2.8)
		p.Parent = folder

		table.insert(motes, {
			part = p,
			pos = randomOffsetInSphere(FIELD_RADIUS),
			life = math.random() * 1.6,
			maxLife = 1.4 + math.random() * 0.9,
		})
	end

	-- Personal gravity compass arrow beside character
	local stem = Instance.new("Part")
	stem.Name = "GravityCompassStem"
	stem.Anchored = true
	stem.CanCollide = false
	stem.CanQuery = false
	stem.CanTouch = false
	stem.CastShadow = false
	stem.Material = Enum.Material.Neon
	stem.Size = Vector3.new(0.22, 2.2, 0.22)
	stem.Transparency = 0.15
	stem.Parent = folder
	compassStem = stem

	local head = Instance.new("WedgePart")
	head.Name = "GravityCompassHead"
	head.Anchored = true
	head.CanCollide = false
	head.CanQuery = false
	head.CanTouch = false
	head.CastShadow = false
	head.Material = Enum.Material.Neon
	head.Size = Vector3.new(0.55, 0.85, 0.55)
	head.Transparency = 0.1
	head.Parent = folder
	compassHead = head

	-- Setup modular Audio API players
	bounceAudio = createWiredAudioPlayer(folder, "rbxassetid://12221967", 0.55)
	chimeAudio = createWiredAudioPlayer(folder, "rbxassetid://12222253", 0.6)
	phaseAudio = createWiredAudioPlayer(folder, "rbxassetid://12222216", 0.55)
end

function GravityVisualizer.playBounceEffect(
	worldPos: Vec3,
	normal: Vec3,
	color: Color3,
	pitchScale: number,
	isPhaseFlip: boolean
)
	local folder = vfxFolder
	if folder then
		local ring = Instance.new("Part")
		ring.Name = "BounceShockwave"
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.CastShadow = false
		ring.Material = Enum.Material.Neon
		ring.Color = color
		ring.Transparency = 0.15
		ring.Size = Vector3.new(0.45, 5, 5)

		-- Cylinder axis in Roblox is local X! Align local X with normal:
		local upAxis = Vec3.unitOr(normal, Vec3.UP)
		local perpA = Vec3.anyPerpendicularUnit(upAxis)
		local perpB = Vec3.unit(Vec3.cross(upAxis, perpA))
		local baseCf = CFrame.fromMatrix(toV3(worldPos), toV3(upAxis), toV3(perpA), toV3(perpB))
		ring.CFrame = baseCf
		ring.Parent = folder

		table.insert(rings, {
			part = ring,
			age = 0,
			duration = 0.42,
			startRadius = 5,
			endRadius = 19,
			baseCFrame = baseCf,
		})
	end

	local playerToUse = if isPhaseFlip then phaseAudio else bounceAudio
	if playerToUse then
		pcall(function()
			playerToUse:Stop()
			playerToUse.PlaybackSpeed = math.clamp(pitchScale, 0.65, 2.0)
			playerToUse.TimePosition = 0
			playerToUse:Play()
		end)
	end
end

function GravityVisualizer.playCheckpointEffect(worldPos: Vec3, isVictory: boolean)
	local color = if isVictory then Color3.fromRGB(255, 200, 50) else Color3.fromRGB(60, 240, 255)
	GravityVisualizer.playBounceEffect(
		worldPos,
		Vec3.UP,
		color,
		if isVictory then 1.35 else 1.05,
		false
	)
	local chime = chimeAudio
	if chime then
		pcall(function()
			chime:Stop()
			chime.PlaybackSpeed = if isVictory then 1.25 else 1.0
			chime.TimePosition = 0
			chime:Play()
		end)
	end
end

function GravityVisualizer.step(
	dt: number,
	playerPos: Vec3,
	playerVel: Vec3,
	currentSample: GravityField.GravitySample,
	cameraRight: Vec3,
	nowSec: number
)
	-- 1. Advect 3D streamline motes along their local nonlinear gravity vector!
	for _, mote in motes do
		mote.life += dt
		if
			mote.life >= mote.maxLife
			or Vec3.distance(mote.pos, playerPos) > FIELD_RADIUS * 1.35
		then
			mote.pos = Vec3.add(playerPos, randomOffsetInSphere(FIELD_RADIUS))
			mote.life = 0
		end

		local localSample = GravityField.evaluate(
			CourseData.GRAVITY_ZONES,
			mote.pos,
			playerVel,
			nowSec,
			currentSample.polarity
		)
		local gDir = Vec3.unitOr(localSample.acceleration, Vec3.DOWN)
		local driftSpeed = math.clamp(localSample.gMultiple * 18, 6, 38)
		mote.pos = Vec3.add(mote.pos, Vec3.scale(gDir, driftSpeed * dt))

		local streakLen = math.clamp(1.6 + localSample.gMultiple * 2.1, 1.4, 5.6)
		local alphaFade = math.sin(math.clamp(mote.life / mote.maxLife, 0, 1) * math.pi)
		mote.part.Color = colorForGravity(localSample.gMultiple, currentSample.polarity)
		mote.part.Transparency = 1 - (0.68 * alphaFade)
		mote.part.Size = Vector3.new(0.15, 0.15, streakLen)
		mote.part.CFrame = CFrame.lookAt(toV3(mote.pos), toV3(Vec3.add(mote.pos, gDir)))
	end

	-- 2. Update personal waist gravity compass arrow
	local stem = compassStem
	local head = compassHead
	if stem and head then
		local downDir = Vec3.unitOr(currentSample.acceleration, Vec3.DOWN)
		local sideDir = Vec3.unitOr(Vec3.projectOnPlane(cameraRight, downDir), Vec3.RIGHT)
		local anchorPos = Vec3.add(playerPos, Vec3.scale(sideDir, 3.2))
		local compassColor = colorForGravity(currentSample.gMultiple, currentSample.polarity)

		local forwardPerp = Vec3.unit(Vec3.cross(sideDir, downDir))
		local stemLen = math.clamp(1.5 + currentSample.gMultiple * 0.9, 1.4, 3.4)
		stem.Size = Vector3.new(0.2, stemLen, 0.2)
		stem.Color = compassColor
		stem.CFrame = CFrame.fromMatrix(
			toV3(anchorPos),
			toV3(sideDir),
			toV3(Vec3.negate(downDir)),
			toV3(forwardPerp)
		)

		local tipPos = Vec3.add(anchorPos, Vec3.scale(downDir, stemLen * 0.5 + 0.42))
		head.Color = compassColor
		head.CFrame = CFrame.fromMatrix(
			toV3(tipPos),
			toV3(sideDir),
			toV3(downDir),
			toV3(Vec3.negate(forwardPerp))
		)
	end

	-- 3. Animate shockwave rings
	local idx = #rings
	while idx >= 1 do
		local r = rings[idx]
		r.age += dt
		if r.age >= r.duration then
			r.part:Destroy()
			table.remove(rings, idx)
		else
			local t = r.age / r.duration
			local diam = r.startRadius + (r.endRadius - r.startRadius) * (1 - (1 - t) * (1 - t))
			r.part.Size = Vector3.new(0.35 * (1 - t * 0.6), diam, diam)
			r.part.Transparency = 0.15 + 0.85 * t
			r.part.CFrame = r.baseCFrame
		end
		idx -= 1
	end
end

return GravityVisualizer
