--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local NetProtocol = require(ReplicatedStorage.Shared.NetProtocol)
local ClassStats = require(ReplicatedStorage.Shared.obby.ClassStats)
local MirrorDebuffs = require(ReplicatedStorage.Shared.obby.MirrorDebuffs)
local CourseCatalog = require(ReplicatedStorage.Shared.obby.CourseCatalog)

type Color = Types.Color
type EffectiveObbyLoadout = Types.EffectiveObbyLoadout
type ServerStateSnapshot = NetProtocol.ServerStateSnapshot
type RaceUpdatePayload = NetProtocol.RaceUpdatePayload

local ObbyHud = {}

local function addCorner(inst: GuiObject, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
end

function ObbyHud.new(parentGui: ScreenGui, onSelectCourse: (courseId: string) -> ())
	-- 1. Attacker Obby Draft Overlay
	local draftModal = Instance.new("Frame")
	draftModal.Name = "ObbyDraftModal"
	draftModal.Size = UDim2.fromOffset(620, 330)
	draftModal.AnchorPoint = Vector2.new(0.5, 0.5)
	draftModal.Position = UDim2.fromScale(0.5, 0.5)
	draftModal.BackgroundColor3 = Color3.fromRGB(20, 24, 38)
	draftModal.Visible = false
	draftModal.Parent = parentGui
	addCorner(draftModal, 14)

	local draftStroke = Instance.new("UIStroke")
	draftStroke.Color = Color3.fromRGB(255, 184, 76)
	draftStroke.Thickness = 2
	draftStroke.Parent = draftModal

	local draftTitle = Instance.new("TextLabel")
	draftTitle.Size = UDim2.new(1, -32, 0, 32)
	draftTitle.Position = UDim2.fromOffset(16, 14)
	draftTitle.BackgroundTransparency = 1
	draftTitle.Font = Enum.Font.GothamBlack
	draftTitle.TextSize = 21
	draftTitle.TextColor3 = Color3.fromRGB(255, 214, 112)
	draftTitle.Text = "CAPTURE DUEL!"
	draftTitle.Parent = draftModal

	local mirrorBanner = Instance.new("TextLabel")
	mirrorBanner.Size = UDim2.new(1, -32, 0, 36)
	mirrorBanner.Position = UDim2.fromOffset(16, 50)
	mirrorBanner.BackgroundColor3 = Color3.fromRGB(82, 34, 68)
	mirrorBanner.Font = Enum.Font.GothamBold
	mirrorBanner.TextSize = 13
	mirrorBanner.TextColor3 = Color3.fromRGB(255, 188, 236)
	mirrorBanner.Text = ""
	mirrorBanner.Parent = draftModal
	addCorner(mirrorBanner, 8)

	local draftPrompt = Instance.new("TextLabel")
	draftPrompt.Size = UDim2.new(1, -32, 0, 22)
	draftPrompt.Position = UDim2.fromOffset(16, 94)
	draftPrompt.BackgroundTransparency = 1
	draftPrompt.Font = Enum.Font.GothamBold
	draftPrompt.TextSize = 14
	draftPrompt.TextColor3 = Color3.fromRGB(192, 212, 242)
	draftPrompt.Parent = draftModal

	local draftCardsFrame = Instance.new("Frame")
	draftCardsFrame.Size = UDim2.new(1, -32, 0, 188)
	draftCardsFrame.Position = UDim2.fromOffset(16, 124)
	draftCardsFrame.BackgroundTransparency = 1
	draftCardsFrame.Parent = draftModal

	-- 2. Live Dual-Lane Race Top HUD
	local raceBar = Instance.new("Frame")
	raceBar.Name = "ObbyRaceHud"
	raceBar.Size = UDim2.fromOffset(620, 112)
	raceBar.AnchorPoint = Vector2.new(0.5, 0)
	raceBar.Position = UDim2.new(0.5, 0, 0, 14)
	raceBar.BackgroundColor3 = Color3.fromRGB(18, 22, 34)
	raceBar.BackgroundTransparency = 0.1
	raceBar.Visible = false
	raceBar.Parent = parentGui
	addCorner(raceBar, 12)

	local courseHeader = Instance.new("TextLabel")
	courseHeader.Size = UDim2.new(1, -24, 0, 24)
	courseHeader.Position = UDim2.fromOffset(12, 6)
	courseHeader.BackgroundTransparency = 1
	courseHeader.Font = Enum.Font.GothamBlack
	courseHeader.TextSize = 15
	courseHeader.TextColor3 = Color3.fromRGB(255, 222, 122)
	courseHeader.Text = "OBBY DUEL"
	courseHeader.Parent = raceBar

	local function buildProgressRow(yPos: number, labelText: string, barColor: Color3)
		local rowLbl = Instance.new("TextLabel")
		rowLbl.Size = UDim2.fromOffset(135, 18)
		rowLbl.Position = UDim2.fromOffset(12, yPos)
		rowLbl.BackgroundTransparency = 1
		rowLbl.Font = Enum.Font.GothamBold
		rowLbl.TextSize = 12
		rowLbl.TextColor3 = Color3.fromRGB(230, 236, 248)
		rowLbl.TextXAlignment = Enum.TextXAlignment.Left
		rowLbl.Text = labelText
		rowLbl.Parent = raceBar

		local track = Instance.new("Frame")
		track.Size = UDim2.fromOffset(456, 14)
		track.Position = UDim2.fromOffset(150, yPos + 2)
		track.BackgroundColor3 = Color3.fromRGB(38, 46, 66)
		track.Parent = raceBar
		addCorner(track, 7)

		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0.02, 1)
		fill.BackgroundColor3 = barColor
		fill.Parent = track
		addCorner(fill, 7)

		return rowLbl, fill
	end

	local atkLabel, atkFill = buildProgressRow(34, "Attacker", Color3.fromRGB(92, 228, 152))
	local defLabel, defFill = buildProgressRow(58, "Defender", Color3.fromRGB(108, 182, 255))

	local passiveFooter = Instance.new("TextLabel")
	passiveFooter.Size = UDim2.new(1, -24, 0, 22)
	passiveFooter.Position = UDim2.fromOffset(12, 84)
	passiveFooter.BackgroundTransparency = 1
	passiveFooter.Font = Enum.Font.GothamMedium
	passiveFooter.TextSize = 12
	passiveFooter.TextColor3 = Color3.fromRGB(184, 234, 206)
	passiveFooter.TextXAlignment = Enum.TextXAlignment.Left
	passiveFooter.Text = ""
	passiveFooter.Parent = raceBar

	-- Big Center Countdown Splash
	local countdownSplash = Instance.new("TextLabel")
	countdownSplash.Name = "RaceCountdownSplash"
	countdownSplash.Size = UDim2.fromOffset(360, 110)
	countdownSplash.AnchorPoint = Vector2.new(0.5, 0.5)
	countdownSplash.Position = UDim2.fromScale(0.5, 0.36)
	countdownSplash.BackgroundTransparency = 1
	countdownSplash.Font = Enum.Font.GothamBlack
	countdownSplash.TextSize = 64
	countdownSplash.TextColor3 = Color3.fromRGB(255, 232, 126)
	countdownSplash.TextStrokeTransparency = 0.25
	countdownSplash.Visible = false
	countdownSplash.Parent = parentGui

	local self = {}

	function self.renderDraft(state: ServerStateSnapshot, localColor: Color?)
		local pending = state.pendingCapture
		draftModal.Visible = (state.phase == "ObbyDraft" and pending ~= nil)
		if state.phase ~= "ObbyRace" then
			raceBar.Visible = false
			countdownSplash.Visible = false
		end

		if not draftModal.Visible or pending == nil then
			return
		end

		draftTitle.Text = `{string.upper(pending.attackerColor)} {string.upper(
			pending.attackerPiece.pieceType
		)} ATTACKS {string.upper(pending.defenderColor)} {string.upper(
			pending.defenderPiece.pieceType
		)}!`

		if pending.isMirrorMatch and pending.rolledDebuff ~= nil then
			local db = MirrorDebuffs.getProfile(pending.rolledDebuff)
			mirrorBanner.Text = `MIRROR MATCH DEBUFF ON DEFENDER: {db.name} — {db.description}`
			mirrorBanner.BackgroundColor3 = Color3.fromRGB(98, 36, 78)
		else
			local atkClass = ClassStats.getProfile(pending.attackerPiece.pieceType)
			mirrorBanner.Text =
				`Attacker Terrain: {atkClass.signatureCategory}  •  Passive: {atkClass.passiveName}`
			mirrorBanner.BackgroundColor3 = Color3.fromRGB(38, 56, 86)
		end

		local iAmAttacker = (localColor == pending.attackerColor)
		draftPrompt.Text = if iAmAttacker
			then "Choose the Obby Arena for your Attacking Class:"
			else `Waiting for {pending.attackerColor} ({pending.attackerPiece.pieceType}) to pick the arena...`

		draftCardsFrame:ClearAllChildren()
		local count = #pending.availableCourseIds
		for idx, courseId in pending.availableCourseIds do
			local course = CourseCatalog.getById(courseId)
			if course ~= nil then
				local cardWidth = math.floor((588 - (count - 1) * 14) / math.max(1, count))
				local card = Instance.new("TextButton")
				card.Size = UDim2.fromOffset(cardWidth, 180)
				card.Position = UDim2.fromOffset((idx - 1) * (cardWidth + 14), 0)
				card.BackgroundColor3 = Color3.fromRGB(32, 40, 62)
				card.AutoButtonColor = iAmAttacker
				card.Text = ""
				card.Parent = draftCardsFrame
				addCorner(card, 10)

				local cTitle = Instance.new("TextLabel")
				cTitle.Size = UDim2.new(1, -20, 0, 26)
				cTitle.Position = UDim2.fromOffset(10, 10)
				cTitle.BackgroundTransparency = 1
				cTitle.Font = Enum.Font.GothamBlack
				cTitle.TextSize = 16
				cTitle.TextColor3 = Color3.fromRGB(
					course.accentColor[1] or 255,
					course.accentColor[2] or 220,
					course.accentColor[3] or 130
				)
				cTitle.TextXAlignment = Enum.TextXAlignment.Left
				cTitle.Text = course.name
				cTitle.Parent = card

				local cDesc = Instance.new("TextLabel")
				cDesc.Size = UDim2.new(1, -20, 0, 88)
				cDesc.Position = UDim2.fromOffset(10, 42)
				cDesc.BackgroundTransparency = 1
				cDesc.Font = Enum.Font.Gotham
				cDesc.TextSize = 13
				cDesc.TextWrapped = true
				cDesc.TextColor3 = Color3.fromRGB(212, 222, 240)
				cDesc.TextXAlignment = Enum.TextXAlignment.Left
				cDesc.TextYAlignment = Enum.TextYAlignment.Top
				cDesc.Text = course.description
				cDesc.Parent = card

				local cAction = Instance.new("TextLabel")
				cAction.Size = UDim2.new(1, -20, 0, 30)
				cAction.Position = UDim2.fromOffset(10, 138)
				cAction.BackgroundColor3 = if iAmAttacker
					then Color3.fromRGB(48, 152, 98)
					else Color3.fromRGB(58, 66, 88)
				cAction.Font = Enum.Font.GothamBold
				cAction.TextSize = 13
				cAction.TextColor3 = Color3.fromRGB(246, 248, 252)
				cAction.Text = if iAmAttacker then "RACE THIS OBBY" else "Candidate Arena"
				cAction.Parent = card
				addCorner(cAction, 7)

				if iAmAttacker then
					card.Activated:Connect(function()
						onSelectCourse(course.id)
					end)
				end
			end
		end
	end

	function self.handleRaceEvent(ev: RaceUpdatePayload, localColor: Color?): EffectiveObbyLoadout?
		if ev.kind == "RaceCountdown" then
			draftModal.Visible = false
			raceBar.Visible = true

			local myLoadout: EffectiveObbyLoadout? = nil
			if localColor ~= nil then
				if localColor == ev.attackerColor then
					myLoadout = ev.attackerLoadout
				elseif localColor == ev.defenderColor then
					myLoadout = ev.defenderLoadout
				end
			end

			local atkPiece = if ev.attackerLoadout ~= nil
				then ev.attackerLoadout.pieceType
				else "Attacker"
			local defPiece = if ev.defenderLoadout ~= nil
				then ev.defenderLoadout.pieceType
				else "Defender"
			atkLabel.Text = `ATK ({atkPiece})`
			defLabel.Text = `DEF ({defPiece})`
			courseHeader.Text = `{ev.courseName or "Obby Duel"}  •  {ev.timeLimitSeconds or 40}s`

			if myLoadout ~= nil then
				local profile = ClassStats.getProfile(myLoadout.pieceType)
				local debuffStr = ""
				if myLoadout.debuff ~= nil then
					local db = MirrorDebuffs.getProfile(myLoadout.debuff)
					debuffStr = `  |  DEBUFF: {db.name}`
				end
				local savesStr = if myLoadout.voidSaveTokens > 0
					then `  |  Void Saves: {myLoadout.voidSaveTokens}`
					else ""
				passiveFooter.Text =
					`Your Class: {myLoadout.pieceType} — {profile.passiveName} ({profile.passiveDescription}){savesStr}{debuffStr}`
			end

			local num = ev.countdownNumber or 0
			countdownSplash.Visible = true
			if num > 0 then
				countdownSplash.Text = tostring(num)
				countdownSplash.TextColor3 = Color3.fromRGB(255, 224, 118)
			else
				countdownSplash.Text = "GO!"
				countdownSplash.TextColor3 = Color3.fromRGB(98, 248, 154)
				task.delay(0.85, function()
					if countdownSplash.Text == "GO!" then
						countdownSplash.Visible = false
					end
				end)
			end
			return myLoadout
		elseif ev.kind == "RaceProgress" then
			local ap = math.clamp(ev.attackerProgress or 0, 0.02, 1)
			local dp = math.clamp(ev.defenderProgress or 0, 0.02, 1)
			atkFill.Size = UDim2.fromScale(ap, 1)
			defFill.Size = UDim2.fromScale(dp, 1)
			if ev.remainingSeconds ~= nil then
				courseHeader.Text =
					`Race in Progress  •  {string.format("%.1f", ev.remainingSeconds)}s Left`
			end
		elseif ev.kind == "VoidSaveUsed" then
			if ev.savedColor == localColor then
				countdownSplash.Text = `VOID SAVE! ({ev.remainingSaves or 0} left)`
				countdownSplash.TextSize = 36
				countdownSplash.TextColor3 = Color3.fromRGB(118, 232, 255)
				countdownSplash.Visible = true
				task.delay(1.1, function()
					countdownSplash.Visible = false
					countdownSplash.TextSize = 64
				end)
			end
		elseif ev.kind == "RaceFinished" then
			raceBar.Visible = false
			countdownSplash.Text = `{string.upper(ev.winnerColor or "White")} WINS DUEL!`
			countdownSplash.TextSize = 42
			countdownSplash.TextColor3 = Color3.fromRGB(255, 222, 110)
			countdownSplash.Visible = true
			task.delay(1.6, function()
				countdownSplash.Visible = false
				countdownSplash.TextSize = 64
			end)
		end
		return nil
	end

	return self
end

return ObbyHud
