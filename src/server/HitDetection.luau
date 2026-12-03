--!nonstrict
--[[
	히트박스 판정 (서버 권한)

	상자(GetPartBoundsInBox) 안의 캐릭터를 모아 데미지를 적용한다.
	M1 평타, 스킬 히트박스 블록 모두 이 모듈을 쓴다.
]]

local Workspace = game:GetService("Workspace")

local CharacterState = require(script.Parent.CharacterState)
local EffectBus = require(script.Parent.EffectBus)

local HitDetection = {}

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude
overlapParams.MaxParts = 60

local function ignoreList(attackerCharacter: Model?, extra: { Instance }?): { Instance }
	local list: { Instance } = {}
	if attackerCharacter then
		table.insert(list, attackerCharacter)
	end
	for _, instance in extra or {} do
		table.insert(list, instance)
	end
	local effects = Workspace:FindFirstChild("K3Effects")
	if effects then
		table.insert(list, effects)
	end
	local projectiles = Workspace:FindFirstChild("K3Projectiles")
	if projectiles then
		table.insert(list, projectiles)
	end
	return list
end

-- 상자 안의 살아 있는 캐릭터 모델 (거리 순, 중복 제거)
function HitDetection.getCharacters(cframe: CFrame, size: Vector3, attackerCharacter: Model?, extraIgnore: { Instance }?): { Model }
	overlapParams.FilterDescendantsInstances = ignoreList(attackerCharacter, extraIgnore)
	local parts = Workspace:GetPartBoundsInBox(cframe, size, overlapParams)
	local found: { Model } = {}
	local seen: { [Model]: boolean } = {}
	for _, part in parts do
		local model = part:FindFirstAncestorOfClass("Model")
		if model and not seen[model] then
			local humanoid = CharacterState.getHumanoid(model)
			if humanoid and humanoid.Health > 0 and model ~= attackerCharacter then
				seen[model] = true
				table.insert(found, model)
			end
		end
	end
	table.sort(found, function(a, b)
		local rootA = CharacterState.getRoot(a)
		local rootB = CharacterState.getRoot(b)
		local distanceA = rootA and (rootA.Position - cframe.Position).Magnitude or math.huge
		local distanceB = rootB and (rootB.Position - cframe.Position).Magnitude or math.huge
		return distanceA < distanceB
	end)
	return found
end

-- 캐릭터 앞 기준 상자 위치
function HitDetection.frontCFrame(character: Model, offsetForward: number?, offsetUp: number?): CFrame
	local root = CharacterState.getRoot(character)
	if not root then
		return CFrame.new(0, 0, 0)
	end
	local forward = offsetForward or 3
	local up = offsetUp or 0
	return root.CFrame * CFrame.new(0, 1.2 + up, -forward)
end

-- 상자 판정 + 데미지 적용
-- params: Hitbox 블록의 파라미터 표 (damage, knockback, launch, stun, guardBreak, maxTargets ...)
function HitDetection.applyBox(attackerPlayer: Player?, attackerCharacter: Model, cframe: CFrame, size: Vector3, params: any): ({ Model }, { any })
	local maxTargets = math.clamp(tonumber(params.maxTargets) or 3, 1, 10)
	local characters = HitDetection.getCharacters(cframe, size, attackerCharacter)
	local results = {}
	local hitModels = {}
	local directionBase = cframe.Position

	for index, target in characters do
		if index > maxTargets then
			break
		end
		local root = CharacterState.getRoot(target)
		local direction = root and (root.Position - directionBase) or Vector3.new(0, 0, -1)
		local result = CharacterState.applyHit(target, tonumber(params.damage) or 0, attackerCharacter, attackerPlayer, {
			knockback = tonumber(params.knockback) or 0,
			launch = tonumber(params.launch) or 0,
			stun = tonumber(params.stun) or 0,
			guardBreak = params.guardBreak == true,
			direction = direction,
			style = "damage",
		})
		if result.hit then
			table.insert(results, result)
			table.insert(hitModels, target)
		end
	end

	-- 첫 타격 지점에 타격 스파크
	local first = results[1]
	if first and first.amount and first.amount > 0 then
		EffectBus.vfx("spark", (first.position or cframe.Position) + Vector3.new(0, 1.5, 0), Color3.fromRGB(255, 225, 160), 2.2, 0.25)
	end

	return hitModels, results
end

return HitDetection
