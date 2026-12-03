-- Inventário completo: poderes (ícone, nível, XP, atributos reais, fraqueza), cartas (com descarte), estatísticas
-- permanentes e configurações. Só lê o estado replicado e envia pedidos (DiscardCard); o servidor valida.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local RS = game:GetService("ReplicatedStorage")

local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local PowerStats = require(RS.Shared.Utilities.PowerStats)
local CardConfig = require(RS.Shared.Config.Cards)
local Icons = require(RS.Shared.Config.Icons)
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
		Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = Colors.Muted, Text = "[I]" }, openButton)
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
local gui = UIKit.screenGui(player, "InventoryPanel", 12, 600, 480, 0.5, 1.2)
gui.Enabled = false

local panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(560, 440),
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

local scroll = make("ScrollingFrame", { Position = UDim2.fromOffset(12, 56), Size = UDim2.new(1, -24, 1, -68), BackgroundTransparency = 1, BorderSizePixel = 0,
	ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, panel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 6) }, scroll)


local order = 0
local function nextOrder() order += 1 return order end

local function heading(text: string, iconKey: string)
	local h = make("Frame", { LayoutOrder = nextOrder(), Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1 }, scroll)
	icon(h, iconKey, 18, Colors.Muted, { Position = UDim2.fromOffset(0, 4) })
	make("TextLabel", { Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -24, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 14,
		TextColor3 = Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Text = text }, h)
end

local function statLine(stats): string
	local parts = {}
	local function add(label: string, v, fmt)
		if v and v ~= 0 then table.insert(parts, ("%s %s"):format(label, (fmt or "%g"):format(v))) end
	end
	add("Dano", stats.Damage, "%.0f")
	add("Absorção", stats.Absorb, "%.0f")
	add("Recarga", stats.Cooldown, "%.1fs")
	add("Energia", stats.EnergyCost, "%.0f")
	add("Conjuração", stats.CastTime, "%.2fs")
	add("Alcance", stats.Range, "%.0f")
	add("Área", stats.AreaRadius, "%.0f")
	add("Duração", stats.Duration, "%.1fs")
	add("Controle", stats.ControlDuration, "%.1fs")
	return table.concat(parts, " • ")
end

local function updateStats()
	statsLabel.Text = ("%d vitórias • %d elim. • %d moedas"):format(player:GetAttribute("Wins") or 0, player:GetAttribute("Kills") or 0, player:GetAttribute("Coins") or 0)
end

function InventoryPanel.Refresh()
	for _, c in scroll:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	order = 0
	updateStats()

	heading("PODERES", "Attack")
	for i = 1, 3 do
		local s = StateController.Slots[i]
		local color = Colors.Muted
		local def = s and PowerRegistry.Get(s.Id)
		if def then color = Colors.Category[def.Category] or Colors.Text end
		local row = make("Frame", { LayoutOrder = nextOrder(), Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Colors.Row, BorderSizePixel = 0 }, scroll)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, row)
		make("UIStroke", { Color = color, Thickness = 1.5, Transparency = s and 0.2 or 0.7 }, row)
		make("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, row)
		make("UISizeConstraint", { MinSize = Vector2.new(0, 66) }, row)
		-- ícone grande à esquerda (dentro do padding)
		local iconHolder = make("Frame", { Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(48, 48), BackgroundColor3 = Color3.fromRGB(16, 16, 24), BorderSizePixel = 0 }, row)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, iconHolder)
		icon(iconHolder, s and "Star" or "Lock", 32, color, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Image = s and Icons.ForPower(s.Id) or Icons.Get("Lock") })
		local content = make("Frame", { Position = UDim2.fromOffset(58, 0), Size = UDim2.new(1, -58, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, row)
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
		else
			line(("[%s] Vazio — encontre um orbe, baú ou altar"):format(key), Colors.Muted, 14)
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
			local row = make("Frame", { LayoutOrder = nextOrder(), Size = UDim2.new(1, -8, 0, 44), BackgroundColor3 = Colors.Row, BorderSizePixel = 0 }, scroll)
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
		end
	end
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
	if want then InventoryPanel.Refresh() end
end

openButton.Activated:Connect(function() InventoryPanel.Toggle() end)
closeButton.Activated:Connect(function() InventoryPanel.Toggle(false) end)

-- Tecla I: ContextActionService com prioridade alta (não depende de gameProcessed); ignora quando digitando ou editando layout
ContextActionService:BindActionAtPriority("ToggleInventory", function(_, state)
	if state ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Pass end
	if UserInputService:GetFocusedTextBox() or LayoutManager.Editing then return Enum.ContextActionResult.Pass end
	InventoryPanel.Toggle()
	return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.I)

StateController.Changed:Connect(function()
	if gui.Enabled then InventoryPanel.Refresh() end
end)
for _, attr in { "Wins", "Kills", "Coins" } do
	player:GetAttributeChangedSignal(attr):Connect(function()
		if gui.Enabled then updateStats() end
	end)
end

return InventoryPanel
