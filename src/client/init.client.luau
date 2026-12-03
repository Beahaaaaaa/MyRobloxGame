--!nonstrict
--[[
	🦖 클라이언트 진입점

	· 아바타는 서버에서 꺼져 있으므로(CharacterAutoLoads=false) 여기서 R6 리그를 만들고
	  카메라를 Scriptable 로 잡는다.
	· 모든 이동/충돌은 이 클라이언트에서 계산하고, 기록만 서버로 보낸다.
]]

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, false)
end)

-- 아바타가 혹시 남아 있으면 화면에서 치운다
local function hideCharacter(character: Model)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Transparency = 1
			descendant.CanCollide = false
			descendant.Anchored = true
			descendant.CanQuery = false
		elseif descendant:IsA("Decal") then
			descendant.Transparency = 1
		end
	end
end

if player.Character then
	hideCharacter(player.Character)
end
player.CharacterAdded:Connect(hideCharacter)

-- 마우스 커서는 버튼 조작을 위해 남긴다 (모바일에서는 자동으로 숨김)
UserInputService.MouseIconEnabled = true

local Controller = require(script:WaitForChild("RunnerController"))
local controller = Controller.new()
controller:start()
