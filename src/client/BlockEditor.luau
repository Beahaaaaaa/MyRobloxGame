--!nonstrict
--[[
	블록 코딩 에디터 (B 키)

	┌──────────────────────────────────────────────────────────────────────┐
	│ 스킬 이름 / 슬롯 1~4 / 쿨다운 / 👁️ 디버그 / ▶ 테스트 / 📦 샘플 / ✕  │
	├───────────────┬───────────────────────────────┬──────────────────────┤
	│ 블록 팔레트   │ 내 블록 리스트 (순서·들여쓰기)│ 지켜보기 / 검증 상태 │
	└───────────────┴───────────────────────────────┴──────────────────────┘
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlockTypes = require(Shared.BlockTypes)
local Remotes = require(Shared.Remotes)
local SkillTemplates = require(Shared.SkillTemplates)
local SkillValidator = require(Shared.SkillValidator)
local Ui = require(script.Parent.Ui)

local BlockEditor = {}
BlockEditor.__index = BlockEditor

local ROW_BASE_HEIGHT = 42
local PARAM_ROW_HEIGHT = 32

local function hexColor(hex: string): Color3
	local cleaned = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(cleaned, 1, 2), 16) or 120
	local g = tonumber(string.sub(cleaned, 3, 4), 16) or 120
	local b = tonumber(string.sub(cleaned, 5, 6), 16) or 120
	return Color3.fromRGB(r, g, b)
end

local function formatNumber(value: number): string
	if value == math.floor(value) then
		return tostring(math.floor(value))
	end
	return string.format("%.2f", value)
end

local function categoryColor(key: string): Color3
	for _, category in BlockTypes.categories do
		if category.key == key then
			return hexColor(category.color)
		end
	end
	return Color3.fromRGB(120, 124, 140)
end

-- ── 생성 ─────────────────────────────────────────────────────
function BlockEditor.new(skillState: any, animator: any, hud: any)
	local self = setmetatable({}, BlockEditor)
	self.skillState = skillState
	self.animator = animator
	self.hud = hud
	self.open = false
	self.watch = false
	self.rows = {}
	self.activeSlider = nil

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "K3BlockEditor"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 30
	gui.Enabled = false
	gui.Parent = playerGui
	self.gui = gui

	local root = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(16, 16, 22),
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		Parent = gui,
	})
	self.root = root

	-- ── 상단 바 ──
	local topBar = Ui.roundFrame({
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundColor3 = Color3.fromRGB(26, 27, 36),
		BackgroundTransparency = 0.1,
		Parent = root,
	})
	Ui.stroke(topBar, Color3.fromRGB(70, 74, 94), 1, 0.5)

	Ui.text({
		Position = UDim2.new(0, 12, 0, 8),
		Size = UDim2.new(0.16, -12, 0, 20),
		Text = "🧩 블록 코딩 에디터",
		TextSize = 14,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 220, 140),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = topBar,
	})
	Ui.text({
		Position = UDim2.new(0, 12, 0, 28),
		Size = UDim2.new(0.16, -12, 0, 18),
		Text = "블록을 쌓아 스킬 제작",
		TextSize = 10,
		TextColor3 = Color3.fromRGB(150, 156, 172),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = topBar,
	})

	local nameBox = Ui.new("TextBox", {
		Position = UDim2.new(0.165, 0, 0, 14),
		Size = UDim2.new(0.15, 0, 0, 30),
		Text = "내 스킬",
		PlaceholderText = "스킬 이름",
		TextSize = 13,
		Font = Enum.Font.GothamBold,
		BackgroundColor3 = Color3.fromRGB(40, 42, 54),
		TextColor3 = Color3.fromRGB(240, 240, 250),
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = topBar,
	})
	Ui.corner(nameBox, 8)
	self.nameBox = nameBox
	nameBox.FocusLost:Connect(function()
		skillState.setTitle(nameBox.Text)
	end)

	self.slotButtons = {}
	for slot = 1, 4 do
		local button = Ui.button(tostring(slot), {
			Position = UDim2.new(0.322 + (slot - 1) * 0.032, 0, 0, 14),
			Size = UDim2.new(0.028, 0, 0, 30),
			TextSize = 14,
			Parent = topBar,
		})
		button.MouseButton1Click:Connect(function()
			skillState.setCurrentSlot(slot)
		end)
		self.slotButtons[slot] = button
	end

	Ui.text({
		Position = UDim2.new(0.455, 0, 0, 20),
		Size = UDim2.new(0.05, 0, 0, 18),
		Text = "쿨다운",
		TextSize = 11,
		TextColor3 = Color3.fromRGB(180, 186, 200),
		Parent = topBar,
	})
	local cooldownBox = Ui.new("TextBox", {
		Position = UDim2.new(0.505, 0, 0, 14),
		Size = UDim2.new(0.05, 0, 0, 30),
		Text = "6",
		TextSize = 13,
		Font = Enum.Font.GothamBold,
		BackgroundColor3 = Color3.fromRGB(40, 42, 54),
		TextColor3 = Color3.fromRGB(240, 240, 250),
		ClearTextOnFocus = false,
		BorderSizePixel = 0,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = topBar,
	})
	Ui.corner(cooldownBox, 8)
	self.cooldownBox = cooldownBox
	cooldownBox.FocusLost:Connect(function()
		local value = tonumber(cooldownBox.Text) or 6
		skillState.setCooldown(value)
	end)

	local debugButton = Ui.button("👁️ 디버그 OFF", {
		Position = UDim2.new(0.565, 0, 0, 14),
		Size = UDim2.new(0.105, 0, 0, 30),
		BackgroundColor3 = Color3.fromRGB(46, 48, 62),
		TextSize = 12,
		Parent = topBar,
	})
	self.debugButton = debugButton
	debugButton.MouseButton1Click:Connect(function()
		self:setWatch(not self.watch)
	end)

	local testButton = Ui.button("▶ 테스트 발동", {
		Position = UDim2.new(0.675, 0, 0, 14),
		Size = UDim2.new(0.1, 0, 0, 30),
		BackgroundColor3 = Color3.fromRGB(40, 120, 70),
		TextSize = 12,
		Parent = topBar,
	})
	testButton.MouseButton1Click:Connect(function()
		local ok, _, errors = skillState.validateCurrent()
		if not ok then
			self:setStatus(errors[1] or "스킬이 올바르지 않습니다.", true)
			return
		end
		skillState.testFire()
		self:setStatus("테스트 발동!", false)
	end)

	local sampleButton = Ui.button("📦 샘플", {
		Position = UDim2.new(0.78, 0, 0, 14),
		Size = UDim2.new(0.07, 0, 0, 30),
		BackgroundColor3 = Color3.fromRGB(60, 60, 96),
		TextSize = 12,
		Parent = topBar,
	})
	sampleButton.MouseButton1Click:Connect(function()
		self:openSampleMenu(sampleButton)
	end)

	local clearButton = Ui.button("🗑", {
		Position = UDim2.new(0.855, 0, 0, 14),
		Size = UDim2.new(0.038, 0, 0, 30),
		BackgroundColor3 = Color3.fromRGB(90, 46, 46),
		TextSize = 13,
		Parent = topBar,
	})
	clearButton.MouseButton1Click:Connect(function()
		skillState.clearBlocks()
	end)

	local closeButton = Ui.button("✕", {
		Position = UDim2.new(1, -44, 0, 14),
		Size = UDim2.fromOffset(32, 30),
		BackgroundColor3 = Color3.fromRGB(90, 46, 46),
		TextSize = 14,
		Parent = topBar,
	})
	closeButton.MouseButton1Click:Connect(function()
		self:setOpen(false)
	end)

	-- ── 팔레트 ──
	local palette = Ui.roundFrame({
		Position = UDim2.fromOffset(8, 66),
		Size = UDim2.new(0.235, -12, 1, -74),
		BackgroundColor3 = Color3.fromRGB(24, 25, 34),
		BackgroundTransparency = 0.05,
		Parent = root,
	})
	Ui.stroke(palette, Color3.fromRGB(62, 66, 84), 1, 0.55)
	self.palette = palette

	Ui.text({
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 18),
		Text = "블록 팔레트 (누르면 추가)",
		TextSize = 12,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(190, 198, 215),
		Parent = palette,
	})

	local paletteScroll = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(8, 30),
		Size = UDim2.new(1, -16, 1, -38),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Color3.fromRGB(90, 96, 120),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = palette,
	})
	self.paletteScroll = paletteScroll
	Ui.list(paletteScroll, Enum.FillDirection.Vertical, 4, 2)

	for _, group in BlockTypes.grouped() do
		local header = Ui.text({
			Size = UDim2.new(1, 0, 0, 20),
			Text = string.format("%s %s", group.icon, group.label),
			TextSize = 12,
			Font = Enum.Font.GothamBold,
			TextColor3 = hexColor(group.color),
			Parent = paletteScroll,
		})

		for _, block in group.blocks do
			local button = Ui.button("", {
				Size = UDim2.new(1, 0, 0, 34),
				BackgroundColor3 = Color3.fromRGB(36, 38, 50),
				Parent = paletteScroll,
			})
			Ui.stroke(button, hexColor(group.color), 1, 0.55)
			Ui.text({
				Position = UDim2.fromOffset(8, 2),
				Size = UDim2.new(1, -12, 0, 15),
				Text = string.format("%s %s", block.icon, block.label),
				TextSize = 12,
				Font = Enum.Font.GothamBold,
				Parent = button,
			})
			Ui.text({
				Position = UDim2.fromOffset(8, 17),
				Size = UDim2.new(1, -12, 0, 14),
				Text = block.desc,
				TextSize = 9,
				TextColor3 = Color3.fromRGB(150, 158, 176),
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = button,
			})
			button.MouseButton1Click:Connect(function()
				skillState.addBlock(block.id)
				self:setStatus(string.format("'%s' 블록 추가", block.label), false)
			end)
		end
	end

	-- ── 내 블록 리스트 ──
	local listPanel = Ui.roundFrame({
		Position = UDim2.new(0.238, 4, 0, 66),
		Size = UDim2.new(0.508, -8, 1, -74),
		BackgroundColor3 = Color3.fromRGB(22, 23, 31),
		BackgroundTransparency = 0.05,
		Parent = root,
	})
	Ui.stroke(listPanel, Color3.fromRGB(62, 66, 84), 1, 0.55)
	self.listPanel = listPanel

	local listHeader = Ui.text({
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(0.5, 0, 0, 18),
		Text = "내 블록",
		TextSize = 12,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(190, 198, 215),
		Parent = listPanel,
	})
	self.listHeader = listHeader

	local statsLabel = Ui.text({
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 18),
		Text = "",
		TextSize = 11,
		TextColor3 = Color3.fromRGB(150, 200, 160),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = listPanel,
	})
	self.statsLabel = statsLabel

	local listScroll = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(8, 30),
		Size = UDim2.new(1, -16, 1, -62),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Color3.fromRGB(96, 102, 128),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = listPanel,
	})
	self.listScroll = listScroll
	Ui.list(listScroll, Enum.FillDirection.Vertical, 4, 2)

	local statusLabel = Ui.text({
		Position = UDim2.new(0, 10, 1, -30),
		Size = UDim2.new(1, -20, 0, 24),
		Text = "",
		TextSize = 11,
		TextColor3 = Color3.fromRGB(150, 200, 160),
		TextWrapped = true,
		Parent = listPanel,
	})
	self.statusLabel = statusLabel

	-- ── 오른쪽: 지켜보기 / 도움말 ──
	local sidePanel = Ui.roundFrame({
		Position = UDim2.new(0.75, 4, 0, 66),
		Size = UDim2.new(0.246, -12, 1, -74),
		BackgroundColor3 = Color3.fromRGB(24, 25, 34),
		BackgroundTransparency = 0.05,
		Parent = root,
	})
	Ui.stroke(sidePanel, Color3.fromRGB(62, 66, 84), 1, 0.55)
	self.sidePanel = sidePanel

	Ui.text({
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 18),
		Text = "👁️ 지켜보기 / 상태",
		TextSize = 12,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(190, 198, 215),
		Parent = sidePanel,
	})

	local runningLabel = Ui.text({
		Position = UDim2.fromOffset(12, 32),
		Size = UDim2.new(1, -24, 0, 44),
		Text = "대기 중",
		TextSize = 20,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(255, 220, 140),
		TextWrapped = true,
		Parent = sidePanel,
	})
	self.runningLabel = runningLabel

	local infoLabel = Ui.text({
		Position = UDim2.fromOffset(12, 82),
		Size = UDim2.new(1, -24, 0, 96),
		Text = "",
		TextSize = 11,
		TextColor3 = Color3.fromRGB(178, 184, 200),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = sidePanel,
	})
	self.infoLabel = infoLabel

	Ui.text({
		Position = UDim2.fromOffset(12, 186),
		Size = UDim2.new(1, -24, 1, -200),
		Text = table.concat({
			"사용법",
			"· 왼쪽 팔레트를 눌러 블록 추가",
			"· 반복 시작/끝 사이는 들여쓰기",
			"· ▲▼ 순서 변경, ✕ 삭제",
			"· 쿨다운 1~60초",
			"",
			"디버그를 켜면",
			"· 히트박스가 빨간 상자로",
			"· 실행 중인 블록이 노랗게",
			"",
			"B 키로 닫기",
		}, "\n"),
		TextSize = 10,
		TextColor3 = Color3.fromRGB(146, 152, 170),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = sidePanel,
	})

	-- 드롭다운 팝업
	local popupCatcher = Ui.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		Visible = false,
		Parent = root,
	})
	self.popupCatcher = popupCatcher
	local popup = Ui.roundFrame({
		Size = UDim2.fromOffset(200, 200),
		BackgroundColor3 = Color3.fromRGB(34, 36, 48),
		Visible = false,
		Parent = root,
	})
	Ui.corner(popup, 8)
	Ui.stroke(popup, Color3.fromRGB(96, 104, 130), 1, 0.2)
	local popupScroll = Ui.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = popup,
	})
	Ui.list(popupScroll, Enum.FillDirection.Vertical, 2, 6)
	self.popup = popup
	self.popupScroll = popupScroll
	popupCatcher.MouseButton1Click:Connect(function()
		self:closePopup()
	end)

	-- 슬라이더 드래그 (전역 하나로 관리)
	UserInputService.InputChanged:Connect(function(input)
		if self.activeSlider then
			if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
				self.activeSlider(input.Position.X)
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			self.activeSlider = nil
		end
	end)

	-- 상태 연결
	skillState.connect(function(kind: string)
		if not self.open then
			return
		end
		if kind == "structure" or kind == "slot" or kind == "params-rebuild" then
			self:rebuild()
		elseif kind == "params" then
			self:updateStats()
		elseif kind == "meta" then
			self:refreshMeta()
			self:updateStats()
		end
	end)

	Remotes.get(Remotes.EVENTS.SkillDebug).OnClientEvent:Connect(function(payload)
		self:onDebug(payload)
	end)

	self:refreshMeta()
	return self
end

-- ── 열기/닫기 ────────────────────────────────────────────────
function BlockEditor:setOpen(open: boolean)
	self.open = open
	self.gui.Enabled = open
	if open then
		self:rebuild()
	else
		self:closePopup()
	end
end

function BlockEditor:toggle()
	self:setOpen(not self.open)
end

function BlockEditor:setWatch(enabled: boolean)
	self.watch = enabled
	self.debugButton.Text = enabled and "👁️ 디버그 ON" or "👁️ 디버그 OFF"
	self.debugButton.BackgroundColor3 = enabled and Color3.fromRGB(130, 96, 30) or Color3.fromRGB(46, 48, 62)
	self.skillState.setDebugWatch(enabled)

	self.palette.Visible = not enabled
	self.root.BackgroundTransparency = enabled and 0.6 or 0.06
	if enabled then
		self.listPanel.Position = UDim2.fromOffset(10, 66)
		self.listPanel.Size = UDim2.new(0.44, 0, 1, -74)
		self.listPanel.BackgroundTransparency = 0.3
		self.sidePanel.Position = UDim2.new(0.46, 0, 0, 66)
		self.sidePanel.Size = UDim2.new(0.3, 0, 0.4, -74)
		self.sidePanel.BackgroundTransparency = 0.3
	else
		self.listPanel.Position = UDim2.new(0.238, 4, 0, 66)
		self.listPanel.Size = UDim2.new(0.508, -8, 1, -74)
		self.listPanel.BackgroundTransparency = 0.05
		self.sidePanel.Position = UDim2.new(0.75, 4, 0, 66)
		self.sidePanel.Size = UDim2.new(0.246, -12, 1, -74)
		self.sidePanel.BackgroundTransparency = 0.05
	end
	self:rebuild()
end

-- ── 팝업 ─────────────────────────────────────────────────────
function BlockEditor:closePopup()
	self.popup.Visible = false
	self.popupCatcher.Visible = false
end

function BlockEditor:openPopup(anchor: GuiObject, entries: { any }, height: number?)
	for _, child in self.popupScroll:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local width = math.max(anchor.AbsoluteSize.X, 160)
	local maxHeight = height or math.min(240, #entries * 32 + 12)
	self.popup.Size = UDim2.fromOffset(width, maxHeight)
	self.popup.Visible = true
	self.popupCatcher.Visible = true

	local viewport = self.root.AbsoluteSize
	local positionX = anchor.AbsolutePosition.X
	local positionY = anchor.AbsolutePosition.Y + anchor.AbsoluteSize.Y + 2
	if positionY + maxHeight > viewport.Y then
		positionY = math.max(4, anchor.AbsolutePosition.Y - maxHeight - 2)
	end
	positionX = math.clamp(positionX, 4, math.max(4, viewport.X - width - 4))
	self.popup.Position = UDim2.fromOffset(positionX, positionY)

	for index, entry in entries do
		local button = Ui.button(entry.label, {
			Size = UDim2.new(1, 0, 0, 28),
			BackgroundColor3 = entry.selected and Color3.fromRGB(70, 84, 120) or Color3.fromRGB(42, 44, 58),
			TextSize = 12,
			LayoutOrder = index,
			Parent = self.popupScroll,
		})
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.TextTruncate = Enum.TextTruncate.AtEnd
		button.MouseButton1Click:Connect(function()
			self:closePopup()
			entry.callback()
		end)
	end
end

function BlockEditor:openSampleMenu(anchor: GuiObject)
	local entries = {}
	for _, sample in SkillTemplates.sampleTitles() do
		table.insert(entries, {
			label = string.format("%s — %s", sample.title, sample.desc),
			callback = function()
				self.skillState.loadSample(sample.key)
				self:setStatus(string.format("샘플 '%s' 불러옴", sample.title), false)
			end,
		})
	end
	self:openPopup(anchor, entries, math.min(260, #entries * 34 + 12))
end

-- ── 상태 표시 ────────────────────────────────────────────────
function BlockEditor:setStatus(text: string, isError: boolean)
	self.statusLabel.Text = text
	self.statusLabel.TextColor3 = isError and Color3.fromRGB(255, 130, 130) or Color3.fromRGB(150, 210, 165)
end

function BlockEditor:refreshMeta()
	local skill = self.skillState.get()
	if not skill then
		return
	end
	self.nameBox.Text = skill.title
	self.cooldownBox.Text = formatNumber(skill.cooldown)
	for slot = 1, 4 do
		local button = self.slotButtons[slot]
		local isCurrent = slot == self.skillState.currentSlot()
		button.BackgroundColor3 = isCurrent and Color3.fromRGB(70, 84, 130) or Color3.fromRGB(48, 50, 66)
	end
	self.listHeader.Text = string.format("내 블록 · 슬롯 %d", self.skillState.currentSlot())
	self:updateStats()
end

function BlockEditor:updateStats()
	local skill = self.skillState.get()
	if not skill then
		return
	end
	local ok, cleaned, errors = SkillValidator.validate(skill)
	local duration = cleaned and cleaned.duration or 0
	local steps = cleaned and cleaned.steps or 0
	self.statsLabel.Text = string.format("%d블록 · %.1f초 · %d스텝", #skill.blocks, duration, steps)
	if ok then
		self.statsLabel.TextColor3 = Color3.fromRGB(150, 210, 165)
		if #skill.blocks > 0 then
			self:setStatus(string.format("✅ 사용 가능한 스킬입니다 (예상 %.1f초)", duration), false)
		else
			self:setStatus("블록이 없습니다. 왼쪽 팔레트에서 추가하세요.", false)
		end
	else
		self.statsLabel.TextColor3 = Color3.fromRGB(255, 150, 150)
		self:setStatus("⚠ " .. (errors[1] or "확인이 필요합니다."), true)
	end
end

-- ── 파라미터 컨트롤 ──────────────────────────────────────────
function BlockEditor:createParamControl(block: any, index: number, param: any, parent: Frame)
	if param.depends then
		local current = block.params[param.depends.key]
		if current ~= param.depends.value then
			return false
		end
	end

	local cell = Ui.roundFrame({
		Size = UDim2.new(0.5, -3, 1, 0),
		BackgroundColor3 = Color3.fromRGB(32, 34, 44),
		BackgroundTransparency = 0.2,
		Parent = parent,
	})
	Ui.corner(cell, 6)

	Ui.text({
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(0.42, -10, 1, 0),
		Text = param.label,
		TextSize = 10,
		TextColor3 = Color3.fromRGB(168, 176, 195),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = cell,
	})

	local controlHolder = Ui.roundFrame({
		Position = UDim2.fromScale(0.42, 0),
		Size = UDim2.new(0.58, -6, 1, 0),
		BackgroundTransparency = 1,
		Parent = cell,
	})

	if param.kind == "number" then
		local box = Ui.new("TextBox", {
			Position = UDim2.fromOffset(0, 3),
			Size = UDim2.new(1, param.unit and -24 or -4, 0, 24),
			Text = formatNumber(tonumber(block.params[param.key]) or param.default),
			TextSize = 12,
			Font = Enum.Font.GothamBold,
			BackgroundColor3 = Color3.fromRGB(20, 21, 30),
			TextColor3 = Color3.fromRGB(240, 240, 250),
			ClearTextOnFocus = false,
			BorderSizePixel = 0,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = controlHolder,
		})
		Ui.corner(box, 6)
		if param.unit then
			Ui.text({
				Position = UDim2.new(1, -24, 0, 8),
				Size = UDim2.fromOffset(24, 14),
				Text = param.unit,
				TextSize = 9,
				TextColor3 = Color3.fromRGB(140, 148, 168),
				Parent = controlHolder,
			})
		end
		box.FocusLost:Connect(function()
			local value = tonumber(box.Text) or param.default
			value = math.clamp(value, param.min or 0, param.max or 100)
			if param.step and param.step > 0 then
				value = math.floor(value / param.step + 0.5) * param.step
			end
			self.skillState.setParam(index, param.key, value, false)
			box.Text = formatNumber(value)
		end)

	elseif param.kind == "slider" then
		Ui.text({
			Position = UDim2.fromOffset(0, 17),
			Size = UDim2.new(1, -2, 0, 12),
			Text = param.label,
			TextSize = 8,
			TextColor3 = Color3.fromRGB(120, 128, 148),
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = controlHolder,
		})
		local valueLabel = Ui.text({
			Position = UDim2.fromOffset(0, 2),
			Size = UDim2.new(1, -2, 0, 14),
			Text = formatNumber(tonumber(block.params[param.key]) or param.default) .. (param.unit or ""),
			TextSize = 10,
			TextColor3 = Color3.fromRGB(225, 230, 244),
			Parent = controlHolder,
		})
		local track = Ui.roundFrame({
			Position = UDim2.fromOffset(0, 22),
			Size = UDim2.new(1, -2, 0, 8),
			BackgroundColor3 = Color3.fromRGB(16, 17, 24),
			Parent = controlHolder,
		})
		Ui.corner(track, 5)
		local fill = Ui.roundFrame({
			Size = UDim2.fromScale(0.5, 1),
			BackgroundColor3 = Color3.fromRGB(110, 160, 240),
			Parent = track,
		})
		Ui.corner(fill, 5)

		local function applyFromX(x: number)
			local absolute = track.AbsolutePosition.X
			local width = math.max(track.AbsoluteSize.X, 1)
			local alpha = math.clamp((x - absolute) / width, 0, 1)
			local min = param.min or 0
			local max = param.max or 100
			local value = min + (max - min) * alpha
			if param.step and param.step > 0 then
				value = math.floor(value / param.step + 0.5) * param.step
			end
			value = math.clamp(value, min, max)
			fill.Size = UDim2.fromScale(alpha, 1)
			valueLabel.Text = formatNumber(value) .. (param.unit or "")
			self.skillState.setParam(index, param.key, value, false)
		end

		local min = param.min or 0
		local max = param.max or 100
		local value = tonumber(block.params[param.key]) or param.default
		local alpha = (max > min) and math.clamp((value - min) / (max - min), 0, 1) or 0
		fill.Size = UDim2.fromScale(alpha, 1)

		track.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				self.activeSlider = applyFromX
				applyFromX(input.Position.X)
			end
		end)

	elseif param.kind == "select" then
		local function labelOf(target: any): string
			for _, option in param.options or {} do
				if option.value == target then
					return option.label
				end
			end
			return tostring(target)
		end
		local button = Ui.button(labelOf(block.params[param.key]) .. "  ▾", {
			Position = UDim2.fromOffset(0, 3),
			Size = UDim2.new(1, -2, 0, 24),
			TextSize = 11,
			BackgroundColor3 = Color3.fromRGB(46, 50, 68),
			Parent = controlHolder,
		})
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.TextTruncate = Enum.TextTruncate.AtEnd
		button.MouseButton1Click:Connect(function()
			local entries = {}
			for _, option in param.options or {} do
				table.insert(entries, {
					label = option.label,
					selected = option.value == block.params[param.key],
					callback = function()
						self.skillState.setParam(index, param.key, option.value, true)
					end,
				})
			end
			self:openPopup(button, entries)
		end)

	elseif param.kind == "toggle" then
		local isOn = block.params[param.key] == true
		local button = Ui.button(isOn and "ON" or "OFF", {
			Position = UDim2.fromOffset(0, 3),
			Size = UDim2.new(1, -2, 0, 24),
			TextSize = 11,
			BackgroundColor3 = isOn and Color3.fromRGB(46, 116, 74) or Color3.fromRGB(56, 58, 72),
			Parent = controlHolder,
		})
		button.MouseButton1Click:Connect(function()
			self.skillState.setParam(index, param.key, not (block.params[param.key] == true), true)
		end)
	end

	return true
end

function BlockEditor:createRow(block: any, index: number, depth: number)
	local detail = BlockTypes.byId[block.id]
	if not detail then
		return
	end

	local visibleParams = {}
	for _, param in detail.params do
		if not param.depends or block.params[param.depends.key] == param.depends.value then
			table.insert(visibleParams, param)
		end
	end
	local paramRows = math.ceil(#visibleParams / 2)
	local height = ROW_BASE_HEIGHT + paramRows * PARAM_ROW_HEIGHT + 6
	local indent = depth * 16

	local row = Ui.roundFrame({
		Size = UDim2.new(1, 0, 0, height),
		BackgroundColor3 = Color3.fromRGB(32, 34, 46),
		BackgroundTransparency = 0.05,
		LayoutOrder = index,
		Parent = self.listScroll,
	})
	Ui.corner(row, 8)
	local stroke = Ui.stroke(row, categoryColor(detail.category), 1, 0.6)

	if depth > 0 then
		Ui.roundFrame({
			Position = UDim2.fromOffset(4 + indent - 8, 4),
			Size = UDim2.new(0, 2, 1, -8),
			BackgroundColor3 = Color3.fromRGB(130, 110, 210),
			BackgroundTransparency = 0.25,
			Parent = row,
		})
	end

	Ui.text({
		Position = UDim2.fromOffset(8 + indent, 4),
		Size = UDim2.fromOffset(26, 18),
		Text = tostring(index),
		TextSize = 12,
		Font = Enum.Font.GothamBlack,
		TextColor3 = Color3.fromRGB(140, 148, 168),
		Parent = row,
	})

	Ui.text({
		Position = UDim2.fromOffset(32 + indent, 3),
		Size = UDim2.new(0.62, -40 - indent, 0, 20),
		Text = string.format("%s %s", detail.icon, detail.label),
		TextSize = 13,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(240, 243, 250),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = row,
	})

	Ui.text({
		Position = UDim2.fromOffset(32 + indent, 21),
		Size = UDim2.new(1, -60 - indent, 0, 16),
		Text = BlockTypes.summary(block),
		TextSize = 10,
		TextColor3 = Color3.fromRGB(146, 154, 174),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = row,
	})

	local buttonHolder = Ui.roundFrame({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(86, 24),
		BackgroundTransparency = 1,
		Parent = row,
	})
	Ui.list(buttonHolder, Enum.FillDirection.Horizontal, 3, nil)

	local upButton = Ui.button("▲", { Size = UDim2.fromOffset(24, 22), TextSize = 10, BackgroundColor3 = Color3.fromRGB(46, 50, 68), Parent = buttonHolder })
	local downButton = Ui.button("▼", { Size = UDim2.fromOffset(24, 22), TextSize = 10, BackgroundColor3 = Color3.fromRGB(46, 50, 68), Parent = buttonHolder })
	local deleteButton = Ui.button("✕", { Size = UDim2.fromOffset(24, 22), TextSize = 10, BackgroundColor3 = Color3.fromRGB(96, 48, 48), Parent = buttonHolder })

	upButton.MouseButton1Click:Connect(function()
		self.skillState.moveBlock(index, -1)
	end)
	downButton.MouseButton1Click:Connect(function()
		self.skillState.moveBlock(index, 1)
	end)
	deleteButton.MouseButton1Click:Connect(function()
		self.skillState.removeBlock(index)
	end)

	if #visibleParams > 0 then
		local grid = Ui.roundFrame({
			Position = UDim2.fromOffset(8 + indent, ROW_BASE_HEIGHT - 2),
			Size = UDim2.new(1, -16 - indent, 0, paramRows * PARAM_ROW_HEIGHT),
			BackgroundTransparency = 1,
			Parent = row,
		})
		Ui.list(grid, Enum.FillDirection.Vertical, 2, nil)

		for rowIndex = 1, paramRows do
			local line = Ui.roundFrame({
				Size = UDim2.new(1, 0, 0, PARAM_ROW_HEIGHT - 2),
				BackgroundTransparency = 1,
				LayoutOrder = rowIndex,
				Parent = grid,
			})
			Ui.list(line, Enum.FillDirection.Horizontal, 6, nil)
			for column = 1, 2 do
				local param = visibleParams[(rowIndex - 1) * 2 + column]
				if param then
					self:createParamControl(block, index, param, line)
				end
			end
		end
	end

	table.insert(self.rows, { row = row, index = index })
	return row
end

function BlockEditor:rebuild()
	if not self.open then
		return
	end
	self:closePopup()
	for _, child in self.listScroll:GetChildren() do
		if child:IsA("Frame") or child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	self.rows = {}

	local skill = self.skillState.get()
	if not skill then
		return
	end

	if #skill.blocks == 0 then
		local empty = Ui.text({
			Size = UDim2.new(1, 0, 0, 96),
			Text = "아직 블록이 없습니다.\n왼쪽 팔레트에서 블록을 눌러 쌓아 보세요.\n(📦 샘플로 예시를 불러올 수도 있어요)",
			TextSize = 12,
			TextColor3 = Color3.fromRGB(140, 148, 168),
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			LayoutOrder = 0,
			Parent = self.listScroll,
		})
	end

	local depths = BlockTypes.depths(skill.blocks)
	for index, block in skill.blocks do
		self:createRow(block, index, depths[index] or 0)
	end

	self:refreshMeta()
end

-- ── 디버그 표시 ──────────────────────────────────────────────
function BlockEditor:onDebug(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if payload.kind == "block" then
		self:highlight(payload.index, payload.blockId)
	elseif payload.kind == "info" then
		if payload.error then
			self.runningLabel.Text = "오류"
			self.runningLabel.TextColor3 = Color3.fromRGB(255, 120, 120)
			self.infoLabel.Text = tostring(payload.error)
		elseif payload.debug ~= nil then
			self.infoLabel.Text = payload.debug and "디버그 표시가 켜졌습니다." or "디버그 표시가 꺼졌습니다."
		elseif payload.saved then
			self.infoLabel.Text = string.format("슬롯 %d 저장됨: %s", payload.saved, tostring(payload.title))
		else
			self.infoLabel.Text = string.format(
				"스킬: %s\n블록 %d개 · 예상 %.1f초 · %d스텝\n%s",
				tostring(payload.title),
				payload.blocks or 0,
				payload.duration or 0,
				payload.steps or 0,
				payload.test and "테스트 발동" or "슬롯 발동"
			)
		end
	end
end

function BlockEditor:highlight(index: number?, blockId: string?)
	local skill = self.skillState.get()
	local blocks = skill and skill.blocks or {}
	for _, entry in self.rows do
		local block = blocks[entry.index]
		local detail = block and BlockTypes.byId[block.id]
		entry.row.BackgroundColor3 = detail and Color3.fromRGB(32, 34, 46) or Color3.fromRGB(32, 34, 46)
	end

	if index and index > 0 then
		self.runningLabel.Text = string.format("%d번 블록", index)
		self.runningLabel.TextColor3 = Color3.fromRGB(255, 220, 140)
	end

	for _, entry in self.rows do
		if entry.index == index then
			entry.row.BackgroundColor3 = Color3.fromRGB(98, 80, 22)
			local target = entry.row.AbsolutePosition.Y - self.listScroll.AbsolutePosition.Y
			if target < 0 or target > self.listScroll.AbsoluteSize.Y - 60 then
				local canvasY = self.listScroll.CanvasPosition.Y
				local tween = TweenService:Create(self.listScroll, TweenInfo.new(0.18), {
					CanvasPosition = Vector2.new(0, math.max(0, canvasY + target - 40)),
				})
				tween:Play()
			end
			return
		end
	end
end

return BlockEditor
