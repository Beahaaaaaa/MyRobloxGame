--!strict
-- 전투 전체 수치 설정. 서버/클라이언트가 같은 값을 읽는다.
-- 수치를 바꾸고 싶으면 이 파일만 고치면 된다.

local CombatConfig = {}

-- ── 기본 능력치 ────────────────────────────────────────────────
CombatConfig.WALK_SPEED = 20
CombatConfig.JUMP_POWER = 55
CombatConfig.MAX_HEALTH = 100

-- ── M1 평타 콤보 (1→2→3→4타) ──────────────────────────────────
CombatConfig.COMBO = {
	-- 각 타격: 데미지 / 넉백(수평) / 띄우기(수직) / 히트스톱 / 스윙 시간
	hits = {
		{ damage = 6, knockback = 10, launch = 0, hitstop = 0.045, swingTime = 0.18, pose = "jab", hitSize = Vector3.new(5, 5, 5) },
		{ damage = 7, knockback = 13, launch = 0, hitstop = 0.055, swingTime = 0.19, pose = "cross", hitSize = Vector3.new(5, 5, 5) },
		{ damage = 9, knockback = 16, launch = 2, hitstop = 0.065, swingTime = 0.21, pose = "hook", hitSize = Vector3.new(5, 5, 6) },
		{ damage = 16, knockback = 62, launch = 34, hitstop = 0.11, swingTime = 0.30, pose = "uppercut", hitSize = Vector3.new(6, 6, 6) },
	},
	-- 타격 사이 간격(초). 이 시간이 지나면 다음 콤보 단계로 넘어간다.
	hitInterval = 0.24,
	-- 마지막 타격 후 이 시간 안에 다시 클릭하면 콤보가 이어진다.
	comboReset = 1.0,
	-- 타격 판정이 앞으로 나가는 거리
	reach = 3.2,
	-- 서버가 허용하는 최소 클릭 간격
	minClickInterval = 0.14,
}

-- ── 대쉬 (Q) ──────────────────────────────────────────────────
CombatConfig.DASH = {
	speed = 105,          -- 대쉬 순간 속도 (스터드/초)
	duration = 0.18,      -- 속도를 유지하는 시간
	cooldown = 1.1,       -- 재사용 대기
	iframeTime = 0.26,    -- 대쉬 시작 후 무적 시간
	ghostCount = 5,       -- 잔상 개수 (클라이언트 이펙트)
	upBoost = 0,          -- 살짝 뜨는 느낌을 주고 싶으면 4 정도
}

-- ── 가드 & 패리 (F 홀드) ──────────────────────────────────────
CombatConfig.GUARD = {
	damageReduction = 0.75,   -- 가드 중 받는 데미지 감소 비율 (75% 감소)
	knockbackReduction = 0.25, -- 가드 중 넉백 배율
	parryWindow = 0.2,        -- 가드를 올린 뒤 이 시간 안에 맞으면 패리
	parryStun = 1.3,          -- 패리 당한 공격자의 스턴 시간
	parryWindowAfter = 0.45,  -- 패리 성공 직후 가드가 유지되는 시간(연속 패리 방지용 쿨다운)
	guardWalkSpeed = 8,       -- 가드 중 이동 속도
	guardBreakStun = 0.55,    -- 가드 브레이크(가드 무시)에 맞았을 때 스턴
}

-- ── 피격 공통 ─────────────────────────────────────────────────
CombatConfig.STUN_DEFAULT = 0
CombatConfig.DAMAGE_TAG = 1.6        -- 피격 후 무적(연사 방지) 시간
CombatConfig.RAGDOLL_RESET = 1.2

-- 스킬 시스템 제한(블록 수·루프 깊이·최대 실행 시간 등)은
-- src/shared/SkillValidator.luau 의 SkillValidator.LIMITS 에 모여 있다.
-- (검증기와 인터프리터가 같은 값을 읽도록 한 곳에 둔다)

-- ── 훈련장 더미 ───────────────────────────────────────────────
CombatConfig.DUMMY = {
	respawnTime = 3.5,
	-- 훈련장 배치 (원점 기준, 캐릭터가 서는 방향은 -Z)
	spawnPoint = Vector3.new(0, 0.5, -26),
	list = {
		{ name = "일반 더미", health = 300, color = Color3.fromRGB(196, 160, 116), offset = Vector3.new(-10, 0, 0), guard = false, knockbackResist = 0, note = "기본 콤보 연습" },
		{ name = "가드 더미", health = 420, color = Color3.fromRGB(108, 148, 196), offset = Vector3.new(-3.5, 0, 0), guard = true, knockbackResist = 0.4, note = "가드·가드 브레이크 연습" },
		{ name = "강철 더미", health = 900, color = Color3.fromRGB(150, 156, 164), offset = Vector3.new(3.5, 0, 0), guard = false, knockbackResist = 0.85, note = "고체력·넉백 저항" },
		{ name = "표적 더미", health = 220, color = Color3.fromRGB(206, 116, 108), offset = Vector3.new(10, 0, 0), guard = false, knockbackResist = 0, note = "투사체·원거리 연습" },
	},
}

-- ── 리더보드 ──────────────────────────────────────────────────
CombatConfig.STATS = { "KO", "데미지", "콤보" }

return CombatConfig
