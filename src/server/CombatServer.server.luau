local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local lastAttackAt = {}

local function setupLeaderstats(player)
	if player:FindFirstChild("leaderstats") then
		return
	end

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"

	local hits = Instance.new("IntValue")
	hits.Name = "Hits"
	hits.Value = 0
	hits.Parent = leaderstats

	local kills = Instance.new("IntValue")
	kills.Name = "Kills"
	kills.Value = 0
	kills.Parent = leaderstats

	leaderstats.Parent = player
end

local function getAliveRoot(character)
	if not character then
		return nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")

	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	if not root or not root:IsA("BasePart") then
		return nil
	end

	return root
end

local function collectTargets(container, targets)
	for _, child in container:GetChildren() do
		if child:IsA("Model") then
			if child:FindFirstChildOfClass("Humanoid") then
				table.insert(targets, child)
			else
				collectTargets(child, targets)
			end
		elseif child:IsA("Folder") then
			collectTargets(child, targets)
		end
	end
end

local function findNearestTarget(attacker, origin)
	local attackerCharacter = attacker.Character
	local targets = {}
	collectTargets(Workspace, targets)

	local bestModel = nil
	local bestHumanoid = nil
	local bestDistance = CombatConfig.RANGE

	for _, model in targets do
		local isAttacker = model == attackerCharacter
			or (attackerCharacter ~= nil and model:IsDescendantOf(attackerCharacter))

		if not isAttacker then
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local root = model:FindFirstChild("HumanoidRootPart")

			if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
				local distance = (root.Position - origin).Magnitude
				if distance <= bestDistance then
					bestDistance = distance
					bestModel = model
					bestHumanoid = humanoid
				end
			end
		end
	end

	return bestModel, bestHumanoid
end

local function onAttack(player)
	local now = os.clock()
	if now - (lastAttackAt[player] or 0) < CombatConfig.COOLDOWN then
		return
	end

	local root = getAliveRoot(player.Character)
	if not root then
		return
	end

	lastAttackAt[player] = now

	local targetModel, targetHumanoid = findNearestTarget(player, root.Position)
	if not targetModel or not targetHumanoid then
		return
	end

	targetHumanoid:TakeDamage(CombatConfig.DAMAGE)

	local leaderstats = player:FindFirstChild("leaderstats")
	local hits = leaderstats and leaderstats:FindFirstChild("Hits")
	local kills = leaderstats and leaderstats:FindFirstChild("Kills")

	if hits then
		hits.Value = hits.Value + 1
	end

	if targetHumanoid.Health <= 0 and kills then
		kills.Value = kills.Value + 1
	end

	Remotes.HitFeedback:FireClient(player, targetModel, CombatConfig.DAMAGE, targetHumanoid.Health)
end

Players.PlayerAdded:Connect(setupLeaderstats)
for _, player in Players:GetPlayers() do
	setupLeaderstats(player)
end

Players.PlayerRemoving:Connect(function(player)
	lastAttackAt[player] = nil
end)

Remotes.Attack.OnServerEvent:Connect(onAttack)
