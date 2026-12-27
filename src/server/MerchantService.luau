--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Constants = require(ReplicatedStorage.Shared.Constants)
local EssenceCalculator = require(ReplicatedStorage.Shared.EssenceCalculator)
local MerchantEconomy = require(ReplicatedStorage.Shared.MerchantEconomy)
local TerminalDialogue = require(ReplicatedStorage.Shared.TerminalDialogue)
local Types = require(ReplicatedStorage.Shared.Types)
local CorpseService = require(script.Parent.CorpseService)
local NetServer = require(script.Parent.NetServer)
local PeaceDirectorService = require(script.Parent.PeaceDirectorService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local WorldBuilderService = require(script.Parent.WorldBuilderService)

local MerchantService = {}

local function findNearestPlayer(pos: Vector3, maxDist: number): Player?
	local best: Player? = nil
	local bestDist = maxDist
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local d = (root.Position - pos).Magnitude
			if d <= bestDist then
				bestDist = d
				best = plr
			end
		end
	end
	return best
end

local function isPlayerNearAnyTerminal(player: Player, maxDist: number): (boolean, boolean)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false, false
	end

	for _, term in CollectionService:GetTagged(Constants.TAGS.TradingTerminal) do
		if term:IsA("BasePart") and (term.Position - root.Position).Magnitude <= maxDist then
			return true, false
		end
	end
	for _, admin in CollectionService:GetTagged(Constants.TAGS.AdminTerminal) do
		if admin:IsA("BasePart") and (admin.Position - root.Position).Magnitude <= maxDist then
			return true, true
		end
	end
	return false, false
end

local function processConveyorIntake(sensorPart: BasePart)
	local net = NetServer.init()
	local director = PeaceDirectorService.getState()
	local now = Workspace:GetServerTimeNow()

	local parts = Workspace:GetPartsInPart(sensorPart)
	for _, part in parts do
		-- 1. Check if part belongs to a MonkeyCarcass
		local carcassMeta = CorpseService.getMetaByModel(part)
		if carcassMeta then
			local depositor = carcassMeta.carrierPlayer
				or findNearestPlayer(sensorPart.Position, 38)
			local consumed = CorpseService.consumeMeta(carcassMeta.corpseId)
			if consumed and depositor then
				local profile = PlayerDataService.getProfile(depositor)
				if profile then
					local isBounty = (
						consumed.victimUserId ~= nil
						and director.bountyTargetId == tostring(consumed.victimUserId)
					)
					local offeringKind: Types.OfferingKind = if consumed.royalKingdomClaim
						then "RoyalCarcass"
						elseif consumed.corpseCreditValue >= 2 then "EliteCarcass"
						else "MonkeyCarcass"

					local receipt = MerchantEconomy.evaluateOffering(
						offeringKind,
						director.epoch,
						consumed.corpseCreditValue,
						isBounty
					)
					MerchantEconomy.recordDelivery(director, profile, receipt, now)
					PlayerDataService.syncToClient(depositor)

					net.CombatFeedback:FireClient(depositor, {
						kind = "TerminalReceipt",
						accepted = receipt.accepted,
						text = receipt.terminalMessage,
					})
				end
			end
		else
			-- 2. Check if part is a loose Offering (Fruit, Stone, Wooden Sculpture, or Banana Bunch!)
			local offeringAttr = part:GetAttribute("OfferingKind")
			if type(offeringAttr) == "string" and not part:GetAttribute("ProcessedCooldown") then
				part:SetAttribute("ProcessedCooldown", true)
				local depositor = findNearestPlayer(sensorPart.Position, 35)
				local bananaVal = (part:GetAttribute("BananaValue") :: number?) or 1
				local receipt = MerchantEconomy.evaluateOffering(
					offeringAttr :: Types.OfferingKind,
					director.epoch,
					bananaVal,
					false
				)

				if receipt.accepted then
					if depositor then
						local profile = PlayerDataService.getProfile(depositor)
						if profile then
							MerchantEconomy.recordDelivery(director, profile, receipt, now)
							PlayerDataService.syncToClient(depositor)
							net.CombatFeedback:FireClient(depositor, {
								kind = "TerminalReceipt",
								accepted = true,
								text = receipt.terminalMessage,
							})
						end
					end
					-- Respawn banana bunch after 16 seconds
					local originPos = part.Position
					part:Destroy()
					if offeringAttr == "BananaBunch" then
						task.delay(16, function()
							if director.epoch == "BananaWars" then
								local bunch = Instance.new("Part")
								bunch.Name = "GoldenBananaBunch"
								bunch.Size = Vector3.new(2.2, 2.6, 2.2)
								bunch.Position = originPos + Vector3.new(0, 6, 8)
								bunch.Color = Color3.fromRGB(255, 218, 52)
								bunch.Material = Enum.Material.SmoothPlastic
								bunch.Parent = Workspace
								bunch:SetAttribute("OfferingKind", "BananaBunch")
								bunch:SetAttribute("BananaValue", 3)
							end
						end)
					end
				else
					-- Reject offering physically back out of the chute!
					part.AssemblyLinearVelocity = Vector3.new(math.random(-10, 10), 26, 28)
					if receipt.triggersCultPanic then
						PeaceDirectorService.triggerCultPanic()
					end
					if depositor then
						net.CombatFeedback:FireClient(depositor, {
							kind = "TerminalReceipt",
							accepted = false,
							text = receipt.terminalMessage,
						})
					end
					task.delay(2.0, function()
						if part.Parent then
							part:SetAttribute("ProcessedCooldown", nil)
						end
					end)
				end
			end
		end
	end
end

function MerchantService.init()
	local net = NetServer.init()

	-- ProximityPrompt interactions (Terminals, Chalkboards, Offering toss)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		local host = prompt.Parent
		if not host or not host:IsA("BasePart") then
			return
		end

		local profile = PlayerDataService.getProfile(player)
		if not profile then
			return
		end

		-- 1. Non-lethal Literacy Chalkboard study (Ash's Philosophy route!)
		if CollectionService:HasTag(host, Constants.TAGS.LiteracyChalkboard) then
			if not NetServer.checkRateLimit(player, "StudyChalkboard", 2) then
				return
			end
			local newTier, unlocked = EssenceCalculator.applyNonLethalStudy(profile, 12)
			PlayerDataService.syncToClient(player)

			local msg = `+12 PHILOSOPHY (LITERACY TIER {newTier}/2)`
			if #unlocked > 0 then
				msg ..= ` | UNLOCKED: {table.concat(unlocked, ", ")}`
			end
			net.CombatFeedback:FireClient(player, {
				kind = "Banner",
				text = msg,
			})
			return
		end

		-- 2. Toss loose offering onto nearest Receiving Conveyor
		local offeringKind = host:GetAttribute("OfferingKind")
		if type(offeringKind) == "string" then
			local nearestBelt: BasePart? = nil
			local bestD = 85
			for _, belt in CollectionService:GetTagged(Constants.TAGS.ReceivingConveyor) do
				if belt:IsA("BasePart") then
					local d = (belt.Position - host.Position).Magnitude
					if d < bestD then
						bestD = d
						nearestBelt = belt
					end
				end
			end
			if nearestBelt then
				host.CFrame = nearestBelt.CFrame * CFrame.new(0, 2.6, 5)
			end
			return
		end

		-- 3. Open Trading or Master Admin Terminal UI on client
		if
			CollectionService:HasTag(host, Constants.TAGS.TradingTerminal)
			or CollectionService:HasTag(host, Constants.TAGS.AdminTerminal)
		then
			local isAdmin = CollectionService:HasTag(host, Constants.TAGS.AdminTerminal)
			net.CombatFeedback:FireClient(player, {
				kind = "OpenTerminalUI",
				isAdminConsole = isAdmin,
				epoch = PeaceDirectorService.getState().epoch,
				swordOfKingsAvailable = PeaceDirectorService.getState().swordOfKingsAvailableInShop,
			})
		end
	end)

	-- RemoteFunction for Terminal Purchases, Ash Dialogue Interrogation, and GROW BANANAS Override
	net.TerminalRequest.OnServerInvoke = function(player: Player, payload: any): any
		if not NetServer.checkRateLimit(player, "TerminalRequest", 8) then
			return { ok = false, message = "RATE_LIMITED" }
		end
		if type(payload) ~= "table" or type(payload.cmd) ~= "string" then
			return { ok = false, message = "INVALID_REQUEST" }
		end

		local nearTerm, isNearAdmin = isPlayerNearAnyTerminal(player, 22)
		if not nearTerm then
			return { ok = false, message = "TOO_FAR_FROM_TERMINAL" }
		end

		local profile = PlayerDataService.getProfile(player)
		if not profile then
			return { ok = false, message = "PROFILE_NOT_LOADED" }
		end

		local director = PeaceDirectorService.getState()
		local cmd = payload.cmd

		if cmd == "Buy" and type(payload.itemId) == "string" then
			local res = MerchantEconomy.purchaseItem(
				director,
				profile,
				tostring(player.UserId),
				payload.itemId
			)
			if res.ok then
				-- Auto-equip newly purchased weapon into first empty compatible limb slot!
				local wDef = Constants.WEAPONS[payload.itemId]
				if wDef then
					for _, allowedSlot in wDef.allowedSlots do
						if (profile.equippedLoadout :: any)[allowedSlot] == nil then
							(profile.equippedLoadout :: any)[allowedSlot] = payload.itemId
							break
						end
					end
				end
				PlayerDataService.syncToClient(player)

				if res.shatteredPeaceTreaties then
					PeaceDirectorService.broadcastWorldState(
						`{string.upper(player.DisplayName)} PURCHASED THE SWORD OF KINGS! ALL PEACE TREATIES HAVE COLLAPSED!`
					)
				elseif res.triggeredGrandAllianceSiege then
					PeaceDirectorService.broadcastWorldState(
						`{string.upper(player.DisplayName)} CLAIMED THE MONKEY KING'S SWORD (1,000 MONKEYS)! ALL KINGDOMS UNITE!`
					)
				end
			end
			return {
				ok = res.ok,
				message = res.reason,
				itemId = res.itemId,
			}
		elseif cmd == "QueryDialogue" and type(payload.stepId) == "string" then
			local ok, exchange =
				TerminalDialogue.queryTerminal(payload.stepId, profile.literacyTier)
			if not ok or not exchange then
				return {
					ok = false,
					message = "LITERACY TIER 2 REQUIRED TO ENTER TEXT COMMANDS. STUDY ASH'S CHALKBOARDS.",
				}
			end
			if exchange.unlocksWarehouseAccess then
				WorldBuilderService.unlockSublevel4()
				PeaceDirectorService.broadcastWorldState(
					"SUBLEVEL 4 BLAST DOORS UNLOCKED: 11 YEARS OF UNSHIPPED FROZEN PRODUCT EXPOSED!"
				)
			end
			return {
				ok = true,
				query = exchange.query,
				message = exchange.response,
				unlockedWarehouse = exchange.unlocksWarehouseAccess,
			}
		elseif cmd == "AdminOverride" then
			if not isNearAdmin then
				return {
					ok = false,
					message = "ACCESS DENIED: MUST USE MASTER ADMIN CONSOLE IN SUBLEVEL 4 WAREHOUSE.",
				}
			end
			local ok, msg = MerchantEconomy.activateBananaDirective(director, profile.literacyTier)
			if ok then
				WorldBuilderService.spawnBananaGroves()
				PeaceDirectorService.broadcastWorldState(
					`ADMINISTRATOR {string.upper(player.DisplayName)} & ASH OVERRODE FARMER-7: "GROW BANANAS!" THE BANANA WARS BEGIN!`
				)
			end
			return {
				ok = ok,
				message = msg,
			}
		end

		return { ok = false, message = "UNKNOWN_COMMAND" }
	end

	-- 8 Hz Receiving Conveyor intake scan
	task.spawn(function()
		local sensors: { BasePart } = {}
		for _, desc in Workspace:GetDescendants() do
			if desc:IsA("BasePart") and desc:GetAttribute("IsIntakeSensor") == true then
				table.insert(sensors, desc)
			end
		end
		while true do
			task.wait(0.125)
			for _, sensor in sensors do
				if sensor.Parent then
					processConveyorIntake(sensor)
				end
			end
		end
	end)
end

return MerchantService
