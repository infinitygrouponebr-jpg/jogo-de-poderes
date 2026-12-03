-- VFXKit: monta efeitos no estilo de arte do pack de VFX (skill roblox-vfx-style).
-- Regras já aplicadas: LightInfluence = 0, Rate = 0 (bursts), flipbook OneShot.
local Debris = game:GetService("Debris")

local K = {}

function K.ns(...: number): NumberSequence
	local a = { ... }
	local keys = {}
	local i = 1
	while i <= #a do
		table.insert(keys, NumberSequenceKeypoint.new(a[i], a[i + 1]))
		i += 2
	end
	return NumberSequence.new(keys)
end

-- curva "ease-out" de 11 pontos (assinatura do pack para ondas de choque, rachaduras e impactos)
function K.easeOut(from: number, to: number, envelope: number?): NumberSequence
	local keys = {}
	for i = 0, 10 do
		local t = i / 10
		local v = from + (to - from) * (1 - (1 - t) ^ 3)
		table.insert(keys, NumberSequenceKeypoint.new(t, v, envelope or 0))
	end
	return NumberSequence.new(keys)
end

-- tamanho "pop": cresce rápido até o pico em peakT e encolhe até final
function K.pop(start: number, peak: number, final: number, peakT: number?): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, start),
		NumberSequenceKeypoint.new(peakT or 0.25, peak),
		NumberSequenceKeypoint.new(1, final),
	})
end

-- janela de visibilidade: invisível -> visível -> visível -> invisível
function K.window(fadeIn: number, fadeOut: number, base: number?): NumberSequence
	local b = base or 0
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(fadeIn, b),
		NumberSequenceKeypoint.new(1 - fadeOut, b),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- visível desde o início, segura e some rápido no fim (fogo de explosão do pack)
function K.tailFade(holdUntil: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(holdUntil, 0),
		NumberSequenceKeypoint.new(holdUntil + (1 - holdUntil) * 0.3, 0.5),
		NumberSequenceKeypoint.new(holdUntil + (1 - holdUntil) * 0.65, 0.85),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function rgb(r: number, g: number, b: number): ColorSequence
	return ColorSequence.new(Color3.fromRGB(r, g, b))
end
K.rgb = rgb

K.palette = {
	FireCore = Color3.fromRGB(255, 52, 11), FireSoft = Color3.fromRGB(255, 124, 91), FireSpecs = Color3.fromRGB(206, 56, 15),
	FireSpark = Color3.fromRGB(255, 35, 5), Lava = Color3.fromRGB(255, 149, 0), Water = Color3.fromRGB(15, 151, 255),
	Lightning = Color3.fromRGB(42, 135, 255), LightningAlt = Color3.fromRGB(0, 131, 255), Arcane = Color3.fromRGB(171, 98, 255),
	Shield = Color3.fromRGB(139, 131, 255), Nature = Color3.fromRGB(107, 153, 102), Gold = Color3.fromRGB(255, 227, 113),
	Smoke = Color3.fromRGB(63, 63, 63), Ink = Color3.fromRGB(0, 0, 0),
}

local function tex(id: number): string
	return "rbxassetid://" .. tostring(id)
end
K.tex = tex

-- Presets copiados dos emissores do pack
K.preset = {
	FireBody = {
		Texture = tex(13818306392), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
		Color = rgb(255, 52, 11), LightEmission = 0.1, Brightness = 5,
		Size = K.pop(1.84, 3.4, 0, 0.28), Transparency = K.ns(0, 0, 1, 0),
		Lifetime = NumberRange.new(0.65), Speed = NumberRange.new(20), Drag = 1,
		Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(0, 360), ZOffset = 0.5,
	},
	FireAsh = {
		Texture = tex(16955854038), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
		Color = rgb(0, 0, 0), LightEmission = 0.1, Brightness = 5,
		Size = K.pop(1.84, 3.4, 0, 0.28), Transparency = K.ns(0, 0, 1, 0),
		Lifetime = NumberRange.new(0.65), Speed = NumberRange.new(20), Drag = 1,
		Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(0, 360), ZOffset = 0.45,
	},
	FireSpecsIn = {
		Texture = tex(11187840108), Color = rgb(206, 56, 15), LightEmission = 0, Brightness = 5,
		Size = K.pop(0, 2.72, 0, 0.26), Transparency = K.ns(0, 1, 0.29, 0, 1, 0),
		Lifetime = NumberRange.new(0.5, 0.75), Speed = NumberRange.new(-40), Drag = 1,
		SpreadAngle = Vector2.new(20, 20), EmissionDirection = Enum.NormalId.Front,
	},
	Ring = {
		Texture = tex(17063107542), Color = rgb(255, 52, 11), LightEmission = 0.1, Brightness = 10,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Size = K.ns(0, 0, 1, 10), Transparency = K.window(0.2, 0.2),
		Lifetime = NumberRange.new(1), Speed = NumberRange.new(0.01), Rotation = NumberRange.new(-360, 360),
		SpreadAngle = Vector2.new(5, 5), ZOffset = 1,
	},
	BlastFire = {
		Texture = tex(11395089850), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
		Color = rgb(255, 124, 91), LightEmission = 0, Brightness = 4.2,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 10.7, 0.9), NumberSequenceKeypoint.new(1, 12.67, 5.2) }),
		Transparency = K.tailFade(0.7), Squash = K.ns(0, 0, 1, -0.12),
		Lifetime = NumberRange.new(0.5), Speed = NumberRange.new(20), Drag = 5,
		Rotation = NumberRange.new(-360, 360), RotSpeed = NumberRange.new(-30, 30), SpreadAngle = Vector2.new(360, 360), ZOffset = 1,
	},
	DarkSmoke = {
		Texture = tex(10180479311), Color = rgb(0, 0, 0), LightEmission = 0.5, Brightness = 4,
		Size = K.ns(0, 13.5, 0.25, 27, 1, 27), Transparency = K.ns(0, 0.17, 1, 1),
		Lifetime = NumberRange.new(2, 4), Speed = NumberRange.new(5), Drag = 1,
		Rotation = NumberRange.new(-360, 360), RotSpeed = NumberRange.new(-18, 18), SpreadAngle = Vector2.new(360, 360),
	},
	HotSpecks = {
		Texture = tex(8068783649), Color = rgb(255, 35, 5), LightEmission = 1, Brightness = 500,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.69, 0.69), NumberSequenceKeypoint.new(0.67, 0.06, 0.06), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.8, 2.5), Speed = NumberRange.new(30), Drag = 2,
		Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-700, 700), SpreadAngle = Vector2.new(360, 360),
	},
	Flare = {
		Texture = tex(8037777212), Color = rgb(255, 255, 255), LightEmission = 1, Brightness = 5,
		Size = K.pop(8.27, 33.74, 0, 0.21), Transparency = K.ns(0, 0, 0.63, 0, 1, 1), Squash = K.ns(0, -1, 1, -1),
		Lifetime = NumberRange.new(0.7), Speed = NumberRange.new(0), ZOffset = 20,
	},
	Streaks = {
		Texture = tex(8121601945), Color = rgb(255, 255, 255), LightEmission = 1, Brightness = 1,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.13, 2.31, 1.5), NumberSequenceKeypoint.new(1, 0) }),
		Transparency = K.window(0.5, 0.5), Lifetime = NumberRange.new(0.5, 0.75), Speed = NumberRange.new(45, 100), Drag = 12,
		Rotation = NumberRange.new(90), SpreadAngle = Vector2.new(360, 360),
	},
	InkWind = {
		Texture = tex(12318426603), Color = rgb(0, 0, 0), LightEmission = 0, Brightness = 1,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Size = K.easeOut(2, 14, 2), Transparency = K.ns(0, 1, 0.5, 0.64, 1, 1),
		Lifetime = NumberRange.new(0.5, 1.25), Speed = NumberRange.new(0.01),
		Rotation = NumberRange.new(-360, 360), RotSpeed = NumberRange.new(100, 300), SpreadAngle = Vector2.new(15, 15),
	},
	Impact = {
		Texture = tex(12761750436), Flipbook = Enum.ParticleFlipbookLayout.Grid2x2,
		Color = rgb(55, 85, 255), LightEmission = 0, Brightness = 0,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Size = K.easeOut(0, 8.1, 1.4), Transparency = K.ns(0, 0, 0.1, 0.51, 0.38, 0.83, 1, 1),
		Lifetime = NumberRange.new(0.25, 0.4), Speed = NumberRange.new(0.01),
		Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(50, 50), EmissionDirection = Enum.NormalId.Front, ZOffset = 1.35,
	},
	Charge = {
		Texture = tex(15041986621), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
		Color = rgb(255, 255, 255), LightEmission = 1, Brightness = 25,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Size = K.ns(0, 3.69, 1, 1.13), Lifetime = NumberRange.new(0.3), Speed = NumberRange.new(0),
		Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(75, 75), ZOffset = 1,
	},
}

function K.emitter(parent: Instance, spec: { [string]: any }, override: { [string]: any }?): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.LightInfluence = 0
	e.Rate = 0
	e.Enabled = false
	local merged = table.clone(spec)
	if override then for k, v in override do merged[k] = v end end
	for k, v in merged do
		if k == "Flipbook" then
			e.FlipbookLayout = v
			e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		else
			(e :: any)[k] = v
		end
	end
	e.Parent = parent
	return e
end

function K.anchor(position: Vector3, folder: Instance): (Part, Attachment)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Position = position
	local a = Instance.new("Attachment")
	a.Parent = p
	p.Parent = folder
	return p, a
end

-- emite cada emissor ({[e] = n} ou {[e] = {n, atraso}}) e destrói o holder após `life` s
function K.burst(holder: Instance, counts: { [ParticleEmitter]: any }, life: number, density: number?)
	local d = density or 1
	for e, c in counts do
		local n, delay = c, 0
		if type(c) == "table" then n, delay = c[1], c[2] end
		local amount = math.max(1, math.round(n * d))
		if delay > 0 then task.delay(delay, function() if e.Parent then e:Emit(amount) end end) else e:Emit(amount) end
	end
	Debris:AddItem(holder, life)
end

function K.scaleSize(seq: NumberSequence, factor: number): NumberSequence
	local keys = {}
	for _, k in seq.Keypoints do
		table.insert(keys, NumberSequenceKeypoint.new(k.Time, k.Value * factor, k.Envelope * factor))
	end
	return NumberSequence.new(keys)
end

return K
