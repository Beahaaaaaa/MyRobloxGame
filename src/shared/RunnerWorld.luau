--!nonstrict
--[[
	🦖 러너 세계 — 순수 Luau (Roblox API 없음)

	ChunkGenerator 가 만든 청크를 이어 붙이고, 물리/충돌이 묻는 질문에 답한다.
	  · floorHeightAt(x)      : 이 x 에서 발이 딛는 바닥 높이 (없으면 nil = 낭떠러지)
	  · blocksBetween(x0,x1)  : 구간에 걸친 장애물 블록(살아 있는 것만)
	  · collectCoins(...)     : 몸통 상자와 겹친 코인 수거
	  · overlapBlock(...)     : 어떤 높이 구간이 막혀 있는지 (슬라이드 유지 판정)

	클라이언트 렌더러와 순수 시뮬레이션 테스트가 같은 세계를 공유한다.
]]

local ChunkGenerator = require(if script then script.Parent.ChunkGenerator else "./ChunkGenerator")
local Config = require(if script then script.Parent.Config else "./Config")

local C = Config.Chunk

local RunnerWorld = {}
RunnerWorld.__index = RunnerWorld

function RunnerWorld.new(seed: number?, generator: any?)
	local world = setmetatable({}, RunnerWorld)
	world.generator = generator or ChunkGenerator.new(seed)
	world.chunks = {}
	world.spans = {}
	world.blocks = {}
	world.coins = {}
	world.lastEndX = 0
	world.removedChunks = {}
	world.removedBlocks = {}
	world:ensure(0)
	return world
end

function RunnerWorld:ensure(x: number)
	local added = false
	while self.lastEndX < x + C.Lookahead do
		local chunk = self.generator:nextChunk()
		table.insert(self.chunks, chunk)
		for _, span in chunk.spans do
			table.insert(self.spans, span)
		end
		for _, block in chunk.blocks do
			table.insert(self.blocks, block)
		end
		for _, coin in chunk.coins do
			table.insert(self.coins, coin)
		end
		self.lastEndX = chunk.endX
		added = true
	end
	if not added then
		return
	end
	table.sort(self.spans, function(a, b)
		return a.x0 < b.x0
	end)
	table.sort(self.blocks, function(a, b)
		return (a.x - a.sx * 0.5) < (b.x - b.sx * 0.5)
	end)
	table.sort(self.coins, function(a, b)
		return a.x < b.x
	end)
end

-- ── 바닥 ────────────────────────────────────────────────
function RunnerWorld:floorHeightAt(x: number): number?
	local spans = self.spans
	local low, high = 1, #spans
	while low <= high do
		local mid = math.floor((low + high) * 0.5)
		local span = spans[mid]
		if x < span.x0 then
			high = mid - 1
		elseif x >= span.x1 then
			low = mid + 1
		else
			return span.top
		end
	end
	return nil
end

-- x 앞쪽으로 바닥이 끊기는 지점 (낭떠러지 시작). 없으면 nil
function RunnerWorld:gapAhead(x: number, reach: number): number?
	local floor = self:floorHeightAt(x)
	local step = 1.5
	local probe = x
	while probe <= x + reach do
		local height = self:floorHeightAt(probe)
		if floor == nil then
			if height ~= nil then
				return probe
			end
		elseif height == nil or height < floor - 4 then
			return probe
		end
		probe += step
	end
	return nil
end

-- ── 블록 ────────────────────────────────────────────────
local function left(block: any): number
	return block.x - block.sx * 0.5
end

function RunnerWorld:blocksBetween(x0: number, x1: number): { any }
	local blocks = self.blocks
	local low, high = 1, #blocks
	local first = #blocks + 1
	while low <= high do
		local mid = math.floor((low + high) * 0.5)
		local block = blocks[mid]
		if left(block) + block.sx < x0 then
			low = mid + 1
		else
			first = mid
			high = mid - 1
		end
	end
	local out = {}
	for index = first, #blocks do
		local block = blocks[index]
		if left(block) > x1 then
			break
		end
		if not block.destroyed and left(block) + block.sx >= x0 then
			table.insert(out, block)
		end
	end
	return out
end

-- x 주변에서 앞으로 reach 만큼 안에 있는, 아직 살아 있는 블록 중 첫 번째
function RunnerWorld:nextBlockAhead(x: number, reach: number): any?
	local list = self:blocksBetween(x - 1, x + reach)
	for _, block in list do
		if not block.destroyed and left(block) + block.sx > x then
			return block
		end
	end
	return nil
end

function RunnerWorld:overlapBlock(x: number, y: number, height: number, halfWidth: number): boolean
	local list = self:blocksBetween(x - halfWidth, x + halfWidth)
	for _, block in list do
		if not block.destroyed and block.solid ~= true and block.lethal then
			local bx0, bx1 = left(block), left(block) + block.sx
			local by0, by1 = block.y - block.sy * 0.5, block.y + block.sy * 0.5
			if x + halfWidth > bx0 and x - halfWidth < bx1 and y + height > by0 and y < by1 then
				return true
			end
		end
	end
	return false
end

function RunnerWorld:destroyBlock(block: any)
	if block.destroyed then
		return false
	end
	block.destroyed = true
	table.insert(self.removedBlocks, block)
	return true
end

-- 배리어: 앞쪽 reach 안의 살아 있는 장애물을 모두 부순다
function RunnerWorld:shatterAhead(x: number, reach: number): number
	local count = 0
	for _, block in self:blocksBetween(x, x + reach) do
		if not block.destroyed and (block.lethal or block.destructible) then
			self:destroyBlock(block)
			count += 1
		end
	end
	return count
end

-- ── 코인 ────────────────────────────────────────────────
function RunnerWorld:collectCoins(x: number, y: number, halfWidth: number, height: number): number
	local list = self.coins
	local low, high = 1, #list
	local first = #list + 1
	while low <= high do
		local mid = math.floor((low + high) * 0.5)
		if list[mid].x < x - 10 then
			low = mid + 1
		else
			first = mid
			high = mid - 1
		end
	end
	local got = 0
	for index = first, #list do
		local coin = list[index]
		if coin.x > x + 12 then
			break
		end
		if not coin.taken and math.abs(coin.x - x) <= halfWidth + coin.radius and coin.y >= y - coin.radius and coin.y <= y + height + coin.radius then
			coin.taken = true
			got += 1
		end
	end
	return got
end

-- ── 정리 ────────────────────────────────────────────────
function RunnerWorld:cleanup(x: number)
	local keepBehind = C.KeepBehind
	local removedAny = false
	while #self.chunks > 0 and self.chunks[1].endX < x - keepBehind do
		local chunk = table.remove(self.chunks, 1)
		table.insert(self.removedChunks, chunk)
		removedAny = true
	end
	if not removedAny then
		return
	end
	local oldest = self.chunks[1] and self.chunks[1].index or math.huge
	local function keep(block: any): boolean
		return block.chunk == nil or block.chunk >= oldest
	end
	local spans = {}
	for _, span in self.spans do
		if span.x1 >= (self.chunks[1] and self.chunks[1].startX or 0) then
			table.insert(spans, span)
		end
	end
	self.spans = spans
	local blocks = {}
	for _, block in self.blocks do
		if keep(block) then
			table.insert(blocks, block)
		end
	end
	self.blocks = blocks
	local coins = {}
	for _, coin in self.coins do
		if coin.x >= (self.chunks[1] and self.chunks[1].startX or 0) then
			table.insert(coins, coin)
		end
	end
	self.coins = coins
end

function RunnerWorld:popRemoved()
	local chunks = self.removedChunks
	local blocks = self.removedBlocks
	self.removedChunks = {}
	self.removedBlocks = {}
	return chunks, blocks
end

return RunnerWorld
