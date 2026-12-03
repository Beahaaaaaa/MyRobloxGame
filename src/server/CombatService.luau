--!nonstrict
--[[
	기본 전장 전투: M1 4타 콤보 · Q 대쉬 · F 가드/패리

	모든 판정과 데미지는 서버에서 계산한다. 클라이언트는 "눌렀다"만 알린다.
]]

local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared.CombatConfig)
local PosePresets = require(Shared.PosePresets)
local Remotes = require(Shared.Remotes)
local CharacterState = require(script.Parent.CharacterState)
local EffectBus = require(script.Parent.EffectBus)
local GrabService = require(script.Parent.GrabService)
local HitDetection = require(script.Parent.HitDetection)

local CombatService = {}

local attackStates: { [Player]: any } = {}
local dashReadyAt: { [Player]: number } = {}

local COMBO_COLORS = {
	Color3.fromRGB(255, 235, 190),
	Color3.fromRGB(255, 225, 170),
	Color3.fromRGB(255, 210, 150),
	Color3.fromRGB(255, 190, 110),
}

local function getAttackState(player: Player)
	local state = attackStates[player]
	if not state then
		state = { combo = 0, lastAttack = 0, nextAllowed = 0, busyUntil = 0 }
		attackStates[player] = state
	end
	return state
end

-- ── M1 콤보 ──────────────────────────────────────────────────
local function performHit(player: Player, character: Model, comboIndex: number)
	local hitDef = CombatConfig.COMBO.hits[comboIndex]
	local state = getAttackState(player)

	EffectBus.pose(character, PosePresets.forName(hitDef.pose), 0.07, 0, false)

	task.wait(hitDef.swingTime * 0.55)
	if not character.Parent or not CharacterState.isAlive(character) then
		return
	end

	local cframe = HitDetection.frontCFrame(character, CombatConfig.COMBO.reach + (comboIndex == 4 and 0.8 or 0), 0)
	local size = hitDef.hitSize
	local hitModels, results = HitDetection.applyBox(player, character, cframe, size, {
		damage = hitDef.damage,
		knockback = hitDef.knockback,
		launch = hitDef.launch,
		stun = comboIndex == 4 and 0.55 or 0,
		guardBreak = false,
		maxTargets = 3,
	})

	EffectBus.vfx(comboIndex == 4 and "explosion" or "slash", cframe.Position, COMBO_COLORS[comboIndex], comboIndex == 4 and 3.4 or 2.3, comboIndex == 4 and 0.35 or 0.18)
	EffectBus.hitstop(player, hitDef.hitstop, 1)

	if #results > 0 then
		EffectBus.shake(player, comboIndex == 4 and 1.8 or 0.75, comboIndex == 4 and 0.3 or 0.16)
		for _, model in hitModels do
			local victimPlayer = Players:GetPlayerFromCharacter(model)
			if victimPlayer and CharacterState.isAlive(model) then
				EffectBus.shake(victimPlayer, comboIndex == 4 and 1.6 or 0.85, 0.22)
			end
		end
		state.busyUntil = os.clock() + 0.12
	end

	task.wait(hitDef.swingTime * 0.45)
	if character.Parent and CharacterState.isAlive(character) and not CharacterState.isBusy(character) then
		if not CharacterState.get(character).acting then
			EffectBus.pose(character, PosePresets.forName("rest"), 0.18, 0, false)
		end
	end
end

local function onAttack(player: Player)
	local character = player.Character
	if not character or not CharacterState.isAlive(character) then
		return
	end
	if CharacterState.isBusy(character) then
		return
	end
	local state = getAttackState(player)
	local now = os.clock()
	if now < state.nextAllowed then
		return
	end
	if CharacterState.isGuarding(character) then
		return
	end

	if now - state.lastAttack > CombatConfig.COMBO.comboReset then
		state.combo = 0
	end
	state.combo = (state.combo % #CombatConfig.COMBO.hits) + 1
	state.lastAttack = now
	state.nextAllowed = now + CombatConfig.COMBO.minClickInterval
	state.busyUntil = now + CombatConfig.COMBO.hits[state.combo].swingTime

	local comboIndex = state.combo
	task.spawn(function()
		performHit(player, character, comboIndex)
	end)
end

-- ── 대쉬 ─────────────────────────────────────────────────────
local function dashDirection(character: Model, rawDirection: any): Vector3
	local root = CharacterState.getRoot(character)
	local humanoid = CharacterState.getHumanoid(character)
	local direction: Vector3
	if typeof(rawDirection) == "Vector3" and rawDirection.Magnitude > 0.05 then
		direction = Vector3.new(rawDirection.X, 0, rawDirection.Z)
		if direction.Magnitude > 1 then
			direction = direction.Unit
		end
		direction = direction.Unit
	elseif humanoid and humanoid.MoveDirection.Magnitude > 0.05 then
		direction = Vector3.new(humanoid.MoveDirection.X, 0, humanoid.MoveDirection.Z).Unit
	elseif root then
		direction = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
	else
		direction = Vector3.new(0, 0, -1)
	end
	return direction
end

local function onDash(player: Player, rawDirection: any)
	local character = player.Character
	if not character or not CharacterState.isAlive(character) then
		return
	end
	if CharacterState.isBusy(character) then
		return
	end
	local now = os.clock()
	local readyAt = dashReadyAt[player] or 0
	if now < readyAt then
		return
	end
	local root = CharacterState.getRoot(character)
	if not root then
		return
	end
	dashReadyAt[player] = now + CombatConfig.DASH.cooldown

	local direction = dashDirection(character, rawDirection)
	CharacterState.setInvulnerable(character, CombatConfig.DASH.iframeTime)
	CharacterState.get(character).acting = true

	if CharacterState.isGuarding(character) then
		CharacterState.setGuard(character, false)
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "DashAttachment"
	attachment.Parent = root
	local linear = Instance.new("LinearVelocity")
	linear.Attachment0 = attachment
	linear.MaxForce = math.huge
	linear.VectorVelocity = direction * CombatConfig.DASH.speed + Vector3.new(0, CombatConfig.DASH.upBoost, 0)
	linear.Parent = root

	EffectBus.pose(character, PosePresets.forName("dash"), 0.08, 0, false)
	EffectBus.dashTrail(character, direction)
	EffectBus.shake(player, 0.45, 0.14)
	EffectBus.state(character, "dash", CombatConfig.DASH.duration)

	task.delay(CombatConfig.DASH.duration, function()
		if linear.Parent then
			linear:Destroy()
		end
		if attachment.Parent then
			attachment:Destroy()
		end
		if root.Parent then
			root.AssemblyLinearVelocity = direction * CombatConfig.DASH.speed * 0.35 + Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		end
		local state = CharacterState.get(character)
		state.acting = false
	end)
end

-- ── 가드 ─────────────────────────────────────────────────────
local function onGuard(player: Player, isGuarding: any)
	local character = player.Character
	if not character or not CharacterState.isAlive(character) then
		return
	end
	CharacterState.setGuard(character, isGuarding == true)
end

-- ── 캐릭터 세팅 ──────────────────────────────────────────────
function CombatService.setOnCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not root then
		return
	end
	humanoid.MaxHealth = CombatConfig.MAX_HEALTH
	humanoid.Health = CombatConfig.MAX_HEALTH
	humanoid.WalkSpeed = CombatConfig.WALK_SPEED
	humanoid.JumpPower = CombatConfig.JUMP_POWER

	CharacterState.reset(character)
	CharacterState.setInvulnerable(character, 1.5)
	getAttackState(player).combo = 0
	getAttackState(player).lastAttack = 0
	dashReadyAt[player] = 0

	humanoid.Died:Connect(function()
		CharacterState.setGuard(character, false)
		GrabService.clear(character)
		CharacterState.reset(character)
		EffectBus.vfx("explosion", root.Position, Color3.fromRGB(255, 160, 120), 4, 0.5)
	end)
end

function CombatService.init()
	Remotes.get(Remotes.EVENTS.CombatAttack).OnServerEvent:Connect(onAttack)
	Remotes.get(Remotes.EVENTS.DashRequest).OnServerEvent:Connect(onDash)
	Remotes.get(Remotes.EVENTS.GuardState).OnServerEvent:Connect(onGuard)

	Players.PlayerRemoving:Connect(function(player)
		attackStates[player] = nil
		dashReadyAt[player] = nil
		local character = player.Character
		if character then
			CharacterState.reset(character)
			GrabService.clear(character)
		end
	end)
end

return CombatService
