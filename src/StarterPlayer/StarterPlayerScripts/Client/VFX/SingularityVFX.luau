-- Singularidade (estilo do pack, skill roblox-vfx-style): esfera escura com aro roxo, vórtice que SUGA partículas
-- (forma esférica, para dentro), anéis girando no chão, camada de tinta preta e implosão com onda de choque.
-- Apenas apresentação.
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local K = require(script.Parent.VFXKit)

local SingularityVFX = {}
local PURPLE = Color3.fromRGB(150, 70, 255)
local PINK = Color3.fromRGB(220, 120, 255)

local function part(folder: Instance, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Shape = shape
	p.Size = size
	p.Color = color
	p.Material = material
	p.Parent = folder
	return p
end

local function orb(folder: Instance, radius: number): (Part, Part)
	local core = part(folder, Enum.PartType.Ball, Vector3.one * radius * 2, Color3.new(0, 0, 0), Enum.Material.SmoothPlastic)
	local rim = part(folder, Enum.PartType.Ball, Vector3.one * radius * 2.5, PURPLE, Enum.Material.ForceField)
	rim.Transparency = 0.1
	return core, rim
end

local GLOW = {
	Texture = K.tex(8068783649), Color = K.rgb(150, 70, 255), LightEmission = 1, Brightness = 6,
	Size = K.ns(0, 4, 1, 3), Transparency = K.ns(0, 0.4, 1, 1),
	Lifetime = NumberRange.new(0.15), Speed = NumberRange.new(0), Rate = 20, LockedToPart = true, ZOffset = 0.5,
}
local TRAIL_INK = {
	Texture = K.tex(16664675233), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(0, 0, 0), LightEmission = -2, Brightness = 2,
	Size = K.pop(1.5, 3.5, 1, 0.3), Transparency = K.window(0.1, 0.4, 0.2),
	Lifetime = NumberRange.new(0.3, 0.45), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), Rate = 30, ZOffset = 0.4,
}
local TRAIL_SPARK = {
	Texture = K.tex(16676262776), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(200, 120, 255), LightEmission = 1, Brightness = 10,
	Size = K.ns(0, 1.2, 1, 0.4), Transparency = K.window(0.2, 0.7),
	Lifetime = NumberRange.new(0.2, 0.35), Speed = NumberRange.new(2, 6), Drag = 4,
	Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(360, 360), Rate = 30, ZOffset = 1,
}

-- esfera viajando até o ponto de impacto
function SingularityVFX.Throw(d: any, folder: Instance, quality: string)
	local from, to, t = d.From, d.To, math.max(d.Time or 0.3, 0.05)
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then return end
	local core, rim = orb(folder, 0.9)
	core.Position, rim.Position = from, from
	local att = Instance.new("Attachment"); att.Parent = core
	K.emitter(att, GLOW)
	K.emitter(att, TRAIL_INK, quality ~= "High" and { Rate = 14 } or nil)
	K.emitter(att, TRAIL_SPARK, quality ~= "High" and { Rate = 12 } or nil)
	local l = Instance.new("PointLight"); l.Color, l.Brightness, l.Range = PURPLE, 3, 10; l.Parent = core
	local info = TweenInfo.new(t, Enum.EasingStyle.Linear)
	TweenService:Create(core, info, { Position = to }):Play()
	TweenService:Create(rim, info, { Position = to }):Play()
	Debris:AddItem(core, t + 0.05)
	Debris:AddItem(rim, t + 0.05)
end

-- camadas do vórtice e da explosão (texturas do pack: references/textures.md) ---------------------------------------
local VP = Enum.ParticleOrientation.VelocityPerpendicular
local VPar = Enum.ParticleOrientation.VelocityParallel
local function grid(id) return { Texture = K.tex(id), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4 } end
local function with(base, extra) local t = table.clone(base); for k, v in extra do t[k] = v end; return t end

-- buraco negro ativo: núcleo + energia carregada girando + disco de acreção (tornado deitado, claro e escuro)
-- + anéis que ENCOLHEM (sucção) + partículas e pedras sugadas da borda para o centro
function SingularityVFX.Open(d: any, folder: Instance, quality: string)
	local pos, radius, dur = d.Position, d.Radius or 18, d.Duration or 2.4
	if typeof(pos) ~= "Vector3" then return end
	local low = quality ~= "High"
	local q = low and 0.5 or 1
	local core, rim = orb(folder, 1.6)
	core.Position, rim.Position = pos, pos
	core.Size, rim.Size = Vector3.one * 0.5, Vector3.one * 0.6
	TweenService:Create(core, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Size = Vector3.one * 3.4 }):Play()
	TweenService:Create(rim, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Size = Vector3.one * 4.6 }):Play()
	local list = {}
	local function add(e) table.insert(list, e) return e end

	-- núcleo (em volta da esfera)
	local att = Instance.new("Attachment"); att.Parent = core
	add(K.emitter(att, { Texture = K.tex(1084982817), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2,
		Size = K.ns(0, 6, 1, 6), Transparency = K.window(0.2, 0.3), Lifetime = NumberRange.new(0.8),
		Speed = NumberRange.new(0), RotSpeed = NumberRange.new(400, 700), Rotation = NumberRange.new(0, 360),
		Rate = 6, LockedToPart = true, ZOffset = 0.9 }))
	add(K.emitter(att, { Texture = K.tex(1084982817), Color = K.rgb(170, 90, 255), LightEmission = 1, Brightness = 8,
		Size = K.ns(0, 8, 1, 7), Transparency = K.window(0.2, 0.3), Lifetime = NumberRange.new(0.8),
		Speed = NumberRange.new(0), RotSpeed = NumberRange.new(-700, -400), Rotation = NumberRange.new(0, 360),
		Rate = 6, LockedToPart = true, ZOffset = 0.95 }))
	-- energia carregada (4x4, Br 25) + cópia preta
	add(K.emitter(att, with(grid(15041986621), { Color = K.rgb(160, 80, 255), LightEmission = 1, Brightness = 25,
		Size = K.pop(3, 8, 5, 0.3), Transparency = K.window(0.1, 0.3), Lifetime = NumberRange.new(0.4, 0.6),
		Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), Rate = 10 * q + 2, LockedToPart = true, ZOffset = 1.2 })))
	add(K.emitter(att, with(grid(15041986621), { Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1,
		Size = K.pop(3, 8, 5, 0.3), Transparency = K.window(0.1, 0.4, 0.2), Lifetime = NumberRange.new(0.4, 0.6),
		Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), Rate = 6 * q + 1, LockedToPart = true, ZOffset = 1.15 })))

	-- disco de acreção deitado: tornado roxo + tornado preto girando ao contrário
	local flat = Instance.new("Attachment"); flat.Parent = core
	add(K.emitter(flat, { Texture = K.tex(16669803246), Color = K.rgb(150, 70, 255), LightEmission = 1, Brightness = 5,
		Orientation = VP, EmissionDirection = Enum.NormalId.Top, Size = K.ns(0, radius * 1.1, 1, radius * 0.9),
		Transparency = K.window(0.25, 0.3), Lifetime = NumberRange.new(1), Speed = NumberRange.new(0.01),
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(250, 350), Rate = 3, LockedToPart = true, ZOffset = 0.5 }))
	add(K.emitter(flat, { Texture = K.tex(16669903446), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2,
		Orientation = VP, EmissionDirection = Enum.NormalId.Top, Size = K.ns(0, radius * 0.95, 1, radius * 0.8),
		Transparency = K.window(0.25, 0.3, 0.15), Lifetime = NumberRange.new(1), Speed = NumberRange.new(0.01),
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-320, -220), Rate = 3, LockedToPart = true, ZOffset = 0.45 }))
	-- anéis que encolhem da borda até o núcleo (sucção): espiral preta + anel roxo
	add(K.emitter(flat, { Texture = K.tex(16950679789), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2,
		Orientation = VP, EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(radius * 2.2, 1),
		Transparency = K.window(0.3, 0.15), Lifetime = NumberRange.new(0.7), Speed = NumberRange.new(0.01),
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-450, -300), Rate = 3 * q + 1, ZOffset = 0.3 }))
	add(K.emitter(flat, { Texture = K.tex(8048608283), Color = K.rgb(170, 90, 255), LightEmission = 1, Brightness = 5,
		Orientation = VP, EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(radius * 2.4, 2),
		Transparency = K.window(0.3, 0.2), Lifetime = NumberRange.new(0.6), Speed = NumberRange.new(0.01),
		Rotation = NumberRange.new(0, 360), Rate = 2 * q + 1, ZOffset = 0.35 }))

	-- sucção: casca na borda do raio; tudo nasce na superfície e voa para o centro
	local shell = part(folder, Enum.PartType.Ball, Vector3.one * radius * 2, PURPLE, Enum.Material.SmoothPlastic)
	shell.Transparency = 1
	shell.Position = pos
	local life = 0.65
	local function suck(spec, rate)
		local e = K.emitter(shell, spec, { Rate = rate, Lifetime = NumberRange.new(life), Speed = NumberRange.new(radius / life * 0.95), Drag = 0 })
		e.Shape = Enum.ParticleEmitterShape.Sphere
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
		return add(e)
	end
	suck({ Texture = K.tex(9986395843), Color = K.rgb(205, 160, 255), LightEmission = 0.3, Brightness = 7, Orientation = VPar,
		Size = K.ns(0, 0.7, 1, 0.3), Squash = K.ns(0, 0.13, 1, 4), Transparency = K.window(0.2, 0.2) }, 90 * q)
	suck({ Texture = K.tex(10632727506), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2, Orientation = VPar,
		Size = K.ns(0, 0.9, 1, 0.3), Transparency = K.window(0.2, 0.2) }, 50 * q)
	suck(with(grid(16676262776), { Color = K.rgb(170, 90, 255), LightEmission = 1, Brightness = 12,
		Size = K.ns(0, 1.4, 1, 0.3), Transparency = K.window(0.2, 0.3), Rotation = NumberRange.new(-360, 360) }), 35 * q)
	suck({ Texture = K.tex(12111686783), Flipbook = Enum.ParticleFlipbookLayout.Grid2x2, Color = K.rgb(70, 60, 80), LightEmission = 0,
		Brightness = 2, Size = K.ns(0, 1.2, 1, 0.4), Transparency = K.window(0.15, 0.2), Rotation = NumberRange.new(-360, 360),
		RotSpeed = NumberRange.new(-300, 300) }, 12 * q)
	if not low then
		suck({ Texture = K.tex(8068783649), Color = K.rgb(255, 255, 255), LightEmission = 1, Brightness = 500,
			Size = K.ns(0, 0.25, 1, 0.05), Transparency = K.window(0.2, 0.2) }, 60)
	end

	for _, e in list do e.Enabled = true end
	local l = Instance.new("PointLight"); l.Color, l.Brightness, l.Range = PURPLE, 0, radius; l.Parent = core
	TweenService:Create(l, TweenInfo.new(0.3), { Brightness = 5 }):Play()

	local t0 = os.clock()
	local spin = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		rim.Transparency = 0.15 + 0.15 * math.sin(t * 18)
		rim.CFrame = CFrame.new(pos) * CFrame.Angles(t * 2, t * 3, 0)
		-- o núcleo cresce até a implosão
		local g = 3.4 + math.min(t / dur, 1) * 1.2
		if t > 0.3 then core.Size = Vector3.one * g end
	end)
	task.delay(dur, function()
		spin:Disconnect()
		for _, e in list do e.Enabled = false end
		-- implosão: o núcleo some num piscar antes de explodir
		TweenService:Create(core, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.one * 0.1 }):Play()
		TweenService:Create(rim, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = Vector3.one * 0.1 }):Play()
		Debris:AddItem(core, 0.12)
		Debris:AddItem(rim, 0.12)
		Debris:AddItem(shell, 0.8)
	end)
end

-- tremor de câmera (só o jogador local, perto da explosão)
local function shake(pos: Vector3, range: number, power: number)
	local lp = game:GetService("Players").LocalPlayer
	local char = lp and lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not root then return end
	local dist = (root.Position - pos).Magnitude
	if dist > range then return end
	local amp = power * (1 - dist / range)
	local t0 = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if t > 0.45 or not hum.Parent then
			conn:Disconnect()
			hum.CameraOffset = Vector3.zero
			return
		end
		local a = amp * (1 - t / 0.45)
		hum.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * a
	end)
end

-- EXPLOSÃO: flash + estrela, duplo anel no chão (preto e roxo), onda de choque anime (clara + escura), vento de
-- explosão, energia carregada, fumaça escura, estilhaços claros/escuros, riscos, faíscas, pedras e raios de luz.
function SingularityVFX.Collapse(d: any, folder: Instance, quality: string)
	local pos, r = d.Position, d.Radius or 10
	if typeof(pos) ~= "Vector3" then return end
	local pr = d.PullRadius or r * 2
	local low = quality ~= "High"
	local density = low and 0.5 or 1
	local f = r / 10
	local holder, att = K.anchor(pos, folder)
	local flat = Instance.new("Attachment"); flat.Parent = holder
	local counts = {}
	local function emit(parent, spec, n) counts[K.emitter(parent, spec)] = n end

	-- flash e estrela
	emit(att, with(grid(11372587580), { Color = K.rgb(235, 200, 255), LightEmission = 1, Brightness = 10,
		Size = K.pop(4 * f, 22 * f, 10 * f, 0.25), Transparency = K.window(0.05, 0.4), Lifetime = NumberRange.new(0.35),
		Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), ZOffset = 4 }), 1)
	emit(att, with(K.preset.Flare, { Color = K.rgb(255, 220, 255), Size = K.pop(3 * f, 30 * f, 0, 0.21), Lifetime = NumberRange.new(0.45) }), 1)
	-- duplo anel no chão: preto (contraste) + roxo
	emit(flat, { Texture = K.tex(8888098483), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2, Orientation = VP,
		EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(0, pr * 2.3), Transparency = K.tailFade(0.6),
		Lifetime = NumberRange.new(0.6), Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), ZOffset = 0.95 }, 1)
	emit(flat, { Texture = K.tex(8048608283), Color = K.rgb(170, 90, 255), LightEmission = 1, Brightness = 6, Orientation = VP,
		EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(0, pr * 2.5), Transparency = K.tailFade(0.6),
		Lifetime = NumberRange.new(0.6), Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), ZOffset = 1 }, 1)
	emit(flat, { Texture = K.tex(10176632695), Color = K.rgb(63, 63, 63), LightEmission = 0, Brightness = 2, Orientation = VP,
		EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(0, r * 3.6, 1), Transparency = K.window(0.05, 0.6),
		Lifetime = NumberRange.new(0.35, 0.5), Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), ZOffset = 0.9 }, 2)
	-- onda de choque anime (4x4) clara + escura
	emit(att, with(grid(16477162837), { Color = K.rgb(180, 110, 255), LightEmission = 1, Brightness = 6,
		Size = K.easeOut(2 * f, 30 * f, 1), Transparency = K.window(0.05, 0.3), Lifetime = NumberRange.new(0.5),
		Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), ZOffset = 2 }), 1)
	emit(att, with(grid(16477162837), { Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1,
		Size = K.easeOut(2 * f, 27 * f, 1), Transparency = K.window(0.05, 0.4, 0.2), Lifetime = NumberRange.new(0.5),
		Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), ZOffset = 1.95 }), 1)
	-- energia carregada explodindo
	emit(att, with(grid(15041986621), { Color = K.rgb(160, 80, 255), LightEmission = 1, Brightness = 25,
		Size = K.pop(4 * f, 16 * f, 8 * f, 0.25), Transparency = K.window(0.05, 0.4), Lifetime = NumberRange.new(0.4, 0.6),
		Speed = NumberRange.new(8, 20), Drag = 5, SpreadAngle = Vector2.new(360, 360), Rotation = NumberRange.new(-360, 360), ZOffset = 1.5 }), 4)
	-- raios de luz (anime)
	emit(att, { Texture = K.tex(1053548563), Color = K.rgb(200, 150, 255), LightEmission = 1, Brightness = 6,
		Size = K.pop(r, r * 3.2, 0, 0.3), Transparency = K.window(0.1, 0.5), Lifetime = NumberRange.new(0.45),
		Speed = NumberRange.new(0), Rotation = NumberRange.new(0, 360), ZOffset = 3 }, 2)
	-- fumaça escura (fica um pouco, some no Low)
	if not low then
		emit(att, with(K.preset.DarkSmoke, { Size = K.scaleSize(K.preset.DarkSmoke.Size, f * 1.2), Speed = NumberRange.new(10, 25),
			Drag = 3, SpreadAngle = Vector2.new(360, 360) }), 6)
	end
	-- estilhaços, riscos e faíscas
	emit(att, { Texture = K.tex(10439119562), Color = K.rgb(190, 130, 255), LightEmission = 1, Brightness = 8, Orientation = VPar,
		Size = K.ns(0, 1.4, 1, 0.4), Transparency = K.window(0.05, 0.5), Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(60, 120), Drag = 6, SpreadAngle = Vector2.new(360, 360), Rotation = NumberRange.new(0, 360), ZOffset = 2.5 }, math.floor(22 * density))
	emit(att, { Texture = K.tex(12130244331), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2, Orientation = VPar,
		Size = K.ns(0, 1.6, 1, 0.5), Transparency = K.window(0.05, 0.5), Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(55, 110), Drag = 6, SpreadAngle = Vector2.new(360, 360), Rotation = NumberRange.new(0, 360), ZOffset = 2.45 }, math.floor(14 * density))
	emit(att, with(K.preset.Streaks, { Color = K.rgb(215, 170, 255), Speed = NumberRange.new(50, 100) }), math.floor(20 * density))
	emit(att, with(K.preset.HotSpecks, { Color = K.rgb(190, 120, 255), Speed = NumberRange.new(30, 70) }), math.floor(40 * density))
	emit(att, { Texture = K.tex(10632727506), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 2,
		Size = K.ns(0, 0.8, 1, 0.2), Transparency = K.window(0.05, 0.5), Lifetime = NumberRange.new(0.5, 0.8),
		Speed = NumberRange.new(68, 136), Drag = 8, SpreadAngle = Vector2.new(360, 360) }, math.floor(25 * density))
	emit(att, { Texture = K.tex(12111686783), Flipbook = Enum.ParticleFlipbookLayout.Grid2x2, Color = K.rgb(80, 70, 90),
		LightEmission = 0, Brightness = 2, Size = K.ns(0, 1.6, 1, 1), Lifetime = NumberRange.new(1, 1.3),
		Speed = NumberRange.new(30, 60), Acceleration = Vector3.new(0, -80, 0), SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Top, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-300, 300) }, math.floor(10 * density))

	local l = Instance.new("PointLight"); l.Color, l.Brightness, l.Range = PINK, 14, math.min(pr * 3, 60); l.Parent = holder
	TweenService:Create(l, TweenInfo.new(0.6), { Brightness = 0 }):Play()
	K.burst(holder, counts, 4, 1)
	-- segunda onda no chão, um instante depois (dá peso)
	task.delay(0.12, function()
		local h2, a2 = K.anchor(pos, folder)
		local c2 = {}
		c2[K.emitter(a2, { Texture = K.tex(8048608283), Color = K.rgb(220, 160, 255), LightEmission = 1, Brightness = 4, Orientation = VP,
			EmissionDirection = Enum.NormalId.Top, Size = K.easeOut(0, pr * 3), Transparency = K.tailFade(0.5),
			Lifetime = NumberRange.new(0.7), Speed = NumberRange.new(0.01), Rotation = NumberRange.new(0, 360), ZOffset = 1.1 })] = 1
		K.burst(h2, c2, 1, 1)
	end)
	shake(pos, pr * 2.2, 1.6)
end

return SingularityVFX
