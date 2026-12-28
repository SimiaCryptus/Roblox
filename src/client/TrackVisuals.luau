--!strict

local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GyroidConfig = require(ReplicatedStorage.Shared.GyroidConfig)
local GyroidField = require(ReplicatedStorage.Shared.GyroidField)
local TrackGenerator = require(ReplicatedStorage.Shared.TrackGenerator)
local Types = require(ReplicatedStorage.Shared.Types)
local Vec3 = require(ReplicatedStorage.Shared.Vec3)

type Vec3 = Types.Vec3
type FieldParams = Types.FieldParams
type CoinNode = Types.CoinNode
type BoostPad = Types.BoostPad
type GeneratedTrack = TrackGenerator.GeneratedTrack

export type TrackVisualsHandle = {
	rebuildTrack: (self: TrackVisualsHandle, track: GeneratedTrack) -> (),
	setCoinsActive: (self: TrackVisualsHandle, inactiveSet: { [number]: boolean }) -> (),
	markCoinInactive: (self: TrackVisualsHandle, coinId: number) -> (),
	updateFocus: (
		self: TrackVisualsHandle,
		focusPos: Vec3,
		speed: number,
		params: FieldParams,
		dt: number
	) -> (),
	playCoinChime: (self: TrackVisualsHandle, streakCount: number) -> (),
	playBoostSound: (self: TrackVisualsHandle) -> (),
	playTagSound: (self: TrackVisualsHandle) -> (),
	destroy: (self: TrackVisualsHandle) -> (),
}

local COIN_GOLD = Color3.fromRGB(255, 214, 52)
local BOOST_BASE = Color3.fromRGB(22, 26, 44)
local BOOST_NEON = Color3.fromRGB(58, 255, 198)
local BOOST_ARROW = Color3.fromRGB(255, 85, 215)

local TrackVisuals = {}

local function makeSound(name: string, soundId: string, volume: number, parent: Instance): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = soundId
	s.Volume = volume
	s.Parent = parent
	return s
end

function TrackVisuals.new(): TrackVisualsHandle
	local folder = Instance.new("Folder")
	folder.Name = "GyroidTrackVisuals"
	folder.Parent = Workspace

	local coinsFolder = Instance.new("Folder")
	coinsFolder.Name = "Coins"
	coinsFolder.Parent = folder

	local boostsFolder = Instance.new("Folder")
	boostsFolder.Name = "BoostPads"
	boostsFolder.Parent = folder

	local sfxFolder = Instance.new("Folder")
	sfxFolder.Name = "GyroidSfx"
	sfxFolder.Parent = SoundService

	-- Built-in local engine sounds guaranteed present in every Studio & Client install
	local coinSfx =
		makeSound("CoinChime", "rbxasset://sounds/electronicpingshort.wav", 0.38, sfxFolder)
	local boostSfx = makeSound("BoostWhoosh", "rbxasset://sounds/swoosh.wav", 0.55, sfxFolder)
	local tagSfx = makeSound("TagImpact", "rbxasset://sounds/victory.wav", 0.5, sfxFolder)
	local windLoop = makeSound("SpeedWind", "rbxasset://sounds/action_falling.mp3", 0.0, sfxFolder)
	windLoop.Looped = true
	windLoop:Play()

	local coinParts: { [number]: Part } = {}
	local padModels: { { pad: BoostPad, base: Part, chevron1: Part, chevron2: Part } } = {}
	local currentCoins: { CoinNode } = {}
	local inactiveMap: { [number]: boolean } = {}
	local spinAngle = 0

	local handle = {} :: TrackVisualsHandle

	function handle:rebuildTrack(track: GeneratedTrack)
		coinsFolder:ClearAllChildren()
		boostsFolder:ClearAllChildren()
		table.clear(coinParts)
		table.clear(padModels)
		table.clear(inactiveMap)

		currentCoins = track.coins

		for _, coin in track.coins do
			local p = Instance.new("Part")
			p.Name = `Coin_{coin.id}`
			p.Shape = Enum.PartType.Cylinder
			p.Size = Vector3.new(0.55, 3.1, 3.1)
			p.Color = COIN_GOLD
			p.Material = Enum.Material.Neon
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Parent = coinsFolder
			coinParts[coin.id] = p
		end

		for _, pad in track.boostPads do
			local base = Instance.new("Part")
			base.Name = `BoostBase_{pad.id}`
			base.Size = Vector3.new(9.5, 0.35, 13.5)
			base.Color = BOOST_BASE
			base.Material = Enum.Material.SmoothPlastic
			base.Anchored = true
			base.CanCollide = false
			base.CanQuery = false
			base.CanTouch = false
			base.Parent = boostsFolder

			local chev1 = Instance.new("Part")
			chev1.Name = `BoostBar1_{pad.id}`
			chev1.Size = Vector3.new(7.8, 0.48, 2.2)
			chev1.Color = BOOST_NEON
			chev1.Material = Enum.Material.Neon
			chev1.Anchored = true
			chev1.CanCollide = false
			chev1.CanQuery = false
			chev1.CanTouch = false
			chev1.Parent = boostsFolder

			local chev2 = Instance.new("Part")
			chev2.Name = `BoostBar2_{pad.id}`
			chev2.Size = Vector3.new(5.2, 0.55, 2.2)
			chev2.Color = BOOST_ARROW
			chev2.Material = Enum.Material.Neon
			chev2.Anchored = true
			chev2.CanCollide = false
			chev2.CanQuery = false
			chev2.CanTouch = false
			chev2.Parent = boostsFolder

			table.insert(padModels, {
				pad = pad,
				base = base,
				chevron1 = chev1,
				chevron2 = chev2,
			})
		end
	end

	function handle:setCoinsActive(newInactiveSet: { [number]: boolean })
		inactiveMap = newInactiveSet
	end

	function handle:markCoinInactive(coinId: number)
		inactiveMap[coinId] = true
	end

	function handle:updateFocus(focusPos: Vec3, speed: number, params: FieldParams, dt: number)
		local windRatio = math.clamp((speed - 32) / 88, 0, 1)
		windLoop.Volume = windRatio * 0.22
		windLoop.PlaybackSpeed = 0.8 + windRatio * 0.65

		spinAngle += dt * 3.4
		local pulse = 0.5 + 0.5 * math.sin(spinAngle * 2.2)
		local torusSize = params.torusSize

		for _, coin in currentCoins do
			local part = coinParts[coin.id]
			if part ~= nil then
				local isHidden = inactiveMap[coin.id] == true or not coin.active
				if isHidden then
					part.Transparency = 1
				else
					part.Transparency = 0.04
					local nearAnchor = GyroidField.unwrapNear(coin.pos, focusPos, torusSize)
					local bob = math.sin(spinAngle + coin.id * 0.45) * 0.42
					local worldCenter =
						Vec3.addScaled(nearAnchor, coin.up, GyroidConfig.CoinHoverHeight + bob)

					local upVec = Vector3.new(coin.up.x, coin.up.y, coin.up.z)
					local refAxis = if math.abs(upVec.Y) < 0.85
						then Vector3.yAxis
						else Vector3.xAxis
					local tangentA = refAxis:Cross(upVec).Unit
					local tangentB = upVec:Cross(tangentA).Unit

					-- Spin coin upright around its local surface normal `upVec`
					local baseCF = CFrame.fromMatrix(
						Vector3.new(worldCenter.x, worldCenter.y, worldCenter.z),
						tangentA,
						upVec,
						tangentB
					)
					part.CFrame = baseCF * CFrame.Angles(0, spinAngle + coin.id * 0.25, 0)
				end
			end
		end

		for _, entry in padModels do
			local pad = entry.pad
			local nearAnchor = GyroidField.unwrapNear(pad.pos, focusPos, torusSize)
			local center = Vec3.addScaled(nearAnchor, pad.up, GyroidConfig.BoostPadHoverHeight)

			local upVec = Vector3.new(pad.up.x, pad.up.y, pad.up.z)
			local fwdVec = Vector3.new(pad.forward.x, pad.forward.y, pad.forward.z)
			local rightVec = fwdVec:Cross(upVec)
			if rightVec.Magnitude < 1e-4 then
				rightVec = Vector3.xAxis
			else
				rightVec = rightVec.Unit
			end

			local padCF = CFrame.fromMatrix(
				Vector3.new(center.x, center.y, center.z),
				rightVec,
				upVec,
				-fwdVec
			)
			entry.base.CFrame = padCF
			entry.chevron1.CFrame = padCF * CFrame.new(0, 0.08, 2.5 - pulse * 1.6)
			entry.chevron2.CFrame = padCF * CFrame.new(0, 0.12, -2.2 - pulse * 1.6)
		end
	end

	function handle:playCoinChime(streakCount: number)
		coinSfx.PlaybackSpeed = math.clamp(0.95 + streakCount * 0.045, 0.95, 2.1)
		coinSfx:Play()
	end

	function handle:playBoostSound()
		boostSfx.PlaybackSpeed = 1.15
		boostSfx:Play()
	end

	function handle:playTagSound()
		tagSfx.PlaybackSpeed = 1.05
		tagSfx:Play()
	end

	function handle:destroy()
		folder:Destroy()
		sfxFolder:Destroy()
	end

	return handle
end

return TrackVisuals
