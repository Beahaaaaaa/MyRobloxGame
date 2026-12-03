--!nonstrict
--[[
	이펙트 렌더러 (클라이언트)

	서버가 보낸 Effect / SkillDebug 이벤트를 실제 파티클·파트·데미지 숫자로 그린다.
	· 폭발 / 충격파 링 / 참격 / 번개 스파크 / 기 오라 / 크레이터
	· 대쉬 잔상, 패리 섬광, 데미지 숫자
	· 디버그 히트박스(빨간 반투명 상자)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared").Remotes)
local CameraController = require(script.Parent.CameraController)

local VfxRenderer = {}

local player = Players.LocalPlayer

local effectsFolder: Folder? = nil
local numberCount = 0

local function folder(): Folder
	if effectsFolder and effectsFolder.Parent then
		return effectsFolder
	end
	local existing = Workspace:FindFirstChild("K3Effects")
	if existing and existing:IsA("Folder") then
		effectsFolder = existing
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "K3Effects"
	created.Parent = Workspace
	effectsFolder = created
	return created
end

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = folder()
	return part
end

local function tween(instance: Instance, time: number, goal: { [string]: any }, easing: Enum.EasingStyle?)
	local info = TweenInfo.new(time, easing or Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local created = TweenService:Create(instance, info, goal)
	created:Play()
	return created
end

local function burst(position: Vector3, color: Color3, count: number, speed: number, size: number, lifetime: number)
	local host = makePart({ Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, Position = position, Color = color })
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(lifetime * 0.6, lifetime)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Rate = 0
	emitter.LightEmission = 0.8
	emitter.Parent = host
	emitter:Emit(count)
	Debris:AddItem(host, lifetime + 0.4)
end

local function shockwave(position: Vector3, color: Color3, size: number, lifetime: number)
	local ring = makePart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.25, size * 0.6, size * 0.6),
		CFrame = CFrame.new(position - Vector3.new(0, 1.6, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color,
		Transparency = 0.15,
	})
	tween(ring, lifetime, {
		Size = Vector3.new(0.25, size * 3.4, size * 3.4),
		Transparency = 1,
	})
	Debris:AddItem(ring, lifetime + 0.1)
end

local function explosion(position: Vector3, color: Color3, size: number, lifetime: number)
	local core = makePart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(size * 0.4, size * 0.4, size * 0.4),
		Position = position,
		Color = color,
		Transparency = 0.1,
	})
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 8
	light.Range = size * 4
	light.Parent = core
	tween(core, lifetime, {
		Size = Vector3.new(size * 2.2, size * 2.2, size * 2.2),
		Transparency = 1,
	})
	tween(light, lifetime, { Brightness = 0 })
	Debris:AddItem(core, lifetime + 0.1)
	shockwave(position, color, size, lifetime)
	burst(position, color, math.floor(size * 4 + 8), 34, size * 0.5, lifetime * 0.9)
end

local function slash(position: Vector3, color: Color3, size: number, lifetime: number)
	local blade = makePart({
		Size = Vector3.new(size * 2.4, 0.35, size * 0.9),
		CFrame = CFrame.new(position) * CFrame.Angles(math.rad(math.random(-40, 40)), math.rad(math.random(-50, 50)), math.rad(math.random(-60, 60))),
		Color = color,
		Transparency = 0.05,
	})
	tween(blade, lifetime, { Size = Vector3.new(size * 3.4, 0.1, size * 0.3), Transparency = 1 })
	Debris:AddItem(blade, lifetime + 0.1)
	burst(position, color, 6, 20, size * 0.25, lifetime)
end

local function spark(position: Vector3, color: Color3, size: number, lifetime: number)
	burst(position, color, 22, 26, size * 0.35, lifetime)
	local flash = makePart({
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(size * 0.6, size * 0.6, size * 0.6),
		Position = position,
		Color = color,
		Transparency = 0.2,
	})
	tween(flash, lifetime * 0.6, { Size = Vector3.new(size * 1.4, size * 1.4, size * 1.4), Transparency = 1 })
	Debris:AddItem(flash, lifetime)
end

local function aura(position: Vector3, color: Color3, size: number, lifetime: number)
	local host = makePart({ Size = Vector3.new(0.2, 0.2, 0.2), Transparency = 1, Position = position, Color = color })
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(lifetime * 0.5, lifetime)
	emitter.Speed = NumberRange.new(1.5, 5)
	emitter.SpreadAngle = Vector2.new(18, 18)
	emitter.Acceleration = Vector3.new(0, 14, 0)
	emitter.Rate = math.max(10, 40)
	emitter.LightEmission = 0.9
	emitter.Parent = host
	Debris:AddItem(host, lifetime + 0.3)
	task.delay(lifetime, function()
		if emitter.Parent then
			emitter.Enabled = false
		end
	end)
end

local function crater(position: Vector3, color: Color3, size: number, lifetime: number)
	local ground = position - Vector3.new(0, 2.4, 0)
	local mark = makePart({
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.2, size * 1.6, size * 1.6),
		CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(28, 24, 22),
		Material = Enum.Material.Slate,
		Transparency = 0.15,
	})
	Debris:AddItem(mark, lifetime)
	tween(mark, lifetime, { Transparency = 1 })
	shockwave(position, color, size, 0.35)
	burst(ground + Vector3.new(0, 1, 0), color, math.floor(size * 3), 40, size * 0.4, 0.6)
end

-- ── 데미지 숫자 ─────────────────────────────────────────────
local function damageNumber(position: Vector3, amount: number, style: string)
	if numberCount > 40 then
		return
	end
	numberCount += 1

	local text = tostring(amount)
	local color = Color3.fromRGB(255, 245, 225)
	local size = 22
	if style == "guard" then
		text = string.format("%d (가드)", amount)
		color = Color3.fromRGB(170, 200, 235)
		size = 18
	elseif style == "parry" then
		text = "패리!"
		color = Color3.fromRGB(110, 200, 255)
		size = 28
	elseif style == "miss" then
		text = "빗나감"
		color = Color3.fromRGB(160, 165, 175)
		size = 16
	elseif style == "ko" then
		text = "KO!"
		color = Color3.fromRGB(255, 90, 90)
		size = 30
	else
		text = "-" .. text
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "K3Damage"
	billboard.Size = UDim2.fromOffset(160, 44)
	billboard.StudsOffset = Vector3.new(math.random(-12, 12) / 10, 0, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 250

	local anchor = Instance.new("Part")
	anchor.Name = "DamageAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position + Vector3.new(0, 2.6, 0)
	anchor.Parent = folder()
	billboard.Adornee = anchor
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = size
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.25
	label.TextStrokeColor3 = Color3.fromRGB(15, 15, 20)
	label.Text = text
	label.Parent = billboard

	tween(anchor, 0.6, { Position = anchor.Position + Vector3.new(0, 3.2, 0) }, Enum.EasingStyle.Quad)
	tween(label, 0.55, { TextTransparency = 1, TextStrokeTransparency = 1 }, Enum.EasingStyle.Quad)
	task.delay(0.62, function()
		billboard:Destroy()
		anchor:Destroy()
		numberCount -= 1
	end)
end

-- ── 대쉬 잔상 ───────────────────────────────────────────────
local function dashTrail(character: Model, direction: Vector3)
	if not character or not character.Parent then
		return
	end
	for index = 1, 4 do
		task.delay((index - 1) * 0.03, function()
			if not character.Parent then
				return
			end
			for _, part in character:GetChildren() do
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
					local ghost = part:Clone()
					ghost.Anchored = true
					ghost.CanCollide = false
					ghost.CanQuery = false
					ghost.CanTouch = false
					ghost.Material = Enum.Material.Neon
					ghost.Color = Color3.fromRGB(120, 190, 255)
					ghost.Transparency = 0.55
					ghost.CFrame = part.CFrame - direction * (index * 0.9)
					ghost.Parent = folder()
					tween(ghost, 0.3, { Transparency = 1 })
					Debris:AddItem(ghost, 0.35)
				end
			end
		end)
	end
end

-- ── 화면 섬광 ───────────────────────────────────────────────
local flashGui: ScreenGui? = nil
local flashFrame: Frame? = nil

local function screenFlash(color: Color3, duration: number)
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	if not flashGui or not flashGui.Parent then
		flashGui = Instance.new("ScreenGui")
		flashGui.Name = "K3Flash"
		flashGui.IgnoreGuiInset = true
		flashGui.ResetOnSpawn = false
		flashGui.DisplayOrder = 50
		flashGui.Parent = playerGui
		flashFrame = Instance.new("Frame")
		flashFrame.Size = UDim2.fromScale(1, 1)
		flashFrame.BackgroundColor3 = color
		flashFrame.BackgroundTransparency = 1
		flashFrame.BorderSizePixel = 0
		flashFrame.Parent = flashGui
	end
	local frame = flashFrame :: Frame
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 0.55
	tween(frame, duration, { BackgroundTransparency = 1 })
end

-- ── 히트박스 디버그 ─────────────────────────────────────────
local function debugHitbox(cframe: CFrame, size: Vector3, lifetime: number)
	local box = makePart({
		Size = size,
		CFrame = cframe,
		Color = Color3.fromRGB(255, 70, 70),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.72,
	})
	local adornment = Instance.new("BoxHandleAdornment")
	adornment.Size = size
	adornment.Adornee = box
	adornment.AlwaysOnTop = true
	adornment.Color3 = Color3.fromRGB(255, 90, 90)
	adornment.Transparency = 0.2
	adornment.ZIndex = 5
	adornment.Parent = box
	tween(box, lifetime, { Transparency = 1 })
	Debris:AddItem(box, lifetime + 0.05)
end

function VfxRenderer.handleEffect(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local kind = payload.kind
	if kind == "vfx" then
		local position = payload.position or Vector3.zero
		local color = payload.color or Color3.fromRGB(255, 210, 120)
		local size = payload.size or 4
		local lifetime = payload.lifetime or 0.7
		local effect = payload.effect
		if effect == "explosion" then
			explosion(position, color, size, lifetime)
		elseif effect == "ring" then
			shockwave(position, color, size, lifetime)
		elseif effect == "slash" then
			slash(position, color, size, lifetime)
		elseif effect == "spark" then
			spark(position, color, size, lifetime)
		elseif effect == "aura" then
			aura(position, color, size, lifetime)
		elseif effect == "crater" then
			crater(position, color, size, lifetime)
		elseif effect == "parry" then
			shockwave(position, color, size, lifetime)
			spark(position, color, size, lifetime)
		elseif effect == "guard" then
			spark(position, color, size, lifetime)
		else
			explosion(position, color, size, lifetime)
		end
	elseif kind == "damage" then
		damageNumber(payload.position or Vector3.zero, payload.amount or 0, payload.style)
	elseif kind == "dash" then
		dashTrail(payload.character, payload.direction or Vector3.new(0, 0, -1))
	elseif kind == "flash" then
		screenFlash(payload.color or Color3.fromRGB(255, 255, 255), payload.duration or 0.25)
	elseif kind == "shake" then
		CameraController.shake(payload.intensity or 1, payload.duration or 0.25)
	elseif kind == "hitstop" then
		CameraController.hitstop(payload.duration or 0.06, payload.strength or 1)
	end
end

function VfxRenderer.handleDebug(payload: any)
	if type(payload) ~= "table" then
		return
	end
	if payload.kind == "hitbox" and payload.cframe and payload.size then
		debugHitbox(payload.cframe, payload.size, payload.lifetime or 0.45)
	end
end

function VfxRenderer.start()
	Remotes.get(Remotes.EVENTS.Effect).OnClientEvent:Connect(VfxRenderer.handleEffect)
	Remotes.get(Remotes.EVENTS.SkillDebug).OnClientEvent:Connect(VfxRenderer.handleDebug)

	-- 캐릭터가 사라지면 남은 이펙트 폴더가 너무 커지지 않게 정리
	task.spawn(function()
		while true do
			task.wait(20)
			local effects = folder()
			if #effects:GetChildren() > 400 then
				for index, child in effects:GetChildren() do
					if index % 2 == 0 then
						child:Destroy()
					end
				end
			end
		end
	end)
end

return VfxRenderer
