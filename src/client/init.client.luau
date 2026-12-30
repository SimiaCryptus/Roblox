--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DiagnosticUi = require(script.DiagnosticUi)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

local remotesFolder = ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME)
local getCitizenReportFn = remotesFolder:WaitForChild(Remotes.GET_CITIZEN_REPORT) :: RemoteFunction
local getCityOverviewFn = remotesFolder:WaitForChild(Remotes.GET_CITY_OVERVIEW) :: RemoteFunction
local openCitizenReportEvent =
	remotesFolder:WaitForChild(Remotes.OPEN_CITIZEN_REPORT) :: RemoteEvent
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

openCitizenReportEvent.OnClientEvent:Connect(function(report: Types.DiagnosticReport)
	DiagnosticUi.renderReport(ui, report)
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
