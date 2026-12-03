--!nonstrict
--[[
	🦖 무한 파쿠르 러너 — 전역 설정 (순수 Luau)

	모든 수치는 "스터드" 단위다. 무대는 X축으로 무한히 뻗고,
	캐릭터는 Z=0 평면에서만 달린다(2D 횡스크롤).
	바닥 윗면 = y 0, 캐릭터 발 = y state.y.
]]

local Config = {}

-- Roblox 없이(순수 Luau 테스트) 로드해도 색을 만들 수 있게 하는 안전한 팔레트 생성기
local function rgb(r: number, g: number, b: number): any
	if Color3 then
		return Color3.fromRGB(r, g, b)
	end
	return { r = r, g = g, b = b }
end

Config.GAME_TITLE = "🦖 무한 파쿠르 러너"
Config.VERSION = "2.0.0"

-- 한 명의 러너가 바닥에 설 때의 몸 높이(다리 2 + 몸통 2 + 머리 1)
Config.RUNNER_HEIGHT = 5
Config.RUNNER_WIDTH = 2.6
Config.RUNNER_DEPTH = 2

Config.Runner = {
	-- ── 이동 ─────────────────────────────────────────────
	BaseSpeed = 38, -- 스터드/초
	MaxSpeed = 118,
	SpeedPerStud = 0.04, -- 달린 거리 1스터드당 초속 +0.04 (약 2000스터드에 최고속)
	SlideSpeedMul = 1.2, -- 슬라이드 중 가속
	DashSpeedMul = 2.4, -- 하이퍼 대쉬 중 속도 배율

	-- ── 중력/점프 ────────────────────────────────────────
	Gravity = 200,
	JumpVelocity = 68, -- 정점 약 11.6스터드
	DoubleJumpVelocity = 62, -- 정점 약 9.6스터드
	MaxJumps = 2,
	WallJumpUp = 78, -- 벽차기 수직 속도 (정점 약 15.2스터드)
	WallJumpPush = 58, -- Z자 굴뚝에서 반대 벽으로 밀어내는 수평 속도
	WallJumpLock = 0.23, -- 벽차기 직후 수평 속도 고정 시간(초)
	WallSlideSpeed = 17, -- 벽에 붙었을 때 미끄러지는 최대 하강 속도
	WallCoyote = 0.22, -- 벽에서 떨어진 뒤에도 벽차기를 허용하는 시간

	-- ── 슬라이드 ─────────────────────────────────────────
	SlideDuration = 0.62,
	SlideHeight = 2.3,
	SlideCooldown = 0.12,

	-- ── 점프 패드 ────────────────────────────────────────
	PadVelocity = 112,

	-- ── 사망 ────────────────────────────────────────────
	DeathY = -34, -- 이 높이 아래로 떨어지면 게임 오버
	StartX = 0,
}

-- ── 스킬 ────────────────────────────────────────────────
Config.Skills = {
	dash = {
		key = "dash",
		name = "하이퍼 대쉬",
		hint = "1 / Q",
		duration = 0.45,
		cooldown = 7,
		invincible = true,
		breaksObstacles = true,
		color = rgb(120, 235, 255),
		emoji = "⚡",
	},
	barrier = {
		key = "barrier",
		name = "배리어",
		hint = "2 / E",
		duration = 5,
		cooldown = 13,
		weaponReach = 16, -- 배리어를 켤 때 앞쪽 장애물을 부수는 거리
		color = rgb(130, 255, 190),
		emoji = "🛡️",
	},
	superJump = {
		key = "superJump",
		name = "슈퍼 점프",
		hint = "3 / R",
		duration = 2.5, -- 슬로우 모션 지속
		cooldown = 15,
		jumpVelocity = 156,
		timeScale = 0.42,
		color = rgb(255, 170, 120),
		emoji = "🔥",
	},
}

-- ── 무대/청크 ────────────────────────────────────────────
Config.Chunk = {
	BaseLength = 280,
	LengthPerChunk = 7,
	MaxLength = 440,
	Lookahead = 1200, -- 이 거리 앞까지는 항상 생성
	KeepBehind = 140, -- 지나간 청크는 이만큼 뒤에서 삭제
	StartPad = 140, -- 시작 지점 앞 안전지대
}

-- ── 장애물 규격 ──────────────────────────────────────────
Config.Hazard = {
	SpikeHeight = 3.4,
	SpikeWidth = 3.4,
	TallSpikeHeight = 5.2,
	GateBottom = 3.6, -- 레이저/드론 아래 통과 높이 (슬라이드 2.3 < 3.6)
	GateTop = 26,
	VaultHeight = 16, -- 벽타고 넘는 높은 벽
	VaultWidth = 6,
	ZigzagHeight = 18, -- 굴뚝 위쪽 끝 (바닥 -10 기준 28스터드 상승)
	ZigzagDepth = 10, -- 굴뚝 바닥
	ZigzagWidth = 13, -- 두 벽 사이 간격
	ZigzagWallWidth = 5,
	PadHeight = 0.7,
	MinPitWidth = 13,
	MaxPitWidth = 21,
}

-- ── 색 ──────────────────────────────────────────────────
Config.Palette = {
	skyDay = rgb(120, 190, 255),
	skySunset = rgb(255, 138, 92),
	skyNight = rgb(22, 26, 64),
	ground = rgb(72, 64, 58),
	groundTop = rgb(126, 112, 96),
	gold = rgb(255, 208, 76),
	spike = rgb(196, 74, 74),
	spikeDark = rgb(120, 40, 44),
	gate = rgb(255, 92, 160),
	wall = rgb(88, 96, 118),
	wallEdge = rgb(140, 160, 200),
	pad = rgb(120, 255, 160),
	coin = rgb(255, 212, 60),
	far = rgb(74, 62, 96),
	far2 = rgb(52, 46, 72),
	runnerSkin = rgb(126, 214, 128),
	runnerDark = rgb(66, 128, 78),
	runnerShirt = rgb(240, 176, 72),
	runnerPants = rgb(58, 70, 112),
}

-- 거리(스터드) → 표시 미터 (1m = 3스터드 느낌으로 환산해 숫자를 읽기 좋게)
Config.STUDS_PER_METER = 3

Config.THEME = {
	-- (거리 비율, ClockTime, 안개색, 앰비언트) 주야간 전환 키프레임
	{ t = 0.0, clock = 15.2, fog = rgb(196, 208, 226), ambient = rgb(120, 126, 142) },
	{ t = 0.3, clock = 17.4, fog = rgb(236, 176, 132), ambient = rgb(132, 112, 112) },
	{ t = 0.55, clock = 18.5, fog = rgb(206, 118, 128), ambient = rgb(96, 78, 96) },
	{ t = 0.78, clock = 19.6, fog = rgb(72, 62, 108), ambient = rgb(58, 54, 86) },
	{ t = 1.0, clock = 0.4, fog = rgb(24, 28, 62), ambient = rgb(36, 40, 68) },
}
Config.THEME_DISTANCE = 1600 -- 이 거리에서 완전한 밤

return Config
