--!nonstrict
--[[
	스킬 저장소 (DataStore)

	Studio 에서 API 서비스가 꺼져 있거나 저장에 실패해도 게임은 그대로 돌아간다
	(그 경우 메모리에만 보관되고, 재접속하면 슬롯이 비어 있게 된다).
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local SkillStore = {}

local STORE_NAME = "K3Skills_v1"
local store: DataStore? = nil
local warned = false

pcall(function()
	store = DataStoreService:GetDataStore(STORE_NAME)
end)

local function warnOnce(message: string)
	if warned then
		return
	end
	warned = true
	warn("[K3] 스킬 저장을 사용할 수 없습니다: " .. message)
end

local function keyFor(player: Player): string
	return string.format("player_%d", player.UserId)
end

function SkillStore.load(player: Player): { [number]: any }?
	if not store then
		return nil
	end
	local success, result = pcall(function()
		return store:GetAsync(keyFor(player))
	end)
	if not success then
		warnOnce(tostring(result))
		return nil
	end
	if type(result) ~= "table" then
		return nil
	end
	return result
end

function SkillStore.save(player: Player, slots: { [number]: any })
	if not store then
		return
	end
	local success, result = pcall(function()
		store:SetAsync(keyFor(player), slots)
	end)
	if not success then
		warnOnce(tostring(result))
	end
end

return SkillStore
