--!nonstrict
--[[
	🦖 청크 렌더러 (클라이언트)

	RunnerWorld 의 데이터(순수 테이블)를 실제 파트로 그린다.
	  · 청크가 추가되면 바닥/장애물/코인/배경 소품을 만든다
	  · 지나간 청크는 world:cleanup 이 돌려준 목록대로 통째로 지운다
	  · 부서진 장애물/먹은 코인은 근처만 훑어서 숨긴다
	파트는 전부 Anchored + CanCollide=false (충돌은 RunnerPhysics 가 수학으로 판정).
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)

local P = Config.Palette
local H = Config.Hazard

local Renderer = {}
Renderer.__index = Renderer

local TRACK_DEPTH = 18
local TRACK_Z = -2

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material?, parent: Instance?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function Renderer.new(): any
	local self = setmetatable({}, Renderer)
	local folder = Instance.new("Folder")
	folder.Name = "RunnerVisuals"
	folder.Parent = workspace
	self.folder = folder
	self.chunks = {}
	self.blockParts = {}
	self.coinParts = {}
	self.bobbers = {}
	self.spinners = {}
	self.removalQueue = {}
	return self
end

function Renderer:_push(instances: { any }, instance: Instance)
	table.insert(instances, instance)
end

-- ── 바닥 ────────────────────────────────────────────────
function Renderer:_buildSpan(span: any, list: { any })
	local width = span.x1 - span.x0
	if width <= 0.2 then
		return
	end
	local cx = (span.x0 + span.x1) * 0.5
	local slab = makePart("Floor", Vector3.new(width, 4, TRACK_DEPTH), P.ground, Enum.Material.Slate, self.folder)
	slab.CFrame = CFrame.new(cx, span.top - 2, TRACK_Z)
	self:_push(list, slab)

	local strip = makePart("FloorTop", Vector3.new(width, 0.22, TRACK_DEPTH + 0.4), P.groundTop, Enum.Material.SmoothPlastic, self.folder)
	strip.CFrame = CFrame.new(cx, span.top - 0.11, TRACK_Z)
	self:_push(list, strip)

	-- 옆면 라인 (2D 감성)
	local edge = makePart("FloorEdge", Vector3.new(width, 0.18, 0.4), P.wallEdge, Enum.Material.Neon, self.folder)
	edge.CFrame = CFrame.new(cx, span.top + 0.02, TRACK_Z + TRACK_DEPTH * 0.5)
	edge.Transparency = 0.35
	self:_push(list, edge)
end

-- ── 장애물 ──────────────────────────────────────────────
function Renderer:_buildBlock(block: any, list: { any })
	local part
	if block.kind == "spike" then
		part = makePart("Spike", Vector3.new(block.sx * 0.8, block.sy, 2.8), P.spike, Enum.Material.SmoothPlastic, self.folder)
		part.CFrame = CFrame.new(block.x, block.y, TRACK_Z)
		self:_push(list, part)

		local tipSize = math.min(block.sx, block.sy)
		local tip = makePart("SpikeTip", Vector3.new(tipSize * 0.72, tipSize * 0.72, 1.6), P.spikeDark, Enum.Material.Neon, self.folder)
		tip.CFrame = CFrame.new(block.x, block.y + block.sy * 0.5, TRACK_Z) * CFrame.Angles(0, 0, math.rad(45))
		self:_push(list, tip)
	elseif block.kind == "gate" then
		local beam = makePart("LaserBeam", Vector3.new(block.sx, 0.55, TRACK_DEPTH), P.gate, Enum.Material.Neon, self.folder)
		beam.CFrame = CFrame.new(block.x, H.GateBottom, TRACK_Z)
		self:_push(list, beam)
		part = beam

		for index = -2, 2 do
			local bar = makePart("LaserBar", Vector3.new(0.28, H.GateTop - H.GateBottom, 0.28), P.gate, Enum.Material.Neon, self.folder)
			bar.CFrame = CFrame.new(block.x + index * (block.sx * 0.22), (H.GateTop + H.GateBottom) * 0.5, TRACK_Z + index * 1.5)
			bar.Transparency = 0.45
			self:_push(list, bar)
		end

		local emitter = makePart("Emitter", Vector3.new(block.sx + 2, 1.4, TRACK_DEPTH * 0.6), P.wall, Enum.Material.Metal, self.folder)
		emitter.CFrame = CFrame.new(block.x, H.GateTop + 0.4, TRACK_Z)
		self:_push(list, emitter)
	elseif block.kind == "drone" then
		local body = makePart("Drone", Vector3.new(block.sx * 0.8, block.sy * 0.9, 2.6), Color3.fromRGB(46, 50, 66), Enum.Material.Metal, self.folder)
		body.CFrame = CFrame.new(block.x, block.y, TRACK_Z)
		self:_push(list, body)
		part = body

		local eye = makePart("DroneEye", Vector3.new(1.1, 0.5, 0.4), Color3.fromRGB(255, 66, 92), Enum.Material.Neon, self.folder)
		eye.CFrame = CFrame.new(block.x - block.sx * 0.42, block.y, TRACK_Z - 1.1)
		self:_push(list, eye)

		local rotor = makePart("Rotor", Vector3.new(block.sx * 1.1, 0.16, 1.2), Color3.fromRGB(120, 230, 255), Enum.Material.Neon, self.folder)
		rotor.CFrame = CFrame.new(block.x, block.y + block.sy * 0.6, TRACK_Z)
		rotor.Transparency = 0.3
		self:_push(list, rotor)

		table.insert(self.bobbers, { part = body, base = body.CFrame, phase = block.x * 0.35, amp = 0.8 })
		table.insert(self.bobbers, { part = eye, base = eye.CFrame, phase = block.x * 0.35, amp = 0.8 })
		table.insert(self.bobbers, { part = rotor, base = rotor.CFrame, phase = block.x * 0.35, amp = 0.8 })
	elseif block.kind == "vault" or block.kind == "zigzagWall" then
		local wall = makePart(block.kind == "vault" and "VaultWall" or "ZigzagWall", Vector3.new(block.sx, block.sy, 6), P.wall, Enum.Material.Concrete, self.folder)
		wall.CFrame = CFrame.new(block.x, block.y, TRACK_Z)
		self:_push(list, wall)
		part = wall

		local edge = makePart("WallEdge", Vector3.new(block.sx + 0.3, 0.4, 6.2), P.wallEdge, Enum.Material.Neon, self.folder)
		edge.CFrame = CFrame.new(block.x, block.y + block.sy * 0.5, TRACK_Z)
		self:_push(list, edge)

		local stripe = makePart("WallStripe", Vector3.new(0.25, block.sy * 0.9, 0.25), P.wallEdge, Enum.Material.Neon, self.folder)
		stripe.CFrame = CFrame.new(block.x - block.sx * 0.5, block.y, TRACK_Z + 3)
		stripe.Transparency = 0.3
		self:_push(list, stripe)
	elseif block.kind == "pad" then
		local base = makePart("PadBase", Vector3.new(block.sx, block.sy, 4.4), Color3.fromRGB(40, 44, 56), Enum.Material.Metal, self.folder)
		base.CFrame = CFrame.new(block.x, block.y, TRACK_Z)
		self:_push(list, base)
		part = base

		local top = makePart("PadTop", Vector3.new(block.sx - 0.4, 0.3, 4.0), P.pad, Enum.Material.Neon, self.folder)
		top.CFrame = CFrame.new(block.x, block.y + block.sy * 0.5, TRACK_Z)
		self:_push(list, top)
	else
		part = makePart("Block", Vector3.new(block.sx, block.sy, 4), P.wall, Enum.Material.SmoothPlastic, self.folder)
		part.CFrame = CFrame.new(block.x, block.y, TRACK_Z)
		self:_push(list, part)
	end

	if part then
		self.blockParts[block.id] = part
	end
end

-- ── 코인 ────────────────────────────────────────────────
function Renderer:_buildCoin(coin: any, list: { any })
	local part = Instance.new("Part")
	part.Name = "Coin"
	part.Shape = Enum.PartType.Cylinder
	part.Size = Vector3.new(0.35, 1.9, 1.9)
	part.Color = P.coin
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.CFrame = CFrame.new(coin.x, coin.y, TRACK_Z + 1.4) * CFrame.Angles(0, math.rad(90), 0)
	part.Parent = self.folder
	self:_push(list, part)
	self.coinParts[coin.id] = part
	table.insert(self.spinners, { part = part, base = part.CFrame, speed = 2.4 + (coin.id % 5) * 0.35 })
end

-- ── 배경 소품 ───────────────────────────────────────────
function Renderer:_buildDecor(item: any, list: { any })
	local color = P.far2
	local material = Enum.Material.SmoothPlastic
	local transparency = 0
	if item.kind == "mesa" then
		color = P.far
	elseif item.kind == "pillar" then
		color = P.far2
	elseif item.kind == "cloud" then
		color = Color3.fromRGB(236, 240, 255)
		transparency = 0.55
	elseif item.kind == "ridge" then
		color = P.far2
		transparency = 0.15
	elseif item.kind == "nearPillar" then
		color = Color3.fromRGB(38, 34, 48)
	end
	local part = makePart("Decor", Vector3.new(item.sx, item.sy, item.sz), color, material, self.folder)
	part.CFrame = CFrame.new(item.x, item.y, item.z)
	part.Transparency = transparency
	part.CanQuery = false
	self:_push(list, part)
end

-- ── 청크 조립 ───────────────────────────────────────────
function Renderer:buildChunk(chunk: any)
	local list = {}
	for _, span in chunk.spans do
		self:_buildSpan(span, list)
	end
	for _, block in chunk.blocks do
		self:_buildBlock(block, list)
	end
	for _, coin in chunk.coins do
		self:_buildCoin(coin, list)
	end
	for _, item in chunk.decor do
		self:_buildDecor(item, list)
	end
	self.chunks[chunk.index] = list
end

function Renderer:clearChunk(index: number)
	local list = self.chunks[index]
	if not list then
		return
	end
	for _, instance in list do
		if instance and instance.Parent then
			instance:Destroy()
		end
	end
	self.chunks[index] = nil
end

function Renderer:clear()
	for index in self.chunks do
		self:clearChunk(index)
	end
	self.chunks = {}
	self.blockParts = {}
	self.coinParts = {}
	self.bobbers = {}
	self.spinners = {}
end

-- ── 매 프레임 ───────────────────────────────────────────
function Renderer:sync(world: any, playerX: number, time: number)
	for _, chunk in world.chunks do
		if not self.chunks[chunk.index] then
			self:buildChunk(chunk)
		end
	end

	local removedChunks, removedBlocks = world:popRemoved()
	for _, chunk in removedChunks do
		self:clearChunk(chunk.index)
	end
	for _, block in removedBlocks do
		local part = self.blockParts[block.id]
		if part then
			part:Destroy()
			self.blockParts[block.id] = nil
		end
	end

	-- 부서진 장애물 / 먹은 코인 정리
	for _, block in world:blocksBetween(playerX - 80, playerX + 120) do
		if block.destroyed then
			local part = self.blockParts[block.id]
			if part then
				part:Destroy()
				self.blockParts[block.id] = nil
			end
		end
	end
	for _, coin in world.coins do
		if coin.x > playerX + 60 then
			break
		end
		if coin.taken and coin.x > playerX - 60 then
			local part = self.coinParts[coin.id]
			if part then
				part:Destroy()
				self.coinParts[coin.id] = nil
			end
		end
	end

	-- 움직이는 소품
	for _, bob in self.bobbers do
		if bob.part.Parent then
			bob.part.CFrame = bob.base * CFrame.new(0, math.sin(time * 3 + bob.phase) * bob.amp, 0)
		end
	end
	for _, spin in self.spinners do
		if spin.part.Parent then
			spin.part.CFrame = CFrame.new(spin.base.Position) * CFrame.Angles(0, math.rad(90) + time * spin.speed, 0)
		end
	end

	-- 지워진 소품은 목록에서도 제거
	if #self.spinners > 400 or #self.bobbers > 200 then
		local aliveSpins = {}
		for _, spin in self.spinners do
			if spin.part.Parent then
				table.insert(aliveSpins, spin)
			end
		end
		self.spinners = aliveSpins
		local aliveBobs = {}
		for _, bob in self.bobbers do
			if bob.part.Parent then
				table.insert(aliveBobs, bob)
			end
		end
		self.bobbers = aliveBobs
	end
end

function Renderer:destroy()
	self:clear()
	if self.folder then
		self.folder:Destroy()
		self.folder = nil
	end
end

return Renderer
