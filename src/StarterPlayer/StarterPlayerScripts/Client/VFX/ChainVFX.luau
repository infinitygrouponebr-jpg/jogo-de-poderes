-- VFX da Corrente (poder Chain). Só apresentação; o servidor decide tudo (eventos ChainFire / ChainAttach / ChainPull / ChainStun /
-- ChainEnd). Estilo do pack (skill roblox-vfx-style): camada escura sob cada camada brilhante, HDR, LightInfluence 0.
--   Corrente : elos de metal de verdade (peças alternadas, cada uma girada 90° da anterior) seguindo uma curva da mão até a ponta,
--              com ondulação ao ser lançada, folga que some quando estica, e por baixo um feixe de energia carmesim
--              (textura de fluxo) com uma camada preta mais larga. A ponta é um gancho de 3 garras com núcleo brilhante.
--   Mão      : clarão e faíscas no lançamento.   Ponta: faíscas, luz e (no balanço) vento atrás de quem balança.
--   Impacto  : anel no chão, vento preto, faíscas, flash (PowerStyles.Chain.Impact).
--   Puxão    : bolha de vidro (distorção sutil) e faíscas no alvo; linhas de velocidade puxadas para quem lançou.
--   Stun     : flash, anel achatado e estrelas girando sobre a cabeça.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local K = require(script.Parent.VFXKit)

local ChainVFX = {}

local CRIM = Color3.fromRGB(255, 70, 90)
local HOT = Color3.fromRGB(255, 205, 215)
local STEEL = Color3.fromRGB(58, 60, 68)
local STEEL2 = Color3.fromRGB(86, 88, 98)
local FLOW = K.tex(12781828706) -- fluxo de energia (beam)
local STARS = K.tex(4963436775)

type Chain = {
	Caster: Model, Folder: Folder, State: string, Start: number, Origin: Vector3, Dir: Vector3, Speed: number, Range: number,
	Point: Vector3?, Target: Instance?, Links: { Part }, Head: Part, HandPart: Part, TipPart: Part, Beam: Beam, BeamDark: Beam,
	Wind: Attachment?, EndAt: number?, RetractFrom: Vector3?, Low: boolean, Quality: string,
}
local chains: { [Model]: Chain } = {}
local activeCount = 0
local MAX_CHAINS = 6
local conn: RBXScriptConnection? = nil

local function handOf(model: Model): Vector3
	local arm = model:FindFirstChild("Right Arm") :: BasePart?
	if arm then return (arm.CFrame * CFrame.new(0, -1.1, 0)).Position end
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and (root.Position + Vector3.new(0, 1, 0)) or Vector3.zero
end

-- parte "raiz" do alvo do puxão: corpo (HumanoidRootPart), objeto solto (modelo com PrimaryPart) ou pedaço avulso de entulho
local function rootOf(t: Instance): BasePart?
	local r = t:FindFirstChild("HumanoidRootPart")
	if r then return r :: BasePart end
	if t:IsA("Model") then return t.PrimaryPart end
	if t:IsA("BasePart") then return t end
	return nil
end

local function newPart(parent: Instance, size: Vector3, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.Color, p.Material = size, color, material
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- gancho de 3 garras: corpo escuro, duas garras inclinadas e núcleo carmesim
local function buildHead(parent: Instance, low: boolean): Part
	local head = newPart(parent, Vector3.new(0.55, 0.55, 1.5), STEEL, Enum.Material.Metal)
	head.Name = "ChainHead"
	local function child(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material)
		local c = newPart(head, size, color, material)
		c.Anchored = false
		local w = Instance.new("WeldConstraint")
		c.CFrame = head.CFrame * offset
		w.Part0, w.Part1 = head, c
		w.Parent = c
		return c
	end
	child(Vector3.new(0.16, 0.16, 1.1), CFrame.new(0.42, 0, -0.9) * CFrame.Angles(0, math.rad(-22), 0), STEEL2, Enum.Material.Metal)
	child(Vector3.new(0.16, 0.16, 1.1), CFrame.new(-0.42, 0, -0.9) * CFrame.Angles(0, math.rad(22), 0), STEEL2, Enum.Material.Metal)
	child(Vector3.new(0.16, 0.16, 1.3), CFrame.new(0, 0.38, -0.9) * CFrame.Angles(math.rad(18), 0, 0), STEEL2, Enum.Material.Metal)
	local core = child(Vector3.new(0.5, 0.5, 0.5), CFrame.new(0, 0, 0.2), CRIM, Enum.Material.Neon)
	core.Shape = Enum.PartType.Ball
	if not low then
		local light = Instance.new("PointLight")
		light.Color, light.Range, light.Brightness, light.Shadows = CRIM, 11, 2.2, false
		light.Parent = head
	end
	return head
end

local function makeBeam(a0: Attachment, a1: Attachment, dark: boolean): Beam
	local b = Instance.new("Beam")
	b.Attachment0, b.Attachment1 = a0, a1
	b.FaceCamera = true
	b.Segments = 14
	b.LightInfluence = 0
	if dark then
		b.Texture = FLOW
		b.TextureMode = Enum.TextureMode.Stretch
		b.TextureLength = 1
		b.Color = ColorSequence.new(Color3.new(0, 0, 0))
		b.LightEmission = 0
		b.Transparency = NumberSequence.new(0.35)
		b.Width0, b.Width1 = 0.95, 0.95
		b.ZOffset = -0.05
	else
		b.Texture = FLOW
		b.TextureMode = Enum.TextureMode.Wrap
		b.TextureLength = 3
		b.TextureSpeed = 2.4
		b.Color = ColorSequence.new(HOT, CRIM)
		b.LightEmission = 1
		b.Brightness = 4
		b.Transparency = NumberSequence.new(0.1)
		b.Width0, b.Width1 = 0.5, 0.5
	end
	b.Parent = a0.Parent
	return b
end

local function destroyChain(c: Chain)
	if chains[c.Caster] == c then chains[c.Caster] = nil end
	activeCount = math.max(0, activeCount - 1)
	c.Folder:Destroy()
	if c.Wind then c.Wind:Destroy() end
	if next(chains) == nil and conn then conn:Disconnect() conn = nil end
end

local function tipPosition(c: Chain, now: number): Vector3
	if c.State == "Flying" then
		return c.Origin + c.Dir * math.min(c.Speed * (now - c.Start), c.Range)
	elseif c.State == "Attached" and c.Point then
		return c.Point
	elseif c.State == "Pulling" and c.Target then
		local root = rootOf(c.Target)
		if root then return root.Position + Vector3.new(0, 0.6, 0) end
		return c.Point or c.Origin
	end
	return c.Point or c.Origin
end

local function update()
	local now = os.clock()
	for _, c in chains do
		local caster = c.Caster
		if not caster.Parent then destroyChain(c) continue end
		local hand = handOf(caster)
		local tip = tipPosition(c, now)
		local flightEnd = (c.Range / c.Speed) + 0.15
		if c.State == "Flying" and now - c.Start > flightEnd then
			-- errou: nenhum acerto chegou; a corrente volta
			c.State, c.EndAt, c.RetractFrom = "Retract", now, tip
		end
		local retractK = 0
		if c.State == "Retract" then
			retractK = math.clamp((now - (c.EndAt or now)) / 0.22, 0, 1)
			local from = c.RetractFrom or tip
			tip = from:Lerp(hand, 1 - (1 - retractK) ^ 2)
			if retractK >= 1 then destroyChain(c) continue end
		end
		local delta = tip - hand
		local dist = delta.Magnitude
		if dist < 0.5 then
			c.Head.CFrame = CFrame.new(tip)
			continue
		end
		local dir = delta / dist
		local up = math.abs(dir.Y) > 0.95 and Vector3.xAxis or Vector3.yAxis
		local side = dir:Cross(up).Unit
		local lift = dir:Cross(side).Unit
		-- folga: grande quando solta (voo, puxão), some quando estica no balanço
		local root = caster:FindFirstChild("HumanoidRootPart") :: BasePart?
		local speed = root and root.AssemblyLinearVelocity.Magnitude or 0
		local slack
		if c.State == "Flying" then slack = 0.35
		elseif c.State == "Attached" then slack = 0.22 * (1 - math.clamp(speed / 55, 0, 1))
		elseif c.State == "Pulling" then slack = 0.12
		else slack = 0.5 end
		local age = now - c.Start
		local whip = if c.State == "Flying" then 1.4 else (if c.State == "Retract" then 1.2 else math.max(0.15, 1 - age * 0.8))
		local count = math.clamp(math.ceil(dist / 1.15), 2, if c.Low then 26 else 56)
		while #c.Links < count do
			local i = #c.Links + 1
			local l = newPart(c.Folder, if i % 2 == 0 then Vector3.new(0.5, 0.26, 1.15) else Vector3.new(0.28, 0.5, 1.15),
				if i % 2 == 0 then STEEL else STEEL2, Enum.Material.Metal)
			c.Links[i] = l
		end
		while #c.Links > count do
			table.remove(c.Links):Destroy()
		end
		local function pointAt(t: number): Vector3
			local base = hand:Lerp(tip, t)
			local sag = -lift * (slack * dist * 0.28) * 4 * t * (1 - t)
			local ripple = (side * math.sin(now * 14 - t * 9) + lift * math.cos(now * 11 - t * 7)) * (0.35 * whip * 4 * t * (1 - t))
			return base + sag + ripple
		end
		local prev = pointAt(0)
		local cfs = table.create(count)
		for i = 1, count do
			local nextP = pointAt(i / count)
			local mid = (prev + nextP) / 2
			local seg = nextP - prev
			if seg.Magnitude > 0.01 then
				local cf = CFrame.lookAt(mid, mid + seg)
				c.Links[i].Size = Vector3.new(c.Links[i].Size.X, c.Links[i].Size.Y, math.max(seg.Magnitude * 1.1, 0.5))
				cfs[i] = if i % 2 == 0 then cf else cf * CFrame.Angles(0, 0, math.rad(90))
			else
				cfs[i] = c.Links[i].CFrame
			end
			prev = nextP
		end
		for i = 1, count do c.Links[i].CFrame = cfs[i] end
		c.HandPart.CFrame = CFrame.new(hand)
		c.TipPart.CFrame = CFrame.new(tip)
		c.Head.CFrame = CFrame.lookAt(tip, tip + dir)
		-- energia: mais viva quando esticada
		local energy = if c.State == "Attached" then 4 + math.clamp(speed / 12, 0, 6) else 4
		c.Beam.Brightness = energy
		c.Beam.CurveSize0 = -slack * dist * 0.2
		c.Beam.CurveSize1 = slack * dist * 0.2
		c.BeamDark.CurveSize0, c.BeamDark.CurveSize1 = c.Beam.CurveSize0, c.Beam.CurveSize1
		local fade = 1 - retractK
		c.Beam.Transparency = NumberSequence.new(0.1 + 0.9 * retractK)
		c.BeamDark.Transparency = NumberSequence.new(0.35 + 0.65 * retractK)
		if fade < 1 then c.Beam.Width0, c.Beam.Width1 = 0.5 * fade, 0.5 * fade end
	end
end

local function ensureLoop()
	if not conn then conn = RunService.RenderStepped:Connect(update) end
end

-- eventos -------------------------------------------------------------------------------------------------------------------------

function ChainVFX.Fire(d, folder: Instance, quality: string)
	local model = d.Caster
	if typeof(model) ~= "Instance" or not model:IsA("Model") then return end
	if typeof(d.Origin) ~= "Vector3" or typeof(d.Direction) ~= "Vector3" then return end
	local old = chains[model]
	if old then destroyChain(old) end
	if activeCount >= MAX_CHAINS then return end
	activeCount += 1
	local low = quality ~= "High"
	local holder = Instance.new("Folder")
	holder.Name = "Chain_" .. model.Name
	holder.Parent = folder
	local handPart = newPart(holder, Vector3.one * 0.2, Color3.new(), Enum.Material.SmoothPlastic)
	handPart.Transparency = 1
	local tipPart = newPart(holder, Vector3.one * 0.2, Color3.new(), Enum.Material.SmoothPlastic)
	tipPart.Transparency = 1
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Parent, a1.Parent = handPart, tipPart
	local beamDark = if low then nil else makeBeam(a0, a1, true)
	local beam = makeBeam(a0, a1, false)
	local head = buildHead(holder, low)
	local c: Chain = {
		Caster = model, Folder = holder, State = "Flying", Start = os.clock(), Origin = d.Origin, Dir = d.Direction.Unit,
		Speed = math.max(tonumber(d.Speed) or 140, 20), Range = tonumber(d.Range) or 70, Links = {}, Head = head,
		HandPart = handPart, TipPart = tipPart, Beam = beam, BeamDark = beamDark or beam, Low = low, Quality = quality,
	} :: any
	chains[model] = c
	-- ponta voando: faíscas e rastro de vento (a camada escura vem junto)
	local att = Instance.new("Attachment")
	att.Parent = head
	local specs = K.emitter(att, K.preset.HotSpecks, { Color = K.rgb(255, 70, 90), Brightness = 60, Speed = NumberRange.new(2, 8),
		Lifetime = NumberRange.new(0.2, 0.45), Size = K.scaleSize(K.preset.HotSpecks.Size, 0.7), Acceleration = Vector3.new(0, -6, 0) })
	specs.Rate = low and 18 or 40
	specs.Enabled = true
	if not low then
		local ink = K.emitter(att, K.preset.InkWind, { Size = K.easeOut(0.5, 3, 0.4), Lifetime = NumberRange.new(0.25, 0.4), Rate = 14, Speed = NumberRange.new(0.01) })
		ink.Enabled = true
	end
	-- clarão na mão (lançamento)
	local hf, hatt = K.anchor(handOf(model), folder)
	local flash = K.emitter(hatt, K.preset.Charge, { Color = K.rgb(255, 90, 110), Size = K.ns(0, 3.4, 1, 0.8), Lifetime = NumberRange.new(0.2) })
	local ring = K.emitter(hatt, K.preset.Ring, { Color = K.rgb(255, 70, 90), Brightness = 7, Size = K.easeOut(0.2, 4, 0.3), Lifetime = NumberRange.new(0.3) })
	ring.EmissionDirection = Enum.NormalId.Front
	local sparks = K.emitter(hatt, K.preset.Streaks, { Color = K.rgb(255, 120, 140), Brightness = 4, Speed = NumberRange.new(25, 55) })
	hatt.CFrame = CFrame.lookAt(Vector3.zero, c.Dir)
	K.burst(hf, { [flash] = 2, [ring] = 1, [sparks] = low and 4 or 9 }, 0.8)
	ensureLoop()
end

function ChainVFX.Attach(d, folder: Instance, quality: string)
	local c = typeof(d.Caster) == "Instance" and chains[d.Caster] or nil
	if not c or typeof(d.Point) ~= "Vector3" then return end
	c.State, c.Point, c.Start = "Attached", d.Point, os.clock()
	-- vento atrás de quem balança (acompanha a velocidade)
	local root = c.Caster:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and not c.Low then
		local att = Instance.new("Attachment")
		att.Name = "ChainWind"
		att.Parent = root
		local wind = K.emitter(att, K.preset.Streaks, { Color = K.rgb(255, 120, 140), Brightness = 2.5, Speed = NumberRange.new(2, 6),
			Lifetime = NumberRange.new(0.2, 0.35), Rate = 22, LockedToPart = false, SpreadAngle = Vector2.new(25, 25) })
		wind.Enabled = true
		c.Wind = att
	end
end

function ChainVFX.Pull(d, folder: Instance, quality: string)
	local c = typeof(d.Caster) == "Instance" and chains[d.Caster] or nil
	if not c or typeof(d.Target) ~= "Instance" then return end
	c.State, c.Target, c.Start = "Pulling", d.Target, os.clock()
	local root = rootOf(d.Target)
	if not root then return end
	local att = Instance.new("Attachment")
	att.Parent = root
	local lines = K.emitter(att, K.preset.Streaks, { Color = K.rgb(255, 120, 140), Brightness = 3, Speed = NumberRange.new(-35, -20), Drag = 0,
		Lifetime = NumberRange.new(0.18, 0.28), Rate = 40, SpreadAngle = Vector2.new(40, 40) })
	lines.Enabled = true
	Debris:AddItem(att, 1.5)
	-- distorção sutil do espaço em volta de quem foi fisgado
	local shell = Instance.new("Part")
	shell.Shape = Enum.PartType.Ball
	shell.Anchored, shell.CanCollide, shell.CanQuery, shell.CanTouch, shell.CastShadow = true, false, false, false, false
	shell.Material = Enum.Material.SmoothPlastic
	shell.Color = Color3.fromRGB(255, 215, 220)
	shell.Size = Vector3.one * 3.5
	shell.Position = root.Position
	shell.Transparency = 0.6
	shell.Parent = folder
	shell.Material = Enum.Material.Glass -- (depois de entrar no mundo: o ZoneVisuals troca vidro novo por plástico na partida)
	TweenService:Create(shell, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), { Size = Vector3.one * 6.5, Transparency = 1 }):Play()
	Debris:AddItem(shell, 0.5)
end

function ChainVFX.Stun(d, folder: Instance, quality: string)
	local target = d.Target
	if typeof(target) ~= "Instance" then return end
	local root = target:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return end
	local dur = tonumber(d.Duration) or 0.5
	local low = quality ~= "High"
	local holder, att = K.anchor(root.Position + Vector3.new(0, 0.2, 0), folder)
	local flash = K.emitter(att, K.preset.Charge, { Color = K.rgb(255, 110, 130), Size = K.ns(0, 6, 1, 1), Lifetime = NumberRange.new(0.25) })
	local ring = K.emitter(att, K.preset.Ring, { Color = K.rgb(255, 70, 90), Brightness = 9, Size = K.easeOut(0, 9, 0.5), Lifetime = NumberRange.new(0.4) })
	local ringDark = K.emitter(att, K.preset.Ring, { Color = K.rgb(0, 0, 0), LightEmission = 0, Size = K.easeOut(0, 8, 0.5), Lifetime = NumberRange.new(0.4), ZOffset = 0.95 })
	local ink = K.emitter(att, K.preset.InkWind, { Size = K.easeOut(1, 8, 1), ZOffset = 0.4 })
	ring.EmissionDirection, ringDark.EmissionDirection = Enum.NormalId.Top, Enum.NormalId.Top
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = CRIM, 14, 4
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.35), { Brightness = 0 }):Play()
	K.burst(holder, { [flash] = 2, [ring] = 1, [ringDark] = 1, [ink] = low and 1 or 3 }, 1.2)
	-- estrelas girando sobre a cabeça enquanto dura o stun
	local head = target:FindFirstChild("Head") :: BasePart?
	if head then
		local sa = Instance.new("Attachment")
		sa.Position = Vector3.new(0, 1.3, 0)
		sa.Parent = head
		local stars = K.emitter(sa, {
			Texture = STARS, Color = K.rgb(255, 150, 165), LightEmission = 1, Brightness = 6,
			Size = K.pop(0.2, 0.9, 0.3, 0.3), Transparency = K.window(0.2, 0.4),
			Lifetime = NumberRange.new(0.5, 0.8), Speed = NumberRange.new(1.5, 3), Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-200, 200), SpreadAngle = Vector2.new(180, 180), LockedToPart = true,
		})
		stars.Rate = low and 10 or 22
		stars.Enabled = true
		task.delay(dur, function() stars.Enabled = false end)
		Debris:AddItem(sa, dur + 1)
	end
end

function ChainVFX.End(d)
	local c = typeof(d.Caster) == "Instance" and chains[d.Caster] or nil
	if not c then return end
	if c.State == "Retract" then return end
	local now = os.clock()
	local tip = tipPosition(c, now)
	c.State, c.EndAt, c.RetractFrom = "Retract", now, tip
	if c.Wind then c.Wind:Destroy() c.Wind = nil end
	-- estalo ao soltar: faíscas na ponta
	local holder, att = K.anchor(tip, c.Folder.Parent or workspace)
	local sp = K.emitter(att, K.preset.HotSpecks, { Color = K.rgb(255, 80, 100), Brightness = 80, Speed = NumberRange.new(10, 22),
		Lifetime = NumberRange.new(0.2, 0.45), Size = K.scaleSize(K.preset.HotSpecks.Size, 0.8) })
	K.burst(holder, { [sp] = c.Low and 6 or 12 }, 0.8)
end

-- onde o projétil da corrente acaba (PowerStyles.Chain.Impact): impacto no ponto de ancoragem / no alvo
local activeImpacts = 0
function ChainVFX.Impact(position: Vector3, radius: number, folder: Instance, quality: string): boolean
	if activeImpacts >= 6 then return false end
	activeImpacts += 1
	task.delay(0.8, function() activeImpacts -= 1 end)
	local low = quality ~= "High"
	local holder, att = K.anchor(position, folder)
	local f = math.max(radius, 4) / 6
	local ink = K.emitter(att, K.preset.InkWind, { Size = K.easeOut(0.5 * f, 7 * f, 0.6), Lifetime = NumberRange.new(0.35, 0.6), ZOffset = 0.4 })
	local ring = K.emitter(att, K.preset.Ring, { Color = K.rgb(255, 70, 90), Brightness = 9, Size = K.easeOut(0, 7 * f, 0.3), Lifetime = NumberRange.new(0.38) })
	local ringDark = K.emitter(att, K.preset.Ring, { Color = K.rgb(0, 0, 0), LightEmission = 0, Size = K.easeOut(0, 6 * f, 0.3), Lifetime = NumberRange.new(0.38), ZOffset = 0.95 })
	local core = K.emitter(att, K.preset.Charge, { Color = K.rgb(255, 150, 165), Size = K.ns(0, 5 * f, 1, 0.6), Lifetime = NumberRange.new(0.22) })
	local specks = K.emitter(att, K.preset.HotSpecks, { Color = K.rgb(255, 70, 90), Brightness = 70, Speed = NumberRange.new(14, 30),
		Lifetime = NumberRange.new(0.3, 0.7), Size = K.scaleSize(K.preset.HotSpecks.Size, 0.8 * f) })
	local impact = K.emitter(att, K.preset.Impact, { Color = K.rgb(255, 90, 110), Brightness = 4, LightEmission = 0.4, Size = K.easeOut(0, 6 * f, 1) })
	local smoke = K.emitter(att, K.preset.DarkSmoke, { Size = K.ns(0, 3 * f, 0.4, 6 * f, 1, 6 * f), Lifetime = NumberRange.new(0.6, 1), Speed = NumberRange.new(2) })
	ring.EmissionDirection, ringDark.EmissionDirection = Enum.NormalId.Top, Enum.NormalId.Top
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = CRIM, 14, 4
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.35), { Brightness = 0 }):Play()
	K.burst(holder, { [ink] = 2, [ring] = 1, [ringDark] = 1, [core] = 2, [specks] = low and 8 or 18, [impact] = 1, [smoke] = low and 0 or 2 }, 1.4)
	return true
end

-- corpo do projétil (PowerStyles.Chain.Build): quase invisível; o desenho é a corrente e o gancho do ChainVFX
function ChainVFX.Build(part: Part, size: number, quality: string, dir: Vector3?)
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	part.Color = HOT
	part.Transparency = 1
	part.Size = Vector3.one * 0.3
end

return ChainVFX
