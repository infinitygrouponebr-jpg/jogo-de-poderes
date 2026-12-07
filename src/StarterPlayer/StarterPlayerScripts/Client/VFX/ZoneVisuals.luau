-- Visual do gás que fecha o mapa (só aparência, no cliente; o dano continua sendo do servidor, ZoneService).
-- Em vez do anel vermelho padrão: um gás cor de rocha cerca a área segura e o chão fora dela se decompõe:
--   • parede de gás: cascas translúcidas (de longe) + colunas e névoa rasteira de partículas nos trechos perto da câmera;
--   • fora da área o gás cobre o chão (faixas translúcidas) e, quando a câmera está no gás, a atmosfera e a cor da tela ficam
--     cor de rocha (efeitos locais, restaurados ao sair);
--   • fissuras: quando a parede passa por um trecho de chão ele racha (linhas escuras com brasa por dentro), escurece, solta
--     brasas e cinzas e pedaços de rocha sobem e giram devagar, como se o mapa se desfizesse. Tudo determinístico por célula
--     (todos veem as mesmas fissuras) e só perto da câmera (poucas centenas de peças).
-- Nada disso tem colisão nem consulta física (CanCollide/CanQuery/CanTouch desligados).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local MovementConfig = require(RS:WaitForChild("LXSTRZG_Movement"):WaitForChild("MovementConfig"))
local Settings = require(script.Parent.Parent.Settings)

local ROCK = Color3.fromRGB(176, 138, 102)
local ROCK_MID = Color3.fromRGB(150, 116, 86)
local ROCK_DARK = Color3.fromRGB(78, 58, 44)
local ASH = Color3.fromRGB(20, 14, 10)
local EMBER = Color3.fromRGB(255, 104, 30)
local UP = Vector3.new(0, 1, 0)

local TEX = {
	smoke = "rbxassetid://14006773822", -- fumaça (4x4)
	wind = "rbxassetid://12144047227",  -- fumaça de vento (4x4)
	ash = "rbxassetid://10180479311",   -- fumaça escura
	specks = "rbxassetid://8068783649", -- brasas
}

local SEGMENTS = 72           -- colunas de gás em volta do círculo
local ACTIVE_DIST = 540       -- só os trechos da parede mais perto da câmera emitem partículas
local MAX_ACTIVE = 24
local CELL = 56               -- células das fissuras
local CELL_RANGE = 6          -- células (em cada direção) em volta da câmera
local KEEP_DIST = 470         -- depois disso a fissura some (e volta a ser criada ao chegar perto)
local EMBER_DIST = 230        -- brasas e cinzas só até aqui
local SEED = 7731

local ZoneVisuals = {}

local function ns(points: { { number } }): NumberSequence
	local k = {}
	for _, p in points do table.insert(k, NumberSequenceKeypoint.new(p[1], p[2])) end
	return NumberSequence.new(k)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function lowQuality(): boolean
	return Settings.EffectsQuality ~= "High"
end

local function newPart(size: Vector3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size = size
	p.Parent = parent
	return p
end

-- Raiz de tudo no mundo --------------------------------------------------------------------------------------------------------

local root: Folder? = nil
local anchor: Part? = nil        -- onde ficam as cascas (adornos)
local shells = {}                -- { adorno, y, altura, espessura } (paredes ocas) e faixas (cobrem o chão fora da área)
local segs = {}                  -- colunas de gás
local active = false

local function build()
	if root then return end
	local f = Instance.new("Folder")
	f.Name = "ZoneGas"
	f.Parent = Workspace
	root = f

	local a = newPart(Vector3.one, f)
	a.Name = "GasAnchor"
	a.Transparency = 1
	a.CFrame = CFrame.new(0, 0, 0)
	anchor = a

	-- parede (casca oca, vista de longe): alta e fraca, média, e uma base densa
	local function shell(kind: string, y: number, height: number, thick: number, transparency: number, color: Color3)
		local ad = Instance.new("CylinderHandleAdornment")
		ad.Adornee = a
		ad.Height = height
		ad.Color3 = color
		ad.Transparency = transparency
		ad.ZIndex = 1
		ad.Visible = false
		ad.Parent = a
		table.insert(shells, { ad = ad, kind = kind, y = y, thick = thick })
	end
	shell("wall", 260, 520, 1.5, 0.9, ROCK)
	shell("wall", 90, 180, 5, 0.8, ROCK_MID)
	shell("wall", 25, 50, 14, 0.68, ROCK_DARK)
	-- gás sobre o chão FORA da área (três camadas que ralam para cima; ralo o bastante para ver as fissuras)
	shell("floor", 7, 14, 0, 0.7, ROCK_MID)
	shell("floor", 21, 42, 0, 0.86, ROCK)
	shell("floor", 55, 110, 0, 0.94, ROCK)

	-- colunas de partículas (perto da câmera)
	local low = lowQuality()
	for i = 1, SEGMENTS do
		local p = newPart(Vector3.new(10, 130, 6), f)
		p.Name = "GasColumn" .. i
		p.Transparency = 1
		local gas = Instance.new("ParticleEmitter")
		gas.Texture = TEX.smoke
		gas.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		gas.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		gas.Shape = Enum.ParticleEmitterShape.Box
		gas.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		gas.Lifetime = NumberRange.new(7, 10)
		gas.Speed = NumberRange.new(2, 6)
		gas.SpreadAngle = Vector2.new(180, 180)
		gas.Acceleration = Vector3.new(0, 1.5, 0)
		gas.Size = ns({ { 0, 30 }, { 0.3, 52 }, { 1, 70 } })
		gas.Transparency = ns({ { 0, 1 }, { 0.14, 0.45 }, { 0.7, 0.55 }, { 1, 1 } })
		gas.Color = ColorSequence.new(ROCK)
		gas.LightEmission = 0.04
		gas.LightInfluence = 0.5
		gas.RotSpeed = NumberRange.new(-14, 14)
		gas.Rotation = NumberRange.new(0, 360)
		gas.Rate = low and 1.2 or 2
		gas.Enabled = false
		gas.Parent = p
		local ash = Instance.new("ParticleEmitter")
		ash.Texture = TEX.ash
		ash.Shape = Enum.ParticleEmitterShape.Box
		ash.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		ash.Lifetime = NumberRange.new(6, 9)
		ash.Speed = NumberRange.new(2, 5)
		ash.SpreadAngle = Vector2.new(180, 180)
		ash.Size = ns({ { 0, 20 }, { 1, 46 } })
		ash.Transparency = ns({ { 0, 1 }, { 0.2, 0.6 }, { 0.75, 0.66 }, { 1, 1 } })
		ash.Color = ColorSequence.new(ROCK_DARK)
		ash.LightEmission = 0
		ash.LightInfluence = 0.4
		ash.ZOffset = -0.05
		ash.RotSpeed = NumberRange.new(-10, 10)
		ash.Rotation = NumberRange.new(0, 360)
		ash.Rate = low and 0.6 or 1
		ash.Enabled = false
		ash.Parent = p
		-- névoa rasteira empurrada para fora da parede
		local mist = newPart(Vector3.new(10, 4, 140), f)
		mist.Name = "GasMist" .. i
		mist.Transparency = 1
		local m = Instance.new("ParticleEmitter")
		m.Texture = TEX.wind
		m.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		m.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		m.Shape = Enum.ParticleEmitterShape.Box
		m.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		m.Lifetime = NumberRange.new(5, 7)
		m.Speed = NumberRange.new(2, 4)
		m.SpreadAngle = Vector2.new(60, 60)
		m.Size = ns({ { 0, 18 }, { 1, 34 } })
		m.Transparency = ns({ { 0, 1 }, { 0.2, 0.55 }, { 0.8, 0.62 }, { 1, 1 } })
		m.Color = ColorSequence.new(ROCK_MID)
		m.LightEmission = 0.04
		m.LightInfluence = 0.5
		m.RotSpeed = NumberRange.new(-20, 20)
		m.Rotation = NumberRange.new(0, 360)
		m.Rate = low and 1.2 or 2.4
		m.Enabled = false
		m.Parent = mist
		segs[i] = { part = p, mist = mist, gas = gas, ash = ash, m = m, on = false, dist = math.huge }
	end
end

-- Posição das colunas e cascas ---------------------------------------------------------------------------------------------------

local function layout(center: Vector3, radius: number)
	for _, s in shells do
		local ad = s.ad
		ad.CFrame = CFrame.new(center.X, s.y, center.Z) * CFrame.Angles(math.pi / 2, 0, 0)
		if s.kind == "wall" then
			ad.Radius = radius + s.thick
			ad.InnerRadius = math.max(0, radius - s.thick)
		else
			ad.InnerRadius = radius
			ad.Radius = radius + 4200
		end
		ad.Visible = true
	end
	local circumference = 2 * math.pi * math.max(radius, 1)
	local len = math.max(circumference / SEGMENTS, 4)
	for i, s in segs do
		local a = (i - 0.5) / SEGMENTS * math.pi * 2
		local radial = Vector3.new(math.cos(a), 0, math.sin(a))
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		local pos = center + radial * radius
		s.part.Size = Vector3.new(len, 130, 6)
		s.part.CFrame = CFrame.fromMatrix(pos + Vector3.new(0, 65, 0), tangent, UP, -radial)
		local mpos = center + radial * (radius + 70)
		s.mist.Size = Vector3.new(len, 4, 140)
		s.mist.CFrame = CFrame.fromMatrix(mpos + Vector3.new(0, 3, 0), tangent, UP, -radial)
		s.flat = Vector3.new(pos.X, 0, pos.Z)
	end
end

local layoutClock = 0
local cullClock = 0
local function cull(dt: number, camPos: Vector3)
	cullClock -= dt
	if cullClock > 0 then return end
	cullClock = 0.25
	local flatCam = Vector3.new(camPos.X, 0, camPos.Z)
	for _, s in segs do s.dist = s.flat and (s.flat - flatCam).Magnitude or math.huge end
	local order = {}
	for _, s in segs do table.insert(order, s) end
	table.sort(order, function(a, b) return a.dist < b.dist end)
	local cap = lowQuality() and 12 or MAX_ACTIVE
	for rank, s in order do
		local on = rank <= cap and s.dist < ACTIVE_DIST
		if on ~= s.on then
			s.on = on
			s.gas.Enabled = on
			s.ash.Enabled = on
			s.m.Enabled = on
		end
	end
end

-- Gás na tela: atmosfera e cor ficam cor de rocha quando a câmera está no gás ------------------------------------------------------

local atmosphere: Atmosphere? = nil
local original = nil
local gasCC: ColorCorrectionEffect? = nil
local gasK = 0

local function ensureLighting()
	if gasCC then return end
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		original = {
			Color = atmosphere.Color, Decay = atmosphere.Decay, Density = atmosphere.Density, Offset = atmosphere.Offset,
			Haze = atmosphere.Haze, Glare = atmosphere.Glare,
		}
	end
	gasCC = Instance.new("ColorCorrectionEffect")
	gasCC.Name = "ZoneGasCC"
	gasCC.Parent = Lighting
end

local function applyGas(k: number)
	ensureLighting()
	if gasCC then
		gasCC.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 198, 142), k)
		gasCC.Saturation = -0.72 * k -- quase sépia: o verde e o azul da cidade viram cor de terra
		gasCC.Brightness = -0.04 * k
		gasCC.Contrast = 0.1 * k
	end
	if atmosphere and original then
		atmosphere.Color = original.Color:Lerp(Color3.fromRGB(190, 140, 96), k)
		atmosphere.Decay = original.Decay:Lerp(Color3.fromRGB(130, 84, 52), k)
		atmosphere.Density = lerp(original.Density, 0.72, k)
		atmosphere.Offset = lerp(original.Offset, 0.15, k)
		atmosphere.Haze = lerp(original.Haze, 4.5, k)
		atmosphere.Glare = lerp(original.Glare, 0, k)
	end
end

-- Fissuras (o chão se decompõe) -------------------------------------------------------------------------------------------------------

local fissures = {}   -- [chave] = fissura criada
local pending = {}    -- [chave] = { x, z, seed } células com fissura que a parede ainda não alcançou
local queue = {}      -- fissuras a criar (poucas por quadro)
local decided = {}    -- [chave] = true quando a célula já foi sorteada
local scanClock = 0
local rocks = {}      -- peças de rocha que flutuam: { part, fissura, base, hmax, rise, phase, w }

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function groundAt(x: number, z: number, fromY: number, reach: number)
	local hit = Workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -reach, 0), rayParams)
	if not hit then return nil end
	if hit.Material == Enum.Material.Water then return nil end
	if hit.Instance:FindFirstAncestorOfClass("Model") and hit.Instance:FindFirstAncestorOfClass("Model"):FindFirstChildOfClass("Humanoid") then
		return nil
	end
	return hit
end

local function cellKey(i: number, j: number): string
	return i .. "," .. j
end

local function destroyFissure(key: string)
	local fz = fissures[key]
	if not fz then return end
	fissures[key] = nil
	for _, r in rocks do
		if r.fz == fz then r.dead = true end
	end
	fz.folder:Destroy()
end

-- uma fissura: linha irregular de segmentos (borda escura + núcleo de brasa), mancha escura no chão, brasas, cinzas e rochas
local function createFissure(key: string, cx: number, cz: number, seed: number, grow: boolean)
	local rng = Random.new(seed)
	local g0 = groundAt(cx, cz, 400, 700)
	if not g0 then return false end
	local y0 = g0.Position.Y
	if y0 > 40 then return false end -- (evita telhados altos)
	local folder = Instance.new("Folder")
	folder.Name = "Fissure"
	folder.Parent = root

	local fz = {
		folder = folder, key = key, pos = Vector3.new(cx, y0, cz), t0 = os.clock(), grow = grow, age = grow and 0 or 99,
		segments = {}, emitters = {}, scorch = nil, scorchSize = rng:NextNumber(26, 44),
	}

	-- polilinha
	local length = rng:NextNumber(28, 70)
	local n = rng:NextInteger(6, 10)
	local heading = rng:NextNumber(0, math.pi * 2)
	local ds = length / n
	local pts = { Vector3.new(cx, y0, cz) }
	local x, z, yy = cx, cz, y0
	-- começa no meio: anda para os dois lados
	local cur = heading
	for _ = 1, n do
		cur += rng:NextNumber(-0.6, 0.6)
		x += math.cos(cur) * ds
		z += math.sin(cur) * ds
		local h = groundAt(x, z, yy + 7, 16)
		if h then yy = h.Position.Y end
		table.insert(pts, Vector3.new(x, yy, z))
	end
	local left = {}
	cur = heading + math.pi
	x, z, yy = cx, cz, y0
	for _ = 1, math.floor(n / 2) do
		cur += rng:NextNumber(-0.6, 0.6)
		x += math.cos(cur) * ds
		z += math.sin(cur) * ds
		local h = groundAt(x, z, yy + 7, 16)
		if h then yy = h.Position.Y end
		table.insert(left, 1, Vector3.new(x, yy, z))
	end
	local line = {}
	for _, p in left do table.insert(line, p) end
	for _, p in pts do table.insert(line, p) end

	local count = #line - 1
	for k = 1, count do
		local a, b = line[k], line[k + 1]
		local mid = (a + b) / 2
		local dir = b - a
		local len = dir.Magnitude
		if len > 0.2 then
			local taper = math.sin((k - 0.5) / count * math.pi) -- fina nas pontas, larga no meio
			local width = lerp(0.5, rng:NextNumber(2.2, 3.4), taper)
			local cf = CFrame.lookAt(mid + UP * 0.07, mid + UP * 0.07 + dir, UP)
			local rim = newPart(Vector3.new(0.01, 0.12, len + 0.6), folder)
			rim.Color = ASH
			rim.Material = Enum.Material.Slate
			rim.CFrame = cf
			local core = newPart(Vector3.new(0.01, 0.1, len + 0.2), folder)
			core.Color = EMBER
			core.Material = Enum.Material.Neon
			core.Transparency = 0.25
			core.CFrame = cf * CFrame.new(0, 0.04, 0)
			table.insert(fz.segments, { rim = rim, core = core, cf = cf, len = len, width = width, k = (k - 1) / math.max(count - 1, 1) })
		end
	end

	-- mancha escura no chão
	local sc = newPart(Vector3.new(0.25, 1, 1), folder)
	sc.Shape = Enum.PartType.Cylinder
	sc.Material = Enum.Material.Slate
	sc.Color = Color3.fromRGB(32, 24, 18)
	sc.Transparency = 0.3
	sc.CFrame = CFrame.new(fz.pos + UP * 0.05) * CFrame.Angles(0, 0, math.pi / 2)
	fz.scorch = sc

	-- brasas e cinzas (só perto da câmera)
	local em = newPart(Vector3.new(math.max(length * 0.5, 8), 1, math.max(length * 0.5, 8)), folder)
	em.Transparency = 1
	em.CFrame = CFrame.new(fz.pos + UP * 0.5)
	local low = lowQuality()
	local embers = Instance.new("ParticleEmitter")
	embers.Texture = TEX.specks
	embers.Shape = Enum.ParticleEmitterShape.Box
	embers.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	embers.Lifetime = NumberRange.new(1.2, 2.4)
	embers.Speed = NumberRange.new(5, 14)
	embers.SpreadAngle = Vector2.new(25, 25)
	embers.Acceleration = Vector3.new(0, 4, 0)
	embers.Drag = 1
	embers.Size = ns({ { 0, 0.5 }, { 0.5, 0.35 }, { 1, 0 } })
	embers.Transparency = ns({ { 0, 0 }, { 0.7, 0.15 }, { 1, 1 } })
	embers.Color = ColorSequence.new(EMBER)
	embers.LightEmission = 1
	embers.Brightness = 4
	embers.LightInfluence = 0
	embers.Rate = low and 3 or 7
	embers.Enabled = false
	embers.Parent = em
	local wisp = Instance.new("ParticleEmitter")
	wisp.Texture = TEX.ash
	wisp.Shape = Enum.ParticleEmitterShape.Box
	wisp.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	wisp.Lifetime = NumberRange.new(3, 5)
	wisp.Speed = NumberRange.new(3, 6)
	wisp.SpreadAngle = Vector2.new(30, 30)
	wisp.Size = ns({ { 0, 4 }, { 1, 14 } })
	wisp.Transparency = ns({ { 0, 1 }, { 0.2, 0.62 }, { 1, 1 } })
	wisp.Color = ColorSequence.new(ROCK_DARK)
	wisp.LightInfluence = 0.5
	wisp.Rate = low and 0.6 or 1.2
	wisp.RotSpeed = NumberRange.new(-15, 15)
	wisp.Rotation = NumberRange.new(0, 360)
	wisp.Enabled = false
	wisp.Parent = em
	fz.emitters = { embers, wisp }
	fz.emitting = false

	-- pedaços de rocha que sobem e giram devagar
	local nr = low and 2 or rng:NextInteger(3, 5)
	for _ = 1, nr do
		local base = line[rng:NextInteger(1, #line)] + Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
		local p = newPart(Vector3.new(rng:NextNumber(1.4, 4.6), rng:NextNumber(0.8, 3.2), rng:NextNumber(1.4, 4)), folder)
		p.Material = Enum.Material.Slate
		local shade = rng:NextNumber(0.75, 1.15)
		p.Color = Color3.fromRGB(math.floor(112 * shade), math.floor(98 * shade), math.floor(84 * shade))
		table.insert(rocks, {
			part = p, fz = fz, base = base, hmax = rng:NextNumber(5, 26), rise = rng:NextNumber(3, 6.5), phase = rng:NextNumber(0, 6.28),
			spin = Vector3.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.5, 0.5), rng:NextNumber(-0.5, 0.5)),
			rot0 = CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28)),
		})
	end

	-- estrondo baixo quando a fissura abre perto (só nas que estão abrindo agora)
	if grow then
		local s = Instance.new("Sound")
		s.SoundId = MovementConfig.sounds.slam
		s.Volume = 0.45
		s.PlaybackSpeed = 0.5
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMaxDistance = 260
		s.Parent = em
		s:Play()
	end
	fissures[key] = fz
	return true
end

local function updateFissures(dt: number, camPos: Vector3, center: Vector3, radius: number)
	-- 4 vezes por segundo: sorteia as células em volta da câmera e cria as que a parede já passou
	scanClock -= dt
	if scanClock <= 0 then
		scanClock = 0.25
		local ci, cj = math.floor(camPos.X / CELL), math.floor(camPos.Z / CELL)
		for i = ci - CELL_RANGE, ci + CELL_RANGE do
			for j = cj - CELL_RANGE, cj + CELL_RANGE do
				local key = cellKey(i, j)
				if not fissures[key] then
					local cell = pending[key]
					if not cell and not decided[key] then
						decided[key] = true
						local rng = Random.new(SEED + i * 73856093 + j * 19349663)
						if rng:NextNumber() < 0.55 then
							cell = { x = (i + rng:NextNumber(0.15, 0.85)) * CELL, z = (j + rng:NextNumber(0.15, 0.85)) * CELL,
								seed = rng:NextInteger(1, 2 ^ 30) }
							pending[key] = cell
						end
					end
					if cell and not cell.queued then
						local d = Vector3.new(cell.x - center.X, 0, cell.z - center.Z).Magnitude
						if d > radius + 8 and Vector3.new(cell.x - camPos.X, 0, cell.z - camPos.Z).Magnitude < KEEP_DIST - 40 then
							cell.queued = true
							table.insert(queue, { key = key, cell = cell, grow = d - radius < 70 })
						end
					end
				end
			end
		end
		-- longe demais: some (e a célula pode ser criada de novo quando a câmera voltar)
		for key, fz in fissures do
			if (fz.pos - camPos).Magnitude > KEEP_DIST then
				destroyFissure(key)
				if pending[key] then pending[key].queued = false end
			end
		end
	end

	-- cria poucas por quadro
	local budget = 3
	while budget > 0 and #queue > 0 do
		local q = table.remove(queue, 1)
		budget -= 1
		local ok = createFissure(q.key, q.cell.x, q.cell.z, q.cell.seed, q.grow)
		if not ok then
			q.cell.queued = false
			pending[q.key] = nil -- terreno sem chão (água, prédio alto): esta célula fica sem fissura
		end
	end

	-- abre (cresce), liga as brasas perto da câmera
	for _, fz in fissures do
		if fz.age < 2.2 then
			fz.age += dt
			local g = smooth(fz.age / 2.2)
			for _, s in fz.segments do
				local sg = smooth((g * 1.3 - s.k * 0.9) / 0.4)
				local w = math.max(s.width * sg, 0.01)
				s.rim.Size = Vector3.new(w * 1.8, 0.12, s.len + 0.6)
				s.core.Size = Vector3.new(w * 0.62, 0.1, s.len + 0.2)
			end
			local d = fz.scorchSize * g
			fz.scorch.Size = Vector3.new(0.25, math.max(d, 0.1), math.max(d, 0.1))
			if fz.age >= 2.2 then
				for _, s in fz.segments do
					s.rim.Size = Vector3.new(s.width * 1.8, 0.12, s.len + 0.6)
					s.core.Size = Vector3.new(s.width * 0.62, 0.1, s.len + 0.2)
				end
				fz.scorch.Size = Vector3.new(0.25, fz.scorchSize, fz.scorchSize)
			end
		end
		local near = (fz.pos - camPos).Magnitude < EMBER_DIST
		if near ~= fz.emitting then
			fz.emitting = near
			for _, e in fz.emitters do e.Enabled = near end
		end
	end
end

-- rochas que flutuam (todas num único loop, em lote)
local bulkParts, bulkCFs = {}, {}
local function updateRocks(dt: number)
	table.clear(bulkParts)
	table.clear(bulkCFs)
	local now = os.clock()
	for i = #rocks, 1, -1 do
		local r = rocks[i]
		if r.dead or not r.part.Parent then
			table.remove(rocks, i)
		else
			local age = r.fz.grow and (now - r.fz.t0) or 99
			local rise = smooth((age - 1.2) / r.rise) -- sobe depois que a fissura abre
			local t = now
			local y = r.base.Y + 0.5 + r.hmax * rise + math.sin(t * 0.8 + r.phase) * 0.3 * rise
			local spin = CFrame.Angles(r.spin.X * t * rise, r.spin.Y * t * rise, r.spin.Z * t * rise)
			table.insert(bulkParts, r.part)
			table.insert(bulkCFs, CFrame.new(r.base.X, y, r.base.Z) * spin * r.rot0)
		end
	end
	if #bulkParts > 0 then
		Workspace:BulkMoveTo(bulkParts, bulkCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- API ----------------------------------------------------------------------------------------------------------------------------------

function ZoneVisuals.Update(center: Vector3, radius: number, dt: number)
	if not active then
		active = true
		build()
		rayParams.FilterDescendantsInstances = { root }
	end
	local cam = Workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or center
	layoutClock -= dt
	if layoutClock <= 0 or not segs[1] or not segs[1].flat then
		layoutClock = 0.05 -- a parede anda no máximo ~10 studs/s: 20 Hz basta
		layout(center, radius)
	end
	cull(dt, camPos)
	updateFissures(dt, camPos, center, radius)
	updateRocks(dt)

	local d = Vector3.new(camPos.X - center.X, 0, camPos.Z - center.Z).Magnitude
	local target = math.clamp((d - (radius - 40)) / 55, 0, 1)
	gasK += (target - gasK) * math.min(1, dt * 3)
	if gasK > 0.005 or gasCC then applyGas(gasK) end
end

function ZoneVisuals.Hide()
	if not active then return end
	active = false
	for key in fissures do destroyFissure(key) end
	table.clear(queue)
	table.clear(pending)
	table.clear(decided)
	table.clear(rocks)
	table.clear(segs)
	table.clear(shells)
	if root then root:Destroy() root = nil anchor = nil end
	gasK = 0
	applyGas(0)
end

return ZoneVisuals
