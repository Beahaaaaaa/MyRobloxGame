--!nonstrict
--[[
	클라이언트 스킬 상태

	1~4 슬롯의 블록 목록을 들고 있고, 바뀔 때마다 에디터 UI 에 알린다.
	저장은 0.7초 디바운스로 서버에 보내고(SkillSave), 발동은 슬롯 번호만 보낸다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BlockTypes = require(Shared.BlockTypes)
local Remotes = require(Shared.Remotes)
local SkillTemplates = require(Shared.SkillTemplates)
local SkillValidator = require(Shared.SkillValidator)

local SkillState = {}

local slots: { [number]: any } = {}
local currentSlot = 1
local listeners: { (string, number) -> () } = {}
local uidCounter = 0
local saveTokens: { [number]: number } = {}
local cooldownUntil: { [number]: number } = {}

local SLOT_COUNT = SkillValidator.LIMITS.slots

local function nextUid(): string
	uidCounter += 1
	return string.format("b%d_%d", os.time() % 100000, uidCounter)
end

local function normalizeBlocks(blocks: { any }?): { any }
	local result = {}
	for _, block in blocks or {} do
		table.insert(result, {
			uid = block.uid or nextUid(),
			id = block.id,
			params = block.params or BlockTypes.defaultParams(block.id),
		})
	end
	return result
end

local function notify(kind: string)
	for _, listener in listeners do
		task.spawn(listener, kind, currentSlot)
	end
end

function SkillState.connect(listener: (string, number) -> ())
	table.insert(listeners, listener)
	return function()
		for index, entry in listeners do
			if entry == listener then
				table.remove(listeners, index)
				break
			end
		end
	end
end

function SkillState.start()
	for slot = 1, SLOT_COUNT do
		slots[slot] = SkillValidator.emptySkill(slot)
		slots[slot].blocks = {}
	end
	Remotes.get(Remotes.EVENTS.SkillData).OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" then
			return
		end
		for slot = 1, SLOT_COUNT do
			local data = payload[slot]
			if type(data) == "table" then
				slots[slot] = {
					title = data.title or string.format("스킬 %d", slot),
					cooldown = data.cooldown or 6,
					blocks = normalizeBlocks(data.blocks),
				}
			end
		end
		notify("structure")
	end)
end

-- ── 조회 ─────────────────────────────────────────────────────
function SkillState.slotCount(): number
	return SLOT_COUNT
end

function SkillState.currentSlot(): number
	return currentSlot
end

function SkillState.setCurrentSlot(slot: number)
	if slot < 1 or slot > SLOT_COUNT then
		return
	end
	currentSlot = slot
	notify("slot")
end

function SkillState.get(slot: number?)
	return slots[slot or currentSlot]
end

function SkillState.getBlock(index: number)
	local skill = slots[currentSlot]
	return skill and skill.blocks[index] or nil
end

function SkillState.cooldownRemaining(slot: number): number
	return math.max(0, (cooldownUntil[slot] or 0) - os.clock())
end

-- ── 편집 ─────────────────────────────────────────────────────
local function scheduleSave(slot: number)
	saveTokens[slot] = (saveTokens[slot] or 0) + 1
	local token = saveTokens[slot]
	task.delay(0.7, function()
		if saveTokens[slot] ~= token then
			return
		end
		local skill = slots[slot]
		local ok, cleaned = SkillValidator.validate(skill)
		if ok then
			Remotes.get(Remotes.EVENTS.SkillSave):FireServer(slot, {
				title = cleaned.title,
				cooldown = cleaned.cooldown,
				blocks = cleaned.blocks,
			})
		end
	end)
end

function SkillState.addBlock(id: string)
	local skill = slots[currentSlot]
	if not skill then
		return
	end
	if #skill.blocks >= SkillValidator.LIMITS.maxBlocks then
		return
	end
	table.insert(skill.blocks, {
		uid = nextUid(),
		id = id,
		params = BlockTypes.defaultParams(id),
	})
	notify("structure")
	scheduleSave(currentSlot)
end

function SkillState.removeBlock(index: number)
	local skill = slots[currentSlot]
	if not skill or not skill.blocks[index] then
		return
	end
	table.remove(skill.blocks, index)
	notify("structure")
	scheduleSave(currentSlot)
end

function SkillState.moveBlock(index: number, delta: number)
	local skill = slots[currentSlot]
	if not skill then
		return
	end
	local target = index + delta
	if target < 1 or target > #skill.blocks then
		return
	end
	skill.blocks[index], skill.blocks[target] = skill.blocks[target], skill.blocks[index]
	notify("structure")
	scheduleSave(currentSlot)
end

function SkillState.setParam(index: number, key: string, value: any, rebuild: boolean?)
	local block = SkillState.getBlock(index)
	if not block then
		return
	end
	block.params[key] = value
	notify(rebuild and "params-rebuild" or "params")
	scheduleSave(currentSlot)
end

function SkillState.setTitle(text: string)
	local skill = slots[currentSlot]
	if not skill then
		return
	end
	skill.title = text
	notify("meta")
	scheduleSave(currentSlot)
end

function SkillState.setCooldown(value: number)
	local skill = slots[currentSlot]
	if not skill then
		return
	end
	skill.cooldown = math.clamp(value, SkillValidator.LIMITS.minCooldown, SkillValidator.LIMITS.maxCooldown)
	notify("meta")
	scheduleSave(currentSlot)
end

function SkillState.clearBlocks()
	local skill = slots[currentSlot]
	if not skill then
		return
	end
	skill.blocks = {}
	notify("structure")
	scheduleSave(currentSlot)
end

function SkillState.loadSample(key: string)
	local sample = SkillTemplates.buildSample(key)
	if not sample then
		return
	end
	local skill = slots[currentSlot]
	if not skill then
		return
	end
	skill.title = sample.title
	skill.cooldown = sample.cooldown
	skill.blocks = normalizeBlocks(sample.blocks)
	notify("structure")
	scheduleSave(currentSlot)
end

function SkillState.validateCurrent()
	return SkillValidator.validate(slots[currentSlot])
end

-- ── 발동/테스트 ──────────────────────────────────────────────
function SkillState.activate(slot: number)
	local skill = slots[slot]
	if not skill or #skill.blocks == 0 then
		return false, "빈 슬롯입니다."
	end
	if SkillState.cooldownRemaining(slot) > 0 then
		return false, "쿨다운 중입니다."
	end
	cooldownUntil[slot] = os.clock() + (skill.cooldown or 6)
	Remotes.get(Remotes.EVENTS.SkillActivate):FireServer(slot)
	return true
end

function SkillState.testFire()
	local skill = slots[currentSlot]
	if not skill then
		return
	end
	Remotes.get(Remotes.EVENTS.SkillTest):FireServer({
		title = skill.title,
		cooldown = skill.cooldown,
		blocks = skill.blocks,
	})
end

function SkillState.setDebugWatch(enabled: boolean)
	Remotes.get(Remotes.EVENTS.SkillDebugToggle):FireServer(enabled == true)
end

return SkillState
