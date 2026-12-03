--!nonstrict
--[[
	플레이어 기본 설정: 리더보드(leaderstats)와 통계 집계.
]]

local Players = game:GetService("Players")

local PlayerSetup = {}

local STAT_ORDER = { "KO", "데미지", "콤보", "패리" }

local STAT_DEFAULTS = {
	KO = 0,
	["데미지"] = 0,
	["콤보"] = 0,
	["패리"] = 0,
}

local comboTokens: { [Player]: number } = {}

function PlayerSetup.setup(player: Player)
	if player:FindFirstChild("leaderstats") then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "leaderstats"
	for _, statName in STAT_ORDER do
		local value = Instance.new("IntValue")
		value.Name = statName
		value.Value = STAT_DEFAULTS[statName] or 0
		value.Parent = folder
	end
	folder.Parent = player
end

function PlayerSetup.getStat(player: Player, name: string): IntValue?
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		return nil
	end
	local value = folder:FindFirstChild(name)
	if value and value:IsA("IntValue") then
		return value
	end
	return nil
end

function PlayerSetup.addStat(player: Player, name: string, amount: number)
	if amount <= 0 then
		return
	end
	local value = PlayerSetup.getStat(player, name)
	if value then
		value.Value = value.Value + math.floor(amount + 0.5)
	end
end

-- 콤보: 명중할 때마다 1 증가, 3초 동안 명중이 없으면 0 으로 리셋
function PlayerSetup.addCombo(player: Player)
	local value = PlayerSetup.getStat(player, "콤보")
	if not value then
		return
	end
	value.Value = value.Value + 1
	comboTokens[player] = (comboTokens[player] or 0) + 1
	local token = comboTokens[player]
	task.delay(3, function()
		if comboTokens[player] ~= token then
			return
		end
		local current = PlayerSetup.getStat(player, "콤보")
		if current then
			current.Value = 0
		end
	end)
end

function PlayerSetup.clear(player: Player)
	comboTokens[player] = nil
end

return PlayerSetup
