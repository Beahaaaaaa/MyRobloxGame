--!nonstrict
--[[
	HUD: 체력 · 콤보/KO · 스킬 슬롯(1~4) · 상태 안내 · 모바일 버튼
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer

local Hud = {}
Hud.__index = Hud

local function formatCooldown(seconds: number): string
	if seconds <= 0 then
		return ""
	end
	if seconds >= 1 then
		return string.format("%.1f", seconds)
	end
	return string.format("%.1f", seconds)
end

function Hud.new(actions: any)
	local self = setmetatable({}, Hud)
	self.actions = actions or {}
	self.slotFrames = {}

	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "K3Hud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10
	gui.Parent = playerGui
	self.gui = gui

	-- 체력
	local healthBack = Ui.roundFrame({
		Position = UDim2.new(0, 22, 1, -108),
		Size = UDim2.new(0, 280, 0, 20),
		BackgroundColor3 = Color3.fromRGB(24, 24, 30),
		BackgroundTransparency = 0.25,
		Parent = gui,
	})
	Ui.corner(healthBack, 10)
	Ui.stroke(healthBack, Color3.fromRGB(70, 76, 92), 1, 0.4)

	local healthFill = Ui.roundFrame({
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(230, 70, 80),
		Parent = healthBack,
	})
	Ui.corner(healthFill, 10)
	self.healthFill = healthFill

	local healthText = Ui.text({
		Size = UDim2.fromScale(1, 1),
		Text = "100 / 100",
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = Enum.Font.GothamBold,
		Parent = healthBack,
	})
	self.healthText = healthText

	local statsLabel = Ui.text({
		Position = UDim2.new(0, 24, 1, -128),
		Size = UDim2.new(0, 280, 0, 18),
		Text = "KO 0  ·  콤보 0",
		TextSize = 13,
		TextColor3 = Color3.fromRGB(255, 220, 150),
		Parent = gui,
	})
	self.statsLabel = statsLabel

	-- 스킬 슬롯
	local slotHolder = Ui.roundFrame({
		Position = UDim2.new(0.5, -230, 1, -104),
		Size = UDim2.new(0, 460, 0, 62),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Ui.list(slotHolder, Enum.FillDirection.Horizontal, 8, nil)

	for slot = 1, 4 do
		local frame = Ui.button("", {
			Size = UDim2.new(0, 109, 1, 0),
			BackgroundColor3 = Color3.fromRGB(32, 34, 44),
			Text = "",
			LayoutOrder = slot,
			Parent = slotHolder,
		})
		Ui.stroke(frame, Color3.fromRGB(88, 94, 112), 1, 0.35)

		local key = Ui.text({
			Position = UDim2.fromOffset(8, 5),
			Size = UDim2.fromOffset(22, 22),
			Text = tostring(slot),
			TextSize = 13,
			Font = Enum.Font.GothamBlack,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = Color3.fromRGB(255, 230, 160),
			Parent = frame,
		})

		local title = Ui.text({
			Position = UDim2.fromOffset(30, 6),
			Size = UDim2.new(1, -34, 0, 16),
			Text = "빈 슬롯",
			TextSize = 12,
			Font = Enum.Font.GothamBold,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = frame,
		})

		local sub = Ui.text({
			Position = UDim2.fromOffset(10, 30),
			Size = UDim2.new(1, -20, 0, 22),
			Text = "B 키로 편집",
			TextSize = 11,
			TextColor3 = Color3.fromRGB(150, 156, 172),
			Parent = frame,
		})

		local cooldownCover = Ui.roundFrame({
			Size = UDim2.fromScale(1, 0),
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			BackgroundColor3 = Color3.fromRGB(15, 15, 20),
			BackgroundTransparency = 0.25,
			Visible = false,
			Parent = frame,
		})
		Ui.corner(cooldownCover, 8)

		local cooldownText = Ui.text({
			Size = UDim2.fromScale(1, 1),
			Text = "",
			TextSize = 20,
			Font = Enum.Font.GothamBlack,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = cooldownCover,
		})

		frame.MouseButton1Click:Connect(function()
			if self.actions.onActivateSlot then
				self.actions.onActivateSlot(slot)
			end
		end)

		self.slotFrames[slot] = {
			frame = frame,
			title = title,
			sub = sub,
			cover = cooldownCover,
			cooldownText = cooldownText,
			key = key,
		}
	end

	-- 상단 조작 안내
	local hint = Ui.text({
		Position = UDim2.new(0.5, -300, 0, 14),
		Size = UDim2.new(0, 600, 0, 20),
		Text = "M1 공격  ·  Q 대쉬  ·  F 가드/패리  ·  B 블록 에디터  ·  1~4 스킬",
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Color3.fromRGB(235, 240, 250),
		TextTransparency = 0.15,
		Parent = gui,
	})
	self.hint = hint
	task.delay(14, function()
		local tween = game:GetService("TweenService"):Create(hint, TweenInfo.new(1.2), { TextTransparency = 1 })
		tween:Play()
	end)

	-- 상태 배너 (스턴/잡힘/패리)
	local banner = Ui.text({
		Position = UDim2.new(0.5, -220, 0.62, 0),
		Size = UDim2.new(0, 440, 0, 34),
		Text = "",
		TextSize = 24,
		Font = Enum.Font.GothamBlack,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.35,
		TextTransparency = 1,
		Parent = gui,
	})
	self.banner = banner

	-- 대쉬 쿨다운 표시 (체력 위 작은 텍스트)
	local dashLabel = Ui.text({
		Position = UDim2.new(0, 24, 1, -146),
		Size = UDim2.new(0, 200, 0, 16),
		Text = "Q 대쉬 준비",
		TextSize = 12,
		TextColor3 = Color3.fromRGB(150, 210, 255),
		Parent = gui,
	})
	self.dashLabel = dashLabel
	self.dashReadyAt = 0

	-- 모바일 버튼
	if UserInputService.TouchEnabled then
		local mobile = Ui.roundFrame({
			Position = UDim2.new(1, -230, 1, -230),
			Size = UDim2.new(0, 210, 0, 120),
			BackgroundTransparency = 1,
			Parent = gui,
		})
		local function makeButton(text: string, position: UDim2, size: UDim2, color: Color3, callback: () -> ())
			local button = Ui.button(text, {
				Position = position,
				Size = size,
				BackgroundColor3 = color,
				BackgroundTransparency = 0.15,
				TextSize = 15,
				Parent = mobile,
			})
			button.MouseButton1Click:Connect(callback)
			return button
		end
		makeButton("대쉬", UDim2.fromOffset(0, 62), UDim2.fromOffset(62, 52), Color3.fromRGB(50, 90, 150), function()
			if self.actions.onDash then
				self.actions.onDash()
			end
		end)
		makeButton("가드", UDim2.fromOffset(72, 62), UDim2.fromOffset(62, 52), Color3.fromRGB(60, 110, 100), function()
			if self.actions.onGuardToggle then
				self.actions.onGuardToggle()
			end
		end)
		makeButton("에디터", UDim2.fromOffset(144, 62), UDim2.fromOffset(66, 52), Color3.fromRGB(110, 70, 160), function()
			if self.actions.onToggleEditor then
				self.actions.onToggleEditor()
			end
		end)
	end

	Remotes.get(Remotes.EVENTS.StateEvent).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" then
			return
		end
		if payload.character ~= player.Character then
			return
		end
		if payload.state == "stun" then
			self:setBanner("스턴!", Color3.fromRGB(255, 150, 120), payload.duration or 1)
		elseif payload.state == "grabbed" then
			self:setBanner("잡혔다!", Color3.fromRGB(255, 120, 120), 1.2)
		elseif payload.state == "guard" then
			self:setBanner("가드", Color3.fromRGB(150, 200, 255), 0.5)
		end
	end)

	RunService.RenderStepped:Connect(function()
		self:update()
	end)

	return self
end

function Hud:setBanner(text: string, color: Color3?, duration: number?)
	local tweenService = game:GetService("TweenService")
	self.banner.Text = text
	self.banner.TextColor3 = color or Color3.fromRGB(255, 255, 255)
	self.banner.TextTransparency = 0
	local token = (self.bannerToken or 0) + 1
	self.bannerToken = token
	task.delay(duration or 1, function()
		if self.bannerToken == token then
			tweenService:Create(self.banner, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
		end
	end)
end

function Hud:notifyDash()
	self.dashReadyAt = os.clock() + 1.1
end

function Hud:refreshSlots(skillState: any)
	for slot = 1, 4 do
		local entry = self.slotFrames[slot]
		local skill = skillState.get(slot)
		if entry and skill then
			local empty = #skill.blocks == 0
			entry.title.Text = empty and "빈 슬롯" or skill.title
			entry.frame.BackgroundColor3 = (slot == skillState.currentSlot()) and Color3.fromRGB(52, 58, 82) or Color3.fromRGB(32, 34, 44)
			if empty then
				entry.sub.Text = "B 키로 편집"
			else
				entry.sub.Text = string.format("%d개 블록 · 쿨 %ds", #skill.blocks, math.floor(skill.cooldown + 0.5))
			end
		end
	end
end

function Hud:update()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local ratio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
		self.healthFill.Size = UDim2.fromScale(ratio, 1)
		self.healthFill.BackgroundColor3 = Ui.ratioColor(ratio)
		self.healthText.Text = string.format("%d / %d", math.floor(humanoid.Health + 0.5), math.floor(humanoid.MaxHealth))
	end

	local stats = player:FindFirstChild("leaderstats")
	if stats then
		local ko = stats:FindFirstChild("KO")
		local combo = stats:FindFirstChild("콤보")
		self.statsLabel.Text = string.format("KO %d  ·  콤보 %d", ko and ko.Value or 0, combo and combo.Value or 0)
	end

	local remaining = math.max(0, self.dashReadyAt - os.clock())
	if remaining > 0 then
		self.dashLabel.Text = string.format("Q 대쉬 %.1f초", remaining)
		self.dashLabel.TextColor3 = Color3.fromRGB(150, 150, 160)
	else
		self.dashLabel.Text = "Q 대쉬 준비"
		self.dashLabel.TextColor3 = Color3.fromRGB(150, 210, 255)
	end
end

function Hud:updateCooldowns(skillState: any)
	for slot = 1, 4 do
		local entry = self.slotFrames[slot]
		local remaining = skillState.cooldownRemaining(slot)
		local skill = skillState.get(slot)
		if entry and skill then
			if remaining > 0 and #skill.blocks > 0 then
				local total = math.max(skill.cooldown, 0.1)
				entry.cover.Visible = true
				entry.cover.Size = UDim2.fromScale(1, math.clamp(remaining / total, 0, 1))
				entry.cooldownText.Text = formatCooldown(remaining)
			else
				entry.cover.Visible = false
			end
		end
	end
end

return Hud
