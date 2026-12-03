--!nonstrict
--[[
	🦖 스킬 상태 — 순수 Luau (Roblox API 없음)

	  1 / Q  ⚡ 하이퍼 대쉬 : 0.45초 초고속 + 무적 + 앞 장애물 분쇄
	  2 / E  🛡️ 배리어      : 5초 보호막 (장애물 1회 방어) + 켤 때 앞 장애물 폭파
	  3 / R  🔥 슈퍼 점프   : 공중 대도약 + 2.5초 슬로우 모션

	쿨다운·지속시간·모디파이어 계산만 담당하고, 실제 이동은 RunnerPhysics 가 한다.
]]

local Config = require(if script then script.Parent.Config else "./Config")

local Skills = {}
Skills.__index = Skills

local ORDER = { "dash", "barrier", "superJump" }

function Skills.new(): any
	local self = setmetatable({ slots = {}, order = ORDER }, Skills)
	for _, key in ORDER do
		self.slots[key] = {
			key = key,
			def = Config.Skills[key],
			cooldown = 0,
			active = 0,
			charges = 0,
			uses = 0,
		}
	end
	return self
end

function Skills:reset()
	for index = 1, #ORDER do
		local slot = self.slots[ORDER[index]]
		slot.cooldown = 0
		slot.active = 0
		slot.charges = 0
		slot.uses = 0
	end
end

function Skills:update(dt: number)
	for index = 1, #ORDER do
		local slot = self.slots[ORDER[index]]
		if slot.cooldown > 0 then
			slot.cooldown = math.max(0, slot.cooldown - dt)
		end
		if slot.active > 0 then
			slot.active = math.max(0, slot.active - dt)
			if slot.active == 0 then
				slot.charges = 0
			end
		end
	end
end

function Skills:get(key: string): any
	return self.slots[key]
end

function Skills:ready(key: string): boolean
	local slot = self.slots[key]
	return slot ~= nil and slot.cooldown <= 0 and slot.active <= 0
end

-- 0 = 방금 썼음, 1 = 준비 완료 (HUD 원형 게이지용)
function Skills:charge(key: string): number
	local slot = self.slots[key]
	if not slot then
		return 0
	end
	if slot.cooldown <= 0 then
		return 1
	end
	return math.clamp(1 - slot.cooldown / slot.def.cooldown, 0, 1)
end

function Skills:use(key: string, state: any, world: any): (boolean, string?)
	local slot = self.slots[key]
	if not slot then
		return false, "없는 스킬"
	end
	if slot.cooldown > 0 then
		return false, string.format("%.1f초 뒤 사용 가능", slot.cooldown)
	end
	if slot.active > 0 then
		return false, "이미 사용 중"
	end

	local def = slot.def
	slot.uses += 1
	slot.cooldown = def.cooldown

	if key == "dash" then
		slot.active = def.duration
		return true, "하이퍼 대쉬!"
	elseif key == "barrier" then
		slot.active = def.duration
		slot.charges = 1
		if world then
			world:shatterAhead(state.x, def.weaponReach)
		end
		return true, "배리어 전개!"
	elseif key == "superJump" then
		slot.active = def.duration
		state.vy = def.jumpVelocity
		state.onGround = false
		state.jumps = 1
		state.y += 0.05
		return true, "슈퍼 점프 + 슬로우 모션!"
	end
	return false, "알 수 없는 스킬"
end

-- 물리에 넘기는 모디파이어
function Skills:mods(): any
	local dash = self.slots.dash
	local barrier = self.slots.barrier
	local superJump = self.slots.superJump
	local dashing = dash.active > 0
	return {
		speedMul = dashing and Config.Runner.DashSpeedMul or 1,
		invincible = dashing or (barrier.active > 0 and barrier.charges > 0),
		breaker = dashing and Config.Skills.dash.breaksObstacles,
		breakerActive = dashing,
		timeScale = superJump.active > 0 and Config.Skills.superJump.timeScale or 1,
		dashing = dashing,
		barrierUp = barrier.active > 0 and barrier.charges > 0,
		slowMotion = superJump.active > 0,
	}
end

-- 배리어가 막아 줬다면 보호막 1회 소모
function Skills:absorb(): boolean
	local barrier = self.slots.barrier
	if barrier.active > 0 and barrier.charges > 0 then
		barrier.charges = 0
		barrier.active = 0
		return true
	end
	return false
end

return Skills
