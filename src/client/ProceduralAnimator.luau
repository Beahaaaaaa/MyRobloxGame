--!nonstrict
--[[
	🦖 프로시저럴 애니메이터 (클라이언트)

	PoseLibrary 가 만든 목표 포즈를 Motor6D 의 C0 로 굽는다.
	  · 상태가 바뀌면 부드럽게 보간 (달리기 ↔ 점프 ↔ 슬라이드 ↔ 벽타기 ↔ 대쉬)
	  · 더블 점프 때 앞구르기 1바퀴 (root.pitch 에 -2π)
	  · 착지 순간 스쿼시, 벽차기 순간 킥 포즈
	반환값은 "몸통을 얼마나 들어올릴지"(lift) 로, 컨트롤러가 루트 CFrame 에 더한다.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local PoseLibrary = require(Shared.PoseLibrary)

local Animator = {}
Animator.__index = Animator

local SPIN_TIME = 0.52

-- 실제 R6 아바타의 Motor6D.C0 에는 회전(관절 축)이 같이 들어 있다 (공룡 더미는 전부 항등).
-- 그래서 포즈 회전을 "부모(몸통) 기준 축"으로 앞에 곱해 준다.
--   기본 C0 를 그대로 두고 (p, A * R0) 로 만들면, 더미처럼 R0=항등일 때는 예전과 완전히 같고
--   실제 아바타에서는 팔/다리가 좌우가 아니라 앞뒤로 흔들린다.
local function posedC0(base: CFrame, rotation: CFrame): CFrame
	return CFrame.new(base.Position) * rotation * base.Rotation
end

function Animator.new(rig: any): any
	return setmetatable({
		rig = rig,
		pose = PoseLibrary.idle(0),
		phase = 0,
		spinTimer = 0,
		squash = 0,
		kickTimer = 0,
		time = 0,
		landPulse = 0,
	}, Animator)
end

function Animator:reset()
	self.pose = PoseLibrary.idle(0)
	self.phase = 0
	self.spinTimer = 0
	self.squash = 0
	self.kickTimer = 0
	self:apply()
end

-- 공룡 더미 → 내 아바타처럼 리그가 갈아끼워져도 포즈 상태를 그대로 이어간다
function Animator:setRig(rig: any)
	self.rig = rig
	self:apply()
end

function Animator:doubleJump()
	self.spinTimer = SPIN_TIME
end

function Animator:land(impact: number)
	self.squash = math.clamp(impact / 150, 0.25, 1)
	self.landPulse = self.squash
end

function Animator:wallKick()
	self.kickTimer = 0.2
end

function Animator:update(dt: number, ctx: any): number
	local state = ctx.state
	self.time += dt
	local speed = ctx.speed or 40
	local ratio = math.clamp((speed - 40) / 78, 0, 1)
	self.phase = (self.phase + speed * dt * 0.2) % (math.pi * 2)

	local target = PoseLibrary.sample({
		state = state,
		phase = self.phase,
		speedRatio = ratio,
		time = self.time,
		dashing = ctx.dashing,
	})

	if self.kickTimer > 0 then
		self.kickTimer = math.max(0, self.kickTimer - dt)
		target = PoseLibrary.blend(target, PoseLibrary.wallKick(state.wallContact ~= 0 and state.wallContact or 1), 0.55)
	end

	if self.squash > 0 then
		self.squash = math.max(0, self.squash - dt * 4.5)
		target = PoseLibrary.blend(target, PoseLibrary.landSquash(self.squash), math.clamp(self.squash * 0.8, 0, 1))
	end

	local spin = 0
	if self.spinTimer > 0 then
		self.spinTimer = math.max(0, self.spinTimer - dt)
		local t = 1 - self.spinTimer / SPIN_TIME
		local eased = t * t * (3 - 2 * t)
		spin = -eased * math.pi * 2
	end

	local rate = (state.sliding or ctx.dashing) and 26 or 15
	local alpha = 1 - math.exp(-rate * dt)
	self.pose = PoseLibrary.blend(self.pose, target, alpha)
	self.pose.spin = spin
	self:apply()
	return self.pose.lift or 0
end

function Animator:apply()
	local pose = self.pose
	for key, joint in self.rig.joints do
		local angles = pose[key]
		if angles then
			local pitch = angles.pitch
			if key == "root" then
				pitch += pose.spin or 0
			end
			joint.motor.C0 = posedC0(joint.c0, CFrame.Angles(pitch, angles.yaw, angles.roll))
		end
	end
end

return Animator
