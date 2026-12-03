--!nonstrict
--[[
	서버 → 클라이언트 연출 버스.

	전투 로직(서버)은 "무엇이 일어났는지"만 여기로 던지고,
	실제 화면 연출은 클라이언트의 VfxRenderer / ProceduralAnimator / CameraController 가 담당한다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local EffectBus = {}

local effectRemote = Remotes.get(Remotes.EVENTS.Effect)
local poseRemote = Remotes.get(Remotes.EVENTS.PoseEvent)
local stateRemote = Remotes.get(Remotes.EVENTS.StateEvent)
local debugRemote = Remotes.get(Remotes.EVENTS.SkillDebug)

local function send(payload: { [string]: any })
	effectRemote:FireAllClients(payload)
end

-- ── VFX ─────────────────────────────────────────────────────
function EffectBus.vfx(effect: string, position: Vector3, color: Color3, size: number, lifetime: number?, forward: Vector3?)
	send({
		kind = "vfx",
		effect = effect,
		position = position,
		color = color,
		size = size or 4,
		lifetime = lifetime or 0.7,
		forward = forward,
	})
end

function EffectBus.shake(player: Player?, intensity: number, duration: number)
	local payload = { kind = "shake", intensity = intensity or 1, duration = duration or 0.25 }
	if player then
		effectRemote:FireClient(player, payload)
	else
		send(payload)
	end
end

function EffectBus.hitstop(player: Player?, duration: number, strength: number)
	local payload = { kind = "hitstop", duration = duration or 0.06, strength = strength or 1 }
	if player then
		effectRemote:FireClient(player, payload)
	else
		send(payload)
	end
end

function EffectBus.damageNumber(position: Vector3, amount: number, style: string?)
	send({
		kind = "damage",
		position = position,
		amount = amount,
		style = style or "damage",
	})
end

function EffectBus.flash(player: Player, color: Color3, duration: number)
	effectRemote:FireClient(player, { kind = "flash", color = color, duration = duration or 0.25 })
end

function EffectBus.dashTrail(character: Model, direction: Vector3)
	send({ kind = "dash", character = character, direction = direction })
end

-- ── 프로시저럴 자세 ─────────────────────────────────────────
function EffectBus.pose(character: Model, pose: { [string]: any }, transition: number?, hold: number?, holdPose: boolean?)
	poseRemote:FireAllClients({
		character = character,
		pose = pose,
		transition = transition or 0.12,
		hold = hold or 0,
		holdPose = holdPose ~= false,
	})
end

-- ── 상태 (HUD / 조작 잠금) ───────────────────────────────────
function EffectBus.state(character: Model, state: string, duration: number?)
	stateRemote:FireAllClients({ character = character, state = state, duration = duration })
end

-- ── 디버그 (한 명에게만) ─────────────────────────────────────
function EffectBus.debugBlock(player: Player, index: number, blockId: string?)
	debugRemote:FireClient(player, { kind = "block", index = index, blockId = blockId })
end

function EffectBus.debugHitbox(player: Player, cframe: CFrame, size: Vector3, lifetime: number?)
	debugRemote:FireClient(player, { kind = "hitbox", cframe = cframe, size = size, lifetime = lifetime or 0.45 })
end

function EffectBus.debugInfo(player: Player, info: { [string]: any })
	info.kind = "info"
	debugRemote:FireClient(player, info)
end

return EffectBus
