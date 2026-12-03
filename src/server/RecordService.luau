--!nonstrict
--[[
	🦖 기록 서비스 — 최고 거리/누적 코인 저장 + 상위 10명 리더보드

	DataStore 를 못 쓰는 환경(스튜디오 API 꺼짐 등)에서도 게임이 멈추지 않도록
	모든 저장 호출은 pcall 로 감싸고, 실패하면 메모리 기록만 유지한다.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local RecordService = {}

local STORE_NAME = "RunnerRecords_v2"
local store = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	end
end

local cache: { [number]: any } = {}
local leaderboard: { any } = {}
local MAX_DISTANCE = 400000
local MAX_COINS = 200000

local function keyFor(player: Player): string
	return string.format("p_%d", player.UserId)
end

local function sanitize(distance: any, coins: any): (number, number)
	local d = tonumber(distance) or 0
	local c = tonumber(coins) or 0
	if d ~= d then
		d = 0
	end
	if c ~= c then
		c = 0
	end
	d = math.clamp(math.floor(d), 0, MAX_DISTANCE)
	c = math.clamp(math.floor(c), 0, MAX_COINS)
	return d, c
end

local function updateLeaderstats(player: Player, data: any)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		return
	end
	local best = stats:FindFirstChild("최고거리")
	local coins = stats:FindFirstChild("코인")
	local runs = stats:FindFirstChild("판수")
	if best then
		best.Value = math.floor(data.best / Config.STUDS_PER_METER)
	end
	if coins then
		coins.Value = data.coins
	end
	if runs then
		runs.Value = data.runs
	end
end

function RecordService.load(player: Player)
	local data = { best = 0, coins = 0, runs = 0 }
	if store then
		local ok, result = pcall(function()
			return store:GetAsync(keyFor(player))
		end)
		if ok and type(result) == "table" then
			data.best = tonumber(result.best) or 0
			data.coins = tonumber(result.coins) or 0
			data.runs = tonumber(result.runs) or 0
		end
	end
	cache[player.UserId] = data
	updateLeaderstats(player, data)
	return data
end

function RecordService.save(player: Player)
	local data = cache[player.UserId]
	if not data or not store then
		return
	end
	pcall(function()
		store:SetAsync(keyFor(player), { best = data.best, coins = data.coins, runs = data.runs })
	end)
end

local function refreshLeaderboard()
	local rows = {}
	for _, data in cache do
		table.insert(rows, data)
	end
	table.sort(rows, function(a, b)
		if a.best == b.best then
			return a.coins > b.coins
		end
		return a.best > b.best
	end)
	local top = {}
	for index = 1, math.min(10, #rows) do
		local row = rows[index]
		table.insert(top, {
			name = row.name,
			distance = math.floor(row.best / Config.STUDS_PER_METER),
			coins = row.coins,
			userId = row.userId,
		})
	end
	leaderboard = top
end

function RecordService.getLeaderboard(): { any }
	refreshLeaderboard()
	return leaderboard
end

-- 반환: 응답 테이블
function RecordService.submit(player: Player, distance: any, coins: any): any
	local data = cache[player.UserId] or RecordService.load(player)
	local d, c = sanitize(distance, coins)
	data.runs += 1
	data.coins += c
	local isRecord = d > data.best
	if isRecord then
		data.best = d
	end
	data.name = player.DisplayName ~= "" and player.DisplayName or player.Name
	data.userId = player.UserId
	cache[player.UserId] = data
	updateLeaderstats(player, data)
	RecordService.save(player)
	refreshLeaderboard()

	local rank = nil
	for index, row in leaderboard do
		if row.userId == player.UserId then
			rank = index
			break
		end
	end

	return {
		distance = d,
		best = data.best,
		coins = data.coins,
		runs = data.runs,
		isRecord = isRecord,
		rank = rank,
		leaderboard = leaderboard,
	}
end

function RecordService.attachRemotes(folder: Folder)
	local submit = folder:WaitForChild("SubmitRun") :: RemoteEvent
	local result = folder:WaitForChild("RunResult") :: RemoteEvent
	local board = folder:WaitForChild("Leaderboard") :: RemoteEvent

	submit.OnServerEvent:Connect(function(player, distance, coins)
		local ok, payload = pcall(RecordService.submit, player, distance, coins)
		if ok then
			result:FireClient(player, payload)
			board:FireAllClients(leaderboard)
		end
	end)

	board:FireAllClients(RecordService.getLeaderboard())

	Players.PlayerAdded:Connect(function(player)
		task.delay(1.5, function()
			if player.Parent then
				board:FireClient(player, RecordService.getLeaderboard())
			end
		end)
	end)
end

return RecordService
