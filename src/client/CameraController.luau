--!nonstrict
--[[
	🦖 2D 횡스크롤 카메라

	CameraType = Scriptable, Z 고정. X 는 캐릭터를 살짝 앞에서 따라가고
	Y 는 부드럽게 추적한다. 속도가 오르면 줌 아웃(FOV + 거리), 착지/벽차기/사망에 셰이크.
]]

local Camera = {}
Camera.__index = Camera

function Camera.new(): any
	local cam = workspace.CurrentCamera
	if not cam then
		cam = workspace:WaitForChild("Camera", 10)
	end
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = 52
	local self = setmetatable({
		cam = cam,
		position = Vector3.new(20, 7, 38),
		look = Vector3.new(26, 4, 0),
		shake = 0,
		shakeSeed = math.random() * 100,
		time = 0,
		zoom = 38,
	}, Camera)
	return self
end

function Camera:kick(amount: number)
	self.shake = math.min(3.2, self.shake + amount)
end

function Camera:snap(x: number, y: number)
	self.position = Vector3.new(x + 7, y + 6.2, self.zoom)
	self.look = Vector3.new(x + 15, y + 3.2, 0)
end

function Camera:update(dt: number, x: number, y: number, speedRatio: number, dead: boolean): any
	self.time += dt
	if not self.cam or not self.cam.Parent then
		self.cam = workspace.CurrentCamera
	end
	if self.cam and self.cam.CameraType ~= Enum.CameraType.Scriptable then
		self.cam.CameraType = Enum.CameraType.Scriptable
	end
	local ahead = 11 + speedRatio * 20
	local targetPos = Vector3.new(x + ahead * 0.34, y + 6.0, 34 + speedRatio * 26)
	local targetLook = Vector3.new(x + ahead, y + 3.0, 0)

	if dead then
		targetPos = Vector3.new(x + 7, y + 7.5, 46)
		targetLook = Vector3.new(x + 3, y + 2.5, 0)
	end

	local posAlpha = 1 - math.exp(-9 * dt)
	local lookAlpha = 1 - math.exp(-11 * dt)
	self.position = self.position:Lerp(targetPos, posAlpha)
	self.look = self.look:Lerp(targetLook, lookAlpha)

	local offset = Vector3.new(0, 0, 0)
	if self.shake > 0.01 then
		self.shake = math.max(0, self.shake - dt * 5.5)
		local t = self.time * 42 + self.shakeSeed
		offset = Vector3.new(math.noise(t, 0) * self.shake, math.noise(0, t) * self.shake, 0)
	end

	local look = self.look + offset
	local position = self.position + offset * 0.55
	if (look - position).Magnitude < 0.5 then
		look = position + Vector3.new(1, 0, -1)
	end
	self.cam.CFrame = CFrame.lookAt(position, look)
	self.cam.FieldOfView = 52 + speedRatio * 8

	return offset
end

function Camera:enable(on: boolean)
	if on then
		self.cam.CameraType = Enum.CameraType.Scriptable
	end
end

return Camera
