-- PROTÓTIPO: soco em estilo voxel/pixel. Só apresentação (cliente); dano e alcance continuam no servidor.
-- Tudo é cubo opaco preso numa grade e atualizado a poucos quadros por segundo, para parecer pixel art em 3D.
-- Some encolhendo em degraus, nunca por transparência. Paleta curta: branco, vermelho, preto + vento azul-claro.
--   VoxelHitVFX.Hit(d, folder, quality)   d = dados do evento "MeleeHit"
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local VoxelHitVFX = {}
VoxelHitVFX.Enabled = true                       -- false = volta o impacto antigo no boneco
VoxelHitVFX.Targets = { DummyTreino = true }     -- só estes modelos usam o efeito

local GRID = 0.3        -- tamanho do "pixel" em studs
local STEP = 1 / 24     -- a animação anda em quadros
local MAX = 760         -- teto de cubos vivos
local PARK = CFrame.new(0, 1e5, 0)

local WHITE, RED, DARKRED, BLACK = Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 38, 52), Color3.fromRGB(150, 8, 30), Color3.fromRGB(12, 10, 16)
local WIND, WIND2, WIND3 = Color3.fromRGB(236, 252, 255), Color3.fromRGB(150, 222, 240), Color3.fromRGB(70, 128, 168)

local rng = Random.new()
type Voxel = { Part: BasePart, T0: number, Life: number, Base: CFrame, Fn: (number, number) -> (Vector3, number) }
local active: { Voxel } = {}
local pool: { BasePart } = {}
local conn: RBXScriptConnection? = nil
local acc = 0

local function snap(v: number): number return math.round(v / GRID) * GRID end
local function outQuad(k: number): number return 1 - (1 - k) * (1 - k) end
local function outCubic(k: number): number return 1 - (1 - k) ^ 3 end

local function render(now: number)
	local parts, frames = {}, {}
	for i = #active, 1, -1 do
		local v = active[i]
		local t = now - v.T0
		if t >= v.Life or not v.Part.Parent then
			active[i] = active[#active]
			active[#active] = nil
			if v.Part.Parent then
				table.insert(parts, v.Part)
				table.insert(frames, PARK)
				table.insert(pool, v.Part)
			end
		elseif t >= 0 then
			local p, s = v.Fn(t / v.Life, t)
			s = math.max(0, math.round(s * 2) / 2) * GRID -- tamanho só muda de meio em meio pixel
			table.insert(parts, v.Part)
			if s <= 0 then
				table.insert(frames, PARK)
			else
				if math.abs(v.Part.Size.X - s) > 0.01 then v.Part.Size = Vector3.one * s end
				table.insert(frames, v.Base * CFrame.new(snap(p.X), snap(p.Y), snap(p.Z)))
			end
		end
	end
	if #parts > 0 then Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged) end
end

local function start()
	if conn then return end
	acc = STEP
	conn = RunService.RenderStepped:Connect(function(dt)
		acc += dt
		if acc < STEP then return end
		acc %= STEP
		render(os.clock())
		if #active == 0 and conn then conn:Disconnect() conn = nil end
	end)
end

-- fn(k, t) -> posição local (studs), tamanho (em pixels). k vai de 0 a 1 na vida do cubo.
local function voxel(folder: Instance, base: CFrame, color: Color3, glow: boolean, delay: number, life: number, fn)
	if #active >= MAX then return end
	local p = table.remove(pool)
	while p and not p.Parent do p = table.remove(pool) end
	if not p then
		p = Instance.new("Part")
		p.Name = "Voxel"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.CFrame = PARK
		p.Parent = folder
	end
	p.Color = color
	p.Material = glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
	table.insert(active, { Part = p, T0 = os.clock() + delay, Life = life, Base = base, Fn = fn })
end

-- Clarão desenhado como sprite de pixels, virado para a câmera: miolo → estrela de 4 pontas → pontas soltas
local STAR = {}
do
	local function add(x, y, ring) table.insert(STAR, { X = x, Y = y, D = math.max(math.abs(x), math.abs(y)), Kind = ring }) end
	for x = -3, 3 do
		for y = -3, 3 do
			local d = math.abs(x) + math.abs(y)
			if d <= 2 then add(x, y, "core") elseif d == 3 then add(x, y, "edge") end
		end
	end
	for i = 4, 9 do
		add(i, 0, "arm") add(-i, 0, "arm") add(0, i, "arm") add(0, -i, "arm")
	end
	for i = 2, 4 do
		add(i, i, "diag") add(-i, i, "diag") add(i, -i, "diag") add(-i, -i, "diag")
	end
end

local function flash(folder: Instance, base: CFrame, scale: number, low: boolean)
	for _, s in STAR do
		if low and s.Kind == "diag" then continue end
		local dir = Vector3.new(s.X, s.Y, 0)
		local far = s.D
		if s.Kind == "core" then
			voxel(folder, base, WHITE, true, 0, 0.15, function(k) return dir * GRID * scale, k < 0.6 and scale * 1.05 or scale * 0.5 end)
		elseif s.Kind == "edge" then
			voxel(folder, base, RED, true, 0.02, 0.2, function(k) return dir * GRID * scale * (1 + k * 0.7), scale * (1 - k) + 0.3 end)
		elseif s.Kind == "arm" then
			voxel(folder, base, far >= 7 and RED or WHITE, true, 0.012 * far, 0.19, function(k)
				return dir * GRID * scale * (1 + outQuad(k) * 0.35), k < 0.4 and scale or scale * (1 - k)
			end)
		else
			voxel(folder, base * CFrame.new(0, 0, 0.35), BLACK, false, 0.02, 0.24, function(k)
				return dir * GRID * scale * (1.1 + outQuad(k)), scale * 1.3 * (1 - k)
			end)
		end
	end
end

-- Faíscas: cada uma é uma cabeça e dois pixels de rastro. +Z negativo = direção do soco
local function sparks(folder: Instance, base: CFrame, count: number, power: number, low: boolean)
	for i = 1, count do
		local yaw, pitch = rng:NextNumber(-1.05, 1.05), rng:NextNumber(-0.35, 0.95)
		local dir = Vector3.new(math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
		local dist, life = rng:NextNumber(4, 8.5) * power, rng:NextNumber(0.3, 0.5)
		local fall = rng:NextNumber(0.5, 2.5)
		local color = i % 5 == 0 and BLACK or (i % 3 == 0 and WHITE or (i % 2 == 0 and DARKRED or RED))
		for tail = 0, low and 1 or 2 do
			voxel(folder, base, tail == 0 and color ~= BLACK and WHITE or color, color ~= BLACK, tail * 0.035, life, function(k)
				return dir * dist * outCubic(k) - Vector3.new(0, fall * k * k, 0), (1.9 - tail * 0.5) * (1 - k * k)
			end)
		end
	end
end

-- Vento 1: fitas de vento girando em volta do eixo do soco, abrindo em cone atrás do alvo. A fita corre pela hélice.
local function vortex(folder: Instance, base: CFrame, arms: number, perArm: number, length: number, radius: number)
	for a = 0, arms - 1 do
		local phase = a / arms * math.pi * 2
		for i = 0, perArm - 1 do
			local f = i / (perArm - 1)
			local color = i % 4 == 3 and WIND2 or WIND
			voxel(folder, base, color, color == WIND, 0, 0.46, function(k)
				local behind = (outQuad(k) * 1.65 - f) / 0.65 -- 0 = cabeça da fita, 1 = ponta da cauda
				if behind < 0 or behind > 1 then return Vector3.zero, 0 end
				local ang = phase + f * 5 + k * 1.2
				local r = 0.8 + (radius - 0.8) * f
				return Vector3.new(math.cos(ang) * r, math.sin(ang) * r, -f * length), (1.8 + f * 0.6) * math.min(1, behind * 6 + 0.4) * (1 - behind)
			end)
		end
	end
end

-- Vento 2: rajadas rente ao chão. Cada uma é um risco contínuo em curva (cabeça grossa, cauda afinando) com uma camada escura embaixo
local function groundWave(folder: Instance, base: CFrame, gusts: number, trail: number, radius: number, delay: number)
	local offset = rng:NextNumber(0, math.pi * 2)
	for g = 0, gusts - 1 do
		local ang = offset + (g + rng:NextNumber(-0.18, 0.18)) / gusts * math.pi * 2
		local reach = radius * rng:NextNumber(0.8, 1.05)
		local life, late, lift = rng:NextNumber(0.5, 0.64), rng:NextNumber(0, 0.05), rng:NextNumber(0.5, 1.3)
		local gap = GRID * 1.05 / (reach * 1.25)
		for j = 0, trail - 1 do
			local f = j / (trail - 1)
			for layer = 0, 1 do
				local color = layer == 1 and WIND3 or (f < 0.45 and WIND or WIND2)
				voxel(folder, base, color, color == WIND, delay + late, life, function(k)
					local e = outCubic(k) - j * gap * (1 - k ^ 4)
					if e < 0 then return Vector3.zero, 0 end
					local a = ang + e * 1.15
					local r = 1 + (reach - 1) * e
					local y = 0.3 + math.sin(math.min(1, e) * math.pi) * lift + (1 - layer) * GRID
					return Vector3.new(math.cos(a) * r, y, math.sin(a) * r), (2 - f * 1.4) * (1 - k ^ 3)
				end)
			end
		end
	end
end

-- Golpe forte: coluna de luz em blocos, subindo em degraus e afinando
local function pillar(folder: Instance, base: CFrame, height: number)
	local rows = math.floor(height / (GRID * 3))
	for i = 0, rows do
		local y = i * GRID * 3
		local f = i / rows
		for side = -1, 1 do
			if side ~= 0 and f > 0.7 then continue end
			voxel(folder, base, side == 0 and WHITE or RED, true, i * 0.006, 0.3 - f * 0.08, function(k)
				return Vector3.new(side * GRID * 3 * (1 - k * 0.5), y + k * 1.5, 0), (side == 0 and 3 or 2) * (1 - k * k)
			end)
		end
	end
end

local grading = false
local function impactFrame() -- quadro único dessaturado, só no golpe final
	if grading then return end
	grading = true
	local c = Instance.new("ColorCorrectionEffect")
	c.Name = "VoxelImpact"
	c.Saturation, c.Contrast = -1, 0.35
	c.Parent = Lighting
	task.delay(0.07, function()
		local tw = TweenService:Create(c, TweenInfo.new(0.12), { Saturation = 0, Contrast = 0 })
		tw:Play()
		tw.Completed:Wait()
		c:Destroy()
		grading = false
	end)
end

local function light(folder: Instance, pos: Vector3, power: number)
	local p = Instance.new("Part")
	p.Name = "VoxelLight"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size, p.Position = Vector3.one * 0.2, pos
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range = Color3.fromRGB(255, 120, 120), 6 * power, 14 * power
	l.Parent = p
	p.Parent = folder
	TweenService:Create(l, TweenInfo.new(0.22), { Brightness = 0 }):Play()
	task.delay(0.3, p.Destroy, p)
end

-- o evento não diz quem bateu: é o personagem mais próximo que está virado para o alvo
local function punchDirection(pos: Vector3, target: Instance?): Vector3
	local best, bestDist = nil, 14
	for _, pl in Players:GetPlayers() do
		local root = pl.Character and pl.Character ~= target and pl.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local to = (pos - root.Position) * Vector3.new(1, 0, 1)
			if to.Magnitude > 0.1 and to.Magnitude < bestDist and to.Unit:Dot(root.CFrame.LookVector) > 0 then
				best, bestDist = to.Unit, to.Magnitude
			end
		end
	end
	return best or Vector3.zAxis
end

function VoxelHitVFX.Handles(d: any): boolean
	return VoxelHitVFX.Enabled and typeof(d.Position) == "Vector3" and d.Model ~= nil and VoxelHitVFX.Targets[d.Model.Name] == true and not d.Blocked
end

function VoxelHitVFX.Hit(d: any, folder: Instance, quality: string)
	local low = quality ~= "High"
	local big = (d.Final or d.GuardBreak) and true or false
	local target: Vector3 = d.Position
	local dir = punchDirection(target, d.Model)
	local pos = target - dir * 0.8 + Vector3.new(0, 0.9, 0)
	local base = CFrame.lookAt(pos, pos + dir)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { folder, d.Model }
	for _, pl in Players:GetPlayers() do if pl.Character then table.insert(ignore, pl.Character) end end
	params.FilterDescendantsInstances = ignore
	local ray = Workspace:Raycast(target, Vector3.new(0, -12, 0), params)
	local ground = ray and ray.Position or target - Vector3.new(0, 3, 0)

	local cam = Workspace.CurrentCamera.CFrame.Position
	local toCam = cam - pos
	toCam = toCam.Magnitude > 0.5 and toCam.Unit or Vector3.zAxis
	local up = math.abs(toCam.Y) > 0.98 and dir or Vector3.yAxis
	flash(folder, CFrame.lookAt(pos + toCam * 1.6, cam, up), big and 1.6 or 1, low)
	sparks(folder, base, big and (low and 12 or 22) or (low and 6 or 11), big and 1.35 or 1, low)
	vortex(folder, base, big and 3 or 2, (big and 44 or 30) // (low and 2 or 1), big and 11 or 7, big and 4.6 or 2.8)
	local floor = CFrame.lookAt(ground, ground + dir)
	groundWave(folder, floor, (big and 7 or 5) - (low and 2 or 0), (big and 18 or 12) // (low and 1.5 or 1), big and 13 or 7.5, 0.03)
	light(folder, pos, big and 1.5 or 1)
	if big then
		pillar(folder, floor, 16)
		impactFrame()
	end
	start()
end

function VoxelHitVFX.Count(): (number, number) return #active, #pool end

return VoxelHitVFX
