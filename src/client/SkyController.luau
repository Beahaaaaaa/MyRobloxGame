--!nonstrict
--[[
	🦖 하늘/분위기 — 거리에 따라 낮 → 노을 → 밤 (공룡 게임 감성)

	Config.THEME 의 키프레임 사이를 보간해 Lighting 을 바꾼다.
	클라이언트에서만 바꾸므로 다른 사람의 하늘에는 영향이 없다.
]]

local Lighting = game:GetService("Lighting")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local Sky = {}
Sky.__index = Sky

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function Sky.new(): any
	local self = setmetatable({ time = 0, last = -1 }, Sky)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end
	self.atmosphere = atmosphere
	Lighting.FogEnd = 900
	Lighting.FogStart = 220
	self:update(0)
	return self
end

function Sky:update(distanceStuds: number)
	local t = math.clamp(distanceStuds / Config.THEME_DISTANCE, 0, 1)
	if math.abs(t - self.last) < 0.002 then
		return
	end
	self.last = t

	local keys = Config.THEME
	local a = keys[1]
	local b = keys[#keys]
	for index = 1, #keys - 1 do
		if t >= keys[index].t and t <= keys[index + 1].t then
			a = keys[index]
			b = keys[index + 1]
			break
		end
	end
	local span = math.max(0.0001, b.t - a.t)
	local alpha = math.clamp((t - a.t) / span, 0, 1)

	Lighting.ClockTime = lerp(a.clock, b.clock, alpha)
	Lighting.FogColor = a.fog:Lerp(b.fog, alpha)
	Lighting.Ambient = a.ambient:Lerp(b.ambient, alpha)
	Lighting.OutdoorAmbient = a.ambient:Lerp(Color3.fromRGB(200, 205, 225), alpha * 0.35)
	Lighting.Brightness = lerp(2.4, 0.9, t)
	Lighting.ExposureCompensation = lerp(0.1, -0.15, t)

	if self.atmosphere then
		self.atmosphere.Density = lerp(0.28, 0.42, t)
		self.atmosphere.Haze = lerp(1.2, 2.2, t)
		self.atmosphere.Color = Color3.fromRGB(199, 199, 199):Lerp(Color3.fromRGB(120, 130, 180), t)
	end
end

return Sky
