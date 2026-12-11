-- Interface de loot: anúncios de evento, itens coletados e painel de "qual poder substituir?".
-- Só envia pedidos (EquipSwap); o servidor decide.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Clock = require(RS.Shared.Utilities.Clock)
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

local gui = make("ScreenGui", { Name = "LootUI", ResetOnSpawn = false, DisplayOrder = 7 }, player:WaitForChild("PlayerGui"))
local scale = make("UIScale", {}, gui)
local function updateScale()
	local v = gui.AbsoluteSize
	scale.Scale = math.clamp(math.min(v.X / 900, v.Y / 600), 0.6, 1.3)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
updateScale()

-- Banner de anúncios (abaixo do indicador de partida, sem cobrir o HUD)
local banner = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 50), Size = UDim2.fromOffset(420, 30),
	BackgroundColor3 = Color3.fromRGB(60, 30, 20), BackgroundTransparency = 0.25, Font = Enum.Font.GothamBold, TextSize = 16,
	TextColor3 = Color3.fromRGB(255, 220, 140), Text = "", Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, banner)
local bannerId = 0
local function showBanner(text: string, seconds: number)
	bannerId += 1
	local mine = bannerId
	banner.Text = text
	banner.Visible = true
	task.delay(seconds, function()
		if bannerId == mine then banner.Visible = false end
	end)
end

Remotes:WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if type(data) ~= "table" then return end
	if kind == "Announce" and type(data.Text) == "string" then
		showBanner(data.Text, tonumber(data.Seconds) or 5)
	elseif kind == "LootGained" and type(data.Lines) == "table" then
		for _, l in data.Lines do
			if type(l) == "string" then HUD.ShowFeed(l, Color3.fromRGB(190, 255, 190)) end
		end
	elseif kind == "Notice" and type(data.Text) == "string" then
		HUD.ShowFeed(data.Text, Color3.fromRGB(255, 200, 120))
	end
end)

-- Painel de substituição de poder
local panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.55), Size = UDim2.fromOffset(380, 60),
	BackgroundColor3 = Color3.fromRGB(22, 22, 30), BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.Y, Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
make("UIStroke", { Color = Color3.fromRGB(120, 220, 255), Thickness = 2 }, panel)
make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, panel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center }, panel)
local title = make("TextLabel", { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
	TextSize = 16, TextColor3 = Color3.fromRGB(120, 220, 255), TextWrapped = true, Text = "" }, panel)
make("UIPadding", { PaddingLeft = UDim.new(0, 44) }, title)
local titleIcon = make("ImageLabel", { Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(36, 36), BackgroundTransparency = 1, ImageColor3 = Color3.fromRGB(120, 220, 255) }, title)
local buttons = {}
local shownKey

local function clear()
	for _, b in buttons do b:Destroy() end
	table.clear(buttons)
end

local function refresh()
	local pp = StateController.PendingPickup
	if not pp then
		panel.Visible = false
		shownKey = nil
		clear()
		return
	end
	panel.Visible = true
	local key = pp.PowerId .. ":" .. tostring(pp.ExpiresAt)
	if key == shownKey then return end
	shownKey = key
	clear()
	title.Text = ("Novo poder: %s\nQual poder substituir?"):format(pp.PowerName)
	titleIcon.Image = Icons.ForPower(pp.PowerId)
	titleIcon.ImageColor3 = Icons.PowerTint(pp.PowerId, Color3.fromRGB(120, 220, 255))
	for i = 1, 3 do
		local s = StateController.Slots[i]
		local def = s and PowerRegistry.Get(s.Id)
		local b = make("TextButton", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 42), BackgroundColor3 = Color3.fromRGB(40, 40, 55),
			Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Color3.new(1, 1, 1),
			Text = def and ("%d. %s (Nv%d)"):format(i, def.Name, s.Level) or ("%d. Vazio"):format(i) }, panel)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
		make("UIPadding", { PaddingLeft = UDim.new(0, 44) }, b)
		b.TextXAlignment = Enum.TextXAlignment.Left
		if s then
			local colors = { Mobility = Color3.fromRGB(80, 220, 255), Control = Color3.fromRGB(150, 130, 255), Attack = Color3.fromRGB(255, 130, 50), Defense = Color3.fromRGB(90, 230, 130) }
			make("ImageLabel", { Position = UDim2.new(0, -38, 0.5, -15), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 1,
				Image = Icons.ForPower(s.Id), ImageColor3 = Icons.PowerTint(s.Id, colors[s.Category] or Color3.new(1, 1, 1)) }, b)
		end
		b.Activated:Connect(function() Remotes.EquipSwap:FireServer(i) end)
		table.insert(buttons, b)
	end
	local cancel = make("TextButton", { LayoutOrder = 10, Size = UDim2.new(1, 0, 0, 36), BackgroundColor3 = Color3.fromRGB(70, 35, 35),
		Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), Text = "Cancelar" }, panel)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, cancel)
	cancel.Activated:Connect(function() Remotes.EquipSwap:FireServer(0) end)
	table.insert(buttons, cancel)
end

StateController.Changed:Connect(refresh)
refresh()

return {}
