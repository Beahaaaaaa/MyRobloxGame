--!nonstrict
--[[
	🦖 러너 컨트롤러 — 게임 루프 전체를 조립한다.

	 ready  : 시작 화면, 캐릭터가 제자리에서 숨쉬기
	 running: 클라이언트 60fps 물리 + 애니메이션 + 카메라 + 청크 스트리밍
	 over   : 즉시 결과창, SPACE/R 로 0.2초 뒤 바로 재시작
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local RunnerWorld = require(Shared.RunnerWorld)
local Physics = require(Shared.RunnerPhysics)
local Skills = require(Shared.SkillState)
local Remotes = require(Shared.Remotes)

local Hud = require(script:WaitForChild("Hud"))
local Input = require(script:WaitForChild("InputController"))
local ChunkRenderer = require(script:WaitForChild("ChunkRenderer"))
local RunnerRig = require(script:WaitForChild("RunnerRig"))
local ProceduralAnimator = require(script:WaitForChild("ProceduralAnimator"))
local CameraController = require(script:WaitForChild("CameraController"))
local Vfx = require(script:WaitForChild("Vfx"))
local SkyController = require(script:WaitForChild("SkyController"))

local Controller = {}
Controller.__index = Controller

local function newSeed(): number
	return math.floor((os.clock() * 7919 + tick()) % 99991) + 17
end

function Controller.new(): any
	local self = setmetatable({}, Controller)
	self.hud = Hud.new()
	self.renderer = ChunkRenderer.new()
	self.rig = RunnerRig.new(workspace)
	self.rigSource = "dino"
	self.animator = ProceduralAnimator.new(self.rig)
	self.camera = CameraController.new()
	self.vfx = Vfx.new()
	self.sky = SkyController.new()
	self.input = Input.new()
	self.skills = Skills.new()

	self.best = 0
	self.totalCoins = 0
	self.phase = "ready"
	self.ghostTimer = 0
	self.overAt = 0
	self.remotes = nil

	self:_wire()
	self:_connectRemotes()
	self:_requestAvatar()
	self:_newRun(true)
	return self
end

-- ── 내 로블록스 R6 아바타 ────────────────────────────────
-- 서버가 HumanoidDescription 으로 만든 R6 템플릿을 받아 복제한다.
-- 오기 전까지는 기본 공룡 더미로 바로 달리고, 도착하면 같은 자리에서 갈아끼운다.
function Controller:_requestAvatar()
	task.spawn(function()
		local okRemote, remote = pcall(Remotes.get, "Avatar")
		local okRequest, request = pcall(Remotes.get, "AvatarRequest")
		if not okRemote or not okRequest or not remote or not request then
			return
		end
		self.avatarRemote = remote
		self.avatarRequest = request
		remote.OnClientEvent:Connect(function(template, source)
			self:_useAvatar(template, source)
		end)
		request:FireServer()
	end)
end

function Controller:_useAvatar(template: any, source: string?)
	if self.rigSource == "avatar" then
		return
	end
	local ok, rig = pcall(function()
		return RunnerRig.fromModel(template, workspace)
	end)
	if not ok or not rig then
		self.avatarTries = (self.avatarTries or 0) + 1
		if self.avatarTries <= 2 and self.avatarRequest then
			task.delay(2, function()
				pcall(function()
					self.avatarRequest:FireServer()
				end)
			end)
		end
		return
	end

	local previous = self.rig
	local cframe = previous.root.CFrame
	-- 대쉬 잔상 / 배리어 발광 상태를 그대로 이어받는다
	if previous.trail and previous.trail.Enabled then
		rig:setTrail(true)
	end
	if previous.highlight and previous.highlight.Enabled then
		rig:setGlow(true, previous.highlight.FillColor)
	end

	self.rig = rig
	self.rigSource = "avatar"
	self.animator:setRig(rig)
	rig:setRootCFrame(cframe)
	self.animator:apply()
	previous:destroy()

	if source == "user" then
		self.hud:toast("내 아바타로 달린다! 🦖")
	end
end

function Controller:_wire()
	self.hud.onJump = function()
		self.input:queueJump()
	end
	self.hud.onSlide = function(held: boolean)
		self.input.slideHeld = held
	end
	self.hud.onSkill = function(key: string)
		table.insert(self.input.skillQueue, key)
	end
	self.hud.onStart = function()
		self:_start()
	end
	self.hud.onRestart = function()
		self:_restart()
	end
end

function Controller:_connectRemotes()
	task.spawn(function()
		local ok, submit = pcall(Remotes.get, "SubmitRun")
		if not ok or not submit then
			return
		end
		self.remotes = {
			submit = submit,
			result = Remotes.get("RunResult"),
			board = Remotes.get("Leaderboard"),
		}
		self.remotes.result.OnClientEvent:Connect(function(payload)
			if type(payload) ~= "table" then
				return
			end
			local bestMeters = (tonumber(payload.best) or 0) / Config.STUDS_PER_METER
			self.best = bestMeters
			self.totalCoins = tonumber(payload.coins) or self.totalCoins
			self.hud:setBestText(bestMeters, self.totalCoins)
			self.hud:setStats(self.state.distance / Config.STUDS_PER_METER, math.floor(self.state.coins), self.best, 0.2)
		end)
		self.remotes.board.OnClientEvent:Connect(function(rows)
			self.hud:setLeaderboard(rows)
		end)
	end)
end

function Controller:_newRun(showStart: boolean)
	local seed = newSeed()
	if self.world then
		self.renderer:clear()
	end
	self.world = RunnerWorld.new(seed)
	self.state = Physics.newState(Config.Runner.StartX, 0)
	self.skills:reset()
	self.animator:reset()
	self.pendingCoins = self.state.coins
	self.ghostTimer = 0
	self.phase = showStart and "ready" or "running"
	self.overAt = 0

	self.renderer:sync(self.world, self.state.x, os.clock())
	self.camera:snap(self.state.x, self.state.y)
	self.rig:setTrail(false)
	self.rig:setGlow(false)
	self.hud:hideGameOver()
	if showStart then
		self.hud:showStart()
	else
		self.hud:hideStart()
	end
	self.hud:setStats(0, 0, self.best, 0.1)
end

function Controller:_start()
	if self.phase == "running" then
		return
	end
	self.phase = "running"
	self.hud:hideStart()
	self.hud:toast("출발! 🦖")
	self.camera:kick(0.3)
end

function Controller:_restart()
	self:_newRun(false)
	self.phase = "running"
	self.hud:toast("다시 달린다!")
end

-- ── 이벤트 처리 ─────────────────────────────────────────
function Controller:_handleEvents(events: { any })
	local state = self.state
	for _, event in events do
		local kind = event.type
		if kind == "jump" then
			self.vfx:dust(Vector3.new(state.x, state.y + 0.4, 0), nil, 6)
		elseif kind == "doubleJump" then
			self.animator:doubleJump()
			self.vfx:ring(Vector3.new(state.x, state.y + 2, 0), Color3.fromRGB(150, 220, 255), 5)
			self.vfx:sparkle(Vector3.new(state.x, state.y + 2, 0), Color3.fromRGB(180, 240, 255), 10)
		elseif kind == "wallJump" then
			self.animator:wallKick()
			self.vfx:dust(Vector3.new(state.x, state.y + 2.4, 0), Color3.fromRGB(210, 220, 240), 10)
			self.camera:kick(0.25)
		elseif kind == "land" then
			self.animator:land(event.impact or 60)
			self.vfx:dust(Vector3.new(state.x, state.y + 0.3, 0), nil, 8)
			self.camera:kick(math.clamp((event.impact or 60) / 260, 0.1, 0.8))
		elseif kind == "pad" then
			self.vfx:ring(Vector3.new(state.x, state.y, 0), Config.Palette.pad, 7)
			self.vfx:sparkle(Vector3.new(state.x, state.y + 1, 0), Config.Palette.pad, 14)
			self.camera:kick(0.5)
			self.hud:toast("점프 패드!", Config.Palette.pad)
		elseif kind == "slide" then
			self.vfx:dust(Vector3.new(state.x - 1, state.y + 0.3, 0), nil, 7)
		elseif kind == "smash" then
			local block = event.block
			self.vfx:smash(Vector3.new(state.x + 2, state.y + 2.4, 0), nil)
			self.camera:kick(0.45)
		elseif kind == "blocked" then
			if self.skills:absorb() then
				self.hud:toast("🛡️ 배리어가 막았다!", Config.Skills.barrier.color)
				self.vfx:ring(Vector3.new(state.x, state.y + 2.5, 0), Config.Skills.barrier.color, 9)
			end
		elseif kind == "coins" then
			self.vfx:sparkle(Vector3.new(state.x, state.y + 2.5, 0), Config.Palette.coin, 6)
		elseif kind == "death" then
			self:_die(event.reason)
		end
	end
end

function Controller:_die(reason: string)
	if self.phase ~= "running" then
		return
	end
	self.phase = "over"
	self.overAt = os.clock()
	self.camera:kick(1.8)
	self.rig:setTrail(false)
	self.rig:setGlow(false)
	local position = Vector3.new(self.state.x, self.state.y + 2.4, 0)
	self.vfx:smash(position, Color3.fromRGB(255, 120, 110))
	self.vfx:dust(position, nil, 16)

	local meters = self.state.distance / Config.STUDS_PER_METER
	local isRecord = meters > self.best
	self.hud:showGameOver({
		meters = meters,
		best = self.best,
		coins = math.floor(self.state.coins),
		totalCoins = self.totalCoins,
		isRecord = isRecord,
	})

	if self.remotes then
		pcall(function()
			self.remotes.submit:FireServer(self.state.distance, math.floor(self.state.coins))
		end)
	end
end

function Controller:_placeRig(lift: number)
	local x = self.state.x
	local y = self.state.y + (self.rig.groundOffset or 3) + (lift or 0)
	self.rig:setRootCFrame(CFrame.lookAt(Vector3.new(x, y, 0), Vector3.new(x + 1, y, 0)))
end

-- ── 프레임 ─────────────────────────────────────────────
function Controller:_updateReady(dt: number)
	local lift = self.animator:update(dt, { state = self.state, speed = 0, dashing = false })
	self:_placeRig(lift)
	self.camera:update(dt, self.state.x, self.state.y, 0, false)
	self.renderer:sync(self.world, self.state.x, os.clock())
	self.sky:update(0)
	self.hud:updateSkills(self.skills)
	self.hud:setStats(0, 0, self.best, 0.12)

	if self.input:consumeJump() then
		self:_start()
	end
end

function Controller:_updateRunning(dt: number)
	-- 스킬 입력
	local key = self.input:consumeSkill()
	if key then
		local ok, message = self.skills:use(key, self.state, self.world)
		if ok then
			self.hud:toast(message or "")
			self.camera:kick(0.45)
			local position = Vector3.new(self.state.x, self.state.y + 2.6, 0)
			if key == "dash" then
				self.vfx:ring(position, Config.Skills.dash.color, 6)
			elseif key == "barrier" then
				self.vfx:ring(position, Config.Skills.barrier.color, 14)
				-- 앞 장애물이 부서지는 이펙트
				for offset = 4, Config.Skills.barrier.weaponReach, 6 do
					self.vfx:sparkle(Vector3.new(self.state.x + offset, self.state.y + 2, 0), Config.Skills.barrier.color, 4)
				end
			elseif key == "superJump" then
				self.vfx:ring(position, Config.Skills.superJump.color, 10)
			end
		end
	end

	local mods = self.skills:mods()
	local jump = self.input:consumeJump()
	local events = Physics.step(self.state, dt * mods.timeScale, {
		jump = jump,
		slide = self.input.slideHeld,
	}, self.world, mods)
	self:_handleEvents(events)
	self.skills:update(dt)

	if self.phase ~= "running" then
		return
	end

	mods = self.skills:mods()
	local speed = Physics.currentSpeed(self.state, mods.speedMul)
	local ratio = math.clamp((speed - Config.Runner.BaseSpeed) / (Config.Runner.MaxSpeed - Config.Runner.BaseSpeed), 0, 1)
	local lift = self.animator:update(dt * mods.timeScale, { state = self.state, speed = speed, dashing = mods.dashing })
	self:_placeRig(lift)

	-- 대쉬 잔상 / 발광
	self.rig:setTrail(mods.dashing)
	self.rig:setGlow(mods.barrierUp or mods.dashing, mods.barrierUp and Config.Skills.barrier.color or Config.Skills.dash.color)
	if mods.dashing then
		self.ghostTimer -= dt
		if self.ghostTimer <= 0 then
			self.ghostTimer = 0.055
			self.vfx:ghost(self.rig.model, Config.Skills.dash.color)
		end
	else
		self.ghostTimer = 0
	end

	self.camera:update(dt, self.state.x, self.state.y, ratio, false)
	self.renderer:sync(self.world, self.state.x, os.clock())
	self.world:cleanup(self.state.x)
	self.sky:update(self.state.distance)

	local meters = self.state.distance / Config.STUDS_PER_METER
	self.hud:setStats(meters, math.floor(self.state.coins), self.best, 0.12 + ratio * 0.88)
	self.hud:updateSkills(self.skills)
end

function Controller:_updateOver(dt: number)
	local lift = self.animator:update(dt, { state = self.state, speed = 0, dashing = false })
	self:_placeRig(lift)
	self.camera:update(dt, self.state.x, self.state.y, 0, true)
	self.renderer:sync(self.world, self.state.x, os.clock())
	self.hud:updateSkills(self.skills)

	if os.clock() > self.overAt + 0.2 then
		local restart = self.input:consumeJump()
		if not restart then
			local key = self.input:consumeSkill()
			restart = key ~= nil
		end
		if restart then
			self:_restart()
		end
	end
end

function Controller:start()
	local last = os.clock()
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local dt = math.min(now - last, 1 / 20)
		last = now

		if self.phase == "ready" then
			self:_updateReady(dt)
		elseif self.phase == "running" then
			self:_updateRunning(dt)
		else
			self:_updateOver(dt)
		end
		self.input:clearFrame()
	end)
end

return Controller
