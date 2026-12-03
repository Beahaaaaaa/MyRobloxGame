--!nonstrict
--[[
	입력 처리

	M1 평타 · Q 대쉬 · F 가드(홀드) · B 블록 에디터 · 1~4 스킬
	서버 응답을 기다리지 않고 자세/이펙트만 먼저 보여 주는 "예측"을 넣어 반응을 빠르게 한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PosePresets = require(Shared.PosePresets)
local Remotes = require(Shared.Remotes)

local InputController = {}

local player = Players.LocalPlayer
local deps: any = nil
local guarding = false
local comboIndex = 0
local lastAttack = 0

local COMBO_POSES = { "jab", "cross", "hook", "uppercut" }

local function isTyping(): boolean
	local focused = UserInputService:GetFocusedTextBox()
	return focused ~= nil
end

local function editorOpen(): boolean
	return deps.editor ~= nil and deps.editor.open == true
end

local function attack()
	if editorOpen() or isTyping() then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	if guarding then
		return
	end

	local now = os.clock()
	if now - lastAttack > 1.0 then
		comboIndex = 0
	end
	comboIndex = (comboIndex % 4) + 1
	lastAttack = now

	if deps.animator then
		deps.animator.playLocal(PosePresets.forName(COMBO_POSES[comboIndex]), 0.07, 0, false)
	end
	Remotes.get(Remotes.EVENTS.CombatAttack):FireServer()
end

local function setGuard(state: boolean)
	if state and (editorOpen() or isTyping()) then
		return
	end
	if guarding == state then
		return
	end
	guarding = state
	Remotes.get(Remotes.EVENTS.GuardState):FireServer(state)
	if deps.animator then
		if state then
			deps.animator.playLocal(PosePresets.forName("guard"), 0.1, 0, false)
		else
			deps.animator.playLocal(PosePresets.forName("rest"), 0.15, 0, false)
		end
	end
end

local function toggleGuard()
	setGuard(not guarding)
end

local function dash()
	if editorOpen() or isTyping() then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	if guarding then
		setGuard(false)
	end
	local direction = humanoid.MoveDirection
	if deps.hud then
		deps.hud:notifyDash()
	end
	if deps.animator then
		deps.animator.playLocal(PosePresets.forName("dash"), 0.07, 0, false)
	end
	if direction.Magnitude > 0.1 then
		Remotes.get(Remotes.EVENTS.DashRequest):FireServer(Vector3.new(direction.X, 0, direction.Z).Unit)
	else
		Remotes.get(Remotes.EVENTS.DashRequest):FireServer(nil)
	end
end

local function activateSlot(slot: number)
	if isTyping() then
		return
	end
	local ok, reason = deps.skillState.activate(slot)
	if deps.hud and not ok and reason then
		deps.hud:setBanner(reason, Color3.fromRGB(255, 170, 120), 0.8)
	end
end

local function toggleEditor()
	if deps.editor then
		deps.editor:toggle()
	end
end

function InputController.start(dependencies: any)
	deps = dependencies

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.B then
			toggleEditor()
			return
		end
		if editorOpen() or isTyping() then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if not gameProcessed then
				attack()
			end
		elseif input.KeyCode == Enum.KeyCode.Q then
			dash()
		elseif input.KeyCode == Enum.KeyCode.F then
			setGuard(true)
		elseif input.KeyCode == Enum.KeyCode.One then
			activateSlot(1)
		elseif input.KeyCode == Enum.KeyCode.Two then
			activateSlot(2)
		elseif input.KeyCode == Enum.KeyCode.Three then
			activateSlot(3)
		elseif input.KeyCode == Enum.KeyCode.Four then
			activateSlot(4)
		elseif input.KeyCode == Enum.KeyCode.Escape then
			if editorOpen() then
				deps.editor:setOpen(false)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.F then
			setGuard(false)
		end
	end)

	-- 캐릭터가 죽으면 가드 상태 초기화
	local function watchCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			humanoid.Died:Connect(function()
				guarding = false
				comboIndex = 0
			end)
		end
	end
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
end

InputController.attack = attack
InputController.dash = dash
InputController.setGuard = setGuard
InputController.toggleGuard = toggleGuard
InputController.activateSlot = activateSlot
InputController.toggleEditor = toggleEditor

return InputController
