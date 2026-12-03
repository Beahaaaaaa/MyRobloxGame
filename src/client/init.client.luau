--!nonstrict
--[[
	클라이언트 시작점

	SkillState(슬롯 데이터) → ProceduralAnimator(자세) → VfxRenderer(이펙트)
	→ CameraController(흔들림) → Hud(체력/스킬) → BlockEditor(블록 코딩) → InputController(입력)
]]

local Players = game:GetService("Players")

local BlockEditor = require(script.BlockEditor)
local CameraController = require(script.CameraController)
local Hud = require(script.Hud)
local InputController = require(script.InputController)
local ProceduralAnimator = require(script.ProceduralAnimator)
local SkillState = require(script.SkillState)
local VfxRenderer = require(script.VfxRenderer)

SkillState.start()
ProceduralAnimator.start()
VfxRenderer.start()
CameraController.start()

local hud = Hud.new({
	onActivateSlot = function(slot: number)
		InputController.activateSlot(slot)
	end,
	onDash = function()
		InputController.dash()
	end,
	onGuardToggle = function()
		InputController.toggleGuard()
	end,
	onToggleEditor = function()
		InputController.toggleEditor()
	end,
})

local editor = BlockEditor.new(SkillState, ProceduralAnimator, hud)

InputController.start({
	editor = editor,
	hud = hud,
	skillState = SkillState,
	animator = ProceduralAnimator,
})

-- 슬롯/이름/쿨다운이 바뀌면 HUD 갱신
SkillState.connect(function()
	hud:refreshSlots(SkillState)
end)
hud:refreshSlots(SkillState)

-- 스킬 쿨다운 표시 갱신
task.spawn(function()
	while true do
		task.wait(0.1)
		hud:updateCooldowns(SkillState)
	end
end)

print("[K3] 클라이언트 준비 완료 — B 키로 블록 코딩 에디터")
