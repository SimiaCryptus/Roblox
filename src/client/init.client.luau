--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

-- Ensure child modules finish replicating on client join before requiring
local sharedFolder = ReplicatedStorage:WaitForChild("Shared")
sharedFolder:WaitForChild("Remotes")
sharedFolder:WaitForChild("Types")
script:WaitForChild("DiagnosticUi")

local DiagnosticUi = require(script.DiagnosticUi)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local localPlayer = Players.LocalPlayer

local remotesFolder = ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME)
local getCitizenReportFn = remotesFolder:WaitForChild(Remotes.GET_CITIZEN_REPORT) :: RemoteFunction
local getCityOverviewFn = remotesFolder:WaitForChild(Remotes.GET_CITY_OVERVIEW) :: RemoteFunction
local openCitizenReportEvent =
	remotesFolder:WaitForChild(Remotes.OPEN_CITIZEN_REPORT) :: RemoteEvent
local talkToCitizenEvent = remotesFolder:WaitForChild(Remotes.TALK_TO_CITIZEN) :: RemoteEvent
local clockSyncEvent = remotesFolder:WaitForChild(Remotes.CLOCK_SYNC) :: RemoteEvent
local adminCommandEvent = remotesFolder:WaitForChild(Remotes.ADMIN_COMMAND) :: RemoteEvent

local function fetchReport(citizenId: string): Types.DiagnosticReport?
	local ok, result = pcall(function()
		return getCitizenReportFn:InvokeServer(citizenId)
	end)
	if ok and result ~= nil then
		return result :: Types.DiagnosticReport
	end
	return nil
end

local function fetchOverview(): { Remotes.CitizenDirectoryItem }
	local ok, result = pcall(function()
		return getCityOverviewFn:InvokeServer()
	end)
	if ok and type(result) == "table" then
		return result :: { Remotes.CitizenDirectoryItem }
	end
	return {}
end

local ui = DiagnosticUi.create({
	onAdminCommand = function(payload: Remotes.AdminCommandPayload)
		adminCommandEvent:FireServer(payload)
	end,
	fetchReport = fetchReport,
	fetchOverview = fetchOverview,
})

local lastTalkTriggerTime = 0

local function requestTalkToCitizen(citizenId: string)
	local now = os.clock()
	if
		now - lastTalkTriggerTime < 0.2
		and ui.activeCitizenId == citizenId
		and ui.modalFrame.Visible
	then
		return
	end
	lastTalkTriggerTime = now

	-- Notify server so the NPC speaks its 3D speech bubble & sends authoritative report
	talkToCitizenEvent:FireServer(citizenId)

	-- Also fetch directly on client so the diagnostic modal opens with zero latency
	task.spawn(function()
		local report = fetchReport(citizenId)
		if report ~= nil then
			DiagnosticUi.renderReport(ui, report)
		end
	end)
end

openCitizenReportEvent.OnClientEvent:Connect(function(report: Types.DiagnosticReport)
	lastTalkTriggerTime = os.clock()
	DiagnosticUi.renderReport(ui, report)
end)

-- Client-side ProximityPrompt listener guarantees prompt interaction responds immediately
ProximityPromptService.PromptTriggered:Connect(
	function(prompt: ProximityPrompt, playerWhoTriggered: Player)
		if playerWhoTriggered ~= localPlayer then
			return
		end
		local attrId = prompt:GetAttribute("CitizenId")
		if type(attrId) == "string" and #attrId > 0 then
			requestTalkToCitizen(attrId)
		end
	end
)

-- Proximity key fallback: pressing E or F within 16 studs of any citizen talks to the nearest NPC
local function findNearestCitizenInRange(maxRangeStuds: number): string?
	local character = localPlayer.Character
	if character == nil then
		return nil
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if hrp == nil or not hrp:IsA("BasePart") then
		return nil
	end
	local citizensFolder = Workspace:FindFirstChild("ProceduralCitizens")
	if citizensFolder == nil then
		return nil
	end

	local playerPos = hrp.Position
	local bestId: string? = nil
	local bestDist = maxRangeStuds

	for _, child in citizensFolder:GetChildren() do
		if child:IsA("Model") then
			local cid = child:GetAttribute("CitizenId")
			local npcRoot = child.PrimaryPart or child:FindFirstChild("HumanoidRootPart")
			if type(cid) == "string" and npcRoot ~= nil and npcRoot:IsA("BasePart") then
				local dist = (npcRoot.Position - playerPos).Magnitude
				if dist <= bestDist then
					bestDist = dist
					bestId = cid
				end
			end
		end
	end
	return bestId
end

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	-- Allow F even when not captured, or E as fallback if ProximityPrompt didn't consume it
	local isInteractKey = (
		input.KeyCode == Enum.KeyCode.E
		or input.KeyCode == Enum.KeyCode.F
		or input.KeyCode == Enum.KeyCode.ButtonX
	)
	if not isInteractKey then
		return
	end
	if
		gameProcessed
		and input.KeyCode ~= Enum.KeyCode.E
		and input.KeyCode ~= Enum.KeyCode.ButtonX
	then
		return
	end

	task.defer(function()
		if os.clock() - lastTalkTriggerTime < 0.25 then
			return
		end
		local nearestId = findNearestCitizenInRange(16)
		if nearestId ~= nil then
			requestTalkToCitizen(nearestId)
		end
	end)
end)

clockSyncEvent.OnClientEvent:Connect(function(payload: Remotes.ClockSyncPayload)
	DiagnosticUi.updateClock(ui, payload)
end)

-- Live-refresh open diagnostic report & open directory once per second
task.spawn(function()
	while true do
		task.wait(1.0)
		local activeId = ui.activeCitizenId
		if activeId ~= nil and ui.modalFrame.Visible then
			local fresh = fetchReport(activeId)
			if fresh ~= nil and ui.activeCitizenId == fresh.citizenId then
				DiagnosticUi.renderReport(ui, fresh)
			end
		end
		if ui.directoryOpen and ui.directoryFrame.Visible then
			DiagnosticUi.refreshDirectory(ui)
		end
	end
end)
