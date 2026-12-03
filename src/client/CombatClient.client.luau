local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CombatConfig = require(Shared:WaitForChild("CombatConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local nextAttackAt = 0

local ATTACK_INPUTS = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.Touch] = true,
}

local function showDamageNumber(target, damage)
	local root = target:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DamageNumber"
	billboard.Adornee = root
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = CombatConfig.HIT_FEEDBACK_DISTANCE
	billboard.Size = UDim2.fromOffset(120, 40)
	billboard.StudsOffset = Vector3.new(math.random(-8, 8) / 10, 3.5, 0)
	billboard.Parent = target

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.Text = "-" .. tostring(damage)
	label.TextColor3 = Color3.fromRGB(255, 90, 80)
	label.TextScaled = true
	label.TextStrokeColor3 = Color3.fromRGB(30, 0, 0)
	label.TextStrokeTransparency = 0.3
	label.Parent = billboard

	local sizeLimit = Instance.new("UITextSizeConstraint")
	sizeLimit.MaxTextSize = 48
	sizeLimit.Parent = label

	local tweenInfo = TweenInfo.new(CombatConfig.HIT_FEEDBACK_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	TweenService:Create(billboard, tweenInfo, {
		StudsOffset = billboard.StudsOffset + Vector3.new(0, 3, 0),
	}):Play()

	local fade = TweenService:Create(label, tweenInfo, {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	fade.Completed:Connect(function()
		billboard:Destroy()
	end)
	fade:Play()
end

UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
	if gameProcessedEvent then
		return
	end
	if not ATTACK_INPUTS[input.UserInputType] then
		return
	end

	local now = os.clock()
	if now < nextAttackAt then
		return
	end
	nextAttackAt = now + CombatConfig.COOLDOWN

	Remotes.Attack:FireServer()
end)

Remotes.HitFeedback.OnClientEvent:Connect(function(target, damage)
	if not target or not target:IsA("Model") then
		return
	end

	showDamageNumber(target, damage)
end)
