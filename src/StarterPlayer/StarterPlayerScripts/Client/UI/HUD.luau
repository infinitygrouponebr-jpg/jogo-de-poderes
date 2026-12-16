-- HUD principal: vida, energia, 3 slots de poder (ícone, recarga, nível, XP), estado da partida e feed.
-- Só lê estado; nunca decide lógica.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Clock = require(RS.Shared.Utilities.Clock)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Icons = require(RS.Shared.Config.Icons)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local CastController = require(script.Parent.Parent.Controllers.CastController)
local Settings = require(script.Parent.Parent.Settings)
local Keybinds = require(script.Parent.Parent.Keybinds)
local LootConfig = require(RS.Shared.Config.Loot)
local ConsumableController = require(script.Parent.Parent.Controllers.ConsumableController)
local CapsuleIcon = require(script.Parent.CapsuleIcon)
local LayoutManager = require(script.Parent.LayoutManager)
local TouchStyle = require(script.Parent.TouchStyle)
local SwapVFX = require(script.Parent.Parent.VFX.SwapVFX)
local Remotes = RS:WaitForChild("Remotes")

local player = Players.LocalPlayer
local HUD = {}

local CATEGORY_COLOR = {
	Mobility = Color3.fromRGB(80, 220, 255), Control = Color3.fromRGB(150, 130, 255),
	Attack = Color3.fromRGB(255, 130, 50), Defense = Color3.fromRGB(90, 230, 130),
}
local EMPTY_COLOR = Color3.fromRGB(80, 80, 95)
local SLOT_BG = Color3.fromRGB(26, 26, 36)
local SLOT_BG_NO_ENERGY = Color3.fromRGB(48, 28, 30)

local function make(class: string, props: { [string]: any }, parent: Instance?)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end

local IS_TOUCH = Settings.IsTouch
local gui = make("ScreenGui", { Name = "HUD", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5 }, player:WaitForChild("PlayerGui"))
local scale = make("UIScale", {}, gui)

local function updateScale()
	local v = gui.AbsoluteSize
	scale.Scale = math.clamp(math.min(v.X / 900, v.Y / 600), 0.6, 1.3)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
updateScale()

-- Barra inferior ---------------------------------------------------------------
-- vida + energia (móvel)
local bottom = make("Frame", {
	Name = "Vitals", Size = UDim2.fromOffset(330, 48), BackgroundTransparency = 1,
}, gui)
LayoutManager.Register("Vitals", bottom, "Vida e energia", function(vp, s, inset)
	if IS_TOUCH then -- toque: topo esquerdo, abaixo da barra do Roblox (a parte de baixo é dos polegares)
		return Vector2.new((14 + 165 * s) / vp.X, ((inset or 0) + 10 + 24 * s) / vp.Y)
	end
	return Vector2.new(0.5, 0.945)
end)

local function bar(name: string, y: number, h: number, color: Color3, iconKey: string)
	local back = make("Frame", { Name = name, Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(330, h),
		BackgroundColor3 = Color3.fromRGB(16, 16, 22), BorderSizePixel = 0 }, bottom)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, back)
	make("UIStroke", { Color = Color3.fromRGB(60, 60, 75), Thickness = 1 }, back)
	local fill = make("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BorderSizePixel = 0 }, back)
	make("UICorner", { CornerRadius = UDim.new(0, 6) }, fill)
	make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)) }, fill)
	make("ImageLabel", { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0), Size = UDim2.fromOffset(h - 4, h - 4),
		BackgroundTransparency = 1, Image = Icons.Get(iconKey), ImageColor3 = Color3.new(1, 1, 1), ZIndex = 3 }, back)
	local label = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = h - 6, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.6, Text = "", ZIndex = 3 }, back)
	return fill, label
end
local healthFill, healthLabel = bar("Health", 0, 18, Color3.fromRGB(225, 60, 75), "Heart")
local energyFill, energyLabel = bar("Energy", 22, 14, Color3.fromRGB(70, 150, 255), "Lightning")
-- stamina (esquiva, dash no ar, pulo duplo, bloqueio): atributo "Stamina" do personagem, dado pelo servidor
local staminaFill = bar("Stamina", 40, 8, Color3.fromRGB(255, 205, 70), "TouchDodge")
do
	local back = staminaFill.Parent :: Frame
	local icon = back:FindFirstChild("Icon"); if icon then icon:Destroy() end
	local shown = 1
	game:GetService("RunService").RenderStepped:Connect(function(dt)
		local char = player.Character
		local v, max = char and char:GetAttribute("Stamina"), char and char:GetAttribute("StaminaMax")
		local f = (type(v) == "number" and type(max) == "number" and max > 0) and math.clamp(v / max, 0, 1) or 1
		shown += (f - shown) * math.min(1, dt * 14)
		staminaFill.Size = UDim2.fromScale(shown, 1)
		staminaFill.BackgroundColor3 = f < 0.25 and Color3.fromRGB(255, 110, 70) or Color3.fromRGB(255, 205, 70)
	end)
end

local slotUI = {}
-- posições padrão dos poderes: em toque, em arco ao redor do botão de pulo; no PC, fileira central
local TOUCH_SLOT_DEFAULT = { Vector2.new(0.886, 0.655), Vector2.new(0.818, 0.69), Vector2.new(0.77, 0.82) }
local SLOT_W, SLOT_H = 100, 92
if IS_TOUCH then SLOT_W, SLOT_H = 68, 68 end
for i = 1, 3 do
	local btn = make("TextButton", {
		Name = "Slot" .. i, Size = UDim2.fromOffset(SLOT_W, SLOT_H),
		BackgroundColor3 = SLOT_BG, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ClipsDescendants = true,
	}, gui)
	make("UICorner", { CornerRadius = IS_TOUCH and UDim.new(0.5, 0) or UDim.new(0, 10) }, btn)
	LayoutManager.Register("Slot" .. i, btn, "Poder " .. i, function(vp, s)
		if IS_TOUCH then return TouchStyle.Frac("Slot" .. i, vp) end
		return Vector2.new(0.5 + (i - 2) * 0.075, 0.83)
	end)
	local stroke = make("UIStroke", { Color = EMPTY_COLOR, Thickness = IS_TOUCH and 2.5 or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, btn)
	if IS_TOUCH then
		TouchStyle.Fit(btn, "Slot" .. i)
		btn.BackgroundTransparency = 0.3
		make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 155, 170)) }, btn)
		local ps = make("UIScale", { Name = "PressScale" }, btn)
		btn.InputBegan:Connect(function(io) if io.UserInputType == Enum.UserInputType.Touch then TouchStyle.Press(btn, true) end end)
		btn.InputEnded:Connect(function(io) if io.UserInputType == Enum.UserInputType.Touch then TouchStyle.Press(btn, false) end end)
	end

	-- ícone do poder (tingido pela categoria)
	local icon = make("ImageLabel", { Name = "PowerIcon", AnchorPoint = Vector2.new(0.5, IS_TOUCH and 0.5 or 0), Position = IS_TOUCH and UDim2.fromScale(0.5, 0.5) or UDim2.new(0.5, 0, 0, 12),
		Size = IS_TOUCH and UDim2.fromScale(0.56, 0.56) or UDim2.fromOffset(40, 40),
		BackgroundTransparency = 1, Image = Icons.Get("Lock"), ImageColor3 = EMPTY_COLOR, ImageTransparency = 0.4, ZIndex = 2 }, btn)

	-- tecla (canto superior esquerdo)
	local keycap = make("Frame", { Name = "Keycap", Position = UDim2.fromOffset(5, 5), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = Color3.fromRGB(10, 10, 16), BorderSizePixel = 0, ZIndex = 3, Visible = not IS_TOUCH }, btn)
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, keycap)
	local keyText = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 13,
		TextColor3 = Color3.fromRGB(220, 220, 230), Text = Keybinds.Label("Cast" .. i), ZIndex = 4, TextScaled = true }, keycap)
	make("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 7 }, keyText)
	Keybinds.Changed:Connect(function() keyText.Text = Keybinds.Label("Cast" .. i) end) -- (troca de tecla nas configurações)

	-- nível (canto superior direito, com estrela)
	local levelBadge = make("Frame", { Name = "LevelBadge", AnchorPoint = IS_TOUCH and Vector2.new(0.5, 1) or Vector2.new(1, 0), Position = IS_TOUCH and UDim2.new(0.5, 0, 1, -7) or UDim2.new(1, -5, 0, 5), Size = UDim2.fromOffset(44, 18),
		BackgroundColor3 = Color3.fromRGB(10, 10, 16), BorderSizePixel = 0, ZIndex = 3, Visible = false }, btn)
	make("UICorner", { CornerRadius = UDim.new(0, 5) }, levelBadge)
	make("ImageLabel", { Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(12, 12), BackgroundTransparency = 1, Image = Icons.Get("Star"),
		ImageColor3 = Color3.fromRGB(255, 220, 90), ZIndex = 4 }, levelBadge)
	local level = make("TextLabel", { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -18, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 11, TextColor3 = Color3.fromRGB(255, 220, 120), Text = "", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 4 }, levelBadge)

	local name = make("TextLabel", { Size = UDim2.new(1, -8, 0, 22), Position = UDim2.fromOffset(4, 54), BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = Color3.new(1, 1, 1), TextWrapped = true, Text = "Vazio", ZIndex = 2, Visible = not IS_TOUCH }, btn)

	-- recarga e XP
	local cd = make("Frame", { Name = "Cooldown", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0, ZIndex = 5 }, btn)
	local cdText = make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = IS_TOUCH and 18 or 22, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.5, Text = "", ZIndex = 6 }, btn)
	local xpBack = make("Frame", { Name = "XPBack", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -6), Size = UDim2.new(1, -16, 0, 5),
		BackgroundColor3 = Color3.fromRGB(12, 12, 18), BorderSizePixel = 0, ZIndex = 4, Visible = not IS_TOUCH }, btn)
	make("UICorner", { CornerRadius = UDim.new(0, 3) }, xpBack)
	local xpFill = make("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(255, 220, 90), BorderSizePixel = 0, ZIndex = 5 }, xpBack)
	make("UICorner", { CornerRadius = UDim.new(0, 3) }, xpFill)

	if IS_TOUCH then
		-- toque: tocar = lançar na direção da câmera (centro da tela / retícula), igual ao PC; sem mira automática
		require(script.Parent.Parent.Controllers.TouchAim).Attach(btn, i)
	else
		btn.Activated:Connect(function() CastController.Cast(i) end)
	end
	slotUI[i] = { btn = btn, name = name, icon = icon, levelBadge = levelBadge, level = level, cd = cd, cdText = cdText, stroke = stroke, xpFill = xpFill }
end

-- Consumíveis consumíveis (teclas 1 a 4): vida (líquido vermelho) e energia (azul). Tocar/clicar no slot também usa. Só lê o estado.
local CCFG = LootConfig.Consumables
local CSLOT, CGAP = IS_TOUCH and 44 or 48, 6
local hotbar = make("Frame", { Name = "Consumables", Size = UDim2.fromOffset(CCFG.Slots * CSLOT + (CCFG.Slots - 1) * CGAP, CSLOT), BackgroundTransparency = 1 }, gui)
LayoutManager.Register("Consumables", hotbar, "Consumíveis", function(vp, s)
	if IS_TOUCH then return Vector2.new(0.5, 0.92) end
	-- PC: à esquerda da barra de vida/energia (a direita é do botão da mochila)
	return Vector2.new((vp.X / 2 - (165 + 12 + hotbar.Size.X.Offset / 2) * s) / vp.X, 0.945)
end)
local capUI = {}
for i = 1, CCFG.Slots do
	local btn = make("TextButton", {
		Name = "Cap" .. i, Position = UDim2.fromOffset((i - 1) * (CSLOT + CGAP), 0), Size = UDim2.fromOffset(CSLOT, CSLOT),
		BackgroundColor3 = SLOT_BG, BackgroundTransparency = 0.12, Text = "", AutoButtonColor = false, BorderSizePixel = 0, ClipsDescendants = true,
	}, hotbar)
	make("UICorner", { CornerRadius = UDim.new(0, 9) }, btn)
	local stroke = make("UIStroke", { Color = EMPTY_COLOR, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, btn)
	local icon = CapsuleIcon.Create(btn, { Size = UDim2.fromScale(0.92, 0.92), Position = UDim2.fromScale(0.5, 0.52), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 2 })
	local key = make("TextLabel", { Position = UDim2.fromOffset(4, 2), Size = UDim2.fromOffset(16, 14), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 13, TextColor3 = Color3.fromRGB(225, 225, 235), TextStrokeTransparency = 0.5, Text = Keybinds.Label("Use" .. i), ZIndex = 4,
		TextXAlignment = Enum.TextXAlignment.Left, Visible = not IS_TOUCH }, btn)
	local count = make("TextLabel", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -2), Size = UDim2.fromOffset(20, 14), BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.4, Text = "", ZIndex = 4,
		TextXAlignment = Enum.TextXAlignment.Right }, btn)
	local using = make("Frame", { Name = "Using", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.fromScale(1, 0),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 5 }, btn)
	btn.Activated:Connect(function() ConsumableController.Use(i) end)
	Keybinds.Changed:Connect(function() key.Text = Keybinds.Label("Use" .. i) end)
	capUI[i] = { btn = btn, stroke = stroke, icon = icon, count = count, using = using }
end

local function refreshConsumables()
	for i = 1, CCFG.Slots do
		local c, ui = StateController.Consumables[i], capUI[i]
		local def = c and CCFG.Kinds[c.Kind]
		ui.icon.SetKind(def and c.Kind or nil)
		ui.stroke.Color = def and def.Color or EMPTY_COLOR
		ui.count.Text = (c and c.Count > 1) and tostring(c.Count) or ""
	end
end
local useStart
StateController.Changed:Connect(function()
	refreshConsumables()
	local u = StateController.UsingConsumable
	if u and not useStart then useStart = os.clock() elseif not u then useStart = nil end
end)
refreshConsumables()
ConsumableController.Denied:Connect(function(slot)
	local ui = capUI[slot]
	if not ui then return end
	ui.stroke.Color = Color3.fromRGB(255, 70, 70)
	task.delay(0.18, refreshConsumables)
end)
RunService.RenderStepped:Connect(function()
	local u = StateController.UsingConsumable
	for i = 1, CCFG.Slots do
		local left = (u and u.Slot == i and useStart) and (1 - math.clamp((os.clock() - useStart) / CCFG.UseSeconds, 0, 1)) or 0
		capUI[i].using.Size = UDim2.fromScale(1, left)
	end
end)

-- Estado da partida / feed ---------------------------------------------------------
local matchLabel = make("TextLabel", {
	Name = "Match", Size = UDim2.fromOffset(300, 34),
	BackgroundColor3 = Color3.fromRGB(20, 20, 28), BackgroundTransparency = 0.25, Font = Enum.Font.GothamBold, TextSize = 18,
	TextColor3 = Color3.new(1, 1, 1), Text = "",
}, gui)
LayoutManager.Register("Match", matchLabel, "Estado da partida", function(vp, s, inset)
	-- toque: centro, mas empurrado para a direita se encostaria na barra de vida (topo esquerdo)
	local x = IS_TOUCH and math.max(vp.X / 2, 14 + 330 * s + 12 + 150 * s) or vp.X / 2
	return Vector2.new(x / vp.X, (inset + 25 * s) / vp.Y)
end)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, matchLabel)
make("UIStroke", { Color = Color3.fromRGB(70, 70, 90), Thickness = 1 }, matchLabel)
make("UIPadding", { PaddingLeft = UDim.new(0, 26) }, matchLabel)
local matchIcon = make("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 6, 0.5, 0), Size = UDim2.fromOffset(18, 18),
	BackgroundTransparency = 1, Image = Icons.Get("Clock"), ImageColor3 = Color3.fromRGB(255, 220, 120) }, matchLabel)

local feed = make("Frame", { Name = "Feed", Size = UDim2.fromOffset(260, 120), BackgroundTransparency = 1 }, gui)
LayoutManager.Register("Feed", feed, "Eliminações", function(vp, s, inset)
	if IS_TOUCH then -- toque: coluna esquerda, abaixo da vida e da mochila
		local bs = math.clamp(math.min(vp.X / 900, vp.Y / 600), 0.9, 1.3) -- escala do botão da mochila
		local top = inset + 10 + 48 * s + 8 + 52 * bs + 8
		return Vector2.new((10 + 130 * s) / vp.X, (top + 60 * s) / vp.Y)
	end
	return Vector2.new((vp.X - 140 * s) / vp.X, (inset + 210 * s) / vp.Y)
end)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Top, Padding = UDim.new(0, 2) }, feed)

local matchState, matchEndsAt, aliveCount = "Waiting", 0, 0
local STATE_TEXT = { Waiting = "Aguardando jogadores", Countdown = "Início em", Drop = "Queda", InMatch = "Em partida", Result = "Resultado" }
local STATE_ICON = { Waiting = "Clock", Countdown = "Clock", Drop = "Pin", InMatch = "Crown", Result = "Trophy" }

Remotes:WaitForChild("MatchState").OnClientEvent:Connect(function(state, endsAt, alive)
	matchState, matchEndsAt, aliveCount = state, endsAt or 0, alive or 0
	matchIcon.Image = Icons.Get(STATE_ICON[state] or "Clock")
end)

local feedCount = 0
function HUD.ShowFeed(text: string, color: Color3?)
	feedCount += 1
	local l = make("TextLabel", { LayoutOrder = feedCount, Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = Color3.fromRGB(20, 20, 28),
		BackgroundTransparency = 0.4, Font = Enum.Font.Gotham, TextSize = 14, TextColor3 = color or Color3.new(1, 1, 1), Text = text,
		TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd }, feed)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, l)
	make("UIPadding", { PaddingRight = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6) }, l)
	task.delay(6, function() l:Destroy() end)
	local labels = {}
	for _, c in feed:GetChildren() do if c:IsA("TextLabel") then table.insert(labels, c) end end
	if #labels > 5 then labels[1]:Destroy() end
end

Remotes:WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if kind == "Elimination" and type(data) == "table" then
		local killer = data.Killer and (data.Killer .. " eliminou ") or ""
		HUD.ShowFeed(killer .. tostring(data.Victim), Color3.fromRGB(255, 150, 150))
	end
end)

-- Atualização ---------------------------------------------------------------------
local function humanoid(): Humanoid?
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function refreshSlots()
	for i = 1, 3 do
		local s = StateController.Slots[i]
		local ui = slotUI[i]
		if s then
			local def = PowerRegistry.Get(s.Id)
			local color = CATEGORY_COLOR[s.Category] or Color3.new(1, 1, 1)
			ui.name.Text = def and def.Name or s.Id
			ui.icon.Image = Icons.ForPower(s.Id)
			ui.icon.ImageColor3 = Icons.PowerTint(s.Id, color)
			ui.icon.ImageTransparency = 0
			ui.stroke.Color = color
			ui.levelBadge.Visible = true
			if s.XPNext then
				ui.xpFill.Size = UDim2.fromScale(math.clamp(s.XP / s.XPNext, 0, 1), 1)
				ui.level.Text = tostring(s.Level)
			else
				ui.xpFill.Size = UDim2.fromScale(1, 1)
				ui.level.Text = "MÁX"
			end
		else
			ui.name.Text = "Vazio"
			ui.icon.Image = Icons.Get("Lock")
			ui.icon.ImageColor3 = EMPTY_COLOR
			ui.icon.ImageTransparency = 0.4
			ui.levelBadge.Visible = false
			ui.xpFill.Size = UDim2.fromScale(0, 1)
			ui.stroke.Color = EMPTY_COLOR
		end
	end
end
StateController.Changed:Connect(refreshSlots)
refreshSlots()

StateController.CastDenied:Connect(function(slot)
	local ui = slotUI[slot]
	if not ui then return end
	ui.stroke.Color = Color3.fromRGB(255, 70, 70)
	task.delay(0.18, refreshSlots)
end)

RunService.RenderStepped:Connect(function()
	local hum = humanoid()
	if hum then
		local frac = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
		healthFill.Size = UDim2.fromScale(frac, 1)
		healthLabel.Text = ("%d / %d"):format(math.ceil(hum.Health), hum.MaxHealth)
	end
	local e = StateController.GetEnergy()
	energyFill.Size = UDim2.fromScale(math.clamp(e / StateController.EnergyMax, 0, 1), 1)
	energyLabel.Text = tostring(math.floor(e))

	local now = Clock.Now()
	for i = 1, 3 do
		local s, ui = StateController.Slots[i], slotUI[i]
		if s then
			local remaining = s.ReadyAt - now
			if remaining > 0 and s.Cooldown > 0 then
				ui.cd.Size = UDim2.fromScale(1, math.clamp(remaining / s.Cooldown, 0, 1))
				ui.cdText.Text = ("%.1f"):format(remaining)
			else
				ui.cd.Size = UDim2.fromScale(1, 0)
				ui.cdText.Text = ""
			end
			ui.btn.BackgroundColor3 = (e < s.EnergyCost) and SLOT_BG_NO_ENERGY or SLOT_BG
			if s.Id == "Swap" then
				-- Troca: com um alvo marcado o ícone vira "trocar os dois" e o nome lembra que agachar troca você
				local key = SwapVFX.ButtonIconKey()
				local img = Icons.Get(key)
				if ui.icon.Image ~= img then ui.icon.Image = img end
				local label = if key == "PowerSwapPair" then "Agache: trocar" else "Troca"
				if ui.name.Text ~= label then ui.name.Text = label end
			end
		else
			ui.cd.Size = UDim2.fromScale(1, 0)
			ui.cdText.Text = ""
		end
	end

	local text = STATE_TEXT[matchState] or matchState
	if matchEndsAt > now then text ..= (" %ds"):format(math.ceil(matchEndsAt - now)) end
	if matchState == "InMatch" then text ..= ("  |  Vivos: %d"):format(aliveCount) end
	matchLabel.Text = text
end)

return HUD
