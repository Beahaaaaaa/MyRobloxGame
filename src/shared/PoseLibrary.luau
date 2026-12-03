--!nonstrict
--[[
	🦖 R6 관절 포즈 라이브러리 — 순수 Luau (숫자만)

	각 관절의 회전각(라디안)을 계산한다. 실제 CFrame 적용은 클라이언트 ProceduralAnimator 담당.

	좌표 규약 (R6 표준 리그, 정면 = -Z, 위 = +Y)
	  · pitch(X) > 0  : 팔다리 끝이 앞(-Z)으로 간다  (달리기 앞스윙)
	  · root.pitch > 0: 상체가 뒤로 젖혀진다 (슬라이드), < 0 이면 앞으로 숙인다 (달리기)
	  · roll(Z)       : 좌우로 기울기 (벽에 붙을 때)
	  · lift          : 몸통을 위/아래로 옮기는 양 (스터드)
]]

local PoseLibrary = {}

PoseLibrary.JOINTS = { "root", "neck", "larm", "rarm", "lleg", "rleg" }

local function joint(pitch: number?, yaw: number?, roll: number?): any
	return { pitch = pitch or 0, yaw = yaw or 0, roll = roll or 0 }
end

function PoseLibrary.empty(): any
	local pose = {}
	for _, name in PoseLibrary.JOINTS do
		pose[name] = joint(0, 0, 0)
	end
	pose.lift = 0
	pose.spin = 0
	return pose
end

-- 두 포즈를 alpha(0..1) 로 섞는다
function PoseLibrary.blend(a: any, b: any, alpha: number): any
	alpha = math.clamp(alpha, 0, 1)
	local out = {}
	for _, name in PoseLibrary.JOINTS do
		local ja, jb = a[name], b[name]
		out[name] = {
			pitch = ja.pitch + (jb.pitch - ja.pitch) * alpha,
			yaw = ja.yaw + (jb.yaw - ja.yaw) * alpha,
			roll = ja.roll + (jb.roll - ja.roll) * alpha,
		}
	end
	out.lift = (a.lift or 0) + ((b.lift or 0) - (a.lift or 0)) * alpha
	out.spin = (a.spin or 0) + ((b.spin or 0) - (a.spin or 0)) * alpha
	return out
end

function PoseLibrary.idle(t: number): any
	local breathe = math.sin(t * 2.2) * 0.05
	local pose = PoseLibrary.empty()
	pose.root.pitch = -0.02 + breathe
	pose.lift = breathe * 0.6
	pose.neck.pitch = breathe * 1.2
	pose.larm.pitch = 0.06 + breathe
	pose.rarm.pitch = -0.04 - breathe
	pose.larm.roll = 0.08
	pose.rarm.roll = -0.08
	pose.lleg.pitch = 0.02
	pose.rleg.pitch = -0.02
	return pose
end

-- 달리기: 다리/팔 교차 스윙 + 속도에 따른 상체 기울기, 위아래 반동
function PoseLibrary.run(phase: number, speedRatio: number): any
	local amp = 0.42 + 0.34 * speedRatio
	local swing = math.sin(phase)
	local pose = PoseLibrary.empty()
	pose.root.pitch = -0.12 - 0.2 * speedRatio
	pose.root.roll = math.sin(phase * 0.5) * 0.03
	pose.lift = math.abs(math.sin(phase)) * (0.1 + 0.12 * speedRatio) - 0.05
	pose.neck.pitch = 0.18 + 0.12 * speedRatio
	pose.lleg.pitch = swing * amp
	pose.rleg.pitch = -swing * amp
	pose.lleg.roll = 0.02
	pose.rleg.roll = -0.02
	pose.larm.pitch = -swing * amp * 0.95
	pose.rarm.pitch = swing * amp * 0.95
	pose.larm.roll = 0.1 + 0.06 * speedRatio
	pose.rarm.roll = -0.1 - 0.06 * speedRatio
	return pose
end

-- 상승(점프): 다리를 끌어올리고 팔을 위로
function PoseLibrary.rise(): any
	local pose = PoseLibrary.empty()
	pose.root.pitch = -0.22
	pose.lift = 0.15
	pose.neck.pitch = 0.1
	pose.lleg.pitch = 1.15
	pose.rleg.pitch = 0.35
	pose.lleg.roll = 0.05
	pose.rleg.roll = -0.05
	pose.larm.pitch = 2.35
	pose.rarm.pitch = 2.55
	pose.larm.roll = 0.22
	pose.rarm.roll = -0.22
	return pose
end

-- 하강: 팔을 벌리고 다리를 뻗어 착지 준비
function PoseLibrary.fall(): any
	local pose = PoseLibrary.empty()
	pose.root.pitch = -0.06
	pose.neck.pitch = 0.16
	pose.lleg.pitch = 0.45
	pose.rleg.pitch = -0.55
	pose.lleg.roll = 0.12
	pose.rleg.roll = -0.12
	pose.larm.pitch = 1.35
	pose.rarm.pitch = 1.6
	pose.larm.roll = 0.5
	pose.rarm.roll = -0.5
	return pose
end

-- 더블 점프: 몸을 공 모양으로 말고 앞구르기 (spin 은 ProceduralAnimator 가 root.pitch 에 더한다)
function PoseLibrary.doubleJump(): any
	local pose = PoseLibrary.empty()
	pose.root.pitch = -0.35
	pose.lleg.pitch = 1.7
	pose.rleg.pitch = 1.5
	pose.larm.pitch = 1.9
	pose.rarm.pitch = 1.9
	pose.neck.pitch = 0.5
	return pose
end

-- 슬라이드: 뒤로 눕고 다리를 앞으로 쭉, 히트박스는 2.3 스터드
function PoseLibrary.slide(): any
	local pose = PoseLibrary.empty()
	pose.root.pitch = 1.05
	pose.lift = -1.75
	pose.neck.pitch = -0.55
	pose.lleg.pitch = 1.55
	pose.rleg.pitch = 1.32
	pose.lleg.roll = 0.04
	pose.rleg.roll = -0.04
	pose.larm.pitch = -1.35
	pose.rarm.pitch = -1.5
	pose.larm.roll = 0.3
	pose.rarm.roll = -0.3
	return pose
end

-- 벽타기: 벽 쪽으로 기대고 팔을 위로, 다리는 접는다
function PoseLibrary.wall(side: number, time: number): any
	local pose = PoseLibrary.empty()
	local flicker = math.sin(time * 18) * 0.06
	pose.root.pitch = -0.05
	pose.root.roll = -0.34 * side
	pose.neck.pitch = 0.12
	pose.larm.pitch = 2.2 + flicker
	pose.rarm.pitch = 1.95 - flicker
	pose.larm.roll = 0.35 * side
	pose.rarm.roll = -0.15 * side
	pose.lleg.pitch = 0.95
	pose.rleg.pitch = 0.35
	return pose
end

-- 벽차기 직후: 발을 벽에 박고 튕겨 나가는 순간
function PoseLibrary.wallKick(side: number): any
	local pose = PoseLibrary.empty()
	pose.root.roll = 0.18 * side
	pose.root.pitch = -0.3
	pose.lleg.pitch = -0.5
	pose.rleg.pitch = 1.4
	pose.larm.pitch = 2.5
	pose.rarm.pitch = 2.3
	return pose
end

-- 대쉬: 앞으로 쭉 뻗은 유선형
function PoseLibrary.dash(): any
	local pose = PoseLibrary.empty()
	pose.root.pitch = -0.82
	pose.lift = -0.15
	pose.neck.pitch = 0.7
	pose.lleg.pitch = 0.75
	pose.rleg.pitch = -0.75
	pose.larm.pitch = -1.95
	pose.rarm.pitch = -1.85
	pose.larm.roll = 0.28
	pose.rarm.roll = -0.28
	return pose
end

-- 게임 오버: 힘없이 주저앉음
function PoseLibrary.dead(t: number): any
	local pose = PoseLibrary.empty()
	pose.root.pitch = 0.9
	pose.lift = -1.5
	pose.neck.pitch = -0.9
	pose.lleg.pitch = 1.4
	pose.rleg.pitch = 0.3
	pose.larm.pitch = -0.6
	pose.rarm.pitch = -0.9
	return pose
end

-- 착지 충격: 무릎을 굽힌 스쿼시 (포즈에 mix)
function PoseLibrary.landSquash(amount: number): any
	local pose = PoseLibrary.empty()
	pose.lift = -0.55 * amount
	pose.root.pitch = -0.3 * amount
	pose.neck.pitch = 0.35 * amount
	pose.lleg.pitch = 0.7 * amount
	pose.rleg.pitch = 0.55 * amount
	pose.larm.pitch = -0.7 * amount
	pose.rarm.pitch = -0.55 * amount
	return pose
end

-- 상황별 목표 포즈 선택
-- ctx = { state, phase, speedRatio, time, wallSide }
function PoseLibrary.sample(ctx: any): any
	local state = ctx.state
	local phase = ctx.phase or 0
	local ratio = ctx.speedRatio or 0
	local time = ctx.time or 0

	if state.dead then
		return PoseLibrary.dead(time)
	end
	if ctx.dashing then
		return PoseLibrary.dash()
	end
	if state.sliding then
		return PoseLibrary.slide()
	end
	if state.wallContact ~= 0 then
		return PoseLibrary.wall(state.wallContact, time)
	end
	if not state.onGround then
		if state.spin and state.spin > 0 then
			local pose = PoseLibrary.doubleJump()
			pose.spin = 0
			return pose
		end
		if state.vy > 8 then
			return PoseLibrary.rise()
		end
		return PoseLibrary.fall()
	end
	return PoseLibrary.run(phase, ratio)
end

return PoseLibrary
