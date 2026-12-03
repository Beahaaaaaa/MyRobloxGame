--!nonstrict
--[[
	스킬(블록 목록) 검증기 — 순수 Luau (Roblox API 없음)

	클라이언트는 자유롭게 블록을 쌓고, 서버는 이 검증기를 반드시 통과한 스킬만 실행한다.
	에디터 UI 도 같은 검증기를 돌려서 빨간 오류 문구를 바로 보여 준다.
]]

-- Roblox 에서는 script.Parent, 순수 Luau 테스트에서는 상대 경로 require
local BlockTypes = require(if script then script.Parent.BlockTypes else "./BlockTypes")

local SkillValidator = {}

SkillValidator.LIMITS = {
	maxBlocks = 64,           -- 스킬 하나의 최대 블록 수
	maxLoopDepth = 3,         -- Loop 중첩 최대 깊이
	maxLoopCount = 20,        -- Loop 1회 최대 반복 횟수
	maxWait = 5,              -- Wait 한 번의 최대 시간(초)
	maxTotalDuration = 14,    -- 스킬 전체 예상 실행 시간(초)
	maxSteps = 400,           -- 실행 스텝 상한
	maxNameLength = 24,       -- 스킬 이름 길이
	minCooldown = 1,          -- 쿨다운 최소(초)
	maxCooldown = 60,         -- 쿨다운 최대(초)
	defaultCooldown = 6,      -- 기본 쿨다운
	slots = 4,                -- 스킬 슬롯 수
}

local MAX_ANALYZE_STEPS = 100000

local function clampNumber(value: any, min: number, max: number, fallback: number): number
	local number = tonumber(value)
	if number == nil or number ~= number then
		return fallback
	end
	if number < min then
		return min
	elseif number > max then
		return max
	end
	return number
end

local function roundTo(value: number, step: number): number
	if step <= 0 then
		return value
	end
	return math.floor(value / step + 0.5) * step
end

-- 파라미터 하나를 카탈로그에 맞춰 정리한다.
local function sanitizeParam(param: any, raw: any): any
	if param.kind == "number" or param.kind == "slider" then
		local value = clampNumber(raw, param.min or 0, param.max or 100, param.default)
		local step = param.step or 0.01
		value = roundTo(value, step)
		return clampNumber(value, param.min or 0, param.max or 100, param.default)
	elseif param.kind == "select" then
		for _, option in param.options or {} do
			if option.value == raw then
				return raw
			end
		end
		return param.default
	elseif param.kind == "toggle" then
		if raw == nil then
			return param.default == true
		end
		return raw == true
	end
	return param.default
end

-- 블록 하나를 정리. 알 수 없는 블록이면 nil.
function SkillValidator.sanitizeBlock(raw: any): any
	if type(raw) ~= "table" then
		return nil
	end
	local id = raw.id
	if type(id) ~= "string" then
		return nil
	end
	local detail = BlockTypes.byId[id]
	if not detail then
		return nil
	end
	local params = {}
	local rawParams = type(raw.params) == "table" and raw.params or {}
	for _, param in detail.params do
		params[param.key] = sanitizeParam(param, rawParams[param.key])
	end
	return { id = id, params = params }
end

-- 블록 목록의 예상 실행 시간과 스텝 수.
--   Loop 안쪽 비용 × 반복 횟수 로 계산한다.
function SkillValidator.analyze(blocks: { any }): (number, number)
	local function blockCost(block: any): number
		local params = block.params or {}
		if block.id == "Wait" then
			return clampNumber(params.seconds, 0, SkillValidator.LIMITS.maxWait, 0)
		elseif block.id == "Pose" then
			return clampNumber(params.transition, 0, 2, 0) + clampNumber(params.hold, 0, 3, 0)
		elseif block.id == "Move" then
			return clampNumber(params.duration, 0, 1, 0)
		end
		return 0
	end

	local function analyzeRange(startIndex: number): (number, number, number)
		local cost = 0
		local steps = 0
		local index = startIndex
		while index <= #blocks do
			local block = blocks[index]
			if block.id == "EndLoop" then
				return cost, steps, index + 1
			elseif block.id == "Loop" then
				local count = math.floor(clampNumber(block.params and block.params.count, 1, SkillValidator.LIMITS.maxLoopCount, 1))
				local bodyCost, bodySteps, nextIndex = analyzeRange(index + 1)
				cost += math.min(bodyCost * count, MAX_ANALYZE_STEPS)
				steps += math.min(bodySteps * count, MAX_ANALYZE_STEPS)
				index = nextIndex
			else
				cost += blockCost(block)
				steps += 1
				index = index + 1
			end
		end
		return cost, steps, index
	end

	local cost, steps = analyzeRange(1)
	return cost, steps
end

-- 스킬 전체 검증. ok=false 면 errors 를 그대로 UI 에 보여 준다.
function SkillValidator.validate(rawSkill: any): (boolean, any?, { string })
	local errors = {}
	if type(rawSkill) ~= "table" then
		return false, nil, { "스킬 데이터가 올바르지 않습니다." }
	end

	local name = type(rawSkill.title) == "string" and rawSkill.title or "내 스킬"
	name = string.gsub(name, "^%s*(.-)%s*$", "%1")
	if name == "" then
		name = "내 스킬"
	end
	if #name > SkillValidator.LIMITS.maxNameLength then
		name = string.sub(name, 1, SkillValidator.LIMITS.maxNameLength)
		table.insert(errors, string.format("이름은 %d자까지입니다.", SkillValidator.LIMITS.maxNameLength))
	end

	local cooldown = clampNumber(rawSkill.cooldown, SkillValidator.LIMITS.minCooldown, SkillValidator.LIMITS.maxCooldown, SkillValidator.LIMITS.defaultCooldown)
	cooldown = roundTo(cooldown, 0.5)

	local rawBlocks = type(rawSkill.blocks) == "table" and rawSkill.blocks or {}
	if #rawBlocks == 0 then
		table.insert(errors, "블록이 하나도 없습니다. 왼쪽 팔레트에서 블록을 추가하세요.")
	end
	if #rawBlocks > SkillValidator.LIMITS.maxBlocks then
		table.insert(errors, string.format("블록은 %d개까지 넣을 수 있습니다. (지금 %d개)", SkillValidator.LIMITS.maxBlocks, #rawBlocks))
	end

	local blocks = {}
	local depth = 0
	local maxDepth = 0
	for index, rawBlock in rawBlocks do
		local block = SkillValidator.sanitizeBlock(rawBlock)
		if not block then
			table.insert(errors, string.format("%d번 블록: 알 수 없는 블록입니다.", index))
		else
			if block.id == "EndLoop" then
				depth = math.max(0, depth - 1)
			end
			if block.id == "Loop" then
				depth = depth + 1
				maxDepth = math.max(maxDepth, depth)
			end
			table.insert(blocks, block)
		end
	end

	if depth ~= 0 then
		table.insert(errors, "'반복 시작'과 '반복 끝'의 짝이 맞지 않습니다.")
	end
	if maxDepth > SkillValidator.LIMITS.maxLoopDepth then
		table.insert(errors, string.format("반복은 %d겹까지 중첩할 수 있습니다.", SkillValidator.LIMITS.maxLoopDepth))
	end

	local duration, steps = SkillValidator.analyze(blocks)
	if duration > SkillValidator.LIMITS.maxTotalDuration then
		table.insert(errors, string.format("스킬이 너무 깁니다 (예상 %.1f초 / 최대 %d초). 반복 횟수나 대기 시간을 줄이세요.", duration, SkillValidator.LIMITS.maxTotalDuration))
	end
	if steps > SkillValidator.LIMITS.maxSteps then
		table.insert(errors, string.format("실행 스텝이 너무 많습니다 (%d / 최대 %d).", steps, SkillValidator.LIMITS.maxSteps))
	end

	local cleaned = {
		title = name,
		cooldown = cooldown,
		blocks = blocks,
		duration = duration,
		steps = steps,
	}

	if #errors > 0 then
		return false, cleaned, errors
	end
	return true, cleaned, errors
end

function SkillValidator.emptySkill(slot: number)
	return {
		title = string.format("스킬 %d", slot),
		cooldown = SkillValidator.LIMITS.defaultCooldown,
		blocks = {},
	}
end

return SkillValidator
