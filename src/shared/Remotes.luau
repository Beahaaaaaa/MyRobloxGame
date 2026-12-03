local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConfig = require(script.Parent.CombatConfig)

local Remotes = {}

local function ensureChild(parent, className, name)
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing
	end

	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = parent
	return instance
end

if RunService:IsServer() then
	local folder = ensureChild(ReplicatedStorage, "Folder", CombatConfig.REMOTE_FOLDER)
	Remotes.Folder = folder
	Remotes.Attack = ensureChild(folder, "RemoteEvent", CombatConfig.ATTACK_EVENT)
	Remotes.HitFeedback = ensureChild(folder, "RemoteEvent", CombatConfig.HIT_FEEDBACK_EVENT)
else
	local folder = ReplicatedStorage:WaitForChild(CombatConfig.REMOTE_FOLDER)
	Remotes.Folder = folder
	Remotes.Attack = folder:WaitForChild(CombatConfig.ATTACK_EVENT)
	Remotes.HitFeedback = folder:WaitForChild(CombatConfig.HIT_FEEDBACK_EVENT)
end

return Remotes
