--!nonstrict
--[[
	🦖 입력 (키보드/게임패드) — HUD 버튼과 같은 큐를 공유한다.

	  점프 : Space, W, ↑, 게임패드 A
	  슬라이드 : S, ↓, C, Shift (누르고 있는 동안)
	  스킬 : Q/1, E/2, R/3 (게임패드 X/Y/B)
]]

local UserInputService = game:GetService("UserInputService")

local Input = {}
Input.__index = Input

local JUMP_KEYS = {
	[Enum.KeyCode.Space] = true,
	[Enum.KeyCode.W] = true,
	[Enum.KeyCode.Up] = true,
	[Enum.KeyCode.ButtonA] = true,
}

local SLIDE_KEYS = {
	[Enum.KeyCode.S] = true,
	[Enum.KeyCode.Down] = true,
	[Enum.KeyCode.C] = true,
	[Enum.KeyCode.LeftShift] = true,
	[Enum.KeyCode.ButtonL2] = true,
}

local SKILL_KEYS = {
	[Enum.KeyCode.Q] = "dash",
	[Enum.KeyCode.One] = "dash",
	[Enum.KeyCode.ButtonX] = "dash",
	[Enum.KeyCode.E] = "barrier",
	[Enum.KeyCode.Two] = "barrier",
	[Enum.KeyCode.ButtonY] = "barrier",
	[Enum.KeyCode.R] = "superJump",
	[Enum.KeyCode.Three] = "superJump",
	[Enum.KeyCode.ButtonB] = "superJump",
}

function Input.new(): any
	local self = setmetatable({
		jumpQueued = false,
		slideHeld = false,
		skillQueue = {},
		jumpTimestamp = 0,
	}, Input)

	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.Unknown then
			return
		end
		if processed then
			return
		end
		if JUMP_KEYS[input.KeyCode] then
			self.jumpQueued = true
			self.jumpTimestamp = os.clock()
		elseif SLIDE_KEYS[input.KeyCode] then
			self.slideHeld = true
		elseif SKILL_KEYS[input.KeyCode] then
			table.insert(self.skillQueue, SKILL_KEYS[input.KeyCode])
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if SLIDE_KEYS[input.KeyCode] then
			self.slideHeld = false
		end
	end)

	return self
end

function Input:queueJump()
	self.jumpQueued = true
	self.jumpTimestamp = os.clock()
end

function Input:consumeJump(): boolean
	if self.jumpQueued then
		self.jumpQueued = false
		return true
	end
	return false
end

function Input:consumeSkill(): string?
	local key = table.remove(self.skillQueue, 1)
	return key
end

function Input:clearFrame()
	self.jumpQueued = false
	self.skillQueue = {}
end

return Input
