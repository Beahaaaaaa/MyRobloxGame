--!nonstrict
--[[
	🦖 원격 이벤트 규약

	클라이언트가 이동/충돌을 전부 계산하므로 서버로 보내는 것은 결과뿐이다.
	  SubmitRun(distanceStuds, coins)  → 서버가 기록 갱신 후 RunResult 로 응답
	  RunResult({ best, coins, rank, personalBest, isRecord })
	  Leaderboard({ {name, distance, coins}, ... })  상위 10명
	  AvatarRequest()                  → 내 R6 아바타 템플릿 달라
	  Avatar(model, "user"|"fallback") → 복제해서 달릴 R6 모델 (실패 시 아예 오지 않음)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = {}

Remotes.FOLDER_NAME = "RunnerRemotes"
Remotes.EVENTS = {
	SubmitRun = "SubmitRun",
	RunResult = "RunResult",
	Leaderboard = "Leaderboard",
	-- 아바타: 클라이언트가 요청하면(AvatarRequest) 서버가 자기 R6 아바타 템플릿을 보내준다(Avatar)
	AvatarRequest = "AvatarRequest",
	Avatar = "Avatar",
}

function Remotes.serverFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild(Remotes.FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = Remotes.FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	for _, name in Remotes.EVENTS do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
	return folder
end

function Remotes.get(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME, 30)
	local remote = folder and folder:WaitForChild(name, 30)
	return remote :: RemoteEvent
end

return Remotes
