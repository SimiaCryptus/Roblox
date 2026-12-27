--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Types = require(ReplicatedStorage.Shared.Types)

type PlayerInput = Types.PlayerInput

export type InputInstance = {
	sampleAndConsume: (self: InputInstance) -> PlayerInput,
	destroy: (self: InputInstance) -> (),
}

local InputController = {}

function InputController.new(): InputInstance
	local keysDown: { [Enum.KeyCode]: boolean } = {}
	local jumpQueued = false
	local interactQueued = false
	local fireQueued = false
	local orbitPreferenceQueued: number? = nil

	-- Touch state for mobile / tablet playtesting
	local touchMoveX = 0
	local touchJumpHeld = false

	local connections: { RBXScriptConnection } = {}
	local touchGui: ScreenGui? = nil

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed then
				return
			end
			local code = input.KeyCode
			keysDown[code] = true

			if code == Enum.KeyCode.Space or code == Enum.KeyCode.ButtonA then
				jumpQueued = true
			elseif
				code == Enum.KeyCode.W
				or code == Enum.KeyCode.Up
				or code == Enum.KeyCode.E
				or code == Enum.KeyCode.ButtonY
				or code == Enum.KeyCode.DPadUp
			then
				interactQueued = true
				orbitPreferenceQueued = 1
			elseif code == Enum.KeyCode.Q or code == Enum.KeyCode.ButtonX then
				interactQueued = true
				orbitPreferenceQueued = -1
			elseif
				code == Enum.KeyCode.F
				or code == Enum.KeyCode.LeftShift
				or code == Enum.KeyCode.RightShift
				or code == Enum.KeyCode.ButtonB
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				fireQueued = true
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			keysDown[input.KeyCode] = false
		end)
	)

	if UserInputService.TouchEnabled then
		local localPlayer = Players.LocalPlayer
		local playerGui = if localPlayer ~= nil then localPlayer:WaitForChild("PlayerGui") else nil
		if playerGui ~= nil then
			local gui = Instance.new("ScreenGui")
			gui.Name = "SliceTouchControls"
			gui.ResetOnSpawn = false
			gui.Parent = playerGui
			touchGui = gui

			local function makeBtn(
				label: string,
				pos: UDim2,
				size: UDim2,
				color: Color3
			): TextButton
				local btn = Instance.new("TextButton")
				btn.Text = label
				btn.Position = pos
				btn.Size = size
				btn.BackgroundColor3 = color
				btn.BackgroundTransparency = 0.3
				btn.TextColor3 = Color3.new(1, 1, 1)
				btn.Font = Enum.Font.GothamBold
				btn.TextSize = 20
				btn.Parent = gui
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 12)
				corner.Parent = btn
				return btn
			end

			local leftBtn = makeBtn(
				"◀",
				UDim2.new(0, 24, 1, -96),
				UDim2.fromOffset(68, 68),
				Color3.fromRGB(40, 48, 68)
			)
			local rightBtn = makeBtn(
				"▶",
				UDim2.new(0, 104, 1, -96),
				UDim2.fromOffset(68, 68),
				Color3.fromRGB(40, 48, 68)
			)
			local jumpBtn = makeBtn(
				"JUMP",
				UDim2.new(1, -104, 1, -96),
				UDim2.fromOffset(80, 68),
				Color3.fromRGB(218, 72, 64)
			)
			local flagBtn = makeBtn(
				"FLAG ↻",
				UDim2.new(1, -196, 1, -96),
				UDim2.fromOffset(80, 68),
				Color3.fromRGB(58, 152, 224)
			)

			leftBtn.MouseButton1Down:Connect(function()
				touchMoveX = -1
			end)
			leftBtn.MouseButton1Up:Connect(function()
				if touchMoveX < 0 then
					touchMoveX = 0
				end
			end)
			rightBtn.MouseButton1Down:Connect(function()
				touchMoveX = 1
			end)
			rightBtn.MouseButton1Up:Connect(function()
				if touchMoveX > 0 then
					touchMoveX = 0
				end
			end)
			jumpBtn.MouseButton1Down:Connect(function()
				touchJumpHeld = true
				jumpQueued = true
			end)
			jumpBtn.MouseButton1Up:Connect(function()
				touchJumpHeld = false
			end)
			flagBtn.MouseButton1Click:Connect(function()
				interactQueued = true
				orbitPreferenceQueued = 1
			end)
		end
	end

	local controller = {} :: any

	function controller.sampleAndConsume(_self: InputInstance): PlayerInput
		local moveX = touchMoveX

		if
			keysDown[Enum.KeyCode.A]
			or keysDown[Enum.KeyCode.Left]
			or keysDown[Enum.KeyCode.DPadLeft]
		then
			moveX -= 1
		end
		if
			keysDown[Enum.KeyCode.D]
			or keysDown[Enum.KeyCode.Right]
			or keysDown[Enum.KeyCode.DPadRight]
		then
			moveX += 1
		end

		-- Gamepad analog stick support
		local gamepadStates = UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
		for _, state in gamepadStates do
			if state.KeyCode == Enum.KeyCode.Thumbstick1 then
				if math.abs(state.Position.X) > 0.2 then
					moveX += state.Position.X
				end
				if state.Position.Y < -0.6 then
					keysDown[Enum.KeyCode.DPadDown] = true
				else
					keysDown[Enum.KeyCode.DPadDown] = false
				end
			end
		end

		local jumpHeld = touchJumpHeld
			or (keysDown[Enum.KeyCode.Space] == true)
			or (keysDown[Enum.KeyCode.ButtonA] == true)

		local dropHeld = (keysDown[Enum.KeyCode.S] == true)
			or (keysDown[Enum.KeyCode.Down] == true)
			or (keysDown[Enum.KeyCode.DPadDown] == true)

		local sampled: PlayerInput = {
			moveScreenX = math.clamp(moveX, -1, 1),
			jumpHeld = jumpHeld,
			jumpPressed = jumpQueued,
			dropHeld = dropHeld,
			interactPressed = interactQueued,
			firePressed = fireQueued,
			orbitDirectionPreference = orbitPreferenceQueued,
		}

		jumpQueued = false
		interactQueued = false
		fireQueued = false
		orbitPreferenceQueued = nil

		return sampled
	end

	function controller.destroy(_self: InputInstance)
		for _, conn in connections do
			conn:Disconnect()
		end
		if touchGui ~= nil then
			touchGui:Destroy()
		end
	end

	return controller :: InputInstance
end

return InputController
