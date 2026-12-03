--!nonstrict
--[[
	🦖 HUD — 거리/코인/최고기록, 스킬 쿨다운, 모바일 버튼, 시작·게임오버 화면

	PC: 하단 버튼을 눌러도 되고 키보드로도 된다. 모바일: 화면 아래 버튼이 전부.
	게임오버 후 0.2초만 지나면 스페이스/버튼으로 즉시 재시작.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local Hud = {}
Hud.__index = Hud

local FONT_BLACK = Enum.Font.GothamBlack
local FONT_BOLD = Enum.Font.GothamBold
local FONT_MEDIUM = Enum.Font.GothamMedium

local COL_BG = Color3.fromRGB(14, 16, 26)
local COL_PANEL = Color3.fromRGB(24, 27, 40)
local COL_ACCENT = Color3.fromRGB(120, 235, 255)
local COL_GOLD = Color3.fromRGB(255, 212, 60)
local COL_TEXT = Color3.fromRGB(238, 242, 255)
local COL_DIM = Color3.fromRGB(150, 160, 186)
local COL_DANGER = Color3.fromRGB(255, 92, 120)

local function new(class: string, props: any, parent: Instance?): any
	local instance = Instance.new(class)
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function corner(radius: number, parent: Instance)
	new("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function stroke(color: Color3, thickness: number, parent: Instance, transparency: number?)
	local ui = new("UIStroke", { Color = color, Thickness = thickness, Transparency = transparency or 0 }, parent)
	ui.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return ui
end

local function label(text: string, size: UDim2, position: UDim2, font: Enum.Font, textSize: number, color: Color3, parent: Instance): TextLabel
	return new("TextLabel", {
		Text = text,
		Size = size,
		Position = position,
		BackgroundTransparency = 1,
		Font = font,
		TextSize = textSize,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
	}, parent)
end

function Hud.new(): any
	local self = setmetatable({}, Hud)
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "RunnerHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = player:WaitForChild("PlayerGui")

	self.gui = gui
	self.onJump = nil
	self.onSlide = nil
	self.onSkill = nil
	self.onStart = nil
	self.onRestart = nil
	self.restartAt = math.huge
	self.started = false

	self:_buildHud()
	self:_buildStart()
	self:_buildGameOver()
	self:setStats(0, 0, 0, 0)

	return self
end

-- ── 인게임 HUD ──────────────────────────────────────────
function Hud:_buildHud()
	local gui = self.gui

	local topLeft = new("Frame", {
		Size = UDim2.fromOffset(420, 108),
		Position = UDim2.new(0, 26, 0, 22),
		BackgroundTransparency = 1,
	}, gui)

	local distancePanel = new("Frame", {
		Size = UDim2.fromOffset(258, 92),
		BackgroundColor3 = COL_BG,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	}, topLeft)
	corner(18, distancePanel)
	stroke(COL_ACCENT, 2, distancePanel, 0.35)

	self.distanceLabel = label("0 m", UDim2.fromOffset(240, 52), UDim2.fromOffset(16, 8), FONT_BLACK, 44, COL_TEXT, distancePanel)
	self.distanceLabel.TextXAlignment = Enum.TextXAlignment.Left

	self.bestLabel = label("최고 0 m", UDim2.fromOffset(230, 22), UDim2.fromOffset(18, 60), FONT_MEDIUM, 16, COL_DIM, distancePanel)

	local speedBarBg = new("Frame", {
		Size = UDim2.fromScale(1, 0.16),
		Position = UDim2.fromScale(0, 0.86),
		BackgroundColor3 = Color3.fromRGB(48, 54, 76),
		BorderSizePixel = 0,
	}, distancePanel)
	corner(8, speedBarBg)
	self.speedFill = new("Frame", {
		Size = UDim2.fromScale(0.15, 1),
		BackgroundColor3 = COL_ACCENT,
		BorderSizePixel = 0,
	}, speedBarBg)
	corner(8, self.speedFill)

	local coinPanel = new("Frame", {
		Size = UDim2.fromOffset(150, 64),
		Position = UDim2.fromOffset(276, 6),
		BackgroundColor3 = COL_BG,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	}, topLeft)
	corner(18, coinPanel)
	stroke(COL_GOLD, 2, coinPanel, 0.4)
	self.coinLabel = label("🪙 0", UDim2.fromOffset(126, 60), UDim2.fromOffset(16, 2), FONT_BLACK, 28, COL_GOLD, coinPanel)

	-- 스킬 버튼
	local skillBar = new("Frame", {
		Size = UDim2.fromOffset(360, 96),
		Position = UDim2.new(0, 26, 1, -122),
		BackgroundTransparency = 1,
	}, gui)
	self.skillButtons = {}
	local keys = { "dash", "barrier", "superJump" }
	for index, key in keys do
		local def = Config.Skills[key]
		local button = new("TextButton", {
			Size = UDim2.fromOffset(88, 88),
			Position = UDim2.fromOffset((index - 1) * 98, 4),
			BackgroundColor3 = COL_PANEL,
			BackgroundTransparency = 0.15,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
		}, skillBar)
		corner(20, button)
		stroke(def.color, 2, button, 0.25)

		local cover = new("Frame", {
			Size = UDim2.fromScale(1, 0),
			Position = UDim2.fromScale(0, 1),
			AnchorPoint = Vector2.new(0, 1),
			BackgroundColor3 = Color3.fromRGB(6, 8, 14),
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, button)
		corner(20, cover)

		local emoji = label(def.emoji, UDim2.fromOffset(88, 44), UDim2.fromOffset(0, 8), FONT_BLACK, 30, Color3.fromRGB(255, 255, 255), button)
		emoji.TextXAlignment = Enum.TextXAlignment.Center
		emoji.ZIndex = 3

		local nameLabel = label(def.name, UDim2.fromOffset(88, 18), UDim2.fromOffset(0, 50), FONT_BOLD, 13, COL_TEXT, button)
		nameLabel.TextXAlignment = Enum.TextXAlignment.Center
		nameLabel.ZIndex = 3

		local keyLabel = label(def.hint, UDim2.fromOffset(88, 16), UDim2.fromOffset(0, 68), FONT_MEDIUM, 12, COL_DIM, button)
		keyLabel.TextXAlignment = Enum.TextXAlignment.Center
		keyLabel.ZIndex = 3

		button.Activated:Connect(function()
			if self.onSkill then
				self.onSkill(key)
			end
		end)
		self.skillButtons[key] = { button = button, cover = cover, def = def }
	end

	-- 점프 / 슬라이드 (모바일 + 마우스)
	local jumpButton = new("TextButton", {
		Size = UDim2.fromOffset(124, 124),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -30, 1, -30),
		BackgroundColor3 = Color3.fromRGB(70, 210, 190),
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Text = "점프",
		Font = FONT_BLACK,
		TextSize = 30,
		TextColor3 = Color3.fromRGB(12, 30, 28),
		AutoButtonColor = true,
	}, gui)
	corner(62, jumpButton)
	stroke(Color3.fromRGB(190, 255, 245), 3, jumpButton, 0.2)

	local slideButton = new("TextButton", {
		Size = UDim2.fromOffset(100, 100),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -168, 1, -40),
		BackgroundColor3 = Color3.fromRGB(120, 140, 255),
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		Text = "슬라이드",
		Font = FONT_BLACK,
		TextSize = 19,
		TextColor3 = Color3.fromRGB(16, 18, 34),
		AutoButtonColor = true,
	}, gui)
	corner(50, slideButton)
	stroke(Color3.fromRGB(200, 210, 255), 3, slideButton, 0.2)

	-- 슬라이드는 "누르고 있는 동안"
	local slideDown = false
	local function setSlide(value: boolean)
		if slideDown == value then
			return
		end
		slideDown = value
		if self.onSlide then
			self.onSlide(value)
		end
	end
	slideButton.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			setSlide(true)
		end
	end)
	slideButton.InputEnded:Connect(function()
		setSlide(false)
	end)
	slideButton.MouseLeave:Connect(function()
		setSlide(false)
	end)
	slideButton.Activated:Connect(function()
		setSlide(true)
		task.delay(0.18, function()
			setSlide(false)
		end)
	end)

	local function doJump()
		self.lastJumpAt = os.clock()
		if self.onJump then
			self.onJump()
		end
	end
	jumpButton.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			doJump()
		end
	end)
	jumpButton.Activated:Connect(function()
		-- 터치가 아닌 경로(게임패드/스크립트)에서도 동작
		if not (self.lastJumpAt and os.clock() - self.lastJumpAt < 0.08) then
			doJump()
		end
	end)

	self.jumpButton = jumpButton
	self.slideButton = slideButton
	self.hudRoot = topLeft

	self.toast = label("", UDim2.fromOffset(600, 40), UDim2.new(0.5, -300, 0, 150), FONT_BLACK, 26, COL_ACCENT, gui)
	self.toast.TextXAlignment = Enum.TextXAlignment.Center
	self.toast.TextTransparency = 1
end

-- ── 시작 화면 ───────────────────────────────────────────
function Hud:_buildStart()
	local gui = self.gui
	local overlay = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COL_BG,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = 20,
	}, gui)
	self.startOverlay = overlay

	local panel = new("Frame", {
		Size = UDim2.fromOffset(620, 520),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = COL_PANEL,
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		ZIndex = 21,
	}, overlay)
	corner(28, panel)
	stroke(COL_ACCENT, 2, panel, 0.5)

	local title = label("🦖 무한 파쿠르 러너", UDim2.fromOffset(560, 64), UDim2.fromOffset(30, 26), FONT_BLACK, 44, COL_TEXT, panel)
	title.TextXAlignment = Enum.TextXAlignment.Center

	local sub = label("R6 관절 프로시저럴 애니메이션 · 2D 횡스크롤 · 무한 모드", UDim2.fromOffset(560, 24), UDim2.fromOffset(30, 92), FONT_MEDIUM, 16, COL_DIM, panel)
	sub.TextXAlignment = Enum.TextXAlignment.Center

	local guideLines = {
		"SPACE / ↑  점프   ·   공중에서 한 번 더 = 더블 점프(앞구르기)",
		"S / ↓ / C  슬라이드   ·   낮은 레이저·드론 밑을 통과",
		"벽에 붙어 SPACE  벽차기   ·   높은 벽과 Z자 굴뚝을 올라간다",
		"Q / 1  하이퍼 대쉬     E / 2  배리어     R / 3  슈퍼 점프",
	}
	for index, line in guideLines do
		local row = label(line, UDim2.fromOffset(560, 26), UDim2.fromOffset(40, 132 + (index - 1) * 30), FONT_MEDIUM, 16, COL_TEXT, panel)
		row.TextXAlignment = Enum.TextXAlignment.Left
	end

	local bestFrame = new("Frame", {
		Size = UDim2.fromOffset(560, 54),
		Position = UDim2.fromOffset(30, 262),
		BackgroundColor3 = COL_BG,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
	}, panel)
	corner(14, bestFrame)
	self.startBest = label("최고 기록 0 m · 보유 코인 0", UDim2.fromOffset(530, 50), UDim2.fromOffset(16, 2), FONT_BOLD, 18, COL_GOLD, bestFrame)

	self.boardLabel = label("", UDim2.fromOffset(560, 96), UDim2.fromOffset(34, 326), FONT_MEDIUM, 15, COL_DIM, panel)

	local startButton = new("TextButton", {
		Size = UDim2.fromOffset(420, 74),
		Position = UDim2.new(0.5, -210, 1, -96),
		BackgroundColor3 = COL_ACCENT,
		BorderSizePixel = 0,
		Text = "SPACE 또는 탭해서 출발",
		Font = FONT_BLACK,
		TextSize = 26,
		TextColor3 = Color3.fromRGB(8, 24, 30),
		ZIndex = 22,
	}, panel)
	corner(20, startButton)
	stroke(Color3.fromRGB(220, 255, 255), 3, startButton, 0.3)

	startButton.Activated:Connect(function()
		self:hideStart()
		if self.onStart then
			self.onStart()
		end
	end)
	self.startButton = startButton

	-- 살짝 떠 있는 느낌
	local tween = TweenService:Create(startButton, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		Position = UDim2.new(0.5, -210, 1, -108),
	})
	tween:Play()
end

-- ── 게임오버 화면 ───────────────────────────────────────
function Hud:_buildGameOver()
	local gui = self.gui
	local overlay = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(8, 10, 18),
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 30,
	}, gui)
	self.overOverlay = overlay

	local panel = new("Frame", {
		Size = UDim2.fromOffset(560, 430),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = COL_PANEL,
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		ZIndex = 31,
	}, overlay)
	corner(28, panel)
	stroke(COL_DANGER, 2, panel, 0.35)

	local title = label("GAME OVER", UDim2.fromOffset(500, 70), UDim2.fromOffset(30, 22), FONT_BLACK, 52, COL_DANGER, panel)
	title.TextXAlignment = Enum.TextXAlignment.Center

	self.overDistance = label("0 m", UDim2.fromOffset(500, 84), UDim2.fromOffset(30, 96), FONT_BLACK, 64, COL_TEXT, panel)
	self.overDistance.TextXAlignment = Enum.TextXAlignment.Center

	self.overNew = label("", UDim2.fromOffset(500, 30), UDim2.fromOffset(30, 176), FONT_BLACK, 22, COL_GOLD, panel)
	self.overNew.TextXAlignment = Enum.TextXAlignment.Center

	self.overDetail = label("", UDim2.fromOffset(500, 28), UDim2.fromOffset(30, 214), FONT_MEDIUM, 18, COL_DIM, panel)
	self.overDetail.TextXAlignment = Enum.TextXAlignment.Center

	local restart = new("TextButton", {
		Size = UDim2.fromOffset(420, 74),
		Position = UDim2.new(0.5, -210, 1, -104),
		BackgroundColor3 = COL_ACCENT,
		BorderSizePixel = 0,
		Text = "SPACE / R 다시 달리기",
		Font = FONT_BLACK,
		TextSize = 26,
		TextColor3 = Color3.fromRGB(8, 24, 30),
		ZIndex = 32,
	}, panel)
	corner(20, restart)
	stroke(Color3.fromRGB(220, 255, 255), 3, restart, 0.3)
	restart.Activated:Connect(function()
		if os.clock() < self.restartAt then
			return
		end
		self:hideGameOver()
		if self.onRestart then
			self.onRestart()
		end
	end)
	self.restartButton = restart
end

-- ── 갱신 API ────────────────────────────────────────────
function Hud:setStats(distanceMeters: number, coins: number, bestMeters: number, speedRatio: number)
	self.distanceLabel.Text = string.format("%d m", math.floor(distanceMeters))
	self.coinLabel.Text = string.format("🪙 %d", coins)
	self.bestLabel.Text = string.format("최고 %d m", math.floor(bestMeters))
	self.speedFill.Size = UDim2.fromScale(math.clamp(speedRatio, 0.05, 1), 1)
end

function Hud:updateSkills(skills: any)
	for key, entry in self.skillButtons do
		local charge = skills:charge(key)
		entry.cover.Size = UDim2.fromScale(1, 1 - charge)
		local ready = charge >= 1
		entry.button.BackgroundTransparency = ready and 0.1 or 0.45
	end
end

function Hud:setBestText(meters: number, coins: number)
	self.startBest.Text = string.format("최고 기록 %d m · 보유 코인 %d", math.floor(meters), coins)
end

function Hud:setLeaderboard(rows: { any })
	if not rows or #rows == 0 then
		self.boardLabel.Text = ""
		return
	end
	local lines = { "🏆 오늘의 상위 기록" }
	for index = 1, math.min(5, #rows) do
		local row = rows[index]
		table.insert(lines, string.format("%d. %s — %d m", index, tostring(row.name or "?"), tonumber(row.distance) or 0))
	end
	self.boardLabel.Text = table.concat(lines, "\n")
end

function Hud:toast(text: string, color: Color3?)
	self.toast.Text = text
	self.toast.TextColor3 = color or COL_ACCENT
	self.toast.TextTransparency = 0
	TweenService:Create(self.toast, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.5), {
		TextTransparency = 1,
	}):Play()
end

function Hud:showStart()
	self.startOverlay.Visible = true
	self.started = false
end

function Hud:hideStart()
	self.startOverlay.Visible = false
	self.started = true
end

function Hud:showGameOver(stats: any)
	self.overOverlay.Visible = true
	self.overDistance.Text = string.format("%d m", math.floor(stats.meters))
	self.overDetail.Text = string.format("최고 %d m · 이번 코인 +%d · 보유 %d", math.floor(stats.best), stats.coins, stats.totalCoins or stats.coins)
	self.overNew.Text = stats.isRecord and "🎉 NEW RECORD!" or ""
	self.restartAt = os.clock() + 0.2
	self.overOverlay.BackgroundTransparency = 0.75
	TweenService:Create(self.overOverlay, TweenInfo.new(0.25), { BackgroundTransparency = 0.45 }):Play()
end

function Hud:hideGameOver()
	self.overOverlay.Visible = false
end

function Hud:isGameOverVisible(): boolean
	return self.overOverlay.Visible
end

function Hud:setHudVisible(visible: boolean)
	self.hudRoot.Visible = visible
	for _, entry in self.skillButtons do
		entry.button.Visible = visible
	end
	self.jumpButton.Visible = visible
	self.slideButton.Visible = visible
end

return Hud
