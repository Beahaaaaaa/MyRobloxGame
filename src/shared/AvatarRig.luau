--!nonstrict
--[[
	🦖 R6 아바타 리그 규약 — 순수 Luau (Roblox 없이 테스트 가능)

	Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R6) 가 만드는
	캐릭터는 표준 R6 와 같은 파트/Motor6D 이름을 쓴다.

	  HumanoidRootPart.RootJoint        ·  Torso.Neck
	  Torso."Left Shoulder"  / "Right Shoulder"
	  Torso."Left Hip"       / "Right Hip"

	이 모듈은 그 이름을 ProceduralAnimator / PoseLibrary 가 쓰는 키
	(root · neck · larm · rarm · lleg · rleg)로 바꾸는 표만 관리한다.
	이름에 공백이 있든 없든("Left Shoulder" / "LeftShoulder"), 대소문자가 달라도 같은 키로 묶는다.
]]

local AvatarRig = {}

-- 순서는 PoseLibrary.JOINTS 와 같다 (root → neck → 팔 → 다리)
AvatarRig.JOINTS = {
	{ name = "RootJoint", key = "root", part0 = "HumanoidRootPart", part1 = "Torso" },
	{ name = "Neck", key = "neck", part0 = "Torso", part1 = "Head" },
	{ name = "Left Shoulder", key = "larm", part0 = "Torso", part1 = "Left Arm" },
	{ name = "Right Shoulder", key = "rarm", part0 = "Torso", part1 = "Right Arm" },
	{ name = "Left Hip", key = "lleg", part0 = "Torso", part1 = "Left Leg" },
	{ name = "Right Hip", key = "rleg", part0 = "Torso", part1 = "Right Leg" },
}

AvatarRig.KEYS = { "root", "neck", "larm", "rarm", "lleg", "rleg" }

-- R6 표준 파트 이름 (아바타 모델에 이 중 Torso / HumanoidRootPart 가 꼭 있어야 한다)
AvatarRig.PARTS = {
	"HumanoidRootPart",
	"Torso",
	"Head",
	"Left Arm",
	"Right Arm",
	"Left Leg",
	"Right Leg",
}

-- R6 표준 관절 기준점 (스터드). 참고/검증용 — 실제 값은 모델의 Motor6D 에서 그대로 읽는다.
AvatarRig.STANDARD = {
	root = { c0 = { 0, 0, 0 }, c1 = { 0, 0, 0 } },
	neck = { c0 = { 0, 1, 0 }, c1 = { 0, -0.5, 0 } },
	larm = { c0 = { -1, 0.5, 0 }, c1 = { 0.5, 0.5, 0 } },
	rarm = { c0 = { 1, 0.5, 0 }, c1 = { -0.5, 0.5, 0 } },
	lleg = { c0 = { -0.5, -1, 0 }, c1 = { 0, 1, 0 } },
	rleg = { c0 = { 0.5, -1, 0 }, c1 = { 0, 1, 0 } },
}

local KEY_ALIASES = {
	rootjoint = "root",
	root = "root",
	neck = "neck",
	leftshoulder = "larm",
	leftarm = "larm",
	rightshoulder = "rarm",
	rightarm = "rarm",
	lefthip = "lleg",
	leftleg = "lleg",
	righthip = "rleg",
	rightleg = "rleg",
}

local function normalize(name: string): string
	return string.lower((string.gsub(name, "%s+", "")))
end

-- "Left Shoulder" · "LeftShoulder" · "left shoulder" → "larm" / nil
function AvatarRig.keyFor(name: string?): string?
	if type(name) ~= "string" or name == "" then
		return nil
	end
	return KEY_ALIASES[normalize(name)]
end

-- 키 → 표준 관절 정의
function AvatarRig.defFor(key: string): any?
	for _, def in AvatarRig.JOINTS do
		if def.key == key then
			return def
		end
	end
	return nil
end

-- 찾은 키 목록에서 빠진 키를 돌려준다 (디버그용)
function AvatarRig.missing(found: { [string]: any }): { string }
	local out = {}
	for _, key in AvatarRig.KEYS do
		if not found[key] then
			table.insert(out, key)
		end
	end
	return out
end

return AvatarRig
