--!nonstrict
--[[
	프로시저럴 포즈 프리셋 — 순수 Luau

	관절 각도는 "캐릭터 기준" 각도(도)다.
		x = 앞뒤 기울기 (음수 = 앞으로 / 양수 = 뒤로)
		y = 비틀기
		z = 옆으로 벌리기
	R6(관절 6개) / R15(관절 14개) 모두에 같은 데이터를 쓰고,
	없는 관절(R6 의 팔꿈치 등)은 자동으로 무시된다.
]]

local PosePresets = {}

PosePresets.bones = {
	"waist",
	"neck",
	"rShoulder",
	"lShoulder",
	"rElbow",
	"lElbow",
	"rWrist",
	"lWrist",
	"rHip",
	"lHip",
	"rKnee",
	"lKnee",
	"rAnkle",
	"lAnkle",
}

PosePresets.presets = {
	rest = {},

	jab = {
		waist = { y = -16 },
		neck = { x = 2 },
		rShoulder = { x = -82, z = -4 },
		rElbow = { x = -6 },
		lShoulder = { x = -22 },
	},
	cross = {
		waist = { y = -28 },
		rShoulder = { x = -92, y = -18 },
		rElbow = { x = -4 },
		lShoulder = { x = -42, z = 8 },
	},
	hook = {
		waist = { y = -34 },
		rShoulder = { x = -70, z = 38 },
		rElbow = { x = -42 },
		lShoulder = { x = -46 },
	},
	uppercut = {
		waist = { x = -12, y = -18 },
		neck = { x = -10 },
		rShoulder = { x = -124, z = -14 },
		rElbow = { x = -32 },
		lShoulder = { x = -30 },
		rHip = { x = -8 },
		lHip = { x = 6 },
	},
	overhead = {
		waist = { x = -16 },
		neck = { x = -10 },
		rShoulder = { x = -172, z = -6 },
		lShoulder = { x = -172, z = 6 },
		rElbow = { x = -8 },
		lElbow = { x = -8 },
	},
	slash = {
		waist = { x = -6, y = 22 },
		rShoulder = { x = -58, y = 30, z = 62 },
		rElbow = { x = -38 },
		lShoulder = { x = -40, z = -20 },
	},
	kick = {
		waist = { x = 10, y = 12 },
		rHip = { x = -88 },
		rKnee = { x = 12 },
		lHip = { x = 8 },
		rShoulder = { x = 42, z = -20 },
		lShoulder = { x = -30, z = 24 },
	},
	charge = {
		waist = { x = 12 },
		neck = { x = 8 },
		rShoulder = { x = 26, z = 30 },
		lShoulder = { x = 26, z = -30 },
		rElbow = { x = -28 },
		lElbow = { x = -28 },
		rHip = { x = -8 },
		lHip = { x = -8 },
		rKnee = { x = 14 },
		lKnee = { x = 14 },
	},
	push = {
		waist = { x = -4 },
		rShoulder = { x = -88, z = -12 },
		lShoulder = { x = -88, z = 12 },
		rElbow = { x = -4 },
		lElbow = { x = -4 },
	},
	air = {
		waist = { x = 12 },
		rHip = { x = -58 },
		lHip = { x = -40 },
		rKnee = { x = 72 },
		lKnee = { x = 56 },
		rShoulder = { x = -44, z = -48 },
		lShoulder = { x = -44, z = 48 },
	},
	guard = {
		waist = { x = 6 },
		neck = { x = 6 },
		rShoulder = { x = -70, z = -44 },
		lShoulder = { x = -70, z = 44 },
		rElbow = { x = -58 },
		lElbow = { x = -58 },
	},
	win = {
		waist = { x = -6 },
		neck = { x = -8 },
		rShoulder = { x = -166, z = -18 },
		lShoulder = { x = -166, z = 18 },
	},
	hurt = {
		waist = { x = 20 },
		neck = { x = 16 },
		rShoulder = { x = 24, z = -34 },
		lShoulder = { x = 24, z = 34 },
		rHip = { x = 12 },
		lHip = { x = -12 },
	},
	stunned = {
		waist = { x = 14, y = 8 },
		neck = { x = 24 },
		rShoulder = { x = 34, z = -26 },
		lShoulder = { x = 34, z = 26 },
		rHip = { x = 8 },
		lHip = { x = -6 },
	},
	grabbed = {
		waist = { x = 12 },
		neck = { x = -12 },
		rShoulder = { x = 32, z = -52 },
		lShoulder = { x = 32, z = 52 },
		rHip = { x = 16 },
		lHip = { x = -16 },
	},
	dash = {
		waist = { x = -22 },
		neck = { x = -8 },
		rShoulder = { x = 46, z = -24 },
		lShoulder = { x = 46, z = 24 },
		rHip = { x = -18 },
		lHip = { x = 22 },
	},
}

-- 블록 파라미터 → 포즈 표
function PosePresets.forBlock(params: any)
	local params = params or {}
	if params.preset == "custom" then
		return {
			waist = { x = tonumber(params.torsoX) or 0, y = tonumber(params.torsoY) or 0 },
			neck = { x = tonumber(params.neckX) or 0 },
			rShoulder = { x = tonumber(params.rArmX) or 0, y = tonumber(params.rArmY) or 0, z = tonumber(params.rArmZ) or 0 },
			lShoulder = { x = tonumber(params.lArmX) or 0, y = tonumber(params.lArmY) or 0, z = tonumber(params.lArmZ) or 0 },
			rElbow = { x = math.min(0, tonumber(params.rArmX) or 0) * 0.35 },
			lElbow = { x = math.min(0, tonumber(params.lArmX) or 0) * 0.35 },
		}
	end
	return PosePresets.presets[params.preset] or PosePresets.presets.rest
end

function PosePresets.forName(name: string)
	return PosePresets.presets[name] or PosePresets.presets.rest
end

-- 포즈 두 개를 섞는다 (t = 0 → a, 1 → b). 스턴/피격 위에 살짝 얹을 때 사용.
function PosePresets.lerp(a: any, b: any, t: number)
	local result = {}
	local seen = {}
	for bone in a or {} do
		seen[bone] = true
	end
	for bone in b or {} do
		seen[bone] = true
	end
	for bone in seen do
		local from = (a and a[bone]) or {}
		local to = (b and b[bone]) or {}
		result[bone] = {
			x = (from.x or 0) + ((to.x or 0) - (from.x or 0)) * t,
			y = (from.y or 0) + ((to.y or 0) - (from.y or 0)) * t,
			z = (from.z or 0) + ((to.z or 0) - (from.z or 0)) * t,
		}
	end
	return result
end

return PosePresets
