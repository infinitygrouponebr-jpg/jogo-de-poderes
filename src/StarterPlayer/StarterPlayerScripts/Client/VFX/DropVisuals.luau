-- Visual da queda, de TODOS os jogadores: lê o atributo DropPhase do personagem (o servidor põe "Freefall" ou "Chute").
--   Freefall: corpo de bruços, de braços e pernas abertos, inclinando de cabeça para baixo ao mergulhar e rolando ao virar,
--             com rastros nas mãos e nos pés;
--   Chute:    paraquedas de asa (parafoil) que abre com um tranco, corpo na vertical, mãos nas linhas, balançando;
--   fim:      o paraquedas fecha e o corpo volta às animações (o kit de movimento cuida do pouso).
-- É só aparência (cliente): as juntas do R6 recebem Transform por cima das animações a cada PreSimulation (o Animator escreve
-- antes), do mesmo modo que o GrapplePose do kit. A velocidade vem da física replicada (AssemblyLinearVelocity).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local MovementConfig = require(RS:WaitForChild("LXSTRZG_Movement"):WaitForChild("MovementConfig"))
local localPlayer = Players.LocalPlayer

local BLEND_IN, BLEND_OUT = 0.3, 0.35
local UP = Vector3.new(0, 1, 0)
-- C0 de repouso do R6 (a pose é dona da raiz, do pescoço e dos quadris enquanto dura)
local REST = {
	root = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
	neck = CFrame.new(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
	rh = CFrame.new(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0),
	lh = CFrame.new(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0),
}

local states = {}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function easeOutBack(t: number): number
	t = math.clamp(t, 0, 1)
	local c1, c3 = 1.4, 2.4
	return 1 + c3 * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
end

-- uma rotação dada nos eixos do torso, como Transform da junta (R6: C0 e C1 têm a mesma rotação)
local function about(joint: Motor6D, rotation: CFrame): CFrame
	local r = joint.C0.Rotation
	return r:Inverse() * rotation * r
end

-- Paraquedas de asa: 9 painéis em arco (laranja/branco) e linhas até as mãos e o peito ------------------------------------------

local function buildChute(st)
	local model = Instance.new("Model")
	model.Name = "DropChute"
	local colors = { Color3.fromRGB(255, 122, 40), Color3.fromRGB(246, 246, 250) }
	local segs, width = 9, 2.1
	local panels = {}
	for i = 1, segs do
		local x = (i - (segs + 1) / 2) * width
		local p = Instance.new("Part")
		p.Name = "Panel" .. i
		p.Size = Vector3.new(width + 0.05, 0.45, 8)
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Fabric
		p.Color = colors[i % 2 + 1]
		p.CFrame = CFrame.new(x, -0.028 * x * x, 0) * CFrame.Angles(0, 0, math.atan(-0.056 * x))
		p.Parent = model
		panels[i] = p
	end
	model.PrimaryPart = panels[(segs + 1) // 2]
	local function lineFrom(panel: BasePart, z: number, target: Attachment)
		local a = Instance.new("Attachment")
		a.Position = Vector3.new(0, -0.25, z)
		a.Parent = panel
		local b = Instance.new("Beam")
		b.Attachment0, b.Attachment1 = a, target
		b.Width0, b.Width1 = 0.07, 0.07
		b.FaceCamera = true
		b.Segments = 1
		b.Color = ColorSequence.new(Color3.fromRGB(215, 215, 222))
		b.Transparency = NumberSequence.new(0.1)
		b.Parent = panel
	end
	local torso = st.torso
	local function attachment(part: BasePart, pos: Vector3): Attachment
		local a = Instance.new("Attachment")
		a.Name = "ChuteAnchor"
		a.Position = pos
		a.Parent = part
		table.insert(st.extra, a)
		return a
	end
	local rightHand = attachment(st.char:FindFirstChild("Right Arm"), Vector3.new(0, -0.9, 0))
	local leftHand = attachment(st.char:FindFirstChild("Left Arm"), Vector3.new(0, -0.9, 0))
	local chest = attachment(torso, Vector3.new(0, 0.9, 0))
	for _, z in { -3.6, 3.6 } do
		lineFrom(panels[1], z, leftHand)
		lineFrom(panels[3], z, leftHand)
		lineFrom(panels[5], z, chest)
		lineFrom(panels[7], z, rightHand)
		lineFrom(panels[9], z, rightHand)
	end
	model:ScaleTo(0.05)
	model.Parent = Workspace
	return model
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
	tr.Lifetime = 0.45
	tr.MinLength = 0.08
	tr.FaceCamera = true
	tr.LightEmission = 0.45
	tr.Color = ColorSequence.new(Color3.fromRGB(235, 246, 255))
	tr.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	tr.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	tr.Enabled = false
	tr.Parent = part
	table.insert(st.extra, a0)
	table.insert(st.extra, a1)
	table.insert(st.extra, tr)
	table.insert(st.trails, tr)
end

-- Estado por personagem ------------------------------------------------------------------------------------------------------

local function newState(char: Model)
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local torso = char:FindFirstChild("Torso") :: BasePart?
	if not (root and torso and root:FindFirstChild("RootJoint") and char:FindFirstChild("Right Arm") and char:FindFirstChild("Left Arm")) then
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
		w = 0, fall = 1, tilt = 0, bank = 0, turn = 0,
		heading = flat.Magnitude > 0.05 and flat.Unit or Vector3.new(0, 0, -1),
		t0 = os.clock(), extra = {}, trails = {},
		chute = nil, chuteT = nil, closing = nil,
	}
	for _, name in { "Right Arm", "Left Arm", "Right Leg", "Left Leg" } do
		makeTrail(char:FindFirstChild(name), st)
	end
	if st.isLocal then
		root:SetAttribute("SuppressLean", true)
		root:SetAttribute("SuppressBaseAnim", true)
	end
	return st
end

local function destroyState(char: Model, st)
	states[char] = nil
	if st.chute then st.chute:Destroy() end
	for _, x in st.extra do pcall(function() x:Destroy() end) end
	if st.isLocal and st.root.Parent then
		st.root:SetAttribute("SuppressLean", nil)
		st.root:SetAttribute("SuppressBaseAnim", nil)
	end
end

-- Anel de poeira no pouso (só se o chão está perto)
local function landingRing(root: BasePart)
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -12, 0))
	if not hit then return end
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Neon
	p.Color = Color3.fromRGB(235, 240, 245)
	p.Transparency = 0.45
	p.Size = Vector3.new(0.3, 3, 3)
	p.CFrame = CFrame.new(hit.Position + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Parent = Workspace
	local tw = TweenService:Create(p, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.3, 30, 30), Transparency = 1 })
	tw:Play()
	tw.Completed:Connect(function() p:Destroy() end)
end

local function step(char: Model, st, dt: number)
	local root = st.root
	if not root.Parent or not st.torso.Parent then destroyState(char, st) return end
	local phase = char:GetAttribute("DropPhase")
	local on = phase ~= nil

	-- peso da pose: entra e sai suavemente
	local wasOn = st.on
	st.on = on
	st.w = math.clamp(st.w + (on and dt / BLEND_IN or -dt / BLEND_OUT), 0, 1)
	if wasOn and not on then
		if st.chute and not st.closing then st.closing = os.clock() end
		landingRing(root)
	end
	if st.w <= 0 and not on and not st.closing then destroyState(char, st) return end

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
	local diveDeg = math.deg(math.atan2(math.max(-vel.Y, 0), math.max(hs, 1)))
	local tiltT = math.clamp(diveDeg * 0.85 - 10, 0, 50)
	local bankT = math.clamp(st.turn / 2.5, -1, 1) * 26
	st.tilt += (tiltT - st.tilt) * math.min(1, dt * 5)
	st.bank += (bankT - st.bank) * math.min(1, dt * 5)
	st.fall += ((phase == "Freefall" and 1 or 0) - st.fall) * math.min(1, dt * 4.5)
	local f = smooth(st.fall)
	local t = os.clock() - st.t0
	local speedK = math.clamp(vel.Magnitude / 90, 0, 1)

	-- paraquedas (abre com um tranco, fecha ao pousar)
	if phase == "Chute" and not st.chute then
		st.chute = buildChute(st)
		st.chuteT = os.clock()
		if st.isLocal then
			local s = Instance.new("Sound")
			s.SoundId = MovementConfig.sounds.dodge
			s.Volume = 0.8
			s.Parent = SoundService
			s:Play()
			s.Ended:Connect(function() s:Destroy() end)
		end
	end
	if st.chute then
		local k
		if st.closing then
			k = 1 - smooth((os.clock() - st.closing) / 0.3)
			if k <= 0.02 then st.chute:Destroy() st.chute = nil st.closing = nil else st.chute:ScaleTo(math.max(k, 0.05)) end
		else
			k = easeOutBack((os.clock() - st.chuteT) / 0.6)
			st.chute:ScaleTo(math.max(k, 0.05))
		end
		if st.chute then
			local base = root.Position + UP * (9.2 * math.max(k, 0.3))
			local look = CFrame.lookAt(base, base + st.heading)
			local sway = math.sin(t * 1.7) * 0.05
			st.chute:PivotTo(look * CFrame.Angles(math.rad(-8) + sway * 0.6, 0, math.rad(-st.bank * 0.35) + sway))
		end
	end
	for _, tr in st.trails do
		tr.Enabled = phase == "Freefall" and vel.Magnitude > 28
	end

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
	local fallCF = CFrame.fromMatrix(pos, X, Y, Z) * CFrame.Angles(0, math.rad(st.bank), 0)
	local swing = CFrame.Angles(math.sin(t * 1.3) * 0.045, 0, math.sin(t * 0.9 + 1) * 0.06)
	local uprightCF = root.CFrame * swing
	local desired = uprightCF:Lerp(fallCF, f)

	local quiver = math.sin(t * 17) * speedK
	local armAbd = math.rad(lerp(152, 106, f) + quiver * 2.5)
	local armFwd = math.rad(lerp(-4, 12, f))
	local legSpread = math.rad(lerp(5, 13, f))
	local legBack = math.rad(lerp(10, -24, f) + quiver * 2)
	local head = math.rad(lerp(-6, 66, f))
	local targets = {
		root = j.root.C0:Inverse() * root.CFrame:Inverse() * desired * j.root.C1,
		neck = about(j.neck, CFrame.Angles(head, 0, 0)),
		rs = about(j.rs, CFrame.Angles(0, 0, armAbd) * CFrame.Angles(armFwd, 0, 0)),
		ls = about(j.ls, CFrame.Angles(0, 0, -armAbd) * CFrame.Angles(armFwd, 0, 0)),
		rh = about(j.rh, CFrame.Angles(0, 0, legSpread) * CFrame.Angles(legBack, 0, 0)),
		lh = about(j.lh, CFrame.Angles(0, 0, -legSpread) * CFrame.Angles(legBack, 0, 0)),
	}
	for name, target in targets do
		local joint = j[name] :: Motor6D
		joint.Transform = joint.Transform:Lerp(target, w)
	end
end

RunService.PreSimulation:Connect(function(dt)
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

return {}
