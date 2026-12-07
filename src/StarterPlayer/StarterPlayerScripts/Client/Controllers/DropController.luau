-- Queda: o servidor posiciona e libera (DropControl); o cliente move o próprio personagem escolhendo onde pousar.
--   mouse = direção (a câmera aponta para onde você vai) • W/Shift mergulha • S/Ctrl frena • A/D deslizam de lado • M amplia o mapa
-- Planar é o padrão (alcance máximo); mergulhar chega rápido e perto; frenar fica mais tempo no ar. Sem paraquedas (os jogadores
-- têm poderes): perto do chão a energia das mãos e dos pés amortece a descida sozinha, o "pouso de impacto" (o visual é do
-- DropVisuals, de todos os jogadores, a partir do atributo DropPhase do personagem).
-- Mostra um minimapa com a sua posição, a zona inicial e o ponto estimado de pouso (também marcado no chão por um anel).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")
local Remotes = RS:WaitForChild("Remotes")
local MapGrid = require(RS.Shared.Config.MapGrid)

local player = Players.LocalPlayer
local METERS = 0.28 -- 1 stud = 0.28 m (escala do Roblox)

local active = false
local conn: RBXScriptConnection? = nil
local lv: LinearVelocity? = nil
local att: Attachment? = nil
local guide: Folder? = nil
local diveHeld, brakeHeld = false, false -- botões de toque

-- Interface -----------------------------------------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "DropUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 6
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(parent: Instance, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(r or 0, r and 0 or 8)
	if r then c.CornerRadius = UDim.new(r, 0) end
	c.Parent = parent
	return c
end

local function stroke(parent: Instance, color: Color3, thickness: number, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function label(parent: Instance, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextSize = 14
	for k, v in props do (l :: any)[k] = v end
	l.Parent = parent
	return l
end

-- painel de estado (embaixo, no centro)
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.new(0.5, 0, 0, 84) -- logo abaixo do aviso de estado da partida
panel.Size = UDim2.fromOffset(430, 74)
panel.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
panel.BackgroundTransparency = 0.25
panel.BorderSizePixel = 0
panel.Parent = gui
corner(panel)
stroke(panel, Color3.fromRGB(120, 200, 255), 1.5, 0.5)
local modeLabel = label(panel, { Position = UDim2.fromOffset(14, 6), Size = UDim2.fromOffset(190, 30), TextSize = 22,
	TextXAlignment = Enum.TextXAlignment.Left, Text = "PLANANDO" })
local statsLabel = label(panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 9), Size = UDim2.fromOffset(210, 24),
	TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamMedium, Text = "" })
local hintLabel = label(panel, { Position = UDim2.fromOffset(14, 42), Size = UDim2.new(1, -28, 0, 22), TextSize = 12,
	Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(190, 205, 225), TextXAlignment = Enum.TextXAlignment.Left,
	Text = "Mouse: direção  •  W mergulhar  •  S frear  •  A/D de lado  •  M mapa" })

-- altímetro (lado esquerdo)
local altFrame = Instance.new("Frame")
altFrame.AnchorPoint = Vector2.new(0, 0.5)
altFrame.Position = UDim2.new(0, 22, 0.5, 0)
altFrame.Size = UDim2.fromOffset(12, 260)
altFrame.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
altFrame.BackgroundTransparency = 0.25
altFrame.BorderSizePixel = 0
altFrame.Parent = gui
corner(altFrame, 0.5)
local altFill = Instance.new("Frame")
altFill.AnchorPoint = Vector2.new(0, 1)
altFill.Position = UDim2.fromScale(0, 1)
altFill.Size = UDim2.fromScale(1, 1)
altFill.BackgroundColor3 = Color3.fromRGB(120, 200, 255)
altFill.BorderSizePixel = 0
altFill.Parent = altFrame
corner(altFill, 0.5)
local chuteMark = Instance.new("Frame")
chuteMark.AnchorPoint = Vector2.new(0.5, 0.5)
chuteMark.Size = UDim2.fromOffset(26, 3)
chuteMark.BackgroundColor3 = Color3.fromRGB(255, 170, 60)
chuteMark.BorderSizePixel = 0
chuteMark.Parent = altFrame
local altLabel = label(altFrame, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(1, 8, 0.5, 0), Size = UDim2.fromOffset(70, 20),
	TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Text = "" })
local chuteText = label(altFrame, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(1, 8, 0, 0), Size = UDim2.fromOffset(90, 16),
	TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Color3.fromRGB(255, 190, 100), Text = "amortece" })

-- minimapa (embaixo, à direita; M amplia no centro)
local MINI, BIG = 230, 560
local mapPanel = Instance.new("Frame")
mapPanel.AnchorPoint = Vector2.new(1, 1)
mapPanel.Position = UDim2.new(1, -18, 1, -18)
mapPanel.Size = UDim2.fromOffset(MINI, MINI)
mapPanel.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
mapPanel.BorderSizePixel = 0
mapPanel.ClipsDescendants = true
mapPanel.Parent = gui
corner(mapPanel)
stroke(mapPanel, Color3.fromRGB(120, 200, 255), 2, 0.3)
local mapRoot = Instance.new("Frame")
mapRoot.Size = UDim2.fromScale(1, 1)
mapRoot.BackgroundTransparency = 1
mapRoot.Parent = mapPanel
local mapBuilt = false

local zoneRing = Instance.new("Frame")
zoneRing.AnchorPoint = Vector2.new(0.5, 0.5)
zoneRing.BackgroundTransparency = 1
zoneRing.ZIndex = 5
zoneRing.Parent = mapRoot
corner(zoneRing, 0.5)
stroke(zoneRing, Color3.fromRGB(255, 255, 255), 2, 0.1)

local pathLine = Instance.new("Frame")
pathLine.AnchorPoint = Vector2.new(0.5, 0.5)
pathLine.BackgroundColor3 = Color3.fromRGB(255, 200, 80)
pathLine.BackgroundTransparency = 0.25
pathLine.BorderSizePixel = 0
pathLine.ZIndex = 6
pathLine.Parent = mapRoot

local landMark = Instance.new("Frame")
landMark.AnchorPoint = Vector2.new(0.5, 0.5)
landMark.Size = UDim2.fromOffset(16, 16)
landMark.BackgroundTransparency = 1
landMark.ZIndex = 8
landMark.Parent = mapRoot
corner(landMark, 0.5)
stroke(landMark, Color3.fromRGB(255, 200, 80), 3)
local landDot = Instance.new("Frame")
landDot.AnchorPoint = Vector2.new(0.5, 0.5)
landDot.Position = UDim2.fromScale(0.5, 0.5)
landDot.Size = UDim2.fromOffset(4, 4)
landDot.BackgroundColor3 = Color3.fromRGB(255, 200, 80)
landDot.BorderSizePixel = 0
landDot.ZIndex = 8
landDot.Parent = landMark
corner(landDot, 0.5)

local arrow = label(mapRoot, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(22, 22), Text = "▲", TextSize = 20,
	TextColor3 = Color3.fromRGB(255, 255, 255), ZIndex = 9 })
stroke(arrow, Color3.new(0, 0, 0), 1.5)
local mapTitle = label(mapPanel, { Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(200, 16), TextSize = 11, ZIndex = 10,
	TextXAlignment = Enum.TextXAlignment.Left, Text = "MAPA  •  [M] ampliar" })
stroke(mapTitle, Color3.new(0, 0, 0), 1.2)

-- botões de toque (só em aparelhos de toque)
local function touchButton(text: string, y: number, onDown: boolean, setHeld: (boolean) -> ())
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, -18, 0.5, y)
	b.Size = UDim2.fromOffset(92, 52)
	b.BackgroundColor3 = Color3.fromRGB(14, 18, 28)
	b.BackgroundTransparency = 0.25
	b.Font = Enum.Font.GothamBold
	b.TextSize = 13
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Text = text
	b.AutoButtonColor = false
	b.Visible = UserInputService.TouchEnabled
	b.Parent = gui
	corner(b)
	stroke(b, Color3.fromRGB(120, 200, 255), 1.5, 0.4)
	b.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then setHeld(true) end end)
	b.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then setHeld(false) end end)
end
touchButton("MERGULHAR", -40, true, function(v) diveHeld = v end)
touchButton("FREAR", 24, false, function(v) brakeHeld = v end)

local function buildMap()
	if mapBuilt then return end
	mapBuilt = true
	local n = #MapGrid.Rows
	for row, line in MapGrid.Rows do
		local x = 1
		while x <= #line do
			local c = line:sub(x, x)
			local x2 = x
			while x2 < #line and line:sub(x2 + 1, x2 + 1) == c do x2 += 1 end
			local f = Instance.new("Frame")
			f.BorderSizePixel = 0
			f.BackgroundColor3 = MapGrid.Colors[c] or MapGrid.Colors.g
			f.Position = UDim2.fromScale((x - 1) / #line, (row - 1) / n)
			f.Size = UDim2.fromScale((x2 - x + 1) / #line + 0.0015, 1 / n + 0.0015)
			f.Parent = mapRoot
			x = x2 + 1
		end
	end
end

local bigMap = false
local function setBigMap(on: boolean)
	bigMap = on
	local view = gui.AbsoluteSize
	local s = on and math.clamp(math.min(view.X, view.Y) * 0.8, MINI, BIG) or MINI
	mapPanel.AnchorPoint = on and Vector2.new(0.5, 0.5) or Vector2.new(1, 1)
	mapPanel.Position = on and UDim2.fromScale(0.5, 0.45) or UDim2.new(1, -18, 1, -18)
	mapPanel.Size = UDim2.fromOffset(s, s)
	mapTitle.Text = on and "MAPA  •  [M] reduzir" or "MAPA  •  [M] ampliar"
	arrow.TextSize = on and 26 or 20
end

local function toMap(p: Vector3): UDim2
	local u = math.clamp((p.X + MapGrid.Half) / (2 * MapGrid.Half), 0, 1)
	local v = math.clamp((p.Z + MapGrid.Half) / (2 * MapGrid.Half), 0, 1)
	return UDim2.fromScale(u, v)
end

-- Guia no mundo: anel + coluna no ponto estimado de pouso (só deste jogador) ----------------------------------------------

local ring: Part? = nil
local column: Part? = nil
local function ensureGuide()
	if guide and guide.Parent then return end
	guide = Instance.new("Folder")
	guide.Name = "DropGuide"
	guide.Parent = Workspace
	local function mk(size: Vector3, transparency: number, color: Color3): Part
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = Enum.Material.Neon
		p.Color = color
		p.Transparency = transparency
		p.Size = size
		p.Parent = guide
		return p
	end
	ring = mk(Vector3.new(0.5, 26, 26), 0.35, Color3.fromRGB(255, 200, 80))
	ring.Shape = Enum.PartType.Cylinder
	column = mk(Vector3.new(1.4, 600, 1.4), 0.72, Color3.fromRGB(255, 200, 80))
end

-- Controle -----------------------------------------------------------------------------------------------------------------

local function stop()
	if not active and not conn then return end
	active = false
	gui.Enabled = false
	setBigMap(false)
	if conn then conn:Disconnect() conn = nil end
	if lv then lv:Destroy() lv = nil end
	if att then att:Destroy() att = nil end
	if guide then guide:Destroy() guide = nil ring = nil column = nil end
	player:SetAttribute("MovementLock", nil)
end

local function validNumber(v, lo: number, hi: number): boolean
	return type(v) == "number" and v >= lo and v <= hi
end

local function validCfg(cfg): boolean
	if type(cfg) ~= "table" then return false end
	local m, c = cfg.Modes, cfg.Land
	if type(m) ~= "table" or type(c) ~= "table" then return false end
	for _, k in { "Glide", "Dive", "Brake" } do
		if type(m[k]) ~= "table" or not validNumber(m[k].H, 0, 200) or not validNumber(m[k].V, 0, 200) then return false end
	end
	for _, k in { "Height", "H", "V", "BoostH", "BrakeH", "BrakeV" } do
		if not validNumber(c[k], 0, 2000) then return false end
	end
	return validNumber(cfg.Accel, 1, 500) and validNumber(cfg.Strafe, 0, 1) and validNumber(cfg.Altitude, 10, 5000)
		and validNumber(cfg.Radius, 1, 5000) and typeof(cfg.Center) == "Vector3"
end

local function start(cfg)
	stop()
	if not validCfg(cfg) then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then return end

	buildMap()
	active = true
	gui.Enabled = true
	player:SetAttribute("MovementLock", true)
	zoneRing.Position = toMap(cfg.Center)
	zoneRing.Size = UDim2.fromScale(cfg.Radius / MapGrid.Half, cfg.Radius / MapGrid.Half)
	chuteMark.Position = UDim2.fromScale(0.5, 1 - cfg.Land.Height / cfg.Altitude)
	ensureGuide()

	att = Instance.new("Attachment")
	att.Name = "DropAtt"
	att.Parent = root
	lv = Instance.new("LinearVelocity")
	lv.Name = "DropLV"
	lv.Attachment0 = att
	lv.MaxForce = 1e7
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = Vector3.zero
	lv.Parent = root

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char, guide }
	local vel = Vector3.new(0, 0, 0)
	local lastFwd = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if lastFwd.Magnitude < 0.05 then lastFwd = Vector3.new(0, 0, -1) end
	lastFwd = lastFwd.Unit
	local c = cfg.Land
	local t0 = os.clock()

	conn = RunService.RenderStepped:Connect(function(dt)
		if not root.Parent or hum.Health <= 0 then stop() return end
		local origin = root.Position
		local hit = Workspace:Raycast(origin, Vector3.new(0, -(cfg.Altitude + 600), 0), params)
		local agl = hit and (origin.Y - hit.Position.Y) or origin.Y
		if hit and agl <= 5 then stop() return end -- pousou: devolve o controle (o kit de movimento volta a valer)

		-- direção: para onde a câmera olha (plana)
		local look = Workspace.CurrentCamera.CFrame.LookVector
		local fwd = Vector3.new(look.X, 0, look.Z)
		if fwd.Magnitude < 0.12 then fwd = lastFwd else fwd = fwd.Unit end
		lastFwd = fwd
		local right = fwd:Cross(Vector3.yAxis)

		local dive = UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or diveHeld
		local brake = UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or brakeHeld
		if dive and brake then dive, brake = false, false end
		local strafe = (UserInputService:IsKeyDown(Enum.KeyCode.D) and 1 or 0) - (UserInputService:IsKeyDown(Enum.KeyCode.A) and 1 or 0)

		local chute = agl <= c.Height -- (pouso de impacto: o amortecimento vale de c.Height para baixo)
		local H, V, name, color
		if chute then
			H = dive and c.BoostH or (brake and c.BrakeH or c.H)
			V = brake and c.BrakeV or c.V
			if agl <= 22 then V = math.min(V, 11) end -- nos últimos metros a descida suaviza ainda mais
			name, color = "POUSO", Color3.fromRGB(120, 235, 150)
		else
			local m = dive and cfg.Modes.Dive or (brake and cfg.Modes.Brake or cfg.Modes.Glide)
			H, V = m.H, m.V
			name = dive and "MERGULHO" or (brake and "FREANDO" or "PLANANDO")
			color = dive and Color3.fromRGB(255, 150, 70) or (brake and Color3.fromRGB(255, 220, 90) or Color3.fromRGB(130, 215, 255))
		end
		local horizontal = fwd * H + right * (strafe * H * cfg.Strafe)
		-- limite do mapa: perto da borda da zona inicial não dá para seguir para fora (as montanhas ficam fora da área)
		local off = Vector3.new(origin.X - cfg.Center.X, 0, origin.Z - cfg.Center.Z)
		if off.Magnitude > cfg.Radius * 0.96 then
			local outward = off.Unit
			local out = horizontal:Dot(outward)
			if out > 0 then horizontal -= outward * out end
		end
		local target = horizontal + Vector3.new(0, -V, 0)
		local delta = target - vel
		local step = cfg.Accel * dt
		vel = (delta.Magnitude <= step) and target or (vel + delta.Unit * step)
		if lv then lv.VectorVelocity = vel end

		-- ponto estimado de pouso: resto da descida livre + descida de paraquedas, na direção da câmera
		local freeDrop = math.max(0, agl - c.Height)
		local tFree = V > 0 and freeDrop / math.max(chute and 1e9 or V, 1) or 0
		local travel = (chute and 0 or H * tFree)
			+ (dive and c.BoostH or (brake and c.BrakeH or c.H)) * (math.min(agl, c.Height) / (brake and c.BrakeV or c.V))
		local landFlat = origin + fwd * travel
		local offL = Vector3.new(landFlat.X - cfg.Center.X, 0, landFlat.Z - cfg.Center.Z)
		if offL.Magnitude > cfg.Radius * 0.96 then
			local c0 = Vector3.new(cfg.Center.X, landFlat.Y, cfg.Center.Z)
			landFlat = c0 + offL.Unit * cfg.Radius * 0.96
		end
		local gh = Workspace:Raycast(Vector3.new(landFlat.X, origin.Y + 50, landFlat.Z), Vector3.new(0, -(cfg.Altitude + 700), 0), params)
		local landPos = Vector3.new(landFlat.X, gh and gh.Position.Y or 0, landFlat.Z)
		if ring and column then
			local pulse = 1 + 0.08 * math.sin((os.clock() - t0) * 5)
			ring.CFrame = CFrame.new(landPos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			ring.Size = Vector3.new(0.5, 26 * pulse, 26 * pulse)
			column.CFrame = CFrame.new(landPos + Vector3.new(0, 300, 0))
		end

		-- interface
		modeLabel.Text = name
		modeLabel.TextColor3 = color
		local speed = vel.Magnitude
		statsLabel.Text = ("%d m  •  %d km/h"):format(math.floor(agl * METERS), math.floor(speed * METERS * 3.6))
		altFill.Size = UDim2.fromScale(1, math.clamp(agl / cfg.Altitude, 0, 1))
		altFill.BackgroundColor3 = color
		altLabel.Text = ("%d m"):format(math.floor(agl * METERS))
		altLabel.Position = UDim2.new(1, 8, 1 - math.clamp(agl / cfg.Altitude, 0, 1), 0)
		local p0, p1 = toMap(origin), toMap(landPos)
		arrow.Position = p0
		arrow.Rotation = math.deg(math.atan2(fwd.X, -fwd.Z))
		landMark.Position = p1
		local sz = mapPanel.AbsoluteSize.X
		local dx, dy = (p1.X.Scale - p0.X.Scale) * sz, (p1.Y.Scale - p0.Y.Scale) * sz
		local len = math.sqrt(dx * dx + dy * dy)
		pathLine.Visible = len > 2
		pathLine.Size = UDim2.fromOffset(len, 2)
		pathLine.Position = UDim2.fromScale((p0.X.Scale + p1.X.Scale) / 2, (p0.Y.Scale + p1.Y.Scale) / 2)
		pathLine.Rotation = math.deg(math.atan2(dy, dx))
	end)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not active then return end
	if input.KeyCode == Enum.KeyCode.M then setBigMap(not bigMap) end
end)

Remotes:WaitForChild("DropControl").OnClientEvent:Connect(function(isActive, cfg)
	if isActive then start(cfg) else stop() end
end)

return {}
