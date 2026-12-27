--!strict

export type AnimatorState = "Idle" | "Run" | "Jump" | "Fall"

export type AvatarAnimatorInstance = {
	update: (
		self: AvatarAnimatorInstance,
		character: Model,
		onGround: boolean,
		vs: number,
		vy: number
	) -> (),
	destroy: (self: AvatarAnimatorInstance) -> (),
}

local AvatarAnimator = {}

local FALLBACK_R15 = {
	Idle = "rbxassetid://507766388",
	Run = "rbxassetid://507767714",
	Jump = "rbxassetid://507765000",
	Fall = "rbxassetid://507767968",
}

local FALLBACK_R6 = {
	Idle = "rbxassetid://180435571",
	Run = "rbxassetid://180426354",
	Jump = "rbxassetid://125750702",
	Fall = "rbxassetid://180436148",
}

local function findEquippedAnimId(
	animateScript: Instance?,
	folderName: string,
	fallbackId: string
): string
	if animateScript ~= nil then
		local folder = animateScript:FindFirstChild(folderName)
		if folder ~= nil then
			for _, child in folder:GetChildren() do
				if child:IsA("Animation") and child.AnimationId ~= "" then
					return child.AnimationId
				end
			end
		end
	end
	return fallbackId
end

function AvatarAnimator.new(): AvatarAnimatorInstance
	local boundCharacter: Model? = nil
	local tracks: { [AnimatorState]: AnimationTrack? } = {}
	local currentState: AnimatorState? = nil
	local animObjects: { Animation } = {}

	local function cleanupTracks()
		for _, track in tracks do
			if track ~= nil then
				pcall(function()
					track:Stop(0)
				end)
			end
		end
		tracks = {}
		for _, obj in animObjects do
			obj:Destroy()
		end
		animObjects = {}
		currentState = nil
		boundCharacter = nil
	end

	local function bindToCharacter(character: Model)
		cleanupTracks()

		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid == nil then
			return
		end

		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator == nil then
			animator = Instance.new("Animator")
			animator.Parent = humanoid
		end

		local animateScript = character:FindFirstChild("Animate")
		if animateScript ~= nil and animateScript:IsA("LocalScript") then
			animateScript.Enabled = false
		end

		local isR6 = humanoid.RigType == Enum.HumanoidRigType.R6
		local fallbacks = if isR6 then FALLBACK_R6 else FALLBACK_R15

		local idMap: { [AnimatorState]: string } = {
			Idle = findEquippedAnimId(animateScript, "idle", fallbacks.Idle),
			Run = findEquippedAnimId(animateScript, "run", fallbacks.Run),
			Jump = findEquippedAnimId(animateScript, "jump", fallbacks.Jump),
			Fall = findEquippedAnimId(animateScript, "fall", fallbacks.Fall),
		}

		for stateName, animId in idMap do
			local anim = Instance.new("Animation")
			anim.Name = `SliceAnim_{stateName}`
			anim.AnimationId = animId
			anim.Parent = animator
			table.insert(animObjects, anim)

			local ok, loaded = pcall(function()
				return (animator :: Animator):LoadAnimation(anim)
			end)
			if ok and loaded ~= nil then
				loaded.Looped = (stateName == "Idle" or stateName == "Run" or stateName == "Fall")
				loaded.Priority = if stateName == "Idle"
					then Enum.AnimationPriority.Idle
					else Enum.AnimationPriority.Movement
				tracks[stateName] = loaded
			end
		end

		boundCharacter = character
	end

	local instance = {} :: any

	function instance.update(
		_self: AvatarAnimatorInstance,
		character: Model,
		onGround: boolean,
		vs: number,
		vy: number
	)
		if boundCharacter ~= character then
			bindToCharacter(character)
		end

		local desiredState: AnimatorState = "Idle"
		local absSpeed = math.abs(vs)
		if onGround then
			if absSpeed >= 0.45 then
				desiredState = "Run"
			else
				desiredState = "Idle"
			end
		else
			if vy > 1.2 then
				desiredState = "Jump"
			else
				desiredState = "Fall"
			end
		end

		if desiredState ~= currentState then
			if currentState ~= nil then
				local prevTrack = tracks[currentState]
				if prevTrack ~= nil then
					prevTrack:Stop(0.12)
				end
			end
			local nextTrack = tracks[desiredState]
			if nextTrack ~= nil then
				nextTrack:Play(0.12)
			end
			currentState = desiredState
		end

		if desiredState == "Run" then
			local runTrack = tracks.Run
			if runTrack ~= nil then
				local playback = math.clamp(absSpeed / 10.5, 0.55, 2.5)
				runTrack:AdjustSpeed(playback)
			end
		end
	end

	function instance.destroy(_self: AvatarAnimatorInstance)
		cleanupTracks()
	end

	return instance :: AvatarAnimatorInstance
end

return AvatarAnimator
