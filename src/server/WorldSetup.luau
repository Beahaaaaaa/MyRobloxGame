--!nonstrict
--[[
	무대 세팅: 전장 조명 + 훈련장 바닥/스폰 지점 + 더미 소환

	빈 Baseplate 에서 바로 테스트할 수 있도록 서버가 시작할 때 전부 만들어 준다.
]]

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared.CombatConfig)
local Dummies = require(script.Parent.Dummies)

local WorldSetup = {}

local function clearClass(className: string)
	for _, child in Lighting:GetChildren() do
		if child.ClassName == className then
			child:Destroy()
		end
	end
end

function WorldSetup.applyLighting()
	Lighting.ClockTime = 17.4
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(64, 66, 80)
	Lighting.OutdoorAmbient = Color3.fromRGB(112, 116, 138)
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.35
	Lighting.GlobalShadows = true
	Lighting.FogEnd = 900
	Lighting.FogStart = 120
	Lighting.FogColor = Color3.fromRGB(150, 140, 150)
	Lighting.ExposureCompensation = 0.05
	Lighting.ShadowSoftness = 0.35

	clearClass("Atmosphere")
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.34
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromRGB(200, 190, 205)
	atmosphere.Decay = Color3.fromRGB(120, 105, 140)
	atmosphere.Glare = 0.25
	atmosphere.Haze = 1.4
	atmosphere.Parent = Lighting

	clearClass("BloomEffect")
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.65
	bloom.Size = 32
	bloom.Threshold = 1.1
	bloom.Parent = Lighting

	clearClass("ColorCorrectionEffect")
	local color = Instance.new("ColorCorrectionEffect")
	color.Brightness = -0.02
	color.Contrast = 0.14
	color.Saturation = 0.12
	color.TintColor = Color3.fromRGB(255, 244, 236)
	color.Parent = Lighting

	clearClass("SunRaysEffect")
	local rays = Instance.new("SunRaysEffect")
	rays.Intensity = 0.08
	rays.Spread = 0.9
	rays.Parent = Lighting

	clearClass("DepthOfFieldEffect")
	local depth = Instance.new("DepthOfFieldEffect")
	depth.FarIntensity = 0.12
	depth.FocusDistance = 55
	depth.InFocusRadius = 60
	depth.NearIntensity = 0.05
	depth.Parent = Lighting
end

local function makePart(name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Anchored = true
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function WorldSetup.buildArena()
	local existing = Workspace:FindFirstChild("Arena")
	if existing then
		existing:Destroy()
	end
	local arena = Instance.new("Folder")
	arena.Name = "Arena"
	arena.Parent = Workspace

	-- 기존 SpawnLocation 이 있으면 끄고, 우리 훈련장 스폰만 쓴다.
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			descendant.Enabled = false
		end
	end

	-- 바닥
	local floor = makePart("ArenaFloor", Vector3.new(110, 2, 110), Vector3.new(0, -0.98, -8), Color3.fromRGB(58, 56, 64), Enum.Material.Slate, arena)
	floor.CanCollide = true

	-- 중앙 링 표시
	local ring = makePart("ArenaRing", Vector3.new(64, 0.1, 64), Vector3.new(0, 0.03, -10), Color3.fromRGB(96, 88, 92), Enum.Material.Cobblestone, arena)
	ring.CanCollide = false

	-- 스폰 지점 (플레이어는 더미 쪽(-Z)을 바라본다)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "ArenaSpawn"
	spawn.Size = Vector3.new(12, 0.6, 12)
	spawn.CFrame = CFrame.new(0, 0.32, 10)
	spawn.Anchored = true
	spawn.CanCollide = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = Color3.fromRGB(70, 120, 190)
	spawn.Material = Enum.Material.Neon
	spawn.Transparency = 0.35
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = arena

	-- 훈련장 표시판
	local sign = makePart("TrainingSign", Vector3.new(26, 1.4, 0.6), Vector3.new(0, 8, -34), Color3.fromRGB(30, 30, 36), Enum.Material.Metal, arena)
	sign.CanCollide = false
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.CanvasSize = Vector2.new(520, 28)
	surface.Parent = sign
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextColor3 = Color3.fromRGB(255, 220, 120)
	text.Text = "TRAINING GROUND  ·  B 키로 블록 코딩 에디터"
	text.Parent = surface

	-- 기둥 & 조명
	for _, x in { -34, 34 } do
		for _, z in { -34, 18 } do
			local pillar = makePart("Pillar", Vector3.new(3, 18, 3), Vector3.new(x, 9, z), Color3.fromRGB(46, 44, 52), Enum.Material.Concrete, arena)
			pillar.CanCollide = true
			local lamp = makePart("PillarLamp", Vector3.new(1.6, 1.6, 1.6), Vector3.new(x, 18.6, z), Color3.fromRGB(255, 200, 120), Enum.Material.Neon, arena)
			lamp.CanCollide = false
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 196, 130)
			light.Brightness = 3
			light.Range = 34
			light.Shadows = true
			light.Parent = lamp
		end
	end

	-- 훈련장 경계선
	for _, offset in { Vector3.new(0, 0, -36), Vector3.new(0, 0, 22) } do
		local line = makePart("Boundary", Vector3.new(70, 0.2, 0.6), Vector3.new(offset.X, 0.05, offset.Z), Color3.fromRGB(230, 190, 90), Enum.Material.Neon, arena)
		line.CanCollide = false
		line.Transparency = 0.3
	end

	return arena
end

function WorldSetup.setup()
	WorldSetup.applyLighting()
	WorldSetup.buildArena()
	Dummies.setup()
	print(string.format("[K3] 훈련장 준비 완료 — 더미 %d개, 스폰 %s", #CombatConfig.DUMMY.list, tostring(CombatConfig.DUMMY.spawnPoint)))
end

return WorldSetup
