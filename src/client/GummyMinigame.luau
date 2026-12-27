--!strict

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GummyCatalog = require(ReplicatedStorage.Shared.GummyCatalog)
local GummyCrafting = require(ReplicatedStorage.Shared.GummyCrafting)

export type MinigameController = {
	start: (
		flavorId: string,
		moldId: string,
		coatingId: string,
		precisionLevel: number,
		onComplete: (grades: { GummyCrafting.TimingGrade }) -> ()
	) -> (),
	showResult: (
		crafted: { GummyCrafting.GummyItem },
		newRecipes: { GummyCatalog.SecretRecipeDef },
		onCraftAgain: () -> ()
	) -> (),
	hide: () -> (),
	isOpen: () -> boolean,
}

local GummyMinigame = {}

local STAGES = {
	{ title = "STAGE 1 / 3: HEAT THE SYRUP!", speed = 1.65, verb = "POUR!" },
	{ title = "STAGE 2 / 3: WHISK THE MIX!", speed = 2.15, verb = "WHISK!" },
	{ title = "STAGE 3 / 3: CHILL & POP!", speed = 2.6, verb = "POP!" },
}

local GRADE_COLORS: { [GummyCrafting.TimingGrade]: Color3 } = {
	Perfect = Color3.fromRGB(255, 218, 66),
	Great = Color3.fromRGB(94, 240, 146),
	Good = Color3.fromRGB(84, 204, 255),
	Miss = Color3.fromRGB(255, 102, 122),
}

local function rgbToColor3(rgb: GummyCatalog.RGB): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

function GummyMinigame.create(parentGui: ScreenGui): MinigameController
	local overlay = Instance.new("Frame")
	overlay.Name = "MinigameOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(14, 8, 28)
	overlay.BackgroundTransparency = 0.42
	overlay.Visible = false
	overlay.ZIndex = 40
	overlay.Parent = parentGui

	-- Active Minigame Card
	local card = Instance.new("Frame")
	card.Name = "MinigameCard"
	card.Size = UDim2.fromOffset(520, 340)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.BackgroundColor3 = Color3.fromRGB(32, 20, 56)
	card.ZIndex = 41
	card.Parent = overlay

	local cardCorner = Instance.new("UICorner")
	cardCorner.CornerRadius = UDim.new(0, 22)
	cardCorner.Parent = card

	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = Color3.fromRGB(255, 102, 186)
	cardStroke.Thickness = 4
	cardStroke.Parent = card

	local recipeTag = Instance.new("TextLabel")
	recipeTag.Size = UDim2.new(1, -32, 0, 28)
	recipeTag.Position = UDim2.fromOffset(16, 16)
	recipeTag.BackgroundTransparency = 1
	recipeTag.Font = Enum.Font.GothamBold
	recipeTag.TextColor3 = Color3.fromRGB(165, 232, 255)
	recipeTag.TextSize = 15
	recipeTag.ZIndex = 42
	recipeTag.Parent = card

	local stageTitle = Instance.new("TextLabel")
	stageTitle.Size = UDim2.new(1, -32, 0, 42)
	stageTitle.Position = UDim2.fromOffset(16, 46)
	stageTitle.BackgroundTransparency = 1
	stageTitle.Font = Enum.Font.FredokaOne
	stageTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	stageTitle.TextScaled = true
	stageTitle.ZIndex = 42
	stageTitle.Parent = card

	-- Timing Meter Track
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -56, 0, 54)
	track.Position = UDim2.fromOffset(28, 114)
	track.BackgroundColor3 = Color3.fromRGB(20, 13, 38)
	track.ZIndex = 42
	track.Parent = card

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0, 14)
	trackCorner.Parent = track

	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = Color3.fromRGB(120, 96, 178)
	trackStroke.Thickness = 2
	trackStroke.Parent = track

	local goodZone = Instance.new("Frame")
	goodZone.AnchorPoint = Vector2.new(0.5, 0.5)
	goodZone.Position = UDim2.fromScale(0.5, 0.5)
	goodZone.Size = UDim2.fromScale(0.68, 0.84)
	goodZone.BackgroundColor3 = Color3.fromRGB(58, 128, 186)
	goodZone.BackgroundTransparency = 0.35
	goodZone.ZIndex = 43
	goodZone.Parent = track
	Instance.new("UICorner", goodZone).CornerRadius = UDim.new(0, 10)

	local greatZone = Instance.new("Frame")
	greatZone.AnchorPoint = Vector2.new(0.5, 0.5)
	greatZone.Position = UDim2.fromScale(0.5, 0.5)
	greatZone.Size = UDim2.fromScale(0.4, 0.88)
	greatZone.BackgroundColor3 = Color3.fromRGB(72, 212, 130)
	greatZone.BackgroundTransparency = 0.2
	greatZone.ZIndex = 44
	greatZone.Parent = track
	Instance.new("UICorner", greatZone).CornerRadius = UDim.new(0, 10)

	local perfectZone = Instance.new("Frame")
	perfectZone.AnchorPoint = Vector2.new(0.5, 0.5)
	perfectZone.Position = UDim2.fromScale(0.5, 0.5)
	perfectZone.Size = UDim2.fromScale(0.18, 0.94)
	perfectZone.BackgroundColor3 = Color3.fromRGB(255, 216, 68)
	perfectZone.ZIndex = 45
	perfectZone.Parent = track
	Instance.new("UICorner", perfectZone).CornerRadius = UDim.new(0, 8)

	local needle = Instance.new("Frame")
	needle.AnchorPoint = Vector2.new(0.5, 0.5)
	needle.Position = UDim2.fromScale(0.1, 0.5)
	needle.Size = UDim2.new(0, 12, 1, 14)
	needle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	needle.ZIndex = 47
	needle.Parent = track
	Instance.new("UICorner", needle).CornerRadius = UDim.new(0, 6)
	local needleStroke = Instance.new("UIStroke")
	needleStroke.Color = Color3.fromRGB(255, 76, 158)
	needleStroke.Thickness = 3
	needleStroke.Parent = needle

	local feedbackLbl = Instance.new("TextLabel")
	feedbackLbl.Size = UDim2.new(1, -32, 0, 38)
	feedbackLbl.Position = UDim2.fromOffset(16, 180)
	feedbackLbl.BackgroundTransparency = 1
	feedbackLbl.Font = Enum.Font.FredokaOne
	feedbackLbl.Text = "Hit the GOLDEN center for Mythic quality!"
	feedbackLbl.TextColor3 = Color3.fromRGB(255, 234, 135)
	feedbackLbl.TextSize = 22
	feedbackLbl.ZIndex = 42
	feedbackLbl.Parent = card

	local hitBtn = Instance.new("TextButton")
	hitBtn.Size = UDim2.new(1, -64, 0, 66)
	hitBtn.Position = UDim2.fromOffset(32, 232)
	hitBtn.BackgroundColor3 = Color3.fromRGB(255, 78, 162)
	hitBtn.Font = Enum.Font.FredokaOne
	hitBtn.Text = "TAP OR PRESS [SPACE]!"
	hitBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	hitBtn.TextSize = 28
	hitBtn.AutoButtonColor = true
	hitBtn.ZIndex = 43
	hitBtn.Parent = card
	Instance.new("UICorner", hitBtn).CornerRadius = UDim.new(0, 16)
	local hitStroke = Instance.new("UIStroke")
	hitStroke.Color = Color3.fromRGB(255, 212, 240)
	hitStroke.Thickness = 3
	hitStroke.Parent = hitBtn

	local cancelBtn = Instance.new("TextButton")
	cancelBtn.Size = UDim2.fromOffset(34, 34)
	cancelBtn.Position = UDim2.new(1, -44, 0, 10)
	cancelBtn.BackgroundColor3 = Color3.fromRGB(72, 46, 108)
	cancelBtn.Font = Enum.Font.FredokaOne
	cancelBtn.Text = "X"
	cancelBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	cancelBtn.TextSize = 18
	cancelBtn.ZIndex = 44
	cancelBtn.Parent = card
	Instance.new("UICorner", cancelBtn).CornerRadius = UDim.new(0, 10)

	-- Pop Result Reveal Card
	local resultCard = Instance.new("Frame")
	resultCard.Name = "ResultCard"
	resultCard.Size = UDim2.fromOffset(520, 370)
	resultCard.AnchorPoint = Vector2.new(0.5, 0.5)
	resultCard.Position = UDim2.fromScale(0.5, 0.5)
	resultCard.BackgroundColor3 = Color3.fromRGB(32, 20, 56)
	resultCard.Visible = false
	resultCard.ZIndex = 41
	resultCard.Parent = overlay
	Instance.new("UICorner", resultCard).CornerRadius = UDim.new(0, 22)
	local resultStroke = Instance.new("UIStroke")
	resultStroke.Color = Color3.fromRGB(255, 214, 72)
	resultStroke.Thickness = 4
	resultStroke.Parent = resultCard

	local resHeader = Instance.new("TextLabel")
	resHeader.Size = UDim2.new(1, -32, 0, 40)
	resHeader.Position = UDim2.fromOffset(16, 16)
	resHeader.BackgroundTransparency = 1
	resHeader.Font = Enum.Font.FredokaOne
	resHeader.Text = "FRESH GUMMY POPPED!"
	resHeader.TextColor3 = Color3.fromRGB(255, 224, 88)
	resHeader.TextScaled = true
	resHeader.ZIndex = 42
	resHeader.Parent = resultCard

	local resName = Instance.new("TextLabel")
	resName.Size = UDim2.new(1, -32, 0, 48)
	resName.Position = UDim2.fromOffset(16, 62)
	resName.BackgroundTransparency = 1
	resName.Font = Enum.Font.FredokaOne
	resName.TextColor3 = Color3.fromRGB(255, 255, 255)
	resName.TextScaled = true
	resName.ZIndex = 42
	resName.Parent = resultCard

	local resDetails = Instance.new("TextLabel")
	resDetails.Size = UDim2.new(1, -40, 0, 86)
	resDetails.Position = UDim2.fromOffset(20, 118)
	resDetails.BackgroundColor3 = Color3.fromRGB(22, 14, 42)
	resDetails.Font = Enum.Font.GothamBold
	resDetails.TextColor3 = Color3.fromRGB(235, 232, 255)
	resDetails.TextSize = 18
	resDetails.TextWrapped = true
	resDetails.ZIndex = 42
	resDetails.Parent = resultCard
	Instance.new("UICorner", resDetails).CornerRadius = UDim.new(0, 14)

	local resRecipeBanner = Instance.new("TextLabel")
	resRecipeBanner.Size = UDim2.new(1, -40, 0, 52)
	resRecipeBanner.Position = UDim2.fromOffset(20, 214)
	resRecipeBanner.BackgroundColor3 = Color3.fromRGB(88, 36, 132)
	resRecipeBanner.Font = Enum.Font.FredokaOne
	resRecipeBanner.TextColor3 = Color3.fromRGB(255, 230, 96)
	resRecipeBanner.TextScaled = true
	resRecipeBanner.Visible = false
	resRecipeBanner.ZIndex = 42
	resRecipeBanner.Parent = resultCard
	Instance.new("UICorner", resRecipeBanner).CornerRadius = UDim.new(0, 12)

	local againBtn = Instance.new("TextButton")
	againBtn.Size = UDim2.new(0.5, -28, 0, 56)
	againBtn.Position = UDim2.new(0, 20, 1, -74)
	againBtn.BackgroundColor3 = Color3.fromRGB(255, 78, 162)
	againBtn.Font = Enum.Font.FredokaOne
	againBtn.Text = "MAKE ANOTHER!"
	againBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	againBtn.TextSize = 22
	againBtn.ZIndex = 43
	againBtn.Parent = resultCard
	Instance.new("UICorner", againBtn).CornerRadius = UDim.new(0, 14)

	local closeResBtn = Instance.new("TextButton")
	closeResBtn.Size = UDim2.new(0.5, -28, 0, 56)
	closeResBtn.Position = UDim2.new(0.5, 8, 1, -74)
	closeResBtn.BackgroundColor3 = Color3.fromRGB(76, 62, 122)
	closeResBtn.Font = Enum.Font.FredokaOne
	closeResBtn.Text = "AWESOME!"
	closeResBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeResBtn.TextSize = 22
	closeResBtn.ZIndex = 43
	closeResBtn.Parent = resultCard
	Instance.new("UICorner", closeResBtn).CornerRadius = UDim.new(0, 14)

	-- Runtime state
	local active = false
	local stageIndex = 1
	local needlePos = 0.0
	local needleDir = 1
	local currentPrecision = 0
	local grades: { GummyCrafting.TimingGrade } = {}
	local completionCb: ((grades: { GummyCrafting.TimingGrade }) -> ())? = nil
	local craftAgainCb: (() -> ())? = nil
	local stepConn: RBXScriptConnection? = nil
	local inputConn: RBXScriptConnection? = nil

	local function stopLoop()
		active = false
		if stepConn then
			stepConn:Disconnect()
			stepConn = nil
		end
		if inputConn then
			inputConn:Disconnect()
			inputConn = nil
		end
	end

	local function hide()
		stopLoop()
		overlay.Visible = false
		card.Visible = false
		resultCard.Visible = false
	end

	local function triggerHit()
		if not active then
			return
		end
		local dist = math.abs(needlePos - 0.5)
		local grade = GummyCrafting.gradeFromAccuracy(dist, currentPrecision)
		table.insert(grades, grade)

		local gCol = GRADE_COLORS[grade]
		feedbackLbl.Text = if grade == "Perfect"
			then "PERFECT!! MAXIMUM SHINE!"
			elseif grade == "Great" then "GREAT! SUPER JUICY!"
			elseif grade == "Good" then "GOOD! NICE CHEW!"
			else "OOPS! SLIGHTLY LUMPY!"
		feedbackLbl.TextColor3 = gCol

		-- Pop scale tween on card
		card.Size = UDim2.fromOffset(536, 350)
		TweenService
			:Create(card, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = UDim2.fromOffset(520, 340),
			})
			:Play()

		if stageIndex >= #STAGES then
			local cb = completionCb
			local finalGrades = table.clone(grades)
			stopLoop()
			card.Visible = false
			if cb then
				cb(finalGrades)
			end
		else
			stageIndex += 1
			local st = STAGES[stageIndex]
			stageTitle.Text = st.title
			hitBtn.Text = `{st.verb} (TAP / SPACE)`
		end
	end

	hitBtn.Activated:Connect(function()
		triggerHit()
	end)
	cancelBtn.Activated:Connect(function()
		hide()
	end)
	closeResBtn.Activated:Connect(function()
		hide()
	end)
	againBtn.Activated:Connect(function()
		local cb = craftAgainCb
		hide()
		if cb then
			cb()
		end
	end)

	local function start(
		flavorId: string,
		moldId: string,
		coatingId: string,
		precisionLevel: number,
		onComplete: (grades: { GummyCrafting.TimingGrade }) -> ()
	)
		stopLoop()
		currentPrecision = precisionLevel
		completionCb = onComplete
		grades = {}
		stageIndex = 1
		needlePos = 0.08
		needleDir = 1
		active = true

		local flavor = GummyCatalog.getFlavor(flavorId) or GummyCatalog.FLAVORS[1]
		local mold = GummyCatalog.getMold(moldId) or GummyCatalog.MOLDS[1]
		local coating = GummyCatalog.getCoating(coatingId) or GummyCatalog.COATINGS[1]

		cardStroke.Color = rgbToColor3(flavor.color)
		recipeTag.Text = `{flavor.name}  +  {mold.name}  +  {coating.name}`
		stageTitle.Text = STAGES[1].title
		hitBtn.Text = `{STAGES[1].verb} (TAP / SPACE)`
		feedbackLbl.Text = "Hit the GOLDEN center for Mythic quality!"
		feedbackLbl.TextColor3 = Color3.fromRGB(255, 234, 135)

		-- Scale sweet spot zones visually with PrecisionMixer upgrade
		local bonus = math.clamp(precisionLevel, 0, 6) * 0.03
		perfectZone.Size = UDim2.fromScale(math.min(0.4, 0.18 + bonus), 0.94)
		greatZone.Size = UDim2.fromScale(math.min(0.62, 0.4 + bonus), 0.88)

		overlay.Visible = true
		resultCard.Visible = false
		card.Visible = true

		stepConn = RunService.RenderStepped:Connect(function(dt: number)
			if not active then
				return
			end
			local speed = STAGES[stageIndex].speed
			needlePos += needleDir * speed * dt
			if needlePos >= 0.97 then
				needlePos = 0.97
				needleDir = -1
			elseif needlePos <= 0.03 then
				needlePos = 0.03
				needleDir = 1
			end
			needle.Position = UDim2.fromScale(needlePos, 0.5)
		end)

		inputConn = UserInputService.InputBegan:Connect(
			function(input: InputObject, gameProcessed: boolean)
				if gameProcessed or not active then
					return
				end
				if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
					triggerHit()
				end
			end
		)
	end

	local function showResult(
		crafted: { GummyCrafting.GummyItem },
		newRecipes: { GummyCatalog.SecretRecipeDef },
		onCraftAgain: () -> ()
	)
		craftAgainCb = onCraftAgain
		if #crafted == 0 then
			hide()
			return
		end

		-- Showcase the highest-value gummy from the batch
		local best = crafted[1]
		local totalValue = 0
		for _, item in crafted do
			totalValue += item.value
			if item.value > best.value then
				best = item
			end
		end

		local rarity = GummyCatalog.getRarity(best.rarityId) or GummyCatalog.RARITIES[1]
		local rarityColor = rgbToColor3(rarity.color)
		resultStroke.Color = rarityColor

		resHeader.Text = if #crafted > 1
			then `BATCH POPPED! ({#crafted} GUMMIES — {totalValue} COINS TOTAL)`
			else `{string.upper(rarity.name)} GUMMY POPPED!`
		resHeader.TextColor3 = rarityColor

		resName.Text = best.displayName
		local mutName = "None"
		if best.mutationId then
			local m = GummyCatalog.getMutation(best.mutationId)
			if m then
				mutName = m.name
			end
		end
		resDetails.Text =
			`Rarity: {rarity.name}   |   Size: {best.sizeLabel} ({best.weightGrams}g)\nMutation: {mutName}   |   Value: {best.value} Coins\nCheck the conveyor belt behind you to watch them bounce!`

		if #newRecipes > 0 then
			local r = newRecipes[1]
			resRecipeBanner.Visible = true
			resRecipeBanner.Text =
				`NEW SECRET RECIPE: {r.name}! (+{r.discoveryRewardCoins} Coins & +{r.discoveryRewardStars} Stars!)`
		else
			resRecipeBanner.Visible = false
		end

		overlay.Visible = true
		card.Visible = false
		resultCard.Visible = true
		resultCard.Size = UDim2.fromOffset(420, 300)
		TweenService
			:Create(
				resultCard,
				TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{
					Size = UDim2.fromOffset(520, 370),
				}
			)
			:Play()
	end

	return {
		start = start,
		showResult = showResult,
		hide = hide,
		isOpen = function(): boolean
			return overlay.Visible
		end,
	}
end

return GummyMinigame
