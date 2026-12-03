--!nonstrict
--[[
	🦖 플레이어 R6 아바타 템플릿 (서버)

	각 플레이어가 접속하면 그 사람의 로블록스 아바타를 HumanoidDescription 으로 읽어
	"반드시 R6" 모델로 만들어 ReplicatedStorage.RunnerAvatars 아래에 둔다.
	(ReplicatedStorage 는 화면에 그려지지 않으므로 아바타가 두 개 겹칠 일이 없다.)

	  템플릿은 그대로 복제되는 원본일 뿐이고, 실제로 달리는 모델은 클라이언트가
	  복제해 자기 Workspace 에서 60fps 로 움직인다. 서버는 기록만 담당한다.

	 · UserId <= 0 (Studio 로컬 테스트) 이거나 아바타 조회가 실패하면 기본 R6 아바타로 대체한다.
	 · 모든 파트는 CanCollide=false · Massless=true, HumanoidRootPart 만 Anchored.
	 · Humanoid 는 상태머신/회전/이름표를 전부 꺼서 관절 애니메이션을 방해하지 않는다.
	 · LuaSourceContainer(Animate 등) 와 Animator 는 제거해 Motor6D C0 를 덮어쓰지 못하게 한다.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AvatarRig = require(ReplicatedStorage.Shared.AvatarRig)

local AvatarService = {}

AvatarService.FOLDER_NAME = "RunnerAvatars"
-- 한 플레이어에게 같은 아바타를 너무 자주 다시 보내지 않는다 (재요청 폭주 방지)
AvatarService.RESEND_COOLDOWN = 1

local templates: { [Player]: any } = {}
local requested: { [Player]: boolean } = {}
local lastSent: { [Player]: number } = {}
local avatarEvent: RemoteEvent? = nil
local requestEvent: RemoteEvent? = nil

local function templateFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild(AvatarService.FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = AvatarService.FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	return folder
end

-- 관절 애니메이션을 방해하는 것들을 정리하고 물리에서 빼낸다
local function sanitize(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") or descendant:IsA("Animator") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Anchored = false
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.Massless = true
		end
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.DisplayName = ""
		humanoid.AutoRotate = false
		humanoid.WalkSpeed = 0
		humanoid.UseJumpPower = true
		humanoid.JumpPower = 0
		humanoid.PlatformStand = true
		humanoid.EvaluateStateMachine = false
		humanoid.RequiresNeck = false
		humanoid.BreakJointsOnDeath = false
		humanoid.MaxHealth = 1e9
		humanoid.Health = 1e9
	end

	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
		root.Transparency = 1
		model.PrimaryPart = root
	end

	return model
end

local function descriptionFor(userId: number): (HumanoidDescription, string)
	local ok, description = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(userId)
	end)
	if ok and description then
		return description, "user"
	end
	return Instance.new("HumanoidDescription"), "fallback"
end

local function modelFrom(description: HumanoidDescription): Model?
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R6)
	end)
	if ok and model then
		return model
	end
	return nil
end

-- 내 아바타 → (실패하면) 기본 R6 아바타 → (그것도 실패하면) nil
local function build(player: Player): (Model?, string)
	local userId = math.max(1, player.UserId)

	local description, source = descriptionFor(userId)
	local model = modelFrom(description)

	if not model and source == "user" then
		source = "fallback"
		model = modelFrom(Instance.new("HumanoidDescription"))
	end

	if not model then
		return nil, "failed"
	end

	model.Name = string.format("Avatar_%s", tostring(player.UserId))
	return sanitize(model), source
end

local function send(player: Player)
	local template = templates[player]
	if type(template) ~= "table" or not template.model then
		return
	end
	if not template.model.Parent then
		return
	end
	if not avatarEvent then
		return
	end

	local now = os.clock()
	local previous = lastSent[player]
	if previous and now - previous < AvatarService.RESEND_COOLDOWN then
		return
	end
	lastSent[player] = now

	avatarEvent:FireClient(player, template.model, template.source)
end

local function prepare(player: Player)
	if templates[player] ~= nil then
		return
	end
	templates[player] = { building = true }

	local model, source
	local ok, builtModel, builtSource = pcall(build, player)
	if ok then
		model, source = builtModel, builtSource
	end

	if not player.Parent then
		if model then
			model:Destroy()
		end
		templates[player] = nil
		return
	end

	if not model then
		templates[player] = { failed = true }
		warn(string.format("[Avatar] %s(%d) 아바타 생성 실패 — 기본 공룡 리그로 달립니다", player.Name, player.UserId))
		return
	end

	model.Parent = templateFolder()
	templates[player] = { model = model, source = source }

	if requested[player] then
		send(player)
	end
end

function AvatarService.attach(folder: Folder)
	avatarEvent = folder:WaitForChild(Remotes.EVENTS.Avatar) :: RemoteEvent
	requestEvent = folder:WaitForChild(Remotes.EVENTS.AvatarRequest) :: RemoteEvent

	requestEvent.OnServerEvent:Connect(function(player)
		if not player:IsA("Player") then
			return
		end
		requested[player] = true
		send(player)
	end)

	local function register(player: Player)
		task.spawn(prepare, player)
	end

	for _, player in Players:GetPlayers() do
		register(player)
	end
	Players.PlayerAdded:Connect(register)

	Players.PlayerRemoving:Connect(function(player)
		local template = templates[player]
		if type(template) == "table" and template.model then
			template.model:Destroy()
		end
		templates[player] = nil
		requested[player] = nil
		lastSent[player] = nil
	end)
end

return AvatarService
