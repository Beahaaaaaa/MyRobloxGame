--!none
--!nonstrict
--[[
	🦖 이펙트 — 먼지, 코인 반짝임, 장애물 분쇄, 스킬 링

	파트 하나에 ParticleEmitter 를 붙여 Emit 하고 잠시 뒤 지운다.
	파티클 텍스처는 로블록스 기본 에셋(rbxasset://)만 쓴다.
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local Vfx = {}
Vfx.__index = Vfx

local DUST_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

function Vfx.new(): any
	local self = setmetatable({}, Vfx)
	local folder = Instance.new("Folder")
	folder.Name = "RunnerVfx"
	folder.Parent = workspace
	self.folder = folder
	return self
end

function Vfx:_emitter(position: Vector3, texture: string, color: Color3, size: number, lifetime: number, speed: number): ParticleEmitter
	local holder = Instance.new("Part")
	holder.Name = "VfxHolder"
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.CastShadow = false
	holder.CFrame = CFrame.new(position)
	holder.Parent = self.folder

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.Color = ColorSequence.new(color)
	emitter.Lifetime = NumberRange.new(lifetime * 0.6, lifetime)
	emitter.Speed = NumberRange.new(speed * 0.4, speed)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-180, 180)
	emitter.LightInfluence = 0
	emitter.Parent = holder
	Debris:AddItem(holder, lifetime + 0.4)
	return emitter
end

function Vfx:dust(position: Vector3, color: Color3?, count: number?)
	local emitter = self:_emitter(position, DUST_TEXTURE, color or Color3.fromRGB(210, 200, 180), 1.8, 0.7, 22)
	emitter.SpreadAngle = Vector2.new(30, 160)
	emitter.Emit(count or 10)
end

function Vfx:sparkle(position: Vector3, color: Color3?, count: number?)
	local emitter = self:_emitter(position, SPARK_TEXTURE, color or Config.Palette.coin, 1.1, 0.55, 26)
	emitter.Emit(count or 8)
end

function Vfx:smash(position: Vector3, color: Color3?)
	local emitter = self:_emitter(position, SPARK_TEXTURE, color or Color3.fromRGB(255, 140, 120), 2.2, 0.6, 42)
	emitter.Emit(22)
	self:ring(position, color or Color3.fromRGB(255, 160, 120), 1.6)
end

-- 퍼지는 링 (더블 점프/배리어/스매시)
function Vfx:ring(position: Vector3, color: Color3, size: number?)
	local part = Instance.new("Part")
	part.Name = "Ring"
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(0.3, 2, 2)
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	part.Transparency = 0.15
	part.Parent = self.folder

	local target = Vector3.new(0.3, (size or 6), (size or 6))
	TweenService:Create(part, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = target,
		Transparency = 1,
	}):Play()
	Debris:AddItem(part, 0.5)
end

-- 대쉬 잔상: 반투명 실루엣
function Vfx:ghost(model: Model, color: Color3)
	local clone = model:Clone()
	clone.Name = "Ghost"
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.Transparency = 0.55
			descendant.Color = color
			descendant.Material = Enum.Material.Neon
			descendant.CastShadow = false
		elseif descendant:IsA("Motor6D") then
			descendant:Destroy()
		elseif descendant:IsA("Humanoid") or descendant:IsA("HumanoidDescription") then
			descendant:Destroy()
		elseif descendant:IsA("Trail") or descendant:IsA("Highlight") then
			descendant:Destroy()
		end
	end
	clone.Parent = self.folder
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			TweenService:Create(descendant, TweenInfo.new(0.32), { Transparency = 1 }):Play()
		end
	end
	Debris:AddItem(clone, 0.45)
end

function Vfx:destroy()
	if self.folder then
		self.folder:Destroy()
		self.folder = nil
	end
end

return Vfx
