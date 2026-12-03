--!nonstrict
--[[
	🦖 서버 진입점

	이 게임은 아바타(휴머노이드)를 쓰지 않는다.
	  · Players.CharacterAutoLoads = false 로 R15/R6 아바타 자체를 만들지 않고,
	  · 클라이언트가 "진짜 R6 관절 리그"(Torso/Head/Arm/Leg + RootJoint/Neck/Shoulder/Hip)를
	    직접 생성해 달리게 한다. 그래서 스튜디오 아바타 설정과 무관하게 항상 R6 다.
	  · 서버는 기록(최고 거리/코인/리더보드)과 안전한 값 검증만 담당한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RecordService = require(script:WaitForChild("RecordService"))

Players.CharacterAutoLoads = false

local folder = Remotes.serverFolder()
RecordService.attachRemotes(folder)

local function setupLeaderstats(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"

	local best = Instance.new("IntValue")
	best.Name = "최고거리"
	best.Value = 0
	best.Parent = stats

	local coins = Instance.new("IntValue")
	coins.Name = "코인"
	coins.Value = 0
	coins.Parent = stats

	local runs = Instance.new("IntValue")
	runs.Name = "판수"
	runs.Value = 0
	runs.Parent = stats

	stats.Parent = player
	RecordService.load(player)
end

local function onPlayerAdded(player: Player)
	setupLeaderstats(player)

	-- 혹시 아바타가 만들어졌다면 치운다 (R6 커스텀 리그만 사용)
	if player.Character then
		player.Character:Destroy()
	end
	player.CharacterAdded:Connect(function(character)
		task.defer(function()
			if character and character.Parent then
				character:Destroy()
			end
		end)
	end)
end

for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
Players.PlayerAdded:Connect(onPlayerAdded)

Players.PlayerRemoving:Connect(function(player)
	RecordService.save(player)
end)

game:BindToClose(function()
	for _, player in Players:GetPlayers() do
		RecordService.save(player)
	end
end)
