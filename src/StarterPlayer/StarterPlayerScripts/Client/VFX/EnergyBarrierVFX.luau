-- Barreira Energética no estilo do pack (skill roblox-vfx-style): bolha pulsante presa ao personagem,
-- campo de força em flipbook, camada escura, faíscas subindo; ao quebrar, onda + estilhaços.
-- Apenas apresentação: o servidor decide absorção e duração.
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local K = require(script.Parent.VFXKit)

local EnergyBarrierVFX = {}

local GREEN = Color3.fromRGB(90, 230, 130)
local function green(): ColorSequence return ColorSequence.new(GREEN) end

local BODY_SIZE = 9 -- diâmetro da bolha em studs
local MAX_ACTIVE = 8
local active = {} -- [Model] = { att, list, light }
local activeCount = 0

local BUBBLE = {
	Texture = K.tex(17086063752), Color = green(), LightEmission = 1, Brightness = 5,
	Size = K.ns(0, BODY_SIZE * 0.92, 0.5, BODY_SIZE, 1, BODY_SIZE * 0.92),
	Transparency = K.ns(0, 1, 0.19, 0.25, 0.7, 0.25, 1, 1),
	Lifetime = NumberRange.new(1), Speed = NumberRange.new(0), LockedToPart = true, ZOffset = 1,
}
local FIELD = {
	Texture = K.tex(11973936966), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = green(), LightEmission = 1, Brightness = 6,
	Size = K.ns(0, BODY_SIZE, 1, BODY_SIZE * 1.05), Transparency = K.ns(0, 1, 0.2, 0.35, 0.8, 0.35, 1, 1),
	Lifetime = NumberRange.new(1.2), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360),
	LockedToPart = true, ZOffset = 2,
}
local RISING = {
	Texture = K.tex(8068783649), Color = green(), LightEmission = 1, Brightness = 500,
	Orientation = Enum.ParticleOrientation.VelocityParallel,
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.5, 0.3), NumberSequenceKeypoint.new(1, 0) }),
	Lifetime = NumberRange.new(0.8, 1.5), Speed = NumberRange.new(1, 4), Acceleration = Vector3.new(0, 6, 0), Drag = 1,
	Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-700, 700), SpreadAngle = Vector2.new(360, 360),
}

local function light(parent: Instance, brightness: number, range: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = GREEN
	l.Brightness, l.Range = brightness, range
	l.Parent = parent
	return l
end

local function stop(model: Model, fast: boolean?)
	local s = active[model]
	if not s then return end
	active[model] = nil
	activeCount -= 1
	for _, e in s.list do e.Enabled = false end
	if fast then for _, e in s.list do e:Clear() end end
	TweenService:Create(s.light, TweenInfo.new(0.3), { Brightness = 0 }):Play()
	Debris:AddItem(s.att, 1.5)
	Debris:AddItem(s.light, 0.4)
end

-- estouro de energia (ativação, fim natural e quebra)
local function ring(position: Vector3, folder: Instance, quality: string, scale: number, broken: boolean)
	local low = quality ~= "High"
	local holder, att = K.anchor(position, folder)
	local f = scale / 10
	local counts = {}
	counts[K.emitter(att, { Texture = K.tex(17086390547), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
		Color = green(), LightEmission = 1, Brightness = 8,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Size = K.easeOut(0, 14 * f, 1.5 * f), Transparency = K.ns(0, 0, 0.5, 0.2, 1, 1),
		Lifetime = NumberRange.new(0.5), Speed = NumberRange.new(0.01), Rotation = NumberRange.new(-360, 360),
		EmissionDirection = Enum.NormalId.Top, ZOffset = 1 })] = 1
	counts[K.emitter(att, K.preset.InkWind, { Size = K.easeOut(1, 12 * f, 1), EmissionDirection = Enum.NormalId.Top })] = 1
	counts[K.emitter(att, K.preset.Flare, { Color = K.rgb(190, 255, 215), Size = K.pop(2 * f, 12 * f, 0, 0.21), Lifetime = NumberRange.new(0.4) })] = 1
	if broken then
		counts[K.emitter(att, { Texture = K.tex(12239789629), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
			Color = green(), LightEmission = 1, Brightness = 6,
			Size = K.pop(BODY_SIZE, BODY_SIZE * 1.5, BODY_SIZE * 1.7, 0.3), Transparency = K.tailFade(0.4),
			Lifetime = NumberRange.new(0.5), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), ZOffset = 3 })] = 2
		counts[K.emitter(att, { Texture = K.tex(17086409913), Color = green(), LightEmission = 1, Brightness = 20,
			Size = K.ns(0, 0, 0.2, 1.2, 1, 0), Lifetime = NumberRange.new(0.5, 0.9),
			Speed = NumberRange.new(18, 40), Drag = 4, SpreadAngle = Vector2.new(360, 360) })] = low and 10 or 22
		counts[K.emitter(att, K.preset.Streaks, { Color = K.rgb(170, 255, 205), Speed = NumberRange.new(30, 70) })] = low and 5 or 10
	end
	counts[K.emitter(att, RISING, { Speed = NumberRange.new(10, 25), Acceleration = Vector3.zero, Drag = 3 })] = low and 8 or 18
	local l = light(holder, broken and 6 or 4, 18)
	TweenService:Create(l, TweenInfo.new(0.4), { Brightness = 0 }):Play()
	K.burst(holder, counts, 1.5, 1)
end

function EnergyBarrierVFX.Start(data: any, folder: Instance, quality: string)
	local model = data.Model
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not root then return end
	if active[model] then stop(model, true) end
	if activeCount >= MAX_ACTIVE then return end
	local low = quality ~= "High"

	activeCount += 1
	local att = Instance.new("Attachment")
	att.Name = "EnergyBarrierFX"
	att.Parent = root

	local list = {
		K.emitter(att, BUBBLE, { Rate = 1.5 }),
		-- cópia escura da bolha: dá volume atrás da luz
		K.emitter(att, BUBBLE, { Rate = 1.5, Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1, ZOffset = 0.95 }),
		K.emitter(att, RISING, { Rate = low and 8 or 18, Speed = NumberRange.new(1, 4) }),
	}
	if not low then table.insert(list, K.emitter(att, FIELD, { Rate = 1.2 })) end
	for _, e in list do e.Enabled = true end
	local pl = light(root, 2.5, 14)

	local duration = data.Duration or 4
	local s = { att = att, list = list, light = pl }
	active[model] = s
	-- pulso de ativação e fim natural (se a barreira ainda for a mesma)
	ring(root.Position - Vector3.new(0, 2.5, 0), folder, quality, 8, false)
	task.delay(duration, function()
		if active[model] == s then
			stop(model)
			if root.Parent then ring(root.Position - Vector3.new(0, 2.5, 0), folder, quality, 6, false) end
		end
	end)
end

function EnergyBarrierVFX.Break(data: any, folder: Instance, quality: string)
	local model = data.Model
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not root then return end
	stop(model, true)
	ring(root.Position, folder, quality, 10, true)
end

return EnergyBarrierVFX
