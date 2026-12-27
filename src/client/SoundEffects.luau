--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Types = require(ReplicatedStorage.Shared.Types)

type SimEvent = Types.SimEvent

export type SoundInstance = {
	handleEvents: (self: SoundInstance, events: { SimEvent }) -> (),
	destroy: (self: SoundInstance) -> (),
}

local SoundEffects = {}

function SoundEffects.new(): SoundInstance
	local folder = Instance.new("Folder")
	folder.Name = "SliceGameSounds"
	folder.Parent = SoundService

	local function createSound(name: string, soundId: string, volume: number, speed: number): Sound
		local s = Instance.new("Sound")
		s.Name = name
		s.SoundId = soundId
		s.Volume = volume
		s.PlaybackSpeed = speed
		s.Parent = folder
		return s
	end

	local sJump = createSound("Jump", "rbxasset://sounds/action_jump.mp3", 0.35, 1.15)
	local sCoin = createSound("Coin", "rbxasset://sounds/electronicpingshort.wav", 0.35, 1.45)
	local sBump = createSound("Bump", "rbxasset://sounds/button.wav", 0.4, 0.9)
	local sStomp = createSound("Stomp", "rbxasset://sounds/action_footsteps_plastic.mp3", 0.55, 1.5)
	local sRotate = createSound("Rotate", "rbxasset://sounds/electronicpingshort.wav", 0.45, 0.78)
	local sEmerge = createSound("Emerge", "rbxasset://sounds/electronicpingshort.wav", 0.5, 0.58)
	local sHurt = createSound("Hurt", "rbxasset://sounds/uuhhh.mp3", 0.45, 1.05)
	local sLandmark =
		createSound("Landmark", "rbxasset://sounds/electronicpingshort.wav", 0.55, 1.85)

	local function playSafe(sound: Sound, speedOverride: number?)
		if speedOverride ~= nil then
			sound.PlaybackSpeed = speedOverride
		end
		pcall(function()
			sound:Play()
		end)
	end

	local sfx = {} :: any

	function sfx.handleEvents(_self: SoundInstance, events: { SimEvent })
		for _, ev in events do
			if ev.kind == "Jump" then
				playSafe(sJump, 1.15)
			elseif ev.kind == "MultiJump" then
				playSafe(sJump, 1.52)
			elseif ev.kind == "CoinCollected" then
				playSafe(sCoin, 1.48)
			elseif ev.kind == "PowerupCollected" then
				playSafe(sLandmark, 1.65)
			elseif ev.kind == "PowerupDropped" then
				playSafe(sCoin, 1.18)
			elseif ev.kind == "FireballThrown" then
				playSafe(sBump, 1.75)
			elseif ev.kind == "BlockBumped" then
				playSafe(sBump, 0.95)
			elseif ev.kind == "BlockBroken" then
				playSafe(sStomp, 0.85)
			elseif ev.kind == "EnemyStomped" or ev.kind == "ShellKicked" then
				playSafe(sStomp, 1.45)
			elseif ev.kind == "FlagTransitionStarted" then
				playSafe(sRotate, 0.78)
			elseif ev.kind == "FlagTransitionCompleted" then
				playSafe(sRotate, 1.18)
			elseif ev.kind == "EnemyEmerging" then
				playSafe(sEmerge, 0.58)
			elseif ev.kind == "PlayerDamaged" then
				playSafe(sHurt, 1.05)
			elseif ev.kind == "LandmarkReached" then
				playSafe(sLandmark, 1.85)
			end
		end
	end

	function sfx.destroy(_self: SoundInstance)
		folder:Destroy()
	end

	return sfx :: SoundInstance
end

return SoundEffects
