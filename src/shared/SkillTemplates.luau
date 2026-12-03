--!nonstrict
--[[
	샘플 스킬 — 순수 Luau
	에디터의 "샘플 불러오기" 버튼이 이 중 하나를 빈 슬롯에 채워 준다.
	처음 시작할 때 슬롯은 전부 비어 있고, 플레이어가 직접 블록을 쌓는 것이 기본이다.
]]

local BlockTypes = require(if script then script.Parent.BlockTypes else "./BlockTypes")

local SkillTemplates = {}

local function block(id: string, params: { [string]: any }?, uid: string?)
	local merged = BlockTypes.defaultParams(id)
	for key, value in (params or {}) do
		merged[key] = value
	end
	return { uid = uid or id, id = id, params = merged }
end

SkillTemplates.samples = {
	{
		key = "flame",
		title = "화염 연격",
		desc = "기 모으기 → 3연타 → 어퍼컷 마무리",
		cooldown = 6,
		blocks = function()
			return {
				block("Pose", { preset = "charge", transition = 0.3, hold = 0.2 }),
				block("VFX", { kind = "aura", color = "orange", size = 4, position = "front", lifetime = 0.8 }),
				block("Loop", { count = 3 }),
				block("Pose", { preset = "jab", transition = 0.06, hold = 0.02 }),
				block("Hitbox", { sizeX = 5, sizeY = 5, sizeZ = 6, offsetForward = 3, damage = 8, knockback = 12, stun = 0.1, maxTargets = 2 }),
				block("VFX", { kind = "spark", color = "orange", size = 2, position = "front", lifetime = 0.3 }),
				block("Hitstop", { duration = 0.04, strength = 1, target = "victim" }),
				block("Wait", { seconds = 0.12 }),
				block("EndLoop", {}),
				block("Pose", { preset = "uppercut", transition = 0.12, hold = 0.05 }),
				block("Hitbox", { sizeX = 6, sizeY = 6, sizeZ = 6, offsetForward = 3, damage = 22, knockback = 45, launch = 30, stun = 0.6, guardBreak = true }),
				block("VFX", { kind = "explosion", color = "orange", size = 5, position = "front", lifetime = 0.6 }),
				block("CameraShake", { intensity = 1.4, duration = 0.3, target = "both" }),
				block("Pose", { preset = "rest", transition = 0.25 }),
			}
		end,
	},
	{
		key = "thunder",
		title = "천둥 참격",
		desc = "검기를 날려 멀리 있는 적을 베고, 명중하면 폭발",
		cooldown = 5,
		blocks = function()
			return {
				block("Pose", { preset = "slash", transition = 0.12, hold = 0.08 }),
				block("Wait", { seconds = 0.06 }),
				block("Projectile", { shape = "slash", color = "cyan", size = 2, speed = 150, range = 90, pierce = true, damage = 20, knockback = 25, explode = true, explodeSize = 4 }),
				block("CameraShake", { intensity = 0.8, duration = 0.2, target = "victim" }),
				block("Wait", { seconds = 0.25 }),
				block("Pose", { preset = "rest", transition = 0.2 }),
			}
		end,
	},
	{
		key = "grab",
		title = "그랍 패대기",
		desc = "잡아서 3연타 후 던져 버린다",
		cooldown = 8,
		blocks = function()
			return {
				block("Pose", { preset = "jab", transition = 0.08, hold = 0.02 }),
				block("Hitbox", { damage = 5, knockback = 0, stun = 0.25, sizeX = 5, sizeY = 5, sizeZ = 5 }),
				block("Grab", { sizeX = 6, sizeY = 6, sizeZ = 6, distance = 3.2, holdTime = 1.4, throwSpeed = 55, throwLaunch = 10 }),
				block("Pose", { preset = "overhead", transition = 0.14, hold = 0.04 }),
				block("Loop", { count = 3 }),
				block("Hitbox", { anchor = "grabbed", damage = 12, knockback = 0, stun = 0.25, sizeX = 6, sizeY = 6, sizeZ = 6, offsetForward = 0 }),
				block("Wait", { seconds = 0.14 }),
				block("EndLoop", {}),
				block("Pose", { preset = "kick", transition = 0.1, hold = 0.05 }),
				block("Hitbox", { anchor = "grabbed", damage = 18, knockback = 0, stun = 0.5, guardBreak = true }),
				block("ReleaseGrab", { throwSpeed = 95, throwLaunch = 40, damage = 15 }),
				block("VFX", { kind = "explosion", color = "red", size = 5, position = "front", lifetime = 0.5 }),
				block("CameraShake", { intensity = 1.6, duration = 0.3, target = "both" }),
			}
		end,
	},
	{
		key = "meteor",
		title = "천공 강타",
		desc = "높이 뛰어올라 내려찍는 광역 강타",
		cooldown = 9,
		blocks = function()
			return {
				block("Pose", { preset = "charge", transition = 0.2, hold = 0.1 }),
				block("Move", { direction = "up", power = 95, duration = 0.35, ghost = true }),
				block("Pose", { preset = "air", transition = 0.2 }),
				block("Wait", { seconds = 0.22 }),
				block("Move", { direction = "down", power = 150, duration = 0.22, ghost = true }),
				block("Hitbox", { sizeX = 9, sizeY = 6, sizeZ = 9, offsetUp = -1, damage = 26, knockback = 30, stun = 1, guardBreak = true, maxTargets = 6 }),
				block("VFX", { kind = "crater", color = "gold", size = 7, position = "me", lifetime = 1.2 }),
				block("VFX", { kind = "ring", color = "gold", size = 6, position = "me", lifetime = 0.6 }),
				block("CameraShake", { intensity = 2, duration = 0.45, target = "both" }),
				block("Pose", { preset = "rest", transition = 0.3 }),
			}
		end,
	},
}

function SkillTemplates.buildSample(key: string)
	for _, sample in SkillTemplates.samples do
		if sample.key == key then
			local blocks = sample.blocks()
			for index, entry in blocks do
				entry.uid = string.format("%s_%d", key, index)
			end
			return { title = sample.title, cooldown = sample.cooldown, blocks = blocks }
		end
	end
	return nil
end

function SkillTemplates.sampleTitles(): { { key: string, title: string, desc: string } }
	local list = {}
	for _, sample in SkillTemplates.samples do
		table.insert(list, { key = sample.key, title = sample.title, desc = sample.desc })
	end
	return list
end

return SkillTemplates
