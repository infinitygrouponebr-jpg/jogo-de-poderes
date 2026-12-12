-- Visual da queda, de TODOS os jogadores: lê o atributo DropPhase do personagem (o servidor põe "Freefall" ou "Land").
--   Freefall: corpo de bruços, de braços e pernas abertos; no começo os braços balançam (a saída instável do salto) e depois
--             estabilizam; ao mergulhar o corpo vira "tracking" (braços para trás, pernas juntas) e inclina de cabeça para baixo;
--             rola ao virar. Vento sai das mãos e dos pés (linhas, rajadas e um redemoinho) apontando contra a velocidade;
--   Land:     pouso de impacto, sem paraquedas: o corpo endireita e as mãos e os pés disparam rajadas de ar para baixo
--             (a energia amortece a descida) levantando poeira do chão;
--   fim:      onda de choque, poeira, pedras e um estrondo no ponto de pouso (vale para todos).
-- Câmera (só do jogador local): tremor sutil por "trauma" com ruído suave, só rotação (pitch e roll), crescendo com a velocidade.
-- É só aparência (cliente): as juntas do R6 recebem Transform por cima das animações a cada PreSimulation (o Animator escreve
-- antes), do mesmo modo que o GrapplePose do kit. A velocidade vem da física replicada (AssemblyLinearVelocity).
-- Pesquisa usada: posição "belly-to-earth" (braços abertos a ~90°, quadris à frente, cabeça levantada), saída instável que se
-- estabiliza e posição "tracking" (braços ao lado, pernas esticadas) para ir mais longe/mais rápido; tremor de câmera por
-- trauma (Eiserloh, GDC 2016: intensidade = trauma², ruído suave, 3D só rotação, "como sal": pouco).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local MovementConfig = require(RS:WaitForChild("LXSTRZG_Movement"):WaitForChild("MovementConfig"))
local Settings = require(script.Parent.Parent.Settings)
local localPlayer = Players.LocalPlayer

local BLEND_IN, BLEND_OUT = 0.3, 0.35
-- Toque no chão: o servidor só tira o DropPhase até 0.25 s depois (consulta periódica) + a rede, então o pouso era sentido ~0.5 s depois
-- de os pés encostarem. Cada cliente detecta o toque pelo próprio chão (raiz a TOUCH_AGL do chão; parado o HRP fica ~3 studs acima),
-- e nesse instante solta a pose (em BLEND_TOUCH, para a animação de pouso aparecer logo) e dispara o impacto. O servidor continua
-- dono de "pousou" para o jogo; o DropPhase = nil só serve de reserva (quem foi posto no chão pelo tempo limite).
local TOUCH_AGL = 3.4
local BLEND_TOUCH = 0.14
local UP = Vector3.new(0, 1, 0)
-- C0 de repouso do R6 (a pose é dona da raiz, do pescoço e dos quadris enquanto dura)
local REST = {
	root = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
	neck = CFrame.new(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
	rh = CFrame.new(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0),
	lh = CFrame.new(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0),
}

-- Texturas do pacote de VFX do projeto (ver a skill roblox-vfx-style, references/textures.md)
local TEX = {
	streak = "rbxassetid://8985611391",  -- linha de velocidade
	puff = "rbxassetid://12144047227",   -- fumaça de vento (4x4)
	spiral = "rbxassetid://16950679789", -- espiral de vento
	dust = "rbxassetid://14006773822",   -- fumaça (4x4)
	rocks = "rbxassetid://12111686783",  -- pedras (2x2)
	ring = "rbxassetid://11536435403",   -- onda de choque
}

local states = {}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- uma rotação dada nos eixos do torso, como Transform da junta (R6: C0 e C1 têm a mesma rotação)
local function about(joint: Motor6D, rotation: CFrame): CFrame
	local r = joint.C0.Rotation
	return r:Inverse() * rotation * r
end

local function ns(points: { { number } }): NumberSequence
	local k = {}
	for _, p in points do table.insert(k, NumberSequenceKeypoint.new(p[1], p[2])) end
	return NumberSequence.new(k)
end

local function lowQuality(): boolean
	return Settings.EffectsQuality ~= "High"
end

-- Tremor de câmera (só o jogador local) -----------------------------------------------------------------------------------------
-- trauma contínuo (velocidade, propulsores) + impulso (pouso) -> intensidade = trauma², ruído suave, só pitch e roll.
local impulse = 0
local contTarget, contNow, shakeSpeed = 0, 0, 0
local noisePhase = 0

local function addTrauma(v: number)
	impulse = math.min(1, impulse + v)
end

local function cameraShake(dt: number)
	contNow += (contTarget - contNow) * math.min(1, dt * 6)
	impulse = math.max(0, impulse - dt * 1.5)
	local tr = math.min(1, contNow + impulse)
	if tr < 0.01 then return end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local shake = tr * tr
	noisePhase += dt * (8 + 8 * shakeSpeed)
	local n1 = math.clamp(math.noise(noisePhase, 11.3, 0.7) * 1.5, -1, 1)
	local n2 = math.clamp(math.noise(noisePhase * 0.83, 47.1, 3.9) * 1.5, -1, 1)
	cam.CFrame = cam.CFrame * CFrame.Angles(math.rad(2.4) * shake * n1, 0, math.rad(3.4) * shake * n2)
end

RunService:BindToRenderStep("DropCameraShake", Enum.RenderPriority.Camera.Value + 1, cameraShake)

-- Vento nas mãos e nos pés ---------------------------------------------------------------------------------------------------------

local WIND = ColorSequence.new(Color3.fromRGB(225, 238, 255))

local function newEmitter(parent: Instance, props): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Rate = 0
	e.LightInfluence = 0
	e.EmissionDirection = Enum.NormalId.Front -- ao longo do olhar do attachment (apontado a cada frame)
	for k, v in props do (e :: any)[k] = v end
	e.Parent = parent
	return e
end

local function makeWind(limb: BasePart, isArm: boolean, st)
	local a = Instance.new("Attachment")
	a.Name = "WindAtt"
	a.Position = Vector3.new(0, -0.9, 0)
	a.Parent = limb
	table.insert(st.extra, a)
	local rec = { att = a, arm = isArm }
	rec.streak = newEmitter(a, {
		Texture = TEX.streak, Orientation = Enum.ParticleOrientation.VelocityParallel,
		Lifetime = NumberRange.new(0.3, 0.5), Speed = NumberRange.new(9, 16), SpreadAngle = Vector2.new(5, 5),
		Size = ns({ { 0, 0.8 }, { 1, 0.2 } }), Transparency = ns({ { 0, 0.5 }, { 0.5, 0.3 }, { 1, 1 } }),
		LightEmission = 0.7, Brightness = 2, Color = WIND, Drag = 1.5, ZOffset = 0.5,
	})
	rec.puff = newEmitter(a, {
		Texture = TEX.puff, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Lifetime = NumberRange.new(0.5, 0.8), Speed = NumberRange.new(3, 7), SpreadAngle = Vector2.new(14, 14),
		Size = ns({ { 0, 1.2 }, { 0.4, 2.8 }, { 1, 4.2 } }), Transparency = ns({ { 0, 1 }, { 0.12, 0.5 }, { 1, 1 } }),
		RotSpeed = NumberRange.new(-70, 70), Rotation = NumberRange.new(0, 360), LightEmission = 0.12, Brightness = 1.4,
		Color = WIND, Drag = 2,
	})
	if isArm then
		rec.spiral = newEmitter(a, {
			Texture = TEX.spiral, Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			Lifetime = NumberRange.new(0.28, 0.4), Speed = NumberRange.new(0.01),
			Size = ns({ { 0, 0.7 }, { 1, 4 } }), Transparency = ns({ { 0, 0.45 }, { 1, 1 } }),
			RotSpeed = NumberRange.new(-260, 260), Rotation = NumberRange.new(0, 360), LightEmission = 0.6, Brightness = 1.6,
			Color = WIND,
		})
	end
	table.insert(st.limbs, rec)
end

local function makeTrail(part: BasePart, st)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(-0.5, -0.9, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0.5, -0.9, 0)
	a1.Parent = part
	local tr = Instance.new("Trail")
	tr.Attachment0, tr.Attachment1 = a0, a1
	tr.Lifetime = 0.4
	tr.MinLength = 0.08
	tr.FaceCamera = true
	tr.LightEmission = 0.45
	tr.Color = ColorSequence.new(Color3.fromRGB(235, 246, 255))
	tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	tr.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	tr.Enabled = false
	tr.Parent = part
	table.insert(st.extra, a0)
	table.insert(st.extra, a1)
	table.insert(st.extra, tr)
	table.insert(st.trails, tr)
end

-- ajusta as rajadas ao modo (queda: contra a velocidade; pouso: para baixo, mais fortes e rápidas)
local function setWindMode(st, mode: string)
	st.windMode = mode
	local land = mode == "land"
	for _, l in st.limbs do
		l.streak.Speed = land and NumberRange.new(26, 40) or NumberRange.new(9, 16)
		l.streak.Lifetime = land and NumberRange.new(0.22, 0.34) or NumberRange.new(0.3, 0.5)
		l.puff.Speed = land and NumberRange.new(12, 22) or NumberRange.new(3, 7)
		l.puff.Lifetime = land and NumberRange.new(0.4, 0.65) or NumberRange.new(0.5, 0.8)
	end
end

local function driveWind(st, phase: string?, vel: Vector3, speed: number)
	local land = phase == "Land"
	local free = phase == "Freefall"
	local mode = land and "land" or "free"
	if st.windMode ~= mode then setWindMode(st, mode) end
	local windK = free and math.clamp((speed - 18) / 70, 0, 1) or 0
	local mult = (st.isLocal and 1 or 0.6) * (lowQuality() and 0.5 or 1)
	local axis = land and Vector3.new(0, -1, 0) or (speed > 2 and -vel.Unit or UP)
	for _, l in st.limbs do
		local p = l.att.WorldPosition
		l.att.WorldCFrame = CFrame.lookAt(p, p + axis)
		if land then
			l.streak.Rate = (l.arm and 70 or 40) * mult
			l.puff.Rate = (l.arm and 34 or 22) * mult
			if l.spiral then l.spiral.Rate = 14 * mult end
		else
			l.streak.Rate = windK * (l.arm and 46 or 18) * mult
			l.puff.Rate = windK * (l.arm and 24 or 10) * mult
			if l.spiral then l.spiral.Rate = windK * 12 * mult end
		end
	end
end

-- Poeira levantada pelos propulsores perto do chão (só quando está pousando)
local function driveWash(st, root: BasePart, phase: string?)
	local active = phase == "Land"
	local hit
	if active then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { st.char }
		hit = Workspace:Raycast(root.Position, Vector3.new(0, -34, 0), params)
	end
	if not hit then
		if st.wash then st.wash.emitter.Rate = 0 end
		return
	end
	if not st.wash then
		local p = Instance.new("Part")
		p.Name = "LandWash"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Transparency = 1
		p.Size = Vector3.new(3, 0.2, 3)
		p.Parent = Workspace
		local e = newEmitter(p, {
			Texture = TEX.dust, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(82, 82),
			Lifetime = NumberRange.new(0.6, 1.0), Speed = NumberRange.new(16, 28), Drag = 3,
			Size = ns({ { 0, 3 }, { 1, 11 } }), Transparency = ns({ { 0, 0.45 }, { 0.6, 0.65 }, { 1, 1 } }),
			Color = ColorSequence.new(Color3.fromRGB(184, 170, 152)), LightInfluence = 0.6, Brightness = 1,
			RotSpeed = NumberRange.new(-90, 90), Rotation = NumberRange.new(0, 360),
		})
		st.wash = { part = p, emitter = e }
		table.insert(st.extra, p)
	end
	local d = root.Position.Y - hit.Position.Y
	st.wash.part.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.3, 0))
	st.wash.emitter.Rate = (lowQuality() and 26 or 56) * (1 - math.clamp(d / 34, 0, 1))
end

-- Pouso: onda de choque, poeira, pedras, clarão e estrondo (todos veem; o tremor é mais forte para quem pousa) ------------------------

local function landingImpact(root: BasePart, char: Model, isLocal: boolean)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -14, 0), params)
	if not hit then return end
	local pos = hit.Position

	local base = Instance.new("Part")
	base.Name = "LandImpact"
	base.Anchored, base.CanCollide, base.CanQuery, base.CanTouch, base.CastShadow = true, false, false, false, false
	base.Transparency = 1
	base.Size = Vector3.new(1, 1, 1)
	base.CFrame = CFrame.new(pos + Vector3.new(0, 0.4, 0))
	base.Parent = Workspace
	Debris:AddItem(base, 4)

	local low = lowQuality()
	local dust = newEmitter(base, {
		Texture = TEX.dust, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4, FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(84, 84),
		Lifetime = NumberRange.new(0.8, 1.4), Speed = NumberRange.new(22, 40), Drag = 4,
		Size = ns({ { 0, 4 }, { 1, 18 } }), Transparency = ns({ { 0, 0.35 }, { 0.5, 0.6 }, { 1, 1 } }),
		Color = ColorSequence.new(Color3.fromRGB(176, 160, 142)), LightInfluence = 0.6, Brightness = 1,
		RotSpeed = NumberRange.new(-80, 80), Rotation = NumberRange.new(0, 360),
	})
	local rocks = newEmitter(base, {
		Texture = TEX.rocks, FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2, FlipbookMode = Enum.ParticleFlipbookMode.Random,
		EmissionDirection = Enum.NormalId.Top, SpreadAngle = Vector2.new(48, 48),
		Lifetime = NumberRange.new(0.7, 1.1), Speed = NumberRange.new(26, 52), Acceleration = Vector3.new(0, -95, 0),
		Size = ns({ { 0, 0.7 }, { 1, 0.45 } }), Transparency = ns({ { 0, 0 }, { 0.8, 0 }, { 1, 1 } }),
		Color = ColorSequence.new(Color3.fromRGB(120, 108, 96)), LightInfluence = 1, Brightness = 1,
		RotSpeed = NumberRange.new(-320, 320), Rotation = NumberRange.new(0, 360),
	})
	dust:Emit(low and 10 or 20)
	rocks:Emit(low and 8 or 15)

	-- anéis de choque (neon fino que se abre e some)
	for i, cfg in { { 0.5, 64, 0.35 }, { 0.75, 38, 0.55 } } do
		local ring = Instance.new("Part")
		ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
		ring.Shape = Enum.PartType.Cylinder
		ring.Material = Enum.Material.Neon
		ring.Color = i == 1 and Color3.fromRGB(235, 240, 245) or Color3.fromRGB(190, 215, 255)
		ring.Transparency = cfg[3]
		ring.Size = Vector3.new(0.3, 4, 4)
		ring.CFrame = CFrame.new(pos + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		ring.Parent = Workspace
		local tw = TweenService:Create(ring, TweenInfo.new(cfg[1], Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.3, cfg[2], cfg[2]), Transparency = 1 })
		tw:Play()
		tw.Completed:Connect(function() ring:Destroy() end)
	end

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 236, 205)
	light.Range = 26
	light.Brightness = 4
	light.Parent = base
	TweenService:Create(light, TweenInfo.new(0.3), { Brightness = 0 }):Play()

	local s = Instance.new("Sound")
	s.SoundId = MovementConfig.sounds.slam
	s.Volume = isLocal and 0.9 or 0.7
	s.PlaybackSpeed = 0.92
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMaxDistance = 220
	s.Parent = base
	s:Play()

	local cam = Workspace.CurrentCamera
	if isLocal then
		addTrauma(0.9)
	elseif cam then
		local d = (cam.CFrame.Position - pos).Magnitude
		if d < 90 then addTrauma(0.4 * (1 - d / 90)) end
	end
end

-- Estado por personagem ------------------------------------------------------------------------------------------------------

local function newState(char: Model)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local torso = char:FindFirstChild("Torso") :: BasePart?
	if not (root and torso and root:FindFirstChild("RootJoint") and char:FindFirstChild("Right Arm") and char:FindFirstChild("Left Arm")
		and char:FindFirstChild("Right Leg") and char:FindFirstChild("Left Leg")) then
		return nil
	end
	local flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	local st = {
		char = char, root = root, torso = torso,
		isLocal = Players:GetPlayerFromCharacter(char) == localPlayer,
		joints = {
			root = root:FindFirstChild("RootJoint"), neck = torso:FindFirstChild("Neck"),
			rs = torso:FindFirstChild("Right Shoulder"), ls = torso:FindFirstChild("Left Shoulder"),
			rh = torso:FindFirstChild("Right Hip"), lh = torso:FindFirstChild("Left Hip"),
		},
		w = 0, fall = 1, tilt = 0, bank = 0, turn = 0, diving = false, touched = false,
		heading = flat.Magnitude > 0.05 and flat.Unit or Vector3.new(0, 0, -1),
		t0 = os.clock(), extra = {}, trails = {}, limbs = {}, windMode = nil, wash = nil,
	}
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	st.params = params
	for _, name in { "Right Arm", "Left Arm", "Right Leg", "Left Leg" } do
		local limb = char:FindFirstChild(name) :: BasePart
		makeTrail(limb, st)
		makeWind(limb, name:find("Arm") ~= nil, st)
	end
	if st.isLocal then
		root:SetAttribute("SuppressLean", true)
		root:SetAttribute("SuppressBaseAnim", true)
	end
	return st
end

local function destroyState(char: Model, st)
	states[char] = nil
	for _, x in st.extra do pcall(function() x:Destroy() end) end
	if st.isLocal and st.root.Parent then
		st.root:SetAttribute("SuppressLean", nil)
		st.root:SetAttribute("SuppressBaseAnim", nil)
	end
end

local function step(char: Model, st, dt: number)
	local root = st.root
	if not root.Parent or not st.torso.Parent then destroyState(char, st) return end
	local phase = char:GetAttribute("DropPhase")
	if phase ~= nil and not st.touched then
		local hit = Workspace:Raycast(root.Position, Vector3.new(0, -8, 0), st.params)
		if hit and root.Position.Y - hit.Position.Y <= TOUCH_AGL then
			st.touched = true
			landingImpact(root, char, st.isLocal)
		end
	end
	if st.touched then phase = nil end -- pousou: nada de vento, jatos ou tremor contínuo
	local on = phase ~= nil

	-- peso da pose: entra e sai suavemente
	local wasOn = st.on
	st.on = on
	st.w = math.clamp(st.w + (on and dt / BLEND_IN or -dt / (st.touched and BLEND_TOUCH or BLEND_OUT)), 0, 1)
	if wasOn and not on and not st.touched then landingImpact(root, char, st.isLocal) end
	if st.w <= 0 and not on then destroyState(char, st) return end

	local vel = root.AssemblyLinearVelocity
	local flat = Vector3.new(vel.X, 0, vel.Z)
	local hs = flat.Magnitude
	if hs > 1 then
		local newH = flat / hs
		local cross = st.heading:Cross(newH).Y
		local rate = math.asin(math.clamp(cross, -1, 1)) / math.max(dt, 1e-3)
		st.turn += (rate - st.turn) * math.min(1, dt * 6)
		local blended = st.heading:Lerp(newH, math.min(1, dt * 7))
		if blended.Magnitude > 0.05 then st.heading = blended.Unit end
	end
	local speed = vel.Magnitude
	local diveDeg = math.deg(math.atan2(math.max(-vel.Y, 0), math.max(hs, 1)))
	local tiltT = phase == "Freefall" and math.clamp(diveDeg * 0.85 - 10, 0, 50) or 0
	local bankT = math.clamp(st.turn / 2.5, -1, 1) * 26
	st.tilt += (tiltT - st.tilt) * math.min(1, dt * 5)
	st.bank += (bankT - st.bank) * math.min(1, dt * 5)
	st.fall += ((phase == "Freefall" and 1 or 0) - st.fall) * math.min(1, dt * 4.5)
	local f = smooth(st.fall)
	local t = os.clock() - st.t0
	local speedK = math.clamp(speed / 90, 0, 1)
	local diveK = phase == "Freefall" and math.clamp((diveDeg - 35) / 40, 0, 1) or 0

	if st.isLocal then
		-- tremor da câmera: contínuo pela velocidade (queda) ou pelos propulsores (pouso)
		if phase == "Freefall" then
			contTarget = math.max(contTarget, 0.34 + 0.4 * speedK)
			shakeSpeed = math.max(shakeSpeed, speedK)
		elseif phase == "Land" then
			contTarget = math.max(contTarget, 0.42)
			shakeSpeed = math.max(shakeSpeed, 0.5)
		end
		-- entrada no mergulho: um tranco leve
		if diveK > 0.5 and not st.diving then
			st.diving = true
			addTrauma(0.14)
		elseif diveK < 0.2 then
			st.diving = false
		end
	end

	for _, tr in st.trails do
		tr.Enabled = phase == "Freefall" and speed > 28
	end
	driveWind(st, phase, vel, speed)
	driveWash(st, root, phase)

	-- pose do corpo
	local j = st.joints
	if st.isLocal and on then
		j.root.C0, j.neck.C0, j.rh.C0, j.lh.C0 = REST.root, REST.neck, REST.rh, REST.lh
	end
	local w = smooth(st.w)
	if w <= 0 then return end
	local pos = root.Position
	local phi = math.rad(st.tilt)
	local Y = st.heading * math.cos(phi) + Vector3.new(0, -math.sin(phi), 0)
	local Z = (UP - Y * UP:Dot(Y)).Unit
	local X = Y:Cross(Z)
	-- no começo a saída é instável: o corpo balança em roll, depois se estabiliza
	local exitK = 1 - smooth(t / 3.5)
	local bankEff = st.bank + 12 * exitK * math.sin(t * 3.3) * f
	local fallCF = CFrame.fromMatrix(pos, X, Y, Z) * CFrame.Angles(0, math.rad(bankEff), 0)
	local swing = CFrame.Angles(math.sin(t * 1.3) * 0.045, 0, math.sin(t * 0.9 + 1) * 0.06)
	local uprightCF = CFrame.lookAt(pos, pos + st.heading) * swing
	local desired = uprightCF:Lerp(fallCF, f)

	-- braços: balançam (muito no começo, menos depois), abertos a ~106° e recolhidos para trás no mergulho (tracking)
	local quiver = math.sin(t * 17) * speedK
	local flail = (6 + 24 * exitK + 8 * speedK * (1 - diveK)) * f
	local aR, aL = math.sin(t * 6.9), math.sin(t * 6.1 + 2.1)
	local sR, sL = math.sin(t * 5.2 + 0.8), math.sin(t * 4.7 + 2.6)
	local armAbd = lerp(40, lerp(106, 62, diveK), f)
	local armFwd = lerp(-6, lerp(12, -38, diveK), f)
	local armAbdR = math.rad(armAbd + flail * aR + quiver * 2.5)
	local armAbdL = math.rad(armAbd + flail * aL + quiver * 2.5)
	local armFwdR = math.rad(armFwd + flail * 0.8 * sR)
	local armFwdL = math.rad(armFwd + flail * 0.8 * sL)
	-- pernas: abertas, com um tremor que acompanha o começo instável
	local legSpread = math.rad(lerp(9, lerp(13, 4, diveK), f))
	local flutter = f * (2.5 + 5 * exitK)
	local legBackR = math.rad(lerp(4, -24, f) + quiver * 2 + flutter * math.sin(t * 9.1))
	local legBackL = math.rad(lerp(4, -24, f) + quiver * 2 + flutter * math.sin(t * 8.3 + 1.9))
	local head = math.rad(lerp(-4, 66, f))
	local targets = {
		root = j.root.C0:Inverse() * root.CFrame:Inverse() * desired * j.root.C1,
		neck = about(j.neck, CFrame.Angles(head, 0, 0)),
		rs = about(j.rs, CFrame.Angles(0, 0, armAbdR) * CFrame.Angles(armFwdR, 0, 0)),
		ls = about(j.ls, CFrame.Angles(0, 0, -armAbdL) * CFrame.Angles(armFwdL, 0, 0)),
		rh = about(j.rh, CFrame.Angles(0, 0, legSpread) * CFrame.Angles(legBackR, 0, 0)),
		lh = about(j.lh, CFrame.Angles(0, 0, -legSpread) * CFrame.Angles(legBackL, 0, 0)),
	}
	for name, target in targets do
		local joint = j[name] :: Motor6D
		joint.Transform = joint.Transform:Lerp(target, w)
	end
end

RunService.PreSimulation:Connect(function(dt)
	contTarget, shakeSpeed = 0, 0
	for char, st in states do step(char, st, dt) end
end)

-- Observa os personagens: o atributo DropPhase liga e desliga o visual ------------------------------------------------------------
local function watch(char: Model)
	local function check()
		if char:GetAttribute("DropPhase") ~= nil and not states[char] then
			local st = newState(char)
			if st then states[char] = st end
		end
	end
	char:GetAttributeChangedSignal("DropPhase"):Connect(check)
	char.AncestryChanged:Connect(function()
		if not char.Parent and states[char] then destroyState(char, states[char]) end
	end)
	check()
end

local function watchPlayer(p: Player)
	if p.Character then watch(p.Character) end
	p.CharacterAdded:Connect(watch)
end
Players.PlayerAdded:Connect(watchPlayer)
for _, p in Players:GetPlayers() do watchPlayer(p) end

-- Impact: só para teste (dispara o efeito de pouso sem precisar cair)
return { Impact = landingImpact }
