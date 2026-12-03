-- Dash Elétrico no estilo do pack (skill roblox-vfx-style): raio animado + rastro de linhas de velocidade,
-- camada escura de contraste, anel de partida e explosão de faíscas na chegada. Apenas apresentação.
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local K = require(script.Parent.VFXKit)

local ElectricDashVFX = {}

local MAX_ACTIVE = 4
local active = 0

local BOLT = {
	Texture = K.tex(16664675233), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(60, 150, 255), LightEmission = 1, Brightness = 5,
	Size = K.pop(2, 7, 4, 0.3), Transparency = K.window(0.15, 0.3),
	Lifetime = NumberRange.new(0.3, 0.45), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360),
	SpreadAngle = Vector2.new(360, 360), ZOffset = 1,
}
local SPARKS = {
	Texture = K.tex(16676262776), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(150, 210, 255), LightEmission = 1, Brightness = 8,
	Size = K.ns(0, 2.2, 1, 1.4), Squash = K.ns(0, -0.2, 1, -0.2), Transparency = K.window(0.25, 0.75),
	Lifetime = NumberRange.new(0.25, 0.4), Speed = NumberRange.new(6, 18), Drag = 4,
	Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(360, 360), ZOffset = 2,
}
local SPEED_LINES = {
	Texture = K.tex(9986395843), Color = K.rgb(190, 225, 255), LightEmission = 0.3, Brightness = 7,
	Orientation = Enum.ParticleOrientation.VelocityParallel,
	Size = K.ns(0, 0.5, 1, 0.5), Squash = K.ns(0, 0.13, 1, 4), Transparency = K.window(0.15, 0.6),
	Lifetime = NumberRange.new(0.1, 0.25), Speed = NumberRange.new(30, 90), Drag = 2,
	SpreadAngle = Vector2.new(14, 14), EmissionDirection = Enum.NormalId.Back, ZOffset = 0,
}
local TRAIL_SPECKS = {
	Texture = K.tex(8068783649), Color = K.rgb(120, 190, 255), LightEmission = 1, Brightness = 500,
	Orientation = Enum.ParticleOrientation.VelocityParallel,
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.4, 0.6, 0.4), NumberSequenceKeypoint.new(1, 0) }),
	Lifetime = NumberRange.new(0.3, 0.7), Speed = NumberRange.new(10, 30), Drag = 3,
	Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-700, 700), SpreadAngle = Vector2.new(40, 40),
	EmissionDirection = Enum.NormalId.Back,
}

local function facing(position: Vector3, dir: Vector3): CFrame
	return CFrame.lookAt(position, position + dir, math.abs(dir.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis)
end

local function light(parent: Instance, brightness: number, range: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(110, 180, 255)
	l.Brightness, l.Range = brightness, range
	l.Parent = parent
	return l
end

-- explosão curta de faíscas/ondas num ponto, orientada pela direção do dash
local function burstAt(position: Vector3, dir: Vector3, scale: number, folder: Instance, quality: string, big: boolean)
	local low = quality ~= "High"
	local d = low and 0.5 or 1
	local holder, att = K.anchor(position, folder)
	att.WorldCFrame = facing(position, dir)
	local f = scale / 10

	local counts = {}
	counts[K.emitter(att, K.preset.InkWind, { Size = K.easeOut(1, 9 * scale / 8, 1), Speed = NumberRange.new(0.01),
		EmissionDirection = Enum.NormalId.Front })] = 1
	counts[K.emitter(att, K.preset.Ring, { Color = K.rgb(60, 150, 255), LightEmission = 1, Brightness = 12,
		Size = K.ns(0, 0, 1, 10 * f), Lifetime = NumberRange.new(0.45), EmissionDirection = Enum.NormalId.Front })] = 1
	counts[K.emitter(att, K.preset.Impact, { Size = K.easeOut(0, 8.1 * f, 1.4 * f), Color = K.rgb(80, 150, 255),
		Brightness = 6, LightEmission = 1, EmissionDirection = Enum.NormalId.Front })] = 1
	counts[K.emitter(att, BOLT, { Size = K.pop(2 * f, 9 * f, 5 * f, 0.3), EmissionDirection = Enum.NormalId.Front })] = big and 5 or 3
	counts[K.emitter(att, BOLT, { Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1, ZOffset = 0.95,
		Size = K.pop(2 * f, 9 * f, 5 * f, 0.3) })] = 2
	counts[K.emitter(att, SPARKS, { Speed = NumberRange.new(14 * f, 40 * f) })] = big and 14 or 8
	counts[K.emitter(att, K.preset.Streaks, { Color = K.rgb(170, 215, 255), Speed = NumberRange.new(30, 70) })] = big and 12 or 7
	counts[K.emitter(att, K.preset.HotSpecks, { Color = K.rgb(120, 190, 255), Speed = NumberRange.new(20, 45) })] = big and 25 or 14
	counts[K.emitter(att, K.preset.Flare, { Color = K.rgb(200, 230, 255), Size = K.pop(3 * f, 13 * f, 0, 0.21), Lifetime = NumberRange.new(0.4) })] = 1

	local l = light(holder, 6, math.clamp(scale * 2.5, 10, 22))
	TweenService:Create(l, TweenInfo.new(0.35), { Brightness = 0 }):Play()
	K.burst(holder, counts, low and 1.6 or 2.2, d)
end

function ElectricDashVFX.Dash(data: any, folder: Instance, quality: string)
	local model = data.Model
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not root or active >= MAX_ACTIVE then return end
	local dir = data.Direction
	if typeof(dir) ~= "Vector3" or dir.Magnitude < 0.01 then dir = root.CFrame.LookVector end
	dir = dir.Unit
	local duration = math.max(data.Duration or 0.2, 0.1)
	local low = quality ~= "High"

	-- partida: onda e faíscas atrás do personagem
	burstAt(root.Position, dir, 6, folder, quality, false)

	-- durante o dash: suporte fixo no mundo que só acompanha a POSIÇÃO do personagem. Antes o Attachment ficava no
	-- root e girava junto com o boneco, então o rastro saía torto quando o dash ia para o lado ou para trás.
	active += 1
	local holder, att = K.anchor(root.Position, folder)
	holder.Name = "ElectricDashFX"
	holder.CFrame = facing(root.Position, dir) -- o Attachment fica sem rotação local; quem gira é o suporte
	local follow = RunService.RenderStepped:Connect(function()
		if root.Parent then holder.CFrame = facing(root.Position, dir) end
	end)

	local list = {
		K.emitter(att, BOLT, { Rate = low and 35 or 70, Size = K.pop(2, 6.5, 3, 0.3) }),
		K.emitter(att, BOLT, { Rate = low and 18 or 35, Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1,
			ZOffset = 0.95, Size = K.pop(2, 6.5, 3, 0.3) }),
		K.emitter(att, SPARKS, { Rate = low and 40 or 90 }),
		K.emitter(att, SPEED_LINES, { Rate = low and 60 or 140 }),
		K.emitter(att, TRAIL_SPECKS, { Rate = low and 40 or 90 }),
	}
	for _, e in list do e.Enabled = true end
	local pl = light(holder, 4, 16)

	task.delay(duration, function()
		for _, e in list do e.Enabled = false end
		TweenService:Create(pl, TweenInfo.new(0.3), { Brightness = 0 }):Play()
		active -= 1
		task.delay(0.4, function() follow:Disconnect() end)
		Debris:AddItem(holder, 1)
		-- chegada: estouro de energia onde o dash terminou
		if root.Parent then burstAt(root.Position, dir, 8, folder, quality, true) end
	end)
end

-- reaproveitado pelo Punho Elétrico (mesmo efeito, em escala de mão)
ElectricDashVFX.Presets = { BOLT = BOLT, SPARKS = SPARKS, SPEED_LINES = SPEED_LINES, TRAIL_SPECKS = TRAIL_SPECKS }
ElectricDashVFX.Burst = burstAt -- (position, dir, scale, folder, quality, big)

return ElectricDashVFX
