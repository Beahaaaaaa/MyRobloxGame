--!nonstrict
--[[
	훈련장 더미 관리

	· CombatConfig.DUMMY 목록대로 더미를 만들고, 죽으면 자동으로 다시 세운다.
	· 머리 위 이름 + 체력바를 단다.
	· '가드 더미'는 항상 가드 상태를 유지해서 가드/패리/가드 브레이크를 시험할 수 있다.
]]

local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared.CombatConfig)
local CharacterState = require(script.Parent.CharacterState)
local DummyRig = require(script.Parent.DummyRig)
local EffectBus = require(script.Parent.EffectBus)

local Dummies = {}

local folder: Folder? = nil
local entries: { { model: Model, config: any } } = {}

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local existing = Workspace:FindFirstChild("TrainingDummies")
	if existing and existing:IsA("Folder") then
		folder = existing
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "TrainingDummies"
	created.Parent = Workspace
	folder = created
	return created
end

local function buildBillboard(model: Model, config: any)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	billboard.Size = UDim2.fromOffset(170, 46)
	billboard.StudsOffset = Vector3.new(0, 2.2, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 220

	local label = Instance.new("TextLabel")
	label.Name = "DummyName"
	label.Size = UDim2.new(1, 0, 0, 18)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 0.4
	label.Text = config.name
	label.Parent = billboard

	local barBack = Instance.new("Frame")
	barBack.Name = "BarBack"
	barBack.Position = UDim2.fromOffset(10, 22)
	barBack.Size = UDim2.new(1, -20, 0, 10)
	barBack.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	barBack.BorderSizePixel = 0
	barBack.Parent = billboard

	local barFill = Instance.new("Frame")
	barFill.Name = "BarFill"
	barFill.Size = UDim2.new(1, 0, 1, 0)
	barFill.BackgroundColor3 = Color3.fromRGB(235, 80, 80)
	barFill.BorderSizePixel = 0
	barFill.Parent = barBack

	local note = Instance.new("TextLabel")
	note.Name = "Note"
	note.Position = UDim2.fromOffset(0, 33)
	note.Size = UDim2.new(1, 0, 0, 12)
	note.BackgroundTransparency = 1
	note.Font = Enum.Font.Gotham
	note.TextSize = 10
	note.TextColor3 = Color3.fromRGB(210, 215, 225)
	note.TextTransparency = 0.15
	note.Text = config.note or ""
	note.Parent = billboard

	billboard.Parent = head

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local function update()
			local ratio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
			barFill:TweenSize(UDim2.new(ratio, 0, 1, 0), Enum.EasingDirection.Out, Enum.EasingStyle.Quad, 0.12, true)
			barFill.BackgroundColor3 = Color3.fromRGB(235, 80, 80):Lerp(Color3.fromRGB(120, 220, 120), ratio)
		end
		update()
		humanoid.HealthChanged:Connect(update)
	end
end

local function spawnOne(config: any)
	local spawnPoint = CombatConfig.DUMMY.spawnPoint + config.offset
	local model = DummyRig.build(spawnPoint, config.color, config.color:Lerp(Color3.fromRGB(255, 240, 220), 0.35), config.health)
	model:SetAttribute("DummyName", config.name)
	model:SetAttribute("KnockbackResist", config.knockbackResist or 0)
	model:SetAttribute("GuardDummy", config.guard == true)
	model.Parent = getFolder()

	buildBillboard(model, config)

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return model
	end

	if config.guard then
		task.defer(function()
			CharacterState.setGuard(model, true)
		end)
	end

	humanoid.Died:Connect(function()
		CharacterState.reset(model)
		task.wait(CombatConfig.DUMMY.respawnTime)
		if model.Parent then
			model:Destroy()
		end
		for index, entry in entries do
			if entry.model == model then
				table.remove(entries, index)
				break
			end
		end
		table.insert(entries, { model = spawnOne(config), config = config })
	end)

	-- 리그가 바닥에 제대로 서지 못하면(커스텀 리그 안전장치) 제자리에 고정한다.
	task.delay(1.5, function()
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and model.Parent and CharacterState.isAlive(model) then
			local expected = spawnPoint.Y + 4
			if math.abs(root.Position.Y - expected) > 1.6 then
				root.Anchored = true
				model:PivotTo(CFrame.new(spawnPoint + Vector3.new(0, 4, 0)) * CFrame.Angles(0, math.pi, 0))
			end
		end
	end)

	return model
end

function Dummies.setup()
	getFolder()
	entries = {}
	for _, config in CombatConfig.DUMMY.list do
		table.insert(entries, { model = spawnOne(config), config = config })
	end
end

function Dummies.getModels(): { Model }
	local models = {}
	for _, entry in entries do
		if entry.model.Parent then
			table.insert(models, entry.model)
		end
	end
	return models
end

-- 가드 더미가 가드 브레이크로 풀렸을 때 다시 가드를 올린다.
task.spawn(function()
	while true do
		task.wait(1)
		for _, entry in entries do
			local model = entry.model
			if entry.config.guard and model.Parent and CharacterState.isAlive(model) then
				if not CharacterState.isGuarding(model) and not CharacterState.isBusy(model) then
					CharacterState.setGuard(model, true)
				end
			end
		end
	end
end)

return Dummies
