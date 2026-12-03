--!strict
--[[
	블록 카탈로그 (순수 Luau 모듈 — Roblox API 를 쓰지 않는다)

	에디터 UI · 서버 검증 · 서버 인터프리터가 모두 이 파일 하나를 읽는다.
	블록을 추가하려면 BlockTypes.list 에 항목을 하나 더 넣고,
	서버(SkillInterpreter 의 env.run 쪽)에서 그 id 를 처리하면 된다.
]]

local BlockTypes = {}

-- 카테고리 (에디터 왼쪽 팔레트 순서)
BlockTypes.categories = {
	{ key = "control", label = "흐름", icon = "⏱️", color = "#3B82F6" },
	{ key = "animation", label = "애니메이션 / 자세", icon = "🦴", color = "#A855F7" },
	{ key = "movement", label = "이동", icon = "🏃", color = "#22C55E" },
	{ key = "hit", label = "히트박스 & 그랍", icon = "💥", color = "#EF4444" },
	{ key = "projectile", label = "투사체", icon = "🔥", color = "#F97316" },
	{ key = "vfx", label = "이펙트 & 타격감", icon = "✨", color = "#EAB308" },
}

-- 색상 팔레트 (UI 드롭다운 값 → 서버에서 Color3 로 변환)
BlockTypes.palette = {
	{ value = "white", label = "흰색", rgb = { 255, 255, 255 } },
	{ value = "blue", label = "파랑", rgb = { 70, 150, 255 } },
	{ value = "cyan", label = "하늘", rgb = { 90, 230, 255 } },
	{ value = "red", label = "빨강", rgb = { 255, 70, 70 } },
	{ value = "orange", label = "주황", rgb = { 255, 140, 40 } },
	{ value = "gold", label = "금색", rgb = { 255, 210, 70 } },
	{ value = "purple", label = "보라", rgb = { 175, 90, 255 } },
	{ value = "green", label = "초록", rgb = { 80, 240, 130 } },
	{ value = "pink", label = "분홍", rgb = { 255, 110, 190 } },
	{ value = "black", label = "검정", rgb = { 30, 30, 34 } },
}

-- ── 파라미터 도우미 ─────────────────────────────────────────────
local function num(key: string, label: string, default: number, min: number, max: number, step: number, unit: string?, hint: string?)
	return { key = key, label = label, kind = "number", default = default, min = min, max = max, step = step, unit = unit, hint = hint }
end

local function slider(key: string, label: string, default: number, min: number, max: number, step: number, unit: string?)
	return { key = key, label = label, kind = "slider", default = default, min = min, max = max, step = step, unit = unit }
end

local function select(key: string, label: string, default: string, options: { { value: string, label: string } }, hint: string?)
	return { key = key, label = label, kind = "select", default = default, options = options, hint = hint }
end

local function toggle(key: string, label: string, default: boolean, hint: string?)
	return { key = key, label = label, kind = "toggle", default = default, hint = hint }
end

local function colorParam(default: string)
	local opts = {}
	for _, entry in BlockTypes.palette do
		table.insert(opts, { value = entry.value, label = entry.label })
	end
	return select("color", "색상", default, opts, "프리셋 팔레트에서 고른다")
end

local POSITION_OPTIONS = {
	{ value = "me", label = "내 위치" },
	{ value = "front", label = "내 앞" },
	{ value = "grabbed", label = "잡힌 대상" },
	{ value = "up", label = "내 위" },
}

local DIRECTION_OPTIONS = {
	{ value = "forward", label = "앞" },
	{ value = "back", label = "뒤" },
	{ value = "left", label = "왼쪽" },
	{ value = "right", label = "오른쪽" },
	{ value = "up", label = "위(도약)" },
	{ value = "down", label = "아래(내려찍기)" },
}

local POSE_OPTIONS = {
	{ value = "rest", label = "기본 자세로" },
	{ value = "jab", label = "주먹 지르기 (잽)" },
	{ value = "cross", label = "강한 스트레이트" },
	{ value = "hook", label = "훅" },
	{ value = "uppercut", label = "어퍼컷" },
	{ value = "overhead", label = "내려찍기" },
	{ value = "slash", label = "베기 (참격)" },
	{ value = "kick", label = "돌려차기" },
	{ value = "charge", label = "기 모으기" },
	{ value = "push", label = "양손 내밀기" },
	{ value = "air", label = "공중 포즈" },
	{ value = "guard", label = "가드 자세" },
	{ value = "win", label = "승리 포즈" },
	{ value = "custom", label = "직접 각도 지정" },
}

-- ── 블록 목록 ─────────────────────────────────────────────────
BlockTypes.list = {
	-- ⏱️ 흐름 --------------------------------------------------
	{
		id = "Wait",
		category = "control",
		label = "기다리기",
		icon = "⏱️",
		desc = "지정한 시간(초)만큼 기다린다. 다단히트 사이 간격에 쓴다.",
		params = { num("seconds", "대기 시간", 0.15, 0.02, 5, 0.01, "초") },
	},
	{
		id = "Loop",
		category = "control",
		label = "반복 시작",
		icon = "🔁",
		desc = "반복 끝 블록까지를 N회 반복한다. 중첩해서 연속 공격을 만들 수 있다.",
		params = { num("count", "반복 횟수", 3, 1, 20, 1, "회") },
	},
	{
		id = "EndLoop",
		category = "control",
		label = "반복 끝",
		icon = "⏹️",
		desc = "가장 가까운 '반복 시작'의 끝 지점.",
		params = {},
	},

	-- 🦴 애니메이션 / 자세 -------------------------------------
	{
		id = "Pose",
		category = "animation",
		label = "자세 바꾸기",
		icon = "🦴",
		desc = "에셋 ID 없이 관절을 돌려 자세를 만든다. R6/R15 캐릭터 모두 자동 대응.",
		params = {
			select("preset", "동작", "jab", POSE_OPTIONS),
			num("transition", "전환 시간", 0.12, 0.02, 1.5, 0.02, "초"),
			num("hold", "자세 유지", 0.1, 0, 3, 0.02, "초", "0이면 다음 블록으로 바로 넘어간다"),
			toggle("holdPose", "자세를 계속 유지", true, "끄면 다음 자세/스킬 종료 시 기본 자세로 돌아간다"),
			-- 직접 각도 지정 (preset = custom 일 때만 UI 에 표시)
			{ key = "rArmX", label = "오른팔 앞뒤", kind = "slider", default = -80, min = -180, max = 180, step = 5, unit = "°", depends = { key = "preset", value = "custom" } },
			{ key = "rArmY", label = "오른팔 비틀기", kind = "slider", default = 0, min = -90, max = 90, step = 5, unit = "°", depends = { key = "preset", value = "custom" } },
			{ key = "rArmZ", label = "오른팔 옆으로", kind = "slider", default = 0, min = -90, max = 90, step = 5, unit = "°", depends = { key = "preset", value = "custom" } },
			{ key = "lArmX", label = "왼팔 앞뒤", kind = "slider", default = -80, min = -180, max = 180, step = 5, unit = "°", depends = { key = "preset", value = "custom" } },
			{ key = "lArmY", label = "왼팔 비틀기", kind = "slider", default = 0, min = -90, max = 90, step = 5, unit = "°", depends = { key = "preset", value = "custom" } },
			{ key = "lArmZ", label = "왼팔 옆으로", kind = "slider", default = 0, min = -90, max = 90, step = 5, unit = "°", depends = { key = "preset", value = "custom" } },
			{ key = "torsoX", label = "몸통 앞뒤", kind = "slider", default = 0, min = -60, max = 60, step = 5, unit = "°", depends = { key = "preset", value = "custom" } },
			{ key = "torsoY", label = "몸통 돌리기", kind = "slider", default = 0, min = -90, max = 90, step = 5, unit = "°", depends = { key = "preset", value = "custom" } },
			{ key = "neckX", label = "고개 숙임", kind = "slider", default = 0, min = -45, max = 45, step = 5, unit = "°", depends = { key = "preset", value = "custom" } },
		},
	},

	-- 🏃 이동 --------------------------------------------------
	{
		id = "Move",
		category = "movement",
		label = "돌진 / 도약",
		icon = "🏃",
		desc = "캐릭터를 지정한 방향으로 내보낸다. 돌진·도약·내려찍기 시작에 쓴다.",
		params = {
			select("direction", "방향", "forward", DIRECTION_OPTIONS),
			num("power", "힘(속도)", 70, 10, 220, 5, "스터드/초"),
			num("duration", "지속 시간", 0.16, 0.05, 1, 0.02, "초"),
			toggle("ghost", "잔상 이펙트", true),
		},
	},

	-- 💥 히트박스 & 그랍 ---------------------------------------
	{
		id = "Hitbox",
		category = "hit",
		label = "히트박스",
		icon = "💥",
		desc = "캐릭터 앞(또는 지정 위치)에 판정 상자를 만들어 데미지를 준다.",
		params = {
			num("sizeX", "가로 (X)", 5, 1, 24, 0.5, "스터드"),
			num("sizeY", "높이 (Y)", 5, 1, 24, 0.5, "스터드"),
			num("sizeZ", "깊이 (Z)", 5, 1, 32, 0.5, "스터드"),
			num("offsetForward", "앞으로", 3, -8, 20, 0.5, "스터드"),
			num("offsetUp", "위로", 0, -8, 12, 0.5, "스터드"),
			select("anchor", "기준 위치", "me", {
				{ value = "me", label = "내 캐릭터 기준" },
				{ value = "grabbed", label = "잡힌 대상 기준" },
			}),
			num("damage", "데미지", 12, 0, 200, 1, nil),
			num("knockback", "넉백", 18, 0, 220, 1, nil),
			num("launch", "띄우기(위로)", 0, 0, 160, 2, nil, "값이 크면 상대가 하늘로 뜬다"),
			num("stun", "스턴 시간", 0, 0, 3, 0.05, "초"),
			toggle("guardBreak", "가드 무시(가드 브레이크)", false),
			num("maxTargets", "최대 타격 수", 3, 1, 10, 1, "명"),
		},
	},
	{
		id = "Grab",
		category = "hit",
		label = "그랍 / 잡기",
		icon = "🫳",
		desc = "앞에 있는 대상을 잡아 내 앞에 고정한다. 이후 블록으로 패대기·연타·던지기.",
		params = {
			num("sizeX", "판정 가로", 5, 1, 20, 0.5, "스터드"),
			num("sizeY", "판정 높이", 5, 1, 20, 0.5, "스터드"),
			num("sizeZ", "판정 깊이", 5, 1, 20, 0.5, "스터드"),
			num("distance", "앞으로", 3, 1, 12, 0.5, "스터드"),
			num("holdTime", "유지 시간", 1, 0.1, 4, 0.1, "초", "이 시간이 지나면 자동으로 던진다"),
			num("throwSpeed", "던지기 속도", 55, 0, 200, 5, "스터드/초"),
			num("throwLaunch", "던질 때 띄우기", 10, 0, 120, 2, nil),
			toggle("grabbedIsInvulnerable", "잡은 동안 대상 무적", false),
		},
	},
	{
		id = "ReleaseGrab",
		category = "hit",
		label = "그랍 해제 / 던지기",
		icon = "🤾",
		desc = "잡고 있는 대상을 즉시 놓거나 던진다.",
		params = {
			num("throwSpeed", "던지기 속도", 70, 0, 220, 5, "스터드/초", "0이면 그냥 놓는다"),
			num("throwLaunch", "띄우기", 20, 0, 140, 2, nil),
			num("damage", "던질 때 데미지", 10, 0, 100, 1, nil),
		},
	},

	-- 🔥 투사체 ------------------------------------------------
	{
		id = "Projectile",
		category = "projectile",
		label = "투사체 발사",
		icon = "🔥",
		desc = "구체·검기·빔·파동을 발사한다. 명중 시 데미지와 폭발 이펙트.",
		params = {
			select("shape", "형태", "orb", {
				{ value = "orb", label = "구체" },
				{ value = "slash", label = "검기 참격" },
				{ value = "beam", label = "레이저 빔" },
				{ value = "wave", label = "파동" },
			}),
			colorParam("blue"),
			num("size", "크기", 1.6, 0.4, 8, 0.1, "배"),
			num("speed", "속도", 110, 10, 400, 5, nil),
			num("range", "사거리", 80, 5, 300, 5, "스터드"),
			toggle("pierce", "관통", false, "켜면 여러 명을 꿰뚫는다"),
			num("damage", "데미지", 18, 0, 200, 1, nil),
			num("knockback", "넉백", 25, 0, 220, 1, nil),
			num("launch", "띄우기", 0, 0, 140, 2, nil),
			toggle("explode", "명중 시 폭발", true),
			num("explodeSize", "폭발 크기", 6, 1, 24, 0.5, "스터드"),
		},
	},

	-- ✨ 이펙트 & 타격감 ---------------------------------------
	{
		id = "VFX",
		category = "vfx",
		label = "이펙트",
		icon = "✨",
		desc = "폭발·충격파 링·참격·번개·오라·크레이터를 재생한다. (데미지 없음)",
		params = {
			select("kind", "종류", "explosion", {
				{ value = "explosion", label = "폭발" },
				{ value = "ring", label = "충격파 링" },
				{ value = "slash", label = "참격 슬래시" },
				{ value = "spark", label = "번개 스파크" },
				{ value = "aura", label = "기 모으기 오라" },
				{ value = "crater", label = "지면 크레이터" },
			}),
			colorParam("gold"),
			num("size", "크기", 4, 0.5, 24, 0.5, "배"),
			select("position", "위치", "me", POSITION_OPTIONS),
			num("offsetForward", "앞으로", 3, -8, 20, 0.5, "스터드"),
			num("lifetime", "유지 시간", 0.7, 0.1, 4, 0.1, "초"),
		},
	},
	{
		id = "CameraShake",
		category = "vfx",
		label = "화면 흔들림",
		icon = "📳",
		desc = "때리는 사람과 맞는 사람 화면을 흔든다.",
		params = {
			slider("intensity", "세기", 0.9, 0.1, 4, 0.1),
			num("duration", "시간", 0.25, 0.05, 2, 0.05, "초"),
			select("target", "대상", "victim", {
				{ value = "victim", label = "맞는 사람" },
				{ value = "attacker", label = "나" },
				{ value = "both", label = "둘 다" },
			}),
		},
	},
	{
		id = "Hitstop",
		category = "vfx",
		label = "히트스톱",
		icon = "⏸️",
		desc = "타격 순간 아주 짧게 멈춰 타격감을 준다.",
		params = {
			num("duration", "멈춤 시간", 0.06, 0.01, 0.4, 0.01, "초"),
			slider("strength", "강도", 1, 0.1, 3, 0.1),
			select("target", "대상", "both", {
				{ value = "victim", label = "맞는 사람" },
				{ value = "attacker", label = "나" },
				{ value = "both", label = "둘 다" },
			}),
		},
	},
}

-- ── 인덱스 ─────────────────────────────────────────────────────
BlockTypes.byId = {}
for _, block in BlockTypes.list do
	BlockTypes.byId[block.id] = block
end

function BlockTypes.get(id: string)
	return BlockTypes.byId[id]
end

function BlockTypes.categoryOrder(key: string): number
	for index, category in BlockTypes.categories do
		if category.key == key then
			return index
		end
	end
	return 99
end

-- 기본 파라미터 표
function BlockTypes.defaultParams(id: string): { [string]: any }
	local block = BlockTypes.byId[id]
	local params = {}
	if not block then
		return params
	end
	for _, param in block.params do
		params[param.key] = param.default
	end
	return params
end

-- 새 블록 인스턴스 (에디터가 팔레트에서 클릭할 때 사용)
function BlockTypes.newBlock(id: string, uid: string)
	return {
		uid = uid,
		id = id,
		params = BlockTypes.defaultParams(id),
	}
end

-- 팔레트를 카테고리별로 묶어 준다.
function BlockTypes.grouped(): { { key: string, label: string, icon: string, color: string, blocks: { any } } }
	local result = {}
	for _, category in BlockTypes.categories do
		local group = { key = category.key, label = category.label, icon = category.icon, color = category.color, blocks = {} }
		for _, block in BlockTypes.list do
			if block.category == category.key then
				table.insert(group.blocks, block)
			end
		end
		table.insert(result, group)
	end
	return result
end

-- Loop 들여쓰기 깊이 계산: {depth1, depth2, ...}
function BlockTypes.depths(blocks: { any }): { number }
	local depths = {}
	local depth = 0
	for index, block in blocks do
		local id = block.id
		if id == "EndLoop" then
			depth = math.max(0, depth - 1)
		end
		depths[index] = depth
		if id == "Loop" then
			depth = depth + 1
		end
	end
	return depths
end

-- '반복 시작'과 짝이 맞는지 검사 (UI 표시용)
function BlockTypes.pairingErrors(blocks: { any }): { string }
	local errors = {}
	local stack = {}
	for index, block in blocks do
		if block.id == "Loop" then
			table.insert(stack, index)
		elseif block.id == "EndLoop" then
			if #stack == 0 then
				table.insert(errors, string.format("%d번 블록: 짝이 없는 '반복 끝'", index))
			else
				table.remove(stack)
			end
		end
	end
	for _, index in stack do
		table.insert(errors, string.format("%d번 블록: '반복 시작'의 '반복 끝'이 없다", index))
	end
	return errors
end

-- 색상 이름 → {r, g, b} (0~1)
function BlockTypes.colorRGB(name: string?): { number }
	for _, entry in BlockTypes.palette do
		if entry.value == name then
			return { entry.rgb[1] / 255, entry.rgb[2] / 255, entry.rgb[3] / 255 }
		end
	end
	return { 1, 1, 1 }
end

-- 화면 표시용 짧은 설명 (블록 행 오른쪽에 흐리게)
function BlockTypes.summary(block: any): string
	local detail = BlockTypes.byId[block.id]
	if not detail then
		return ""
	end
	local parts = {}
	for _, param in detail.params do
		local value = block.params and block.params[param.key]
		if value ~= nil and param.kind ~= "toggle" then
			if param.kind == "select" then
				for _, option in param.options or {} do
					if option.value == value then
						value = option.label
						break
					end
				end
			end
			if param.unit then
				table.insert(parts, tostring(value) .. param.unit)
			else
				table.insert(parts, tostring(value))
			end
		end
	end
	return table.concat(parts, " · ")
end

return BlockTypes
