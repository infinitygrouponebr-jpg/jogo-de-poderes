-- CastVFX: VFX de PREPARAÇÃO dos poderes (sistema Cast/Telegraph). Presos às MÃOS do personagem (acompanham a animação
-- de preparação de Config/CastAnimations) e crescem de 0 a 100% durante o CastTime; no instante em que o servidor solta
-- o poder tocam o efeito de liberação. Apresentação apenas: o servidor decide quando o poder sai (CastStart/CastInterrupted).
-- Composição no estilo do pack (skill roblox-vfx-style): camada escura de contraste, flipbooks 4x4, LightInfluence 0, HDR.
-- Performance: UM Heartbeat compartilhado (só existe enquanto há preparo ativo), detalhe por distância à câmera
-- (Full / Mid / Min), no máximo MAX_FULL preparos com luz e partículas completas, MAX_RIGS no total, limpeza total ao
-- terminar, ser interrompido, morrer ou o modelo sumir.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RS = game:GetService("ReplicatedStorage")

local K = require(script.Parent.VFXKit)
local P = K.preset
local DashVFX = require(script.Parent.ElectricDashVFX)
local FistVFX = require(script.Parent.ElectricFistVFX)
local CastAnimations = require(RS.Shared.Config.CastAnimations)

local CastVFX = {}

local MAX_FULL = 3
local MAX_RIGS = 16
local DIST_FULL, DIST_MID = 70, 150
local RATE_K = { Full = 1, Mid = 0.45, Min = 0 }
local VP = Enum.ParticleOrientation.VelocityPerpendicular
local VPar = Enum.ParticleOrientation.VelocityParallel

local rigs = {}
local rigCount, fullActive = 0, 0
local loop

local function lerp(a: number, b: number, t: number): number return a + (b - a) * t end
local function grid(id: number) return { Texture = K.tex(id), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4 } end
local function with(base, extra) local t = table.clone(base); for k, v in extra do t[k] = v end; return t end

local function handOf(model: Model, side: string): BasePart?
	local names = side == "Right" and { "Right Arm", "RightHand" } or { "Left Arm", "LeftHand" }
	for _, n in names do
		local p = model:FindFirstChild(n)
		if p and p:IsA("BasePart") then return p end
	end
	return nil
end

local function dirOf(d: any, model: Model): Vector3
	if typeof(d.Dir) == "Vector3" and d.Dir.Magnitude > 0.01 then return d.Dir.Unit end
	local root = model:FindFirstChild("HumanoidRootPart")
	return root and root.CFrame.LookVector or Vector3.zAxis
end

local function facing(pos: Vector3, dir: Vector3): CFrame
	return CFrame.lookAt(pos, pos + dir, math.abs(dir.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis)
end

-- instâncias do preparo --------------------------------------------------------------------------------------------------
local function track(rig, inst: Instance): Instance
	table.insert(rig.Inst, inst)
	return inst
end

local function mkPart(rig, folder: Instance, shape: Enum.PartType, material: Enum.Material, color: Color3, diam: number): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Massless = false, false, false, false, false, true
	p.Shape, p.Material, p.Color = shape, material, color
	p.Size = Vector3.one * diam
	p.Parent = folder
	track(rig, p)
	return p
end

local function weld(a: BasePart, b: BasePart, c0: CFrame): Weld
	local w = Instance.new("Weld")
	w.Part0, w.Part1, w.C0 = a, b, c0
	w.Parent = b
	return w
end

local function attach(rig, parent: Instance, pos: Vector3?): Attachment
	local a = Instance.new("Attachment")
	if pos then a.Position = pos end
	a.Parent = parent
	track(rig, a)
	return a
end

local function addLight(rig, parent: Instance, color: Color3, range: number): PointLight
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range, l.Shadows = color, 0, range, false
	l.Parent = parent
	table.insert(rig.Lights, l)
	return l
end

-- camadas de partículas contínuas: Rate vai de r0 a r1 com o progresso (e escalam com o tamanho da esfera) -----------------
local function layer(rig, parent: Instance, spec, override, r0: number, r1: number, scalable: boolean?)
	local e = K.emitter(parent, spec, override)
	local l = { e = e, r0 = r0, r1 = r1, base = scalable and e.Size or nil }
	e.Enabled = true
	table.insert(rig.Layers, l)
	return l
end

local function tickLayers(rig, alpha: number, f: number)
	local k = rig.RateK
	for _, l in rig.Layers do
		l.e.Rate = lerp(l.r0, l.r1, alpha) * k
		if l.base and (not l.lastF or math.abs(f - l.lastF) > 0.07) then
			l.lastF = f
			l.e.Size = K.scaleSize(l.base, f)
		end
	end
end

-- casca esférica invisível de onde as partículas voam PARA DENTRO (energia sendo reunida)
local function suckLayer(rig, shell: BasePart, spec, override, r0: number, r1: number, radius: number, life: number)
	local ov = override or {}
	ov.Lifetime = NumberRange.new(life)
	ov.Speed = NumberRange.new(radius / life * 0.95)
	ov.Drag = 0
	local l = layer(rig, shell, spec, ov, r0, r1)
	l.e.Shape = Enum.ParticleEmitterShape.Sphere
	l.e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	l.e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	return l
end

local function burstHolder(rig, folder: Instance, pos: Vector3, dir: Vector3, counts_fn, life: number)
	local holder, att = K.anchor(pos, folder)
	att.WorldCFrame = facing(pos, dir)
	local counts = {}
	counts_fn(att, counts, holder)
	K.burst(holder, counts, life, rig.Lod == "Full" and 1 or 0.5)
end

-- FIREBALL ----------------------------------------------------------------------------------------------------------------
-- Palma voltada para o alvo: uma bola de fogo nasce na frente da mão, ganha corpo (núcleo, chamas, brasas, chamas
-- orbitando, energia sendo sugada, luz) e é solta no instante do lançamento.
local function buildFireball(rig, d, folder)
	local hand = handOf(rig.Model, "Right")
	if not hand then return nil end
	local full = rig.Lod == "Full"
	local function off(r: number) return CFrame.new(0, -(hand.Size.Y / 2) - 0.3 - r, 0) end
	local core = mkPart(rig, folder, Enum.PartType.Ball, Enum.Material.Neon, Color3.fromRGB(255, 96, 24), 0.5)
	local w = weld(hand, core, off(0.25))
	local light, shell2, orbs
	local palm

	if rig.RateK > 0 then
		local att = attach(rig, core)
		palm = attach(rig, hand, Vector3.new(0, -hand.Size.Y / 2, 0))
		-- núcleo: cinza escura (contraste) + fogo flipbook colados na bola
		layer(rig, att, P.FireAsh, { LockedToPart = true, Speed = NumberRange.new(0.5, 1.5), Lifetime = NumberRange.new(0.5) }, 8, 34, true)
		layer(rig, att, P.FireBody, { LockedToPart = true, Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(0.5), Size = K.scaleSize(P.FireBody.Size, 1.6) }, 14, 64, true)
		-- anel pulsante em volta da bola
		layer(rig, att, P.Ring, { LockedToPart = true, Speed = NumberRange.new(-1), Size = K.ns(0, 0, 1, 5), Lifetime = NumberRange.new(0.7) }, 1, 3.4, true)
		-- energia sendo reunida: partículas voam da borda para o núcleo
		local shell = mkPart(rig, folder, Enum.PartType.Ball, Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), 5)
		shell.Transparency = 1
		weld(core, shell, CFrame.identity)
		suckLayer(rig, shell, P.FireSpecsIn, { SpreadAngle = Vector2.new(0, 0), Size = K.ns(0, 1.3, 0.3, 1.0, 1, 0) }, 6, 36, 2.5, 0.45)
		-- brasas e energia saindo da mão
		layer(rig, palm, P.HotSpecks, { Speed = NumberRange.new(5, 12), Lifetime = NumberRange.new(0.4, 0.9), Acceleration = Vector3.new(0, 14, 0),
			Brightness = 60, Size = K.scaleSize(P.HotSpecks.Size, 0.8) }, 4, 24)
		layer(rig, palm, P.Charge, { Color = K.rgb(255, 150, 60), Size = K.ns(0, 2.4, 1, 0.5), LockedToPart = true }, 6, 22)
		if full then
			-- 3 chamas orbitando a bola, cada uma deixando rastro de fogo
			orbs = {}
			for i = 1, 3 do
				local o = mkPart(rig, folder, Enum.PartType.Ball, Enum.Material.Neon, Color3.fromRGB(255, 170, 70), 0.3)
				local ow = weld(core, o, CFrame.identity)
				local oa = attach(rig, o)
				layer(rig, oa, P.FireBody, { Speed = NumberRange.new(0, 0.5), Lifetime = NumberRange.new(0.3),
					Size = K.scaleSize(P.FireBody.Size, 0.16) }, 10, 22)
				orbs[i] = { w = ow, a0 = i * 2.094, tilt = (i - 2) * 0.55 }
			end
			-- "calor": casca de vidro leve (refração só aparece com iluminação Future; é a melhor aproximação disponível)
			shell2 = mkPart(rig, folder, Enum.PartType.Ball, Enum.Material.Glass, Color3.fromRGB(255, 190, 130), 1)
			shell2.Transparency = 0.9
			weld(core, shell2, CFrame.identity)
			light = addLight(rig, core, K.palette.FireCore, 16)
		end
	end

	local t0 = os.clock()
	local B = {}
	function B.update(alpha: number, dt: number)
		local diam = 0.5 + alpha ^ 0.7 * 2.4
		local r = diam / 2
		-- núcleo menor e mais alaranjado: as chamas (flipbook) envolvem a esfera em vez de ela virar um disco amarelo chapado
		core.Size = Vector3.one * diam * 0.5
		core.Color = Color3.fromRGB(255, 60 + math.floor(85 * alpha), 10 + math.floor(30 * alpha))
		w.C0 = off(r)
		if shell2 then shell2.Size = Vector3.one * diam * 1.9 end
		if light then light.Brightness = 0.6 + 3 * alpha; light.Range = 8 + 8 * alpha end
		if orbs then
			local t = os.clock() - t0
			local rad = r * 1.5 + 0.25
			for _, o in orbs do
				local ang = o.a0 + t * (5 + 9 * alpha)
				o.w.C0 = CFrame.new(CFrame.Angles(o.tilt, 0, 0) * Vector3.new(math.cos(ang) * rad, 0, math.sin(ang) * rad))
			end
		end
		tickLayers(rig, alpha, diam / 3.4)
	end
	function B.release()
		local pos = core.Position
		local dir = dirOf(d, rig.Model)
		core.Transparency = 1
		burstHolder(rig, folder, pos, dir, function(att, c)
			c[K.emitter(att, P.FireAsh, { Size = K.scaleSize(P.FireAsh.Size, 0.25), Lifetime = NumberRange.new(0.4), Speed = NumberRange.new(8) })] = 2
			c[K.emitter(att, P.BlastFire, { Size = K.scaleSize(P.BlastFire.Size, 0.22), Lifetime = NumberRange.new(0.35), Speed = NumberRange.new(6) })] = 2
			c[K.emitter(att, P.Ring, { Size = K.ns(0, 0, 1, 7), Lifetime = NumberRange.new(0.35), EmissionDirection = Enum.NormalId.Front })] = 1
			c[K.emitter(att, P.Flare, { Color = K.rgb(255, 170, 90), Size = K.pop(2, 9, 0, 0.21), Lifetime = NumberRange.new(0.3) })] = 1
			c[K.emitter(att, P.HotSpecks, { Speed = NumberRange.new(14, 36), SpreadAngle = Vector2.new(40, 40), EmissionDirection = Enum.NormalId.Front })] = 16
			c[K.emitter(att, P.Streaks, { Color = ColorSequence.new(K.palette.FireSoft), Speed = NumberRange.new(30, 70),
				SpreadAngle = Vector2.new(25, 25), EmissionDirection = Enum.NormalId.Front })] = 8
		end, 1.2)
		if light then light.Brightness = 6; TweenService:Create(light, TweenInfo.new(0.2), { Brightness = 0 }):Play() end
	end
	return B
end

-- SINGULARITY -------------------------------------------------------------------------------------------------------------
-- Palma para cima: uma anomalia gravitacional escura aparece ACIMA da mão. Núcleo condensado com aro roxo, disco de
-- acreção, anéis que encolhem (sucção), partículas puxadas para o centro, esferas orbitando, pulsos de energia e
-- distorção (casca de vidro). Ao lançar, o núcleo implode num flash.
local PURPLE = Color3.fromRGB(150, 70, 255)
local function buildSingularity(rig, d, folder)
	local hand = handOf(rig.Model, "Right")
	if not hand then return nil end
	local full = rig.Lod == "Full"
	local function off(r: number) return CFrame.new(0, -(hand.Size.Y / 2) - 0.55 - r, 0) end
	local core = mkPart(rig, folder, Enum.PartType.Ball, Enum.Material.SmoothPlastic, Color3.new(0, 0, 0), 0.15)
	local rim = mkPart(rig, folder, Enum.PartType.Ball, Enum.Material.ForceField, PURPLE, 0.2)
	local w = weld(hand, core, off(0.1))
	weld(core, rim, CFrame.identity)
	local light, shell2, orbs, waveEmitter

	if rig.RateK > 0 then
		local att = attach(rig, core)
		-- núcleo girando (preto + roxo) e energia carregada, com cópia preta (contraste)
		local spin = { Texture = K.tex(1084982817), Orientation = Enum.ParticleOrientation.FacingCamera, Speed = NumberRange.new(0),
			Rotation = NumberRange.new(0, 360), Lifetime = NumberRange.new(0.8), LockedToPart = true }
		layer(rig, att, spin, { Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2, Size = K.ns(0, 6, 1, 6), Transparency = K.window(0.2, 0.3),
			RotSpeed = NumberRange.new(400, 700), ZOffset = 0.9 }, 2, 6, true)
		layer(rig, att, spin, { Color = K.rgb(150, 70, 255), LightEmission = 1, Brightness = 2.5, Size = K.ns(0, 5.5, 1, 5), Transparency = K.window(0.2, 0.4),
			RotSpeed = NumberRange.new(-700, -400), ZOffset = 0.95 }, 2, 5, true)
		layer(rig, att, grid(15041986621), { Color = K.rgb(140, 60, 255), LightEmission = 1, Brightness = 5, Size = K.pop(2, 5, 3, 0.3),
			Transparency = K.window(0.2, 0.45), Lifetime = NumberRange.new(0.4, 0.6), Speed = NumberRange.new(0),
			Rotation = NumberRange.new(-360, 360), LockedToPart = true, ZOffset = 1.2 }, 2, 10, true)
		layer(rig, att, grid(15041986621), { Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1, Size = K.pop(3, 8, 5, 0.3),
			Transparency = K.window(0.1, 0.4, 0.2), Lifetime = NumberRange.new(0.4, 0.6), Speed = NumberRange.new(0),
			Rotation = NumberRange.new(-360, 360), LockedToPart = true, ZOffset = 1.15 }, 1, 6, true)
		-- disco de acreção (plano perpendicular ao braço = horizontal com o braço erguido) + anéis que ENCOLHEM
		local disc = { Orientation = VP, EmissionDirection = Enum.NormalId.Top, Lifetime = NumberRange.new(1), Speed = NumberRange.new(0.01),
			Rotation = NumberRange.new(0, 360), LockedToPart = true }
		layer(rig, att, disc, { Texture = K.tex(16669803246), Color = K.rgb(150, 70, 255), LightEmission = 1, Brightness = 5,
			Size = K.ns(0, 8.8, 1, 7.2), Transparency = K.window(0.25, 0.3), RotSpeed = NumberRange.new(250, 350), ZOffset = 0.5 }, 1.5, 3.5, true)
		layer(rig, att, disc, { Texture = K.tex(16669903446), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2,
			Size = K.ns(0, 7.6, 1, 6.4), Transparency = K.window(0.25, 0.3, 0.15), RotSpeed = NumberRange.new(-320, -220), ZOffset = 0.45 }, 1.5, 3.5, true)
		layer(rig, att, { Texture = K.tex(16950679789), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2, Orientation = VP,
			EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(17, 1), Transparency = K.window(0.3, 0.15), Lifetime = NumberRange.new(0.6),
			Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-450, -300), ZOffset = 0.3 }, nil, 1, 3.5, true)
		layer(rig, att, { Texture = K.tex(8048608283), Color = K.rgb(170, 90, 255), LightEmission = 1, Brightness = 5, Orientation = VP,
			EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(18, 2), Transparency = K.window(0.3, 0.2), Lifetime = NumberRange.new(0.5),
			Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), ZOffset = 0.35 }, nil, 1, 3, true)
		-- partículas puxadas das bordas para o centro
		local shell = mkPart(rig, folder, Enum.PartType.Ball, Enum.Material.SmoothPlastic, Color3.new(1, 1, 1), 6.4)
		shell.Transparency = 1
		weld(core, shell, CFrame.identity)
		local life = 0.5
		suckLayer(rig, shell, { Texture = K.tex(9986395843), Color = K.rgb(205, 160, 255), LightEmission = 0.3, Brightness = 7, Orientation = VPar,
			Size = K.ns(0, 0.7, 1, 0.3), Squash = K.ns(0, 0.13, 1, 4), Transparency = K.window(0.2, 0.2) }, nil, 10, 46, 3.2, life)
		suckLayer(rig, shell, { Texture = K.tex(10632727506), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2, Orientation = VPar,
			Size = K.ns(0, 0.9, 1, 0.3), Transparency = K.window(0.2, 0.2) }, nil, 8, 30, 3.2, life)
		suckLayer(rig, shell, with(grid(16676262776), { Color = K.rgb(200, 120, 255), LightEmission = 1, Brightness = 12,
			Size = K.ns(0, 1.4, 1, 0.3), Transparency = K.window(0.2, 0.3), Rotation = NumberRange.new(-360, 360) }), nil, 5, 22, 3.2, life)
		-- pulsos de energia saindo do núcleo (emitidos por temporizador)
		waveEmitter = K.emitter(att, { Texture = K.tex(8048608283), Color = K.rgb(190, 120, 255), LightEmission = 1, Brightness = 5, Orientation = VP,
			EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(0.5, 5), Transparency = K.window(0.1, 0.5), Lifetime = NumberRange.new(0.4),
			Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), ZOffset = 1.1 })
		if full then
			suckLayer(rig, shell, { Texture = K.tex(8068783649), Color = K.rgb(255, 255, 255), LightEmission = 1, Brightness = 500, Size = K.ns(0, 0.25, 1, 0.05),
				Transparency = K.window(0.2, 0.2), Orientation = VPar }, nil, 6, 20, 3.2, life)
			-- 3 esferas escuras orbitando o núcleo com rastro roxo
			orbs = {}
			for i = 1, 3 do
				local o = mkPart(rig, folder, Enum.PartType.Ball, Enum.Material.Neon, Color3.fromRGB(190, 120, 255), 0.22)
				local ow = weld(core, o, CFrame.identity)
				local oa = attach(rig, o)
				layer(rig, oa, with(grid(16676262776), { Color = K.rgb(200, 120, 255), LightEmission = 1, Brightness = 10, Size = K.ns(0, 1, 1, 0.2),
					Transparency = K.window(0.1, 0.7), Lifetime = NumberRange.new(0.25), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360) }), nil, 14, 26)
				orbs[i] = { w = ow, a0 = i * 2.094, tilt = (i - 2) * 0.8 }
			end
			-- distorção espacial: casca de vidro escura em volta da anomalia
			shell2 = mkPart(rig, folder, Enum.PartType.Ball, Enum.Material.Glass, Color3.fromRGB(60, 30, 100), 1)
			shell2.Transparency = 0.88
			weld(core, shell2, CFrame.identity)
			light = addLight(rig, core, PURPLE, 14)
		end
	end

	local t0, nextWave = os.clock(), 0
	local B = {}
	function B.update(alpha: number, dt: number)
		local diam = 0.15 + alpha ^ 0.8 * 1.35
		local r = diam / 2
		core.Size = Vector3.one * diam
		rim.Size = Vector3.one * diam * 1.45
		rim.Transparency = 0.15 + 0.15 * math.sin((os.clock() - t0) * 18)
		w.C0 = off(r)
		if shell2 then shell2.Size = Vector3.one * diam * 2.6 end
		if light then light.Brightness = 0.5 + 2.8 * alpha; light.Range = 8 + 6 * alpha end
		if orbs then
			local t = os.clock() - t0
			local rad = r * 1.9 + 0.35 + (1 - alpha) * 0.5
			for _, o in orbs do
				local ang = o.a0 + t * (4 + 14 * alpha)
				o.w.C0 = CFrame.new(CFrame.Angles(o.tilt, 0, 0) * Vector3.new(math.cos(ang) * rad, 0, math.sin(ang) * rad))
			end
		end
		if waveEmitter and os.clock() >= nextWave then
			nextWave = os.clock() + lerp(0.28, 0.12, alpha)
			waveEmitter:Emit(1)
		end
		tickLayers(rig, alpha, diam / 3.4)
	end
	function B.release()
		local pos = core.Position
		local dir = dirOf(d, rig.Model)
		core.Transparency = 1
		rim.Transparency = 1
		burstHolder(rig, folder, pos, dir, function(att, c, holder)
			c[K.emitter(att, with(grid(11372587580), { Color = K.rgb(235, 200, 255), LightEmission = 1, Brightness = 10, Size = K.pop(1, 6, 3, 0.25),
				Transparency = K.window(0.05, 0.4), Lifetime = NumberRange.new(0.3), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), ZOffset = 4 }))] = 1
			c[K.emitter(att, with(P.Flare, { Color = K.rgb(255, 220, 255), Size = K.pop(1, 8, 0, 0.21), Lifetime = NumberRange.new(0.35) }))] = 1
			c[K.emitter(att, { Texture = K.tex(8888098483), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2, Orientation = VP,
				Size = K.easeOut(0, 7), Transparency = K.tailFade(0.6), Lifetime = NumberRange.new(0.45), Speed = NumberRange.new(0.01),
				Rotation = NumberRange.new(0, 360), EmissionDirection = Enum.NormalId.Front, ZOffset = 0.95 })] = 1
			c[K.emitter(att, { Texture = K.tex(8048608283), Color = K.rgb(170, 90, 255), LightEmission = 1, Brightness = 6, Orientation = VP,
				Size = K.easeOut(0, 8), Transparency = K.tailFade(0.6), Lifetime = NumberRange.new(0.45), Speed = NumberRange.new(0.01),
				Rotation = NumberRange.new(0, 360), EmissionDirection = Enum.NormalId.Front, ZOffset = 1 })] = 1
			c[K.emitter(att, { Texture = K.tex(10439119562), Color = K.rgb(190, 130, 255), LightEmission = 1, Brightness = 8, Orientation = VPar,
				Size = K.ns(0, 1.2, 1, 0.3), Transparency = K.window(0.05, 0.5), Lifetime = NumberRange.new(0.4, 0.7), Speed = NumberRange.new(30, 60),
				Drag = 6, SpreadAngle = Vector2.new(360, 360), Rotation = NumberRange.new(0, 360), ZOffset = 2.5 })] = 12
			c[K.emitter(att, { Texture = K.tex(12130244331), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2, Orientation = VPar,
				Size = K.ns(0, 1.4, 1, 0.4), Transparency = K.window(0.05, 0.5), Lifetime = NumberRange.new(0.4, 0.7), Speed = NumberRange.new(28, 55),
				Drag = 6, SpreadAngle = Vector2.new(360, 360), Rotation = NumberRange.new(0, 360), ZOffset = 2.45 })] = 8
			local l = Instance.new("PointLight"); l.Color, l.Brightness, l.Range = Color3.fromRGB(220, 120, 255), 8, 16; l.Shadows = false; l.Parent = holder
			TweenService:Create(l, TweenInfo.new(0.3), { Brightness = 0 }):Play()
		end, 1.0)
		if light then light.Brightness = 0 end
	end
	return B
end

-- ELECTRIC FIST -----------------------------------------------------------------------------------------------------------
-- Dois braços: recuam carregando eletricidade, os punhos se aproximam soltando arcos entre eles, se chocam (descarga) e a
-- postura termina em guarda com uma descarga forte. Raios, centelhas e linhas de velocidade presos nas duas mãos, arcos
-- (Beams) mão↔mão e ao longo de cada braço. Reaproveita os presets do dash/punho (ElectricDashVFX/ElectricFistVFX).
local BLUE = Color3.fromRGB(80, 170, 255)
local function newBeam(rig, a0: Attachment, a1: Attachment, tex: number, width: number, color: Color3): Beam
	local b = Instance.new("Beam")
	b.Attachment0, b.Attachment1 = a0, a1
	b.Texture = K.tex(tex)
	b.TextureMode = Enum.TextureMode.Stretch
	b.TextureLength = 1
	b.TextureSpeed = 3
	b.LightEmission, b.LightInfluence, b.FaceCamera = 1, 0, true
	b.Color = ColorSequence.new(color)
	b.Width0, b.Width1 = width, width
	b.Segments = 12
	b.Transparency = NumberSequence.new(1)
	b.Parent = a0.Parent
	track(rig, b)
	table.insert(rig.Beams, b)
	return b
end

local function buildFist(rig, d, folder)
	local R, L = handOf(rig.Model, "Right"), handOf(rig.Model, "Left")
	if not R or not L then return nil end
	local full = rig.Lod == "Full"
	local DP = DashVFX.Presets
	local s = 0.5
	local function tip(h: BasePart): Attachment
		return attach(rig, h, h.Name:find("Arm") and Vector3.new(0, -h.Size.Y / 2 + 0.25, 0) or Vector3.zero)
	end
	local aR, aL = tip(R), tip(L)
	local pulseSpec = with(P.Charge, { Color = K.rgb(90, 170, 255), Size = K.ns(0, 2.6, 1, 0.5), Lifetime = NumberRange.new(0.25) })
	local pulses = {}
	local light

	if rig.RateK > 0 then
		for _, a in { aR, aL } do
			layer(rig, a, DP.BOLT, { Size = K.pop(2 * s, 6.5 * s, 3 * s, 0.3) }, 4, 40, true)
			layer(rig, a, DP.BOLT, { Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1, ZOffset = 0.95, Size = K.pop(2 * s, 6.5 * s, 3 * s, 0.3) }, 2, 20, true)
			layer(rig, a, DP.SPARKS, { Size = K.ns(0, 2.2 * s, 1, 1.4 * s), Speed = NumberRange.new(6 * s, 18 * s) }, 6, 44, true)
			layer(rig, a, DP.SPEED_LINES, { Size = K.ns(0, 0.5 * s, 1, 0.5 * s), Speed = NumberRange.new(30 * s, 90 * s), SpreadAngle = Vector2.new(360, 360) }, 6, 50)
			layer(rig, a, { Texture = K.tex(8068783649), Color = K.rgb(90, 170, 255), LightEmission = 1, Brightness = 8, Size = K.ns(0, 3.4, 1, 2.6),
				Transparency = K.ns(0, 0.35, 1, 1), Lifetime = NumberRange.new(0.12), Speed = NumberRange.new(0), LockedToPart = true, ZOffset = 0.5 }, nil, 8, 18, true)
			table.insert(pulses, K.emitter(a, pulseSpec))
		end
	end
	local beams = {}
	if rig.RateK > 0 then
		beams.hands = newBeam(rig, aR, aL, 10365550877, 0.32, Color3.fromRGB(190, 225, 255))
		if full then
			beams.hands2 = newBeam(rig, aR, aL, 9541055154, 0.2, BLUE)
			-- descargas percorrendo os braços (ombro → mão), só em R6
			for _, pair in { { R, aR }, { L, aL } } do
				local h, a = pair[1], pair[2]
				if h.Name:find("Arm") then
					local sh = attach(rig, h, Vector3.new(0, h.Size.Y / 2 - 0.15, 0))
					table.insert(beams, newBeam(rig, sh, a, 10365550877, 0.14, Color3.fromRGB(160, 210, 255)))
					layer(rig, attach(rig, h), DP.SPARKS, { Size = K.ns(0, 1.2 * s, 1, 0.8 * s), Speed = NumberRange.new(3, 9) }, 0, 24)
				end
			end
			light = addLight(rig, aR, BLUE, 12)
		end
	end

	local t0, nextPulse, nextJitter, clapped = os.clock(), 0, 0, false
	local clapAt = (CastAnimations.ElectricFist.Clap or 0.36) / CastAnimations.ElectricFist.Release
	local function mid(): Vector3 return (aR.WorldPosition + aL.WorldPosition) / 2 end
	local B = {}
	function B.update(alpha: number, dt: number)
		local now = os.clock()
		tickLayers(rig, alpha, 0.6 + 0.4 * alpha)
		if light then light.Brightness = 0.5 + 3 * alpha end
		if now >= nextPulse and #pulses > 0 then
			nextPulse = now + lerp(0.22, 0.09, alpha)
			for _, e in pulses do e:Emit(1) end
		end
		if now >= nextJitter and next(beams) ~= nil then
			nextJitter = now + 1 / 30
			local dist = (aR.WorldPosition - aL.WorldPosition).Magnitude
			local vis = math.clamp((2.6 - dist) / 1.6, 0, 1) -- arcos entre os punhos só quando se aproximam
			for key, b in beams do
				local tr
				if key == "hands" or key == "hands2" then
					tr = vis > 0 and (1 - vis * (0.7 + 0.3 * math.random())) or 1
				else
					tr = lerp(0.9, 0.35, alpha) + (math.random() - 0.5) * 0.2
				end
				b.Transparency = NumberSequence.new(math.clamp(tr, 0, 1))
				b.CurveSize0 = (math.random() - 0.5) * 1.6
				b.CurveSize1 = (math.random() - 0.5) * 1.6
			end
		end
		if not clapped and alpha >= clapAt then
			clapped = true
			local q = rig.Quality
			FistVFX.Hit({ Position = mid(), Strong = true }, folder, q) -- o choque dos punhos
			DashVFX.Burst(mid(), dirOf(d, rig.Model), 4, folder, q, false)
		end
	end
	function B.release()
		for _, b in rig.Beams do b.Transparency = NumberSequence.new(1) end
		DashVFX.Burst(mid(), dirOf(d, rig.Model), 8, folder, rig.Quality, true) -- descarga forte da ativação
		if light then light.Brightness = 7; TweenService:Create(light, TweenInfo.new(0.25), { Brightness = 0 }):Play() end
	end
	return B
end

local BUILDERS = { Fireball = buildFireball, Singularity = buildSingularity, ElectricFist = buildFist }

-- ciclo de vida ------------------------------------------------------------------------------------------------------------
local function destroyRig(rig)
	if rig.Dead then return end
	rig.Dead = true
	if rigs[rig.Model] == rig then rigs[rig.Model] = nil end
	rigCount -= 1
	if rig.Lod == "Full" then fullActive -= 1 end
	for _, l in rig.Layers do
		if l.e.Parent then l.e.Rate = 0; l.e.Enabled = false end
	end
	for _, b in rig.Beams do b.Enabled = false end
	for _, l in rig.Lights do l.Brightness = 0 end
	for _, i in rig.Inst do
		if i.Parent then
			if i:IsA("BasePart") then i.Transparency = 1 end
			Debris:AddItem(i, 0.8) -- deixa as últimas partículas sumirem
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	for model, rig in rigs do
		local hum = rig.Hum
		if not model.Parent or not hum.Parent or hum.Health <= 0 or now - rig.T0 > rig.Dur + 0.8 then
			destroyRig(rig)
		elseif rig.Released then
			if now - rig.TRel > 0.2 then destroyRig(rig) end
		else
			local alpha = (now - rig.T0) / rig.Dur
			if alpha >= 1 then
				rig.Released, rig.TRel = true, now
				local ok, err = pcall(rig.Build.release)
				if not ok then warn("[CastVFX] release: " .. tostring(err)) end
			else
				local ok, err = pcall(rig.Build.update, alpha, dt)
				if not ok then
					warn("[CastVFX] update: " .. tostring(err))
					destroyRig(rig)
				end
			end
		end
	end
	if rigCount <= 0 and loop then
		loop:Disconnect()
		loop = nil
	end
end

local function lodFor(root: BasePart, quality: string): string
	local cam = workspace.CurrentCamera
	local dist = cam and (root.Position - cam.CFrame.Position).Magnitude or 0
	if dist > DIST_MID then return "Min" end
	if dist > DIST_FULL or quality ~= "High" then return "Mid" end
	if fullActive >= MAX_FULL then return "Mid" end
	return "Full"
end

function CastVFX.Handles(powerId: any): boolean
	return type(powerId) == "string" and BUILDERS[powerId] ~= nil
end

function CastVFX.Start(d: any, folder: Instance, quality: string): boolean
	local model = d.Model
	if not CastVFX.Handles(d.PowerId) or typeof(model) ~= "Instance" or not model:IsA("Model") or not model.Parent then return false end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not root then return false end
	local old = rigs[model]
	if old then destroyRig(old) end
	if rigCount >= MAX_RIGS then return false end
	local lod = lodFor(root, quality)
	local rig = {
		Model = model, Hum = hum, T0 = os.clock(), Dur = math.max(tonumber(d.CastTime) or 0.4, 0.15), Lod = lod,
		RateK = RATE_K[lod], Quality = lod == "Full" and quality or "Low", Layers = {}, Inst = {}, Beams = {}, Lights = {}, Released = false,
	}
	rigs[model] = rig
	rigCount += 1
	if lod == "Full" then fullActive += 1 end
	local ok, build = pcall(BUILDERS[d.PowerId], rig, d, folder)
	if not ok or not build then
		if not ok then warn("[CastVFX] " .. tostring(d.PowerId) .. ": " .. tostring(build)) end
		destroyRig(rig)
		return false
	end
	rig.Build = build
	if not loop then loop = RunService.Heartbeat:Connect(step) end
	return true
end

-- interrupção / morte / fim de partida: some na hora (sem efeito de liberação)
function CastVFX.Stop(model: any)
	local rig = typeof(model) == "Instance" and rigs[model] or nil
	if rig then destroyRig(rig) end
end

function CastVFX.GetStats()
	return { Active = rigCount, Full = fullActive, Loop = loop ~= nil }
end

return CastVFX
