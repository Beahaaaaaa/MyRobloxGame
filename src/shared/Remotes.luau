--!nonstrict
--[[
	RemoteEvent 목록과 접근 도우미.

	서버는 Remotes.setup() 을 한 번 호출해 폴더/이벤트를 만들고,
	클라이언트는 Remotes.get("이름") 으로 서버가 만들 때까지 기다린다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

Remotes.FOLDER_NAME = "Remotes"

Remotes.EVENTS = {
	CombatAttack = "CombatAttack", -- C→S : M1 클릭
	DashRequest = "DashRequest", -- C→S : Q 대쉬 (방향)
	GuardState = "GuardState", -- C→S : F 가드 시작/종료
	SkillActivate = "SkillActivate", -- C→S : 슬롯 1~4 발동
	SkillTest = "SkillTest", -- C→S : 에디터의 "테스트 발동"
	SkillSave = "SkillSave", -- C→S : 슬롯 저장
	SkillDebugToggle = "SkillDebugToggle", -- C→S : 디버그(지켜보기) 켜기/끄기
	SkillData = "SkillData", -- S→C : 접속 시 저장된 슬롯
	SkillDebug = "SkillDebug", -- S→C : 실행 중 블록 번호 · 히트박스 시각화
	Effect = "Effect", -- S→C : VFX · 화면 흔들림 · 히트스톱 · 데미지 숫자
	PoseEvent = "PoseEvent", -- S→C : 프로시저럴 자세
	StateEvent = "StateEvent", -- S→C : 피격/스턴/그랍 상태 (HUD)
}

local cache: { [string]: RemoteEvent } = {}

local function ensureFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild(Remotes.FOLDER_NAME)
	if folder and folder:IsA("Folder") then
		return folder
	end
	if RunService:IsServer() then
		folder = Instance.new("Folder")
		folder.Name = Remotes.FOLDER_NAME
		folder.Parent = ReplicatedStorage
		return folder
	end
	return ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME, 30) :: Folder
end

-- 서버 전용: 모든 이벤트를 미리 만든다.
function Remotes.setup()
	assert(RunService:IsServer(), "Remotes.setup 은 서버에서만 호출한다")
	local folder = ensureFolder()
	for _, name in Remotes.EVENTS do
		if not folder:FindFirstChild(name) then
			local event = Instance.new("RemoteEvent")
			event.Name = name
			event.Parent = folder
		end
	end
end

function Remotes.get(name: string): RemoteEvent
	local cached = cache[name]
	if cached and cached.Parent then
		return cached
	end
	local folder = ensureFolder()
	local event = folder:FindFirstChild(name)
	if not event then
		if RunService:IsServer() then
			event = Instance.new("RemoteEvent")
			event.Name = name
			event.Parent = folder
		else
			event = folder:WaitForChild(name, 30)
		end
	end
	if not event or not event:IsA("RemoteEvent") then
		error(string.format("RemoteEvent '%s' 를 찾을 수 없습니다. 서버 스크립트가 실행 중인지 확인하세요.", name))
	end
	cache[name] = event
	return event
end

return Remotes
