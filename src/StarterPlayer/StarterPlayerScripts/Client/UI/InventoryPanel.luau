-- Inventário (tecla B):  poderes (ícone, nível, XP, atributos reais, fraqueza), cartas (com descarte), consumíveis consumíveis
-- (painel que se expande para a ESQUERDA: 4 slots nas teclas 1 a 4), estatísticas permanentes e configurações. Só lê o estado replicado e envia pedidos (troca de slot e soltar no chão); o servidor valida.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local RS = game:GetService("ReplicatedStorage")

local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local PowerStats = require(RS.Shared.Utilities.PowerStats)
local CardConfig = require(RS.Shared.Config.Cards)
local Icons = require(RS.Shared.Config.Icons)
local ItemInfo = require(RS.Shared.Config.ItemInfo)
local LootConfig = require(RS.Shared.Config.Loot)
local CapsuleIcon = require(script.Parent.CapsuleIcon)
local ConsumableController = require(script.Parent.Parent.Controllers.ConsumableController)
local UIKit = require(script.Parent.UIKit)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Settings = require(script.Parent.Parent.Settings)
local Keybinds = require(script.Parent.Parent.Keybinds)
local CastController = require(script.Parent.Parent.Controllers.CastController)
local LayoutManager = require(script.Parent.LayoutManager)
local Remotes = RS:WaitForChild("Remotes")
local make, Colors = UIKit.make, UIKit.Colors

local player = Players.LocalPlayer

local InventoryPanel = {}

local CATEGORY_NAMES = { Mobility = "Mobilidade", Control = "Controle", Attack = "Ataque", Defense = "Defesa" }

local function icon(parent: Instance, key: string, size: number, color: Color3?, props: { [string]: any }?)
	local img = make("ImageLabel", { BackgroundTransparency = 1, Image = Icons.Get(key), Size = UDim2.fromOffset(size, size), ImageColor3 = color or Colors.Text }, parent)
	if props then for k, v in props do img[k] = v end end
	return img
end

-- Botão fixo (alvo de toque >= 44px) ------------------------------------------------------------------------------
local buttonGui = UIKit.screenGui(player, "InventoryButton", 5, 900, 600, 0.9, 1.3)
buttonGui.IgnoreGuiInset = true
local openButton = make("TextButton", { Name = "OpenInventory", Size = UDim2.fromOffset(52, 52),
	BackgroundColor3 = Colors.Panel, BackgroundTransparency = 0.1, Text = "", AutoButtonColor = true }, buttonGui)
make("UICorner", { CornerRadius = UDim.new(0, 12) }, openButton)
make("UIStroke", { Color = Colors.Accent, Thickness = 2 }, openButton)
icon(openButton, "Backpack", 32, Colors.Accent, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.44) })
local bagKeyLabel = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -2), Size = UDim2.fromOffset(34, 12), BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Colors.Muted, Text = "[" .. Keybinds.Label("Bag") .. "]", Visible = not Settings.IsTouch }, openButton)
-- Padrão: abaixo da barra de vida/energia (móvel pelo editor de layout)
LayoutManager.Register("Bag", openButton, "Mochila", function(vp, s, inset)
	if Settings.IsTouch then -- toque: logo abaixo da barra de vida (topo esquerdo)
		local hs = math.clamp(math.min(vp.X / 900, vp.Y / 600), 0.6, 1.3) -- escala do HUD
		return Vector2.new((14 + 26 * s) / vp.X, ((inset or 0) + 10 + 48 * hs + 8 + 26 * s) / vp.Y)
	end
	return Vector2.new(0.64, 0.90)
end)

-- Painel --------------------------------------------------------------------------------------------------------------
local gui, guiScale = UIKit.screenGui(player, "InventoryPanel", 12, 800, 480, 0.5, 1.2)
gui.Enabled = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- a dica (tooltip) e o fantasma do arrasto ficam por cima do painel

-- o conjunto (consumíveis à esquerda + inventário) fica centrado: o inventário desloca metade da largura do painel lateral para a direita
local SIDE_W, SIDE_GAP = 200, 10
local panel = make("Frame", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, (SIDE_W + SIDE_GAP) / 2, 0.5, 0), Size = UDim2.fromOffset(560, 440),
	BackgroundColor3 = Colors.PanelDark, BorderSizePixel = 0 }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, panel)
make("UIStroke", { Color = Colors.Accent, Thickness = 2 }, panel)

local header = make("Frame", { Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = Color3.fromRGB(30, 30, 44), BorderSizePixel = 0 }, panel)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, header)
icon(header, "Backpack", 30, Colors.Accent, { Position = UDim2.fromOffset(14, 9) })
make("TextLabel", { Size = UDim2.new(1, -240, 1, 0), Position = UDim2.fromOffset(52, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 22,
	TextColor3 = Colors.Accent, TextXAlignment = Enum.TextXAlignment.Left, Text = "INVENTÁRIO" }, header)
-- estatísticas permanentes (atributos do jogador, replicados pelo servidor)
local statsLabel = make("TextLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -62, 0.5, 0), Size = UDim2.fromOffset(190, 28), BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Colors.Muted, TextXAlignment = Enum.TextXAlignment.Right, Text = "" }, header)
local closeButton = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(46, 34),
	BackgroundColor3 = Color3.fromRGB(80, 38, 38), Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Colors.Text, Text = "X" }, header)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, closeButton)

-- Painel lateral ESQUERDO: consumíveis consumíveis (4 slots, teclas 1 a 4). Fica colado ao inventário e abre/fecha junto com ele.
local sidePanel = make("Frame", { Name = "CapsulePanel", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0.5, (SIDE_W + SIDE_GAP) / 2 - 280 - SIDE_GAP, 0.5, 0),
	Size = UDim2.fromOffset(SIDE_W, 440), BackgroundColor3 = Colors.PanelDark, BorderSizePixel = 0 }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, sidePanel)
make("UIStroke", { Color = Colors.Accent, Thickness = 2 }, sidePanel)
local sideHeader = make("Frame", { Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = Color3.fromRGB(30, 30, 44), BorderSizePixel = 0 }, sidePanel)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, sideHeader)
make("TextLabel", { Size = UDim2.new(1, -16, 1, 0), Position = UDim2.fromOffset(14, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 19,
	TextColor3 = Colors.Accent, TextXAlignment = Enum.TextXAlignment.Left, Text = "CONSUMÍVEIS" }, sideHeader)
local sideList = make("Frame", { Name = "Slots", Position = UDim2.fromOffset(10, 58), Size = UDim2.new(1, -20, 1, -118), BackgroundTransparency = 1 }, sidePanel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, sideList)
local sideHint = make("TextLabel", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -8), Size = UDim2.new(1, -24, 0, 50), BackgroundTransparency = 1,
	Font = Enum.Font.Gotham, TextSize = 11, TextColor3 = Colors.Muted, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Bottom,
	Text = "" }, sidePanel)

local scroll = make("ScrollingFrame", { Name = "List", Position = UDim2.fromOffset(12, 56), Size = UDim2.new(1, -24, 1, -68), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, panel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, scroll)

local order = 0
local function nextOrder() order += 1 return order end

-- ordem e formato dos números dos poderes (os nomes e as explicações vêm de ItemInfo.PowerStats)
local STAT_ORDER = {
	{ "Damage", "%.0f" }, { "Absorb", "%.0f" }, { "Cooldown", "%.1fs" }, { "EnergyCost", "%.0f" }, { "CastTime", "%.2fs" },
	{ "Range", "%.0f" }, { "AreaRadius", "%.0f" }, { "Duration", "%.1fs" }, { "ControlDuration", "%.1fs" },
}

-- estado do arrasto (preenchido mais abaixo): { From, Start, Pos, Input, Active, Ghost }
local drag = nil

-- Dicas (tooltips): passe o mouse sobre um item (ou toque nele, no celular) para ver o tipo e o que ele faz.
local tip = make("Frame", { Name = "Tooltip", Visible = false, Size = UDim2.fromOffset(300, 0), AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = Color3.fromRGB(12, 12, 18), BorderSizePixel = 0, ZIndex = 50, Active = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, tip)
make("UIStroke", { Color = Colors.Accent, Thickness = 1.5 }, tip)
make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, tip)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5) }, tip)
local tipOwner = nil

local function hideTip()
	tip.Visible = false
	tipOwner = nil
end

local function moveTip(x: number, y: number)
	local s = guiScale.Scale
	local size, area = tip.AbsoluteSize / s, gui.AbsoluteSize / s
	local px = (x - gui.AbsolutePosition.X) / s + 16
	local py = (y - gui.AbsolutePosition.Y) / s + 18
	tip.Position = UDim2.fromOffset(math.clamp(px, 4, math.max(4, area.X - size.X - 4)), math.clamp(py, 4, math.max(4, area.Y - size.Y - 4)))
end

-- spec = { Title, TitleColor, Chips = { { Text, Color } }, Lines = { { Text, Color?, Size?, Bold? } } }
local function showTip(spec, x: number, y: number, owner: Instance)
	for _, c in tip:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	local n = 0
	local function text(t: string, color: Color3, size: number, bold: boolean?)
		n += 1
		make("TextLabel", { LayoutOrder = n, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
			Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham, TextSize = size, TextColor3 = color, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left, Text = t }, tip)
	end
	text(spec.Title, spec.TitleColor or Colors.Text, 16, true)
	if spec.Chips and #spec.Chips > 0 then
		n += 1
		local holder = make("Frame", { LayoutOrder = n, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1 }, tip)
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
		for i, chip in spec.Chips do
			local l = make("TextLabel", { LayoutOrder = i, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = chip.Color:Lerp(Color3.new(0, 0, 0), 0.65),
				Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = chip.Color:Lerp(Color3.new(1, 1, 1), 0.25), Text = chip.Text }, holder)
			make("UICorner", { CornerRadius = UDim.new(0, 6) }, l)
			make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, l)
		end
	end
	for _, l in spec.Lines do text(l.Text, l.Color or Colors.Text, l.Size or 12, l.Bold) end
	tip.Visible = true
	tipOwner = owner
	moveTip(x, y)
	task.defer(moveTip, x, y) -- o tamanho final só sai depois do layout
end

local function attachTip(obj: GuiObject, specFn: () -> any)
	obj.Active = true
	obj.MouseEnter:Connect(function(x, y)
		if drag and drag.Active then return end
		showTip(specFn(), x, y, obj)
	end)
	obj.MouseMoved:Connect(function(x, y) if tipOwner == obj then moveTip(x, y) end end)
	obj.MouseLeave:Connect(function() if tipOwner == obj then hideTip() end end)
	-- celular: toque no item mostra/esconde a dica
	obj.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch then return end
		if tipOwner == obj then hideTip() else showTip(specFn(), input.Position.X, input.Position.Y, obj) end
	end)
end

local function powerTip(i: number, s, def, stats, color: Color3)
	local cat, arch = ItemInfo.Categories[def.Category], ItemInfo.Archetypes[def.Archetype]
	local chips = {}
	if cat then table.insert(chips, { Text = cat.Name, Color = color }) end
	if arch then table.insert(chips, { Text = arch.Name, Color = Colors.Muted }) end
	local lines = {}
	if def.Description then table.insert(lines, { Text = def.Description, Size = 13 }) end
	if cat then table.insert(lines, { Text = ("Tipo %s: %s"):format(cat.Name, cat.Text), Color = color }) end
	if arch then table.insert(lines, { Text = ("Forma %s: %s"):format(arch.Name, arch.Text), Color = Colors.Muted }) end
	table.insert(lines, { Text = ("Nível %d de 3%s"):format(s.Level, s.XPNext and ". Ganhe XP causando dano para evoluir." or " (máximo)."), Color = Colors.Accent })
	table.insert(lines, { Text = "Números deste poder:", Color = Colors.Accent, Bold = true })
	for _, pair in STAT_ORDER do
		local v, info = stats[pair[1]], ItemInfo.PowerStats[pair[1]]
		if v and v ~= 0 and info then
			table.insert(lines, { Text = ("• %s %s — %s"):format(info.Name, pair[2]:format(v), info.Text), Size = 11 })
		end
	end
	table.insert(lines, { Text = "Fraqueza: " .. def.Weakness, Color = Colors.Muted, Size = 11 })
	table.insert(lines, { Text = ("Tecla %s. Arraste sobre outro slot para trocar de tecla, ou para fora do inventário para jogar no chão (vira uma orbe nova, Nv1)."):format(CastController.KeyLabels[i]), Color = Colors.Muted, Size = 11 })
	return { Title = def.Name, TitleColor = color, Chips = chips, Lines = lines }
end

local function emptyTip(i: number)
	return { Title = "Slot vazio", TitleColor = Colors.Muted, Chips = {}, Lines = {
		{ Text = ("Tecla %s. Encontre um orbe de poder no mapa e segure %s perto dele para coletar."):format(CastController.KeyLabels[i], Keybinds.Label("Loot")) },
		{ Text = "Arraste um poder para cá para mover a tecla dele.", Color = Colors.Muted, Size = 11 },
	} }
end

local function cardTip(c, def, valueText: string, rarityColor: Color3)
	local cap = CardConfig.Caps[def.Stat]
	local capText = def.Stat == "Regen" and ("%.1f/s"):format(cap) or ("%d%%"):format(math.round(cap * 100))
	return { Title = def.Name, TitleColor = rarityColor, Chips = {
		{ Text = ("CARTA %s"):format((CardConfig.RarityNames[c.Rarity] or c.Rarity)), Color = rarityColor },
		{ Text = CardConfig.StatNames[def.Stat], Color = Colors.Muted },
	}, Lines = {
		{ Text = ("Efeito: +%s %s. %s"):format(valueText, CardConfig.StatNames[def.Stat], ItemInfo.CardStats[def.Stat] or ""), Size = 13 },
		{ Text = ("Limite somado de todas as cartas: +%s."):format(capText), Color = Colors.Muted, Size = 11 },
		{ Text = ItemInfo.CardRarity, Color = Colors.Muted, Size = 11 },
		{ Text = ("Você guarda até %d cartas. "):format(CardConfig.MaxCards), Color = Colors.Muted, Size = 11 },
	} }
end

local function heading(text: string, iconKey: string)
	local h = make("Frame", { LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1 }, scroll)
	icon(h, iconKey, 18, Colors.Muted, { Position = UDim2.fromOffset(0, 4) })
	make("TextLabel", { Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -24, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 14,
		TextColor3 = Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Text = text }, h)
end

local function statLine(stats): string
	local parts = {}
	for _, pair in STAT_ORDER do
		local v = stats[pair[1]]
		local info = ItemInfo.PowerStats[pair[1]]
		if v and v ~= 0 and info then table.insert(parts, ("%s %s"):format(info.Name, pair[2]:format(v))) end
	end
	return table.concat(parts, " • ")
end

local function updateStats()
	statsLabel.Text = ("%d vitórias • %d elim. • %d moedas"):format(player:GetAttribute("Wins") or 0, player:GetAttribute("Kills") or 0, player:GetAttribute("Coins") or 0)
end

-- Arrastar e soltar: arraste um poder sobre outro slot (ou um slot vazio) para trocar de tecla; arraste um poder para FORA do
-- painel do inventário para jogá-lo no chão (vira uma orbe nova). O servidor valida tudo.
local slots = {} -- [i] = { Row, Stroke, Color, Transp }
local DRAG_THRESHOLD = 8

local function inside(obj: GuiObject, pos: Vector2): boolean
	local p, sz = obj.AbsolutePosition, obj.AbsoluteSize
	return pos.X >= p.X and pos.X <= p.X + sz.X and pos.Y >= p.Y and pos.Y <= p.Y + sz.Y
end

local capSlots = {} -- [i] = { Row, Stroke, Color }  (painel de consumíveis)

-- dentro do inventário (painel principal ou o dos consumíveis)?
local function insideInventory(pos: Vector2): boolean
	return inside(panel, pos) or inside(sidePanel, pos)
end

local function capSlotAt(pos: Vector2): number?
	for i = 1, LootConfig.Consumables.Slots do
		local sl = capSlots[i]
		if sl and sl.Row.Parent and inside(sl.Row, pos) then return i end
	end
	return nil
end

local function slotAt(pos: Vector2): number?
	for i = 1, 3 do
		local sl = slots[i]
		if sl and sl.Row.Parent and inside(sl.Row, pos) then return i end
	end
	return nil
end

local function paintSlots()
	local active = drag ~= nil and drag.Active
	local capDrag = active and drag.Kind == "capsule"
	local outside = active and not capDrag and not insideInventory(drag.Pos)
	local over = (active and not outside and not capDrag) and slotAt(drag.Pos) or nil
	local capOver = capDrag and capSlotAt(drag.Pos) or nil
	for i = 1, LootConfig.Consumables.Slots do
		local sl = capSlots[i]
		if sl and sl.Row.Parent then
			local isFrom = capDrag and drag.From == i
			local isTarget = capDrag and capOver == i and capOver ~= drag.From
			sl.Row.BackgroundTransparency = isFrom and 0.65 or 0
			sl.Stroke.Color = isTarget and Colors.Accent or sl.Color
			sl.Stroke.Thickness = isTarget and 3 or 1.5
		end
	end
	for i = 1, 3 do
		local sl = slots[i]
		if sl and sl.Row.Parent then
			local isFrom = active and drag.Kind == "power" and drag.From == i
			local isTarget = active and drag.Kind == "power" and over == i and over ~= drag.From
			sl.Row.BackgroundTransparency = isFrom and 0.65 or 0
			sl.Stroke.Color = isTarget and Colors.Accent or sl.Color
			sl.Stroke.Thickness = isTarget and 3 or 1.5
			sl.Stroke.Transparency = isTarget and 0 or sl.Transp
		end
	end
	if active and drag.GhostStroke then
		drag.GhostStroke.Color = outside and Colors.Danger or drag.Color
		drag.GhostHint.Visible = outside
	end
end

local function endDrag(drop: boolean)
	local d = drag
	if not d then return end
	drag = nil
	if d.Ghost then d.Ghost:Destroy() end
	scroll.ScrollingEnabled = true
	if drop and d.Kind == "capsule" then
		-- consumível: clicar/tocar usa; arrastar sobre outro slot troca a tecla (soltar fora do inventário não faz nada)
		if not d.Active then
			ConsumableController.Use(d.From)
		else
			local target = capSlotAt(d.Pos)
			if target and target ~= d.From then ConsumableController.Swap(d.From, target) end
		end
	elseif drop and d.Active then
		if not insideInventory(d.Pos) then
			-- soltou fora do inventário: joga no chão
			if d.Kind == "power" then Remotes.DropPower:FireServer(d.From, d.PowerId) else Remotes.DropCard:FireServer(d.Uid) end
		elseif d.Kind == "power" then
			local target = slotAt(d.Pos)
			if target and target ~= d.From then InventoryPanel.Swap(d.From, target) end
		end
	end
	paintSlots()
end

local function moveGhost()
	if not (drag and drag.Ghost) then return end
	local s = guiScale.Scale
	drag.Ghost.Position = UDim2.fromOffset((drag.Pos.X - gui.AbsolutePosition.X) / s, (drag.Pos.Y - gui.AbsolutePosition.Y) / s)
end

local function activateDrag()
	local d = drag
	if not d then return end
	d.Active = true
	hideTip()
	scroll.ScrollingEnabled = false -- no celular, o arrasto não rola a lista
	local ghost = make("Frame", { Name = "DragGhost", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(250, 54), BackgroundColor3 = Colors.Row,
		BackgroundTransparency = 0.05, BorderSizePixel = 0, ZIndex = 60, Active = false }, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, ghost)
	d.GhostStroke = make("UIStroke", { Color = d.Color, Thickness = 2 }, ghost)
	make("ImageLabel", { Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(36, 36), BackgroundTransparency = 1, Image = d.Image, ImageColor3 = d.PowerId and Icons.PowerTint(d.PowerId, d.Color) or d.Color, ZIndex = 61 }, ghost)
	make("TextLabel", { Position = UDim2.fromOffset(54, 0), Size = UDim2.new(1, -60, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 14,
		TextColor3 = d.Color, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = d.Label, ZIndex = 61 }, ghost)
	d.GhostHint = make("TextLabel", { Visible = false, Position = UDim2.new(0, 0, 1, 4), Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 13, TextColor3 = Colors.Danger, Text = "Solte para jogar no chão", ZIndex = 61 }, ghost)
	d.Ghost = ghost
	moveGhost()
	paintSlots()
end

-- kind = "power" (ref = slot), "capsule" (ref = slot) ou "card" (ref = uid)
local function pressItem(kind: string, ref: number, input: InputObject, label: string, image: string, color: Color3, powerId: string?)
	endDrag(false)
	local p = Vector2.new(input.Position.X, input.Position.Y)
	drag = { Kind = kind, From = (kind == "power" or kind == "capsule") and ref or nil, Uid = kind == "card" and ref or nil, Start = p, Pos = p, Input = input, Active = false,
		Label = label, Image = image, Color = color, PowerId = powerId }
end

UserInputService.InputChanged:Connect(function(input)
	if not drag then return end
	local moving = input.UserInputType == Enum.UserInputType.MouseMovement or (input.UserInputType == Enum.UserInputType.Touch and input == drag.Input)
	if not moving then return end
	drag.Pos = Vector2.new(input.Position.X, input.Position.Y)
	if not drag.Active and (drag.Pos - drag.Start).Magnitude >= DRAG_THRESHOLD then activateDrag() end
	if drag.Active then
		moveGhost()
		paintSlots()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if not drag then return end
	local sameButton = drag.Input.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1
	if sameButton or input == drag.Input then
		drag.Pos = Vector2.new(input.Position.X, input.Position.Y)
		endDrag(true)
	end
end)

local CAP_ICON = { Health = "Heart", Energy = "Lightning" }

local function capsuleTip(i: number, c, def)
	local CC = LootConfig.Consumables
	local effect = c.Kind == "Health" and ("Cura %d de vida ao beber."):format(def.Amount) or ("Recarrega %d de energia ao beber."):format(def.Amount)
	return { Title = def.Name, TitleColor = def.Color, Chips = {
		{ Text = "CONSUMÍVEL", Color = def.Color },
		{ Text = ("Tecla %s"):format(Keybinds.Label("Use" .. i)), Color = Colors.Muted },
	}, Lines = {
		{ Text = effect .. (" Leva %.1fs (o efeito vem no fim)."):format(CC.UseSeconds), Size = 13 },
		{ Text = ("Você guarda até %d por slot, em %d slots."):format(CC.MaxStack, CC.Slots), Color = Colors.Muted, Size = 11 },
		{ Text = "Clique para usar. Arraste sobre outro slot para trocar a tecla de cada uma.", Color = Colors.Muted, Size = 11 },
	} }
end

local function emptyCapsuleTip(i: number)
	return { Title = "Slot vazio", TitleColor = Colors.Muted, Chips = {}, Lines = {
		{ Text = ("Tecla %s. Os consumíveis de vida (vermelha) e de energia (azul) saem das caixas de suprimentos: pegue-as do chão com %s."):format(Keybinds.Label("Use" .. i), Keybinds.Label("Loot")) },
	} }
end

-- painel lateral esquerdo: um slot por tecla numérica (ícone 3D girando, nome, efeito e quantidade)
local function refreshCapsules()
	table.clear(capSlots)
	for _, c in sideList:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	local CC = LootConfig.Consumables
	local first, last = Keybinds.Label("Use1"), Keybinds.Label("Use" .. CC.Slots)
	for i = 1, CC.Slots do
		local c = StateController.Consumables[i]
		local def = c and CC.Kinds[c.Kind]
		local color = def and def.Color or Colors.Muted
		local row = make("Frame", { Name = "Cap" .. i, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 72), BackgroundColor3 = Colors.Row, BorderSizePixel = 0 }, sideList)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, row)
		local stroke = make("UIStroke", { Color = color, Thickness = 1.5, Transparency = def and 0.2 or 0.7 }, row)
		capSlots[i] = { Row = row, Stroke = stroke, Color = color }
		local keycap = make("Frame", { Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = Color3.fromRGB(10, 10, 16), BorderSizePixel = 0, ZIndex = 3 }, row)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, keycap)
		make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Colors.Text,
			Text = Keybinds.Label("Use" .. i), ZIndex = 4 }, keycap)
		if def then
			local ic = CapsuleIcon.Create(row, { Size = UDim2.fromOffset(60, 60), Position = UDim2.fromOffset(24, 6), ZIndex = 2, Spin = true })
			ic.SetKind(c.Kind)
			make("TextLabel", { Position = UDim2.fromOffset(88, 10), Size = UDim2.new(1, -130, 0, 32), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 12,
				TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.2), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
				Text = def.Name, ZIndex = 3 }, row)
			make("TextLabel", { Position = UDim2.fromOffset(88, 46), Size = UDim2.new(1, -94, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 11,
				TextColor3 = Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left,
				Text = c.Kind == "Health" and ("+%d de vida"):format(def.Amount) or ("+%d de energia"):format(def.Amount), ZIndex = 3 }, row)
			make("TextLabel", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 5), Size = UDim2.fromOffset(34, 18), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack,
				TextSize = 15, TextColor3 = Colors.Text, TextXAlignment = Enum.TextXAlignment.Right, Text = ("x%d"):format(c.Count), ZIndex = 4 }, row)
			if not Settings.IsTouch then attachTip(row, function() return capsuleTip(i, c, def) end) end
			row.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					pressItem("capsule", i, input, def.Name, Icons.Get(CAP_ICON[c.Kind] or "Star"), color, nil)
				end
			end)
		else
			make("TextLabel", { Position = UDim2.fromOffset(34, 0), Size = UDim2.new(1, -40, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 13,
				TextColor3 = Colors.Muted, Text = "Vazio", ZIndex = 3 }, row)
			if not Settings.IsTouch then attachTip(row, function() return emptyCapsuleTip(i) end) end
		end
	end
	sideHint.Text = ("Teclas %s a %s para beber. Clique ou toque no slot para usar; arraste sobre outro slot para trocar a tecla. Saem das caixas.")
		:format(first, last)
end

function InventoryPanel.Refresh()
	local wasDragging = drag ~= nil and drag.Active
	if not wasDragging then hideTip() end
	table.clear(slots)
	for _, c in scroll:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	order = 0
	updateStats()
	refreshCapsules()

	heading("PODERES", "Attack")
	make("TextLabel", { LayoutOrder = nextOrder(), Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Colors.Muted, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		Text = Settings.IsTouch and "Toque em um item para ver o que ele faz. Arraste um poder para outro slot para trocar a tecla, ou para fora do inventário para jogar no chão."
			or "Passe o mouse em um item para ver o que ele faz. Arraste um poder para outro slot para trocar a tecla, ou para fora do inventário para jogar no chão." }, scroll)
	for i = 1, 3 do
		local s = StateController.Slots[i]
		local color = Colors.Muted
		local def = s and PowerRegistry.Get(s.Id)
		if def then color = Colors.Category[def.Category] or Colors.Text end
		local row = make("Frame", { Name = "Slot" .. i, LayoutOrder = nextOrder(), Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Colors.Row, BorderSizePixel = 0 }, scroll)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, row)
		local stroke = make("UIStroke", { Color = color, Thickness = 1.5, Transparency = s and 0.2 or 0.7 }, row)
		slots[i] = { Row = row, Stroke = stroke, Color = color, Transp = s and 0.2 or 0.7 }
		make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, row)
		make("UISizeConstraint", { MinSize = Vector2.new(0, 66) }, row)
		-- ícone grande à esquerda (dentro do padding)
		local iconHolder = make("Frame", { Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(48, 48), BackgroundColor3 = Color3.fromRGB(16, 16, 24), BorderSizePixel = 0 }, row)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, iconHolder)
		icon(iconHolder, s and "Star" or "Lock", 32, s and Icons.PowerTint(s.Id, color) or color, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Image = s and Icons.ForPower(s.Id) or Icons.Get("Lock") })
		local content = make("Frame", { Position = UDim2.fromOffset(58, 0), Size = UDim2.new(1, -96, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, row)
		make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, content)
		local function line(text: string, textColor: Color3, size: number, bold: boolean?)
			make("TextLabel", { LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
				Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham, TextSize = size, TextColor3 = textColor, TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left, Text = text }, content)
		end
		local key = CastController.KeyLabels[i]
		if s then
			local stats = PowerStats.Resolve(def, s.Level, { [2] = s.Choice2 })
			line(("[%s] %s — %s — Nv%d%s"):format(key, def.Name, CATEGORY_NAMES[def.Category] or def.Category, s.Level, s.XPNext and "" or " (MÁX)"), color, 15, true)
			if s.XPNext then
				line(("XP %d / %d"):format(math.floor(s.XP), s.XPNext), Colors.Accent, 12)
			end
			line(statLine(stats), Colors.Text, 12)
			if s.Choice2 and def.Choices and def.Choices[2] then
				for _, o in def.Choices[2] do
					if o.Id == s.Choice2 then line("Melhoria: " .. o.Name, Colors.Accent, 12) end
				end
			end
			line("Fraqueza: " .. def.Weakness, Colors.Muted, 11)
			attachTip(row, function() return powerTip(i, s, def, stats, color) end)
			-- alça (três barras): sinaliza que dá para arrastar; o arrasto vale na linha toda
			local grip = make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -2, 0.5, 0), Size = UDim2.fromOffset(22, 16), BackgroundTransparency = 1 }, row)
			for b = 0, 2 do
				make("Frame", { Position = UDim2.fromOffset(0, b * 6), Size = UDim2.fromOffset(22, 3), BackgroundColor3 = Colors.Muted, BorderSizePixel = 0 }, grip)
			end
			row.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					pressItem("power", i, input, ("[%s] %s"):format(key, def.Name), Icons.ForPower(s.Id), color, s.Id)
				end
			end)
		else
			line(("[%s] Vazio — encontre um orbe de poder"):format(key), Colors.Muted, 14)
			attachTip(row, function() return emptyTip(i) end)
		end
	end

	heading(("CARTAS (%d/%d)"):format(#StateController.Cards, CardConfig.MaxCards), "Star")
	if #StateController.Cards == 0 then
		make("TextLabel", { LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 13,
			TextColor3 = Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Text = "Nenhuma carta coletada." }, scroll)
	end
	local RARITY_COLOR = { Common = Color3.fromRGB(190, 190, 205), Rare = Color3.fromRGB(110, 190, 255), Epic = Color3.fromRGB(215, 140, 255) }
	for _, c in StateController.Cards do
		local def = CardConfig.Cards[c.Id]
		if def then
			local value = def.Values[c.Rarity]
			local valueText = def.Stat == "Regen" and ("%.1f/s"):format(value) or ("%d%%"):format(math.round(value * 100))
			local rc = RARITY_COLOR[c.Rarity] or Colors.Text
			local row = make("Frame", { Name = "Card" .. c.Uid, LayoutOrder = nextOrder(), Size = UDim2.new(1, -8, 0, 44), BackgroundColor3 = Colors.Row, BorderSizePixel = 0 }, scroll)
			make("UICorner", { CornerRadius = UDim.new(0, 10) }, row)
			make("UIStroke", { Color = rc, Thickness = 1.5, Transparency = 0.35 }, row)
			icon(row, "Star", 28, rc, { Position = UDim2.fromOffset(8, 8), Image = Icons.ForStat(def.Stat) })
			make("TextLabel", { Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -56, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 13,
				TextColor3 = Colors.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
				Text = ("%s (%s) +%s %s"):format(def.Name, CardConfig.RarityNames[c.Rarity] or c.Rarity, valueText, CardConfig.StatNames[def.Stat]) }, row)
			attachTip(row, function() return cardTip(c, def, valueText, rc) end)
			if LootConfig.Drop.Cards then row.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					pressItem("card", c.Uid, input, def.Name, Icons.ForStat(def.Stat), rc)
				end
			end) end
		end
	end
end

-- pede ao servidor para trocar dois poderes de slot (a tecla de cada um troca junto); o servidor valida
function InventoryPanel.Swap(a: number, b: number)
	Remotes.SwapSlots:FireServer(a, b)
end

function InventoryPanel.IsOpen(): boolean
	return gui.Enabled
end

function InventoryPanel.Toggle(open: boolean?)
	local want = open
	if want == nil then want = not gui.Enabled end
	gui.Enabled = want
	hideTip()
	endDrag(false)
	if want then InventoryPanel.Refresh() end
end

openButton.Activated:Connect(function() InventoryPanel.Toggle() end)
closeButton.Activated:Connect(function() InventoryPanel.Toggle(false) end)

-- Tecla B: ContextActionService com prioridade alta (não depende de gameProcessed); ignora quando digitando ou editando layout
local function bindBagKey()
	ContextActionService:BindActionAtPriority("ToggleInventory", function(_, state)
		if state ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Pass end
		if UserInputService:GetFocusedTextBox() or LayoutManager.Editing then return Enum.ContextActionResult.Pass end
		InventoryPanel.Toggle()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Keybinds.Get("Bag"))
end
bindBagKey()
Keybinds.Changed:Connect(function(id)
	if id == nil or id == "Bag" then
		bindBagKey()
		bagKeyLabel.Text = "[" .. Keybinds.Label("Bag") .. "]"
	end
end)

StateController.Changed:Connect(function()
	if gui.Enabled then InventoryPanel.Refresh() end
end)
for _, attr in { "Wins", "Kills", "Coins" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if gui.Enabled then updateStats() end
	end)
end

return InventoryPanel
