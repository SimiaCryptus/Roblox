--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local GravityMath = require(ReplicatedStorage.Shared.GravityMath)
local MatchRules = require(ReplicatedStorage.Shared.MatchRules)
local RobloxAdapter = require(ReplicatedStorage.Shared.RobloxAdapter)
local Types = require(ReplicatedStorage.Shared.Types)

type UnitAxis = Types.UnitAxis

export type PerceptionController = {
	emitRipple: (
		self: PerceptionController,
		worldPos: Vector3,
		downAxis: UnitAxis,
		color: Color3,
		maxRadius: number,
		soundId: string?,
		pitch: number?
	) -> (),
	playGravityShiftCue: (self: PerceptionController) -> (),
	start: (self: PerceptionController) -> (),
	stop: (self: PerceptionController) -> (),
}

local PerceptionFX = {}

type ActiveRipple = {
	part: Part,
	elapsed: number,
	duration: number,
	maxRadius: number,
	baseCF: CFrame,
}

type ActiveFootprint = {
	part: Part,
	expiresAt: number,
}

function PerceptionFX.new(): PerceptionController
	local ripples: { ActiveRipple } = {}
	local footprints: { ActiveFootprint } = {}
	local entityRings: { [Model]: Part } = {}
	local coinBasePivots: { [Model]: CFrame } = {}
	local lastSprintPulse: { [Model]: number } = {}
	local lastShimmerPulse: { [Model]: number } = {}
	local connections: { RBXScriptConnection } = {}
	local clock = 0.0

	local fxFolder = Workspace:FindFirstChild("PerceptionFX")
	if not fxFolder then
		local f = Instance.new("Folder")
		f.Name = "PerceptionFX"
		f.Parent = Workspace
		fxFolder = f
	end

	local function basisCFrameForFloor(pos: Vector3, downAxis: UnitAxis): CFrame
		local upVec = GravityMath.scale(GravityMath.axisToVec3(downAxis), -1)
		local orthos = GravityMath.getOrthogonalAxes(downAxis)
		local basis = GravityMath.basisFromUpAndForward(upVec, GravityMath.axisToVec3(orthos[1]))
		return RobloxAdapter.toCFrame(RobloxAdapter.fromVector3(pos), basis)
	end

	local controller = {} :: any

	function controller.emitRipple(
		_self: PerceptionController,
		worldPos: Vector3,
		downAxis: UnitAxis,
		color: Color3,
		maxRadius: number,
		soundId: string?,
		pitch: number?
	)
		local ring = Instance.new("Part")
		ring.Name = "EchoRipple"
		ring.Anchored = true
		ring.CanCollide = false
		ring.CastShadow = false
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.Neon
		ring.Color = color
		ring.Transparency = 0.25
		ring.Size = Vector3.new(0.18, 1.0, 1.0)
		local baseCF = basisCFrameForFloor(worldPos, downAxis) * CFrame.Angles(0, 0, math.rad(90))
		ring.CFrame = baseCF
		ring.Parent = fxFolder

		if soundId ~= nil and soundId ~= "" then
			local s = Instance.new("Sound")
			s.Name = "SpatialCue"
			s.SoundId = soundId
			s.Volume = 0.42
			s.PlaybackSpeed = pitch or 1.0
			s.RollOffMaxDistance = 120
			s.RollOffMinDistance = 10
			s.RollOffMode = Enum.RollOffMode.InverseTapered
			s.Parent = ring
			s:Play()
		end

		table.insert(ripples, {
			part = ring,
			elapsed = 0,
			duration = 0.85,
			maxRadius = maxRadius,
			baseCF = baseCF,
		})
	end

	function controller.playGravityShiftCue(_self: PerceptionController)
		local cue = Instance.new("Sound")
		cue.Name = "GravityShiftSwoosh"
		cue.SoundId = "rbxasset://sounds/swoosh.wav"
		cue.Volume = 0.26
		cue.PlaybackSpeed = 1.18
		cue.Parent = SoundService
		cue.Ended:Connect(function()
			cue:Destroy()
		end)
		cue:Play()
	end

	local function spawnShimmerFootprint(pos: Vector3, downAxis: UnitAxis)
		local disc = Instance.new("Part")
		disc.Name = "ShimmerFootprint"
		disc.Anchored = true
		disc.CanCollide = false
		disc.CastShadow = false
		disc.Shape = Enum.PartType.Cylinder
		disc.Material = Enum.Material.Neon
		disc.Color = Color3.fromRGB(255, 214, 92)
		disc.Transparency = 0.35
		disc.Size = Vector3.new(0.12, 1.5, 1.5)
		disc.CFrame = basisCFrameForFloor(pos, downAxis) * CFrame.Angles(0, 0, math.rad(90))
		disc.Parent = fxFolder

		table.insert(footprints, {
			part = disc,
			expiresAt = clock + 3.0,
		})
	end

	local function updateOrientationRingForModel(
		model: Model,
		downAxis: UnitAxis,
		unbankedCoins: number,
		isSprinting: boolean,
		isSeekerOrWarden: boolean
	)
		local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
		if not root or not root:IsA("BasePart") then
			return
		end

		local ring = entityRings[model]
		if not ring or not ring.Parent then
			local newRing = Instance.new("Part")
			newRing.Name = "OrientationFootRing"
			newRing.Anchored = true
			newRing.CanCollide = false
			newRing.CastShadow = false
			newRing.Shape = Enum.PartType.Cylinder
			newRing.Material = Enum.Material.Neon
			newRing.Transparency = 0.25
			newRing.Size = Vector3.new(0.15, 4.4, 4.4)
			newRing.Parent = fxFolder
			ring = newRing
			entityRings[model] = newRing
		end

		local downVec = RobloxAdapter.toVector3(GravityMath.axisToVec3(downAxis))
		local footPos = root.Position + downVec * 2.65
		ring.Color = if isSeekerOrWarden
			then Color3.fromRGB(255, 86, 86)
			else RobloxAdapter.axisAccentColor(downAxis)
		ring.CFrame = basisCFrameForFloor(footPos, downAxis) * CFrame.Angles(0, 0, math.rad(90))

		if isSprinting then
			local prev = lastSprintPulse[model] or 0
			if clock - prev >= 0.48 then
				lastSprintPulse[model] = clock
				controller:emitRipple(
					footPos,
					downAxis,
					RobloxAdapter.axisAccentColor(downAxis),
					10.0
				)
			end
		end

		if MatchRules.hasUnbankedShimmer(unbankedCoins) then
			local prevS = lastShimmerPulse[model] or 0
			if clock - prevS >= 0.55 then
				lastShimmerPulse[model] = clock
				spawnShimmerFootprint(footPos, downAxis)
				controller:emitRipple(footPos, downAxis, Color3.fromRGB(255, 215, 90), 8.5)
			end
		end
	end

	function controller.start(_self: PerceptionController)
		controller:stop()

		-- Listen for server perception ping events (Keystone pickups, Shrines, Decoy Chimes, Tags)
		local remotes = ReplicatedStorage:WaitForChild("RelativityRemotes", 10)
		if remotes then
			local pingEvent = remotes:FindFirstChild("PerceptionPing")
			if pingEvent and pingEvent:IsA("RemoteEvent") then
				table.insert(
					connections,
					pingEvent.OnClientEvent:Connect(function(payload: any)
						if typeof(payload) == "table" and payload.worldPos and payload.downAxis then
							local pos = Vector3.new(
								payload.worldPos.x,
								payload.worldPos.y,
								payload.worldPos.z
							)
							local downAxis = payload.downAxis :: UnitAxis
							local kind = tostring(payload.kind)
							local color = Color3.fromRGB(255, 216, 102)
							local radius = 22.0
							local soundId = "rbxasset://sounds/electronicpingshort.wav"
							local pitch = 1.15
							if kind == "DecoyChime" then
								color = Color3.fromRGB(130, 225, 255)
								radius = 25.0
								pitch = 1.45
							elseif kind == "ShrineBankPing" then
								soundId = "rbxasset://sounds/button.wav"
								pitch = 1.10
							elseif kind == "EchoPulse" then
								color = Color3.fromRGB(255, 138, 72)
								radius = 34.0
								soundId = "rbxasset://sounds/electronicpingshort.wav"
								pitch = 0.86
							elseif kind == "TagEvent" then
								color = Color3.fromRGB(255, 78, 78)
								radius = 26.0
								soundId = "rbxasset://sounds/swoosh.wav"
								pitch = 0.78
							elseif kind == "CageRescue" or kind == "VaultUnlockPing" then
								color = Color3.fromRGB(115, 255, 168)
								radius = 28.0
								soundId = "rbxasset://sounds/victory.wav"
								pitch = 1.20
							end
							controller:emitRipple(pos, downAxis, color, radius, soundId, pitch)
						end
					end)
				)
			end
		end

		table.insert(
			connections,
			RunService.RenderStepped:Connect(function(dt: number)
				clock += dt

				-- 1. Update player orientation compass rings & shimmer footprints
				local activeModels: { [Model]: boolean } = {}
				for _, player in Players:GetPlayers() do
					local char = player.Character
					if char then
						activeModels[char] = true
						local downAttr = player:GetAttribute("DownAxis")
						local downAxis: UnitAxis = if typeof(downAttr) == "string"
							then downAttr :: UnitAxis
							else "NegY"
						local unbankedAttr = player:GetAttribute("UnbankedCoins")
						local unbanked = if typeof(unbankedAttr) == "number"
							then unbankedAttr
							else 0
						local sprintAttr = player:GetAttribute("IsSprinting")
						local sprinting = sprintAttr == true
						local roleAttr = player:GetAttribute("Role")
						local isSeeker = (roleAttr == "Seeker" or roleAttr == "Crowned")
						updateOrientationRingForModel(char, downAxis, unbanked, sprinting, isSeeker)
					end
				end

				-- 2. Update Solo Mode Pendulum Warden orientation rings
				local worldFolder = Workspace:FindFirstChild("EscherWorld")
				if worldFolder then
					local wardensFolder = worldFolder:FindFirstChild("Wardens")
					if wardensFolder then
						for _, w in wardensFolder:GetChildren() do
							if w:IsA("Model") then
								activeModels[w] = true
								local dAttr = w:GetAttribute("DownAxis")
								local dAxis: UnitAxis = if typeof(dAttr) == "string"
									then dAttr :: UnitAxis
									else "NegY"
								updateOrientationRingForModel(w, dAxis, 0, false, true)
							end
						end
					end

					-- 3. Spin round collectible coins upright on edge around their local gravity Up axis
					local coinsFolder = worldFolder:FindFirstChild("Coins")
					if coinsFolder then
						local liveCoins: { [Model]: boolean } = {}
						for _, coinInst in coinsFolder:GetChildren() do
							if coinInst:IsA("Model") then
								liveCoins[coinInst] = true
								local basePivot = coinBasePivots[coinInst]
								if basePivot == nil then
									basePivot = coinInst:GetPivot()
									coinBasePivots[coinInst] = basePivot
								end
								local cidAttr = coinInst:GetAttribute("CoinId")
								local phase = (if typeof(cidAttr) == "number" then cidAttr else 0)
									* 0.73
								local spinAngle = clock * 2.65 + phase
								local bobOffset = math.sin(clock * 3.1 + phase) * 0.22
								coinInst:PivotTo(
									basePivot
										* CFrame.new(0, bobOffset, 0)
										* CFrame.Angles(0, spinAngle, 0)
								)
							elseif coinInst:IsA("BasePart") and coinInst.Transparency < 0.9 then
								coinInst.CFrame = coinInst.CFrame * CFrame.Angles(0, dt * 2.4, 0)
							end
						end
						for cachedCoin in coinBasePivots do
							if not liveCoins[cachedCoin] then
								coinBasePivots[cachedCoin] = nil
							end
						end
					end
				end

				for model, ringPart in entityRings do
					if not activeModels[model] then
						ringPart:Destroy()
						entityRings[model] = nil
					end
				end

				-- 4. Animate expanding ripple rings
				for i = #ripples, 1, -1 do
					local r = ripples[i]
					r.elapsed += dt
					if r.elapsed >= r.duration then
						r.part:Destroy()
						table.remove(ripples, i)
					else
						local alpha = r.elapsed / r.duration
						local diameter = 1.5 + r.maxRadius * alpha
						r.part.Size = Vector3.new(0.16, diameter, diameter)
						r.part.Transparency = 0.2 + 0.8 * alpha
						r.part.CFrame = r.baseCF
					end
				end

				-- 5. Fade out golden shimmer footprints
				for i = #footprints, 1, -1 do
					local fp = footprints[i]
					local rem = fp.expiresAt - clock
					if rem <= 0 then
						fp.part:Destroy()
						table.remove(footprints, i)
					else
						fp.part.Transparency = 1.0 - math.clamp(rem / 3.0, 0, 0.7)
					end
				end
			end)
		)
	end

	function controller.stop(_self: PerceptionController)
		for _, conn in connections do
			conn:Disconnect()
		end
		table.clear(connections)
		for _, r in ripples do
			r.part:Destroy()
		end
		table.clear(ripples)
		for _, fp in footprints do
			fp.part:Destroy()
		end
		table.clear(footprints)
		for _, ring in entityRings do
			ring:Destroy()
		end
		table.clear(entityRings)
	end

	return controller :: PerceptionController
end

return PerceptionFX
