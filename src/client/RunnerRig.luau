--!nonstrict
--[[
	🦖 R6 러너 리그 (클라이언트 전용)

	두 가지 방법으로 만든다. 둘 다 인터페이스가 완전히 같다.

	  · Rig.new(workspace)              : 기본 초록 공룡 더미 (아바타가 오기 전 · 아바타 실패 시)
	  · Rig.fromModel(template, parent) : 서버가 HumanoidDescription 으로 만든 "내 로블록스 R6 아바타"

	어느 쪽이든 100% R6 규격이다.
	  HumanoidRootPart · Torso · Head · Left/Right Arm · Left/Right Leg
	  RootJoint · Neck · Left/Right Shoulder · Left/Right Hip  (전부 Motor6D)

	정면은 로컬 -Z, 위는 +Y. HumanoidRootPart 를 Anchor 해 두고 Motor6D 의 C0 를
	매 프레임 바꿔 "관절 애니메이션"을 만든다 (에셋 ID 없음).

	joints[key] = { motor = Motor6D, c0 = 기본 C0, c1 = 기본 C1 }
	  key = root · neck · larm · rarm · lleg · rleg  (PoseLibrary / ProceduralAnimator 와 동일)
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local AvatarRig = require(Shared.AvatarRig)

local Rig = {}
Rig.__index = Rig

local P = Config.Palette

-- 조인트 기준점: {부모 파트, 자식 파트, 부모 기준 C0, 자식 기준 C1}
local JOINT_DEFS = {
	{
		name = "RootJoint",
		part0 = "HumanoidRootPart",
		part1 = "Torso",
		c0 = CFrame.new(0, 0, 0),
		c1 = CFrame.new(0, 0, 0),
	},
	{
		name = "Neck",
		part0 = "Torso",
		part1 = "Head",
		c0 = CFrame.new(0, 1, 0),
		c1 = CFrame.new(0, -0.5, 0),
	},
	{
		name = "Left Shoulder",
		part0 = "Torso",
		part1 = "Left Arm",
		c0 = CFrame.new(-1, 0.5, 0),
		c1 = CFrame.new(0.5, 0.5, 0),
	},
	{
		name = "Right Shoulder",
		part0 = "Torso",
		part1 = "Right Arm",
		c0 = CFrame.new(1, 0.5, 0),
		c1 = CFrame.new(-0.5, 0.5, 0),
	},
	{
		name = "Left Hip",
		part0 = "Torso",
		part1 = "Left Leg",
		c0 = CFrame.new(-0.5, -1, 0),
		c1 = CFrame.new(0, 1, 0),
	},
	{
		name = "Right Hip",
		part0 = "Torso",
		part1 = "Right Leg",
		c0 = CFrame.new(0.5, -1, 0),
		c1 = CFrame.new(0, 1, 0),
	},
}

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CastShadow = false
	return part
end

local function weld(part: BasePart, target: BasePart, oldCFrame: CFrame)
	local constraint = Instance.new("WeldConstraint")
	constraint.Part0 = target
	constraint.Part1 = part
	part.CFrame = target.CFrame * oldCFrame
	constraint.Parent = part
end

-- 루트(몸통 중심)에서 발끝까지 거리. 스터드 3 이 R6 표준이지만
-- 체형이 큰 R6 아바타도 땅에 정확히 서도록 실제 모델에서 잰다.
local function measureGroundOffset(model: Model, root: BasePart): number
	local ok, cf, size = pcall(function()
		return model:GetBoundingBox()
	end)
	if ok and cf and size then
		local bottom = cf.Position.Y - size.Y * 0.5
		local offset = root.Position.Y - bottom
		if offset == offset then -- NaN 방지
			return math.clamp(offset, 2.5, 6)
		end
	end
	return 3
end

-- 대쉬 잔상용 트레일 + 스킬 발광 (공룡/아바타 공통)
local function buildEffects(model: Model, torso: BasePart): (Trail, Highlight)
	local attachA = Instance.new("Attachment")
	attachA.Position = Vector3.new(0, 0.9, 0)
	attachA.Parent = torso
	local attachB = Instance.new("Attachment")
	attachB.Position = Vector3.new(0, -0.9, 0)
	attachB.Parent = torso
	local trail = Instance.new("Trail")
	trail.Attachment0 = attachA
	trail.Attachment1 = attachB
	trail.Lifetime = 0.35
	trail.MinLength = 0.2
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.Color = ColorSequence.new(Config.Skills.dash.color)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Enabled = false
	trail.Parent = torso

	local highlight = Instance.new("Highlight")
	highlight.FillColor = Config.Skills.dash.color
	highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
	highlight.FillTransparency = 0.65
	highlight.OutlineTransparency = 0.2
	highlight.Enabled = false
	highlight.Parent = model

	return trail, highlight
end

-- ── 기본 공룡 더미 ───────────────────────────────────────
function Rig.new(parent: Instance?): any
	local self = setmetatable({}, Rig)

	local model = Instance.new("Model")
	model.Name = "R6RunnerRig"

	local root = makePart("HumanoidRootPart", Vector3.new(2, 2, 1), P.runnerShirt)
	root.Transparency = 1
	root.Anchored = true
	root.Parent = model

	local torso = makePart("Torso", Vector3.new(2, 2, 1), P.runnerShirt)
	torso.CFrame = CFrame.new(0, 0, 0)
	torso.Parent = model

	local head = makePart("Head", Vector3.new(2, 1, 1), P.runnerSkin)
	head.CFrame = CFrame.new(0, 1.5, 0)
	head.Parent = model

	local leftArm = makePart("Left Arm", Vector3.new(1, 2, 1), P.runnerSkin)
	leftArm.CFrame = CFrame.new(-1.5, 0, 0)
	leftArm.Parent = model

	local rightArm = makePart("Right Arm", Vector3.new(1, 2, 1), P.runnerSkin)
	rightArm.CFrame = CFrame.new(1.5, 0, 0)
	rightArm.Parent = model

	local leftLeg = makePart("Left Leg", Vector3.new(1, 2, 1), P.runnerPants)
	leftLeg.CFrame = CFrame.new(-0.5, -2, 0)
	leftLeg.Parent = model

	local rightLeg = makePart("Right Leg", Vector3.new(1, 2, 1), P.runnerPants)
	rightLeg.CFrame = CFrame.new(0.5, -2, 0)
	rightLeg.Parent = model

	local parts: { [string]: Part } = {
		["HumanoidRootPart"] = root,
		["Torso"] = torso,
		["Head"] = head,
		["Left Arm"] = leftArm,
		["Right Arm"] = rightArm,
		["Left Leg"] = leftLeg,
		["Right Leg"] = rightLeg,
	}

	-- ── 관절 (Motor6D) ─────────────────────────────────
	local joints = {}
	for _, def in JOINT_DEFS do
		local motor = Instance.new("Motor6D")
		motor.Name = def.name
		motor.Part0 = parts[def.part0]
		motor.Part1 = parts[def.part1]
		motor.C0 = def.c0
		motor.C1 = def.c1
		motor.Parent = parts[def.part0]
		local key = def.name
		if def.name == "RootJoint" then
			key = "root"
		elseif def.name == "Neck" then
			key = "neck"
		elseif def.name == "Left Shoulder" then
			key = "larm"
		elseif def.name == "Right Shoulder" then
			key = "rarm"
		elseif def.name == "Left Hip" then
			key = "lleg"
		elseif def.name == "Right Hip" then
			key = "rleg"
		end
		joints[key] = { motor = motor, c0 = def.c0, c1 = def.c1 }
	end

	-- ── 🦖 공룡 소품 (관절은 그대로 R6, 장식만 붙는다) ──
	local tail = makePart("Tail", Vector3.new(1.1, 0.7, 2.6), P.runnerDark)
	tail.Parent = model
	weld(tail, torso, CFrame.new(0, -0.35, 1.9) * CFrame.Angles(-0.22, 0, 0))

	local snout = makePart("Snout", Vector3.new(1.1, 0.55, 0.9), P.runnerSkin)
	snout.Parent = model
	weld(snout, head, CFrame.new(0, -0.22, -0.85))

	local crest = makePart("Crest", Vector3.new(0.35, 0.75, 1.1), P.runnerDark)
	crest.Parent = model
	weld(crest, head, CFrame.new(0, 0.62, 0.08) * CFrame.Angles(0.25, 0, 0))

	local eyeColor = Color3.fromRGB(20, 24, 30)
	local leftEye = makePart("Left Eye", Vector3.new(0.2, 0.2, 0.2), eyeColor, Enum.Material.Neon)
	leftEye.Parent = model
	weld(leftEye, head, CFrame.new(-0.42, 0.16, -0.52))

	local rightEye = makePart("Right Eye", Vector3.new(0.2, 0.2, 0.2), eyeColor, Enum.Material.Neon)
	rightEye.Parent = model
	weld(rightEye, head, CFrame.new(0.42, 0.16, -0.52))

	local trail, highlight = buildEffects(model, torso)

	model.PrimaryPart = root
	self.groundOffset = measureGroundOffset(model, root)
	model.Parent = parent or workspace

	self.model = model
	self.parts = parts
	self.joints = joints
	self.root = root
	self.torso = torso
	self.head = head
	self.trail = trail
	self.highlight = highlight
	self.source = "dino"

	return self
end

-- ── 내 로블록스 아바타 (서버가 만든 R6 템플릿 복제) ──────
local function findMotor(model: Model, def: any): Motor6D?
	local direct = model:FindFirstChild(def.name, true)
	if direct and direct:IsA("Motor6D") then
		return direct
	end
	-- 이름 표기가 조금 달라도(공백/대소문자) 같은 관절로 묶는다
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Motor6D") and AvatarRig.keyFor(descendant.Name) == def.key then
			return descendant
		end
	end
	return nil
end

function Rig.fromModel(template: Model, parent: Instance?): any
	if not template or not template:IsA("Model") then
		return nil
	end

	local ok, clone = pcall(function()
		return template:Clone()
	end)
	if not ok or not clone then
		return nil
	end
	local model = clone
	model.Name = "RunnerAvatarRig"

	-- 관절 애니메이션을 방해하는 것들 정리 (서버에서도 했지만 복제본 기준으로 한 번 더)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or descendant:IsA("Animator") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Massless = true
		end
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.DisplayName = ""
		humanoid.AutoRotate = false
		humanoid.WalkSpeed = 0
		humanoid.UseJumpPower = true
		humanoid.JumpPower = 0
		humanoid.PlatformStand = true
		humanoid.EvaluateStateMachine = false
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid.MaxHealth = 1e9
		humanoid.Health = 1e9
	end

	local root = model:FindFirstChild("HumanoidRootPart")
	local torso = model:FindFirstChild("Torso")
	local head = model:FindFirstChild("Head")
	if not (root and root:IsA("BasePart")) or not (torso and torso:IsA("BasePart")) then
		model:Destroy()
		return nil
	end
	root.Anchored = true
	root.Transparency = 1
	model.PrimaryPart = root

	-- 실제 모델의 Motor6D 에서 기본 C0/C1 을 그대로 읽는다 (아바타 체형이 달라도 안전)
	local joints = {}
	local missing = {}
	for _, def in AvatarRig.JOINTS do
		local motor = findMotor(model, def)
		if motor then
			joints[def.key] = { motor = motor, c0 = motor.C0, c1 = motor.C1 }
		else
			table.insert(missing, def.name)
		end
	end

	if not joints.root or not joints.neck then
		warn("[RunnerRig] R6 관절을 찾지 못했습니다 (RootJoint/Neck) — 기본 리그를 유지합니다")
		model:Destroy()
		return nil
	end
	if #missing > 0 then
		warn(string.format("[RunnerRig] 빠진 R6 관절: %s", table.concat(missing, ", ")))
	end

	local trail, highlight = buildEffects(model, torso)

	local groundOffset = measureGroundOffset(model, root)
	model.Parent = parent or workspace

	local self = setmetatable({}, Rig)
	self.groundOffset = groundOffset
	self.model = model
	self.parts = {
		["HumanoidRootPart"] = root,
		["Torso"] = torso,
		["Head"] = head,
		["Left Arm"] = model:FindFirstChild("Left Arm"),
		["Right Arm"] = model:FindFirstChild("Right Arm"),
		["Left Leg"] = model:FindFirstChild("Left Leg"),
		["Right Leg"] = model:FindFirstChild("Right Leg"),
	}
	self.joints = joints
	self.root = root
	self.torso = torso
	self.head = head
	self.trail = trail
	self.highlight = highlight
	self.source = "avatar"

	return self
end

function Rig:setRootCFrame(cframe: CFrame)
	self.root.CFrame = cframe
end

function Rig:setTrail(enabled: boolean)
	if self.trail then
		self.trail.Enabled = enabled
	end
end

function Rig:setGlow(enabled: boolean, color: Color3?)
	if not self.highlight then
		return
	end
	if color then
		self.highlight.FillColor = color
	end
	self.highlight.Enabled = enabled
end

function Rig:destroy()
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

return Rig
