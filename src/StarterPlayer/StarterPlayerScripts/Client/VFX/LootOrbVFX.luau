-- Orbes de poder no chão (só apresentação, skill roblox-vfx-style). O servidor cria só o ponto de coleta, invisível, com
-- os atributos Kind = "Orb" e PowerId (LootService); aqui o cliente desenha, para cada orbe:
--   * a arte do poder: Fogo = brasa viva com cinzas e fagulhas subindo, Punho Elétrico = núcleo azul com arcos e dois
--     fragmentos orbitando, Singularidade = esfera escura com aro roxo, disco de acreção e partículas sendo sugadas;
--   * uma flutuação suave (sobe e desce, gira devagar);
--   * o NOME do poder acima da orbe, que aparece (fade) quando o jogador chega perto;
--   * a coleta com tempo (segurar F): o servidor manda OrbChannel/OrbCollected e aqui o cliente mostra uma barra, o braço
--     direito esticado para a orbe, um fluxo de energia orbe -> mão -> corpo e, no fim, um brilho sutil no jogador na cor do poder;
--   * o jogador local vira para a orbe enquanto segura F (mesmo método do CastFacing: desliga o AutoRotate e gira o corpo);
--   * um pequeno brilho ao ser coletada.
-- Poder sem estilo próprio (futuro) usa o estilo padrão com a cor da categoria. Nada aqui decide coleta ou dano.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Debris = game:GetService("Debris")
local RS = game:GetService("ReplicatedStorage")

local K = require(script.Parent.VFXKit)
local P = K.preset
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Icons = require(RS.Shared.Config.Icons)
local Settings = require(script.Parent.Parent.Settings)

local LootOrbVFX = {}

local NAME_SHOW_DIST = 26   -- o nome começa a aparecer a esta distância (studs)
local NAME_FULL_DIST = 15   -- e fica 100% visível daqui para perto
local SLEEP_DIST = 130      -- além disto o VFX da orbe dorme (sem partículas)
local BOB_HEIGHT = 0.42
local BOB_SPEED = 1.5
local BODY_SCALE = 1.35        -- o corpo da orbe é maior que o desenhado nos estilos (lê melhor no chão)
local ICON_MAX_DIST = 160      -- ícone do poder flutuando acima da orbe (só os PODERES têm; o cristal de energia é outro)
local ICON_OFFSET = 4.6         -- altura do ícone acima da orbe
local ICON_LOS_EVERY = 0.12     -- de quanto em quanto tempo cada orbe confere se há algo entre a câmera e o ícone

local VP = Enum.ParticleOrientation.VelocityPerpendicular
local VPar = Enum.ParticleOrientation.VelocityParallel
local CATEGORY_COLOR = {
	Attack = Color3.fromRGB(255, 130, 50), Control = Color3.fromRGB(170, 100, 255),
	Mobility = Color3.fromRGB(80, 220, 255), Defense = Color3.fromRGB(90, 230, 130),
}

local function grid(id: number) return { Texture = K.tex(id), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4 } end
local function with(base, extra)
	local t = table.clone(base)
	for k, v in extra do t[k] = v end
	return t
end

local function newPart(parent: Instance, shape: Enum.PartType, size: number, color: Color3, material: Enum.Material, transparency: number): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Shape = shape
	p.Size = Vector3.one * size
	p.Color = color
	p.Material = material
	p.Transparency = transparency
	p.Parent = parent
	return p
end

-- brilho suave de fundo (textura "glow" da biblioteca do pack), comum a todos os estilos
local function halo(v, color: Color3, size: number)
	v.emitter(v.att, { Texture = K.tex(4509687978), Color = K.rgb(color.R * 255, color.G * 255, color.B * 255), LightEmission = 1, Brightness = 3,
		Size = K.ns(0, size * 0.7, 0.5, size, 1, size * 0.7), Transparency = K.ns(0, 1, 0.4, 0.72, 1, 1),
		Lifetime = NumberRange.new(1.4), Speed = NumberRange.new(0), Rate = 1.6, LockedToPart = true, ZOffset = 0.2 })
end

local function light(v, color: Color3, brightness: number, range: number)
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range, l.Shadows = color, brightness, range, false
	l.Parent = v.root
	table.insert(v.lights, l)
	return l
end

-- Estilos ---------------------------------------------------------------------------------------------------------
-- cada Build(v, low) monta partes/emissores em `v` (ver track) e pode definir v.tick(t, cf, dt)
local STYLES = {}

-- PROJÉTIL DE FOGO: brasa viva. Cinza escura (camada escura) + fogo flipbook pequeno e lento, fagulhas subindo,
-- partículas sendo puxadas para o núcleo, brilho e luz quente que tremula.
local FIRE = Color3.fromRGB(255, 110, 40)
STYLES.Fireball = { Color = FIRE, Build = function(v, low)
	local f = 0.42
	v.attach(newPart(v.folder, Enum.PartType.Ball, 0.95, Color3.fromRGB(255, 130, 45), Enum.Material.Neon, 0.1), CFrame.new())
	v.attach(newPart(v.folder, Enum.PartType.Ball, 1.7, Color3.fromRGB(255, 70, 20), Enum.Material.Neon, 0.78), CFrame.new())
	local soft = K.window(0.2, 0.5, 0.25)
	v.emitter(v.att, P.FireAsh, { Size = K.scaleSize(P.FireAsh.Size, f), Transparency = soft, Speed = NumberRange.new(0.8, 1.8),
		Lifetime = NumberRange.new(0.9), Acceleration = Vector3.new(0, 1.6, 0), Drag = 2, Rate = low and 4 or 8 })
	v.emitter(v.att, P.FireBody, { Size = K.scaleSize(P.FireBody.Size, f), Transparency = soft, Speed = NumberRange.new(0.8, 1.8),
		Lifetime = NumberRange.new(0.9), Acceleration = Vector3.new(0, 1.6, 0), Drag = 2, Rate = low and 4 or 8 })
	v.emitter(v.att, P.HotSpecks, { Size = K.scaleSize(P.HotSpecks.Size, 0.7), Brightness = 60, Speed = NumberRange.new(1.5, 4),
		Lifetime = NumberRange.new(1.2, 2.2), Acceleration = Vector3.new(0, 2.5, 0), Drag = 1, Rate = low and 2 or 5 })
	if not low then
		-- partículas puxadas para o núcleo (casca esférica, para dentro)
		local shell = newPart(v.folder, Enum.PartType.Ball, 4.4, FIRE, Enum.Material.SmoothPlastic, 1)
		v.attach(shell, CFrame.new())
		local e = v.emitter(shell, { Texture = K.tex(11187840108), Color = K.rgb(255, 120, 40), LightEmission = 0, Brightness = 6,
			Size = K.pop(0, 0.4, 0, 0.3), Transparency = K.ns(0, 1, 0.29, 0, 1, 0), Lifetime = NumberRange.new(0.8),
			Speed = NumberRange.new(2.6), Rate = 9, ZOffset = 0.6 })
		e.Shape, e.ShapeStyle, e.ShapeInOut = Enum.ParticleEmitterShape.Sphere, Enum.ParticleEmitterShapeStyle.Surface, Enum.ParticleEmitterShapeInOut.Inward
	end
	halo(v, FIRE, 5)
	local l = light(v, FIRE, 1.4, 12)
	v.tick = function(t) l.Brightness = 1.3 + 0.35 * math.noise(t * 3.1, v.phase, 0) end
end }

-- PUNHO ELÉTRICO: núcleo azul-branco, arcos de raio que piscam, descarga carregando, fagulhas e dois fragmentos
-- de energia orbitando com rastro. Camada escura de tinta nos arcos para contraste.
local ELEC = Color3.fromRGB(110, 175, 255)
STYLES.ElectricFist = { Color = ELEC, Build = function(v, low)
	v.attach(newPart(v.folder, Enum.PartType.Ball, 0.8, Color3.fromRGB(165, 215, 255), Enum.Material.Neon, 0.05), CFrame.new())
	v.attach(newPart(v.folder, Enum.PartType.Ball, 1.5, Color3.fromRGB(70, 140, 255), Enum.Material.Neon, 0.8), CFrame.new())
	local arc = grid(16664675233)
	v.emitter(v.att, with(arc, { Color = K.rgb(0, 0, 0), LightEmission = -2, Brightness = 2, Size = K.pop(1.4, 2.8, 1, 0.3),
		Transparency = K.window(0.15, 0.5, 0.25), Lifetime = NumberRange.new(0.2, 0.32), Speed = NumberRange.new(0),
		Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(360, 360), Rate = low and 1 or 2, ZOffset = 0.9 }))
	v.emitter(v.att, with(arc, { Color = K.rgb(90, 170, 255), LightEmission = 1, Brightness = 8, Size = K.pop(1.2, 2.4, 0.8, 0.3),
		Transparency = K.window(0.15, 0.5), Lifetime = NumberRange.new(0.2, 0.32), Speed = NumberRange.new(0),
		Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(360, 360), Rate = low and 1.2 or 2.6, ZOffset = 1 }))
	v.emitter(v.att, with(grid(15041986621), { Color = K.rgb(110, 170, 255), LightEmission = 1, Brightness = 9, Orientation = VP,
		Size = K.pop(0.8, 2.6, 1.2, 0.3), Transparency = K.window(0.15, 0.5), Lifetime = NumberRange.new(0.4), Speed = NumberRange.new(0),
		Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(75, 75), Rate = low and 0.8 or 1.6, ZOffset = 1 }))
	v.emitter(v.att, P.HotSpecks, { Color = K.rgb(140, 200, 255), Size = K.scaleSize(P.HotSpecks.Size, 0.6), Brightness = 70,
		Speed = NumberRange.new(2, 5), Lifetime = NumberRange.new(0.7, 1.4), Drag = 2, Rate = low and 3 or 7 })
	halo(v, ELEC, 4.6)
	local l = light(v, ELEC, 1.3, 11)
	-- dois fragmentos de energia em órbitas inclinadas, cada um com um rastro curto
	local orbiters = {}
	for k = 1, low and 1 or 2 do
		local p = newPart(v.folder, Enum.PartType.Ball, 0.24, Color3.fromRGB(225, 242, 255), Enum.Material.Neon, 0)
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position, a1.Position = Vector3.new(0, 0.12, 0), Vector3.new(0, -0.12, 0)
		a0.Parent, a1.Parent = p, p
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Lifetime, tr.MinLength, tr.FaceCamera, tr.LightEmission, tr.LightInfluence = 0.45, 0.05, true, 1, 0
		tr.Color = ColorSequence.new(Color3.fromRGB(150, 205, 255))
		tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
		tr.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
		tr.Parent = p
		orbiters[k] = { part = p, tilt = (k == 1) and math.rad(25) or math.rad(-60), speed = (k == 1) and 2.6 or -3.1, off = k * math.pi }
	end
	v.tick = function(t, cf)
		-- brilho com falhas, como corrente instável
		l.Brightness = 1.0 + 1.1 * math.max(0, math.noise(t * 7, v.phase, 1))
		for _, o in orbiters do
			local ang = t * o.speed + o.off
			o.part.CFrame = CFrame.new(cf.Position) * CFrame.Angles(o.tilt, v.phase, 0) * CFrame.new(math.cos(ang) * 1.25, 0, math.sin(ang) * 1.25)
		end
	end
end }

-- SINGULARIDADE: esfera preta com aro roxo (ForceField), disco de acreção inclinado (roxo e preto girando ao contrário),
-- anéis que encolhem para dentro e partículas finas sendo sugadas da borda para o centro.
local PURPLE = Color3.fromRGB(170, 95, 255)
STYLES.Singularity = { Color = PURPLE, Build = function(v, low)
	v.attach(newPart(v.folder, Enum.PartType.Ball, 0.95, Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, 0), CFrame.new())
	v.attach(newPart(v.folder, Enum.PartType.Ball, 1.45, Color3.fromRGB(150, 70, 255), Enum.Material.ForceField, 0.1), CFrame.new())
	local flat = Instance.new("Attachment")
	flat.CFrame = CFrame.Angles(math.rad(68), 0, math.rad(18))
	flat.Parent = v.root
	local disc = { Orientation = VP, EmissionDirection = Enum.NormalId.Top, Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), LockedToPart = true }
	v.emitter(flat, with(disc, { Texture = K.tex(16669803246), Color = K.rgb(150, 70, 255), LightEmission = 1, Brightness = 5,
		Size = K.ns(0, 3.4, 1, 2.8), Transparency = K.window(0.25, 0.3), Lifetime = NumberRange.new(1), RotSpeed = NumberRange.new(250, 350),
		Rate = low and 1.5 or 2.5, ZOffset = 0.5 }))
	v.emitter(flat, with(disc, { Texture = K.tex(16669903446), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2,
		Size = K.ns(0, 3.1, 1, 2.5), Transparency = K.window(0.25, 0.3, 0.15), Lifetime = NumberRange.new(1), RotSpeed = NumberRange.new(-320, -220),
		Rate = low and 1.5 or 2.5, ZOffset = 0.45 }))
	if not low then
		v.emitter(flat, { Texture = K.tex(8048608283), Color = K.rgb(170, 90, 255), LightEmission = 1, Brightness = 5, Orientation = VP,
			EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(4.8, 0.4, 0.3), Transparency = K.window(0.3, 0.2), Lifetime = NumberRange.new(1.3),
			Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), Rate = 1, ZOffset = 0.35 })
		v.emitter(flat, { Texture = K.tex(8888098483), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1, Orientation = VP,
			EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(5.2, 0.4, 0.3), Transparency = K.window(0.3, 0.2, 0.15), Lifetime = NumberRange.new(1.3),
			Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), Rate = 1, ZOffset = 0.3 })
	end
	-- sucção: nasce na borda de uma casca e voa para o centro
	local shell = newPart(v.folder, Enum.PartType.Ball, 5, PURPLE, Enum.Material.SmoothPlastic, 1)
	v.attach(shell, CFrame.new())
	local e = v.emitter(shell, { Texture = K.tex(9986395843), Color = K.rgb(205, 160, 255), LightEmission = 0.3, Brightness = 7, Orientation = VPar,
		Size = K.ns(0, 0.34, 1, 0.12), Squash = K.ns(0, 0.13, 1, 3), Transparency = K.window(0.2, 0.2), Lifetime = NumberRange.new(1),
		Speed = NumberRange.new(2.3), Rate = low and 5 or 12, ZOffset = 0.6 })
	e.Shape, e.ShapeStyle, e.ShapeInOut = Enum.ParticleEmitterShape.Sphere, Enum.ParticleEmitterShapeStyle.Surface, Enum.ParticleEmitterShapeInOut.Inward
	halo(v, PURPLE, 5)
	local l = light(v, PURPLE, 1.1, 11)
	v.tick = function(t) l.Brightness = 1.0 + 0.3 * math.sin(t * 2 + v.phase) end
end }

-- padrão: poder novo sem estilo próprio (cor da categoria): núcleo, brilho, fagulhas e luz
local function defaultStyle(color: Color3)
	return { Color = color, Build = function(v, low)
		v.attach(newPart(v.folder, Enum.PartType.Ball, 0.9, color, Enum.Material.Neon, 0.1), CFrame.new())
		v.attach(newPart(v.folder, Enum.PartType.Ball, 1.6, color, Enum.Material.Neon, 0.8), CFrame.new())
		v.emitter(v.att, P.HotSpecks, { Color = K.rgb(color.R * 255, color.G * 255, color.B * 255), Size = K.scaleSize(P.HotSpecks.Size, 0.6),
			Brightness = 60, Speed = NumberRange.new(1.5, 4), Lifetime = NumberRange.new(0.8, 1.6), Drag = 1.5, Rate = low and 3 or 6 })
		halo(v, color, 4.5)
		light(v, color, 1.1, 10)
	end }
end

-- TROCA: duas esferas (turquesa e violeta-branca) giram em lados opostos de uma órbita inclinada e TROCAM de lado
-- (a órbita vira a cada ciclo), com um casco de vidro que pulsa (distorção do espaço), anéis que encolhem para dentro,
-- partículas em espiral sendo sugadas e um flash seco a cada troca. Camada escura nos anéis para contraste.
local SWAP = Color3.fromRGB(32, 224, 208)
local SWAP2 = Color3.fromRGB(190, 150, 255)
STYLES.Swap = { Color = SWAP, Build = function(v, low)
	v.attach(newPart(v.folder, Enum.PartType.Ball, 0.7, Color3.fromRGB(215, 255, 250), Enum.Material.Neon, 0.05), CFrame.new())
	local shell = newPart(v.folder, Enum.PartType.Ball, 2.1, SWAP, Enum.Material.SmoothPlastic, 0.82)
	shell.Material = Enum.Material.Glass -- depois de entrar no Workspace (o ZoneVisuals troca o vidro de quem entra antes)
	shell.Reflectance = 0
	v.attach(shell, CFrame.new())
	local flat = Instance.new("Attachment")
	flat.CFrame = CFrame.Angles(math.rad(62), 0, math.rad(-20))
	flat.Parent = v.root
	-- aros que encolhem para o centro (claro + escuro)
	local ringBase = { Orientation = VP, EmissionDirection = Enum.NormalId.Top, Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), LockedToPart = true }
	v.emitter(flat, with(ringBase, { Texture = K.tex(8048608283), Color = K.rgb(32, 224, 208), LightEmission = 1, Brightness = 5,
		Size = K.ns(0, 4.6, 1, 0.4), Transparency = K.window(0.2, 0.35), Lifetime = NumberRange.new(1.1), RotSpeed = NumberRange.new(-120, 120),
		Rate = low and 1.2 or 2, ZOffset = 0.5 }))
	v.emitter(flat, with(ringBase, { Texture = K.tex(8888098483), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1,
		Size = K.ns(0, 4.9, 1, 0.5), Transparency = K.window(0.2, 0.35, 0.2), Lifetime = NumberRange.new(1.1), RotSpeed = NumberRange.new(-120, 120),
		Rate = low and 1.2 or 2, ZOffset = 0.45 }))
	-- sucção em casca, nos dois tons
	local suck = newPart(v.folder, Enum.PartType.Ball, 4.6, SWAP, Enum.Material.SmoothPlastic, 1)
	v.attach(suck, CFrame.new())
	for i, c in { { 32, 224, 208 }, { 190, 150, 255 } } do
		local e = v.emitter(suck, { Texture = K.tex(9986395843), Color = K.rgb(c[1], c[2], c[3]), LightEmission = 0.4, Brightness = 7, Orientation = VPar,
			Size = K.ns(0, 0.3, 1, 0.1), Squash = K.ns(0, 0.12, 1, 3), Transparency = K.window(0.2, 0.25), Lifetime = NumberRange.new(0.9),
			Speed = NumberRange.new(2.6), Rate = low and 3 or 7, ZOffset = 0.6 })
		e.Shape, e.ShapeStyle, e.ShapeInOut = Enum.ParticleEmitterShape.Sphere, Enum.ParticleEmitterShapeStyle.Surface, Enum.ParticleEmitterShapeInOut.Inward
	end
	local flash = v.emitter(v.att, { Texture = K.tex(4509687978), Color = K.rgb(230, 255, 252), LightEmission = 1, Brightness = 8,
		Size = K.ns(0, 0.5, 0.25, 3.2, 1, 0.2), Transparency = K.ns(0, 0, 0.3, 0.2, 1, 1), Lifetime = NumberRange.new(0.35), Speed = NumberRange.new(0),
		Rate = 0, LockedToPart = true, ZOffset = 2 })
	halo(v, SWAP, 5)
	local l = light(v, SWAP, 1.2, 11)
	local orbit = {}
	local colors = { Color3.fromRGB(60, 240, 225), SWAP2 }
	for k = 1, 2 do
		local p = newPart(v.folder, Enum.PartType.Ball, 0.36, colors[k], Enum.Material.Neon, 0)
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Position, a1.Position = Vector3.new(0, 0.18, 0), Vector3.new(0, -0.18, 0)
		a0.Parent, a1.Parent = p, p
		local tr = Instance.new("Trail")
		tr.Attachment0, tr.Attachment1 = a0, a1
		tr.Lifetime, tr.MinLength, tr.FaceCamera, tr.LightEmission, tr.LightInfluence = 0.6, 0.05, true, 1, 0
		tr.Color = ColorSequence.new(colors[k])
		tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		tr.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
		tr.Parent = p
		orbit[k] = p
	end
	local CYCLE = 2.4
	local lastCycle = 0
	v.tick = function(t, cf)
		local cycle = (t + v.phase) / CYCLE
		-- as esferas vão e voltam pelo centro: a posição troca de lado a cada ciclo (seno), o raio encolhe ao cruzar
		local s = math.sin(cycle * math.pi * 2)
		local w = 0.55 + 0.45 * math.abs(s)
		for k, p in orbit do
			local side = (k == 1) and s or -s
			local up = math.cos(cycle * math.pi * 2) * 0.35 * ((k == 1) and 1 or -1)
			p.CFrame = CFrame.new(cf.Position) * CFrame.Angles(math.rad(62), v.phase, math.rad(-20)) * CFrame.new(side * 1.35 * w + side * 0.2, up, 0)
		end
		local pulse = 1 + 0.18 * math.sin(t * 5 + v.phase)
		shell.Transparency = 0.8 + 0.08 * math.sin(t * 5 + v.phase)
		shell.Size = Vector3.one * 2.1 * BODY_SCALE * pulse * (1 - 0.4 * v.drain)
		if math.floor(cycle * 2) ~= lastCycle then -- cruzam o centro duas vezes por ciclo
			lastCycle = math.floor(cycle * 2)
			if v.awake then flash:Emit(1) end
		end
		l.Brightness = 1.0 + 0.5 * math.abs(s)
	end
end }

-- CORRENTE: uma argola de elos de aço escuro (alternados 90°) gira inclinada em volta de um núcleo carmesim, com energia
-- correndo pelos elos (brilho que anda), faíscas vermelhas, fagulhas com rastro e um aro escuro de contraste. Os elos
-- balançam como corrente solta.
local CHAIN = Color3.fromRGB(255, 70, 90)
STYLES.Chain = { Color = CHAIN, Build = function(v, low)
	v.attach(newPart(v.folder, Enum.PartType.Ball, 0.85, Color3.fromRGB(255, 120, 130), Enum.Material.Neon, 0.05), CFrame.new())
	v.attach(newPart(v.folder, Enum.PartType.Ball, 1.5, CHAIN, Enum.Material.Neon, 0.82), CFrame.new())
	local flat = Instance.new("Attachment")
	flat.CFrame = CFrame.Angles(math.rad(70), 0, math.rad(25))
	flat.Parent = v.root
	local ringBase = { Orientation = VP, EmissionDirection = Enum.NormalId.Top, Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), LockedToPart = true }
	v.emitter(flat, with(ringBase, { Texture = K.tex(8048608283), Color = K.rgb(255, 70, 90), LightEmission = 1, Brightness = 4,
		Size = K.easeOut(3.2, 0.3, 0.2), Transparency = K.window(0.25, 0.3), Lifetime = NumberRange.new(1.2), Rate = low and 0.8 or 1.4, ZOffset = 0.5 }))
	v.emitter(flat, with(ringBase, { Texture = K.tex(8888098483), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1,
		Size = K.easeOut(3.4, 0.3, 0.2), Transparency = K.window(0.25, 0.3, 0.2), Lifetime = NumberRange.new(1.2), Rate = low and 0.8 or 1.4, ZOffset = 0.45 }))
	v.emitter(v.att, P.HotSpecks, { Color = K.rgb(255, 80, 95), Size = K.scaleSize(P.HotSpecks.Size, 0.55), Brightness = 70,
		Speed = NumberRange.new(2, 5), Lifetime = NumberRange.new(0.7, 1.4), Drag = 2, Rate = low and 3 or 8 })
	if not low then
		v.emitter(v.att, with(grid(15041986621), { Color = K.rgb(255, 70, 90), LightEmission = 1, Brightness = 7, Size = K.pop(0.6, 2.2, 1, 0.3),
			Transparency = K.window(0.15, 0.5), Lifetime = NumberRange.new(0.3), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360),
			SpreadAngle = Vector2.new(360, 360), Rate = 1.6, ZOffset = 1 }))
	end
	halo(v, CHAIN, 4.8)
	local l = light(v, CHAIN, 1.2, 11)
	local N = low and 6 or 9
	local links = {}
	for k = 1, N do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size = Vector3.new(0.34, 0.2, 0.62)
		p.Color = Color3.fromRGB(58, 60, 72)
		p.Material = Enum.Material.Metal
		p.Parent = v.folder
		local glint = Instance.new("Part")
		glint.Anchored, glint.CanCollide, glint.CanQuery, glint.CanTouch, glint.CastShadow = true, false, false, false, false
		glint.Size = Vector3.new(0.12, 0.12, 0.4)
		glint.Color = CHAIN
		glint.Material = Enum.Material.Neon
		glint.Transparency = 1
		glint.Parent = v.folder
		links[k] = { part = p, glint = glint }
	end
	v.tick = function(t, cf)
		local base = CFrame.new(cf.Position) * CFrame.Angles(math.rad(70), v.phase, math.rad(25))
		local spin = t * 0.9
		local head = (t * 1.6) % 1 -- onde a energia está correndo pela argola
		for k, o in links do
			local a = spin + (k - 1) / N * math.pi * 2
			local r = 1.45 + 0.08 * math.sin(t * 3 + k)
			local pos = Vector3.new(math.cos(a) * r, math.sin(t * 2 + k * 1.7) * 0.12, math.sin(a) * r)
			local tangent = CFrame.lookAt(pos, pos + Vector3.new(-math.sin(a), 0, math.cos(a)))
			local flip = (k % 2 == 0) and math.rad(90) or 0
			local cfl = base * tangent * CFrame.Angles(0, 0, flip)
			o.part.CFrame = cfl
			o.glint.CFrame = cfl
			local d = math.abs(((k - 1) / N - head + 0.5) % 1 - 0.5) -- distância circular até a cabeça da energia
			o.glint.Transparency = math.clamp(d * 5, 0, 1)
		end
		l.Brightness = 1.0 + 0.4 * math.max(0, math.noise(t * 5, v.phase, 2))
	end
end }

-- Controlador ----------------------------------------------------------------------------------------------------
local visualsFolder = Instance.new("Folder")
visualsFolder.Name = "LootOrbVisuals" -- só existe neste cliente
visualsFolder.Parent = Workspace

local orbs = {} -- [Model] = estado

local function setAwake(v, awake: boolean)
	v.awake = awake
	for _, e in v.emitters do e.Enabled = awake end
	for _, l in v.lights do l.Enabled = awake end
	if not awake then v.gui.Enabled = false end
end

local function build(model: Model, base: BasePart)
	local powerId = model:GetAttribute("PowerId")
	local def = type(powerId) == "string" and PowerRegistry.Get(powerId)
	if not def then return end
	local style = STYLES[powerId] or defaultStyle(CATEGORY_COLOR[def.Category] or Color3.fromRGB(230, 230, 230))
	local low = Settings.EffectsQuality ~= "High"

	local folder = Instance.new("Folder")
	folder.Name = "Orb_" .. model.Name
	folder.Parent = visualsFolder
	local root = newPart(folder, Enum.PartType.Ball, 0.2, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, 1)
	local att = Instance.new("Attachment")
	att.Parent = root

	local v = { folder = folder, root = root, att = att, base = base, emitters = {}, lights = {}, attached = {}, awake = true,
		phase = math.random() * math.pi * 2, nameAlpha = 0, style = style, powerId = powerId, sizes = {}, drain = 0, lastDrain = 0 }
	function v.emitter(parent: Instance, spec, override)
		local e = K.emitter(parent, spec, override)
		e.Enabled = true
		table.insert(v.emitters, e)
		return e
	end
	function v.attach(part: BasePart, rel: CFrame)
		v.attached[part] = rel
		v.sizes[part] = part.Size
	end
	local ok, err = pcall(style.Build, v, low)
	if not ok then warn("[LootOrbVFX] " .. tostring(powerId) .. ": " .. tostring(err)) end
	for part, sz in v.sizes do
		local bigger = sz * BODY_SCALE
		part.Size = bigger
		v.sizes[part] = bigger
	end

	-- Posição inicial: as peças nascem em (0,0,0) e só o `update` as move, e isso só acontece com o jogador a menos de SLEEP_DIST.
	-- Sem isto, toda orbe longe ficava empilhada na origem do mundo (corpo, fragmentos e o ícone flutuando ali).
	local cf0 = CFrame.new(base.Position) * CFrame.Angles(0, v.phase, 0)
	root.CFrame = cf0
	for part, rel in v.attached do part.CFrame = cf0 * rel end
	if v.tick then pcall(v.tick, 0, cf0, 0) end

	-- Destaque no chão: só o ícone do poder flutuando sobre a orbe (para não se confundir com cristais e decoração do mapa).
	local col = style.Color
	if type(powerId) == "string" then
		local iconGui = Instance.new("BillboardGui")
		iconGui.Name = "PowerIcon"
		iconGui.Size = UDim2.fromOffset(42, 42)
		iconGui.StudsOffset = Vector3.new(0, ICON_OFFSET, 0)
		-- AlwaysOnTop: o ícone de um BillboardGui comum é "esmaecido" pela Atmosphere conforme a profundidade do que está ATRÁS dele
		-- (a GUI não escreve profundidade), então olhando para o horizonte a névoa cobria o ícone. Em AlwaysOnTop ele fica nítido e
		-- quem esconde o ícone atrás de paredes/água é a conferência de linha de visão no `update` (v.iconAlpha).
		iconGui.AlwaysOnTop = true
		iconGui.LightInfluence = 0
		iconGui.MaxDistance = ICON_MAX_DIST
		iconGui.Adornee = root
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = Icons.ForPower(powerId)
		img.ImageColor3 = Icons.PowerTint(powerId, col:Lerp(Color3.new(1, 1, 1), 0.25))
		img.Parent = iconGui
		iconGui.Enabled = false
		iconGui.Parent = root
		v.iconGui, v.iconImg, v.iconAlpha, v.iconWant, v.iconNext = iconGui, img, 1, 1, 0
	end

	-- nome do poder acima da orbe: invisível ao longe, aparece (fade) ao chegar perto
	local gui = Instance.new("BillboardGui")
	gui.Name = "PowerName"
	gui.Size = UDim2.fromOffset(240, 46)
	gui.StudsOffset = Vector3.new(0, 2.5, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = NAME_SHOW_DIST + 6
	gui.Enabled = false
	gui.Adornee = root
	local text = Instance.new("TextLabel")
	text.Size = UDim2.new(1, 0, 0, 34)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextSize = 22
	text.Text = def.Name
	text.TextColor3 = style.Color:Lerp(Color3.new(1, 1, 1), 0.25)
	text.TextStrokeColor3 = Color3.new(0, 0, 0)
	text.TextTransparency, text.TextStrokeTransparency = 1, 1
	text.Parent = gui
	-- barra do tempo de coleta (só aparece enquanto o jogador segura F)
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 36)
	bar.Size = UDim2.fromOffset(110, 6)
	bar.BackgroundColor3 = Color3.new(0, 0, 0)
	bar.BackgroundTransparency = 0.45
	bar.BorderSizePixel = 0
	bar.Visible = false
	Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 3)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = style.Color
	fill.BorderSizePixel = 0
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)
	fill.Parent = bar
	bar.Parent = gui
	gui.Parent = root
	v.gui, v.text, v.bar, v.fill = gui, text, bar, fill

	orbs[model] = v
end

local function track(model: Instance)
	if not model:IsA("Model") or orbs[model] then return end
	task.spawn(function()
		local base = model:WaitForChild("Base", 5)
		if base and model.Parent and model:GetAttribute("Kind") == "Orb" and not orbs[model] then
			build(model, base :: BasePart)
		end
	end)
end

-- brilho curto na coleta (ou quando a orbe some perto de nós)
local function pickupBurst(v, position: Vector3)
	local c = v.style.Color
	local holder, att = K.anchor(position, visualsFolder)
	local rgb = K.rgb(c.R * 255, c.G * 255, c.B * 255)
	local flare = K.emitter(att, P.Flare, { Color = rgb, Size = K.pop(1, 5, 0, 0.25), Lifetime = NumberRange.new(0.45), Brightness = 4 })
	local specks = K.emitter(att, P.HotSpecks, { Color = rgb, Size = K.scaleSize(P.HotSpecks.Size, 0.9), Brightness = 80,
		Speed = NumberRange.new(5, 12), Lifetime = NumberRange.new(0.4, 0.9), Drag = 3 })
	K.burst(holder, { [flare] = 1, [specks] = Settings.EffectsQuality == "High" and 14 or 6 }, 1.5)
end

local function untrack(model: Instance)
	local v = orbs[model]
	if not v then return end
	orbs[model] = nil
	LootOrbVFX._orbGone(model)
	local pos = v.root.Position
	local player = Players.LocalPlayer
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if v.awake and hrp and (hrp.Position - pos).Magnitude < 40 then pickupBurst(v, pos) end
	-- some o corpo e deixa as partículas terminarem
	for _, e in v.emitters do e.Enabled = false end
	for _, l in v.lights do l.Enabled = false end
	v.gui.Enabled = false
	for _, d in v.folder:GetChildren() do
		if d ~= v.root then d:Destroy() end
	end
	Debris:AddItem(v.folder, 1.5)
end

-- Linha de visão câmera -> ícone: paredes, telhados e água (mesmo translúcidos) escondem o ícone; peças invisíveis, o próprio
-- personagem e os visuais das orbes não contam.
local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
losParams.IgnoreWater = true
local function iconVisible(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	local dir = to - from
	local dist = dir.Magnitude
	if dist < 1 then return true end
	local filter = table.clone(ignore)
	for _ = 1, 4 do
		losParams.FilterDescendantsInstances = filter
		local hit = Workspace:Raycast(from, dir.Unit * (dist - 0.5), losParams)
		if not hit then return true end
		local part = hit.Instance
		if part.Transparency >= 0.95 and not part:IsA("Terrain") then
			table.insert(filter, part) -- parede invisível / gatilho: ignora e continua
		else
			return false
		end
	end
	return true
end

local function update(dt: number)
	local t = os.clock()
	local player = Players.LocalPlayer
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local cam = Workspace.CurrentCamera
	local ref = hrp and hrp.Position or (cam and cam.CFrame.Position)
	LootOrbVFX._updateReachers(dt, t)
	for model, v in orbs do
		if not v.base.Parent then continue end
		local center = v.base.Position
		local d = ref and (center - ref).Magnitude or math.huge
		local awake = d < SLEEP_DIST
		if awake ~= v.awake then setAwake(v, awake) end

		-- ícone do poder: some atrás de obstáculos (fade), tamanho acompanha a distância
		local gui_ = v.iconGui
		if gui_ then
			if d > ICON_MAX_DIST or not cam then
				v.iconWant = 1
			elseif t >= v.iconNext then
				v.iconNext = t + ICON_LOS_EVERY * (0.8 + math.random() * 0.4)
				local ignore: { Instance } = { visualsFolder }
				local items = Workspace:FindFirstChild("LootItems")
				if items then table.insert(ignore, items) end
				if player.Character then table.insert(ignore, player.Character) end
				v.iconWant = iconVisible(cam.CFrame.Position, center + Vector3.new(0, ICON_OFFSET, 0), ignore) and 0 or 1
			end
			v.iconAlpha += (v.iconWant - v.iconAlpha) * math.min(dt * 10, 1)
			if v.iconAlpha > 0.97 then
				if gui_.Enabled then gui_.Enabled = false end
			else
				if not gui_.Enabled then gui_.Enabled = true end
				v.iconImg.ImageTransparency = v.iconAlpha
				local px = math.clamp(math.floor(2400 / math.max(d, 1)), 30, 52)
				if gui_.Size.X.Offset ~= px then gui_.Size = UDim2.fromOffset(px, px) end
			end
		end

		if not awake then continue end

		local bob = math.sin(t * BOB_SPEED + v.phase) * BOB_HEIGHT
		local cf = CFrame.new(center + Vector3.new(0, bob, 0)) * CFrame.Angles(0, t * 0.6 + v.phase, 0)
		v.root.CFrame = cf
		for part, rel in v.attached do part.CFrame = cf * rel end
		if v.tick then v.tick(t, cf, dt) end

		-- nome: fade conforme a distância
		local target = math.clamp((NAME_SHOW_DIST - d) / (NAME_SHOW_DIST - NAME_FULL_DIST), 0, 1)
		if v.channel then
			target = 1
			v.drain = math.clamp((t - v.channel.t0) / v.channel.seconds, 0, 1)
			v.fill.Size = UDim2.fromScale(v.drain, 1)
		else
			v.drain = 0
		end
		v.bar.Visible = v.channel ~= nil or (v.cancelUntil or 0) > t
		if math.abs(v.drain - v.lastDrain) > 0.01 or (v.drain == 0 and v.lastDrain ~= 0) then
			v.lastDrain = v.drain
			-- a orbe vai "esvaziando" enquanto o poder flui para o jogador
			for part, sz in v.sizes do part.Size = sz * (1 - 0.4 * v.drain) end
		end
		v.nameAlpha += (target - v.nameAlpha) * math.min(dt * 8, 1)
		local a = v.nameAlpha
		if a > 0.02 then
			v.gui.Enabled = true
			v.text.TextTransparency = 1 - a
			v.text.TextStrokeTransparency = 1 - a * 0.65
		elseif v.gui.Enabled then
			v.gui.Enabled = false
		end
	end
end

-- Coleta com tempo: braço, fluxo e brilho final ----------------------------------------------------------------------
local reachers = {} -- [personagem] = estado
local PATH_TEX = 12781828706 -- fluxo de energia (textura de beam do pack)
local RED = Color3.fromRGB(255, 80, 70)

local function rotFromTo(a: Vector3, b: Vector3): CFrame
	local axis = a:Cross(b)
	local dot = math.clamp(a:Dot(b), -1, 1)
	if axis.Magnitude < 1e-4 then
		return dot > 0 and CFrame.identity or CFrame.Angles(math.pi, 0, 0)
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(dot))
end

local function mkBeam(a0: Attachment, a1: Attachment, color: Color3, w: number, curve: number): Beam
	local b = Instance.new("Beam")
	b.Attachment0, b.Attachment1 = a0, a1
	b.Texture = K.tex(PATH_TEX)
	b.TextureMode = Enum.TextureMode.Stretch
	b.TextureSpeed = 1.6
	b.LightEmission, b.LightInfluence, b.FaceCamera, b.Segments = 1, 0, true, 12
	b.Color = ColorSequence.new(color)
	b.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.85, 0.35), NumberSequenceKeypoint.new(1, 1) })
	b.Width0, b.Width1 = w, w * 0.6
	b.CurveSize0, b.CurveSize1 = curve, -curve
	b.Parent = a0.Parent
	return b
end

local TURN_RATE = 10
local function shiftLocked(): boolean
	return Players.LocalPlayer:GetAttribute("ShiftLocked") == true -- mira (Ctrl / botão MIRA) ligada: quem gira o corpo é ela
end
-- encerra o giro do jogador local; restore = devolve o AutoRotate (não devolve se outro sistema assumiu a rotação)
local function dropTurn(r, restore: boolean)
	local t = r.turn
	if not t then return end
	r.turn = nil
	if restore and t.hum.Parent then t.hum.AutoRotate = true end
end

local function finalize(char: Instance, r)
	if reachers[char] ~= r then return end
	reachers[char] = nil
	dropTurn(r, true)
	if r.joint and r.joint.Parent and r.c0 then r.joint.C0 = r.c0 end
	for _, i in r.inst do if i.Parent then i:Destroy() end end
end

local function stopChannel(char: Instance, reason: string?)
	local r = reachers[char]
	if not r or not r.active then return end
	r.active = false
	dropTurn(r, true)
	for _, e in r.emitters do e.Enabled = false end
	for _, b in r.beams do b.Enabled = false end
	if not r.joint then finalize(char, r) end
end

local function startChannel(d)
	local char, orbModel = d.Model, d.Orb
	if typeof(char) ~= "Instance" or typeof(orbModel) ~= "Instance" then return end
	local v = orbs[orbModel]
	if not v then return end -- sem visual (ainda): sem efeito
	local old = reachers[char]
	local torso = char:FindFirstChild("Torso")
	local arm = char:FindFirstChild("Right Arm")
	local joint = torso and torso:FindFirstChild("Right Shoulder")
	local c0 = old and old.c0 or (joint and joint.C0)
	if old then old.active = false; dropTurn(old, true); for _, i in old.inst do if i.Parent then i:Destroy() end end end
	local color = v.style.Color
	local low = Settings.EffectsQuality ~= "High"
	local r = { char = char, orb = orbModel, v = v, color = color, t0 = os.clock(), seconds = d.Seconds or 1.2, alpha = 0, active = true,
		torso = torso, joint = joint, c0 = c0, inst = {}, emitters = {}, beams = {}, packets = {} }
	reachers[char] = r
	if char == Players.LocalPlayer.Character then
		local hum = char:FindFirstChildOfClass("Humanoid")
		local root = char:FindFirstChild("HumanoidRootPart")
		if hum and root and hum.Health > 0 and hum.AutoRotate and not shiftLocked() then
			hum.AutoRotate = false
			r.turn = { hum = hum, root = root }
		end
	end
	v.channel = { t0 = r.t0, seconds = r.seconds }
	v.cancelUntil = nil
	v.fill.BackgroundColor3 = v.style.Color
	local chestPart = torso or char:FindFirstChild("HumanoidRootPart")
	if not chestPart then return end
	local hand = Instance.new("Attachment")
	hand.Name = "OrbHand"
	hand.Position = Vector3.new(0, -0.9, 0)
	hand.Parent = arm or chestPart
	local chest = Instance.new("Attachment")
	chest.Name = "OrbChest"
	chest.Parent = chestPart
	table.insert(r.inst, hand); table.insert(r.inst, chest)
	r.hand, r.chest = hand, chest
	-- feixes: orbe -> mão e mão -> peito
	table.insert(r.beams, mkBeam(v.att, hand, color, 0.55, 1.2))
	table.insert(r.beams, mkBeam(hand, chest, color, 0.35, 0.5))
	for _, b in r.beams do table.insert(r.inst, b) end
	-- pacotes de partículas que viajam orbe -> mão -> corpo e deixam um rastro de pontos de luz
	local spec = { Texture = K.tex(8068783649), Color = K.rgb(color.R * 255, color.G * 255, color.B * 255), LightEmission = 1, Brightness = 40,
		Size = K.ns(0, 0.5, 1, 0), Transparency = K.window(0.1, 0.7), Lifetime = NumberRange.new(0.3), Speed = NumberRange.new(0),
		Rate = low and 25 or 55, ZOffset = 1 }
	for i = 1, low and 1 or 2 do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Transparency = true, false, false, false, false, 1
		p.Size = Vector3.one * 0.2
		p.Parent = visualsFolder
		local a = Instance.new("Attachment"); a.Parent = p
		local e = K.emitter(a, spec); e.Enabled = true
		table.insert(r.emitters, e)
		table.insert(r.inst, p)
		table.insert(r.packets, { part = p, off = (i - 1) * 0.5 })
	end
	-- energia sendo absorvida pelo corpo: cresce com o progresso
	local absorb = K.emitter(chestPart, { Texture = K.tex(8068783649), Color = K.rgb(color.R * 255, color.G * 255, color.B * 255), LightEmission = 1,
		Brightness = 30, Orientation = VPar, Size = K.ns(0, 0.35, 1, 0.1), Transparency = K.window(0.2, 0.3), Lifetime = NumberRange.new(0.45),
		Speed = NumberRange.new(4), Rate = 0, ZOffset = 1 })
	absorb.Shape, absorb.ShapeStyle, absorb.ShapeInOut = Enum.ParticleEmitterShape.Sphere, Enum.ParticleEmitterShapeStyle.Surface, Enum.ParticleEmitterShapeInOut.Inward
	absorb.Enabled = true
	r.absorb, r.absorbRate = absorb, low and 14 or 30
	table.insert(r.emitters, absorb); table.insert(r.inst, absorb)
end

function LootOrbVFX._updateReachers(dt: number, t: number)
	for char, r in reachers do
		if not char.Parent then reachers[char] = nil; continue end
		local v = r.v
		local progress = r.active and math.clamp((t - r.t0) / r.seconds, 0, 1) or 1
		if r.active then
			r.alpha = math.min(1, r.alpha + dt / 0.25)
			if r.absorb then r.absorb.Rate = r.absorbRate * progress end
			for _, b in r.beams do b.Width0 = (b == r.beams[1] and 0.3 or 0.2) + 0.4 * progress end
		else
			r.alpha = math.max(0, r.alpha - dt / 0.2)
			if r.alpha <= 0 then finalize(char, r); continue end
		end
		local orbPos = v and v.root.Position or r.orb:GetPivot().Position
		-- pacotes de partículas ao longo do caminho orbe -> mão -> peito
		if r.active and r.hand and r.hand.Parent then
			local handPos, chestPos = r.hand.WorldPosition, r.chest.WorldPosition
			for _, pk in r.packets do
				local f = (t * 2.0 + pk.off) % 1
				local pos = f < 0.65 and orbPos:Lerp(handPos, f / 0.65) or handPos:Lerp(chestPos, (f - 0.65) / 0.35)
				pk.part.Position = pos + Vector3.new(0, math.sin(f * math.pi) * 0.5, 0)
			end
		end
		-- o jogador local vira para a orbe enquanto segura (cede se o Shift Lock assumir ou se a coleta termina/morre)
		if r.turn then
			local hum, root = r.turn.hum, r.turn.root
			if not r.active or hum.Health <= 0 or not root.Parent then
				dropTurn(r, true)
			elseif shiftLocked() then
				dropTurn(r, false)
			else
				local flat = Vector3.new(orbPos.X - root.Position.X, 0, orbPos.Z - root.Position.Z)
				if flat.Magnitude > 0.5 then
					root.CFrame = CFrame.new(root.Position) * root.CFrame.Rotation:Lerp(CFrame.lookAt(Vector3.zero, flat), math.clamp(dt * TURN_RATE, 0, 1))
				end
			end
		end
		-- braço direito esticado para a orbe (só R6; em R15 ficam o fluxo e o brilho)
		if r.joint and r.joint.Parent and r.c0 and r.torso then
			local shoulder = r.torso.CFrame:PointToWorldSpace(r.c0.Position)
			local dir = orbPos - shoulder
			if dir.Magnitude > 0.1 then
				local u = r.c0.Rotation:Inverse() * r.torso.CFrame:VectorToObjectSpace(dir.Unit)
				local R = rotFromTo(Vector3.new(0, -1, 0), u)
				local e = r.alpha * r.alpha * (3 - 2 * r.alpha)
				local tremor = CFrame.Angles(0, 0, math.sin(t * 38) * 0.035 * progress * e)
				r.joint.C0 = r.c0 * CFrame.identity:Lerp(R, e) * tremor
			end
		end
	end
end

-- a orbe sumiu (coletada ou limpa): encerra quem a mirava
function LootOrbVFX._orbGone(model: Instance)
	for char, r in reachers do
		if r.orb == model then stopChannel(char) end
	end
end

-- brilho sutil no jogador ao receber o poder, na cor/arte do poder coletado
local function collectedBurst(powerId: string, char: Instance)
	if typeof(char) ~= "Instance" then return end
	local part = char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart")
	if not part then return end
	local def = PowerRegistry.Get(powerId)
	local style = STYLES[powerId] or defaultStyle(CATEGORY_COLOR[def and def.Category or ""] or Color3.fromRGB(230, 230, 230))
	local c = style.Color
	local rgb = K.rgb(c.R * 255, c.G * 255, c.B * 255)
	local high = Settings.EffectsQuality == "High"
	local q = high and 1 or 0.5
	local att = Instance.new("Attachment")
	att.Name = "OrbCollected"
	att.Parent = part
	local list = {}
	local function em(spec, override, n)
		local e = K.emitter(att, spec, override)
		table.insert(list, { e, math.max(1, math.round(n * q)) })
		return e
	end
	local flat = { Orientation = VP, EmissionDirection = Enum.NormalId.Top }
	if powerId == "Fireball" then
		em(P.Ring, with(flat, { Color = rgb, Size = K.scaleSize(P.Ring.Size, 0.55), Lifetime = NumberRange.new(0.7), Brightness = 6 }), 1)
		em(P.Flare, { Color = rgb, Size = K.pop(1.5, 6, 0, 0.25), Lifetime = NumberRange.new(0.5), Brightness = 3 }, 1)
		em(P.FireAsh, { Size = K.scaleSize(P.FireAsh.Size, 0.5), Speed = NumberRange.new(1.5, 3), Lifetime = NumberRange.new(0.7), Acceleration = Vector3.new(0, 3, 0), Drag = 2 }, 3)
		em(P.FireBody, { Size = K.scaleSize(P.FireBody.Size, 0.5), Speed = NumberRange.new(1.5, 3), Lifetime = NumberRange.new(0.7), Acceleration = Vector3.new(0, 3, 0), Drag = 2 }, 3)
		em(P.HotSpecks, { Size = K.scaleSize(P.HotSpecks.Size, 0.8), Brightness = 70, Speed = NumberRange.new(3, 8), Lifetime = NumberRange.new(0.8, 1.6),
			Acceleration = Vector3.new(0, 6, 0), Drag = 1 }, 14)
	elseif powerId == "ElectricFist" then
		local arc = grid(16664675233)
		em(with(arc, { Color = K.rgb(0, 0, 0), LightEmission = -2, Brightness = 2, Size = K.pop(2, 4.5, 2, 0.3), Transparency = K.window(0.15, 0.5, 0.25),
			Lifetime = NumberRange.new(0.2, 0.35), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(360, 360), ZOffset = 0.9 }), {}, 4)
		em(with(arc, { Color = K.rgb(90, 170, 255), LightEmission = 1, Brightness = 8, Size = K.pop(1.8, 4, 1.4, 0.3), Transparency = K.window(0.15, 0.5),
			Lifetime = NumberRange.new(0.2, 0.35), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(360, 360), ZOffset = 1 }), {}, 6)
		em(P.Flare, { Color = rgb, Size = K.pop(1.5, 6, 0, 0.25), Lifetime = NumberRange.new(0.45), Brightness = 3 }, 1)
		em(P.HotSpecks, { Color = K.rgb(140, 200, 255), Size = K.scaleSize(P.HotSpecks.Size, 0.8), Brightness = 80, Speed = NumberRange.new(6, 14),
			Lifetime = NumberRange.new(0.4, 0.9), Drag = 4 }, 16)
	elseif powerId == "Singularity" then
		em({ Texture = K.tex(8048608283), Color = rgb, LightEmission = 1, Brightness = 5, Size = K.easeOut(6, 0.6, 0.3), Transparency = K.window(0.3, 0.2),
			Lifetime = NumberRange.new(0.55), Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), ZOffset = 0.35, Orientation = VP,
			EmissionDirection = Enum.NormalId.Top }, {}, 1)
		em({ Texture = K.tex(8888098483), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1, Size = K.easeOut(6.5, 0.6, 0.3), Transparency = K.window(0.3, 0.2, 0.15),
			Lifetime = NumberRange.new(0.55), Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), ZOffset = 0.3, Orientation = VP,
			EmissionDirection = Enum.NormalId.Top }, {}, 1)
		em(P.Flare, { Color = rgb, Size = K.pop(1.5, 5, 0, 0.25), Lifetime = NumberRange.new(0.5), Brightness = 3 }, 1)
		-- partículas sugadas para o corpo, de uma casca em volta do jogador
		local shell = Instance.new("Part")
		shell.Shape, shell.Size, shell.Transparency, shell.CanCollide, shell.CanQuery, shell.CanTouch, shell.Massless = Enum.PartType.Ball, Vector3.one * 5, 1, false, false, false, true
		shell.CFrame = part.CFrame
		local w = Instance.new("WeldConstraint"); w.Part0, w.Part1 = shell, part; w.Parent = shell
		shell.Parent = visualsFolder
		Debris:AddItem(shell, 1.5)
		local e = K.emitter(shell, { Texture = K.tex(9986395843), Color = K.rgb(205, 160, 255), LightEmission = 0.3, Brightness = 7, Orientation = VPar,
			Size = K.ns(0, 0.4, 1, 0.12), Squash = K.ns(0, 0.13, 1, 3), Transparency = K.window(0.2, 0.2), Lifetime = NumberRange.new(0.5),
			Speed = NumberRange.new(4.7), ZOffset = 0.6 })
		e.Shape, e.ShapeStyle, e.ShapeInOut = Enum.ParticleEmitterShape.Sphere, Enum.ParticleEmitterShapeStyle.Surface, Enum.ParticleEmitterShapeInOut.Inward
		e:Emit(math.max(1, math.round(26 * q)))
	else
		em(P.Flare, { Color = rgb, Size = K.pop(1.5, 5, 0, 0.25), Lifetime = NumberRange.new(0.5), Brightness = 3 }, 1)
		em(P.HotSpecks, { Color = rgb, Size = K.scaleSize(P.HotSpecks.Size, 0.8), Brightness = 70, Speed = NumberRange.new(4, 10), Lifetime = NumberRange.new(0.5, 1), Drag = 3 }, 12)
	end
	for _, pair in list do pair[1]:Emit(pair[2]) end
	-- luz que acende e apaga
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range, l.Shadows = c, 2.5, 11, false
	l.Parent = part
	game:GetService("TweenService"):Create(l, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	Debris:AddItem(l, 1)
	Debris:AddItem(att, 2.5)
end

local function onFeedback(kind: string, d)
	if type(d) ~= "table" then return end
	if kind == "OrbChannel" then
		if d.Active then
			startChannel(d)
		else
			local char = d.Model
			local orbModel = d.Orb
			stopChannel(char)
			local v = orbs[orbModel]
			if v then
				v.channel = nil
				if d.Reason == "Damaged" then
					v.cancelUntil = os.clock() + 0.45
					v.fill.BackgroundColor3 = RED
					v.fill.Size = UDim2.fromScale(1, 1)
				end
			end
			-- dano no meio da coleta: o jogador local precisa soltar e segurar F de novo
			if d.Reason == "Damaged" and char == Players.LocalPlayer.Character and typeof(orbModel) == "Instance" then
				local prompt = orbModel:FindFirstChildWhichIsA("ProximityPrompt", true)
				if prompt then pcall(function() prompt:InputHoldEnd() end) end
			end
		end
	elseif kind == "OrbCollected" then
		collectedBurst(d.PowerId, d.Model)
	elseif kind == "CastStart" then
		local r = reachers[d.Model]
		if r then dropTurn(r, false) end -- o CastFacing assume a rotação; a coleta continua só com o braço
	end
end

task.spawn(function()
	local remote = RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback")
	remote.OnClientEvent:Connect(function(kind, data)
		if kind == "OrbChannel" or kind == "OrbCollected" or kind == "CastStart" then
			local ok, err = pcall(onFeedback, kind, data)
			if not ok then warn("[LootOrbVFX] " .. kind .. ": " .. tostring(err)) end
		end
	end)
end)

function LootOrbVFX.Count(): number
	local n = 0
	for _ in orbs do n += 1 end
	return n
end

RunService.RenderStepped:Connect(update)
-- a pasta de loot é criada pelo servidor; não trava a inicialização do cliente esperando por ela
task.spawn(function()
	local items = Workspace:WaitForChild("LootItems")
	items.ChildAdded:Connect(track)
	items.ChildRemoved:Connect(untrack)
	for _, c in items:GetChildren() do track(c) end
end)

return LootOrbVFX
