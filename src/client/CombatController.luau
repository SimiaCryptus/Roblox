--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Constants = require(ReplicatedStorage.Shared.Constants)
local LimbBudget = require(ReplicatedStorage.Shared.LimbBudget)
local Types = require(ReplicatedStorage.Shared.Types)
local NetClient = require(script.Parent.NetClient)
local PrimateCamera = require(script.Parent.PrimateCamera)

type AttackDirection = Types.AttackDirection
type LimbSlot = Types.LimbSlot

local CombatController = {}

local localPlayer = Players.LocalPlayer
local activeDirection: AttackDirection = "Right"
local comboSlotCursor = 1
local lastActiveSlot: LimbSlot = "RightHand"
local rmbDownAt = 0
local directionChangedCallbacks: { (AttackDirection) -> () } = {}

function CombatController.getDirection(): AttackDirection
	return activeDirection
end

function CombatController.onDirectionChanged(cb: (AttackDirection) -> ())
	table.insert(directionChangedCallbacks, cb)
end

local function setDirection(dir: AttackDirection)
	if activeDirection == dir then
		return
	end
	activeDirection = dir
	for _, cb in directionChangedCallbacks do
		task.spawn(cb, dir)
	end
end

local function getArmedSlots(): { LimbSlot }
	local prof = NetClient.getProfile()
	local armed: { LimbSlot } = {}
	for _, slot in Constants.LIMB_SLOTS do
		if LimbBudget.getWeaponInSlot(prof.equippedLoadout, slot) ~= nil then
			table.insert(armed, slot)
		end
	end
	return armed
end

local function pickNextAttackSlot(): LimbSlot
	local armed = getArmedSlots()
	if #armed == 0 then
		return "RightHand"
	end
	comboSlotCursor = ((comboSlotCursor - 1) % #armed) + 1
	local chosen = armed[comboSlotCursor]
	comboSlotCursor += 1
	lastActiveSlot = chosen
	return chosen
end

local function sendCombat(slot: LimbSlot, action: string)
	local remotes = NetClient.init()
	remotes.CombatAction:FireServer({
		slot = slot,
		action = action,
		direction = activeDirection,
		clientTimestamp = Workspace:GetServerTimeNow(),
	})
end

function CombatController.init()
	local remotes = NetClient.init()

	-- Track directional guard/slash vector from mouse delta OR movement keys (A / D / W)
	UserInputService.InputChanged:Connect(function(input: InputObject, _gameProcessed: boolean)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			local dx = input.Delta.X
			local dy = input.Delta.Y
			if math.abs(dx) > 4 or math.abs(dy) > 4 then
				if dy < -5 and math.abs(dy) >= math.abs(dx) then
					setDirection("Vertical")
				elseif dx < -4 then
					setDirection("Left")
				elseif dx > 4 then
					setDirection("Right")
				end
			end
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end

		-- Directional bias from WASD flicks as fallback when mouse is stationary
		if input.KeyCode == Enum.KeyCode.A then
			setDirection("Left")
		elseif input.KeyCode == Enum.KeyCode.D then
			setDirection("Right")
		elseif input.KeyCode == Enum.KeyCode.W then
			setDirection("Vertical")
		end

		-- Lock-on toggle (Middle Mouse or Y)
		if
			input.UserInputType == Enum.UserInputType.MouseButton3
			or input.KeyCode == Enum.KeyCode.Y
			or input.KeyCode == Enum.KeyCode.ButtonR3
		then
			PrimateCamera.toggleLockOn()
			return
		end

		-- Light Slash (LMB): Cycles across all equipped limb blades!
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
				local slot = pickNextAttackSlot()
				sendCombat(slot, "Heavy")
			else
				local slot = pickNextAttackSlot()
				sendCombat(slot, "Light")
			end
			return
		end

		-- Heavy Cleave (R)
		if input.KeyCode == Enum.KeyCode.R then
			local slot = pickNextAttackSlot()
			sendCombat(slot, "Heavy")
			return
		end

		-- Directional Perfect Parry (tap RMB) + Passive Directional Guard (hold RMB)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			rmbDownAt = os.clock()
			local armed = getArmedSlots()
			local parrySlot: LimbSlot = if #armed > 0 then armed[1] else "RightHand"
			sendCombat(parrySlot, "Parry")
			task.delay(0.18, function()
				if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
					sendCombat(parrySlot, "Guard")
				end
			end)
			return
		end

		-- Feint Cancel (Q)
		if input.KeyCode == Enum.KeyCode.Q then
			sendCombat(lastActiveSlot, "Feint")
			return
		end

		-- Acrobatic Vault Dodge (LeftControl or LeftAlt)
		if input.KeyCode == Enum.KeyCode.LeftControl or input.KeyCode == Enum.KeyCode.LeftAlt then
			sendCombat("RightHand", "Dodge")
			local char = localPlayer.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if root and root:IsA("BasePart") and hum then
				local dodgeVec = if hum.MoveDirection.Magnitude > 0.1
					then hum.MoveDirection.Unit
					else -root.CFrame.LookVector
				root.AssemblyLinearVelocity = dodgeVec * 38 + Vector3.new(0, 12, 0)
			end
			return
		end

		-- Tail / Grapple Throw (T)
		if input.KeyCode == Enum.KeyCode.T then
			sendCombat("RightHand", "Throw")
			return
		end

		-- Stance Signature Technique (Z): Monkey Blender / Unexpected Fifth Sword / Sixfold Banana Judgment!
		if input.KeyCode == Enum.KeyCode.Z then
			local slot = pickNextAttackSlot()
			sendCombat(slot, "Signature")
			return
		end

		-- Field Consume Carcass for Essence & Inherited Aspects (F)
		if input.KeyCode == Enum.KeyCode.F then
			remotes.CorpseInteract:FireServer({ mode = "Consume" })
			return
		end

		-- Pick Up / Drop / Throw Carcass onto Conveyors or Electric Fences (G)
		if input.KeyCode == Enum.KeyCode.G then
			local carrying = (localPlayer:GetAttribute("CarryingCorpse") == true)
			if carrying then
				remotes.CorpseInteract:FireServer({ mode = "DropOrThrow" })
			else
				remotes.CorpseInteract:FireServer({ mode = "Pickup" })
			end
			return
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject, _gameProcessed: boolean)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			if (os.clock() - rmbDownAt) >= 0.15 then
				sendCombat("RightHand", "ReleaseGuard")
			end
		end
	end)
end

return CombatController
