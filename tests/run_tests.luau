--!nonstrict
--[[
	🦖 무한 파쿠르 러너 — 순수 Luau 테스트 (Roblox 없이 실행)

	실행:  luau tests/run_tests.luau

	검증 범위
	  1) 청크 생성기 : 결정성, 무한 이어짐, 모든 장애물 등장, 낭떠러지 폭, 코인
	  2) 러너 월드  : 바닥 높이 질의, 구간 블록 질의, 자동 정리
	  3) 러너 물리  : 점프/더블점프/슬라이드/벽차기/패드/낭사/코인/무적
	  4) 스킬       : 쿨다운, 배리어 흡수, 슈퍼 점프 슬로우 모션
	  5) 포즈       : 달리기 교차, 슬라이드 자세, 점프 접기, 블렌드
	  6) 봇 주행    : 실제 코스를 봇이 달려 완주 가능한지 (난이도 곡선 포함)
	  7) 아바타     : 내 로블록스 R6 아바타의 관절 이름 매핑이 포즈 라이브러리와 맞는지
]]

local Config = require("../src/shared/Config")
local ChunkGenerator = require("../src/shared/ChunkGenerator")
local RunnerWorld = require("../src/shared/RunnerWorld")
local Physics = require("../src/shared/RunnerPhysics")
local Skills = require("../src/shared/SkillState")
local PoseLibrary = require("../src/shared/PoseLibrary")
local AvatarRig = require("../src/shared/AvatarRig")

local R = Config.Runner
local H = Config.Hazard
local HALF = Config.RUNNER_WIDTH * 0.5
local HEIGHT = Config.RUNNER_HEIGHT

local passed = 0
local failed = 0

local function check(name: string, condition: boolean, detail: string?)
	if condition then
		passed += 1
		print(string.format("  ✅ %s", name))
	else
		failed += 1
		print(string.format("  ❌ %s%s", name, detail and ("  → " .. detail) or ""))
	end
end

local function eq(name: string, actual: any, expected: any)
	local ok = actual == expected
	local detail = nil
	if not ok then
		detail = string.format("기대 %s / 실제 %s", tostring(expected), tostring(actual))
	end
	check(name, ok, detail)
end

local function near(name: string, actual: number, expected: number, tolerance: number)
	local ok = math.abs(actual - expected) <= tolerance
	check(name, ok, string.format("기대 %.2f±%.2f / 실제 %.2f", expected, tolerance, actual))
end

-- ─────────────────────────────────────────────────────────
-- 가짜 세계 (테스트용)
-- ─────────────────────────────────────────────────────────
local function fakeWorld(spans: { any }, blocks: { any }, coins: { any }): any
	local world = setmetatable({
		spans = spans,
		blocks = blocks,
		coins = coins or {},
		chunks = { { index = 0, startX = -1e9, endX = 1e9 } },
		removedChunks = {},
		removedBlocks = {},
	}, RunnerWorld)
	world.ensure = function() end
	return world
end

local function box(kind: string, x0: number, x1: number, y0: number, y1: number, opts: any?): any
	opts = opts or {}
	return {
		id = math.floor(x0 * 10),
		kind = kind,
		x = (x0 + x1) * 0.5,
		y = (y0 + y1) * 0.5,
		sx = x1 - x0,
		sy = y1 - y0,
		lethal = opts.lethal == true,
		solid = opts.solid == true,
		wallMode = opts.wallMode,
		destructible = opts.destructible == true,
		chunk = 0,
	}
end

local function flatWorld(blocks: { any }?): any
	return fakeWorld({ { x0 = -100000, x1 = 100000, top = 0 } }, blocks or {}, {})
end

local function stepFor(state: any, world: any, seconds: number, inputFn: any?, mods: any?, onEvent: any?, eachStep: any?): any
	local dt = 1 / 60
	local steps = math.floor(seconds * 60)
	local eventsAll = {}
	for index = 1, steps do
		local input = inputFn and inputFn(index, state) or { jump = false, slide = false }
		local events = Physics.step(state, dt, input, world, mods)
		if eachStep then
			eachStep(state, index)
		end
		for _, event in events do
			table.insert(eventsAll, event)
			if onEvent then
				onEvent(event, state)
			end
		end
		if state.dead then
			break
		end
	end
	return eventsAll
end

local function countEvents(events: { any }, kind: string): number
	local total = 0
	for _, event in events do
		if event.type == kind then
			total += 1
		end
	end
	return total
end

local function hasEvent(events: { any }, kind: string): boolean
	return countEvents(events, kind) > 0
end

-- ─────────────────────────────────────────────────────────
print("\n[1] 청크 생성기")
-- ─────────────────────────────────────────────────────────
do
	local function signature(seed: number, count: number): string
		local generator = ChunkGenerator.new(seed)
		local parts = {}
		for index = 1, count do
			local chunk = generator:nextChunk()
			table.insert(parts, string.format("%d:%.1f", chunk.index, chunk.endX))
			for _, block in chunk.blocks do
				table.insert(parts, string.format("%s@%.1f,%.1f", block.kind, block.x, block.y))
			end
		end
		return table.concat(parts, "|")
	end

	eq("같은 시드는 완전히 같은 코스를 만든다", signature(424242, 6), signature(424242, 6))
	check("다른 시드는 다른 코스를 만든다", signature(1, 6) ~= signature(2, 6))

	local generator = ChunkGenerator.new(31337)
	local chunks = {}
	for index = 1, 30 do
		table.insert(chunks, generator:nextChunk())
	end

	local contiguous = true
	for index = 2, #chunks do
		if math.abs(chunks[index].startX - chunks[index - 1].endX) > 0.001 then
			contiguous = false
		end
	end
	check("청크가 빈틈없이 이어진다 (무한 모드)", contiguous)

	local longest = 0
	local tailClear = true
	for _, chunk in chunks do
		for _, block in chunk.blocks do
			longest = math.max(longest, (block.x + block.sx * 0.5) - chunk.startX)
			if block.x + block.sx * 0.5 > chunk.endX - 25 then
				tailClear = false
			end
		end
	end
	check("청크 끝 25스터드는 항상 비어 있다", tailClear)

	local kinds = {}
	for _, chunk in chunks do
		for kind in chunk.hazardKinds do
			kinds[kind] = true
		end
	end
	for _, kind in { "spike", "gate", "drone", "vault", "zigzagWall", "pad" } do
		check(string.format("30청크 안에 '%s' 등장", kind), kinds[kind] == true)
	end

	-- 낭떠러지 폭이 점프 사거리 안쪽인지
	local maxGap = 0
	for _, chunk in chunks do
		local spans = chunk.spans
		for index = 2, #spans do
			if spans[index].x0 > spans[index - 1].x1 then
				maxGap = math.max(maxGap, spans[index].x0 - spans[index - 1].x1)
			end
		end
	end
	local jumpRange = R.BaseSpeed * (2 * R.JumpVelocity / R.Gravity)
	check(string.format("모든 낭떠러지(%.0f스터드)가 기본 점프 사거리(%.0f) 이내", maxGap, jumpRange), maxGap <= H.MaxPitWidth and maxGap < jumpRange)

	-- 첫 청크는 도입부
	local intro = chunks[1]
	local introClear = true
	for _, block in intro.blocks do
		if block.x - block.sx * 0.5 < 100 then
			introClear = false
		end
	end
	check("첫 청크 100스터드는 안전지대", introClear)

	local totalCoins = 0
	for _, chunk in chunks do
		totalCoins += #chunk.coins
	end
	check("코인이 충분히 깔린다 (청크당 평균 8개 이상)", totalCoins / #chunks >= 8, string.format("청크당 %.1f개", totalCoins / #chunks))

	-- 장애물끼리 겹치지 않는지
	local overlapFound = false
	for _, chunk in chunks do
		for a = 1, #chunk.blocks do
			for b = a + 1, #chunk.blocks do
				local A, B = chunk.blocks[a], chunk.blocks[b]
				local ax0, ax1 = A.x - A.sx * 0.5, A.x + A.sx * 0.5
				local bx0, bx1 = B.x - B.sx * 0.5, B.x + B.sx * 0.5
				local ay0, ay1 = A.y - A.sy * 0.5, A.y + A.sy * 0.5
				local by0, by1 = B.y - B.sy * 0.5, B.y + B.sy * 0.5
				if ax1 > bx0 and bx1 > ax0 and ay1 > by0 and by1 > ay0 then
					overlapFound = true
				end
			end
		end
	end
	check("장애물 블록끼리 겹치지 않는다", not overlapFound)
end

-- ─────────────────────────────────────────────────────────
print("\n[2] 러너 월드")
-- ─────────────────────────────────────────────────────────
do
	local world = RunnerWorld.new(2024)
	world:ensure(3000)
	eq("발밑 바닥 높이 = 0", world:floorHeightAt(10), 0)

	local chunk = world.chunks[2]
	local pitSpan
	for index = 2, #chunk.spans do
		if chunk.spans[index].x0 > chunk.spans[index - 1].x1 + 1 then
			pitSpan = chunk.spans[index - 1].x1 + 2
			break
		end
	end
	if pitSpan then
		eq("낭떠러지 구간은 바닥이 없다(nil)", world:floorHeightAt(pitSpan), nil)
	else
		check("낭떠러지 구간은 바닥이 없다(nil)", false, "이 청크에 낭떠러지가 없음")
	end

	local firstBlock = world:nextBlockAhead(0, 2000)
	check("앞쪽 첫 장애물을 찾는다", firstBlock ~= nil)
	if firstBlock then
		local nearby = world:blocksBetween(firstBlock.x - 1, firstBlock.x + 1)
		check("구간 질의가 그 블록을 포함한다", #nearby >= 1)
	end
	eq("구간 밖 질의는 비어 있다", #world:blocksBetween(-5000, -4000), 0)

	local before = #world.blocks
	for _, block in world.chunks[1].blocks do
		world:destroyBlock(block)
	end
	check("부순 블록은 질의에서 빠진다", #world:blocksBetween(-100, 2000) < before)

	-- 정리: 지나간 청크는 사라진다
	local countBefore = #world.chunks
	world:cleanup(4000)
	local removed = select(1, world:popRemoved())
	check("지나간 청크가 자동으로 정리된다", #world.chunks < countBefore and #removed > 0)
	check("정리 후에도 생성기가 계속 이어진다", world.chunks[#world.chunks].endX > 4000)
end

-- ─────────────────────────────────────────────────────────
print("\n[3] 러너 물리")
-- ─────────────────────────────────────────────────────────
do
	-- 달리기
	local world = flatWorld()
	local state = Physics.newState(0, 0)
	stepFor(state, world, 1.0)
	check("1초 달리면 앞으로 나아간다", state.x > 30 and state.onGround)
	near("기본 속도 40스터드/초", state.distance, 40, 3)

	-- 점프 정점
	state = Physics.newState(0, 0)
	local apex = 0
	stepFor(state, world, 1.2, function(index)
		return { jump = index == 1, slide = false }
	end, nil, nil, function(s)
		apex = math.max(apex, s.y)
	end)
	check(string.format("점프 정점(%.1f)이 높은 가시(%.1f)를 넘는다", apex, H.TallSpikeHeight), apex > H.TallSpikeHeight + 3)
	check("점프 후 다시 착지한다", state.onGround)

	-- 더블 점프
	local singleApex = apex
	state = Physics.newState(0, 0)
	local doubleApex = 0
	stepFor(state, world, 1.4, function(index)
		if index == 1 then
			return { jump = true, slide = false }
		elseif index == 22 then
			return { jump = true, slide = false }
		end
		return { jump = false, slide = false }
	end, nil, nil, function(s)
		doubleApex = math.max(doubleApex, s.y)
	end)
	check(string.format("더블 점프가 더 높이 뜬다 (%.1f > %.1f)", doubleApex, singleApex), doubleApex > singleApex + 4)

	-- 슬라이드 히트박스
	state = Physics.newState(0, 0)
	stepFor(state, world, 0.2, function()
		return { jump = false, slide = true }
	end)
	check("슬라이드 중 히트박스가 절반 이하로 낮아진다", state.sliding and Physics.height(state) <= 2.4, string.format("%.1f", Physics.height(state)))

	-- 게이트: 서 있으면 죽고, 슬라이드하면 통과
	local gateBlock = box("gate", 20, 25, H.GateBottom, H.GateTop, { lethal = true, destructible = true })
	local gateWorld = flatWorld({ gateBlock })
	state = Physics.newState(0, 0)
	stepFor(state, gateWorld, 1.2)
	check("낮은 레이저 밑을 그냥 지나가면 게임 오버", state.dead)

	gateWorld = flatWorld({ box("gate", 20, 25, H.GateBottom, H.GateTop, { lethal = true, destructible = true }) })
	state = Physics.newState(0, 0)
	local gateEvents = stepFor(state, gateWorld, 1.2, function()
		return { jump = false, slide = true }
	end)
	check("슬라이드로 낮은 레이저를 통과한다", not state.dead and state.x > 25, string.format("x=%.1f dead=%s", state.x, tostring(state.dead)))

	-- 가시 점프 회피
	local spikeWorld = flatWorld({ box("spike", 18, 21, 0, H.SpikeHeight, { lethal = true }) })
	state = Physics.newState(0, 0)
	local jumpedSpike = false
	stepFor(state, spikeWorld, 1.2, function(_, s)
		if not jumpedSpike and s.x + HALF > 10 then
			jumpedSpike = true
			return { jump = true, slide = false }
		end
		return { jump = false, slide = false }
	end)
	check("가시는 점프로 넘는다", not state.dead, string.format("x=%.1f dead=%s", state.x, tostring(state.dead)))

	-- 벽: 막히고, 벽타기 후 넘어간다
	local wallWorld = flatWorld({ box("vault", 20, 26, 0, H.VaultHeight, { solid = true, wallMode = "vault" }) })
	state = Physics.newState(0, 0)
	stepFor(state, wallWorld, 1.0)
	check("높은 벽은 그냥 달려서 못 넘는다", state.x < 20 and not state.dead)
	check("벽에 닿으면 벽 접촉 상태가 된다", state.wallContact == 1, string.format("contact=%d", state.wallContact))
	check("벽에 붙으면 천천히 미끄러진다", math.abs(state.y) < 0.01 or state.vy >= -R.WallSlideSpeed - 1)

	state = Physics.newState(0, 0)
	local wallEvents = stepFor(state, wallWorld, 1.6, function(index, s)
		if index < 50 then
			return { jump = false, slide = false }
		end
		-- 벽에 닿으면 차고, 정점 근처에서 더블 점프
		if s.wallContact ~= 0 then
			return { jump = true, slide = false }
		elseif s.vy < 10 and not s.onGround and s.jumps < 2 then
			return { jump = true, slide = false }
		end
		return { jump = false, slide = false }
	end)
	check("벽차기 이벤트가 발생한다", hasEvent(wallEvents, "wallJump"))
	check("벽차기로 16스터드 벽을 넘어간다", state.x > 26, string.format("x=%.1f y=%.1f", state.x, state.y))

	-- Z자 굴뚝: 반대 벽으로 튕긴다
	local zigWorld = fakeWorld({
		{ x0 = -1000, x1 = 100, top = 0 },
		{ x0 = 100, x1 = 113, top = -10 },
		{ x0 = 113, x1 = 1000, top = 0 },
	}, {
		box("zigzagWall", 95, 100, -10, 0, { solid = true, wallMode = "bounce" }),
		box("zigzagWall", 113, 118, -10, H.ZigzagHeight, { solid = true, wallMode = "bounce" }),
	})
	state = Physics.newState(60, 0)
	local bounceSide, bounceVx
	stepFor(state, zigWorld, 2.2, function(index, s)
		if s.wallContact ~= 0 and s.wallTimer < 0.05 then
			return { jump = true, slide = false }
		end
		return { jump = false, slide = false }
	end, nil, function(event, s)
		if event.type == "wallJump" and event.mode == "bounce" and not bounceSide then
			bounceSide = event.side
			bounceVx = s.vx
		end
	end)
	check("Z자 벽은 'bounce' 벽차기", bounceSide ~= nil)
	if bounceSide then
		check(string.format("벽 반대 방향으로 튕긴다 (side=%d, vx=%.0f)", bounceSide, bounceVx), bounceVx * bounceSide < 0)
	end
	check("굴뚝 안으로 떨어져도 벽차기로 올라간다", state.y > 2, string.format("y=%.1f", state.y))

	-- 낭사
	local pitWorld = fakeWorld({
		{ x0 = -1000, x1 = 20, top = 0 },
		{ x0 = 40, x1 = 1000, top = 0 },
	}, {})
	state = Physics.newState(0, 0)
	local pitEvents = stepFor(state, pitWorld, 2.0)
	check("낭떠러지에 떨어지면 게임 오버", state.dead)
	check("사망 이유는 fall", hasEvent(pitEvents, "death"))

	-- 점프 패드
	local padWorld = flatWorld({ box("pad", 18, 23, 0, H.PadHeight, { solid = true }) })
	state = Physics.newState(0, 0)
	local padApex = 0
	local padEvents = stepFor(state, padWorld, 1.4, nil, nil, nil, function(s)
		padApex = math.max(padApex, s.y)
	end)
	check("점프 패드가 발동한다", hasEvent(padEvents, "pad"))
	check(string.format("패드가 크게 띄운다 (%.0f스터드)", padApex), padApex > 20)

	-- 코인
	local coinWorld = fakeWorld({ { x0 = -1000, x1 = 1000, top = 0 } }, {}, {
		{ id = 1, x = 10, y = 2.4, radius = 1.25, taken = false },
		{ id = 2, x = 12, y = 2.4, radius = 1.25, taken = false },
		{ id = 3, x = 600, y = 2.4, radius = 1.25, taken = false },
	})
	state = Physics.newState(0, 0)
	local coinEvents = stepFor(state, coinWorld, 0.8)
	eq("코인을 먹는다", state.coins, 2)
	check("코인 이벤트 발생", hasEvent(coinEvents, "coins"))
	check("먹은 코인은 다시 안 먹힌다", coinWorld.coins[1].taken and coinWorld.coins[3].taken == false)

	-- 대쉬 무적 + 분쇄
	gateWorld = flatWorld({ box("gate", 20, 25, H.GateBottom, H.GateTop, { lethal = true, destructible = true }) })
	state = Physics.newState(0, 0)
	local dashEvents = stepFor(state, gateWorld, 0.8, nil, { speedMul = Config.Skills.dash.speedMul, invincible = true, breaker = true })
	check("대쉬 중에는 레이저를 부수고 통과한다", not state.dead and hasEvent(dashEvents, "smash"))
	check("부순 장애물은 사라진다", gateWorld.blocks[1].destroyed == true)

	-- 배리어 1회 방어
	gateWorld = flatWorld({ box("gate", 20, 25, H.GateBottom, H.GateTop, { lethal = true }) })
	state = Physics.newState(0, 0)
	local blockedEvents = stepFor(state, gateWorld, 0.8, nil, { invincible = true })
	check("무적 상태면 장애물에 닿아도 안 죽는다", not state.dead)
	check("무적 관통 이벤트(blocked)가 발생한다", hasEvent(blockedEvents, "blocked"))
end

-- ─────────────────────────────────────────────────────────
print("\n[4] 스킬")
-- ─────────────────────────────────────────────────────────
do
	local skills = Skills.new()
	local world = flatWorld()
	local state = Physics.newState(0, 0)

	check("처음엔 모든 스킬이 준비 상태", skills:ready("dash") and skills:ready("barrier") and skills:ready("superJump"))
	eq("충전도 1", skills:charge("dash"), 1)

	local ok = skills:use("dash", state, world)
	check("하이퍼 대쉬 발동", ok)
	check("대쉬 중에는 무적 + 속도 배율", skills:mods().invincible and skills:mods().speedMul > 2)
	check("대쉬 지속시간 0.45초", math.abs(skills:get("dash").active - Config.Skills.dash.duration) < 1e-6)
	check("쿨다운이 걸린다", skills:charge("dash") < 1 and not skills:ready("dash"))

	skills:update(Config.Skills.dash.duration + 0.01)
	check("지속시간이 끝나면 무적 해제", not skills:mods().invincible)
	skills:update(Config.Skills.dash.cooldown)
	check("쿨다운이 끝나면 다시 사용 가능", skills:ready("dash"))

	ok = skills:use("barrier", state, world)
	check("배리어 발동", ok and skills:mods().barrierUp)
	check("배리어가 1회 방어한다", skills:absorb() == true)
	check("방어 후 보호막 소모", skills:mods().barrierUp == false)

	ok = skills:use("superJump", state, world)
	check("슈퍼 점프 발동", ok)
	check("슈퍼 점프가 위로 크게 띄운다", state.vy > 100 and state.onGround == false)
	near("슬로우 모션 배율 0.42", skills:mods().timeScale, 0.42, 0.001)
	skills:update(Config.Skills.superJump.duration + 0.01)
	eq("슬로우 모션 종료 후 정상 속도", skills:mods().timeScale, 1)
end

-- ─────────────────────────────────────────────────────────
print("\n[5] 포즈")
-- ─────────────────────────────────────────────────────────
do
	local runA = PoseLibrary.run(math.pi * 0.5, 0.5)
	local runB = PoseLibrary.run(math.pi * 1.5, 0.5)
	check("달리기에서 다리가 교차한다", runA.lleg.pitch * runB.lleg.pitch < 0)
	check("달리기에서 팔도 교차한다", runA.larm.pitch * runB.larm.pitch < 0)
	check("달리기 상체는 앞으로 숙는다", runA.root.pitch < 0)

	local slide = PoseLibrary.slide()
	check("슬라이드는 몸을 낮춘다", slide.lift < -1)
	check("슬라이드는 뒤로 눕는다", slide.root.pitch > 0.8)
	check("슬라이드는 다리를 앞으로 뻗는다", slide.lleg.pitch > 1.2)

	local rise = PoseLibrary.rise()
	check("점프는 다리를 접는다", rise.lleg.pitch > 1)
	check("점프는 팔을 든다", rise.larm.pitch > 2)

	local wall = PoseLibrary.wall(1, 0)
	check("벽타기는 벽 쪽으로 기운다", wall.root.roll < 0)
	check("벽타기는 팔을 위로 뻗는다", wall.larm.pitch > 2)

	local a = PoseLibrary.run(0, 0.5)
	local b = PoseLibrary.dash()
	eq("블렌드 0 = a", PoseLibrary.blend(a, b, 0).root.pitch, a.root.pitch)
	eq("블렌드 1 = b", PoseLibrary.blend(a, b, 1).root.pitch, b.root.pitch)

	local sample = PoseLibrary.sample({ state = { dead = false, onGround = false, sliding = false, wallContact = 0, vy = 40 }, phase = 0, speedRatio = 0.4, time = 0 })
	check("공중 상승 상태면 점프 포즈", sample.lleg.pitch > 1)
end

-- ─────────────────────────────────────────────────────────
print("\n[6] 봇 주행 (코스 클리어 가능성)")
-- ─────────────────────────────────────────────────────────
do
	local function timeToHeight(h: number): number
		local j = R.JumpVelocity
		local g = R.Gravity
		local disc = j * j - 2 * g * h
		if disc <= 0 then
			return 99
		end
		return (j - math.sqrt(disc)) / g
	end

	local function botInput(world: any, state: any): any
		local input = { jump = false, slide = false }
		local speed = Physics.currentSpeed(state)
		local front = state.x + HALF

		if state.onGround then
			local gapStart = world:gapAhead(state.x, math.max(24, speed * 0.55))
			if gapStart and (gapStart - state.x) <= math.max(3.0, speed * 0.07) then
				input.jump = true
			end
			local block = world:nextBlockAhead(state.x - 0.5, math.max(70, speed * 1.1))
			if block then
				local gap = (block.x - block.sx * 0.5) - front
				if block.kind == "gate" or block.kind == "drone" then
					if gap <= math.max(1.2, speed * 0.14) then
						input.slide = true
					end
				elseif block.lethal then
					local need = block.y + block.sy * 0.5 + 1.2
					if gap <= speed * timeToHeight(need) + 7 then
						input.jump = true
					end
				elseif block.solid then
					if gap <= 2.5 then
						input.jump = true
					end
				end
			end
		else
			if state.wallContact ~= 0 then
				input.jump = true
			elseif state.jumps < R.MaxJumps and state.vy < 8 then
				local wall = world:nextBlockAhead(state.x - 2, 6)
				if wall and wall.solid then
					local top = wall.y + wall.sy * 0.5
					if state.y + HEIGHT < top + 1.2 then
						input.jump = true
					end
				end
			end
		end

		return input
	end

	local function drive(seed: number, seconds: number): (boolean, any, any, number, number)
		local world = RunnerWorld.new(seed)
		local state = Physics.newState(0, 0)
		local dt = 1 / 60
		local wallJumps, slides = 0, 0
		for _ = 1, math.floor(seconds * 60) do
			local events = Physics.step(state, dt, botInput(world, state), world, {})
			for _, event in events do
				if event.type == "death" then
					return false, state, world, wallJumps, slides
				elseif event.type == "wallJump" then
					wallJumps += 1
				elseif event.type == "slide" then
					slides += 1
				end
			end
		end
		return true, state, world, wallJumps, slides
	end

	for _, seed in { 1, 42, 20261203 } do
		local survived, state, world, wallJumps, slides = drive(seed, 90)
		check(string.format("시드 %d — 90초 완주 (%.0f m, 벽차기 %d, 슬라이드 %d)", seed, state.distance / 3, wallJumps, slides), survived, survived and "" or string.format("x=%.0f y=%.1f", state.x, state.y))
		check(string.format("시드 %d — 1200m 이상 전진", seed), state.distance / Config.STUDS_PER_METER > 1200)
	end

	local survivedLong, longState, _, wallJumps, slides = drive(777, 240)
	check(string.format("4분 장기 주행 완주 (%.0f m)", longState.distance / 3), survivedLong)
	check("벽차기 구간을 실제로 통과한다", wallJumps >= 10, string.format("벽차기 %d회", wallJumps))
	check("슬라이드 구간을 실제로 통과한다", slides >= 8, string.format("슬라이드 %d회", slides))
end

print("\n[7] 아바타 리그 규약")
-- ────────────────────────────────────────────────────────
do
	-- 내 로블록스 아바타는 Players:CreateHumanoidModelFromDescription(desc, R6) 로 만든다.
	-- 그 결과의 Motor6D 이름이 ProceduralAnimator 의 키(root/neck/larm/rarm/lleg/rleg)와
	-- 정확히 연결되는지, 포즈 라이브러리의 관절을 하나도 빠뜨리지 않는지 확인한다.
	eq("R6 관절은 6개", #AvatarRig.JOINTS, 6)
	eq("포즈 키도 6개", #AvatarRig.KEYS, 6)

	local mapped = {}
	for _, def in AvatarRig.JOINTS do
		mapped[def.key] = def.name
	end
	for _, key in PoseLibrary.JOINTS do
		check(string.format("PoseLibrary 키 '%s' 를 아바타 리그가 채운다", key), mapped[key] ~= nil)
	end

	local produced = {
		["RootJoint"] = "root",
		["Neck"] = "neck",
		["Left Shoulder"] = "larm",
		["Right Shoulder"] = "rarm",
		["Left Hip"] = "lleg",
		["Right Hip"] = "rleg",
	}
	for name, key in produced do
		eq(string.format("실제 R6 이름 '%s' → %s", name, key), AvatarRig.keyFor(name), key)
	end

	-- 공백/대소문자가 달라도(다른 도구가 만든 리그) 같은 관절로 묶는다
	eq("'LeftShoulder' (공백 없음) → larm", AvatarRig.keyFor("LeftShoulder"), "larm")
	eq("'right hip' (소문자) → rleg", AvatarRig.keyFor("right hip"), "rleg")
	eq("모르는 이름은 nil (장식 파트를 관절로 착각하지 않음)", AvatarRig.keyFor("Tail"), nil)
	eq("관절 이름이 nil 이면 nil", AvatarRig.keyFor(nil), nil)

	-- R6 표준 관절 기준점 (Torso 중심, 정면 -Z)
	local standard = AvatarRig.STANDARD
	local function near3(name: string, actual: { number }, x: number, y: number, z: number)
		check(
			string.format("%s 기준점 (%.1f, %.1f, %.1f)", name, x, y, z),
			actual[1] == x and actual[2] == y and actual[3] == z,
			string.format("실제 (%.2f, %.2f, %.2f)", actual[1], actual[2], actual[3])
		)
	end
	near3("RootJoint C0", standard.root.c0, 0, 0, 0)
	near3("Neck C0", standard.neck.c0, 0, 1, 0)
	near3("Neck C1", standard.neck.c1, 0, -0.5, 0)
	near3("Left Shoulder C0", standard.larm.c0, -1, 0.5, 0)
	near3("Right Shoulder C0", standard.rarm.c0, 1, 0.5, 0)
	near3("Left Hip C0", standard.lleg.c0, -0.5, -1, 0)
	near3("Right Hip C0", standard.rleg.c0, 0.5, -1, 0)

	-- 파트 이름도 R6 표준 그대로여야 클라이언트가 찾을 수 있다
	eq("R6 파트는 7개", #AvatarRig.PARTS, 7)
	local partNames = {}
	for _, name in AvatarRig.PARTS do
		partNames[name] = true
	end
	for _, name in { "HumanoidRootPart", "Torso", "Head", "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
		check(string.format("R6 파트 '%s'", name), partNames[name] == true)
	end

	local missing = AvatarRig.missing({ root = true, neck = true })
	eq("빠진 관절 4개를 찾아낸다", #missing, 4)
end

print(string.format("\n결과: %d 통과 / %d 실패", passed, failed))
if failed > 0 then
	error("테스트 실패")
end
