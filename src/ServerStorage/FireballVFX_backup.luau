-- VFX em camadas da Bola de Fogo (somente apresentação; nenhuma lógica).
-- Projétil: núcleo incandescente + halo + corpo de chamas (cauda) + faíscas + brasas + fumaça + luz.
-- Impacto: flash, bola de fogo, onda de choque, faíscas, brasas, fumaça, esfera de calor e luz que apaga.
-- Usa as texturas HD que já vêm com o Roblox (fire/sparkles/smoke/explosion01_*), sem custo de upload.
-- Qualidade "Low" (celular): menos emissores e menos partículas.
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local FireballVFX = {}

local TEX = {
	Fire = "rbxasset://textures/particles/fire_main.dds",
	Sparks = "rbxasset://textures/particles/sparkles_main.dds",
	Smoke = "rbxasset://textures/particles/smoke_main.dds",
	Flash = "rbxasset://textures/particles/explosion01_core_main.dds",
	BlastSmoke = "rbxasset://textures/particles/explosion01_smoke_main.dds",
	Shockwave = "rbxasset://textures/particles/explosion01_shockwave_main.dds",
}

local C = Color3.fromRGB
local FIRE_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C(255, 215, 130)),
	ColorSequenceKeypoint.new(0.18, C(255, 150, 40)),
	ColorSequenceKeypoint.new(0.55, C(225, 70, 15)),
	ColorSequenceKeypoint.new(1, C(70, 20, 8)),
})
local SPARK_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C(255, 255, 220)),
	ColorSequenceKeypoint.new(0.4, C(255, 200, 70)),
	ColorSequenceKeypoint.new(1, C(255, 90, 20)),
})
local SMOKE_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, C(70, 50, 42)),
	ColorSequenceKeypoint.new(1, C(28, 26, 26)),
})

-- NumberSequence a partir de pares (tempo, valor)
local function ns(...: number)
	local args = { ... }
	local keys = {}
	for i = 1, #args, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(args[i], args[i + 1]))
	end
	return NumberSequence.new(keys)
end

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.LightInfluence = 0
	e.Rate = 0
	e.Enabled = false
	for k, v in props do (e :: any)[k] = v end
	e.Parent = parent
	return e
end

-- Projétil -------------------------------------------------------------------------------------------------------------
-- part: Part do projétil (já posicionada pelo VFXManager). size: diâmetro visual base.
function FireballVFX.Build(part: Part, size: number, quality: string)
	local low = quality ~= "High"
	local r = size / 2

	-- núcleo incandescente
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	part.Color = C(255, 205, 115)
	part.Size = Vector3.one * (size * 0.42)

	local att = Instance.new("Attachment")
	att.Name = "Center"
	att.Parent = part

	-- halo de calor (preso ao projétil)
	emitter(att, {
		Texture = TEX.Fire, Color = ColorSequence.new(C(255, 105, 25), C(200, 40, 10)),
		Size = ns(0, r * 3.4, 1, r * 2.6), Transparency = ns(0, 0.35, 0.7, 0.6, 1, 1),
		Lifetime = NumberRange.new(0.22, 0.3), Speed = NumberRange.new(0, 0), RotSpeed = NumberRange.new(-60, 60), Rotation = NumberRange.new(0, 360),
		LightEmission = 0.8, LockedToPart = true, ZOffset = 1, Rate = low and 10 or 16, Enabled = true,
	})

	-- corpo de chamas: fica para trás no mundo, formando a cauda
	emitter(att, {
		Texture = TEX.Fire, Color = FIRE_GRADIENT,
		Size = ns(0, r * 2.6, 0.35, r * 2.1, 1, 0), Transparency = ns(0, 0, 0.6, 0.3, 1, 1),
		Lifetime = NumberRange.new(0.4, 0.7), Speed = NumberRange.new(0.5, 3), SpreadAngle = Vector2.new(360, 360),
		Acceleration = Vector3.new(0, 7, 0), Drag = 2, RotSpeed = NumberRange.new(-120, 120), Rotation = NumberRange.new(0, 360),
		LightEmission = 0.65, ZOffset = 0.5, Rate = low and 40 or 85, Enabled = true,
	})

	-- faíscas: traços rápidos que caem com gravidade
	emitter(att, {
		Texture = TEX.Sparks, Color = SPARK_GRADIENT,
		Size = ns(0, r * 0.75, 1, 0), Transparency = ns(0, 0, 0.8, 0.2, 1, 1),
		Lifetime = NumberRange.new(0.45, 1.0), Speed = NumberRange.new(8, 22), SpreadAngle = Vector2.new(70, 70), EmissionDirection = Enum.NormalId.Back,
		Acceleration = Vector3.new(0, -22, 0), Drag = 1.5, Orientation = Enum.ParticleOrientation.VelocityParallel, Squash = ns(0, -1.2, 1, -0.4),
		LightEmission = 1, Rate = low and 30 or 60, Enabled = true,
	})

	-- brasas lentas que flutuam para cima
	if not low then
		emitter(att, {
			Texture = TEX.Sparks, Color = ColorSequence.new(C(255, 170, 60), C(255, 80, 20)),
			Size = ns(0, r * 0.28, 0.7, r * 0.2, 1, 0), Transparency = ns(0, 0.1, 1, 1),
			Lifetime = NumberRange.new(0.9, 1.7), Speed = NumberRange.new(1, 5), SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, 6, 0), Drag = 1, RotSpeed = NumberRange.new(-90, 90),
			LightEmission = 1, Rate = 14, Enabled = true,
		})
		-- fumaça escura que sobe e se dissipa
		emitter(att, {
			Texture = TEX.Smoke, Color = SMOKE_GRADIENT,
			Size = ns(0, r * 1.1, 1, r * 3.4), Transparency = ns(0, 0.55, 0.4, 0.75, 1, 1),
			Lifetime = NumberRange.new(0.8, 1.3), Speed = NumberRange.new(0.5, 3), SpreadAngle = Vector2.new(360, 360),
			Acceleration = Vector3.new(0, 4, 0), Drag = 1.5, RotSpeed = NumberRange.new(-40, 40), Rotation = NumberRange.new(0, 360),
			LightEmission = 0, ZOffset = -0.5, Rate = 16, Enabled = true,
		})
	end

	-- luz dinâmica que ilumina o cenário ao redor
	local light = Instance.new("PointLight")
	light.Color = C(255, 150, 60)
	light.Brightness = low and 2 or 3.5
	light.Range = math.clamp(r * 9, 14, 26)
	light.Shadows = false
	light.Parent = part
end

-- Explosão -------------------------------------------------------------------------------------------------------------
local activeBlasts = 0
local MAX_BLASTS = 6

-- position: ponto do impacto. radius: tamanho visual da explosão (studs). folder: onde colocar os efeitos.
function FireballVFX.Explode(position: Vector3, radius: number, folder: Instance, quality: string): boolean
	if activeBlasts >= MAX_BLASTS then return false end
	activeBlasts += 1

	local low = quality ~= "High"
	-- muitas explosões ao mesmo tempo: reduz a densidade
	local density = (low and 0.45 or 1) * (activeBlasts > 3 and 0.6 or 1)
	local r = math.max(radius, 4) / 2

	local anchor = Instance.new("Part")
	anchor.Name = "FireballBlast"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	local att = Instance.new("Attachment")
	att.Parent = anchor

	-- 1) flash branco-amarelo (muito rápido)
	local flash = emitter(att, {
		Texture = TEX.Flash, Color = ColorSequence.new(C(255, 235, 180), C(255, 150, 60)),
		Size = ns(0, r * 1.3, 1, r * 2.8), Transparency = ns(0, 0.2, 0.5, 0.55, 1, 1),
		Lifetime = NumberRange.new(0.16, 0.24), Speed = NumberRange.new(0, 0), Rotation = NumberRange.new(0, 360),
		LightEmission = 1, ZOffset = 2,
	})
	-- 2) bola de fogo principal
	local fire = emitter(att, {
		Texture = TEX.Fire, Color = FIRE_GRADIENT,
		Size = ns(0, r * 0.8, 0.3, r * 1.7, 1, r * 0.9), Transparency = ns(0, 0.25, 0.6, 0.5, 1, 1),
		Lifetime = NumberRange.new(0.45, 0.8), Speed = NumberRange.new(r * 1.2, r * 3.4), SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 8, 0), Drag = 4.5, RotSpeed = NumberRange.new(-140, 140), Rotation = NumberRange.new(0, 360),
		LightEmission = 1, ZOffset = 1,
	})
	-- 3) onda de choque em anél
	local ring = emitter(att, {
		Texture = TEX.Shockwave, Color = ColorSequence.new(C(255, 210, 140), C(255, 120, 40)),
		Size = ns(0, r * 0.6, 1, r * 7), Transparency = ns(0, 0.15, 0.55, 0.45, 1, 1),
		Lifetime = NumberRange.new(0.35, 0.45), Speed = NumberRange.new(0, 0),
		LightEmission = 1, ZOffset = 0,
	})
	-- 4) faíscas rápidas (traços)
	local sparks = emitter(att, {
		Texture = TEX.Sparks, Color = SPARK_GRADIENT,
		Size = ns(0, r * 0.55, 1, 0), Transparency = ns(0, 0, 0.75, 0.15, 1, 1),
		Lifetime = NumberRange.new(0.5, 1.2), Speed = NumberRange.new(r * 4, r * 10), SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -45, 0), Drag = 1.2, Orientation = Enum.ParticleOrientation.VelocityParallel, Squash = ns(0, -1.8, 1, -0.5),
		LightEmission = 1,
	})
	-- 5) brasas lentas
	local embers = emitter(att, {
		Texture = TEX.Sparks, Color = ColorSequence.new(C(255, 180, 70), C(255, 70, 20)),
		Size = ns(0, r * 0.32, 0.7, r * 0.22, 1, 0), Transparency = ns(0, 0, 0.7, 0.3, 1, 1),
		Lifetime = NumberRange.new(1.2, 2.2), Speed = NumberRange.new(r * 0.8, r * 3), SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 7, 0), Drag = 2.5, RotSpeed = NumberRange.new(-90, 90),
		LightEmission = 1,
	})
	-- 6) fumaça
	local smoke
	if not low then
		smoke = emitter(att, {
			Texture = TEX.BlastSmoke, Color = SMOKE_GRADIENT,
			Size = ns(0, r * 1.4, 1, r * 4.2), Transparency = ns(0, 0.35, 0.3, 0.55, 1, 1),
			Lifetime = NumberRange.new(1.1, 1.8), Speed = NumberRange.new(r * 0.5, r * 2.2), SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, 5, 0), Drag = 3, RotSpeed = NumberRange.new(-45, 45), Rotation = NumberRange.new(0, 360),
			LightEmission = 0, ZOffset = -1,
		})
	end

	-- 7) esferas de calor (núcleo branco + casca laranja)
	local function sphere(color: Color3, from: number, to: number, life: number, transparency: number)
		local s = Instance.new("Part")
		s.Shape = Enum.PartType.Ball
		s.Material = Enum.Material.Neon
		s.Anchored = true
		s.CanCollide = false
		s.CanQuery = false
		s.CanTouch = false
		s.CastShadow = false
		s.Color = color
		s.Transparency = transparency
		s.Size = Vector3.one * from
		s.Position = position
		s.Parent = folder
		TweenService:Create(s, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * to, Transparency = 1 }):Play()
		Debris:AddItem(s, life + 0.1)
	end
	sphere(C(255, 235, 180), r * 0.4, r * 1.7, 0.16, 0.25)

	-- 8) luz que apaga rapidamente
	local light = Instance.new("PointLight")
	light.Color = C(255, 160, 70)
	light.Brightness = 6
	light.Range = math.clamp(r * 8, 16, 40)
	light.Shadows = false
	light.Parent = anchor
	TweenService:Create(light, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()

	anchor.Parent = folder

	flash:Emit(math.max(1, math.round(2 * density)))
	fire:Emit(math.round(16 * density))
	ring:Emit(1)
	sparks:Emit(math.round(46 * density))
	embers:Emit(math.round(16 * density))
	if smoke then smoke:Emit(math.round(9 * density)) end

	Debris:AddItem(anchor, 2.6)
	task.delay(0.9, function() activeBlasts -= 1 end)
	return true
end

return FireballVFX
