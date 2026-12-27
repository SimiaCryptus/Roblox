--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Constants = require(ReplicatedStorage.Shared.Constants)
local TerminalDialogue = require(ReplicatedStorage.Shared.TerminalDialogue)
local NetClient = require(script.Parent.NetClient)

local TerminalUIController = {}

local localPlayer = Players.LocalPlayer

local CATALOG_ORDER = {
	"ShortSword",
	"Spear",
	"Shield",
	"LongSword",
	"CeremonialCrown",
	"ReinforcedArmor",
	"BalancedDuelingSword",
	"CurvedHookBlades",
	"SiegeEquipmentKit",
	"SwordOfKings",
	"MonkeyKingsSword",
	"IndustrialBananaPeeler",
}

function TerminalUIController.init()
	local remotes = NetClient.init()
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local gui = Instance.new("ScreenGui")
	gui.Name = "Farmer7TerminalGui"
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	local window = Instance.new("Frame")
	window.Size = UDim2.fromOffset(650, 440)
	window.Position = UDim2.new(0.5, -325, 0.5, -220)
	window.BackgroundColor3 = Color3.fromRGB(12, 18, 14)
	window.BorderSizePixel = 2
	window.BorderColor3 = Color3.fromRGB(235, 182, 58)
	window.Visible = false
	window.Parent = gui

	local headerLbl = Instance.new("TextLabel")
	headerLbl.Size = UDim2.new(1, -90, 0, 34)
	headerLbl.Position = UDim2.fromOffset(12, 6)
	headerLbl.BackgroundTransparency = 1
	headerLbl.Font = Enum.Font.RobotoMono
	headerLbl.TextColor3 = Color3.fromRGB(255, 198, 68)
	headerLbl.TextScaled = true
	headerLbl.TextXAlignment = Enum.TextXAlignment.Left
	headerLbl.Parent = window

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(68, 28)
	closeBtn.Position = UDim2.new(1, -78, 0, 9)
	closeBtn.BackgroundColor3 = Color3.fromRGB(115, 42, 38)
	closeBtn.Font = Enum.Font.RobotoMono
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.TextScaled = true
	closeBtn.Text = "[ESC] X"
	closeBtn.Parent = window

	local statusLog = Instance.new("TextLabel")
	statusLog.Size = UDim2.new(1, -24, 0, 44)
	statusLog.Position = UDim2.fromOffset(12, 42)
	statusLog.BackgroundColor3 = Color3.fromRGB(18, 28, 20)
	statusLog.BorderSizePixel = 1
	statusLog.BorderColor3 = Color3.fromRGB(62, 92, 68)
	statusLog.Font = Enum.Font.RobotoMono
	statusLog.TextColor3 = Color3.fromRGB(145, 245, 165)
	statusLog.TextScaled = true
	statusLog.Text = "READY. DEPOSIT CARCASSES ON CONVEYOR BELT FOR CREDIT."
	statusLog.Parent = window

	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Size = UDim2.new(0.60, -16, 1, -102)
	listScroll.Position = UDim2.fromOffset(12, 94)
	listScroll.BackgroundColor3 = Color3.fromRGB(16, 22, 18)
	listScroll.BorderSizePixel = 1
	listScroll.BorderColor3 = Color3.fromRGB(65, 85, 68)
	listScroll.ScrollBarThickness = 6
	listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listScroll.CanvasSize = UDim2.new()
	listScroll.Parent = window

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 6)
	listLayout.Parent = listScroll

	-- Right Column: Ash's Philosopher Interrogation & Master Admin Override
	local queryPanel = Instance.new("Frame")
	queryPanel.Size = UDim2.new(0.40, -12, 1, -102)
	queryPanel.Position = UDim2.new(0.60, 0, 0, 94)
	queryPanel.BackgroundColor3 = Color3.fromRGB(16, 22, 18)
	queryPanel.BorderSizePixel = 1
	queryPanel.BorderColor3 = Color3.fromRGB(65, 85, 68)
	queryPanel.Parent = window

	local queryLayout = Instance.new("UIListLayout")
	queryLayout.Padding = UDim.new(0, 6)
	queryLayout.Parent = queryPanel

	local isAdminSession = false

	local function rebuildTerminalContents()
		for _, child in listScroll:GetChildren() do
			if not child:IsA("UIListLayout") then
				child:Destroy()
			end
		end
		for _, child in queryPanel:GetChildren() do
			if not child:IsA("UIListLayout") then
				child:Destroy()
			end
		end

		local prof = NetClient.getProfile()
		local ws = NetClient.getWorldState()
		local lit = prof.literacyTier
		local isBananaEra = (ws.epoch == "BananaWars")

		headerLbl.Text = TerminalDialogue.getHeaderBanner(ws.epoch, lit)

		for _, itemId in CATALOG_ORDER do
			local wDef = Constants.WEAPONS[itemId]
			local gDef = Constants.GEAR[itemId]
			local showItem = true
			if wDef and wDef.category == "BananaEra" and not isBananaEra then
				showItem = false
			end

			if showItem and (wDef or gDef) then
				local row = Instance.new("TextButton")
				row.Size = UDim2.new(1, -10, 0, 46)
				row.BackgroundColor3 = if itemId == "SwordOfKings"
					then Color3.fromRGB(68, 54, 18)
					elseif itemId == "IndustrialBananaPeeler" then Color3.fromRGB(62, 58, 18)
					else Color3.fromRGB(24, 34, 28)
				row.BorderSizePixel = 1
				row.BorderColor3 = Color3.fromRGB(88, 115, 92)
				row.Font = Enum.Font.RobotoMono
				row.TextColor3 = Color3.fromRGB(235, 242, 225)
				row.TextScaled = true
				row.Parent = listScroll

				local rawName = if wDef then wDef.displayName else (gDef :: any).displayName
				local picto = if wDef then wDef.pictogramLabel else (gDef :: any).pictogramLabel
				local priceM = if wDef then wDef.priceMonkeys else (gDef :: any).priceMonkeys
				local priceB = if wDef then wDef.priceBananas else (gDef :: any).priceBananas
				local rawDesc = if wDef then wDef.description else (gDef :: any).description

				local priceTag = if isBananaEra then `{priceB}🍌` else `{priceM}🐒`
				if itemId == "SwordOfKings" and not ws.swordOfKingsAvailable then
					priceTag = "OUT OF STOCK (1/1)"
				end

				if lit == 0 then
					row.Text =
						`{picto} [{priceTag}]\n{TerminalDialogue.garbleForLiteracy(rawDesc, 0)}`
				elseif lit == 1 then
					row.Text =
						`{string.upper(rawName)} [{priceTag}]\n{TerminalDialogue.garbleForLiteracy(
							rawDesc,
							1
						)}`
				else
					row.Text = `{string.upper(rawName)} — COST: {priceTag}\n{rawDesc}`
				end

				row.Activated:Connect(function()
					local resp = remotes.TerminalRequest:InvokeServer({
						cmd = "Buy",
						itemId = itemId,
					})
					if type(resp) == "table" then
						statusLog.Text = `TRANSACTION: {resp.message}`
						statusLog.TextColor3 = if resp.ok
							then Color3.fromRGB(130, 255, 160)
							else Color3.fromRGB(255, 110, 95)
						rebuildTerminalContents()
					end
				end)
			end
		end

		-- Right panel: Literacy interrogation & Sublevel 4 Admin Override
		local qTitle = Instance.new("TextLabel")
		qTitle.Size = UDim2.new(1, -6, 0, 36)
		qTitle.BackgroundTransparency = 1
		qTitle.Font = Enum.Font.RobotoMono
		qTitle.TextScaled = true
		qTitle.TextColor3 = Color3.fromRGB(255, 205, 95)
		qTitle.Text = if lit >= 2
			then "COMMAND PROMPT (LITERATE)"
			else `LOCKED: LITERACY T{lit}/2\n(STUDY ENCLAVE CHALKBOARDS)`
		qTitle.Parent = queryPanel

		for _, step in TerminalDialogue.INTERROGATION_STEPS do
			if not step.unlocksAdminPrompt then
				local qBtn = Instance.new("TextButton")
				qBtn.Size = UDim2.new(1, -8, 0, 46)
				qBtn.BackgroundColor3 = if lit >= 2
					then Color3.fromRGB(30, 48, 38)
					else Color3.fromRGB(32, 32, 34)
				qBtn.Font = Enum.Font.RobotoMono
				qBtn.TextColor3 = Color3.fromRGB(220, 245, 225)
				qBtn.TextScaled = true
				qBtn.Text = if lit >= 2
					then `> {step.query}`
					else TerminalDialogue.garbleForLiteracy(step.query, lit)
				qBtn.Parent = queryPanel

				qBtn.Activated:Connect(function()
					local resp = remotes.TerminalRequest:InvokeServer({
						cmd = "QueryDialogue",
						stepId = step.id,
					})
					if type(resp) == "table" then
						statusLog.Text = tostring(resp.message)
						statusLog.TextColor3 = if resp.ok
							then Color3.fromRGB(145, 250, 185)
							else Color3.fromRGB(255, 120, 100)
					end
				end)
			end
		end

		if isAdminSession then
			local bananaBtn = Instance.new("TextButton")
			bananaBtn.Size = UDim2.new(1, -8, 0, 62)
			bananaBtn.BackgroundColor3 = Color3.fromRGB(175, 142, 28)
			bananaBtn.Font = Enum.Font.RobotoMono
			bananaBtn.TextColor3 = Color3.fromRGB(15, 18, 12)
			bananaBtn.TextScaled = true
			bananaBtn.Text = "🍌 ADMIN OVERRIDE:\nNEW OBJECTIVE: GROW BANANAS"
			bananaBtn.Parent = queryPanel

			bananaBtn.Activated:Connect(function()
				local resp = remotes.TerminalRequest:InvokeServer({
					cmd = "AdminOverride",
				})
				if type(resp) == "table" then
					statusLog.Text = tostring(resp.message)
					rebuildTerminalContents()
				end
			end)
		end
	end

	closeBtn.Activated:Connect(function()
		window.Visible = false
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, _gp: boolean)
		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Tab then
			if window.Visible then
				window.Visible = false
			end
		end
	end)

	remotes.CombatFeedback.OnClientEvent:Connect(function(payload: any)
		if type(payload) == "table" and payload.kind == "OpenTerminalUI" then
			isAdminSession = (payload.isAdminConsole == true)
			window.Visible = true
			rebuildTerminalContents()
		end
	end)

	NetClient.onProfileUpdated(function()
		if window.Visible then
			rebuildTerminalContents()
		end
	end)
end

return TerminalUIController
