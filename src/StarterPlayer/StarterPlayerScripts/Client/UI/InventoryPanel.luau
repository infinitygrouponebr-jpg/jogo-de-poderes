-- Inventário (tecla B):  poderes (ícone, nível, XP, atributos reais, fraqueza), cartas (com descarte), estatísticas
-- permanentes e configurações. Só lê o estado replicado e envia pedidos (DiscardCard); o servidor valida.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local RS = game:GetService("ReplicatedStorage")

local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local PowerStats = require(RS.Shared.Utilities.PowerStats)
local CardConfig = require(RS.Shared.Config.Cards)
local Icons = require(RS.Shared.Config.Icons)
local ItemInfo = require(RS.Shared.Config.ItemInfo)
local UIKit = require(script.Parent.UIKit)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Settings = require(script.Parent.Parent.Settings)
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
if not Settings.IsTouch then
	make("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -2), Size = UDim2.fromOffset(20, 12), BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Colors.Muted, Text = "[B]" }, openButton)
end
-- Padrão: abaixo da barra de vida/energia (móvel pelo editor de layout)
LayoutManager.Register("Bag", openButton, "Mochila", function(vp, s, inset)
	if Settings.IsTouch then -- toque: logo abaixo da barra de vida (topo esquerdo)
		local hs = math.clamp(math.min(vp.X / 900, vp.Y / 600), 0.6, 1.3) -- escala do HUD
		return Vector2.new((14 + 26 * s) / vp.X, ((inset or 0) + 10 + 48 * hs + 8 + 26 * s) / vp.Y)
	end
	return Vector2.new(0.64, 0.90)
end)

-- Painel --------------------------------------------------------------------------------------------------------------
local gui, guiScale = UIKit.screenGui(player, "InventoryPanel", 12, 600, 480, 0.5, 1.2)
gui.Enabled = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- a dica (tooltip) e o fantasma do arrasto ficam por cima do painel

local panel = make("Frame", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(560, 440),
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

local scroll = make("ScrollingFrame", { Name = "List", Position = UDim2.fromOffset(12, 56), Size = UDim2.new(1, -24, 1, -120), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, panel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, scroll)

-- Lixeira: arraste um poder (pede confirmação) ou uma carta até aqui para descartar
local TRASH_IDLE, TRASH_HOT = Color3.fromRGB(38, 24, 28), Color3.fromRGB(96, 36, 42)
local trashZone = make("Frame", { Name = "Trash", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -10), Size = UDim2.new(1, -24, 0, 42),
	BackgroundColor3 = TRASH_IDLE, BorderSizePixel = 0 }, panel)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, trashZone)
local trashStroke = make("UIStroke", { Color = Colors.Danger, Thickness = 1.5, Transparency = 0.6 }, trashZone)
icon(trashZone, "Trash", 22, Colors.Danger, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0) })
local trashText = make("TextLabel", { Position = UDim2.fromOffset(46, 0), Size = UDim2.new(1, -56, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 13,
	TextColor3 = Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Text = "Lixeira — arraste um poder ou uma carta até aqui para descartar" }, trashZone)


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
	table.insert(lines, { Text = ("Tecla %s. Arraste sobre outro slot para trocar de tecla ou até a lixeira para descartar."):format(CastController.KeyLabels[i]), Color = Colors.Muted, Size = 11 })
	return { Title = def.Name, TitleColor = color, Chips = chips, Lines = lines }
end

local function emptyTip(i: number)
	return { Title = "Slot vazio", TitleColor = Colors.Muted, Chips = {}, Lines = {
		{ Text = ("Tecla %s. Encontre um orbe de poder no mapa e segure F perto dele para coletar."):format(CastController.KeyLabels[i]) },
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
		{ Text = ("Você guarda até %d cartas. Descartar libera espaço (botão Descartar ou arraste até a lixeira)."):format(CardConfig.MaxCards), Color = Colors.Muted, Size = 11 },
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

-- Confirmação ao descartar um poder (perde nível, XP e melhorias) ------------------------------------------------------
local confirmState = nil -- { Slot, PowerId }
local blocker = make("Frame", { Name = "ConfirmBlocker", Visible = false, Active = true, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.45, BorderSizePixel = 0, ZIndex = 70 }, gui)
local dialog = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(340, 0), AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = Colors.PanelDark, BorderSizePixel = 0, ZIndex = 71 }, blocker)
make("UICorner", { CornerRadius = UDim.new(0, 12) }, dialog)
make("UIStroke", { Color = Colors.Danger, Thickness = 2 }, dialog)
make("UIPadding", { PaddingTop = UDim.new(0, 14), PaddingBottom = UDim.new(0, 14), PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) }, dialog)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 10) }, dialog)
make("TextLabel", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 18, TextColor3 = Colors.Danger,
	TextXAlignment = Enum.TextXAlignment.Left, Text = "Descartar poder?" }, dialog)
local confirmMsg = make("TextLabel", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Font = Enum.Font.Gotham,
	TextSize = 14, TextColor3 = Colors.Text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, dialog)
local confirmRow = make("Frame", { LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1 }, dialog)
local yesButton = make("TextButton", { Name = "Yes", Size = UDim2.new(0.5, -5, 1, 0), BackgroundColor3 = Color3.fromRGB(150, 52, 52), Font = Enum.Font.GothamBold, TextSize = 14,
	TextColor3 = Colors.Text, Text = "Descartar" }, confirmRow)
local noButton = make("TextButton", { Name = "No", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0.5, -5, 1, 0),
	BackgroundColor3 = Color3.fromRGB(52, 52, 72), Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Colors.Text, Text = "Cancelar" }, confirmRow)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, yesButton)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, noButton)

local function hideConfirm()
	blocker.Visible = false
	confirmState = nil
end

local function showConfirm(slot: number)
	local s = StateController.Slots[slot]
	local def = s and PowerRegistry.Get(s.Id)
	if not def then return end
	confirmState = { Slot = slot, PowerId = s.Id }
	confirmMsg.Text = ("%s (Nv%d) sai da tecla %s e você perde o XP e as melhorias dele. Não dá para desfazer."):format(def.Name, s.Level, CastController.KeyLabels[slot])
	blocker.Visible = true
end

yesButton.Activated:Connect(function()
	if confirmState then Remotes.DiscardPower:FireServer(confirmState.Slot, confirmState.PowerId) end
	hideConfirm()
end)
noButton.Activated:Connect(hideConfirm)

-- Arrastar e soltar: arraste um poder sobre outro slot (ou um slot vazio) para trocar de tecla; arraste um poder ou uma carta
-- até a lixeira para descartar. O servidor valida tudo.
local slots = {} -- [i] = { Row, Stroke, Color, Transp }
local DRAG_THRESHOLD = 8

local function inside(obj: GuiObject, pos: Vector2): boolean
	local p, sz = obj.AbsolutePosition, obj.AbsoluteSize
	return pos.X >= p.X and pos.X <= p.X + sz.X and pos.Y >= p.Y and pos.Y <= p.Y + sz.Y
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
	local onTrash = active and inside(trashZone, drag.Pos)
	local over = (active and not onTrash) and slotAt(drag.Pos) or nil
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
	trashZone.BackgroundColor3 = onTrash and TRASH_HOT or TRASH_IDLE
	trashStroke.Thickness = onTrash and 3 or 1.5
	trashStroke.Transparency = onTrash and 0 or (active and 0.15 or 0.6)
	trashText.TextColor3 = onTrash and Colors.Text or Colors.Muted
	trashText.Text = onTrash and "Solte para descartar" or "Lixeira — arraste um poder ou uma carta até aqui para descartar"
end

local function endDrag(drop: boolean)
	local d = drag
	if not d then return end
	drag = nil
	if d.Ghost then d.Ghost:Destroy() end
	scroll.ScrollingEnabled = true
	if drop and d.Active then
		if inside(trashZone, d.Pos) then
			if d.Kind == "power" then showConfirm(d.From) else InventoryPanel.Discard(d.Uid) end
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
	make("UIStroke", { Color = d.Color, Thickness = 2 }, ghost)
	make("ImageLabel", { Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(36, 36), BackgroundTransparency = 1, Image = d.Image, ImageColor3 = d.Color, ZIndex = 61 }, ghost)
	make("TextLabel", { Position = UDim2.fromOffset(54, 0), Size = UDim2.new(1, -60, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 14,
		TextColor3 = d.Color, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = d.Label, ZIndex = 61 }, ghost)
	d.Ghost = ghost
	moveGhost()
	paintSlots()
end

-- kind = "power" (ref = slot) ou "card" (ref = uid)
local function pressItem(kind: string, ref: number, input: InputObject, label: string, image: string, color: Color3)
	endDrag(false)
	local p = Vector2.new(input.Position.X, input.Position.Y)
	drag = { Kind = kind, From = kind == "power" and ref or nil, Uid = kind == "card" and ref or nil, Start = p, Pos = p, Input = input, Active = false,
		Label = label, Image = image, Color = color }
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

function InventoryPanel.Refresh()
	local wasDragging = drag ~= nil and drag.Active
	if not wasDragging then hideTip() end
	table.clear(slots)
	if confirmState then
		local cur = StateController.Slots[confirmState.Slot]
		if not (cur and cur.Id == confirmState.PowerId) then hideConfirm() end
	end
	for _, c in scroll:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	order = 0
	updateStats()

	heading("PODERES", "Attack")
	make("TextLabel", { LayoutOrder = nextOrder(), Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Colors.Muted, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		Text = Settings.IsTouch and "Toque em um item para ver o que ele faz. Arraste um poder para outro slot para trocar a tecla, ou até a lixeira para descartar."
			or "Passe o mouse em um item para ver o que ele faz. Arraste um poder para outro slot para trocar a tecla, ou até a lixeira para descartar." }, scroll)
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
		icon(iconHolder, s and "Star" or "Lock", 32, color, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Image = s and Icons.ForPower(s.Id) or Icons.Get("Lock") })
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
					pressItem("power", i, input, ("[%s] %s"):format(key, def.Name), Icons.ForPower(s.Id), color)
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
			make("TextLabel", { Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -160, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 13,
				TextColor3 = Colors.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
				Text = ("%s (%s) +%s %s"):format(def.Name, CardConfig.RarityNames[c.Rarity] or c.Rarity, valueText, CardConfig.StatNames[def.Stat]) }, row)
			local discard = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(104, 32),
				BackgroundColor3 = Color3.fromRGB(86, 42, 42), Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Colors.Text, Text = "Descartar", AutoButtonColor = true }, row)
			make("UICorner", { CornerRadius = UDim.new(0, 8) }, discard)
			make("UIPadding", { PaddingLeft = UDim.new(0, 22) }, discard)
			icon(discard, "Trash", 16, Colors.Text, { Position = UDim2.new(0, -18, 0.5, -8) })
			discard.Activated:Connect(function() InventoryPanel.Discard(c.Uid) end)
			attachTip(row, function() return cardTip(c, def, valueText, rc) end)
			row.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					pressItem("card", c.Uid, input, def.Name, Icons.ForStat(def.Stat), rc)
				end
			end)
		end
	end
end

-- pede ao servidor para trocar dois poderes de slot (a tecla de cada um troca junto); o servidor valida
function InventoryPanel.Swap(a: number, b: number)
	Remotes.SwapSlots:FireServer(a, b)
end

function InventoryPanel.Discard(uid: number)
	Remotes.DiscardCard:FireServer(uid)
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
	hideConfirm()
	if want then InventoryPanel.Refresh() end
end

openButton.Activated:Connect(function() InventoryPanel.Toggle() end)
closeButton.Activated:Connect(function() InventoryPanel.Toggle(false) end)

-- Tecla B: ContextActionService com prioridade alta (não depende de gameProcessed); ignora quando digitando ou editando layout
ContextActionService:BindActionAtPriority("ToggleInventory", function(_, state)
	if state ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Pass end
	if UserInputService:GetFocusedTextBox() or LayoutManager.Editing then return Enum.ContextActionResult.Pass end
	InventoryPanel.Toggle()
	return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.B)

StateController.Changed:Connect(function()
	if gui.Enabled then InventoryPanel.Refresh() end
end)
for _, attr in { "Wins", "Kills", "Coins" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if gui.Enabled then updateStats() end
	end)
end

return InventoryPanel
