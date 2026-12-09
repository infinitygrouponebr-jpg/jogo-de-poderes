-- Visual do gás que fecha o mapa (só aparência, no cliente; o dano continua sendo do servidor, ZoneService).
-- Um gás CÓSMICO (violeta/índigo, com nebulosa rosa e azul e raios) cerca a área segura e o mapa fora dela se desfaz:
--   • parede de gás: cascas translúcidas (de longe) + colunas de partículas nos trechos perto da câmera. Cada coluna solta
--     fumaça violeta, nebulosa rosa/azul, espirais giratórias, estrelas, lascas de pedra levadas pelo vento e RAIOS cósmicos
--     (violeta, com clarão de luz, clarão nas cascas e na tela e um trovão grave);
--   • dentro do gás: vento de tempestade em volta da câmera (riscos de vento, lascas e poeira passando) e a atmosfera e a cor da
--     tela viram violeta cósmico (efeitos locais, restaurados ao sair). O vidro das janelas vira plástico liso durante a partida: o vidro
--     do Roblox refrata só a cena opaca e mostraria o mundo sem parede, sem gás e sem cor de tela;
--   • "a cidade sendo destruída": campo de destroços (lajes, vigas, tijolos, chapas) que sobem em espiral girando em volta da
--     parede, perto da câmera. É truque visual: peças soltas que nascem do chão no gás, a cidade de verdade não é tocada;
--   • fissuras: quando a parede passa por um trecho de chão ele racha (linhas escuras com brasa por dentro), escurece, solta
--     brasas e cinzas, e lajes do chão e pedaços de rocha sobem e giram, como se o mapa se desfizesse. Tudo determinístico por
--     célula (todos veem as mesmas fissuras) e só perto da câmera.
-- Nada disso tem colisão nem consulta física (CanCollide/CanQuery/CanTouch desligados).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local MovementConfig = require(RS:WaitForChild("LXSTRZG_Movement"):WaitForChild("MovementConfig"))
local Settings = require(script.Parent.Parent.Settings)

-- rocha (cinza-terra, só nos destroços, lascas e fissuras) e o cósmico (violeta/azul/rosa: a névoa em si, raios, estrelas e nebulosa)
local ROCK = Color3.fromRGB(136, 124, 112)
local ROCK_MID = Color3.fromRGB(108, 98, 90)
local ROCK_DARK = Color3.fromRGB(60, 54, 50)
local ASH = Color3.fromRGB(22, 18, 16)
local EMBER = Color3.fromRGB(255, 104, 30)
local COSMIC = Color3.fromRGB(156, 112, 255)
local COSMIC_DEEP = Color3.fromRGB(84, 58, 148)
-- a névoa em si é CÓSMICA (violeta/índigo com nebulosa rosa e azul); rocha ficou só nos destroços, lascas e fissuras
local GAS = Color3.fromRGB(112, 80, 196)
local GAS_MID = Color3.fromRGB(76, 56, 150)
local GAS_DARK = Color3.fromRGB(34, 24, 72)
local NEB_PINK = Color3.fromRGB(204, 96, 214)
local NEB_BLUE = Color3.fromRGB(84, 128, 240)
local BOLT = Color3.fromRGB(214, 192, 255)
local STAR_A = Color3.fromRGB(150, 210, 255)
local STAR_B = Color3.fromRGB(255, 150, 230)
local UP = Vector3.new(0, 1, 0)

-- só IDs da biblioteca do projeto (roblox-vfx-style/references/textures.md)
local TEX = {
	smoke = "rbxassetid://14006773822",  -- fumaça (4x4)
	wind = "rbxassetid://12144047227",   -- fumaça de vento (4x4)
	ash = "rbxassetid://10180479311",    -- fumaça escura
	specks = "rbxassetid://8068783649",  -- pontos brilhantes
	bolt = "rbxassetid://16664675233",   -- raio (4x4)
	star = "rbxassetid://1851669703",    -- estrela (brilho)
	star2 = "rbxassetid://10598374841",  -- estrela azul
	spiral = "rbxassetid://16950679789", -- espiral de vento
	rocks = "rbxassetid://12111686783",  -- pedras (2x2)
	streak = "rbxassetid://8985611391",  -- risco de vento
}

local SEGMENTS = 72           -- colunas de gás em volta do círculo
local ACTIVE_DIST = 540       -- só os trechos da parede mais perto da câmera emitem partículas
local MAX_ACTIVE = 24
local CELL = 56               -- células das fissuras
local CELL_RANGE = 6          -- células (em cada direção) em volta da câmera
local KEEP_DIST = 470         -- depois disso a fissura some (e volta a ser criada ao chegar perto)
local EMBER_DIST = 230        -- brasas e cinzas só até aqui
local SEED = 7731
local DEBRIS_DIST = 560       -- destroços só quando a câmera está a menos disso da parede
-- atmosfera de quem está DENTRO do gás (visão ruim: só enxerga até certo alcance; o valor é ajustado olhando o jogo)
local GAS_VIEW = { Density = 0.95, Offset = 0, Haze = 3 }
local MAX_ROCKS = 360         -- teto de peças de rocha/laje nas fissuras

local ZoneVisuals = {}

local function ns(points: { { number } }): NumberSequence
	local k = {}
	for _, p in points do table.insert(k, NumberSequenceKeypoint.new(p[1], p[2], p[3] or 0)) end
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

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	for k, v in props do (e :: any)[k] = v end
	e.Parent = parent
	return e
end

local function grid4(props: { [string]: any }): { [string]: any }
	props.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
	props.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
	return props
end

-- Raiz de tudo no mundo --------------------------------------------------------------------------------------------------------

local root: Folder? = nil
local anchor: Part? = nil        -- onde ficam as cascas (adornos)
local shells = {}                -- { adorno, y, espessura, transparência e cor base } (paredes ocas) e faixas (cobrem o chão fora da área)
local segs = {}                  -- colunas de gás
local active = false
local flashK = 0                 -- clarão dos raios (0..1): cascas e tela
local storm = nil                -- vento de tempestade em volta da câmera
local windDir = Vector3.new(0, 0, 1)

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
		table.insert(shells, { ad = ad, kind = kind, y = y, thick = thick, t = transparency, color = color })
	end
	-- A parede é OPACA e alta: de dentro da área ninguém enxerga o que há atrás do gás (nem por cima: 1200 studs). As camadas de
	-- fora e as colunas de partículas dão o volume por cima do miolo escuro.
	shell("wall", 600, 1200, 1.2, 0.03, GAS_DARK)
	shell("wall", 260, 520, 3, 0.7, GAS)
	shell("wall", 90, 180, 7, 0.6, GAS_MID)
	shell("wall", 25, 50, 16, 0.5, GAS_DARK)
	-- gás sobre o chão FORA da área (três camadas que ralam para cima; ralo o bastante para ver as fissuras)
	shell("floor", 7, 14, 0, 0.66, GAS_MID)
	shell("floor", 21, 42, 0, 0.84, GAS)
	shell("floor", 55, 110, 0, 0.93, GAS)

	-- colunas de partículas (perto da câmera)
	local low = lowQuality()
	local q = low and 0.5 or 1
	for i = 1, SEGMENTS do
		local ang = (i - 0.5) / SEGMENTS * math.pi * 2
		local tangent = Vector3.new(-math.sin(ang), 0, math.cos(ang)) -- sentido da tempestade (anti-horário)
		local p = newPart(Vector3.new(10, 130, 6), f)
		p.Name = "GasColumn" .. i
		p.Transparency = 1
		local gas = emitter(p, grid4({
			Texture = TEX.smoke, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(7, 10), Speed = NumberRange.new(2, 6), SpreadAngle = Vector2.new(180, 180),
			Acceleration = tangent * 3 + Vector3.new(0, 1.5, 0),
			Size = ns({ { 0, 30 }, { 0.3, 52 }, { 1, 70 } }),
			Transparency = ns({ { 0, 1 }, { 0.14, 0.45 }, { 0.7, 0.55 }, { 1, 1 } }),
			Color = ColorSequence.new(GAS_MID, GAS), LightEmission = 0.22, LightInfluence = 0.15, Brightness = 1.3,
			RotSpeed = NumberRange.new(-14, 14), Rotation = NumberRange.new(0, 360), Rate = 2 * q,
		}))
		local ash = emitter(p, {
			Texture = TEX.ash, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(6, 9), Speed = NumberRange.new(2, 5), SpreadAngle = Vector2.new(180, 180),
			Size = ns({ { 0, 20 }, { 1, 46 } }),
			Transparency = ns({ { 0, 1 }, { 0.2, 0.6 }, { 0.75, 0.66 }, { 1, 1 } }),
			Color = ColorSequence.new(GAS_DARK), LightEmission = 0, LightInfluence = 0.2, ZOffset = -0.05,
			RotSpeed = NumberRange.new(-10, 10), Rotation = NumberRange.new(0, 360), Rate = 1 * q,
		})
		-- nebulosa roxa (a parte "cósmica" da fumaça: aparece menos que a rocha)
		local neb = emitter(p, grid4({
			Texture = TEX.smoke, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(6, 9), Speed = NumberRange.new(3, 8), SpreadAngle = Vector2.new(180, 180),
			Acceleration = tangent * 6,
			Size = ns({ { 0, 26 }, { 0.4, 46 }, { 1, 64 } }),
			Transparency = ns({ { 0, 1 }, { 0.2, 0.62 }, { 0.7, 0.72 }, { 1, 1 } }),
			Color = ColorSequence.new(NEB_PINK, NEB_BLUE), LightEmission = 0.6, LightInfluence = 0.05, Brightness = 2,
			RotSpeed = NumberRange.new(-24, 24), Rotation = NumberRange.new(0, 360), Rate = 1.4 * q,
		}))
		-- espirais giratórias (a tempestade rodando)
		local swirl = emitter(p, {
			Texture = TEX.spiral, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(4, 6), Speed = NumberRange.new(0, 2),
			Size = ns({ { 0, 40 }, { 0.5, 86 }, { 1, 120 } }),
			Transparency = ns({ { 0, 1 }, { 0.25, 0.84 }, { 0.7, 0.9 }, { 1, 1 } }),
			Color = ColorSequence.new(COSMIC, NEB_BLUE), LightEmission = 0.7, LightInfluence = 0, Brightness = 2,
			RotSpeed = NumberRange.new(-70, -30), Rotation = NumberRange.new(0, 360), Rate = 0.45 * q,
		})
		-- estrelas e poeira cósmica
		local stars = emitter(p, {
			Texture = TEX.star, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(2.5, 4.5), Speed = NumberRange.new(3, 10), SpreadAngle = Vector2.new(180, 180),
			Acceleration = tangent * 8,
			Size = ns({ { 0, 0 }, { 0.15, 3.2, 1.4 }, { 0.6, 2, 1 }, { 1, 0 } }),
			Transparency = ns({ { 0, 1 }, { 0.1, 0 }, { 0.8, 0.2 }, { 1, 1 } }),
			Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, STAR_A), ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(1, STAR_B) }),
			LightEmission = 1, LightInfluence = 0, Brightness = 6, ZOffset = 1,
			RotSpeed = NumberRange.new(-40, 40), Rotation = NumberRange.new(0, 360), Rate = 7 * q,
		})
		-- lascas de pedra levadas pelo vento (sobem e giram em volta da parede)
		local chips = emitter(p, grid4({
			Texture = TEX.rocks, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(4, 6.5), Speed = NumberRange.new(10, 26), SpreadAngle = Vector2.new(180, 180),
			Acceleration = tangent * 20 + Vector3.new(0, 7, 0), Drag = 0.4,
			Size = ns({ { 0, 2.4, 1.4 }, { 1, 1.6, 1 } }),
			Transparency = ns({ { 0, 1 }, { 0.08, 0 }, { 0.85, 0 }, { 1, 1 } }),
			Color = ColorSequence.new(ROCK_MID), LightInfluence = 0.8,
			RotSpeed = NumberRange.new(-260, 260), Rotation = NumberRange.new(0, 360), Rate = 5 * q,
		}))
		chips.FlipbookMode = Enum.ParticleFlipbookMode.Random
		chips.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
		-- raio (disparo manual: s.bolt:Emit)
		local bolt = emitter(p, grid4({
			Texture = TEX.bolt, Orientation = Enum.ParticleOrientation.FacingCameraWorldUp,
			Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(0.26, 0.34), Speed = NumberRange.new(0),
			Size = ns({ { 0, 46 }, { 1, 74 } }),
			Transparency = ns({ { 0, 0 }, { 0.55, 0.1 }, { 1, 1 } }),
			Color = ColorSequence.new(BOLT), LightEmission = 1, LightInfluence = 0, Brightness = 14, ZOffset = 2, Rate = 0,
		}))
		bolt.Enabled = true
		-- névoa rasteira empurrada para fora da parede
		local mist = newPart(Vector3.new(10, 4, 140), f)
		mist.Name = "GasMist" .. i
		mist.Transparency = 1
		local m = emitter(mist, grid4({
			Texture = TEX.wind, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(5, 7), Speed = NumberRange.new(2, 4), SpreadAngle = Vector2.new(60, 60),
			Size = ns({ { 0, 18 }, { 1, 34 } }),
			Transparency = ns({ { 0, 1 }, { 0.2, 0.55 }, { 0.8, 0.62 }, { 1, 1 } }),
			Color = ColorSequence.new(GAS_MID), LightEmission = 0.2, LightInfluence = 0.15, Brightness = 1.2,
			RotSpeed = NumberRange.new(-20, 20), Rotation = NumberRange.new(0, 360), Rate = 2.4 * q,
		}))
		segs[i] = { part = p, mist = mist, toggle = { gas, ash, neb, swirl, stars, chips, m }, bolt = bolt, on = false,
			dist = math.huge, flash = 0, light = nil }
	end

	-- vento de tempestade em volta da câmera (só com a câmera no gás: a taxa acompanha gasK)
	local sp = newPart(Vector3.new(90, 50, 90), f)
	sp.Name = "GasStorm"
	sp.Transparency = 1
	storm = {
		part = sp,
		streaks = emitter(sp, {
			Texture = TEX.streak, Orientation = Enum.ParticleOrientation.VelocityParallel, EmissionDirection = Enum.NormalId.Front,
			Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(0.8, 1.2), Speed = NumberRange.new(110, 170), SpreadAngle = Vector2.new(4, 4),
			Size = ns({ { 0, 6 }, { 1, 6 } }), Transparency = ns({ { 0, 1 }, { 0.15, 0.45 }, { 0.8, 0.55 }, { 1, 1 } }),
			Color = ColorSequence.new(Color3.fromRGB(176, 150, 245)), LightEmission = 0.6, Brightness = 2, LightInfluence = 0.1,
		}),
		chips = emitter(sp, grid4({
			Texture = TEX.rocks, EmissionDirection = Enum.NormalId.Front,
			Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(1.0, 1.6), Speed = NumberRange.new(80, 130), SpreadAngle = Vector2.new(10, 10),
			Acceleration = Vector3.new(0, 4, 0), Size = ns({ { 0, 1.6, 1 }, { 1, 1.2, 0.8 } }),
			Transparency = ns({ { 0, 1 }, { 0.1, 0 }, { 0.85, 0 }, { 1, 1 } }),
			Color = ColorSequence.new(ROCK_MID), LightInfluence = 0.8,
			RotSpeed = NumberRange.new(-420, 420), Rotation = NumberRange.new(0, 360),
		})),
		dust = emitter(sp, grid4({
			Texture = TEX.wind, EmissionDirection = Enum.NormalId.Front,
			Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(1.2, 1.8), Speed = NumberRange.new(60, 100), SpreadAngle = Vector2.new(8, 8),
			Size = ns({ { 0, 16 }, { 1, 34 } }), Transparency = ns({ { 0, 1 }, { 0.2, 0.62 }, { 0.8, 0.7 }, { 1, 1 } }),
			Color = ColorSequence.new(GAS_MID), LightEmission = 0.3, LightInfluence = 0.15, Brightness = 1.4,
			RotSpeed = NumberRange.new(-60, 60), Rotation = NumberRange.new(0, 360),
		})),
		sparks = emitter(sp, {
			Texture = TEX.specks, EmissionDirection = Enum.NormalId.Front,
			Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Lifetime = NumberRange.new(0.7, 1.2), Speed = NumberRange.new(90, 150), SpreadAngle = Vector2.new(6, 6),
			Size = ns({ { 0, 0.7 }, { 1, 0.3 } }), Transparency = ns({ { 0, 0.1 }, { 0.8, 0.2 }, { 1, 1 } }),
			Color = ColorSequence.new(COSMIC), LightEmission = 1, Brightness = 12, LightInfluence = 0,
		}),
	}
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
			for _, e in s.toggle do e.Enabled = on end
		end
	end
end

-- Raios cósmicos ---------------------------------------------------------------------------------------------------------------------

local flashClock = 1
local lastThunder = 0

local function thunder(part: BasePart, dist: number)
	local now = os.clock()
	if now - lastThunder < 0.8 or dist > 520 then return end
	lastThunder = now
	task.delay(math.min(dist / 340, 1.3), function()
		if not root or not part.Parent then return end
		local s = Instance.new("Sound")
		s.SoundId = MovementConfig.sounds.slam -- (o som do pouso, bem grave: sem ID de trovão no projeto)
		s.Volume = 0.55 * (1 - dist / 600)
		s.PlaybackSpeed = 0.3 + math.random() * 0.12
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMaxDistance = 700
		s.Parent = part
		s:Play()
		Debris:AddItem(s, 9)
	end)
end

local function strike(s, camPos: Vector3)
	s.bolt:Emit(1)
	if math.random() < 0.35 then task.delay(0.09, function() if s.bolt.Parent then s.bolt:Emit(1) end end) end
	if not s.light then
		local l = Instance.new("PointLight")
		l.Color = COSMIC
		l.Range = 120
		l.Shadows = false
		l.Enabled = false
		l.Parent = s.part
		s.light = l
	end
	s.flash = 1
	s.light.Enabled = true
	local dist = (s.flat - Vector3.new(camPos.X, 0, camPos.Z)).Magnitude
	flashK = math.max(flashK, math.clamp(1 - dist / 520, 0.08, 0.7))
	thunder(s.part, dist)
end

local function updateStorm(dt: number, camPos: Vector3)
	-- clarão decai e apaga as luzes
	flashK = math.max(0, flashK - dt * 3.2)
	for _, s in segs do
		if s.flash > 0 then
			s.flash = math.max(0, s.flash - dt * 3.5)
			if s.light then
				s.light.Brightness = 7 * s.flash
				if s.flash <= 0 then s.light.Enabled = false end
			end
		end
	end
	-- sorteia um raio de vez em quando, nos trechos ativos (mais perto da câmera)
	flashClock -= dt
	if flashClock <= 0 then
		flashClock = lowQuality() and (1 + math.random() * 1.6) or (0.5 + math.random() * 1.2)
		local on = {}
		for _, s in segs do
			if s.on then table.insert(on, s) end
		end
		if #on > 0 then strike(on[math.random(1, #on)], camPos) end
	end
	-- o clarão acende as cascas
	for _, sh in shells do
		sh.ad.Transparency = sh.t - flashK * 0.1
		sh.ad.Color3 = sh.color:Lerp(BOLT, flashK * 0.4)
	end
end

-- Gás na tela: atmosfera e cor ficam violeta cósmico quando a câmera está no gás ------------------------------------------------------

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
	local flash = flashK * k
	if gasCC then
		-- tom CÓSMICO: violeta/índigo (antes era bege de terra); saturação reduzida só um pouco para a cidade não ficar colorida demais
		gasCC.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(190, 160, 255), k):Lerp(Color3.fromRGB(226, 206, 255), flash * 0.6)
		gasCC.Saturation = -0.3 * k
		gasCC.Brightness = -0.05 * k + 0.16 * flash
		gasCC.Contrast = 0.12 * k
	end
	if atmosphere and original then
		-- (medido no Studio: com Haze alto e cores escuras a atmosfera do jogo, que é azul, virava verde-água/oliva e escondia tudo;
		-- valores moderados; agora violeta, na mesma família do azul do céu, então não vira oliva)
		atmosphere.Color = original.Color:Lerp(Color3.fromRGB(150, 120, 225), k)
		atmosphere.Decay = original.Decay:Lerp(Color3.fromRGB(96, 70, 170), k)
		-- visão curta dentro do gás: a atmosfera fecha (GAS_VIEW) e as coisas distantes somem no violeta
		atmosphere.Density = lerp(original.Density, GAS_VIEW.Density, k)
		atmosphere.Offset = lerp(original.Offset, GAS_VIEW.Offset, k)
		atmosphere.Haze = lerp(original.Haze, GAS_VIEW.Haze, k)
		atmosphere.Glare = lerp(original.Glare, 0, k)
	end
end

-- Vidro (Material.Glass) ---------------------------------------------------------------------------------------------------------------
-- O vidro do Roblox refrata só a cena opaca que está atrás dele: olhando por uma janela NÃO aparecem as coisas translúcidas (a parede
-- de gás, as cascas, a fumaça) nem a névoa e a cor de tela; pela porta aberta o gás aparece e pela janela se via a cidade clara, de dia,
-- além do gás. Isso vale também para quem está dentro da área segura olhando para a parede (e não só dentro do gás). Por isso, enquanto o
-- visual da zona está ligado (partida), as peças de vidro viram plástico liso (mesma cor e transparência), desenhado junto com o resto da
-- cena e que mostra a parede, a névoa e a cor. Fora da partida (Hide) voltam a ser vidro.
local GLASS = Enum.Material.Glass
local GLASS_SWAP = Enum.Material.SmoothPlastic
-- peças que são de vidro de verdade (o cliente é quem troca). Tabela FORTE de propósito: com chaves fracas o Roblox pode soltar as
-- instâncias da tabela e o vidro ficaria preso em plástico para sempre.
local glassSet: { [BasePart]: boolean } = {}
local glassSwapped = false
local glassScanned = false
local glassConn: RBXScriptConnection? = nil

local function noteGlass(d: Instance)
	if d:IsA("BasePart") and d.Material == GLASS then
		glassSet[d] = true
		if glassSwapped then d.Material = GLASS_SWAP end
	end
end

local function setGlassSwapped(on: boolean)
	if on == glassSwapped then return end
	glassSwapped = on
	for p in glassSet do
		if p.Parent then p.Material = on and GLASS_SWAP or GLASS else glassSet[p] = nil end -- (saiu do mundo pelo streaming)
	end
end

-- procura o vidro que já existe (aos poucos, para não travar) e acompanha o que o streaming trouxer depois
local function startGlassScan()
	glassScanned = true
	glassConn = Workspace.DescendantAdded:Connect(noteGlass)
	task.spawn(function()
		local n = 0
		for _, d in Workspace:GetDescendants() do
			if not glassScanned then return end
			noteGlass(d)
			n += 1
			if n % 3000 == 0 then task.wait() end
		end
	end)
end

-- liga a troca durante toda a partida (a parede de gás é visível de qualquer lugar do mapa, não só de dentro do gás)
local function ensureGlassSwapped()
	if not glassScanned then startGlassScan() end
	setGlassSwapped(true)
end

local function stopGlass()
	setGlassSwapped(false)
	table.clear(glassSet)
	glassScanned = false
	if glassConn then glassConn:Disconnect() glassConn = nil end
end

-- Vento de tempestade em volta da câmera (só quando ela está no gás) -------------------------------------------------------------------

local function updateWind(camPos: Vector3, center: Vector3)
	if not storm then return end
	local ang = math.atan2(camPos.Z - center.Z, camPos.X - center.X)
	windDir = Vector3.new(-math.sin(ang), 0.06, math.cos(ang)).Unit -- anti-horário, como as colunas
	local pos = camPos - windDir * 55 + Vector3.new(0, 8, 0)
	storm.part.CFrame = CFrame.lookAt(pos, pos + windDir)
	local k = gasK
	local q = lowQuality() and 0.5 or 1
	local on = k > 0.03
	for _, key in { "streaks", "chips", "dust", "sparks" } do storm[key].Enabled = on end
	storm.streaks.Rate = 26 * k * q
	storm.chips.Rate = 16 * k * q
	storm.dust.Rate = 5 * k * q
	storm.sparks.Rate = 14 * k * q
end

-- Destroços que sobem em espiral em volta da parede (truque visual de "a cidade se desfazendo") -------------------------------------

local slots = {}
local debrisOn = false
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local KINDS = {
	{ mat = Enum.Material.Concrete, col = { 150, 148, 142 }, make = function(r) return Vector3.new(r:NextNumber(4, 9), r:NextNumber(0.5, 1.2), r:NextNumber(3, 7)) end },   -- laje
	{ mat = Enum.Material.WoodPlanks, col = { 112, 84, 58 }, make = function(r) return Vector3.new(r:NextNumber(0.6, 1.2), r:NextNumber(0.6, 1.2), r:NextNumber(5, 11)) end }, -- viga
	{ mat = Enum.Material.Brick, col = { 140, 76, 60 }, make = function(r) return Vector3.new(r:NextNumber(1.5, 4), r:NextNumber(1, 3), r:NextNumber(1.5, 4)) end },          -- bloco de tijolo
	{ mat = Enum.Material.Concrete, col = { 205, 198, 186 }, make = function(r) return Vector3.new(r:NextNumber(2, 5), r:NextNumber(0.4, 1), r:NextNumber(2, 5)) end },       -- reboco de parede
	{ mat = Enum.Material.Slate, col = { 88, 80, 74 }, make = function(r) return Vector3.new(r:NextNumber(1.5, 5), r:NextNumber(1, 3.5), r:NextNumber(1.5, 4.5)) end },        -- rocha
	{ mat = Enum.Material.Metal, col = { 128, 132, 138 }, make = function(r) return Vector3.new(r:NextNumber(3, 6), 0.25, r:NextNumber(2.5, 5)) end },                       -- chapa
}

local function respawn(slot, center: Vector3, radius: number, camPos: Vector3, now: number, staggered: boolean)
	local r = slot.rng
	local ac = math.atan2(camPos.Z - center.Z, camPos.X - center.X)
	local half = math.min(380 / math.max(radius, 60), math.pi)
	slot.a0 = ac + r:NextNumber(-half, half)
	slot.off = r:NextNumber(-14, 46)
	slot.life = r:NextNumber(7, 12)
	slot.t0 = now - (staggered and r:NextNumber(0, slot.life) or 0)
	slot.lift = r:NextNumber(30, 120)
	slot.tang = r:NextNumber(22, 50)
	slot.drift = r:NextNumber(-4, 9)
	slot.spin = Vector3.new(r:NextNumber(-2.4, 2.4), r:NextNumber(-2.4, 2.4), r:NextNumber(-2.4, 2.4))
	slot.rot0 = CFrame.Angles(r:NextNumber(0, 6.28), r:NextNumber(0, 6.28), r:NextNumber(0, 6.28))
	slot.phase = r:NextNumber(0, 6.28)
	local rr = radius + slot.off
	local x, z = center.X + math.cos(slot.a0) * rr, center.Z + math.sin(slot.a0) * rr
	local hit = Workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -700, 0), rayParams)
	slot.y0 = (hit and hit.Material ~= Enum.Material.Water) and hit.Position.Y or 4
end

local function buildDebris(center: Vector3, radius: number, camPos: Vector3)
	local n = lowQuality() and 22 or 56
	local now = os.clock()
	for i = 1, n do
		local r = Random.new(SEED + i * 977)
		local kind = KINDS[r:NextInteger(1, #KINDS)]
		local p = newPart(kind.make(r), root :: Instance)
		p.Name = "Debris" .. i
		p.Material = kind.mat
		local shade = r:NextNumber(0.8, 1.15)
		p.Color = Color3.fromRGB(math.min(255, math.floor(kind.col[1] * shade)), math.min(255, math.floor(kind.col[2] * shade)),
			math.min(255, math.floor(kind.col[3] * shade)))
		p.Transparency = 1
		local slot = { part = p, rng = Random.new(SEED + i * 31337) }
		respawn(slot, center, radius, camPos, now, true)
		slots[i] = slot
	end
end

local debrisParts, debrisCFs = {}, {}
local function updateDebris(center: Vector3, radius: number, camPos: Vector3, now: number)
	local d = (Vector3.new(camPos.X - center.X, 0, camPos.Z - center.Z)).Magnitude
	local near = math.abs(d - radius) < DEBRIS_DIST
	if near and not debrisOn then
		debrisOn = true
		if #slots == 0 then
			buildDebris(center, radius, camPos)
		else
			for _, s in slots do
				s.part.Parent = root
				respawn(s, center, radius, camPos, now, true)
			end
		end
	elseif not near and debrisOn then
		debrisOn = false
		for _, s in slots do s.part.Parent = nil end
	end
	if not debrisOn then return end
	table.clear(debrisParts)
	table.clear(debrisCFs)
	for _, s in slots do
		local age = now - s.t0
		if age >= s.life then
			respawn(s, center, radius, camPos, now, false)
			age = 0
		end
		local k = age / s.life
		local e = 1 - (1 - k) * (1 - k)
		local ang = s.a0 + s.tang * age / math.max(radius, 60)
		local rr = radius + s.off + s.drift * age
		local y = s.y0 + 1 + s.lift * e + math.sin(age * 1.4 + s.phase) * 1.5
		local cf = CFrame.new(center.X + math.cos(ang) * rr, y, center.Z + math.sin(ang) * rr)
			* CFrame.Angles(s.spin.X * age, s.spin.Y * age, s.spin.Z * age) * s.rot0
		table.insert(debrisParts, s.part)
		table.insert(debrisCFs, cf)
		s.part.Transparency = k < 0.12 and lerp(1, 0, k / 0.12) or (k > 0.75 and lerp(0, 1, (k - 0.75) / 0.25) or 0)
	end
	Workspace:BulkMoveTo(debrisParts, debrisCFs, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Fissuras (o chão se decompõe) -------------------------------------------------------------------------------------------------------

local fissures = {}   -- [chave] = fissura criada
local pending = {}    -- [chave] = { x, z, seed } células com fissura que a parede ainda não alcançou
local queue = {}      -- fissuras a criar (poucas por quadro)
local decided = {}    -- [chave] = true quando a célula já foi sorteada
local scanClock = 0
local rocks = {}      -- peças de rocha/laje que flutuam: { part, fissura, base, hmax, rise, phase, w }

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

-- uma fissura: linha irregular de segmentos (borda escura + núcleo de brasa), mancha escura no chão, brasas, cinzas, lajes e rochas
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
	local embers = emitter(em, {
		Texture = TEX.specks, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Lifetime = NumberRange.new(1.2, 2.4), Speed = NumberRange.new(5, 14), SpreadAngle = Vector2.new(25, 25),
		Acceleration = Vector3.new(0, 4, 0), Drag = 1, Size = ns({ { 0, 0.5 }, { 0.5, 0.35 }, { 1, 0 } }),
		Transparency = ns({ { 0, 0 }, { 0.7, 0.15 }, { 1, 1 } }), Color = ColorSequence.new(EMBER),
		LightEmission = 1, Brightness = 4, LightInfluence = 0, Rate = low and 3 or 7,
	})
	local wisp = emitter(em, {
		Texture = TEX.ash, Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Lifetime = NumberRange.new(3, 5), Speed = NumberRange.new(3, 6), SpreadAngle = Vector2.new(30, 30),
		Size = ns({ { 0, 4 }, { 1, 14 } }), Transparency = ns({ { 0, 1 }, { 0.2, 0.62 }, { 1, 1 } }),
		Color = ColorSequence.new(GAS_DARK), LightInfluence = 0.2, Rate = low and 0.6 or 1.2,
		RotSpeed = NumberRange.new(-15, 15), Rotation = NumberRange.new(0, 360),
	})
	fz.emitters = { embers, wisp }
	fz.emitting = false

	-- pedaços do chão que sobem e giram: rochas, tijolos e lajes inteiras (a laje sobe devagar, meio de lado)
	local nr = low and 3 or rng:NextInteger(6, 9)
	for i = 1, nr do
		if #rocks >= MAX_ROCKS then break end
		local base = line[rng:NextInteger(1, #line)] + Vector3.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3))
		local slab = i <= 2
		local p
		if slab then
			p = newPart(Vector3.new(rng:NextNumber(7, 14), rng:NextNumber(0.8, 1.4), rng:NextNumber(6, 11)), folder)
			p.Material = Enum.Material.Concrete
			p.Color = Color3.fromRGB(108 + rng:NextInteger(-10, 14), 104 + rng:NextInteger(-10, 14), 98 + rng:NextInteger(-10, 14))
		else
			p = newPart(Vector3.new(rng:NextNumber(1.4, 4.6), rng:NextNumber(0.8, 3.2), rng:NextNumber(1.4, 4)), folder)
			local brick = rng:NextNumber() < 0.28
			p.Material = brick and Enum.Material.Brick or Enum.Material.Slate
			local shade = rng:NextNumber(0.75, 1.15)
			p.Color = brick and Color3.fromRGB(math.floor(140 * shade), math.floor(76 * shade), math.floor(60 * shade))
				or Color3.fromRGB(math.floor(112 * shade), math.floor(98 * shade), math.floor(84 * shade))
		end
		table.insert(rocks, {
			part = p, fz = fz, base = base, hmax = slab and rng:NextNumber(4, 12) or rng:NextNumber(8, 40),
			rise = rng:NextNumber(3, 6.5), phase = rng:NextNumber(0, 6.28),
			spin = slab and Vector3.new(rng:NextNumber(-0.12, 0.12), rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.12, 0.12))
				or Vector3.new(rng:NextNumber(-0.7, 0.7), rng:NextNumber(-0.7, 0.7), rng:NextNumber(-0.7, 0.7)),
			rot0 = slab and CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, 6.28), rng:NextNumber(-0.25, 0.25))
				or CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28)),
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
						if rng:NextNumber() < 0.65 then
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
	updateStorm(dt, camPos)
	updateFissures(dt, camPos, center, radius)
	updateRocks(dt)
	updateDebris(center, radius, camPos, os.clock())

	local d = Vector3.new(camPos.X - center.X, 0, camPos.Z - center.Z).Magnitude
	local target = math.clamp((d - (radius - 40)) / 55, 0, 1)
	gasK += (target - gasK) * math.min(1, dt * 3)
	updateWind(camPos, center)
	ensureGlassSwapped()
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
	table.clear(slots)
	debrisOn = false
	storm = nil
	flashK = 0
	if root then root:Destroy() root = nil anchor = nil end
	gasK = 0
	stopGlass()
	applyGas(0)
end

return ZoneVisuals
