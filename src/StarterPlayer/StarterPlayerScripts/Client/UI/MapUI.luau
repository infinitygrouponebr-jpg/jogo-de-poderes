-- Mapa da partida (embaixo, à direita; M amplia no centro). Vale na QUEDA e na PARTIDA e substitui o minimapa antigo da queda.
-- 2D com um pouco de 3D: visto de cima, mas prédios e montanhas ganham volume (telhado levantado + parede sul), então dá para
-- ler a cidade. Em cima do relevo ficam:
--   • os PODERES no chão (um ponto colorido por poder), lidos de ReplicatedStorage.LootMarkers (o servidor replica a posição de
--     cada orbe; com StreamingEnabled o cliente não enxerga as orbes distantes). Some na hora em que alguém pega.
--   • ALERTAS DE COLETA (ReplicatedStorage.LootAlerts): quem segura F numa orbe fica exposto para todos, num ponto vermelho piscando,
--     e o ponto continua um tempo depois da coleta (laranja, apagando).
--   • você (bolinha ciano com a ponta virada para onde a câmera olha) e o GÁS. De propósito NÃO há marca de zona segura nem da próxima
--     zona: só o gás aparece, e cada jogador descobre para onde fugir.
--   • na queda: a linha e o ponto estimado de pouso (o DropController chama MapUI.SetLanding / ClearLanding).
-- Só desenha. Nada aqui decide regra de jogo.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local MapGrid = require(RS.Shared.Config.MapGrid)
local LootConfig = require(RS.Shared.Config.Loot)
local Keybinds = require(script.Parent.Parent.Keybinds)
local LayoutManager = require(script.Parent.LayoutManager)
local ZoneMath = require(RS.Shared.Utilities.ZoneMath)
local Clock = require(RS.Shared.Utilities.Clock)

local player = Players.LocalPlayer
local zoneFolder = RS:WaitForChild("ZoneState")
local markersFolder = RS:WaitForChild("LootMarkers")
local alertsFolder = RS:WaitForChild("LootAlerts")

local MapUI = {}

-- cores dos poderes no mapa (as mesmas das orbes no mundo) e nome para a legenda
local POWER_COLORS = {
	Fireball = Color3.fromRGB(255, 120, 50),
	ElectricFist = Color3.fromRGB(110, 185, 255),
	Singularity = Color3.fromRGB(184, 104, 255),
	Swap = Color3.fromRGB(70, 255, 170), -- (verde-menta: o ciano do mapa é "você")
	Chain = Color3.fromRGB(255, 80, 100),
}
local FALLBACK_COLOR = Color3.fromRGB(255, 255, 255)
local CRATE_COLOR = Color3.fromRGB(255, 205, 90) -- caixas de suprimentos
local GAS_COLOR = Color3.fromRGB(112, 70, 210)
local ACCENT = Color3.fromRGB(120, 200, 255)

local TOUCH = UserInputService.TouchEnabled
local BIG = 600
-- tamanho do mapa pequeno: no PC 230 px; no celular/tablet ~30% do lado menor da tela (110 a 170 px), para não tapar a visão
local function miniSize(view: Vector2): number
	if TOUCH then return math.clamp(math.min(view.X, view.Y) * 0.3, 110, 170) end
	return math.clamp(math.min(view.X, view.Y) * 0.42, 150, 230)
end
local MINI = TOUCH and 130 or 230 -- (só o piso do mapa grande)
local PAD_L, PAD_T, SIDE = 0.06, 0.10, 0.88 -- o chão (quadrado) dentro do painel; o espaço de cima é para os prédios "subirem"
local HEIGHT_EXAG = 2.4                      -- quanto a altura é exagerada para o volume aparecer

-- Interface -----------------------------------------------------------------------------------------------------------------

local gui = Instance.new("ScreenGui")
gui.Name = "MapUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Enabled = false
gui.IgnoreGuiInset = true -- (mesmo espaço do HUD e da engrenagem: o editor de layout e o posicionamento ao lado da engrenagem contam com isso)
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

-- O mapa pequeno fica dentro de um suporte transparente: é o suporte que o editor de layout move e redimensiona (LayoutManager).
-- Ao ampliar (M), o painel sai do suporte e vai para o centro da tela.
local holder = Instance.new("Frame")
holder.Name = "MapHolder"
holder.BackgroundTransparency = 1
holder.BorderSizePixel = 0
holder.Size = UDim2.fromOffset(230, 230)
holder.Parent = gui
panel.Parent = holder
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

local gasRing = circleFrame(300) -- o gás é a borda GROSSA dele (desenhada para fora do círculo que ainda não é gás)
local gasStroke = stroke(gasRing, GAS_COLOR, 1, 0.5)

-- orbes de poder -------------------------------------------------------------------------------------------------------------------

local dots = {} :: { [Instance]: Frame }
local pulse = 0
local dotPx = 6 -- tamanho do ponto (o mapa grande usa maior); pequeno de propósito: o mapa fica limpo
local MINI_DOT = TOUCH and 3 or 4 -- no mapa pequeno os pontos são mínimos (são ~100 marcadores num painel de 110 a 230 px; maiores escondiam você)

local function addMarker(m: Instance)
	if not m:IsA("Vector3Value") or dots[m] then return end
	local id = m:GetAttribute("PowerId")
	local crate = m:GetAttribute("Kind") == "Crate" -- caixa de suprimentos: ponto dourado quadrado, não confunde com orbe de poder
	local color = crate and CRATE_COLOR or (POWER_COLORS[id] or FALLBACK_COLOR)
	local d = Instance.new("Frame")
	d.Name = crate and "Crate" or "Orb"
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Position = toScale(m.Value)
	d.Size = UDim2.fromOffset(dotPx, dotPx)
	d.BackgroundColor3 = color
	d.BackgroundTransparency = 0.2 -- (nasce no estado do mapa pequeno; layout() ajusta ao ampliar)
	d.BorderSizePixel = 0
	d.ZIndex = 400
	d.Parent = root
	corner(d, crate and 0.2 or 0.5)
	stroke(d, Color3.new(1, 1, 1), 1, 0.15).Enabled = false
	local halo = Instance.new("Frame") -- anel que pulsa em volta: chama o olho para o ponto
	halo.Name = "Halo"
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Position = UDim2.fromScale(0.5, 0.5)
	halo.Size = UDim2.fromScale(2, 2)
	halo.BackgroundTransparency = 1
	halo.Visible = false -- só no mapa grande (layout/update ligam); no pequeno os anéis poluem
	halo.ZIndex = 399
	halo.Parent = d
	corner(halo, 0.5)
	stroke(halo, color, 1, 0.5)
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

-- alertas de coleta: quem canaliza fica exposto, piscando; depois da coleta o ponto fica um tempo ---------------------------------------------------

local ALERT_RED = Color3.fromRGB(255, 56, 64)
local ALERT_ORANGE = Color3.fromRGB(255, 160, 50)
local alerts = {} :: { [Instance]: { Dot: Frame, Ring: Frame, Mark: TextLabel } }

local function addAlert(a: Instance)
	if not a:IsA("Vector3Value") or alerts[a] then return end
	local d = Instance.new("Frame")
	d.Name = "Alert"
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Position = toScale(a.Value)
	d.Size = UDim2.fromOffset(dotPx * 1.7, dotPx * 1.7)
	d.BackgroundColor3 = ALERT_RED
	d.BorderSizePixel = 0
	d.ZIndex = 450
	d.Parent = root
	corner(d, 0.5)
	stroke(d, Color3.new(1, 1, 1), 1.5, 0)
	local ring = Instance.new("Frame") -- anel que se abre a cada piscada
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(2, 2)
	ring.BackgroundTransparency = 1
	ring.ZIndex = 449
	ring.Parent = d
	corner(ring, 0.5)
	stroke(ring, ALERT_RED, 2, 0.3)
	local mark = label(d, { Size = UDim2.fromScale(1, 1), Text = "!", TextSize = 10, ZIndex = 451, TextScaled = true, TextColor3 = Color3.new(1, 1, 1) })
	alerts[a] = { Dot = d, Ring = ring, Mark = mark }
end

local function removeAlert(a: Instance)
	local x = alerts[a]
	if x then
		x.Dot:Destroy()
		alerts[a] = nil
	end
end

for _, a in alertsFolder:GetChildren() do addAlert(a) end
alertsFolder.ChildAdded:Connect(addAlert)
alertsFolder.ChildRemoved:Connect(removeAlert)

local function updateAlerts(now: number)
	local px = dotPx * 1.7
	for a, x in alerts do
		local state = a:GetAttribute("State")
		local color, dotT, ringT, ringScale
		if state == "Channel" then
			-- piscada rápida: o ponto acende e apaga e o anel se abre
			local ph = (now * 3) % 1
			color = ALERT_RED
			dotT = ph < 0.5 and 0 or 0.65
			ringScale, ringT = 1.3 + ph * 2.4, 0.1 + ph * 0.9
		else
			-- depois da coleta (ou de largar): piscada lenta, laranja, e vai apagando até sumir
			local total = state == "Done" and LootConfig.Orb.AlertDoneSeconds or LootConfig.Orb.AlertCancelSeconds
			local ended = a:GetAttribute("EndedAt")
			local left = type(ended) == "number" and math.clamp((ended + total - Clock.Now()) / total, 0, 1) or 0
			local ph = (now * 1.2) % 1
			color = ALERT_ORANGE
			dotT = math.clamp((1 - left) * 0.7 + (ph < 0.5 and 0 or 0.25), 0, 0.95)
			ringScale, ringT = 1.4 + ph * 1.2, math.clamp(0.4 + ph * 0.6 + (1 - left) * 0.4, 0, 1)
		end
		x.Dot.BackgroundColor3 = color
		x.Dot.BackgroundTransparency = dotT
		x.Dot.Size = UDim2.fromOffset(px, px)
		x.Mark.TextTransparency = dotT
		x.Ring.Size = UDim2.fromScale(ringScale, ringScale)
		local st = x.Ring:FindFirstChildOfClass("UIStroke")
		if st then
			st.Color = color
			st.Transparency = ringT
		end
	end
end

-- você, queda e legenda --------------------------------------------------------------------------------------------------------------------

-- indicador do jogador: bolinha ciano com borda branca e uma ponta (losango) virada para onde a câmera olha, mais um anel que pulsa.
-- (é um Frame que gira inteiro em volta do centro; antes era o texto "▲", que girava torto e ficava com uma caixa em volta)
local me = Instance.new("Frame")
me.Name = "Me"
me.AnchorPoint = Vector2.new(0.5, 0.5)
me.Size = UDim2.fromOffset(30, 30)
me.BackgroundTransparency = 1
me.ZIndex = 500
me.Visible = false
me.Parent = root
local meScale = Instance.new("UIScale")
meScale.Parent = me
local mePulse = Instance.new("Frame")
mePulse.Name = "Pulse"
mePulse.AnchorPoint = Vector2.new(0.5, 0.5)
mePulse.Position = UDim2.fromScale(0.5, 0.5)
mePulse.Size = UDim2.fromScale(0.6, 0.6)
mePulse.BackgroundTransparency = 1
mePulse.ZIndex = 500
mePulse.Parent = me
corner(mePulse, 0.5)
local mePulseStroke = stroke(mePulse, Color3.fromRGB(90, 225, 255), 2, 0.3)
local meTip = Instance.new("Frame") -- a ponta: um quadrado girado 45 graus, na frente da bolinha
meTip.Name = "Tip"
meTip.AnchorPoint = Vector2.new(0.5, 0.5)
meTip.Position = UDim2.fromScale(0.5, 0.17)
meTip.Size = UDim2.fromOffset(11, 11)
meTip.Rotation = 45
meTip.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
meTip.BorderSizePixel = 0
meTip.ZIndex = 501
meTip.Parent = me
stroke(meTip, Color3.fromRGB(10, 20, 40), 1.5, 0)
local meDot = Instance.new("Frame")
meDot.Name = "Dot"
meDot.AnchorPoint = Vector2.new(0.5, 0.5)
meDot.Position = UDim2.fromScale(0.5, 0.5)
meDot.Size = UDim2.fromOffset(12, 12)
meDot.BackgroundColor3 = Color3.fromRGB(70, 215, 255)
meDot.BorderSizePixel = 0
meDot.ZIndex = 502
meDot.Parent = me
corner(meDot, 0.5)
stroke(meDot, Color3.new(1, 1, 1), 1.5, 0)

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

local title = label(panel, { Position = UDim2.fromOffset(6, 3), Size = UDim2.fromOffset(120, 14), TextSize = 10, ZIndex = 600,
	TextXAlignment = Enum.TextXAlignment.Left, Text = "", TextStrokeTransparency = 0.2 })
local north = label(panel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 3), Size = UDim2.fromOffset(16, 14), TextSize = 10,
	ZIndex = 600, Text = "N", TextColor3 = Color3.fromRGB(255, 220, 140), TextStrokeTransparency = 0.2 })

-- legenda (só no mapa grande)
local legend = Instance.new("Frame")
legend.Name = "Legend"
legend.AnchorPoint = Vector2.new(0, 0)
legend.Size = UDim2.fromOffset(176, 136)
legend.BackgroundColor3 = Color3.fromRGB(10, 12, 22)
legend.BackgroundTransparency = 0.25
legend.BorderSizePixel = 0
legend.ZIndex = 700
legend.Visible = false
legend.Parent = gui
corner(legend, 0.08)
do
	local order = { "Fireball", "ElectricFist", "Singularity", "Swap", "Chain" }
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
	label(legend, { Position = UDim2.fromOffset(10, 80), Size = UDim2.fromOffset(176, 16), TextSize = 11, ZIndex = 701,
		TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(190, 205, 225),
		Text = "Roxo: gás  •  Ciano: você" })
	local ad = Instance.new("Frame")
	ad.Position = UDim2.fromOffset(10, 104)
	ad.Size = UDim2.fromOffset(9, 9)
	ad.BackgroundColor3 = ALERT_RED
	ad.BorderSizePixel = 0
	ad.ZIndex = 701
	ad.Parent = legend
	corner(ad, 0.5)
	stroke(ad, Color3.new(1, 1, 1), 1, 0.1)
	label(legend, { Position = UDim2.fromOffset(28, 100), Size = UDim2.fromOffset(156, 17), TextSize = 12, ZIndex = 701,
		TextXAlignment = Enum.TextXAlignment.Left, Text = "Alguém coletando" })
end

-- tamanho / posição ----------------------------------------------------------------------------------------------------------------------

local bigMap = false

-- retângulo da engrenagem (fixa, canto superior direito): no toque o mapa fica logo ao lado dela
local function gearRect(): (Vector2?, Vector2?)
	local sg = player.PlayerGui:FindFirstChild("SettingsButton")
	local g = sg and sg:FindFirstChild("Gear")
	if g and g:IsA("GuiObject") and g.AbsoluteSize.X > 0 then return g.AbsolutePosition, g.AbsoluteSize end
	return nil, nil
end

-- posição padrão do mapa pequeno (centro, em fração da tela). PC: canto inferior direito. Toque: no topo, à esquerda da
-- engrenagem (alinhado ao topo dela, com folga), em vez de embaixo (polegares) ou em cima dela.
local function defaultMapFrac(vp: Vector2): Vector2
	local w = miniSize(vp)
	if TOUCH then
		local gp, gs = gearRect()
		local right, top
		if gp and gs then
			right, top = gp.X - 10, gp.Y
		else
			right, top = vp.X * 0.965 - 40, vp.Y * 0.15 - 26
		end
		return Vector2.new((right - w / 2) / vp.X, (top + w / 2) / vp.Y)
	end
	return Vector2.new((vp.X - 18 - w / 2) / vp.X, (vp.Y - 18 - w / 2) / vp.Y)
end

local function updateTitle()
	local hint = TOUCH and "" or ("  [" .. Keybinds.Label("Map") .. "]")
	title.Text = bigMap and ("MAPA" .. hint .. " reduzir") or (TOUCH and "" or ("MAPA" .. hint))
	title.Visible = bigMap or not TOUCH
end

local function layout()
	local view = gui.AbsoluteSize
	if bigMap then
		local s = math.clamp(math.min(view.X, view.Y) * 0.82, MINI, BIG)
		panel.Parent = gui
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		panel.Position = UDim2.fromScale(0.5, 0.46)
		panel.Size = UDim2.fromOffset(s, s)
		-- legenda ao lado do mapa grande (some se a tela for estreita demais)
		local rightEdge = view.X * 0.5 + s * 0.5
		legend.Visible = (view.X - rightEdge) > 200
		legend.Position = UDim2.fromOffset(rightEdge + 12, view.Y * 0.46 - s * 0.5)
	else
		local w = miniSize(view)
		holder.Size = UDim2.fromOffset(w, w)
		panel.Parent = holder
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		panel.Position = UDim2.fromScale(0.5, 0.5)
		panel.Size = UDim2.fromScale(1, 1)
		legend.Visible = false
	end
	holder.Visible = not bigMap
	updateTitle()
	meScale.Scale = bigMap and 1.1 or (TOUCH and 0.95 or 0.8) -- no pequeno você é maior que qualquer ponto
	panel.ZIndex = bigMap and 2 or 1
	dotPx = bigMap and 8 or MINI_DOT
	for _, d in dots do
		d.Size = UDim2.fromOffset(dotPx, dotPx)
		d.BackgroundTransparency = bigMap and 0 or 0.2
		local st = d:FindFirstChildOfClass("UIStroke")
		if st then st.Enabled = bigMap end -- a borda branca só no mapa grande (no pequeno ela engole o ponto)
		local halo = d:FindFirstChild("Halo")
		if halo then halo.Visible = bigMap end
	end
end

LayoutManager.Register("Map", holder, "Mapa", function(vp)
	return defaultMapFrac(vp)
end)

function MapUI.SetBig(on: boolean)
	if on and LayoutManager.Editing then return end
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
local editing = false -- no editor de layout o mapa aparece (mesmo fora da partida) para poder ser movido/redimensionado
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
	local shown = forced or editing or matchShowsMap()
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

	-- gás: só aparece com a zona ativa (na queda, antes do gás, não há nada para mostrar)
	local s = readZone()
	if s then
		local center, radius = ZoneMath.Current(s, Clock.Now())
		setCircle(gasRing, center, radius)
		gasStroke.Thickness = panel.AbsoluteSize.X * 1.6 -- o gás preenche tudo fora do círculo (o painel recorta)
	else
		gasRing.Visible = false
	end

	-- você
	local char = player.Character
	local rootPart = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = Workspace.CurrentCamera
	if rootPart and rootPart.Parent then
		me.Visible = true
		me.Position = toScale(rootPart.Position)
		if cam then
			local look = cam.CFrame.LookVector
			if look.X * look.X + look.Z * look.Z > 0.0004 then -- câmera quase vertical: mantém a última direção
				me.Rotation = math.deg(math.atan2(look.X, -look.Z))
			end
		end
		local pp = (os.clock() * 1.4) % 1
		mePulse.Size = UDim2.fromScale(0.6 + pp * 0.9, 0.6 + pp * 0.9)
		mePulseStroke.Transparency = 0.2 + pp * 0.8
	else
		me.Visible = false
	end

	updateAlerts(os.clock())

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
	local fade = 0.55 + pulse * 0.45
	for _, d in dots do
		local halo = d:FindFirstChild("Halo") :: Frame?
		if halo then
			halo.Visible = bigMap
			halo.Size = UDim2.fromScale(grow, grow)
			local st = halo:FindFirstChildOfClass("UIStroke")
			if st then st.Transparency = fade end
		end
	end
end

RunService.RenderStepped:Connect(update)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not gui.Enabled then return end
	if Keybinds.Matches("Map", input) then MapUI.SetBig(not bigMap) end
end)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	if gui.Enabled then layout() end
end)

Keybinds.Changed:Connect(function(id)
	if id == nil or id == "Map" then updateTitle() end
end)
LayoutManager.EditingChanged:Connect(function(on)
	editing = on
	if on then MapUI.SetBig(false) end
	-- (o mapa só aparece na partida: no editor ele é mostrado para poder ser movido e redimensionado)
	gui.Enabled = on or forced or matchShowsMap()
	if gui.Enabled then
		buildTerrain()
		layout()
	end
end)

-- a engrenagem nasce depois deste módulo e muda de lugar com a tela: o mapa (toque) acompanha
task.spawn(function()
	local sg = player:WaitForChild("PlayerGui"):WaitForChild("SettingsButton", 30)
	local g = sg and sg:WaitForChild("Gear", 10)
	if not g then return end
	task.defer(LayoutManager.Reapply)
	g:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() task.defer(LayoutManager.Reapply) end)
	g:GetPropertyChangedSignal("AbsolutePosition"):Connect(function() task.defer(LayoutManager.Reapply) end)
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
