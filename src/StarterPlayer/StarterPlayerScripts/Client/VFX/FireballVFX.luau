-- VFX da Bola de Fogo no estilo do pack (skill roblox-vfx-style, receitas 1 e 2). Só apresentação.
-- Projétil: cinza escura + fogo flipbook 4x4 (cauda por aceleração oposta ao voo) + faíscas puxadas
--           para o núcleo + faíscas incandescentes caindo + anel pulsante + luz.
-- Impacto:  fumaça escura, vento preto, 3 variantes de fogo de explosão, anel no chão, faíscas HDR,
--           riscos, flare e luz que apaga.
local TweenService = game:GetService("TweenService")
local K = require(script.Parent.VFXKit)
local P = K.preset

local FireballVFX = {}

-- Projétil --------------------------------------------------------------------------------------------------
-- part: Part do projétil (o VFXManager só atualiza Position). size: diâmetro visual. dir: direção do voo.
function FireballVFX.Build(part: Part, size: number, quality: string, dir: Vector3?)
	local low = quality ~= "High"
	local f = size / 3.4 -- os presets do pack foram feitos para uma bola de ~3.4 studs
	local d = (dir and dir.Magnitude > 0.01) and dir.Unit or Vector3.zAxis
	local back = -d * (160 * f)

	-- núcleo pequeno e invisível ao longe; o visual vem das partículas
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(255, 120, 40)
	part.Transparency = 0.2
	part.Size = Vector3.one * (size * 0.3)
	part.CFrame = CFrame.new(part.Position) -- sem rotação: espaço local = mundo

	local att = Instance.new("Attachment")
	att.Name = "Center"
	-- orienta os emissores pela direção do voo (Front = para onde a bola vai). Antes ficava fixo no mundo e
	-- as faíscas/chamas saíam tortas em algumas direções. Tiro vertical usa outro vetor "para cima".
	att.CFrame = CFrame.lookAt(Vector3.zero, d, math.abs(d.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis)
	att.Parent = part

	local ash = K.emitter(att, P.FireAsh, { LockedToPart = true, Acceleration = back, Size = K.scaleSize(P.FireAsh.Size, f) })
	local fire = K.emitter(att, P.FireBody, { LockedToPart = true, Acceleration = back, Size = K.scaleSize(P.FireBody.Size, f) })
	local specsIn = K.emitter(att, P.FireSpecsIn, { LockedToPart = true, Size = K.scaleSize(P.FireSpecsIn.Size, f) })
	-- faíscas incandescentes que ficam para trás e caem (pedido: "emitindo faíscas")
	local sparks = K.emitter(att, P.HotSpecks, {
		Speed = NumberRange.new(6, 14), Lifetime = NumberRange.new(0.4, 0.9), Acceleration = Vector3.new(0, -25, 0),
		Size = K.scaleSize(P.HotSpecks.Size, f), Brightness = 60,
	})
	ash.Rate = low and 60 or 150
	fire.Rate = low and 60 or 150
	specsIn.Rate = low and 40 or 125
	sparks.Rate = low and 10 or 28
	for _, e in { ash, fire, specsIn, sparks } do e.Enabled = true end

	if not low then
		local ring = K.emitter(att, P.Ring, { Speed = NumberRange.new(-3), LockedToPart = true, Size = K.scaleSize(P.Ring.Size, f * 0.6) })
		ring.Rate = 2
		ring.Enabled = true
	end

	local light = Instance.new("PointLight")
	light.Color = K.palette.FireCore
	light.Brightness = low and 2 or 3
	light.Range = math.clamp(size * 5, 12, 22)
	light.Shadows = false
	light.Parent = part
end

-- Explosão --------------------------------------------------------------------------------------------------
local activeBlasts = 0
local MAX_BLASTS = 6
local FIRE_VARIANTS = { 11395089850, 11395090403, 11395118687 }

function FireballVFX.Explode(position: Vector3, radius: number, folder: Instance, quality: string): boolean
	if activeBlasts >= MAX_BLASTS then return false end
	activeBlasts += 1
	task.delay(1, function() activeBlasts -= 1 end)

	local low = quality ~= "High"
	local density = (low and 0.45 or 1) * (activeBlasts > 3 and 0.6 or 1)
	local r = math.max(radius, 6)

	local holder, att = K.anchor(position, folder)
	local counts = {}

	if not low then
		counts[K.emitter(att, P.DarkSmoke, { Size = K.scaleSize(P.DarkSmoke.Size, r / 14) })] = 4
	end
	counts[K.emitter(att, P.InkWind, { Size = K.easeOut(2, r * 1.4, 2) })] = 1
	for _, id in FIRE_VARIANTS do
		counts[K.emitter(att, P.BlastFire, { Texture = K.tex(id), Size = K.scaleSize(P.BlastFire.Size, r / 14) })] = 3
	end
	counts[K.emitter(att, P.Ring, { Size = K.ns(0, 0, 1, r * 2), Lifetime = NumberRange.new(0.6), EmissionDirection = Enum.NormalId.Top })] = 1
	counts[K.emitter(att, P.HotSpecks)] = 30
	counts[K.emitter(att, P.Streaks, { Color = ColorSequence.new(K.palette.FireSoft) })] = 12
	counts[K.emitter(att, P.Flare, { Color = K.rgb(255, 180, 120), Size = K.scaleSize(P.Flare.Size, r / 14) })] = 1

	local light = Instance.new("PointLight")
	light.Color = K.palette.FireCore
	light.Brightness = 6
	light.Range = math.clamp(r * 3, 16, 40)
	light.Shadows = false
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()

	K.burst(holder, counts, low and 2.5 or 4.2, density)
	return true
end

return FireballVFX
