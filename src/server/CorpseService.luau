--!strict

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Constants = require(ReplicatedStorage.Shared.Constants)
local EssenceCalculator = require(ReplicatedStorage.Shared.EssenceCalculator)
local LimbBudget = require(ReplicatedStorage.Shared.LimbBudget)
local Types = require(ReplicatedStorage.Shared.Types)
local NetServer = require(script.Parent.NetServer)
local PlayerDataService = require(script.Parent.PlayerDataService)

type AspectLineage = Types.AspectLineage

local CorpseService = {}

export type CarcassMetadata = {
	corpseId: string,
	model: Model,
	victimName: string,
	victimUserId: number?,
	essenceValue: number,
	primaryAspect: AspectLineage,
	aspectYield: number,
	corpseCreditValue: number,
	directTechniques: { string },
	royalKingdomClaim: string?,
	carrierPlayer: Player?,
	consumingPlayer: Player?,
}

local carcasses: { [string]: CarcassMetadata } = {}
local playerCarriedCorpseId: { [number]: string } = {}
local corpseCounter = 0

local function getCharacterRoot(player: Player): BasePart?
	local char = player.Character
	if not char then
		return nil
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return char.PrimaryPart
end

function CorpseService.getCarrierCorpse(player: Player): CarcassMetadata?
	local cid = playerCarriedCorpseId[player.UserId]
	if not cid then
		return nil
	end
	return carcasses[cid]
end

function CorpseService.dropCarriedCorpse(player: Player, throwForwardImpulse: Vector3?)
	local cid = playerCarriedCorpseId[player.UserId]
	if not cid then
		return
	end
	playerCarriedCorpseId[player.UserId] = nil
	player:SetAttribute("CarryingCorpse", false)

	local meta = carcasses[cid]
	if not meta then
		return
	end
	meta.carrierPlayer = nil

	local primary = meta.model.PrimaryPart
	if primary and primary.Parent then
		local weld = primary:FindFirstChild("CarrierWeld")
		if weld then
			weld:Destroy()
		end
		primary.CanCollide = true
		primary.Massless = false
		pcall(function()
			primary:SetNetworkOwner(nil)
		end)
		if throwForwardImpulse then
			primary.AssemblyLinearVelocity = throwForwardImpulse
		end
	end
end

function CorpseService.spawnCarcass(
	position: Vector3,
	victimName: string,
	victimUserId: number?,
	essenceValue: number,
	primaryAspect: AspectLineage,
	aspectYield: number,
	corpseCreditValue: number,
	directTechniques: { string }?,
	royalKingdomClaim: string?
): CarcassMetadata
	corpseCounter += 1
	local corpseId = `Carcass_{corpseCounter}`

	local model = Instance.new("Model")
	model.Name = `Carcass_{victimName}`

	local torso = Instance.new("Part")
	torso.Name = "CarcassTorso"
	torso.Size = Vector3.new(2.2, 1.2, 3.2)
	torso.Position = position + Vector3.new(0, 2.0, 0)
	torso.Color = Color3.fromRGB(96, 66, 44)
	torso.Material = Enum.Material.SmoothPlastic
	torso.CanCollide = true
	torso.Parent = model
	model.PrimaryPart = torso

	local head = Instance.new("Part")
	head.Name = "CarcassHead"
	head.Size = Vector3.new(1.2, 1.1, 1.2)
	head.CFrame = torso.CFrame * CFrame.new(0, 0.1, -1.9)
	head.Color = Color3.fromRGB(162, 122, 92)
	head.Material = Enum.Material.SmoothPlastic
	head.CanCollide = false
	head.Massless = true
	head.Parent = model

	local headWeld = Instance.new("WeldConstraint")
	headWeld.Part0 = torso
	headWeld.Part1 = head
	headWeld.Parent = torso

	-- Essence glow aura proportional to carcass value
	local light = Instance.new("PointLight")
	light.Range = math.clamp(8 + essenceValue * 0.02, 8, 22)
	light.Brightness = 1.4
	light.Color = if royalKingdomClaim
		then Color3.fromRGB(255, 200, 65)
		else Color3.fromRGB(120, 235, 165)
	light.Parent = torso

	-- Overhead Billboard tag showing Consume vs Sell value
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(200, 52)
	bb.StudsOffset = Vector3.new(0, 2.5, 0)
	bb.MaxDistance = 65
	bb.Parent = torso

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	lbl.BackgroundTransparency = 0.25
	lbl.TextColor3 = Color3.fromRGB(240, 225, 185)
	lbl.Font = Enum.Font.RobotoMono
	lbl.TextScaled = true
	lbl.Text = `{victimName}\n[F] CONSUME ({primaryAspect}) | [G] CARRY ({corpseCreditValue}🐒)`
	lbl.Parent = bb

	model:SetAttribute("CorpseId", corpseId)
	model:SetAttribute("EssenceValue", essenceValue)
	model:SetAttribute("PrimaryAspect", primaryAspect)
	model:SetAttribute("CorpseCreditValue", corpseCreditValue)
	CollectionService:AddTag(model, Constants.TAGS.MonkeyCarcass)

	model.Parent = Workspace
	pcall(function()
		torso:SetNetworkOwner(nil)
	end)

	local meta: CarcassMetadata = {
		corpseId = corpseId,
		model = model,
		victimName = victimName,
		victimUserId = victimUserId,
		essenceValue = essenceValue,
		primaryAspect = primaryAspect,
		aspectYield = aspectYield,
		corpseCreditValue = corpseCreditValue,
		directTechniques = directTechniques or {},
		royalKingdomClaim = royalKingdomClaim,
		carrierPlayer = nil,
		consumingPlayer = nil,
	}
	carcasses[corpseId] = meta

	-- Electric fence short-circuit sensor when carcass hits high-voltage barrier!
	torso.Touched:Connect(function(hit: BasePart)
		if CollectionService:HasTag(hit, Constants.TAGS.ShortableElectricFence) then
			local now = Workspace:GetServerTimeNow()
			local shortedUntil = (hit:GetAttribute("ShortedUntil") :: number?) or 0
			if now >= shortedUntil then
				hit:SetAttribute(
					"ShortedUntil",
					now + Constants.LOCOMOTION.ELECTRIC_FENCE_SHORT_DURATION_SEC
				)
				hit.Color = Color3.fromRGB(65, 70, 75)
				hit.Transparency = 0.82
				hit.CanCollide = false
				task.delay(Constants.LOCOMOTION.ELECTRIC_FENCE_SHORT_DURATION_SEC, function()
					if hit.Parent then
						hit.Color = Color3.fromRGB(95, 175, 245)
						hit.Transparency = 0.45
						hit.CanCollide = true
					end
				end)
			end
		end
	end)

	Debris:AddItem(model, 180)
	model.AncestryChanged:Connect(function(_, parent)
		if not parent then
			carcasses[corpseId] = nil
		end
	end)

	return meta
end

function CorpseService.getMetaByModel(instance: Instance): CarcassMetadata?
	local current: Instance? = instance
	while current and current ~= Workspace do
		local cid = current:GetAttribute("CorpseId")
		if type(cid) == "string" and carcasses[cid] then
			return carcasses[cid]
		end
		current = current.Parent
	end
	return nil
end

function CorpseService.consumeMeta(corpseId: string): CarcassMetadata?
	local meta = carcasses[corpseId]
	if not meta then
		return nil
	end
	if meta.carrierPlayer then
		CorpseService.dropCarriedCorpse(meta.carrierPlayer)
	end
	carcasses[corpseId] = nil
	if meta.model.Parent then
		meta.model:Destroy()
	end
	return meta
end

local function findNearestCarcass(position: Vector3, maxDist: number): CarcassMetadata?
	local best: CarcassMetadata? = nil
	local bestDist = maxDist
	for _, meta in carcasses do
		local primary = meta.model.PrimaryPart
		if primary and primary.Parent and not meta.carrierPlayer then
			local d = (primary.Position - position).Magnitude
			if d <= bestDist then
				bestDist = d
				best = meta
			end
		end
	end
	return best
end

function CorpseService.init()
	local net = NetServer.init()

	net.CorpseInteract.OnServerEvent:Connect(function(player: Player, payload: any)
		if not NetServer.checkRateLimit(player, "CorpseInteract", 10) then
			return
		end
		if type(payload) ~= "table" then
			return
		end

		local root = getCharacterRoot(player)
		local profile = PlayerDataService.getProfile(player)
		if not root or not profile then
			return
		end

		local mode = payload.mode
		if mode == "DropOrThrow" then
			local throwDir = root.CFrame.LookVector * 36 + Vector3.new(0, 14, 0)
			CorpseService.dropCarriedCorpse(player, throwDir)
			return
		end

		if mode == "Pickup" then
			if playerCarriedCorpseId[player.UserId] then
				CorpseService.dropCarriedCorpse(
					player,
					root.CFrame.LookVector * 18 + Vector3.new(0, 8, 0)
				)
				return
			end

			local tier = EssenceCalculator.getTierInfo(profile.totalEssence)
			local budget = LimbBudget.evaluate(
				profile.equippedLoadout,
				profile.unlockedTechniques,
				0,
				tier.coordinationChannels,
				0
			)
			if not budget.canCarrySingleCorpse then
				net.CombatFeedback:FireClient(player, {
					kind = "Banner",
					text = "NO FREE LIMB OR TAIL! SHEATHE A SWORD TO CARRY BODIES.",
				})
				return
			end

			local target = findNearestCarcass(root.Position, 11)
			if not target or not target.model.PrimaryPart then
				return
			end

			local torso = target.model.PrimaryPart
			torso.CanCollide = false
			torso.Massless = true
			torso.CFrame = root.CFrame * CFrame.new(0, 1.4, 2.2)

			local weld = Instance.new("WeldConstraint")
			weld.Name = "CarrierWeld"
			weld.Part0 = root
			weld.Part1 = torso
			weld.Parent = torso

			target.carrierPlayer = player
			playerCarriedCorpseId[player.UserId] = target.corpseId
			player:SetAttribute("CarryingCorpse", true)
			return
		end

		if mode == "Consume" then
			local target = findNearestCarcass(root.Position, 11)
			if not target or target.consumingPlayer then
				return
			end

			target.consumingPlayer = player
			local startHp = (player.Character and player.Character:GetAttribute("HP") :: number?)
				or 100
			local startPos = root.Position

			net.CombatFeedback:FireClient(player, {
				kind = "ConsumeChannelStart",
				duration = Constants.COMBAT.CONSUME_CHANNEL_SEC,
				victimName = target.victimName,
			})

			task.delay(Constants.COMBAT.CONSUME_CHANNEL_SEC, function()
				if not carcasses[target.corpseId] then
					return
				end
				target.consumingPlayer = nil

				local currentRoot = getCharacterRoot(player)
				local currentProfile = PlayerDataService.getProfile(player)
				if not currentRoot or not currentProfile then
					return
				end

				local nowHp = (player.Character and player.Character:GetAttribute("HP") :: number?)
					or 0
				if
					nowHp <= 0
					or nowHp < startHp
					or (currentRoot.Position - startPos).Magnitude > 9
				then
					net.CombatFeedback:FireClient(player, {
						kind = "Banner",
						text = "ESSENCE CONSUMPTION INTERRUPTED!",
					})
					return
				end

				local consumed = CorpseService.consumeMeta(target.corpseId)
				if not consumed then
					return
				end

				local isPvp = consumed.victimUserId ~= nil
				local lastKillTs: number? = nil
				local nowEpoch = os.time()
				if isPvp and consumed.victimUserId then
					lastKillTs = PlayerDataService.getLastPvpKillTimestamp(
						player.UserId,
						consumed.victimUserId
					)
					PlayerDataService.recordPvpKillTimestamp(
						player.UserId,
						consumed.victimUserId,
						nowEpoch
					)
				end

				local result = EssenceCalculator.applyConsumption(
					currentProfile,
					consumed.essenceValue,
					consumed.primaryAspect,
					consumed.aspectYield,
					consumed.directTechniques,
					consumed.royalKingdomClaim,
					isPvp,
					lastKillTs,
					nowEpoch
				)

				PlayerDataService.syncToClient(player)

				local unlockText = if #result.newlyUnlockedTechniques > 0
					then ` | INHERITED: {table.concat(result.newlyUnlockedTechniques, ", ")}`
					else ""
				net.CombatFeedback:FireClient(player, {
					kind = "EssenceAbsorbed",
					essenceGained = result.essenceGained,
					aspect = consumed.primaryAspect,
					text = `+{result.essenceGained} ESSENCE ({consumed.primaryAspect}){unlockText}`,
				})
			end)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		CorpseService.dropCarriedCorpse(player)
	end)
end

return CorpseService
