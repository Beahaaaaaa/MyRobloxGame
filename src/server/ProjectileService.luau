--!nonstrict
--[[
	투사체 (서버 권한)

	서버가 실제 파트를 만들어 움직인다 → 클라이언트에도 그대로 복제되어 보인다.
	명중 판정·데미지·폭발은 서버에서만 계산한다.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlockTypes = require(Shared.BlockTypes)
local CharacterState = require(script.Parent.CharacterState)
local EffectBus = require(script.Parent.EffectBus)
local HitDetection = require(script.Parent.HitDetection)

local ProjectileService = {}

local function folder(): Folder
	local existing = Workspace:FindFirstChild("K3Projectiles")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "K3Projectiles"
	created.Parent = Workspace
	return created
end

local function paletteColor(name: string?): Color3
	local rgb = BlockTypes.colorRGB(name)
	return Color3.new(rgb[1], rgb[2], rgb[3])
end

local function buildPart(shape: string, color: Color3, size: number): BasePart
	local part: BasePart
	if shape == "orb" then
		local sphere = Instance.new("Part")
		sphere.Shape = Enum.PartType.Ball
		sphere.Size = Vector3.new(size, size, size)
		part = sphere
	elseif shape == "slash" then
		local blade = Instance.new("Part")
		blade.Size = Vector3.new(size * 3, size * 0.22, size * 1.1)
		part = blade
	elseif shape == "beam" then
		local beam = Instance.new("Part")
		beam.Size = Vector3.new(size * 0.55, size * 0.55, size * 7)
		part = beam
	else -- wave
		local wave = Instance.new("Part")
		wave.Size = Vector3.new(size * 2.4, size * 1.3, size * 0.35)
		part = wave
	end
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Name = "K3Projectile"
	return part
end

local function addTrail(part: BasePart, color: Color3, length: number)
	local attachmentA = Instance.new("Attachment")
	attachmentA.Position = Vector3.new(0, 0, length * 0.5)
	attachmentA.Parent = part
	local attachmentB = Instance.new("Attachment")
	attachmentB.Position = Vector3.new(0, 0, -length * 0.5)
	attachmentB.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = attachmentA
	trail.Attachment1 = attachmentB
	trail.Lifetime = 0.22
	trail.MinLength = 0.1
	trail.Color = ColorSequence.new(color, color)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Parent = part

	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 2
	light.Range = 10
	light.Parent = part
end

function ProjectileService.fire(attackerPlayer: Player?, attackerCharacter: Model, params: any): BasePart?
	local root = CharacterState.getRoot(attackerCharacter)
	if not root or not CharacterState.isAlive(attackerCharacter) then
		return nil
	end

	local shape = params.shape or "orb"
	local color = paletteColor(params.color)
	local size = math.clamp(tonumber(params.size) or 1.6, 0.4, 8)
	local speed = math.clamp(tonumber(params.speed) or 110, 10, 400)
	local range = math.clamp(tonumber(params.range) or 80, 5, 300)
	local damage = tonumber(params.damage) or 0
	local knockback = tonumber(params.knockback) or 0
	local launch = tonumber(params.launch) or 0
	local pierce = params.pierce == true
	local explode = params.explode == true
	local explodeSize = math.clamp(tonumber(params.explodeSize) or 6, 1, 24)

	local origin = root.CFrame * CFrame.new(0, 1.4, -2.5)
	local direction = root.CFrame.LookVector
	local part = buildPart(shape, color, size)
	part.CFrame = CFrame.lookAt(origin.Position, origin.Position + direction)
	part.Parent = folder()

	if shape == "beam" then
		addTrail(part, color, size * 7)
	elseif shape == "slash" then
		addTrail(part, color, size * 3)
	else
		addTrail(part, color, size)
	end

	EffectBus.vfx("spark", origin.Position, color, size * 1.4, 0.2)

	local hitTargets: { [Model]: boolean } = {}
	local travelled = 0
	local finished = false

	local function cleanup()
		if finished then
			return
		end
		finished = true
		part:Destroy()
	end

	local function explodeAt(position: Vector3)
		if not explode then
			return
		end
		EffectBus.vfx("explosion", position, color, explodeSize, 0.55)
		EffectBus.vfx("ring", position, color, explodeSize * 0.8, 0.4)
		local targets = HitDetection.getCharacters(CFrame.new(position), Vector3.new(explodeSize, explodeSize, explodeSize), attackerCharacter)
		for _, target in targets do
			if not hitTargets[target] then
				hitTargets[target] = true
				CharacterState.applyHit(target, math.floor(damage * 0.6), attackerCharacter, attackerPlayer, {
					knockback = knockback * 0.6,
					launch = launch * 0.8,
					stun = 0.3,
					direction = direction,
				})
			end
		end
	end

	local connection
	connection = RunService.Heartbeat:Connect(function(dt)
		if finished or not part.Parent then
			if connection then
				connection:Disconnect()
			end
			return
		end
		local step = math.min(dt, 0.06) * speed
		travelled += step
		part.CFrame = part.CFrame * CFrame.new(0, 0, -step)

		local boxSize = Vector3.new(size, size, size) + Vector3.new(1, 1, 1)
		local characters = HitDetection.getCharacters(part.CFrame, boxSize, attackerCharacter)
		for _, target in characters do
			if not hitTargets[target] then
				hitTargets[target] = true
				local targetRoot = CharacterState.getRoot(target)
				local hitPosition = targetRoot and targetRoot.Position or part.Position
				CharacterState.applyHit(target, damage, attackerCharacter, attackerPlayer, {
					knockback = knockback,
					launch = launch,
					stun = 0.25,
					direction = direction,
				})
				EffectBus.vfx("spark", hitPosition + Vector3.new(0, 1.5, 0), color, size * 1.6, 0.3)
				if explode then
					explodeAt(part.Position)
				end
				if not pierce then
					cleanup()
					break
				end
			end
		end

		if not finished and travelled >= range then
			if explode then
				explodeAt(part.Position)
			end
			cleanup()
		end
	end)

	-- 안전 장치: 어떤 이유로든 파트가 남아 있으면 지운다.
	task.delay(range / speed + 2, cleanup)
	Debris:AddItem(part, range / speed + 2)

	return part
end

return ProjectileService
