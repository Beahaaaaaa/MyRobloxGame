--!nonstrict
--[[
	🦖 절차적 청크 생성기 — 순수 Luau (Roblox API 없음)

	X축으로 무한히 이어지는 코스를 "청크" 단위로 만든다.
	한 청크 = 바닥 구간(spans) + 장애물 블록(blocks) + 코인(coins) + 배경 소품(decor).

	장애물 패턴
	  spike   : 가시/선인장 (낮음, 높음, 연속)             → 점프 / 더블 점프
	  gate    : 낮은 레이저 커튼 (아래만 뚫림)              → 슬라이드
	  drone   : 낮게 떠 있는 드론·새                        → 슬라이드 (또는 점프로 위로)
	  vault   : 16스터드 높은 벽                            → 벽차기 + 더블 점프로 넘기
	  zigzag  : 13스터드 폭 Z자 굴뚝 (양쪽 벽 마주봄)       → 벽차기 연타로 28스터드 상승
	  pad     : 점프 패드                                   → 밟으면 대도약
	  pit     : 낭떠러지                                     → 점프로 건너기

	모든 패턴은 "최소 간격"을 지키며 배치되고, 마지막 40스터드는 항상 평지로 남긴다.
]]

local Config = require(if script then script.Parent.Config else "./Config")

local H = Config.Hazard
local C = Config.Chunk
local R = Config.Runner

local ChunkGenerator = {}
ChunkGenerator.__index = ChunkGenerator

local SEED_DEFAULT = 20261203

local function clamp(value: number, low: number, high: number): number
	if value < low then
		return low
	elseif value > high then
		return high
	end
	return value
end

-- x 위치에서 예상되는 달리기 속도 (간격 계산용)
local function speedAt(x: number): number
	return math.min(R.MaxSpeed, R.BaseSpeed + math.max(0, x) * R.SpeedPerStud)
end

function ChunkGenerator.new(seed: number?)
	local self = setmetatable({}, ChunkGenerator)
	self.seed = seed or SEED_DEFAULT
	self.random = self.seed % 2147483647
	self.cursor = 0
	self.index = -1
	self.nextId = 0
	self.coinId = 0
	self.reservedUntil = 0
	return self
end

-- 0 이상 1 미만의 결정적 난수
function ChunkGenerator:_rnd(): number
	self.random = (self.random * 1103515245 + 12345) % 2147483648
	return self.random / 2147483648
end

function ChunkGenerator:_range(low: number, high: number): number
	return low + (high - low) * self:_rnd()
end

function ChunkGenerator:_chance(probability: number): boolean
	return self:_rnd() < probability
end

function ChunkGenerator:_pick(list: { any }): any
	return list[math.floor(self:_rnd() * #list) + 1]
end

function ChunkGenerator:_block(chunk: any, kind: string, cx: number, cy: number, sx: number, sy: number, opts: any?): any
	opts = opts or {}
	self.nextId += 1
	local block = {
		id = self.nextId,
		kind = kind,
		x = cx,
		y = cy,
		sx = sx,
		sy = sy,
		lethal = opts.lethal == true,
		solid = opts.solid == true,
		wallMode = opts.wallMode,
		destructible = opts.destructible == true,
		bob = opts.bob,
		chunk = chunk.index,
	}
	table.insert(chunk.blocks, block)
	if opts.lethal then
		chunk.hazardKinds[kind] = (chunk.hazardKinds[kind] or 0) + 1
	elseif kind == "vault" or kind == "zigzagWall" then
		chunk.hazardKinds[kind] = (chunk.hazardKinds[kind] or 0) + 1
	elseif kind == "pad" then
		chunk.hazardKinds.pad = (chunk.hazardKinds.pad or 0) + 1
	end
	return block
end

function ChunkGenerator:_coin(chunk: any, x: number, y: number)
	self.coinId += 1
	table.insert(chunk.coins, { id = self.coinId, x = x, y = y, radius = 1.25, taken = false })
end

-- 포물선 모양으로 코인 아크 배치
function ChunkGenerator:_coinArc(chunk: any, x0: number, width: number, baseY: number, apex: number, count: number?)
	count = count or 5
	for index = 1, count do
		local t = (index - 0.5) / count
		local x = x0 + width * t
		local y = baseY + apex * math.sin(t * math.pi)
		self:_coin(chunk, x, y)
	end
end

-- ─────────────────────────────────────────────────────────
-- 패턴들: 각각 (chunk, x0, d) 를 받아 폭(width)을 돌려준다.
-- ─────────────────────────────────────────────────────────

function ChunkGenerator:_patternSpike(chunk: any, x0: number, d: number): number
	local count = 1
	if d > 0.22 and self:_chance(0.45) then
		count = 2
	end
	if d > 0.55 and self:_chance(0.35) then
		count = 3
	end
	local spacing = 14
	local tall = d > 0.3 and self:_chance(0.4)
	local height = tall and H.TallSpikeHeight or H.SpikeHeight
	for index = 1, count do
		local cx = x0 + (index - 1) * spacing + H.SpikeWidth * 0.5
		self:_block(chunk, "spike", cx, height * 0.5, H.SpikeWidth, height, { lethal = true, destructible = true })
		if index == count or self:_chance(0.5) then
			self:_coinArc(chunk, cx - 6, 12, 2.4, 6.5, 5)
		end
	end
	return (count - 1) * spacing + H.SpikeWidth
end

function ChunkGenerator:_patternGate(chunk: any, x0: number): number
	local cx = x0 + 4
	local height = H.GateTop - H.GateBottom
	self:_block(chunk, "gate", cx, H.GateBottom + height * 0.5, 5, height, { lethal = true, destructible = true })
	-- 아래로만 지나가므로 바닥 코인을 깔아 슬라이드를 유도한다.
	self:_coin(chunk, cx - 8, 1.4)
	self:_coin(chunk, cx, 1.4)
	self:_coin(chunk, cx + 8, 1.4)
	return 17
end

function ChunkGenerator:_patternDrone(chunk: any, x0: number): number
	local cx = x0 + 4
	self:_block(chunk, "drone", cx, 5.4, 7, 3.6, { lethal = true, destructible = true, bob = true })
	self:_coinArc(chunk, cx - 11, 8, 2.2, 4.5, 4)
	self:_coin(cx and chunk, cx + 5, 1.4)
	return 19
end

function ChunkGenerator:_patternVault(chunk: any, x0: number, d: number): number
	local cx = x0 + H.VaultWidth * 0.5
	self:_block(chunk, "vault", cx, H.VaultHeight * 0.5, H.VaultWidth, H.VaultHeight, { solid = true, wallMode = "vault" })
	-- 벽 위/뒤 코인
	self:_coin(chunk, cx, H.VaultHeight + 2.2)
	self:_coin(chunk, cx + 5, H.VaultHeight + 1.4)
	if d > 0.5 then
		-- 벽을 넘은 직후 낮은 가시 한 개로 착지 지점을 좁힌다.
		self:_block(chunk, "spike", cx + 17, H.SpikeHeight * 0.5, H.SpikeWidth, H.SpikeHeight, { lethal = true, destructible = true })
	end
	return H.VaultWidth + 8
end

function ChunkGenerator:_patternZigzag(chunk: any, x0: number): number
	local nearEdge = x0 + 8
	local farEdge = nearEdge + H.ZigzagWidth
	-- 굴뚝 바닥을 -ZigzagDepth 로 파고, 양쪽 벽을 세운다.
	self:_carve(chunk, nearEdge, farEdge, -H.ZigzagDepth)
	-- 왼쪽(뒤) 벽: 굴뚝 안쪽 면만 (지상 위로는 솟지 않는다)
	self:_block(chunk, "zigzagWall", nearEdge - H.ZigzagWallWidth * 0.5, -H.ZigzagDepth * 0.5, H.ZigzagWallWidth, H.ZigzagDepth, {
		solid = true,
		wallMode = "bounce",
	})
	-- 오른쪽(앞) 벽: 굴뚝 바닥부터 꼭대기까지
	local wallHeight = H.ZigzagHeight + H.ZigzagDepth
	self:_block(chunk, "zigzagWall", farEdge + H.ZigzagWallWidth * 0.5, H.ZigzagHeight - wallHeight * 0.5, H.ZigzagWallWidth, wallHeight, {
		solid = true,
		wallMode = "bounce",
	})
	-- 벽을 오르는 동안 코인을 세로로 배치 (등반 유도선)
	for index = 1, 5 do
		local t = index / 6
		local x = nearEdge + H.ZigzagWidth * (0.5 + 0.34 * math.sin(t * math.pi * 2))
		self:_coin(chunk, x, -H.ZigzagDepth + 5 + t * (wallHeight - 6))
	end
	self:_coin(chunk, farEdge + H.ZigzagWallWidth + 4, H.ZigzagHeight + 2)
	return H.ZigzagWidth + H.ZigzagWallWidth + 14
end

function ChunkGenerator:_patternPad(chunk: any, x0: number): number
	local cx = x0 + 4
	self:_block(chunk, "pad", cx, H.PadHeight * 0.5, 5.4, H.PadHeight, { solid = true })
	-- 패드 발사 궤적(y 최대 31)을 따라 코인을 깔고, 착지 지대는 비워 둔다.
	self:_coinArc(chunk, cx + 2, 62, 6, 26, 7)
	self.reservedUntil = math.max(self.reservedUntil or 0, cx + 118)
	return 12
end

function ChunkGenerator:_patternPit(chunk: any, x0: number, d: number): number
	local width = self:_range(H.MinPitWidth, H.MinPitWidth + (H.MaxPitWidth - H.MinPitWidth) * (0.4 + d * 0.6))
	width = math.floor(width)
	self:_carve(chunk, x0 + 4, x0 + 4 + width, nil)
	self:_coinArc(chunk, x0 + 4, width, 3.2, 7.5, 6)
	return width + 4
end

-- 바닥 구간을 잘라 낸다. newTop 이 nil 이면 구멍(낙사), 숫자면 그 높이로 내려앉힌다.
function ChunkGenerator:_carve(chunk: any, a: number, b: number, newTop: number?)
	local out = {}
	for _, span in chunk.spans do
		if b <= span.x0 or a >= span.x1 then
			table.insert(out, span)
		else
			if a > span.x0 then
				table.insert(out, { x0 = span.x0, x1 = a, top = span.top })
			end
			if b < span.x1 then
				table.insert(out, { x0 = b, x1 = span.x1, top = span.top })
			end
			if newTop ~= nil then
				table.insert(out, { x0 = math.max(a, span.x0), x1 = math.min(b, span.x1), top = newTop })
			end
		end
	end
	chunk.spans = out
end

-- ─────────────────────────────────────────────────────────

function ChunkGenerator:_build(index: number): any
	local d = clamp(index / 45, 0, 1)
	local length = math.min(C.MaxLength, C.BaseLength + index * C.LengthPerChunk)
	local startX = self.cursor
	local endX = startX + length
	local chunk = {
		index = index,
		startX = startX,
		endX = endX,
		difficulty = d,
		spans = { { x0 = startX, x1 = endX, top = 0 } },
		blocks = {},
		coins = {},
		decor = {},
		hazardKinds = {},
	}

	-- 첫 청크는 안전한 도입부
	if index == 0 then
		self:_coinArc(chunk, 40, 60, 2, 6, 7)
		self:_decorate(chunk, startX, endX, d)
		self.cursor = endX
		self.nextFreeX = endX
		return chunk
	end

	local safeStart = math.max(startX + 6, self.nextFreeX or 0)
	local safeEnd = endX - 42
	local cursor = safeStart
	local lastKind = nil

	-- 패턴별 최대 폭 (청크 끝을 넘지 않게 미리 확인)
	local maxWidth = {
		spike = 42,
		gate = 22,
		drone = 24,
		vault = 32,
		zigzag = 36,
		pad = 16,
		pit = 32,
	}

	while cursor < safeEnd do
		local kinds = { "spike", "spike", "pit" }
		if d > 0.06 then
			table.insert(kinds, "gate")
		end
		if d > 0.16 then
			table.insert(kinds, "pad")
		end
		if d > 0.28 then
			table.insert(kinds, "vault")
		end
		if d > 0.4 then
			table.insert(kinds, "drone")
		end
		if d > 0.52 then
			table.insert(kinds, "zigzag")
		end
		local kind = self:_pick(kinds)
		-- 같은 종류가 연달아 나오면 한 번만 다시 뽑는다(리듬 단조로움 완화)
		if kind == lastKind and self:_chance(0.7) then
			kind = self:_pick(kinds)
		end

		local reserve = maxWidth[kind] or 40
		if cursor + reserve > safeEnd then
			break
		end

		local width
		if kind == "spike" then
			width = self:_patternSpike(chunk, cursor, d)
		elseif kind == "gate" then
			width = self:_patternGate(chunk, cursor)
		elseif kind == "drone" then
			width = self:_patternDrone(chunk, cursor)
		elseif kind == "vault" then
			width = self:_patternVault(chunk, cursor, d)
		elseif kind == "zigzag" then
			width = self:_patternZigzag(chunk, cursor)
		elseif kind == "pad" then
			width = self:_patternPad(chunk, cursor)
		else
			width = self:_patternPit(chunk, cursor, d)
		end
		lastKind = kind

		-- 다음 장애물까지의 간격: 한 번의 점프(약 0.68초)로 날아가는 거리 + 반응 여유
		local gap = math.max(58, speedAt(cursor) * 1.05) + 14
		cursor += width + gap
		self.nextFreeX = math.max(self.reservedUntil or 0, cursor)
	end
	self.nextFreeX = math.max(self.nextFreeX or startX, cursor)

	self:_decorate(chunk, startX, endX, d)
	self.cursor = endX
	return chunk
end

function ChunkGenerator:_decorate(chunk: any, startX: number, endX: number, d: number)
	-- 원경(패럴랙스) 메사·기둥 + 구름. 카메라가 +Z 쪽에서 -Z 를 바라보므로 배경은 음수 Z.
	local span = endX - startX
	local count = 3 + math.floor(self:_rnd() * 3)
	for index = 1, count do
		local x = startX + (index - 0.5) / count * span + self:_range(-12, 12)
		local isMesa = self:_chance(0.55)
		if isMesa then
			local height = self:_range(50, 150)
			table.insert(chunk.decor, {
				kind = "mesa",
				x = x,
				y = height * 0.5 - 6,
				z = self:_range(-330, -170),
				sx = self:_range(50, 120),
				sy = height,
				sz = self:_range(30, 70),
			})
		else
			table.insert(chunk.decor, {
				kind = "pillar",
				x = x,
				y = self:_range(20, 45),
				z = self:_range(-120, -60),
				sx = self:_range(7, 16),
				sy = self:_range(40, 90),
				sz = self:_range(7, 14),
			})
		end
	end
	local clouds = 2 + math.floor(self:_rnd() * 3)
	for index = 1, clouds do
		table.insert(chunk.decor, {
			kind = "cloud",
			x = startX + self:_rnd() * span,
			y = self:_range(55, 105),
			z = self:_range(-260, -120),
			sx = self:_range(36, 90),
			sy = self:_range(8, 16),
			sz = self:_range(20, 40),
		})
	end
	-- 무대 뒤쪽으로 이어지는 지평선 판(먼 산맥 느낌)
	table.insert(chunk.decor, {
		kind = "ridge",
		x = startX + span * 0.5,
		y = 10,
		z = -420,
		sx = span + 40,
		sy = self:_range(70, 110),
		sz = 30,
	})
	if d > 0.3 then
		-- 가까운 기둥(속도감)
		table.insert(chunk.decor, {
			kind = "nearPillar",
			x = startX + self:_range(0, span),
			y = 6,
			z = self:_range(-34, -22),
			sx = 2.4,
			sy = 14,
			sz = 2.4,
		})
	end
end

function ChunkGenerator:nextChunk(): any
	self.index += 1
	return self:_build(self.index)
end

return ChunkGenerator
