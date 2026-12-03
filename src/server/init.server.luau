--!nonstrict
--[[
	🦖 서버 진입점

	이 게임은 플레이어의 기본 휴머노이드 캐릭터를 쓰지 않는다.
	  · Players.CharacterAutoLoads = false 로 기본 R15/R6 캐릭터 스폰을 끄고,
	  · 대신 AvatarService 가 플레이어의 로블록스 아바타를 HumanoidDescription 으로 읽어
	    "반드시 R6" 모델을 만들어 ReplicatedStorage 에 두고, 클라이언트가 요청하면 보내준다.
	  · 실제로 달리는 것은 클라이언트가 복제한 R6 모델(Torso/Head/Arm/Leg + RootJoint/Neck/Shoulder/Hip)이며,
	    아바타를 못 만든 경우에는 클라이언트가 기본 초록 공룡 더미로 달린다.
	  · 서버는 기록(최고 거리/코인/리더보드)과 안전한 값 검증만 담당한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RecordService = require(script:WaitForChild("RecordService"))
local AvatarService = require(script:WaitForChild("AvatarService"))

Players.CharacterAutoLoads = false

local folder = Remotes.serverFolder()
RecordService.attachRemotes(folder)
-- 플레이어가 접속하면 그 사람의 R6 아바타 템플릿을 준비하고, 클라이언트 요청에 보내준다
AvatarService.attach(folder)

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

	-- 혹시 기본 아바타가 만들어졌다면 치운다 (클라이언트가 R6 리그 하나만 달린다)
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
