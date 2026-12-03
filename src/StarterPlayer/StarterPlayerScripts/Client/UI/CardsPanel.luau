-- Lista compacta dos atributos de cartas (valor atual / teto). Fica na lateral esquerda, longe do HUD principal.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CardConfig = require(RS.Shared.Config.Cards)
local Icons = require(RS.Shared.Config.Icons)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local HUD = require(script.Parent.HUD)
local Remotes = RS:WaitForChild("Remotes")

local player = Players.LocalPlayer

local function make(class: string, props: { [string]: any }, parent: Instance?)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end

local gui = make("ScreenGui", { Name = "CardsPanel", ResetOnSpawn = false, DisplayOrder = 4 }, player:WaitForChild("PlayerGui"))
local scale = make("UIScale", {}, gui)
local function updateScale()
	local v = gui.AbsoluteSize
	scale.Scale = math.clamp(math.min(v.X / 900, v.Y / 600), 0.6, 1.3)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
updateScale()

local panel = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(170, 40),
	BackgroundColor3 = Color3.fromRGB(20, 20, 25), BackgroundTransparency = 0.3, BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.Y, Visible = false }, gui)
-- toque: a lateral esquerda tem vida, mochila e eliminações no topo; a lista começa logo abaixo das eliminações
do
	local okS, Settings = pcall(require, script.Parent.Parent:FindFirstChild("Settings"))
	if okS and Settings and Settings.IsTouch then
		local function place()
			local hud = player.PlayerGui:FindFirstChild("HUD")
			local feed = hud and hud:FindFirstChild("Feed")
			if not feed then return end
			local y = feed.AbsolutePosition.Y + feed.AbsoluteSize.Y + 6 - gui.AbsolutePosition.Y
			panel.AnchorPoint = Vector2.new(0, 0)
			panel.Position = UDim2.new(0, 8, 0, y / math.max(scale.Scale, 0.01))
		end
		task.spawn(function()
			local hud = player.PlayerGui:WaitForChild("HUD", 30)
			local feed = hud and hud:WaitForChild("Feed", 30)
			if not feed then return end
			feed:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
			feed:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
			scale:GetPropertyChangedSignal("Scale"):Connect(place)
			place()
		end)
	end
end
make("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)
make("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, panel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, panel)

local header = make("TextLabel", { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 16), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
	TextSize = 13, TextColor3 = Color3.fromRGB(255, 220, 120), TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, panel)

local STAT_ORDER = { "Health", "Resist", "Speed", "Energy", "Regen", "Precision", "Lifesteal" }
local rows = {}
for i, stat in STAT_ORDER do
	local row = make("Frame", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Visible = false }, panel)
	make("ImageLabel", { Name = "StatIcon", Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(14, 14), BackgroundTransparency = 1, Image = Icons.ForStat(stat), ImageColor3 = Color3.fromRGB(150, 215, 255) }, row)
	local label = make("TextLabel", { Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -18, 0, 14), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12,
		TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, row)
	local back = make("Frame", { Position = UDim2.fromOffset(0, 17), Size = UDim2.new(1, 0, 0, 5), BackgroundColor3 = Color3.fromRGB(45, 45, 55), BorderSizePixel = 0 }, row)
	local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(120, 200, 255) }, back)
	rows[stat] = { row = row, label = label, fill = fill }
end

local function fmt(stat: string, v: number): string
	if stat == "Regen" then return ("%.1f/s"):format(v) end
	return ("%d%%"):format(math.round(v * 100))
end

local function refresh()
	local count = #StateController.Cards
	panel.Visible = count > 0
	header.Text = ("Cartas %d/%d"):format(count, CardConfig.MaxCards)
	for stat, r in rows do
		local raw = StateController.CardTotals[stat]
		if raw and raw > 0 then
			local cap = CardConfig.Caps[stat]
			local v = StateController.CardAgg[stat] or 0
			local maxed = raw >= cap - 1e-6
			r.row.Visible = true
			r.label.Text = ("%s +%s%s"):format(CardConfig.StatNames[stat], fmt(stat, v), maxed and "  MAX" or ("  / " .. fmt(stat, cap)))
			r.fill.Size = UDim2.fromScale(math.clamp(v / cap, 0, 1), 1)
			r.fill.BackgroundColor3 = maxed and Color3.fromRGB(255, 200, 80) or Color3.fromRGB(120, 200, 255)
		else
			r.row.Visible = false
		end
	end
end

StateController.Changed:Connect(refresh)
refresh()

Remotes:WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if kind == "CardGranted" and type(data) == "table" then
		local def = CardConfig.Cards[data.CardId]
		if def then
			HUD.ShowFeed(("Carta %s: %s"):format((CardConfig.RarityNames[data.Rarity] or ""):lower(), def.Name), Color3.fromRGB(150, 230, 255))
		end
	end
end)

return {}
