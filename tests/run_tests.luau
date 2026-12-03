--!nonstrict
--[[
	블록 인터프리터 · 검증기 시뮬레이션 테스트 (Roblox 없이 실행)

	실행:  luau tests/run_tests.luau
	가짜 시계(env)를 넣고 블록이 "어떤 순서로, 몇 초에" 실행되는지 검사한다.
]]

local BlockTypes = require("../src/shared/BlockTypes")
local SkillValidator = require("../src/shared/SkillValidator")
local SkillTemplates = require("../src/shared/SkillTemplates")
local SkillInterpreter = require("../src/server/SkillInterpreter")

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

local function seq(name: string, actual: { any }, expected: { any })
	local ok = #actual == #expected
	if ok then
		for index = 1, #expected do
			if actual[index] ~= expected[index] then
				ok = false
				break
			end
		end
	end
	check(name, ok, string.format("기대 [%s] / 실제 [%s]", table.concat(expected, ","), table.concat(actual, ",")))
end

-- 가짜 실행 환경: 시간이 실제로 흐르지 않고 즉시 계산된다.
local function newEnv()
	local env = {}
	env.time = 0
	env.marks = {}
	env.runs = {}
	env.cancelledFlag = false
	env.wait = function(seconds)
		env.time += seconds
		table.insert(env.runs, string.format("wait:%.2f", seconds))
	end
	env.mark = function(index)
		table.insert(env.marks, index)
	end
	env.run = function(block, index)
		table.insert(env.runs, string.format("%d:%s", index, block.id))
		if block.id == "Pose" then
			env.time += (block.params.transition or 0) + (block.params.hold or 0)
		elseif block.id == "Move" then
			env.time += block.params.duration or 0
		end
	end
	env.cancelled = function()
		return env.cancelledFlag
	end
	return env
end

print("\n[1] 블록 카탈로그")
do
	eq("블록 종류 12개", #BlockTypes.list, 12)
	local wait = BlockTypes.newBlock("Wait")
	eq("Wait 기본값", wait.params.seconds, 0.15)
	check("알 수 없는 블록은 nil", BlockTypes.get("Nope") == nil)
	seq("블록 들여쓰기", BlockTypes.depths({ { id = "Loop" }, { id = "Wait" }, { id = "EndLoop" }, { id = "Wait" } }), { 0, 1, 0, 0 })
	local rgb = BlockTypes.colorRGB("red")
	check("팔레트 빨강", math.abs(rgb[1] - 1) < 0.01 and rgb[2] < 0.5)
end

print("\n[2] 스킬 검증")
do
	local ok, _, errors = SkillValidator.validate({ title = "", cooldown = 6, blocks = {} })
	check("블록 없는 스킬 거부", ok == false and #errors > 0, errors[1])

	ok = select(1, SkillValidator.validate({
		title = "테스트",
		cooldown = 6,
		blocks = { { id = "Wait", params = { seconds = 999 } } },
	}))
	check("Wait 999초는 잘라서 통과", ok == true)

	local _, cleaned = SkillValidator.validate({
		title = "테스트",
		cooldown = 300,
		blocks = {
			{ id = "Wait", params = { seconds = 999 } },
			{ id = "Pose", params = { preset = "없는포즈", transition = -5 } },
		},
	})
	eq("Wait 최대 5초로 클램프", cleaned.blocks[1].params.seconds, 5)
	eq("없는 포즈는 기본값", cleaned.blocks[2].params.preset, "jab")
	eq("전환 시간 음수는 최소값", cleaned.blocks[2].params.transition, 0.02)
	eq("쿨다운 60초 상한", cleaned.cooldown, 60)

	ok = select(1, SkillValidator.validate({
		title = "짝없음",
		blocks = { { id = "Loop", params = { count = 3 } }, { id = "Wait", params = {} } },
	}))
	check("반복 끝 없으면 거부", ok == false)

	ok = select(1, SkillValidator.validate({
		title = "깊은 반복",
		blocks = {
			{ id = "Loop", params = { count = 2 } },
			{ id = "Loop", params = { count = 2 } },
			{ id = "Loop", params = { count = 2 } },
			{ id = "Loop", params = { count = 2 } },
			{ id = "Wait", params = {} },
			{ id = "EndLoop", params = {} },
			{ id = "EndLoop", params = {} },
			{ id = "EndLoop", params = {} },
			{ id = "EndLoop", params = {} },
		},
	}))
	check("4중 반복은 거부", ok == false)

	local duration, steps = SkillValidator.analyze({
		{ id = "Wait", params = { seconds = 1 } },
		{ id = "Loop", params = { count = 3 } },
		{ id = "Wait", params = { seconds = 1 } },
		{ id = "EndLoop", params = {} },
	})
	eq("예상 시간 = 1 + 3×1", duration, 4)
	eq("예상 스텝 = 1 + 3", steps, 4)

	local nestedDuration = SkillValidator.analyze({
		{ id = "Loop", params = { count = 3 } },
		{ id = "Loop", params = { count = 2 } },
		{ id = "Wait", params = { seconds = 0.5 } },
		{ id = "EndLoop", params = {} },
		{ id = "EndLoop", params = {} },
	})
	eq("중첩 반복 시간 = 3×2×0.5", nestedDuration, 3)

	ok = select(1, SkillValidator.validate({
		title = "너무 김",
		blocks = {
			{ id = "Loop", params = { count = 20 } },
			{ id = "Wait", params = { seconds = 5 } },
			{ id = "EndLoop", params = {} },
		},
	}))
	check("너무 긴 스킬 거부", ok == false)
end

print("\n[3] 인터프리터 실행 순서")
do
	local blocks = {
		{ id = "Pose", params = { preset = "jab", transition = 0.1, hold = 0 } },
		{ id = "Loop", params = { count = 3 } },
		{ id = "Wait", params = { seconds = 0.1 } },
		{ id = "Hitbox", params = { damage = 1 } },
		{ id = "EndLoop", params = {} },
		{ id = "Hitbox", params = { damage = 2 } },
	}
	local env = newEnv()
	local ok = SkillInterpreter.run(blocks, env)
	check("실행 성공", ok == true)
	seq("루프 3회 + 마지막 블록", env.runs, { "1:Pose", "wait:0.10", "4:Hitbox", "wait:0.10", "4:Hitbox", "wait:0.10", "4:Hitbox", "6:Hitbox" })
	seq("디버그 하이라이트 순서", env.marks, { 1, 2, 3, 4, 3, 4, 3, 4, 6 })
	check("가상 시간 0.4초", math.abs(env.time - (0.1 + 0.3)) < 0.0001, tostring(env.time))
end

print("\n[4] 중첩 루프 & 취소")
do
	local blocks = {
		{ id = "Loop", params = { count = 2 } },
		{ id = "Loop", params = { count = 2 } },
		{ id = "Wait", params = { seconds = 0.5 } },
		{ id = "EndLoop", params = {} },
		{ id = "Wait", params = { seconds = 1 } },
		{ id = "EndLoop", params = {} },
	}
	local env = newEnv()
	SkillInterpreter.run(blocks, env)
	eq("총 시간 = 2×(2×0.5 + 1) = 4", env.time, 4)

	env = newEnv()
	env.cancelled = function()
		return env.time >= 1
	end
	local ok = SkillInterpreter.run(blocks, env)
	check("시간이 지나면 취소", ok == false and env.time >= 1 and env.time < 4, tostring(env.time))

	-- 반복 횟수가 이상해도 1회는 실행된다.
	env = newEnv()
	SkillInterpreter.run({
		{ id = "Loop", params = { count = -5 } },
		{ id = "Wait", params = { seconds = 0.1 } },
		{ id = "EndLoop", params = {} },
	}, env)
	eq("음수 반복은 1회", env.time, 0.1)

	-- 짝이 없는 반복 끝은 그냥 지나간다.
	env = newEnv()
	local ok2 = SkillInterpreter.run({ { id = "EndLoop", params = {} }, { id = "Wait", params = { seconds = 0.2 } } }, env)
	check("짝 없는 반복 끝 무시", ok2 == true and math.abs(env.time - 0.2) < 0.0001)
end

print("\n[5] 스텝 상한")
do
	local blocks = { { id = "Loop", params = { count = 20 } } }
	for _ = 1, 30 do
		table.insert(blocks, { id = "Hitbox", params = { damage = 1 } })
	end
	table.insert(blocks, { id = "EndLoop", params = {} })
	local env = newEnv()
	local ok, message = SkillInterpreter.run(blocks, env, { maxSteps = 100 })
	check("스텝 초과하면 중단", ok == false and message == "실행 스텝 초과", tostring(message))
	check("600 스텝을 다 돌지 않는다", #env.runs < 600, tostring(#env.runs))
end

print("\n[6] 샘플 스킬이 전부 유효하고 실행된다")
do
	for _, sample in SkillTemplates.samples do
		local skill = SkillTemplates.buildSample(sample.key)
		local ok, cleaned, errors = SkillValidator.validate(skill)
		check(string.format("'%s' 검증 통과", sample.title), ok == true, errors[1])
		if ok then
			local env = newEnv()
			local ran = SkillInterpreter.run(cleaned.blocks, env)
			check(string.format("'%s' 실행 완료 (%.1f초)", sample.title, env.time), ran == true and env.time <= SkillValidator.LIMITS.maxTotalDuration)
			check(string.format("'%s' 블록 하이라이트 기록됨", sample.title), #env.marks > 0)
		end
	end
end

print("\n[7] 악성 데이터 방어")
do
	local ok, cleaned = SkillValidator.validate({
		title = string.rep("가", 100),
		cooldown = -50,
		blocks = {
			{ id = "Hitbox", params = { damage = 99999, knockback = 99999, stun = 99, sizeX = 500, maxTargets = 999, guardBreak = "네" } },
			{ id = "이상한블록", params = {} },
		},
	})
	check("알 수 없는 블록이 있으면 거부", ok == false)
	eq("이름 길이 제한", #cleaned.title, SkillValidator.LIMITS.maxNameLength)
	eq("쿨다운 하한", cleaned.cooldown, 1)
	eq("데미지 상한", cleaned.blocks[1].params.damage, 200)
	eq("스턴 상한", cleaned.blocks[1].params.stun, 3)
	eq("판정 크기 상한", cleaned.blocks[1].params.sizeX, 24)
	eq("가드 무시는 boolean 으로", cleaned.blocks[1].params.guardBreak, false)
end

-- ── 전투 시뮬레이션 환경 ─────────────────────────────────
-- 블록의 "효과"를 가짜로 구현해, 어떤 순서로·언제 발동하는지 검사한다.
local function newCombatEnv()
	local env = newEnv()
	env.hits = {}
	env.projectiles = {}
	env.grabCount = 0
	env.grabbed = false
	env.released = nil
	env.run = function(block, index)
		table.insert(env.runs, string.format("%d:%s", index, block.id))
		local params = block.params or {}
		if block.id == "Hitbox" then
			table.insert(env.hits, {
				time = env.time,
				damage = params.damage or 0,
				anchor = params.anchor or "me",
				whileGrabbed = env.grabbed,
			})
		elseif block.id == "Grab" then
			env.grabCount += 1
			env.grabbed = true
		elseif block.id == "ReleaseGrab" then
			env.released = { time = env.time, speed = params.throwSpeed or 0 }
			env.grabbed = false
		elseif block.id == "Projectile" then
			table.insert(env.projectiles, { time = env.time, shape = params.shape, damage = params.damage })
		elseif block.id == "Pose" then
			env.time += (params.transition or 0) + (params.hold or 0)
		end
	end
	return env
end

local function runSample(key: string)
	local skill = SkillTemplates.buildSample(key)
	local ok, cleaned = SkillValidator.validate(skill)
	local env = newCombatEnv()
	SkillInterpreter.run(cleaned.blocks, env)
	return env, cleaned
end

print("\n[8] 전투 블록 실행 순서 (히트박스 · 그랍 · 투사체)")
do
	-- 화염 연격: 3연타 + 마무리 = 히트박스 4회, 간격이 벌어져 있어야 한다
	local env = runSample("flame")
	eq("화염 연격 히트박스 4회", #env.hits, 4)
	check("반복 3타가 시간차를 두고 실행", env.hits[2].time > env.hits[1].time and env.hits[3].time > env.hits[2].time, string.format("%.2f / %.2f / %.2f", env.hits[1].time, env.hits[2].time, env.hits[3].time))
	eq("마무리 타격이 가장 강함", env.hits[4].damage, 22)
	check("그랍 없이 진행", env.grabCount == 0 and env.hits[1].whileGrabbed == false)

	-- 천둥 참격: 투사체 1회, 자세 뒤에 발사
	local thunder = runSample("thunder")
	eq("천둥 참격 투사체 1회", #thunder.projectiles, 1)
	eq("참격 형태", thunder.projectiles[1].shape, "slash")
	check("자세 이후에 발사", thunder.projectiles[1].time > 0.1, tostring(thunder.projectiles[1].time))

	-- 그랍 패대기: 잡기 → 잡힌 대상 연타 4회 → 던지기
	local grab = runSample("grab")
	eq("그랍 1회", grab.grabCount, 1)
	eq("히트박스 5회 (잡기 전 1 + 잡고 3 + 마무리 1)", #grab.hits, 5)
	check("첫 타격은 잡기 전", grab.hits[1].whileGrabbed == false)
	check("나머지는 잡고 있을 때", grab.hits[2].whileGrabbed and grab.hits[3].whileGrabbed and grab.hits[4].whileGrabbed and grab.hits[5].whileGrabbed)
	check("잡힌 대상 기준 히트박스", grab.hits[2].anchor == "grabbed")
	check("던지기가 마지막에 실행", grab.released ~= nil and grab.released.time >= grab.hits[5].time, grab.released and string.format("%.2f", grab.released.time) or "nil")
	eq("던지기 속도 95", grab.released and grab.released.speed or -1, 95)

	-- 천공 강타: 이동 블록 2회(위/아래) 뒤에 광역 히트박스
	local meteor, meteorCleaned = runSample("meteor")
	eq("천공 강타 히트박스 1회", #meteor.hits, 1)
	eq("광역 데미지 26", meteor.hits[1].damage, 26)
	local moveCount = 0
	for _, entry in meteorCleaned.blocks do
		if entry.id == "Move" then
			moveCount += 1
		end
	end
	eq("돌진/도약 블록 2회", moveCount, 2)
end

print(string.format("\n결과: %d 통과 / %d 실패", passed, failed))
if failed > 0 then
	error("테스트 실패")
end
