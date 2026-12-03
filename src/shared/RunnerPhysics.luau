--!nonstrict
--[[
	🦖 러너 물리 — 순수 Luau (Roblox API 없음)

	클라이언트가 60fps 로 돌리는 "진짜" 이동 계산. 서버는 결과(거리/코인)만 받는다.
	  · 달리기: 거리에 따라 최고 속도까지 가속
	  · 점프 / 더블 점프 / 점프 패드
	  · 슬라이드: 히트박스를 5 → 2.3 으로 낮춰 낮은 레이저 밑을 통과
	  · 벽타기: 벽에 붙으면 천천히 미끄러지고, 점프하면 차고 올라간다
	      - wallMode "vault"  : 앞벽을 짚고 위로 차오른다 (높은 벽 넘기)
	      - wallMode "bounce" : 반대쪽 벽으로 튕겨 나간다 (Z자 굴뚝 등반)
	  · 대쉬 중에는 장애물을 부수고 관통한다

	테스트(tests/run_tests.luau)가 이 모듈만으로 봇을 달려 코스가 클리어 가능한지 검증한다.
]]

local Config = require(if script then script.Parent.Config else "./Config")

local R = Config.Runner
local RUNNER_HEIGHT = Config.RUNNER_HEIGHT
local RUNNER_WIDTH = Config.RUNNER_WIDTH

local Physics = {}

function Physics.newState(x: number?, y: number?): any
	return {
		x = x or R.StartX,
		y = y or 0,
		vy = 0,
		vx = 0,
		onGround = true,
		wasOnGround = true,
		jumps = 0,
		sliding = false,
		slideTimer = 0,
		slideCooldown = 0,
		wallContact = 0, -- +1: 앞(오른쪽) 벽, -1: 뒤(왼쪽) 벽, 0: 없음
		wallTimer = 99,
		wallBlock = nil,
		wallLock = 0,
		dead = false,
		distance = 0,
		coins = 0,
		time = 0,
		airTime = 0,
		lastLandImpact = 0,
		events = {},
	}
end

function Physics.currentSpeed(state: any, speedMul: number?): number
	local speed = math.min(R.MaxSpeed, R.BaseSpeed + math.max(0, state.distance) * R.SpeedPerStud)
	speed *= speedMul or 1
	if state.sliding then
		speed *= R.SlideSpeedMul
	end
	return speed
end

function Physics.height(state: any): number
	return state.sliding and R.SlideHeight or RUNNER_HEIGHT
end

function Physics.step(state: any, dt: number, input: any, world: any, mods: any?): { any }
	local events = {}
	state.events = events
	if state.dead then
		return events
	end
	mods = mods or {}
	dt = math.max(0, math.min(dt, 1 / 30))
	state.time += dt

	local speedMul = mods.speedMul or 1
	local invincible = mods.invincible == true
	local breaker = mods.breaker == true
	local halfW = RUNNER_WIDTH * 0.5

	-- ── 타이머 ──────────────────────────────────────────
	if state.slideCooldown > 0 then
		state.slideCooldown = math.max(0, state.slideCooldown - dt)
	end
	if state.wallLock > 0 then
		state.wallLock = math.max(0, state.wallLock - dt)
	end
	if state.wallContact == 0 then
		state.wallTimer += dt
	end

	if state.sliding then
		state.slideTimer -= dt
		if state.slideTimer <= 0 then
			-- 머리 위가 막혀 있으면 자동으로 계속 미끄러진다
			local blocked = world:overlapBlock(state.x, state.y + R.SlideHeight, RUNNER_HEIGHT - R.SlideHeight, halfW)
			if blocked then
				state.slideTimer = 0.12
			else
				state.sliding = false
				state.slideCooldown = R.SlideCooldown
				events[#events + 1] = { type = "slideEnd" }
			end
		end
	end

	-- ── 슬라이드 시작 ───────────────────────────────────
	if input.slide and state.onGround and not state.sliding and state.slideCooldown <= 0 then
		state.sliding = true
		state.slideTimer = R.SlideDuration
		state.slideCooldown = 0
		events[#events + 1] = { type = "slide" }
	end

	-- ── 점프 계열 ───────────────────────────────────────
	if input.jump then
		if state.sliding and state.onGround then
			state.sliding = false
			state.slideTimer = 0
			state.slideCooldown = R.SlideCooldown
		end
		if state.onGround then
			state.vy = R.JumpVelocity
			state.onGround = false
			state.jumps = 1
			events[#events + 1] = { type = "jump" }
		elseif state.wallContact ~= 0 and state.wallTimer <= R.WallCoyote then
			local mode = state.wallBlock and state.wallBlock.wallMode or "vault"
			state.vy = R.WallJumpUp
			state.jumps = 1
			if mode == "bounce" then
				local away = -state.wallContact
				state.vx = away * R.WallJumpPush
				state.wallLock = R.WallJumpLock
			else
				state.vx = 0
				state.wallLock = 0.14
			end
			events[#events + 1] = { type = "wallJump", mode = mode, side = state.wallContact }
			state.wallContact = 0
			state.wallTimer = 99
		elseif state.jumps < R.MaxJumps then
			state.jumps += 1
			state.vy = R.DoubleJumpVelocity
			events[#events + 1] = { type = "doubleJump", count = state.jumps }
		end
	end

	-- ── 수직 ────────────────────────────────────────────
	local prevY = state.y
	state.vy -= R.Gravity * dt
	-- 벽에 붙어 있을 때 천천히 미끄러짐
	if state.wallContact ~= 0 and state.vy < -R.WallSlideSpeed then
		state.vy = -R.WallSlideSpeed
	end
	state.y += state.vy * dt

	-- ── 수평 ────────────────────────────────────────────
	if state.wallLock > 0 then
		-- 벽차기 임펄스 유지 (감쇠)
		state.vx *= 0.98
	else
		state.vx = Physics.currentSpeed(state, speedMul)
		if mods.dashSpeedBoost then
			state.vx *= mods.dashSpeedBoost
		end
	end
	state.x += state.vx * dt

	-- ── 충돌/착지 ───────────────────────────────────────
	local height = Physics.height(state)
	local wasGround = state.onGround
	state.onGround = false

	local function landOn(topY: number, block: any?)
		local impact = -state.vy
		state.y = topY
		state.vy = 0
		state.onGround = true
		state.jumps = 0
		state.airTime = 0
		state.lastLandImpact = impact
		if not wasGround and impact > 40 then
			events[#events + 1] = { type = "land", impact = impact, y = topY }
		end
		if block and block.kind == "pad" then
			state.vy = R.PadVelocity
			state.onGround = false
			state.jumps = 1
			events[#events + 1] = { type = "pad", block = block }
		end
	end

	-- 바닥(지면) 판정: 발이 바닥 위에 있었을 때만 착지, 땅속으로 들어가면 낭사
	local floorY = world:floorHeightAt(state.x)
	if floorY and state.vy <= 0 and state.y <= floorY then
		if prevY >= floorY - 0.08 or state.y >= floorY - 1.0 then
			-- 살짝 스친 정도는 발판에 올려 준다 (억울한 낭사 방지)
			landOn(floorY, nil)
		else
			state.dead = true
			events[#events + 1] = { type = "death", reason = "fall", block = nil }
			state.distance = math.max(state.distance, state.x - R.StartX)
			return events
		end
	end

	height = Physics.height(state)
	local boxLeft = state.x - halfW
	local boxRight = state.x + halfW
	local blocks = world:blocksBetween(boxLeft - 1, boxRight + 1)
	for _, block in blocks do
		if not block.destroyed then
			local bx0 = block.x - block.sx * 0.5
			local bx1 = block.x + block.sx * 0.5
			local by0 = block.y - block.sy * 0.5
			local by1 = block.y + block.sy * 0.5
			local overlap = state.x + halfW > bx0 and state.x - halfW < bx1 and state.y + height > by0 and state.y < by1
			if overlap then
				if block.lethal then
					if breaker then
						world:destroyBlock(block)
						events[#events + 1] = { type = "smash", block = block }
					elseif invincible then
						events[#events + 1] = { type = "blocked", block = block }
					else
						state.dead = true
						state.hitBlock = block
						events[#events + 1] = { type = "death", reason = block.kind, block = block }
						state.distance = math.max(state.distance, state.x - R.StartX)
						return events
					end
				elseif block.solid then
					local fromAbove = prevY >= by1 - 0.08 and state.vy <= 0
					local stepUp = by1 - state.y <= 0.9 and by1 > state.y
					if fromAbove or stepUp then
						landOn(by1, block)
						height = Physics.height(state)
					elseif prevY + height <= by0 + 0.08 then
						-- 머리를 부딪힘: 아래로 밀어낸다
						state.y = by0 - height
						if state.vy > 0 then
							state.vy = 0
						end
					else
						-- 옆면: 벽타기/막힘
						if state.x < block.x then
							state.x = bx0 - halfW
							state.wallContact = 1
						else
							state.x = bx1 + halfW
							state.wallContact = -1
						end
						state.wallBlock = block
						state.wallTimer = 0
						state.vx = 0
						events[#events + 1] = { type = "wallTouch", block = block }
					end
				end
			end
		end
	end

	if state.wallContact == 0 then
		state.wallBlock = nil
	end

	-- ── 낙사 ────────────────────────────────────────────
	if state.y < R.DeathY then
		state.dead = true
		events[#events + 1] = { type = "death", reason = "fall" }
		state.distance = math.max(state.distance, state.x - R.StartX)
		return events
	end

	-- ── 코인 ────────────────────────────────────────────
	local got = world:collectCoins(state.x, state.y, halfW, height)
	if got > 0 then
		state.coins += got
		events[#events + 1] = { type = "coins", count = got }
	end

	-- 걸어서 발판을 벗어났다면 공중 점프 1회는 남겨 준다
	if not state.onGround and wasGround and state.jumps == 0 then
		state.jumps = 1
	end

	state.distance = math.max(state.distance, state.x - R.StartX)
	state.wasOnGround = state.onGround
	if state.onGround then
		state.airTime = 0
	end

	-- 코스가 끝없이 이어지도록 보장
	world:ensure(state.x)

	return events
end

return Physics
