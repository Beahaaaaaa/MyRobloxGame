--!nonstrict
--[[
	블록 인터프리터 — 순수 Luau (Roblox API 없음)

	블록 목록을 위에서 아래로 실행한다.
	 - Wait / Pose / Move 같은 "즉시 끝나는 블록"은 env.run(block, index) 로 넘긴다.
	 - Loop ~ EndLoop 사이 블록은 N회 반복한다 (중첩 가능).
	 - env.mark(index) 는 디버그 하이라이트용, env.wait(sec) 는 대기,
	   env.cancelled() 가 true 를 돌려주면 그 자리에서 멈춘다.

	서버는 이 인터프리터를 코루틴에서 돌리고, 테스트는 가짜 env 를 넣어 실행 순서를 검증한다.
]]

local SkillInterpreter = {}

SkillInterpreter.MAX_STEPS = 400

-- 반환: 성공 여부, 메시지, 실행한 스텝 수
function SkillInterpreter.run(blocks: { any }, env: any, limits: any?): (boolean, string?, number)
	limits = limits or {}
	local maxSteps = limits.maxSteps or SkillInterpreter.MAX_STEPS
	local maxLoopDepth = limits.maxLoopDepth or 3

	if type(blocks) ~= "table" or #blocks == 0 then
		return false, "블록이 없습니다.", 0
	end

	local loopStack = {}
	local index: number = 1
	local steps: number = 0
	local executed: number = 0

	while index <= #blocks do
		if env.cancelled and env.cancelled() then
			return false, "취소됨", steps
		end
		steps += 1
		if steps > maxSteps then
			return false, "실행 스텝 초과", steps
		end

		local block = blocks[index]
		if env.mark and block.id ~= "EndLoop" then
			env.mark(index, block)
		end

		if block.id == "Loop" then
			local count = math.floor(tonumber(block.params and block.params.count) or 1)
			if count < 1 then
				count = 1
			end
			if #loopStack + 1 > maxLoopDepth then
				return false, "반복 중첩 초과", steps
			end
			table.insert(loopStack, { startIndex = index, remaining = count })
			index += 1
		elseif block.id == "EndLoop" then
			local top = loopStack[#loopStack]
			if top then
				top.remaining -= 1
				if top.remaining > 0 then
					index = top.startIndex + 1
				else
					table.remove(loopStack)
					index += 1
				end
			else
				-- 짝이 없는 반복 끝: 그냥 지나간다 (검증기가 이미 막지만 안전하게)
				index += 1
			end
		elseif block.id == "Wait" then
			executed += 1
			local seconds = tonumber(block.params and block.params.seconds) or 0
			env.wait(math.clamp(seconds, 0, 5))
			index += 1
		else
			executed += 1
			local ok, message = env.run(block, index)
			if ok == false then
				return false, message or "블록 실행 실패", steps
			end
			index += 1
		end
	end

	return true, nil, steps
end

-- 실행 순서를 미리 계산해 본다 (테스트/디버그용: 블록 index 만 나열)
function SkillInterpreter.trace(blocks: { any }, limits: any?): { number }
	local trace = {}
	SkillInterpreter.run(blocks, {
		mark = function(index)
			table.insert(trace, index)
		end,
		run = function() end,
		wait = function() end,
		cancelled = function()
			return false
		end,
	}, limits)
	return trace
end

return SkillInterpreter
