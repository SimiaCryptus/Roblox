--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

type PlayerState = Types.PlayerState
type SimEvent = Types.SimEvent

export type AvatarEffectsInstance = {
	update: (
		self: AvatarEffectsInstance,
		character: Model,
		player: PlayerState,
		events: { SimEvent },
		animClock: number,
		dt: number
	) -> (),
	destroy: (self: AvatarEffectsInstance) -> (),
}

local AvatarEffects = {}

function AvatarEffects.new(): AvatarEffectsInstance
	local boundCharacter: Model? = nil
	local highlight: Highlight? = nil
	local sparkleEmitter: ParticleEmitter? = nil
	local emberEmitter: ParticleEmitter? = nil
	local speedTrail: Trail? = nil
	local auraLight: PointLight? = nil
	local attTop: Attachment? = nil
	local attBot: Attachment? = nil
	local pickupFlashTimer = 0
	local pickupFlashColor = Color3.fromRGB(255, 238, 128)

	local function cleanup()
		if highlight ~= nil then
			highlight:Destroy()
			highlight = nil
		end
		if sparkleEmitter ~= nil then
			sparkleEmitter:Destroy()
			sparkleEmitter = nil
		end
		if emberEmitter ~= nil then
			emberEmitter:Destroy()
			emberEmitter = nil
		end
		if speedTrail ~= nil then
			speedTrail:Destroy()
			speedTrail = nil
		end
		if auraLight ~= nil then
			auraLight:Destroy()
			auraLight = nil
		end
		if attTop ~= nil then
			attTop:Destroy()
			attTop = nil
		end
		if attBot ~= nil then
			attBot:Destroy()
			attBot = nil
		end
		boundCharacter = nil
	end

	local function bindToCharacter(character: Model)
		cleanup()

		local hrp = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp == nil then
			return
		end

		-- 1. Native Roblox Highlight Shader for rim glow, blinking, and rainbow Starman fill
		local hl = Instance.new("Highlight")
		hl.Name = "PowerupShaderHighlight"
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.FillTransparency = 1
		hl.OutlineTransparency = 1
		hl.Enabled = false
		hl.Adornee = character
		hl.Parent = character
		highlight = hl

		-- 2. Sparkle / Star / Feather ParticleEmitter
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Name = "PowerupSparkles"
		sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparkles.LightEmission = 1
		sparkles.LightInfluence = 0
		sparkles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.5, 0.85),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparkles.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.7, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		sparkles.Lifetime = NumberRange.new(0.45, 0.85)
		sparkles.Speed = NumberRange.new(3.5, 8.0)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.RotSpeed = NumberRange.new(-180, 180)
		sparkles.Rate = 0
		sparkles.Parent = hrp
		sparkleEmitter = sparkles

		-- 3. Rising Flame / Energy Ember ParticleEmitter
		local embers = Instance.new("ParticleEmitter")
		embers.Name = "PowerupEmbers"
		embers.Texture = "rbxasset://textures/particles/fire_main.dds"
		embers.LightEmission = 1
		embers.LightInfluence = 0
		embers.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.7),
			NumberSequenceKeypoint.new(1, 0.1),
		})
		embers.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		embers.Lifetime = NumberRange.new(0.35, 0.65)
		embers.Speed = NumberRange.new(2.0, 5.5)
		embers.Acceleration = Vector3.new(0, 14, 0)
		embers.SpreadAngle = Vector2.new(45, 45)
		embers.Rate = 0
		embers.Parent = hrp
		emberEmitter = embers

		-- 4. Speed / Starman Trail
		local topA = Instance.new("Attachment")
		topA.Position = Vector3.new(0, 1.5, 0)
		topA.Parent = hrp
		attTop = topA

		local botA = Instance.new("Attachment")
		botA.Position = Vector3.new(0, -1.5, 0)
		botA.Parent = hrp
		attBot = botA

		local trail = Instance.new("Trail")
		trail.Name = "PowerupSpeedTrail"
		trail.Attachment0 = topA
		trail.Attachment1 = botA
		trail.Lifetime = 0.28
		trail.MinLength = 0.1
		trail.LightEmission = 1
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Enabled = false
		trail.Parent = hrp
		speedTrail = trail

		-- 5. Dynamic Aura PointLight
		local light = Instance.new("PointLight")
		light.Name = "PowerupGlowLight"
		light.Range = 14
		light.Brightness = 0
		light.Enabled = false
		light.Parent = hrp
		auraLight = light

		boundCharacter = character
	end

	local fx = {} :: any

	function fx.update(
		_self: AvatarEffectsInstance,
		character: Model,
		player: PlayerState,
		events: { SimEvent },
		animClock: number,
		dt: number
	)
		if boundCharacter ~= character then
			bindToCharacter(character)
		end

		if highlight == nil or sparkleEmitter == nil or emberEmitter == nil then
			return
		end

		local hl = highlight :: Highlight
		local sparkles = sparkleEmitter :: ParticleEmitter
		local embers = emberEmitter :: ParticleEmitter
		local trail = speedTrail :: Trail
		local light = auraLight :: PointLight

		-- Trigger instant particle/shader bursts for key events
		for _, ev in events do
			if ev.kind == "PowerupCollected" then
				pickupFlashTimer = 0.45
				local d = ev.detail or ""
				if d == "Fireball" then
					pickupFlashColor = Color3.fromRGB(255, 112, 36)
				elseif d == "BigSize" then
					pickupFlashColor = Color3.fromRGB(255, 72, 72)
				elseif d == "Invincible" then
					pickupFlashColor = Color3.fromRGB(255, 236, 72)
				elseif d == "MultiJump" then
					pickupFlashColor = Color3.fromRGB(98, 242, 255)
				else
					pickupFlashColor = Color3.fromRGB(255, 244, 88)
				end
				sparkles.Color = ColorSequence.new(pickupFlashColor, Color3.new(1, 1, 1))
				sparkles:Emit(28)
			elseif ev.kind == "MultiJump" then
				sparkles.Color =
					ColorSequence.new(Color3.fromRGB(115, 246, 255), Color3.new(1, 1, 1))
				sparkles:Emit(16)
			elseif ev.kind == "FireballThrown" then
				embers.Color =
					ColorSequence.new(Color3.fromRGB(255, 224, 92), Color3.fromRGB(255, 68, 24))
				embers:Emit(10)
			end
		end

		if pickupFlashTimer > 0 then
			pickupFlashTimer = math.max(0, pickupFlashTimer - dt)
		end

		local pw = player.powerups
		local hasAnyBuff = pw.invincibleTimer > 0
			or pw.hasFireball
			or pw.hasSuperSpeed
			or pw.hasMultiJump
			or pw.isBig

		-- Compute shader Highlight & Particle FX priority
		if pw.invincibleTimer > 0 then
			-- Rapid rainbow blinking Starman shader + star shower + rainbow trail
			local hue = (animClock * 2.4) % 1
			local rainbow = Color3.fromHSV(hue, 0.92, 1)
			local rainbowAlt = Color3.fromHSV((hue + 0.33) % 1, 0.95, 1)
			local blink = 0.5 + 0.5 * math.sin(animClock * 28)

			hl.Enabled = true
			hl.FillColor = rainbow
			hl.OutlineColor = Color3.new(1, 1, 1)
			hl.FillTransparency = 0.18 + 0.45 * blink
			hl.OutlineTransparency = 0.0

			sparkles.Color = ColorSequence.new(rainbow, rainbowAlt)
			sparkles.Rate = 42
			embers.Rate = 0

			trail.Enabled = true
			trail.Color = ColorSequence.new(rainbow, rainbowAlt)

			light.Enabled = true
			light.Color = rainbow
			light.Brightness = 2.4
		elseif pickupFlashTimer > 0 then
			local u = pickupFlashTimer / 0.45
			hl.Enabled = true
			hl.FillColor = pickupFlashColor
			hl.OutlineColor = Color3.new(1, 1, 1)
			hl.FillTransparency = 1 - 0.78 * u
			hl.OutlineTransparency = 0.1
			sparkles.Rate = 24
			embers.Rate = 0
			trail.Enabled = pw.hasSuperSpeed
			light.Enabled = true
			light.Color = pickupFlashColor
			light.Brightness = 2.2 * u
		elseif player.invulnTimer > 0 then
			-- Post-damage crisp shader blink
			local flashOn = (math.floor(animClock * 20) % 2 == 0)
			hl.Enabled = flashOn
			hl.FillColor = Color3.fromRGB(255, 255, 255)
			hl.OutlineColor = Color3.fromRGB(255, 96, 96)
			hl.FillTransparency = 0.35
			hl.OutlineTransparency = 0.0
			sparkles.Rate = 0
			embers.Rate = 0
			trail.Enabled = false
			light.Enabled = false
		elseif hasAnyBuff then
			-- Combine active persistent buffs visually (shimmering rim shader + matching particles)
			local pulse = 0.5 + 0.5 * math.sin(animClock * 9.5)
			hl.Enabled = true

			local primaryColor = Color3.fromRGB(255, 198, 72)
			if pw.hasFireball then
				primaryColor = Color3.fromRGB(255, 112, 34)
			elseif pw.hasSuperSpeed then
				primaryColor = Color3.fromRGB(255, 238, 66)
			elseif pw.hasMultiJump then
				primaryColor = Color3.fromRGB(98, 242, 255)
			elseif pw.isBig then
				primaryColor = Color3.fromRGB(255, 86, 86)
			end

			hl.FillColor = primaryColor
			hl.OutlineColor = Color3.new(1, 1, 1):Lerp(primaryColor, 0.35)
			hl.FillTransparency = 0.68 + 0.24 * pulse
			hl.OutlineTransparency = 0.05 + 0.25 * (1 - pulse)

			if pw.hasFireball then
				embers.Color =
					ColorSequence.new(Color3.fromRGB(255, 224, 92), Color3.fromRGB(255, 68, 24))
				embers.Rate = 18
			else
				embers.Rate = 0
			end

			if pw.hasMultiJump or pw.hasSuperSpeed or pw.isBig then
				local sparkleCol = if pw.hasMultiJump
					then Color3.fromRGB(115, 246, 255)
					elseif pw.hasSuperSpeed then Color3.fromRGB(255, 244, 88)
					else Color3.fromRGB(255, 198, 128)
				sparkles.Color = ColorSequence.new(sparkleCol, Color3.new(1, 1, 1))
				sparkles.Rate = if pw.hasSuperSpeed and math.abs(player.vs) > 6 then 26 else 12
			else
				sparkles.Rate = 0
			end

			trail.Enabled = pw.hasSuperSpeed and math.abs(player.vs) > 4.0
			if trail.Enabled then
				trail.Color =
					ColorSequence.new(Color3.fromRGB(255, 244, 88), Color3.fromRGB(72, 228, 255))
			end

			light.Enabled = true
			light.Color = primaryColor
			light.Brightness = 1.1 + 0.45 * pulse
		else
			hl.Enabled = false
			sparkles.Rate = 0
			embers.Rate = 0
			trail.Enabled = false
			light.Enabled = false
		end
	end

	function fx.destroy(_self: AvatarEffectsInstance)
		cleanup()
	end

	return fx :: AvatarEffectsInstance
end

return AvatarEffects
