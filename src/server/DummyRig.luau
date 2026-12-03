--!nonstrict
--[[
	훈련장 더미 리그 생성기

	R15 이름 규칙(RightUpperArm / RightShoulder …)을 그대로 쓰는 휴머노이드 모델을 코드로 만든다.
	· 프로시저럴 애니메이터가 이 리그의 Motor6D 를 그대로 돌려 자세를 잡는다.
	· R6 플레이어도 같은 애니메이터가 "Right Shoulder" 이름으로 찾아서 처리한다.
]]

local DummyRig = {}

local RIG_NAME = "TrainingDummy"

type PartInfo = { name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material?, transparency: number? }

local PARTS: { PartInfo } = {
	{ name = "HumanoidRootPart", size = Vector3.new(2, 1.2, 1), position = Vector3.new(0, 4, 0), color = Color3.fromRGB(120, 120, 120), transparency = 1 },
	{ name = "LowerTorso", size = Vector3.new(2, 1.2, 1), position = Vector3.new(0, 4, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "UpperTorso", size = Vector3.new(2, 1.4, 1), position = Vector3.new(0, 5.3, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "Head", size = Vector3.new(1.2, 1.2, 1.2), position = Vector3.new(0, 6.8, 0), color = Color3.fromRGB(255, 255, 255) },

	{ name = "RightUpperArm", size = Vector3.new(0.9, 1.2, 0.9), position = Vector3.new(1.45, 5.25, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "RightLowerArm", size = Vector3.new(0.9, 1.1, 0.9), position = Vector3.new(1.45, 4.05, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "RightHand", size = Vector3.new(0.9, 0.7, 0.9), position = Vector3.new(1.45, 3.15, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "LeftUpperArm", size = Vector3.new(0.9, 1.2, 0.9), position = Vector3.new(-1.45, 5.25, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "LeftLowerArm", size = Vector3.new(0.9, 1.1, 0.9), position = Vector3.new(-1.45, 4.05, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "LeftHand", size = Vector3.new(0.9, 0.7, 0.9), position = Vector3.new(-1.45, 3.15, 0), color = Color3.fromRGB(255, 255, 255) },

	{ name = "RightUpperLeg", size = Vector3.new(1, 1.5, 1), position = Vector3.new(0.55, 2.65, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "RightLowerLeg", size = Vector3.new(1, 1.5, 1), position = Vector3.new(0.55, 1.15, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "RightFoot", size = Vector3.new(1, 0.4, 1.4), position = Vector3.new(0.55, 0.2, -0.2), color = Color3.fromRGB(255, 255, 255) },
	{ name = "LeftUpperLeg", size = Vector3.new(1, 1.5, 1), position = Vector3.new(-0.55, 2.65, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "LeftLowerLeg", size = Vector3.new(1, 1.5, 1), position = Vector3.new(-0.55, 1.15, 0), color = Color3.fromRGB(255, 255, 255) },
	{ name = "LeftFoot", size = Vector3.new(1, 0.4, 1.4), position = Vector3.new(-0.55, 0.2, -0.2), color = Color3.fromRGB(255, 255, 255) },
}

type JointInfo = { name: string, parent: string, child: string, pivot: Vector3 }

local JOINTS: { JointInfo } = {
	{ name = "RootJoint", parent = "HumanoidRootPart", child = "LowerTorso", pivot = Vector3.new(0, 4, 0) },
	{ name = "Waist", parent = "LowerTorso", child = "UpperTorso", pivot = Vector3.new(0, 4.6, 0) },
	{ name = "Neck", parent = "UpperTorso", child = "Head", pivot = Vector3.new(0, 6.1, 0) },

	{ name = "RightShoulder", parent = "UpperTorso", child = "RightUpperArm", pivot = Vector3.new(1.45, 5.7, 0) },
	{ name = "RightElbow", parent = "RightUpperArm", child = "RightLowerArm", pivot = Vector3.new(1.45, 4.65, 0) },
	{ name = "RightWrist", parent = "RightLowerArm", child = "RightHand", pivot = Vector3.new(1.45, 3.5, 0) },
	{ name = "LeftShoulder", parent = "UpperTorso", child = "LeftUpperArm", pivot = Vector3.new(-1.45, 5.7, 0) },
	{ name = "LeftElbow", parent = "LeftUpperArm", child = "LeftLowerArm", pivot = Vector3.new(-1.45, 4.65, 0) },
	{ name = "LeftWrist", parent = "LeftLowerArm", child = "LeftHand", pivot = Vector3.new(-1.45, 3.5, 0) },

	{ name = "RightHip", parent = "LowerTorso", child = "RightUpperLeg", pivot = Vector3.new(0.55, 3.4, 0) },
	{ name = "RightKnee", parent = "RightUpperLeg", child = "RightLowerLeg", pivot = Vector3.new(0.55, 1.9, 0) },
	{ name = "RightAnkle", parent = "RightLowerLeg", child = "RightFoot", pivot = Vector3.new(0.55, 0.4, 0) },
	{ name = "LeftHip", parent = "LowerTorso", child = "LeftUpperLeg", pivot = Vector3.new(-0.55, 3.4, 0) },
	{ name = "LeftKnee", parent = "LeftUpperLeg", child = "LeftLowerLeg", pivot = Vector3.new(-0.55, 1.9, 0) },
	{ name = "LeftAnkle", parent = "LeftLowerLeg", child = "LeftFoot", pivot = Vector3.new(-0.55, 0.4, 0) },
}

local function makePart(info: PartInfo, bodyColor: Color3, headColor: Color3): Part
	local part = Instance.new("Part")
	part.Name = info.name
	part.Size = info.size
	part.CFrame = CFrame.new(info.position)
	part.Anchored = false
	part.CanCollide = info.name ~= "HumanoidRootPart"
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	part.Color = info.name == "Head" and headColor or bodyColor
	if info.transparency then
		part.Transparency = info.transparency
	end
	return part
end

-- 리그 생성. position 은 발바닥이 놓이는 지점.
function DummyRig.build(position: Vector3, bodyColor: Color3, headColor: Color3?, health: number?): Model
	headColor = headColor or bodyColor

	local model = Instance.new("Model")
	model.Name = RIG_NAME
	model:SetAttribute("IsDummy", true)

	local humanoid = Instance.new("Humanoid")
	humanoid.Name = "Humanoid"
	humanoid.MaxHealth = health or 300
	humanoid.Health = health or 300
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.HipHeight = 0
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = true
	pcall(function()
		humanoid.RigType = Enum.HumanoidRigType.R15
	end)
	humanoid.Parent = model

	local parts: { [string]: Part } = {}
	for _, info in PARTS do
		local part = makePart(info, bodyColor, headColor)
		part.Parent = model
		parts[info.name] = part
	end

	for _, joint in JOINTS do
		local part0 = parts[joint.parent]
		local part1 = parts[joint.child]
		local motor = Instance.new("Motor6D")
		motor.Name = joint.name
		motor.Part0 = part0
		motor.Part1 = part1
		motor.C0 = part0.CFrame:Inverse() * CFrame.new(joint.pivot)
		motor.C1 = part1.CFrame:Inverse() * CFrame.new(joint.pivot)
		motor.Parent = part0
	end

	-- 얼굴
	local face = Instance.new("Decal")
	face.Name = "Face"
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Parent = parts.Head

	model.PrimaryPart = parts.HumanoidRootPart
	-- position 은 발바닥 위치. HumanoidRootPart 가 발바닥보다 4 스터드 위에 있다.
	model:PivotTo(CFrame.new(position + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.pi, 0))
	return model
end

return DummyRig
