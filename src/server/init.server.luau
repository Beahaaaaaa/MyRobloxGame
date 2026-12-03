--!nonstrict
--[[
	서버 시작점

	1) RemoteEvent 폴더 생성
	2) 전장 조명 · 훈련장 · 더미 세팅
	3) 전투/스킬 서비스 연결
	4) 플레이어 리더보드 · 캐릭터 세팅
]]

local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local CombatService = require(script.CombatService)
local PlayerSetup = require(script.PlayerSetup)
local SkillService = require(script.SkillService)
local WorldSetup = require(script.WorldSetup)

Remotes.setup()
WorldSetup.setup()
CombatService.init()
SkillService.init()

local function onCharacter(player: Player, character: Model)
	CombatService.setOnCharacter(player, character)
end

local function onPlayerAdded(player: Player)
	PlayerSetup.setup(player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	PlayerSetup.clear(player)
end)

print("[K3] 전장 격투 시스템 준비 완료 — M1 콤보 / Q 대쉬 / F 가드·패리 / B 블록 에디터 / 1~4 스킬")
