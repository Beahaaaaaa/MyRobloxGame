--!nonstrict
--[[
	프로시저럴 애니메이터

	에셋 ID 없이 Motor6D.Transform 을 직접 돌려서 자세를 만든다.
	R15("RightShoulder") 와 R6("Right Shoulder") 관절 이름을 모두 찾아서 같은 각도 데이터를 적용한다.

	각도 규칙 (src/shared/PosePresets.luau 와 동일):
		x = 앞뒤(음수 = 앞), y = 비틀기, z = 옆으로 벌리기
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared").Remotes)

local ProceduralAnimator = {}

local BONE_JOINTS = {
	waist = { "Waist" },
	neck = { "Neck" },
	rShoulder = { "RightShoulder", "Right Shoulder" },
	lShoulder = { "LeftShoulder", "Left Shoulder" },
	rElbow = { "RightElbow", "Right Elbow" },
	lElbow = { "LeftElbow", "Left Elbow" },
	rWrist = { "RightWrist", "Right Wrist" },
	lWrist = { "LeftWrist", "Left Wrist" },
	rHip = { "RightHip", "Right Hip" },
	lHip = { "LeftHip", "Left Hip" },
	rKnee = { "RightKnee", "Right Knee" },
	lKnee = { "LeftKnee", "Left Knee" },
	rAnkle = { "RightAnkle", "Right Ankle" },
	lAnkle = { "LeftAnkle", "Left Ankle" },
}

local BONES = {
	"waist", "neck",
	"rShoulder", "lShoulder", "rElbow", "lElbow", "rWrist", "lWrist",
	"rHip", "lHip", "rKnee", "lKnee", "rAnkle", "lAnkle",
}

local R6_BLOCKED = { waist = true, rElbow = true, lElbow = true, rWrist = true, lWrist = true, rKnee = true, lKnee = true, rAnkle = true, lAnkle = true }

local states: { [Model]: any } = {}

local function findJoint(character: Model, names: { string }): Motor6D?
	for _, name in names do
		local found = character:FindFirstChild(name, true)
		if found and found:IsA("Motor6D") then
			return found
		end
	end
	return nil
end

local function resolveJoints(character: Model): { [string]: Motor6D }
	local isR6 = character:FindFirstChild("Torso") ~= nil and character:FindFirstChild("UpperTorso") == nil
	local joints = {}
	for bone, names in BONE_JOINTS do
		if not (isR6 and R6_BLOCKED[bone]) then
			local joint = findJoint(character, names)
			if joint then
				joints[bone] = joint
			end
		end
	end
	return joints
end

local function emptyPose(): { [string]: any }
	local pose = {}
	for _, bone in BONES do
		pose[bone] = { x = 0, y = 0, z = 0 }
	end
	return pose
end

local function getState(character: Model)
	local state = states[character]
	if not state then
		state = {
			joints = resolveJoints(character),
			target = emptyPose(),
			current = emptyPose(),
			transition = 0.12,
			returnAt = nil,
			active = false,
			lastSeen = os.clock(),
		}
		states[character] = state
	end
	return state
end

local function copyPose(pose: { [string]: any }): { [string]: any }
	local result = emptyPose()
	for bone, angle in pose or {} do
		result[bone] = { x = tonumber(angle.x) or 0, y = tonumber(angle.y) or 0, z = tonumber(angle.z) or 0 }
	end
	return result
end

function ProceduralAnimator.play(character: Model?, pose: { [string]: any }?, transition: number?, hold: number?, holdPose: boolean?)
	if not character or not character.Parent then
		return
	end
	local state = getState(character)
	state.target = copyPose(pose or {})
	state.transition = math.clamp(transition or 0.12, 0.01, 2)
	state.active = true
	state.lastSeen = os.clock()
	if holdPose == false then
		state.returnAt = os.clock() + state.transition + math.max(hold or 0, 0)
	else
		state.returnAt = nil
	end
end

function ProceduralAnimator.playLocal(pose: { [string]: any }?, transition: number?, hold: number?, holdPose: boolean?)
	ProceduralAnimator.play(Players.LocalPlayer.Character, pose, transition, hold, holdPose)
end

function ProceduralAnimator.clear(character: Model?)
	if character then
		states[character] = nil
	end
end

local function isRestPose(pose: { [string]: any }): boolean
	for _, bone in BONES do
		local angle = pose[bone]
		if angle and (math.abs(angle.x) > 0.5 or math.abs(angle.y) > 0.5 or math.abs(angle.z) > 0.5) then
			return false
		end
	end
	return true
end

local function applyJoints(state: any)
	for bone, joint in state.joints do
		if joint.Parent then
			local angle = state.current[bone]
			local c0Rotation = joint.C0.Rotation
			local rotation = CFrame.Angles(math.rad(angle.x), math.rad(angle.y), math.rad(angle.z))
			joint.Transform = c0Rotation:Inverse() * rotation * c0Rotation
		end
	end
end

function ProceduralAnimator.start()
	local poseRemote = Remotes.get(Remotes.EVENTS.PoseEvent)
	poseRemote.OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" then
			return
		end
		ProceduralAnimator.play(payload.character, payload.pose, payload.transition, payload.hold, payload.holdPose)
	end)

	RunService.RenderStepped:Connect(function(delta: number)
		local now = os.clock()
		for character, state in states do
			if not character.Parent then
				states[character] = nil
				continue
			end

			if state.returnAt and now >= state.returnAt then
				state.target = emptyPose()
				state.returnAt = nil
			end

			local speed = math.clamp(delta / math.max(state.transition, 0.01) * 3.2, 0, 1)
			local settled = true
			for _, bone in BONES do
				local current = state.current[bone]
				local target = state.target[bone] or { x = 0, y = 0, z = 0 }
				current.x += (target.x - current.x) * speed
				current.y += (target.y - current.y) * speed
				current.z += (target.z - current.z) * speed
				if math.abs(target.x - current.x) > 0.4 or math.abs(target.y - current.y) > 0.4 or math.abs(target.z - current.z) > 0.4 then
					settled = false
				end
			end

			applyJoints(state)

			if settled and isRestPose(state.target) then
				-- 완전히 기본 자세로 돌아왔으면 관절을 원래대로 돌려놓는다.
				for _, joint in state.joints do
					if joint.Parent then
						joint.Transform = CFrame.identity
					end
				end
				states[character] = nil
			end
		end
	end)
end

return ProceduralAnimator
