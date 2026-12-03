--!nonstrict
--[[
	카메라 연출: 화면 흔들림(Camera Shake) · 히트스톱 펀치

	기본 카메라 스크립트가 카메라를 갱신한 뒤(Enum.RenderPriority.Camera + 1) 살짝 덧씌운다.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local CameraController = {}

local shakeEndsAt = 0
local shakeIntensity = 0
local punchEndsAt = 0
local punchIntensity = 0
local reducedMotion = false

function CameraController.setReducedMotion(enabled: boolean)
	reducedMotion = enabled
end

function CameraController.shake(intensity: number, duration: number)
	if reducedMotion then
		intensity *= 0.25
	end
	local now = os.clock()
	shakeIntensity = math.max(shakeIntensity, intensity)
	shakeEndsAt = math.max(shakeEndsAt, now + math.max(duration, 0.05))
end

function CameraController.hitstop(duration: number, strength: number)
	if reducedMotion then
		return
	end
	local now = os.clock()
	punchIntensity = math.max(punchIntensity, strength or 1)
	punchEndsAt = math.max(punchEndsAt, now + math.max(duration, 0.02) + 0.06)
end

function CameraController.start()
	RunService:BindToRenderStep("K3CameraShake", Enum.RenderPriority.Camera.Value + 1, function(delta: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local now = os.clock()
		local offset = CFrame.identity

		if now < shakeEndsAt then
			local remaining = math.clamp((shakeEndsAt - now) / 0.35, 0, 1)
			local power = shakeIntensity * remaining * remaining
			local x = (math.random() - 0.5) * 2 * power * 0.32
			local y = (math.random() - 0.5) * 2 * power * 0.28
			local z = (math.random() - 0.5) * 2 * power * 0.12
			local roll = (math.random() - 0.5) * 2 * power * 0.012
			local yaw = (math.random() - 0.5) * 2 * power * 0.01
			offset = CFrame.new(x, y, z) * CFrame.Angles(0, yaw, roll)
		else
			shakeIntensity = 0
		end

		if now < punchEndsAt then
			local remaining = math.clamp((punchEndsAt - now) / 0.1, 0, 1)
			local kick = punchIntensity * remaining * 0.06
			offset = offset * CFrame.new(0, 0, kick)
		end

		if offset ~= CFrame.identity then
			camera.CFrame = camera.CFrame * offset
		end
	end)
end

return CameraController
