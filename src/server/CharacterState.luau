--!nonstrict
--[[
	캐릭터 전투 상태 저장소 (서버 권한)

	가드 / 패리 / 스턴 / 무적 / 그랍 상태를 한 곳에서 관리하고,
	데미지·넉백·스턴 적용과 리더보드 집계를 담당한다.
	데미지 숫자·이펙트는 EffectBus 로 클라이언트에 알린다.
]]

local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared.CombatConfig)
local PosePresets = require(Shared.PosePresets)
local EffectBus = require(script.Parent.EffectBus)
local PlayerSetup = require(script.Parent.PlayerSetup)

local CharacterState = {}

local states: { [Model]: any } = {}

local function now(): number
	return os.clock()
end

function CharacterState.get(character: Model)
	local state = states[character]
	if not state then
		state = {
			guarding = false,
			guardStart = 0,
			stunUntil = 0,
			stunToken = 0,
			invulnUntil = 0,
			grabbedBy = nil,
			grabId = 0,
			walkSpeedBase = CombatConfig.WALK_SPEED,
			acting = false,
			lastHitAt = 0,
			combo = 0,
		}
		states[character] = state
	end
	return state
end

function CharacterState.reset(character: Model)
	states[character] = nil
end

function CharacterState.getHumanoid(character: Model?): Humanoid?
	if not character or not character.Parent then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

function CharacterState.getRoot(character: Model?): BasePart?
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	local primary = character.PrimaryPart
	if primary and primary:IsA("BasePart") then
		return primary
	end
	return nil
end

function CharacterState.isAlive(character: Model?): boolean
	local humanoid = CharacterState.getHumanoid(character)
	return humanoid ~= nil and humanoid.Health > 0
end

function CharacterState.isStunned(character: Model): boolean
	local state = CharacterState.get(character)
	return now() < state.stunUntil
end

function CharacterState.isBusy(character: Model): boolean
	local state = CharacterState.get(character)
	return now() < state.stunUntil or state.grabbedBy ~= nil
end

-- ── 무적 ─────────────────────────────────────────────────────
function CharacterState.setInvulnerable(character: Model, seconds: number)
	local state = CharacterState.get(character)
	state.invulnUntil = math.max(state.invulnUntil, now() + seconds)
end

function CharacterState.isInvulnerable(character: Model): boolean
	return now() < CharacterState.get(character).invulnUntil
end

-- ── 가드 ─────────────────────────────────────────────────────
function CharacterState.isGuarding(character: Model): boolean
	return CharacterState.get(character).guarding == true
end

function CharacterState.setGuard(character: Model, guarding: boolean)
	local state = CharacterState.get(character)
	local humanoid = CharacterState.getHumanoid(character)
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	if guarding then
		if state.guarding then
			return true
		end
		if state.grabbedBy or now() < state.stunUntil then
			return false
		end
		state.guarding = true
		state.guardStart = now()
		state.walkSpeedBase = humanoid.WalkSpeed
		humanoid.WalkSpeed = CombatConfig.GUARD.guardWalkSpeed
		EffectBus.pose(character, PosePresets.forName("guard"), 0.12, 0, false)
		EffectBus.state(character, "guard")
	else
		if not state.guarding then
			return true
		end
		state.guarding = false
		if humanoid.Health > 0 then
			humanoid.WalkSpeed = CombatConfig.WALK_SPEED
		end
		if not state.acting then
			EffectBus.pose(character, PosePresets.forName("rest"), 0.16, 0, false)
		end
		EffectBus.state(character, "free")
	end
	return true
end

-- ── 스턴 ─────────────────────────────────────────────────────
function CharacterState.stun(character: Model, seconds: number, poseName: string?)
	if seconds <= 0 then
		return
	end
	local state = CharacterState.get(character)
	local humanoid = CharacterState.getHumanoid(character)
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	state.guarding = false
	state.stunUntil = math.max(state.stunUntil, now() + seconds)
	state.stunToken += 1
	local token = state.stunToken
	humanoid.WalkSpeed = 0
	EffectBus.pose(character, PosePresets.forName(poseName or "stunned"), 0.1, 0, false)
	EffectBus.state(character, "stun", seconds)
	task.delay(seconds, function()
		if state.stunToken ~= token then
			return
		end
		if not character.Parent then
			return
		end
		local current = CharacterState.getHumanoid(character)
		if current and current.Health > 0 and state.grabbedBy == nil then
			current.WalkSpeed = CombatConfig.WALK_SPEED
		end
	end)
end

-- ── 넉백 ─────────────────────────────────────────────────────
function CharacterState.knockback(character: Model, direction: Vector3, power: number, launch: number)
	local root = CharacterState.getRoot(character)
	if not root then
		return
	end
	-- 넉백 저항 (훈련장 강철 더미 등)
	local resist = tonumber(character:GetAttribute("KnockbackResist")) or 0
	power *= (1 - math.clamp(resist, 0, 0.95))
	launch *= (1 - math.clamp(resist, 0, 0.95))
	local horizontal = Vector3.new(direction.X, 0, direction.Z)
	if horizontal.Magnitude < 0.01 then
		horizontal = Vector3.new(0, 0, -1)
	end
	horizontal = horizontal.Unit
	local velocity = horizontal * power + Vector3.new(0, launch, 0)
	root.AssemblyLinearVelocity = root.AssemblyLinearVelocity * 0.25 + velocity
	if launch > 10 then
		root.AssemblyAngularVelocity = Vector3.new(math.random(-3, 3), 0, math.random(-3, 3))
	end
end

-- ── 그랍 ─────────────────────────────────────────────────────
function CharacterState.getGrabber(character: Model): Model?
	return CharacterState.get(character).grabbedBy
end

function CharacterState.setGrabbed(character: Model, holder: Model?)
	local state = CharacterState.get(character)
	local humanoid = CharacterState.getHumanoid(character)
	if holder then
		state.grabbedBy = holder
		state.grabbing = true
		state.guarding = false
		if humanoid then
			humanoid.WalkSpeed = 0
		end
		EffectBus.pose(character, PosePresets.forName("grabbed"), 0.1, 0, false)
		EffectBus.state(character, "grabbed")
	else
		state.grabbedBy = nil
		if humanoid and humanoid.Health > 0 then
			humanoid.WalkSpeed = CombatConfig.WALK_SPEED
		end
		EffectBus.state(character, "free")
	end
end

-- ── 데미지 처리 ──────────────────────────────────────────────
-- options: { knockback, launch, stun, guardBreak, direction, hitPosition, style, ignoreInvuln }
-- 반환: { hit, amount, parried, blocked, killed }
function CharacterState.applyHit(target: Model, damage: number, attackerCharacter: Model?, attackerPlayer: Player?, options: any?)
	options = options or {}
	local humanoid = CharacterState.getHumanoid(target)
	if not humanoid or humanoid.Health <= 0 then
		return { hit = false, amount = 0 }
	end
	local state = CharacterState.get(target)
	local root = CharacterState.getRoot(target)
	local position = root and root.Position or Vector3.zero
	if now() < state.invulnUntil and not options.ignoreInvuln then
		EffectBus.damageNumber(position, 0, "miss")
		return { hit = false, amount = 0, blocked = true }
	end

	local style = options.style or "damage"
	local blocked = false
	local parried = false
	local amount = damage
	local knockbackPower = options.knockback or 0
	local launchPower = options.launch or 0
	local stunTime = options.stun or 0

	if state.guarding and not options.guardBreak then
		if now() - state.guardStart <= CombatConfig.GUARD.parryWindow and attackerCharacter and attackerCharacter ~= target then
			-- 패리: 가드를 올린 직후 0.2초 안에 맞으면 공격자가 스턴
			parried = true
			amount = 0
			knockbackPower = 0
			launchPower = 0
			stunTime = 0
			CharacterState.setGuard(target, false)
			CharacterState.stun(attackerCharacter, CombatConfig.GUARD.parryStun, "stunned")
			if attackerPlayer then
				EffectBus.flash(attackerPlayer, Color3.fromRGB(90, 170, 255), 0.35)
				EffectBus.shake(attackerPlayer, 1.2, 0.25)
			end
			EffectBus.vfx("parry", position + Vector3.new(0, 2, 0), Color3.fromRGB(90, 170, 255), 5, 0.5)
			EffectBus.damageNumber(position + Vector3.new(0, 3, 0), 0, "parry")
			local victimPlayer = Players:GetPlayerFromCharacter(target)
			if victimPlayer then
				EffectBus.shake(victimPlayer, 0.8, 0.2)
				PlayerSetup.addStat(victimPlayer, "패리", 1)
			end
			return { hit = true, amount = 0, parried = true, position = position }
		end
		blocked = true
		style = "guard"
		amount = damage * (1 - CombatConfig.GUARD.damageReduction)
		knockbackPower *= CombatConfig.GUARD.knockbackReduction
		launchPower *= CombatConfig.GUARD.knockbackReduction
		stunTime = 0
		EffectBus.vfx("guard", position + Vector3.new(0, 2, 0), Color3.fromRGB(190, 225, 255), 3.2, 0.3)
	elseif state.guarding and options.guardBreak then
		-- 가드 브레이크: 가드가 깨지고 잠깐 굳는다.
		state.guarding = false
		stunTime = math.max(stunTime, CombatConfig.GUARD.guardBreakStun)
		EffectBus.state(target, "free")
		EffectBus.vfx("spark", position + Vector3.new(0, 2.5, 0), Color3.fromRGB(255, 170, 90), 3.5, 0.35)
	end

	amount = math.max(0, math.floor(amount + 0.5))
	if amount > 0 then
		humanoid:TakeDamage(amount)
	end

	-- 넉백
	if knockbackPower > 0 or launchPower > 0 then
		local direction = options.direction
		if not direction and attackerCharacter then
			local attackerRoot = CharacterState.getRoot(attackerCharacter)
			if attackerRoot and root then
				direction = (root.Position - attackerRoot.Position)
			end
		end
		if not direction then
			direction = Vector3.new(0, 0, -1)
		end
		CharacterState.knockback(target, direction, knockbackPower, launchPower)
	end

	-- 스턴
	if stunTime > 0 then
		CharacterState.stun(target, stunTime, "stunned")
	elseif not blocked and amount > 0 then
		EffectBus.pose(target, PosePresets.forName("hurt"), 0.06, 0, false)
	end

	state.lastHitAt = now()

	-- 데미지 숫자 & 통계
	if amount > 0 or blocked then
		EffectBus.damageNumber(position + Vector3.new(0, 3, 0), amount, style)
	end
	if attackerPlayer then
		PlayerSetup.addStat(attackerPlayer, "데미지", amount)
		if not blocked then
			PlayerSetup.addCombo(attackerPlayer)
		end
	end

	local killed = false
	if humanoid.Health <= 0 then
		killed = true
		if attackerPlayer then
			PlayerSetup.addStat(attackerPlayer, "KO", 1)
		end
		EffectBus.damageNumber(position + Vector3.new(0, 4, 0), 0, "ko")
	end

	return { hit = true, amount = amount, parried = false, blocked = blocked, killed = killed, position = position }
end

return CharacterState
