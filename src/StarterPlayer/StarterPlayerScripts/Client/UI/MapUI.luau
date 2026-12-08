-- Mapa da partida (embaixo, à direita; M amplia no centro). Vale na QUEDA e na PARTIDA e substitui o minimapa antigo da queda.
-- 2D com um pouco de 3D: visto de cima, mas prédios e montanhas ganham volume (telhado levantado + parede sul), então dá para
-- ler a cidade. Em cima do relevo ficam:
--   • os PODERES no chão (um ponto colorido por poder), lidos de ReplicatedStorage.LootMarkers (o servidor replica a posição de
--     cada orbe; com StreamingEnabled o cliente não enxerga as orbes distantes). Some na hora em que alguém pega.
--   • você (seta virada para onde a câmera olha), a zona segura (anel branco), a PRÓXIMA zona (anel fino) e o gás fora dela.
--   • na queda: a linha e o ponto estimado de pouso (o DropController chama MapUI.SetLanding / ClearLanding).
-- Só desenha. Nada aqui decide regra de jogo.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local MapGrid = require(RS.Shared.Config.MapGrid)
local ZoneConfig = require(RS.Shared.Config.Zone)
local ZoneMath = require(RS.Shared.Utilities.ZoneMath)
local Clock = require(RS.Shared.Utilities.Clock)

local player = Players.LocalPlayer
local zoneFolder = RS:WaitForChild("ZoneState")
local markersFolder = RS:WaitForChild("LootMarkers")

local MapUI = {}

-- cores dos poderes no mapa (as mesmas das orbes no mundo) e nome para a legenda
local POWER_COLORS = {
	Fireball = Color3.fromRGB(255, 120, 50),
	ElectricFist = Color3.fromRGB(110, 185, 255),
	Singularity = Color3.fromRGB(184, 104, 255),
}
local FALLBACK_COLOR = Color3.fromRGB(255, 255, 255)
local GAS_COLOR = Color3.fromRGB(112, 70, 210)
local ACCENT = Color3.fromRGB(120, 200, 255)

local TOUCH = UserInputService.TouchEnabled
local MINI, BIG = (TOUCH and 168 or 230), 600
local PAD_L, PAD_T, SIDE = 0.06, 0.10, 0.88 -- o chão (quadrado) dentro do painel; o espaço de cima é para os prédios "subirem"
local HEIGHT_EXAG = 2.4                      -- quanto a altura é exagerada para o volume aparecer

-- Interface -----------------------------------------------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "MapUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(r, 0)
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

local panel = Instance.new("Frame")
panel.Name = "MapPanel"
panel.BackgroundColor3 = Color3.fromRGB(12, 14, 26)
panel.BorderSizePixel = 0
panel.ClipsDescendants = true
panel.Parent = gui
corner(panel, 0.04)
stroke(panel, ACCENT, 2, 0.3)

local root = Instance.new("Frame") -- quadrado que cobre o painel; tudo dentro usa fração dele
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundTransparency = 1
root.Parent = panel

-- (u, v) = posição no mapa de 0 a 1 (norte = topo, -Z)
local function toUV(p: Vector3): (number, number)
	return math.clamp((p.X + MapGrid.Half) / (2 * MapGrid.Half), 0, 1), math.clamp((p.Z + MapGrid.Half) / (2 * MapGrid.Half), 0, 1)
end

local function toScale(p: Vector3): UDim2
	local u, v = toUV(p)
	return UDim2.fromScale(PAD_L + u * SIDE, PAD_T + v * SIDE)
end

-- relevo: chão em faixas, prédios e montanhas com volume -----------------------------------------------------------------------------

local function shade(c: Color3, k: number): Color3
	return Color3.new(math.clamp(c.R * k, 0, 1), math.clamp(c.G * k, 0, 1), math.clamp(c.B * k, 0, 1))
end

local function rect(color: Color3, x: number, y: number, w: number, h: number, z: number): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.ZIndex = z
	f.Parent = root
	return f
end

local BASE36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local terrainBuilt = false
local function buildTerrain()
	if terrainBuilt then return end
	terrainBuilt = true
	local n = #MapGrid.Rows
	local cw, ch = SIDE / #MapGrid.Rows[1], SIDE / n
	local unit = MapGrid.HeightUnit or 6
	local worldSide = 2 * MapGrid.Half
	for row, line in MapGrid.Rows do
		local hline = MapGrid.Heights and MapGrid.Heights[row]
		local x = 1
		while x <= #line do
			local c = line:sub(x, x)
			local hv = hline and (string.find(BASE36, hline:sub(x, x), 1, true) or 1) - 1 or 0
			local x2 = x
			while x2 < #line and line:sub(x2 + 1, x2 + 1) == c
				and ((hline and (string.find(BASE36, hline:sub(x2 + 1, x2 + 1), 1, true) or 1) - 1 or 0) == hv) do
				x2 += 1
			end
			local color = MapGrid.Colors[c] or MapGrid.Colors.g
			local px, py = PAD_L + (x - 1) * cw, PAD_T + (row - 1) * ch
			local pw = (x2 - x + 1) * cw
			if hv > 0 and (c == "b" or c == "m") then
				-- prédio/montanha: o telhado sobe (altura exagerada) e a parede sul aparece embaixo dele
				local rise = hv * unit * HEIGHT_EXAG / worldSide * SIDE
				local z = 10 + row * 2
				local wall = rect(shade(color, 0.55), px, py + ch - rise, pw, rise + ch * 0.12, z)
				wall.Name = "Wall"
				local roof = rect(shade(color, 1.0 + math.min(hv, 12) * 0.012), px, py - rise, pw, ch, z + 1)
				roof.Name = "Roof"
			else
				local f = rect(color, px - 0.0008, py - 0.0008, pw + 0.0016, ch + 0.0016, 2)
				f.Name = "Ground"
			end
			x = x2 + 1
		end
	end
end

-- zona: gás fora do círculo seguro, anel atual e anel da próxima ----------------------------------------------------------------------------

local function circleFrame(z: number): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundTransparency = 1
	f.ZIndex = z
	f.Visible = false
	f.Parent = root
	corner(f, 0.5)
	return f
end

local gasRing = circleFrame(300) -- o gás é a borda GROSSA dele (desenhada para fora do círculo seguro)
local gasStroke = stroke(gasRing, GAS_COLOR, 1, 0.5)
local zoneRing = circleFrame(304)
stroke(zoneRing, Color3.new(1, 1, 1), 2, 0.05)
local nextRing = circleFrame(303)
stroke(nextRing, Color3.fromRGB(255, 240, 200), 1.2, 0.35)

-- orbes de poder -------------------------------------------------------------------------------------------------------------------

local dots = {} :: { [Instance]: Frame }
local pulse = 0
local dotPx = 9 -- tamanho do ponto (o mapa grande usa maior)

local function addMarker(m: Instance)
	if not m:IsA("Vector3Value") or dots[m] then return end
	local id = m:GetAttribute("PowerId")
	local color = POWER_COLORS[id] or FALLBACK_COLOR
	local d = Instance.new("Frame")
	d.Name = "Orb"
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Position = toScale(m.Value)
	d.Size = UDim2.fromOffset(dotPx, dotPx)
	d.BackgroundColor3 = color
	d.BorderSizePixel = 0
	d.ZIndex = 400
	d.Parent = root
	corner(d, 0.5)
	stroke(d, Color3.new(1, 1, 1), 1.5, 0.05)
	local halo = Instance.new("Frame") -- anel que pulsa em volta: chama o olho para o ponto
	halo.Name = "Halo"
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Position = UDim2.fromScale(0.5, 0.5)
	halo.Size = UDim2.fromScale(2, 2)
	halo.BackgroundTransparency = 1
	halo.ZIndex = 399
	halo.Parent = d
	corner(halo, 0.5)
	stroke(halo, color, 1.5, 0.3)
	dots[m] = d
end

local function removeMarker(m: Instance)
	local d = dots[m]
	if d then
		d:Destroy()
		dots[m] = nil
	end
end

for _, m in markersFolder:GetChildren() do addMarker(m) end
markersFolder.ChildAdded:Connect(addMarker)
markersFolder.ChildRemoved:Connect(removeMarker)

-- você, queda e legenda --------------------------------------------------------------------------------------------------------------------

local arrow = label(root, { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(22, 22), Text = "▲", TextSize = 20,
	TextColor3 = Color3.new(1, 1, 1), ZIndex = 500, TextStrokeTransparency = 0.1 })

local pathLine = Instance.new("Frame")
pathLine.AnchorPoint = Vector2.new(0.5, 0.5)
pathLine.BackgroundColor3 = Color3.fromRGB(255, 200, 80)
pathLine.BackgroundTransparency = 0.25
pathLine.BorderSizePixel = 0
pathLine.ZIndex = 450
pathLine.Visible = false
pathLine.Parent = root

local landMark = Instance.new("Frame")
landMark.AnchorPoint = Vector2.new(0.5, 0.5)
landMark.Size = UDim2.fromOffset(16, 16)
landMark.BackgroundTransparency = 1
landMark.ZIndex = 460
landMark.Visible = false
landMark.Parent = root
corner(landMark, 0.5)
stroke(landMark, Color3.fromRGB(255, 200, 80), 3)
local landDot = Instance.new("Frame")
landDot.AnchorPoint = Vector2.new(0.5, 0.5)
landDot.Position = UDim2.fromScale(0.5, 0.5)
landDot.Size = UDim2.fromOffset(4, 4)
landDot.BackgroundColor3 = Color3.fromRGB(255, 200, 80)
landDot.BorderSizePixel = 0
landDot.ZIndex = 461
landDot.Parent = landMark
corner(landDot, 0.5)

local title = label(panel, { Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(200, 16), TextSize = 11, ZIndex = 600,
	TextXAlignment = Enum.TextXAlignment.Left, Text = "MAPA  •  [M] ampliar", TextStrokeTransparency = 0.2 })
local north = label(panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 5), Size = UDim2.fromOffset(20, 16), TextSize = 12,
	ZIndex = 600, Text = "N", TextColor3 = Color3.fromRGB(255, 220, 140), TextStrokeTransparency = 0.2 })

-- legenda (só no mapa grande)
local legend = Instance.new("Frame")
legend.Name = "Legend"
legend.AnchorPoint = Vector2.new(0, 0)
legend.Size = UDim2.fromOffset(190, 84)
legend.BackgroundColor3 = Color3.fromRGB(10, 12, 22)
legend.BackgroundTransparency = 0.25
legend.BorderSizePixel = 0
legend.ZIndex = 700
legend.Visible = false
legend.Parent = gui
corner(legend, 0.08)
do
	local order = { "Fireball", "ElectricFist", "Singularity" }
	for i, id in order do
		local name = id
		local ok, def = pcall(function() return require(RS.Shared.Config.Powers[id]) end)
		if ok and type(def) == "table" and def.Name then name = def.Name end
		local y = 6 + (i - 1) * 18
		local dot = Instance.new("Frame")
		dot.Position = UDim2.fromOffset(10, y + 4)
		dot.Size = UDim2.fromOffset(9, 9)
		dot.BackgroundColor3 = POWER_COLORS[id]
		dot.BorderSizePixel = 0
		dot.ZIndex = 701
		dot.Parent = legend
		corner(dot, 0.5)
		stroke(dot, Color3.new(1, 1, 1), 1, 0.1)
		label(legend, { Position = UDim2.fromOffset(28, y), Size = UDim2.fromOffset(156, 17), TextSize = 12, ZIndex = 701,
			TextXAlignment = Enum.TextXAlignment.Left, Text = name })
	end
	label(legend, { Position = UDim2.fromOffset(10, 62), Size = UDim2.fromOffset(176, 16), TextSize = 11, ZIndex = 701,
		TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(190, 205, 225),
		Text = "Branco: zona segura  •  Roxo: gás" })
end

-- tamanho / posição ----------------------------------------------------------------------------------------------------------------------

local bigMap = false
local function layout()
	local view = gui.AbsoluteSize
	local s = bigMap and math.clamp(math.min(view.X, view.Y) * 0.82, MINI, BIG) or MINI
	if bigMap then
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		panel.Position = UDim2.fromScale(0.5, 0.46)
	elseif TOUCH then
		panel.AnchorPoint = Vector2.new(1, 0)
		panel.Position = UDim2.new(1, -12, 0, 64) -- toque: embaixo ficam os polegares
	else
		panel.AnchorPoint = Vector2.new(1, 1)
		panel.Position = UDim2.new(1, -18, 1, -18)
	end
	panel.Size = UDim2.fromOffset(s, s)
	title.Text = bigMap and "MAPA  •  [M] reduzir" or "MAPA  •  [M] ampliar"
	-- legenda ao lado do mapa grande (some se a tela for estreita demais)
	local rightEdge = view.X * 0.5 + s * 0.5
	legend.Visible = bigMap and (view.X - rightEdge) > 220
	legend.Position = UDim2.fromOffset(rightEdge + 12, view.Y * 0.46 - s * 0.5)
	arrow.TextSize = bigMap and 28 or 20
	arrow.Size = UDim2.fromOffset(bigMap and 30 or 22, bigMap and 30 or 22)
	panel.ZIndex = bigMap and 2 or 1
	dotPx = bigMap and 13 or 9
	for _, d in dots do d.Size = UDim2.fromOffset(dotPx, dotPx) end
end

function MapUI.SetBig(on: boolean)
	bigMap = on
	layout()
end

function MapUI.IsBig(): boolean
	return bigMap
end

-- queda: o DropController diz de onde para onde você vai pousar ------------------------------------------------------------------------------------
local landing: { From: Vector3, To: Vector3 }? = nil

function MapUI.SetLanding(from: Vector3, to: Vector3)
	landing = { From = from, To = to }
end

function MapUI.ClearLanding()
	landing = nil
	pathLine.Visible = false
	landMark.Visible = false
end

-- estado ---------------------------------------------------------------------------------------------------------------------------------

local function matchShowsMap(): boolean
	local st = Workspace:GetAttribute("MatchState")
	return st == "Drop" or st == "InMatch"
end

local forced = false -- testes
function MapUI.ForceShow(on: boolean)
	forced = on
end

local function readZone()
	if not zoneFolder:GetAttribute("Active") then return nil end
	local s = {
		StartCenter = zoneFolder:GetAttribute("StartCenter"), StartRadius = zoneFolder:GetAttribute("StartRadius"),
		TargetCenter = zoneFolder:GetAttribute("TargetCenter"), TargetRadius = zoneFolder:GetAttribute("TargetRadius"),
		ShrinkStart = zoneFolder:GetAttribute("ShrinkStart"), ShrinkEnd = zoneFolder:GetAttribute("ShrinkEnd"),
		Stage = zoneFolder:GetAttribute("Stage"),
	}
	if not (s.StartCenter and s.TargetCenter and s.StartRadius and s.TargetRadius and s.ShrinkStart and s.ShrinkEnd) then return nil end
	return s
end

local function setCircle(f: Frame, center: Vector3, radius: number)
	local side = radius / MapGrid.Half * SIDE -- diâmetro = 2 * raio / (2 * Half) * SIDE
	f.Position = toScale(center)
	f.Size = UDim2.fromScale(side, side)
	f.Visible = true
end

local function update(dt: number)
	local shown = forced or matchShowsMap()
	if gui.Enabled ~= shown then
		gui.Enabled = shown
		if shown then
			buildTerrain()
			layout()
		else
			MapUI.SetBig(false)
		end
	end
	if not shown then return end

	-- zona
	local s = readZone()
	local center, radius = ZoneConfig.Initial.Center, ZoneConfig.Initial.Radius
	if s then
		center, radius = ZoneMath.Current(s, Clock.Now())
		if s.Stage == "Hold" or s.Stage == "Shrink" then
			setCircle(nextRing, s.TargetCenter, s.TargetRadius)
		else
			nextRing.Visible = false
		end
	else
		nextRing.Visible = false
	end
	setCircle(zoneRing, center, radius)
	setCircle(gasRing, center, radius)
	gasStroke.Thickness = panel.AbsoluteSize.X * 1.6 -- o gás preenche tudo fora do círculo seguro (o painel recorta)

	-- você
	local char = player.Character
	local rootPart = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = Workspace.CurrentCamera
	if rootPart then
		arrow.Visible = true
		arrow.Position = toScale(rootPart.Position)
		if cam then
			local look = cam.CFrame.LookVector
			arrow.Rotation = math.deg(math.atan2(look.X, -look.Z))
		end
	else
		arrow.Visible = false
	end

	-- pouso (queda)
	if landing then
		local sz = panel.AbsoluteSize.X
		local p0, p1 = toScale(landing.From), toScale(landing.To)
		landMark.Position = p1
		landMark.Visible = true
		local dx, dy = (p1.X.Scale - p0.X.Scale) * sz, (p1.Y.Scale - p0.Y.Scale) * sz
		local len = math.sqrt(dx * dx + dy * dy)
		pathLine.Visible = len > 2
		pathLine.Size = UDim2.fromOffset(len, 2)
		pathLine.Position = UDim2.fromScale((p0.X.Scale + p1.X.Scale) / 2, (p0.Y.Scale + p1.Y.Scale) / 2)
		pathLine.Rotation = math.deg(math.atan2(dy, dx))
	end

	-- pulso dos anéis das orbes
	pulse = (pulse + dt * 1.6) % 1
	local grow = 1.7 + pulse * 1.3
	local fade = 0.25 + pulse * 0.75
	for _, d in dots do
		local halo = d:FindFirstChild("Halo") :: Frame?
		if halo then
			halo.Size = UDim2.fromScale(grow, grow)
			local st = halo:FindFirstChildOfClass("UIStroke")
			if st then st.Transparency = fade end
		end
	end
end

RunService.RenderStepped:Connect(update)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not gui.Enabled then return end
	if input.KeyCode == Enum.KeyCode.M then MapUI.SetBig(not bigMap) end
end)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if gui.Enabled then layout() end
end)

-- toque: tocar no mapa amplia/reduz (não há tecla M)
if TOUCH then
	local hit = Instance.new("TextButton")
	hit.BackgroundTransparency = 1
	hit.Text = ""
	hit.Size = UDim2.fromScale(1, 1)
	hit.ZIndex = 800
	hit.Parent = panel
	hit.Activated:Connect(function() MapUI.SetBig(not bigMap) end)
end

return MapUI
