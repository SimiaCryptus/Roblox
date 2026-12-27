--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local WorldSimulation = require(ReplicatedStorage.Shared.sim.WorldSimulation)

local CameraController = require(script.CameraController)
local HudController = require(script.HudController)
local InputController = require(script.InputController)
local SliceRenderer = require(script.SliceRenderer)
local SoundEffects = require(script.SoundEffects)
local TransitionController = require(script.TransitionController)

type PlayerInput = Types.PlayerInput
type SimEvent = Types.SimEvent

local FIXED_DT = 1 / 60
local MAX_STEPS_PER_FRAME = 4

local seedAttr = ReplicatedStorage:GetAttribute("WorldSeed")
local worldSeed = if typeof(seedAttr) == "number" then seedAttr else Config.DEFAULT_WORLD_SEED

local sim = WorldSimulation.new(worldSeed)
local inputController = InputController.new()
local renderer = SliceRenderer.new()
local cameraController = CameraController.new()
local transitionController = TransitionController.new()
local hudController = HudController.new()
local soundEffects = SoundEffects.new()

local progressRemote = ReplicatedStorage:WaitForChild("ProgressSync", 5) :: RemoteEvent?
local lastSyncedScore = -1
local lastSyncedCoins = -1
local lastSyncedLandmarks = -1

local accumulator = 0
local pendingInput: PlayerInput = {
	moveScreenX = 0,
	jumpHeld = false,
	jumpPressed = false,
	dropHeld = false,
	interactPressed = false,
	orbitDirectionPreference = nil,
}

-- Bind after Roblox's default CameraModule priority so our Scriptable 2D/3D orbit camera owns CurrentCamera
RunService:BindToRenderStep(
	"OrthogonalSliceGameLoop",
	Enum.RenderPriority.Camera.Value + 5,
	function(frameDt: number)
		local clampedFrameDt = math.clamp(frameDt, 0, 0.1)
		local sampled = inputController:sampleAndConsume()

		-- Latch one-shot presses into pendingInput until the next fixed physics step consumes them
		pendingInput.moveScreenX = sampled.moveScreenX
		pendingInput.jumpHeld = sampled.jumpHeld
		pendingInput.dropHeld = sampled.dropHeld
		if sampled.jumpPressed then
			pendingInput.jumpPressed = true
		end
		if sampled.interactPressed then
			pendingInput.interactPressed = true
			pendingInput.orbitDirectionPreference = sampled.orbitDirectionPreference
		end

		accumulator += clampedFrameDt
		local frameEvents: { SimEvent } = {}
		local steps = 0

		while accumulator >= FIXED_DT and steps < MAX_STEPS_PER_FRAME do
			local stepEvents = sim:step(pendingInput, FIXED_DT)
			for _, ev in stepEvents do
				table.insert(frameEvents, ev)
			end

			-- Reset one-shot edge triggers after first fixed step consumes them
			pendingInput.jumpPressed = false
			pendingInput.interactPressed = false
			pendingInput.orbitDirectionPreference = nil

			accumulator -= FIXED_DT
			steps += 1
		end

		if accumulator > FIXED_DT then
			accumulator = 0
		end

		renderer:sync(sim, clampedFrameDt)
		cameraController:update(sim, clampedFrameDt)
		local bannerInfo = transitionController:update(sim)
		hudController:update(sim, bannerInfo, frameEvents, clampedFrameDt)
		soundEffects:handleEvents(frameEvents)

		-- Sync leaderstats to server when score, coins, or landmarks change
		if progressRemote ~= nil then
			local landmarkCount = 0
			for _ in sim.player.reachedLandmarks do
				landmarkCount += 1
			end
			if
				sim.player.score ~= lastSyncedScore
				or sim.player.coins ~= lastSyncedCoins
				or landmarkCount ~= lastSyncedLandmarks
			then
				lastSyncedScore = sim.player.score
				lastSyncedCoins = sim.player.coins
				lastSyncedLandmarks = landmarkCount
				progressRemote:FireServer(lastSyncedScore, lastSyncedCoins, lastSyncedLandmarks)
			end
		end
	end
)
