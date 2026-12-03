--!nonstrict
--[[
	스킬(블록 코딩) 서버 실행기

	· 클라이언트가 저장한 스킬을 검증기로 거른 뒤 보관한다.
	· 1~4 슬롯을 누르면 스킬이 발동하고, 블록을 위에서 아래로 실행한다.
	· 인터프리터는 src/server/SkillInterpreter.luau (순수 Luau, 테스트로 검증됨) 이고,
	  여기서는 각 블록의 "실제 효과"만 구현한다.
]]

local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlockTypes = require(Shared.BlockTypes)
local CombatConfig = require(Shared.CombatConfig)
local PosePresets = require(Shared.PosePresets)
local Remotes = require(Shared.Remotes)
local SkillValidator = require(Shared.SkillValidator)
local CharacterState = require(script.Parent.CharacterState)
local EffectBus = require(script.Parent.EffectBus)
local GrabService = require(script.Parent.GrabService)
local HitDetection = require(script.Parent.HitDetection)
local ProjectileService = require(script.Parent.ProjectileService)
local SkillInterpreter = require(script.Parent.SkillInterpreter)
local SkillStore = require(script.Parent.SkillStore)

local SkillService = {}

local SLOT_COUNT = SkillValidator.LIMITS.slots
local ACTIVATION_GAP = 0.35
local skills: { [Player]: { [number]: any } } = {}
local cooldowns: { [Player]: { [number]: number } } = {}
local runners: { [Player]: number } = {}
local lastActivate: { [Player]: number } = {}
local lastTest: { [Player]: number } = {}
local debugOn: { [Player]: boolean } = {}

local function color3(name: string?): Color3
	local rgb = BlockTypes.colorRGB(name)
	return Color3.new(rgb[1], rgb[2], rgb[3])
end

-- ── 슬롯 관리 ────────────────────────────────────────────────
local function ensureSlots(player: Player): { [number]: any }
	local slots = skills[player]
	if not slots then
		slots = {}
		for slot = 1, SLOT_COUNT do
			slots[slot] = SkillValidator.emptySkill(slot)
		end
		skills[player] = slots
	end
	return slots
end

local function ensureCooldowns(player: Player): { [number]: number }
	local table_ = cooldowns[player]
	if not table_ then
		table_ = {}
		cooldowns[player] = table_
	end
	return table_
end

local function serializeSlots(player: Player): { [number]: any }
	local slots = ensureSlots(player)
	local payload = {}
	for slot = 1, SLOT_COUNT do
		local skill = slots[slot]
		payload[slot] = {
			title = skill.title,
			cooldown = skill.cooldown,
			blocks = skill.blocks,
		}
	end
	return payload
end

-- 저장된(비어 있는 기본) 슬롯을 클라이언트에 보낸다.
local function sendSlots(player: Player)
	local slots = ensureSlots(player)
	local payload = {}
	for slot = 1, SLOT_COUNT do
		local skill = slots[slot]
		payload[slot] = {
			title = skill.title,
			cooldown = skill.cooldown,
			blocks = skill.blocks,
		}
	end
	Remotes.get(Remotes.EVENTS.SkillData):FireClient(player, payload)
end

function SkillService.getSkill(player: Player, slot: number)
	local slots = ensureSlots(player)
	return slots[slot]
end

function SkillService.canActivate(player: Player, slot: number): (boolean, string?)
	local character = player.Character
	if not character or not CharacterState.isAlive(character) then
		return false, "캐릭터가 없습니다."
	end
	if CharacterState.isBusy(character) then
		return false, "지금은 스킬을 쓸 수 없습니다."
	end
	local now = os.clock()
	if now < (lastActivate[player] or 0) then
		return false, "너무 빠릅니다."
	end
	local readyAt = ensureCooldowns(player)[slot] or 0
	if now < readyAt then
		return false, "쿨다운 중입니다."
	end
	local skill = SkillService.getSkill(player, slot)
	if not skill or #skill.blocks == 0 then
		return false, "빈 슬롯입니다. B 키로 블록을 쌓으세요."
	end
	return true
end

function SkillService.cooldownRemaining(player: Player, slot: number): number
	local readyAt = (cooldowns[player] or {})[slot] or 0
	return math.max(0, readyAt - os.clock())
end

-- ── 블록 실행 ────────────────────────────────────────────────
local function moveDirection(character: Model, name: string): Vector3
	local root = CharacterState.getRoot(character)
	if not root then
		return Vector3.new(0, 0, -1)
	end
	if name == "forward" then
		return root.CFrame.LookVector
	elseif name == "back" then
		return -root.CFrame.LookVector
	elseif name == "left" then
		return -root.CFrame.RightVector
	elseif name == "right" then
		return root.CFrame.RightVector
	elseif name == "up" then
		return Vector3.new(0, 1, 0)
	elseif name == "down" then
		return Vector3.new(0, -1, 0)
	end
	return root.CFrame.LookVector
end

local function effectPosition(character: Model, params: any): Vector3
	local root = CharacterState.getRoot(character)
	local base = root and root.Position or Vector3.zero
	local offsetForward = tonumber(params.offsetForward) or 0
	if params.position == "front" then
		if root then
			return (root.CFrame * CFrame.new(0, 1.6, -offsetForward)).Position
		end
		return base + Vector3.new(0, 1.6, -offsetForward)
	elseif params.position == "up" then
		return base + Vector3.new(0, 7, 0)
	elseif params.position == "grabbed" then
		local grabbed = GrabService.getGrabbed(character)
		local grabbedRoot = CharacterState.getRoot(grabbed)
		if grabbedRoot then
			return grabbedRoot.Position + Vector3.new(0, 1.4, 0)
		end
		return base + Vector3.new(0, 1.6, -offsetForward)
	end
	return base + Vector3.new(0, 1.6, 0)
end

local function applyImpulse(character: Model, direction: Vector3, power: number, duration: number, ghost: boolean)
	local root = CharacterState.getRoot(character)
	if not root then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "SkillMove"
	attachment.Parent = root
	local linear = Instance.new("LinearVelocity")
	linear.Attachment0 = attachment
	linear.MaxForce = math.huge
	linear.VectorVelocity = direction.Unit * power
	linear.Parent = root
	if ghost then
		EffectBus.dashTrail(character, direction.Unit)
	end
	task.delay(duration, function()
		if linear.Parent then
			linear:Destroy()
		end
		if attachment.Parent then
			attachment:Destroy()
		end
	end)
end

local function shakeTargets(env: any, target: string, attackerPlayer: Player?, intensity: number, duration: number)
	local victims = env.lastVictims or {}
	local hitVictim = false
	if target == "victim" or target == "both" then
		for _, model in victims do
			local victimPlayer = Players:GetPlayerFromCharacter(model)
			if victimPlayer then
				hitVictim = true
				EffectBus.shake(victimPlayer, intensity, duration)
			end
		end
	end
	if target == "attacker" or target == "both" or (target == "victim" and not hitVictim) then
		if attackerPlayer then
			EffectBus.shake(attackerPlayer, target == "both" and intensity * 0.8 or intensity, duration)
		end
	end
end

local function hitstopTargets(env: any, target: string, attackerPlayer: Player?, duration: number, strength: number)
	local victims = env.lastVictims or {}
	if target == "victim" or target == "both" then
		for _, model in victims do
			local victimPlayer = Players:GetPlayerFromCharacter(model)
			if victimPlayer then
				EffectBus.hitstop(victimPlayer, duration, strength)
			end
		end
	end
	if target == "attacker" or target == "both" then
		if attackerPlayer then
			EffectBus.hitstop(attackerPlayer, duration, strength)
		end
	end
end

local function executeBlock(player: Player, character: Model, block: any, env: any): (boolean, string?)
	local params = block.params or {}

	if block.id == "Pose" then
		local pose = PosePresets.forBlock(params)
		local transition = tonumber(params.transition) or 0.12
		local hold = tonumber(params.hold) or 0
		EffectBus.pose(character, pose, transition, hold, params.holdPose ~= false)
		task.wait(transition)
		if hold > 0 then
			task.wait(hold)
		end
		return true

	elseif block.id == "Move" then
		local direction = moveDirection(character, params.direction or "forward")
		local power = math.clamp(tonumber(params.power) or 70, 10, 220)
		local duration = math.clamp(tonumber(params.duration) or 0.16, 0.05, 1)
		applyImpulse(character, direction, power, duration, params.ghost == true)
		local poseName = "dash"
		if params.direction == "up" or params.direction == "down" then
			poseName = "air"
		end
		EffectBus.pose(character, PosePresets.forName(poseName), 0.1, 0, false)
		task.wait(duration)
		return true

	elseif block.id == "Hitbox" then
		local size = Vector3.new(tonumber(params.sizeX) or 5, tonumber(params.sizeY) or 5, tonumber(params.sizeZ) or 5)
		local offsetForward = tonumber(params.offsetForward) or 0
		local offsetUp = tonumber(params.offsetUp) or 0
		local cframe
		local grabbed = GrabService.getGrabbed(character)
		if params.anchor == "grabbed" and grabbed then
			local grabbedRoot = CharacterState.getRoot(grabbed)
			if grabbedRoot then
				cframe = grabbedRoot.CFrame * CFrame.new(0, offsetUp, -offsetForward)
			end
		end
		if not cframe then
			cframe = HitDetection.frontCFrame(character, offsetForward, offsetUp)
		end
		if debugOn[player] then
			EffectBus.debugHitbox(player, cframe, size)
		end
		local hitModels, results = HitDetection.applyBox(player, character, cframe, size, params)
		env.lastVictims = hitModels
		env.lastResults = results
		return true

	elseif block.id == "Grab" then
		local grabbed = GrabService.tryGrab(player, character, params)
		env.lastVictims = grabbed and { grabbed } or {}
		return true

	elseif block.id == "ReleaseGrab" then
		GrabService.throw(player, character, tonumber(params.throwSpeed) or 0, tonumber(params.throwLaunch) or 0, tonumber(params.damage) or 0)
		return true

	elseif block.id == "Projectile" then
		ProjectileService.fire(player, character, params)
		return true

	elseif block.id == "VFX" then
		local position = effectPosition(character, params)
		local forward = CharacterState.getRoot(character)
		EffectBus.vfx(
			params.kind or "explosion",
			position,
			color3(params.color),
			math.clamp(tonumber(params.size) or 4, 0.5, 24),
			math.clamp(tonumber(params.lifetime) or 0.7, 0.1, 4),
			forward and forward.CFrame.LookVector or nil
		)
		return true

	elseif block.id == "CameraShake" then
		shakeTargets(env, params.target or "victim", player, tonumber(params.intensity) or 1, tonumber(params.duration) or 0.25)
		return true

	elseif block.id == "Hitstop" then
		hitstopTargets(env, params.target or "both", player, tonumber(params.duration) or 0.06, tonumber(params.strength) or 1)
		return true
	end

	return false, string.format("처리할 수 없는 블록: %s", tostring(block.id))
end

-- ── 실행기 ───────────────────────────────────────────────────
local function runSkill(player: Player, skill: any, isTest: boolean)
	local character = player.Character
	if not character or not CharacterState.isAlive(character) then
		return
	end

	local token = (runners[player] or 0) + 1
	runners[player] = token

	local state = CharacterState.get(character)
	state.acting = true
	if CharacterState.isGuarding(character) then
		CharacterState.setGuard(character, false)
	end

	local env = { lastVictims = {}, lastResults = {} }
	env.cancelled = function()
		return runners[player] ~= token
			or not character.Parent
			or not CharacterState.isAlive(character)
	end
	env.mark = function(index: number, block: any)
		if debugOn[player] then
			EffectBus.debugBlock(player, index, block and block.id or nil)
		end
	end
	env.wait = function(seconds: number)
		task.wait(seconds)
	end
	env.run = function(block: any, index: number): (boolean, string?)
		local success, blockOk, blockMessage = pcall(executeBlock, player, character, block, env)
		if not success then
			warn(string.format("[K3] 스킬 '%s' %d번 블록 오류: %s", tostring(skill.title), index, tostring(blockOk)))
			return false, "블록 실행 오류"
		end
		return blockOk, blockMessage
	end

	if debugOn[player] then
		EffectBus.debugInfo(player, {
			title = skill.title,
			blocks = #skill.blocks,
			duration = skill.duration or 0,
			steps = skill.steps or 0,
			test = isTest,
		})
	end

	task.spawn(function()
		local ok, message = SkillInterpreter.run(skill.blocks, env, SkillValidator.LIMITS)
		if not ok and message and message ~= "취소됨" then
			if debugOn[player] then
				EffectBus.debugInfo(player, { error = message })
			end
		end
		if runners[player] == token then
			runners[player] = nil
			state.acting = false
			if character.Parent and CharacterState.isAlive(character) then
				if not CharacterState.isBusy(character) then
					EffectBus.pose(character, PosePresets.forName("rest"), 0.2, 0, false)
				end
			end
			if debugOn[player] then
				EffectBus.debugBlock(player, 0, "종료")
			end
		end
	end)
end

-- ── 리모트 ───────────────────────────────────────────────────
local function onActivate(player: Player, slot: any)
	slot = tonumber(slot)
	if not slot or slot < 1 or slot > SLOT_COUNT then
		return
	end
	local ok, reason = SkillService.canActivate(player, slot)
	if not ok then
		if reason then
			EffectBus.debugInfo(player, { error = reason })
		end
		return
	end
	local skill = SkillService.getSkill(player, slot)
	lastActivate[player] = os.clock() + ACTIVATION_GAP
	ensureCooldowns(player)[slot] = os.clock() + (skill.cooldown or 6)
	runSkill(player, skill, false)
end

local function onTest(player: Player, rawSkill: any)
	local now = os.clock()
	if now < (lastTest[player] or 0) then
		return
	end
	lastTest[player] = now + 0.8
	local ok, cleaned, errors = SkillValidator.validate(rawSkill)
	if not ok then
		EffectBus.debugInfo(player, { error = errors[1] or "스킬이 올바르지 않습니다." })
		return
	end
	runSkill(player, cleaned, true)
end

local function onSave(player: Player, slot: any, rawSkill: any)
	slot = tonumber(slot)
	if not slot or slot < 1 or slot > SLOT_COUNT then
		return
	end
	local ok, cleaned, errors = SkillValidator.validate(rawSkill)
	if not ok then
		EffectBus.debugInfo(player, { error = errors[1] or "저장할 수 없는 스킬입니다." })
		return
	end
	ensureSlots(player)[slot] = cleaned
	SkillStore.save(player, serializeSlots(player))
	EffectBus.debugInfo(player, { saved = slot, title = cleaned.title })
end

local function onDebugToggle(player: Player, enabled: any)
	debugOn[player] = enabled == true
	EffectBus.debugInfo(player, { debug = debugOn[player] })
end

function SkillService.init()
	Remotes.get(Remotes.EVENTS.SkillActivate).OnServerEvent:Connect(onActivate)
	Remotes.get(Remotes.EVENTS.SkillTest).OnServerEvent:Connect(onTest)
	Remotes.get(Remotes.EVENTS.SkillSave).OnServerEvent:Connect(onSave)
	Remotes.get(Remotes.EVENTS.SkillDebugToggle).OnServerEvent:Connect(onDebugToggle)

	Players.PlayerAdded:Connect(function(player)
		for slot = 1, SLOT_COUNT do
			ensureSlots(player)[slot] = SkillValidator.emptySkill(slot)
		end
		task.spawn(function()
			local stored = SkillStore.load(player)
			if stored then
				for slot = 1, SLOT_COUNT do
					local raw = stored[tostring(slot)] or stored[slot]
					if raw then
						local ok, cleaned = SkillValidator.validate(raw)
						if ok then
							ensureSlots(player)[slot] = cleaned
						end
					end
				end
			end
			if player.Parent then
				sendSlots(player)
			end
		end)
	end)

	Players.PlayerRemoving:Connect(function(player)
		skills[player] = nil
		cooldowns[player] = nil
		runners[player] = nil
		lastActivate[player] = nil
		lastTest[player] = nil
		debugOn[player] = nil
	end)

	-- 이미 접속해 있는 플레이어 (스크립트 재시작 대비)
	for _, player in Players:GetPlayers() do
		for slot = 1, SLOT_COUNT do
			ensureSlots(player)[slot] = SkillValidator.emptySkill(slot)
		end
		sendSlots(player)
	end
end

return SkillService
