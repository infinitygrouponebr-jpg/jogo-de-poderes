-- Visual do poder Troca (só apresentação; o servidor decide tudo). Estilo do pack (skill roblox-vfx-style).
--   Build(part, size, quality, dir) : o disparo de marca: núcleo turquesa com borda escura, vórtice girando nos dois sentidos,
--                                     faíscas sugadas para o centro, anel de dobra pulsando para trás, rastro e luz
--   Impact(pos, size, folder, q)    : onde o disparo some: anel turquesa + vento preto + faíscas (pequeno)
--   Mark(d)    : marca girando sobre o alvo (jogador ou objeto), vista por todos. d.Second = 2ª marca (a troca já vai acontecer)
--   MarkEnd(d) : tira as marcas daquele conjurador
--   Charge(d)  : aviso de ativação nos dois alvos (d.A, d.B) por d.Delay s: marcas girando rápido e piscando + partículas
--   Done(d)    : clarão turquesa nos dois pontos + faixa ligando os dois (com camada escura de contraste, estilo do pack)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RS = game:GetService("ReplicatedStorage")
local Icons = require(RS.Shared.Config.Icons)
local K = require(script.Parent.VFXKit)

local SwapVFX = {}

local TEAL = Color3.fromRGB(32, 224, 208)
type Mark = { Gui: BillboardGui, Img: ImageLabel, Target: Instance, Conn: RBXScriptConnection?, Fast: boolean, Extra: Instance? }
local marks: { [Instance]: { Mark } } = {} -- [modelo do conjurador] = marcas dele

local function adorneeOf(target: Instance): BasePart?
	if target:IsA("BasePart") then return target end
	if target:IsA("Model") then
		return (target:FindFirstChild("Head") or target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart) :: BasePart?
	end
	return nil
end

local function dropMark(m: Mark)
	if m.Conn then m.Conn:Disconnect() end
	if m.Extra then m.Extra:Destroy() end
	if m.Gui.Parent then
		TweenService:Create(m.Img, TweenInfo.new(0.15), { ImageTransparency = 1, Size = UDim2.fromScale(1.6, 1.6) }):Play()
		Debris:AddItem(m.Gui, 0.2)
	end
end

local function clearCaster(caster: Instance)
	local list = marks[caster]
	if not list then return end
	marks[caster] = nil
	for _, m in list do dropMark(m) end
end

local function findMark(caster: Instance, target: Instance): Mark?
	for _, m in marks[caster] or {} do
		if m.Target == target then return m end
	end
	return nil
end

-- cria a marca girando sobre `target`; dura `duration` s (pisca no último segundo)
local function addMark(caster: Instance, target: Instance, duration: number, folder: Instance): Mark?
	local adornee = adorneeOf(target)
	if not adornee then return nil end
	local isObject = target:IsA("BasePart")
	local size = isObject and math.clamp(math.max(target.Size.X, target.Size.Z) * 0.9, 3, 9) or 3.2
	local gui = Instance.new("BillboardGui")
	gui.Name = "SwapMark"
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromScale(size, size)
	gui.StudsOffsetWorldSpace = isObject and Vector3.new(0, target.Size.Y * 0.5 + 1.5, 0) or Vector3.new(0, 2.4, 0)
	gui.MaxDistance = 220
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(0.2, 0.2)
	img.Image = Icons.Get("SwapMark")
	img.ImageTransparency = 0.1
	img.Parent = gui
	gui.Parent = folder
	TweenService:Create(img, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1, 1) }):Play()

	local m: Mark = { Gui = gui, Img = img, Target = target, Conn = nil, Fast = false, Extra = nil }
	local t0 = os.clock()
	local rot = 0
	local last = os.clock()
	m.Conn = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local t = now - t0
		rot = (rot + (now - last) * (m.Fast and 540 or 120)) % 360
		last = now
		img.Rotation = rot
		local left = duration - t
		local blink = m.Fast or left < 1
		img.ImageTransparency = if blink then 0.1 + 0.5 * (0.5 + 0.5 * math.sin(t * (m.Fast and 40 or 25))) else 0.1
		if left <= 0 or not adornee.Parent then
			local list = marks[caster]
			if list then
				local i = table.find(list, m)
				if i then table.remove(list, i) end
			end
			dropMark(m)
		end
	end)
	marks[caster] = marks[caster] or {}
	table.insert(marks[caster], m)
	return m
end

function SwapVFX.Mark(d, folder: Instance)
	local caster, target = d.Caster, d.Target
	if typeof(caster) ~= "Instance" or typeof(target) ~= "Instance" then return end
	if not d.Second then clearCaster(caster) end
	addMark(caster, target, tonumber(d.Duration) or 6, folder)
end

function SwapVFX.MarkEnd(d)
	if typeof(d.Caster) == "Instance" then clearCaster(d.Caster) end
end

-- aviso de ativação: as duas marcas giram rápido e piscam; partículas sobem em volta de cada alvo
function SwapVFX.Charge(d, folder: Instance, quality: string)
	local caster = d.Caster
	if typeof(caster) ~= "Instance" then return end
	local delay = tonumber(d.Delay) or 1
	for _, target in { d.A, d.B } do
		if typeof(target) == "Instance" then
			local m = findMark(caster, target) or addMark(caster, target, delay + 0.2, folder)
			if m then
				m.Fast = true
				local adornee = adorneeOf(target)
				if adornee and quality ~= "Low" then
					local att = Instance.new("Attachment")
					att.Parent = adornee
					local e = K.emitter(att, K.preset.Charge, { Color = K.rgb(32, 224, 208), Brightness = 8, Size = K.ns(0, 2.5, 1, 0.5),
						Lifetime = NumberRange.new(0.35), Rate = 14, LockedToPart = true })
					e.Enabled = true
					m.Extra = att
					Debris:AddItem(att, delay + 0.3)
				end
			end
		end
	end
end

-- alvo da 1ª marca do jogador local (ou nil)
function SwapVFX.LocalMark(): Instance?
	local char = Players.LocalPlayer.Character
	local list = char and marks[char]
	return list and list[1] and list[1].Target or nil
end

-- ícone do botão do poder: sem marca = disparar; com marca = o próximo disparo troca os dois (e agachar troca você)
function SwapVFX.ButtonIconKey(): string
	local char = Players.LocalPlayer.Character
	if char and char:GetAttribute("SwapMarks") == 1 then return "PowerSwapPair" end
	return "PowerSwap"
end

local function flash(position: Vector3, folder: Instance, quality: string)
	local holder, att = K.anchor(position, folder)
	local dens = quality == "Low" and 0.5 or 1
	local ink = K.emitter(att, K.preset.InkWind, { Size = K.easeOut(1, 9, 1), ZOffset = 0.4 })
	local ring = K.emitter(att, K.preset.Ring, { Color = K.rgb(32, 224, 208), Size = K.easeOut(0, 9, 0.5), Lifetime = NumberRange.new(0.45) })
	local ring2 = K.emitter(att, K.preset.Ring, { Color = K.rgb(0, 0, 0), LightEmission = 0, Size = K.easeOut(0, 8, 0.5), Lifetime = NumberRange.new(0.45), ZOffset = 0.95 })
	local core = K.emitter(att, K.preset.Charge, { Color = K.rgb(150, 255, 245), Size = K.ns(0, 6, 1, 1), Lifetime = NumberRange.new(0.25) })
	local streaks = K.emitter(att, K.preset.Streaks, { Color = K.rgb(32, 224, 208), Brightness = 4, Speed = NumberRange.new(30, 60) })
	ring.EmissionDirection = Enum.NormalId.Top
	ring2.EmissionDirection = Enum.NormalId.Top
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = TEAL, 16, 4
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.4), { Brightness = 0 }):Play()
	K.burst(holder, { [ink] = 3, [ring] = 1, [ring2] = 1, [core] = 2, [streaks] = 10 }, 1.6, dens)
end

-- Distorção de espaço (sutil) onde algo acabou de chegar: uma bolha de vidro (o Glass do Roblox refrata o que está atrás)
-- que se expande e some, com uma casca de ForceField turquesa bem fraca por cima. O tamanho segue o do alvo.
local activeWarps = 0
local function warp(position: Vector3, target: Instance?, folder: Instance, quality: string)
	if activeWarps >= 6 then return end
	activeWarps += 1
	task.delay(0.8, function() activeWarps -= 1 end)
	local extent = 4
	local adornee = typeof(target) == "Instance" and adorneeOf(target) or nil
	if adornee and target:IsA("BasePart") then
		extent = math.clamp(target.Size.Magnitude, 3, 14)
	elseif adornee then
		extent = 5
	end
	-- o ponto vem do servidor (posição de destino): a posição replicada do corpo pode chegar um instante depois do evento
	local center = position
	local function shell(material: Enum.Material, color: Color3, from: number, to: number, t0: number, life: number)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Ball
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = color
		p.Size = Vector3.one * extent * from
		p.Position = center
		p.Transparency = t0
		p.Parent = folder
		-- o material só depois de entrar no mundo: na partida o ZoneVisuals troca por plástico todo vidro que ENTRA no Workspace
		-- (a parede de gás); esta bolha dura 0,6 s e precisa ser vidro de verdade para refratar o que está atrás
		p.Material = material
		TweenService:Create(p, TweenInfo.new(life, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Size = Vector3.one * extent * to, Transparency = 1,
		}):Play()
		Debris:AddItem(p, life + 0.05)
	end
	shell(Enum.Material.Glass, Color3.fromRGB(210, 255, 250), 0.6, 1.5, 0.55, 0.6)
	if quality ~= "Low" then
		shell(Enum.Material.ForceField, TEAL, 0.9, 1.25, 0.2, 0.45)
		-- poucas linhas de luz finas sendo "puxadas" de volta para o ponto (o espaço fechando)
		local holder, att = K.anchor(center, folder)
		local lines = K.emitter(att, K.preset.Streaks, {
			Color = K.rgb(150, 255, 245), Brightness = 3, Speed = NumberRange.new(-18, -10), Drag = 0,
			Lifetime = NumberRange.new(0.25, 0.35), Transparency = K.window(0.3, 0.4, 0.4),
		})
		K.burst(holder, { [lines] = 8 }, 0.6)
	end
end

-- Disparo de marca ------------------------------------------------------------------------------------------------------------
local VORTEX = 6700005265 -- "vortex" (biblioteca de decals do pack)
local TRAIL = 9035707329 -- fita de rastro do pack

function SwapVFX.Build(part: Part, size: number, quality: string, dir: Vector3?)
	local low = quality ~= "High"
	local f = size / 2.6
	local d = (dir and dir.Magnitude > 0.01) and dir.Unit or Vector3.zAxis
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(190, 255, 248)
	part.Transparency = 0.05
	part.Size = Vector3.one * (size * 0.32)
	part.CFrame = CFrame.new(part.Position)

	local att = Instance.new("Attachment")
	att.Name = "Center"
	att.CFrame = CFrame.lookAt(Vector3.zero, d, math.abs(d.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis)
	att.Parent = part
	local back = -d * (60 * f)

	-- camada escura (contraste) por baixo do brilho: o "buraco" no espaço
	local voidDark = K.emitter(att, K.preset.Charge, {
		Texture = K.tex(15041986460), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1,
		Orientation = Enum.ParticleOrientation.FacingCamera, Size = K.ns(0, 2.9 * f, 1, 1.6 * f),
		Lifetime = NumberRange.new(0.22), LockedToPart = true, ZOffset = 0.45,
	})
	local glow = K.emitter(att, K.preset.Charge, {
		Texture = K.tex(15041986460), Color = K.rgb(32, 224, 208), Brightness = 18,
		Orientation = Enum.ParticleOrientation.FacingCamera, Size = K.ns(0, 2.5 * f, 1, 1.2 * f),
		Lifetime = NumberRange.new(0.22), LockedToPart = true, ZOffset = 0.5,
	})
	-- vórtice: turquesa girando num sentido, preto um pouco maior girando no outro
	local swirl = K.emitter(att, {
		Texture = K.tex(VORTEX), Color = K.rgb(32, 224, 208), LightEmission = 1, Brightness = 4,
		Size = K.pop(1.2 * f, 3.4 * f, 2.6 * f, 0.3), Transparency = K.window(0.25, 0.35, 0.15),
		Lifetime = NumberRange.new(0.3), Speed = NumberRange.new(0), Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(420, 560), LockedToPart = true, ZOffset = 0.6,
	})
	local swirlDark = K.emitter(att, {
		Texture = K.tex(VORTEX), Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1,
		Size = K.pop(1.5 * f, 4 * f, 3 * f, 0.3), Transparency = K.window(0.25, 0.35, 0.35),
		Lifetime = NumberRange.new(0.3), Speed = NumberRange.new(0), Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-560, -420), LockedToPart = true, ZOffset = 0.4,
	})
	-- faíscas sugadas para o núcleo
	local suck = K.emitter(att, K.preset.FireSpecsIn, {
		Color = K.rgb(150, 255, 245), LightEmission = 1, Brightness = 8, Size = K.scaleSize(K.preset.FireSpecsIn.Size, f * 0.55),
		SpreadAngle = Vector2.new(180, 180), Speed = NumberRange.new(-14), Lifetime = NumberRange.new(0.2, 0.3),
		LockedToPart = true, ZOffset = 0.7,
	})
	-- pontinhos que ficam para trás e somem (o rastro "fervendo")
	local specks = K.emitter(att, K.preset.HotSpecks, {
		Color = K.rgb(32, 224, 208), Brightness = 40, Speed = NumberRange.new(2, 6), Lifetime = NumberRange.new(0.25, 0.5),
		Size = K.scaleSize(K.preset.HotSpecks.Size, f * 0.7), Acceleration = back * 0.15, Drag = 3,
	})
	voidDark.Rate = low and 25 or 45
	glow.Rate = low and 25 or 45
	swirl.Rate = low and 8 or 14
	swirlDark.Rate = low and 0 or 12
	suck.Rate = low and 25 or 60
	specks.Rate = low and 12 or 30
	for _, e in { voidDark, glow, swirl, swirlDark, suck, specks } do e.Enabled = e.Rate > 0 end

	if not low then
		-- anel de dobra: sai do núcleo de frente para o voo e fica para trás
		local ring = K.emitter(att, K.preset.Ring, {
			Color = K.rgb(32, 224, 208), Brightness = 6, Size = K.easeOut(0.4 * f, 4.2 * f, 0.2),
			Transparency = K.ns(0, 0.2, 0.6, 0.6, 1, 1), Lifetime = NumberRange.new(0.3), Speed = NumberRange.new(0.01),
			EmissionDirection = Enum.NormalId.Front, SpreadAngle = Vector2.new(0, 0),
		})
		ring.Rate = 7
		ring.Enabled = true
	end

	-- rastro (fita turquesa) entre dois pontos do núcleo
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, size * 0.22, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -size * 0.22, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Texture = K.tex(TRAIL)
	trail.TextureMode = Enum.TextureMode.Stretch
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Brightness = 3
	trail.Color = ColorSequence.new(Color3.fromRGB(190, 255, 248), Color3.fromRGB(32, 224, 208))
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	trail.Lifetime = low and 0.12 or 0.2
	trail.Parent = part

	local light = Instance.new("PointLight")
	light.Color = TEAL
	light.Brightness = low and 1.5 or 2.5
	light.Range = math.clamp(size * 5, 10, 18)
	light.Shadows = false
	light.Parent = part
end

-- onde o disparo some (acertou algo ou chegou ao fim do alcance): pequeno, para não competir com a marca
local activeImpacts = 0
function SwapVFX.Impact(position: Vector3, radius: number, folder: Instance, quality: string): boolean
	if activeImpacts >= 6 then return false end
	activeImpacts += 1
	task.delay(0.8, function() activeImpacts -= 1 end)
	local holder, att = K.anchor(position, folder)
	local dens = quality == "Low" and 0.5 or 1
	local f = radius / 6
	local ink = K.emitter(att, K.preset.InkWind, { Size = K.easeOut(0.5 * f, 6 * f, 0.6), Lifetime = NumberRange.new(0.35, 0.6), ZOffset = 0.4 })
	local ring = K.emitter(att, K.preset.Ring, { Color = K.rgb(32, 224, 208), Brightness = 8, Size = K.easeOut(0, 6 * f, 0.3), Lifetime = NumberRange.new(0.35) })
	local core = K.emitter(att, K.preset.Charge, { Color = K.rgb(150, 255, 245), Size = K.ns(0, 4 * f, 1, 0.5), Lifetime = NumberRange.new(0.2) })
	local specks = K.emitter(att, K.preset.HotSpecks, { Color = K.rgb(32, 224, 208), Brightness = 60, Speed = NumberRange.new(12, 24),
		Lifetime = NumberRange.new(0.3, 0.6), Size = K.scaleSize(K.preset.HotSpecks.Size, 0.6 * f) })
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = TEAL, 12, 3
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.3), { Brightness = 0 }):Play()
	K.burst(holder, { [ink] = 2, [ring] = 1, [core] = 2, [specks] = 10 }, 1, dens)
	return true
end

-- a troca pedida pelo jogador local não aconteceu: aviso curto no meio da tela
local FAIL_TEXT = {
	Lost = "Troca falhou: a marca acabou ou o alvo sumiu",
	Stunned = "Troca falhou: você está atordoado",
	Dead = "Troca falhou",
	Busy = "Troca já em andamento",
	NoMark = "Nada marcado para trocar",
	Void = "Troca cancelada: sem chão no destino",
}
local failGui: ScreenGui? = nil
function SwapVFX.Fail(d)
	local text = FAIL_TEXT[d and d.Reason] or "Troca falhou"
	local pg = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not pg then return end
	if failGui then failGui:Destroy() end
	local gui = Instance.new("ScreenGui")
	gui.Name = "SwapFail"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.68)
	label.Size = UDim2.fromScale(0.6, 0.045)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(150, 255, 245)
	label.TextStrokeTransparency = 0.3
	label.Text = text
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 26
	cap.Parent = label
	label.Parent = gui
	gui.Parent = pg
	failGui = gui
	task.delay(1.4, function()
		if gui.Parent then
			TweenService:Create(label, TweenInfo.new(0.3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			Debris:AddItem(gui, 0.35)
		end
	end)
end

function SwapVFX.Done(d, folder: Instance, quality: string)
	local from, to = d.From, d.To
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then return end
	flash(from, folder, quality)
	flash(to, folder, quality)
	-- distorção sutil nos dois que trocaram, já nos lugares novos (A estava em From e agora está em To)
	task.defer(function()
		warp(to, d.A, folder, quality)
		warp(from, d.B, folder, quality)
	end)
	-- faixa entre os dois pontos (brilho turquesa por cima de uma linha escura)
	local len = (to - from).Magnitude
	if len < 0.5 then return end
	local mid = (from + to) / 2
	for i, spec in { { Color3.new(0, 0, 0), 0.9, 0.35 }, { TEAL, 0.45, 0 } } do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = i == 2 and Enum.Material.Neon or Enum.Material.SmoothPlastic
		p.Color = spec[1]
		p.Size = Vector3.new(spec[2], spec[2], len)
		p.CFrame = CFrame.lookAt(mid, to)
		p.Transparency = spec[3]
		p.Parent = folder
		TweenService:Create(p, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1, Size = Vector3.new(0.05, 0.05, len) }):Play()
		Debris:AddItem(p, 0.35)
	end
end

return SwapVFX
