--!nonstrict
--[[
	그랍 / 잡기 (서버 권한)

	잡기 판정 → 잡힌 대상을 내 앞(CFrame 오프셋)에 고정 → 유지 시간 후 자동으로 던진다.
	잡고 있는 동안 Hitbox 블록(anchor = grabbed)으로 연타/패대기를 넣을 수 있다.
]]

local RunService = game:GetService("RunService")

local CharacterState = require(script.Parent.CharacterState)
local EffectBus = require(script.Parent.EffectBus)
local HitDetection = require(script.Parent.HitDetection)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PosePresets = require(Shared.PosePresets)

local GrabService = {}

local grabs: { [Model]: any } = {}
local grabbedBy: { [Model]: Model } = {}
local grabCounter = 0

local HOLD_OFFSET = CFrame.new(0, 0, -3.4) * CFrame.Angles(0, math.pi, 0)

function GrabService.getGrabbed(holder: Model?): Model?
	if not holder then
		return nil
	end
	local grab = grabs[holder]
	return grab and grab.target or nil
end

function GrabService.isGrabbed(character: Model): boolean
	local holder = grabbedBy[character]
	if not holder then
		return false
	end
	if not holder.Parent or not CharacterState.isAlive(holder) then
		return false
	end
	return true
end

local function detach(holder: Model, thrown: boolean, speed: number?, launch: number?, damage: number?, attackerPlayer: Player?)
	local grab = grabs[holder]
	if not grab then
		return
	end
	grabs[holder] = nil
	local target = grab.target
	grabbedBy[target] = nil

	local root = CharacterState.getRoot(target)
	local humanoid = CharacterState.getHumanoid(target)

	if target.Parent then
		CharacterState.setGrabbed(target, nil)
		if humanoid then
			humanoid.PlatformStand = false
		end
		if root then
			root.Anchored = false
			if thrown then
				local holderRoot = CharacterState.getRoot(holder)
				local direction = holderRoot and holderRoot.CFrame.LookVector or Vector3.new(0, 0, -1)
				local power = speed or 60
				root.AssemblyLinearVelocity = direction * power + Vector3.new(0, launch or 10, 0)
				root.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-4, 4), math.random(-8, 8))
			else
				root.AssemblyLinearVelocity = Vector3.zero
			end
		end
	end

	if thrown and damage and damage > 0 and target.Parent then
		CharacterState.applyHit(target, damage, holder, attackerPlayer, {
			knockback = 0,
			launch = 0,
			stun = 0.5,
			direction = Vector3.new(0, 0, -1),
		})
	end

	EffectBus.state(target, "free")
	if thrown and target.Parent then
		local position = CharacterState.getRoot(target)
		if position then
			EffectBus.vfx("ring", position.Position, Color3.fromRGB(255, 190, 120), 3, 0.3)
		end
	end
end

-- 잡기 시도. 성공하면 잡힌 모델을 돌려준다.
function GrabService.tryGrab(attackerPlayer: Player?, attackerCharacter: Model, params: any): Model?
	if not CharacterState.isAlive(attackerCharacter) then
		return nil
	end
	if GrabService.getGrabbed(attackerCharacter) then
		detach(attackerCharacter, true, params.throwSpeed, params.throwLaunch, 0, attackerPlayer)
	end

	local size = Vector3.new(tonumber(params.sizeX) or 5, tonumber(params.sizeY) or 5, tonumber(params.sizeZ) or 5)
	local cframe = HitDetection.frontCFrame(attackerCharacter, tonumber(params.distance) or 3, 0)
	local characters = HitDetection.getCharacters(cframe, size, attackerCharacter)

	local target
	for _, candidate in characters do
		if not GrabService.isGrabbed(candidate) and not CharacterState.isInvulnerable(candidate) then
			target = candidate
			break
		end
	end
	if not target then
		EffectBus.vfx("ring", cframe.Position, Color3.fromRGB(160, 160, 160), 2, 0.25)
		return nil
	end

	local root = CharacterState.getRoot(target)
	local humanoid = CharacterState.getHumanoid(target)
	if not root or not humanoid then
		return nil
	end

	grabCounter += 1
	local grab = {
		target = target,
		id = grabCounter,
		holdTime = math.clamp(tonumber(params.holdTime) or 1, 0.1, 4),
		throwSpeed = tonumber(params.throwSpeed) or 55,
		throwLaunch = tonumber(params.throwLaunch) or 10,
		invulnerable = params.grabbedIsInvulnerable == true,
	}
	grabs[attackerCharacter] = grab
	grabbedBy[target] = attackerCharacter

	humanoid.PlatformStand = true
	humanoid.WalkSpeed = 0
	root.Anchored = true
	CharacterState.setGrabbed(target, attackerCharacter)
	if grab.invulnerable then
		CharacterState.setInvulnerable(target, grab.holdTime)
	end

	EffectBus.pose(attackerCharacter, PosePresets.forName("push"), 0.1, 0, false)
	EffectBus.vfx("ring", root.Position, Color3.fromRGB(255, 210, 120), 3.5, 0.35)

	-- 잡힌 쪽이 죽으면 놓아 준다.
	humanoid.Died:Once(function()
		local current = grabs[attackerCharacter]
		if current and current.id == grab.id then
			detach(attackerCharacter, false)
		end
	end)
	local holderHumanoid = CharacterState.getHumanoid(attackerCharacter)
	if holderHumanoid then
		holderHumanoid.Died:Once(function()
			local current = grabs[attackerCharacter]
			if current and current.id == grab.id then
				detach(attackerCharacter, false)
			end
		end)
	end

	-- 유지 시간이 지나면 자동으로 던진다.
	task.delay(grab.holdTime, function()
		local current = grabs[attackerCharacter]
		if current and current.id == grab.id then
			detach(attackerCharacter, true, grab.throwSpeed, grab.throwLaunch, 0, attackerPlayer)
		end
	end)

	return target
end

-- 즉시 던지기 (ReleaseGrab 블록)
function GrabService.throw(attackerPlayer: Player?, attackerCharacter: Model, speed: number?, launch: number?, damage: number?)
	detach(attackerCharacter, (speed or 0) > 0, speed, launch, damage, attackerPlayer)
end

function GrabService.release(attackerCharacter: Model)
	detach(attackerCharacter, false)
end

function GrabService.clear(character: Model)
	-- 잡고 있던 캐릭터가 죽었거나 나갔을 때
	detach(character, false)
	local holder = grabbedBy[character]
	if holder then
		detach(holder, false)
	end
	grabs[character] = nil
	grabbedBy[character] = nil
end

-- 매 프레임 잡힌 대상을 공격자 앞에 고정
RunService.Heartbeat:Connect(function()
	local broken = nil
	for holder, grab in grabs do
		local target = grab.target
		local holderRoot = CharacterState.getRoot(holder)
		local targetRoot = CharacterState.getRoot(target)
		if not holderRoot or not targetRoot or not target.Parent or not CharacterState.isAlive(holder) then
			broken = broken or {}
			table.insert(broken, holder)
		else
			targetRoot.CFrame = holderRoot.CFrame * HOLD_OFFSET
			targetRoot.AssemblyLinearVelocity = Vector3.zero
			targetRoot.AssemblyAngularVelocity = Vector3.zero
		end
	end
	for _, holder in broken or {} do
		detach(holder, false)
	end
end)

return GrabService
