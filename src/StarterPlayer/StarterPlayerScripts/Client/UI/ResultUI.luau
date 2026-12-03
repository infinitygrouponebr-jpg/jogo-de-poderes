-- Tela de resultado: vencedor e estatísticas de todos (colocação, eliminações, dano, poderes, cartas, recompensa).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Icons = require(RS.Shared.Config.Icons)
local Remotes = RS:WaitForChild("Remotes")

local player = Players.LocalPlayer

local function make(class: string, props: { [string]: any }, parent: Instance?)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end

local gui = make("ScreenGui", { Name = "ResultUI", ResetOnSpawn = false, DisplayOrder = 20, Enabled = false }, player:WaitForChild("PlayerGui"))
local scale = make("UIScale", {}, gui)
local function updateScale()
	local v = gui.AbsoluteSize
	scale.Scale = math.clamp(math.min(v.X / 700, v.Y / 480), 0.55, 1.2)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
updateScale()

local panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(640, 400),
	BackgroundColor3 = Color3.fromRGB(18, 18, 26), BorderSizePixel = 0 }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 12) }, panel)
make("UIStroke", { Color = Color3.fromRGB(255, 220, 90), Thickness = 2 }, panel)
local title = make("TextLabel", { Size = UDim2.new(1, 0, 0, 50), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 28,
	TextColor3 = Color3.fromRGB(255, 220, 90), Text = "" }, panel)
make("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 16, 0.5, 0), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = Icons.Get("Trophy"), ImageColor3 = Color3.fromRGB(255, 220, 90) }, title)
make("ImageLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, Image = Icons.Get("Medal"), ImageColor3 = Color3.fromRGB(255, 220, 90) }, title)
local sub = make("TextLabel", { Position = UDim2.fromOffset(0, 46), Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Font = Enum.Font.Gotham,
	TextSize = 14, TextColor3 = Color3.fromRGB(190, 190, 205), Text = "" }, panel)
local header = make("TextLabel", { Position = UDim2.fromOffset(16, 74), Size = UDim2.new(1, -32, 0, 20), BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.fromRGB(150, 150, 170), TextXAlignment = Enum.TextXAlignment.Left,
	Text = "#   JOGADOR            ELIM   DANO   CARTAS   RECOMPENSA   PODERES" }, panel)
local list = make("ScrollingFrame", { Position = UDim2.fromOffset(16, 96), Size = UDim2.new(1, -32, 1, -112), BackgroundTransparency = 1,
	BorderSizePixel = 0, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, panel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3) }, list)

local function clear()
	for _, c in list:GetChildren() do
		if c:IsA("TextLabel") then c:Destroy() end
	end
end

local function show(result)
	clear()
	if #result.Winners > 0 then
		title.Text = "VITÓRIA: " .. table.concat(result.Winners, ", ")
	else
		title.Text = "EMPATE"
	end
	sub.Text = ("Modo %s • duração %d:%02d"):format(result.Mode, result.Duration // 60, result.Duration % 60)
	for i, p in result.Players do
		local names = {}
		for _, id in p.PowersUsed do
			local def = PowerRegistry.Get(id)
			table.insert(names, def and def.Name or id)
		end
		local mine = p.Name == player.Name
		local row = make("TextLabel", {
			LayoutOrder = i, Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = mine and Color3.fromRGB(60, 55, 25) or Color3.fromRGB(28, 28, 38),
			BorderSizePixel = 0, Font = Enum.Font.Gotham, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = p.Winner and Color3.fromRGB(255, 230, 120) or Color3.new(1, 1, 1), TextTruncate = Enum.TextTruncate.AtEnd,
			Text = ("  %d   %-14s  %3d   %4d   %4d    +%-6d  %s"):format(p.Placement, p.Name:sub(1, 14), p.Kills, p.Damage, p.CardsCollected, p.Reward, table.concat(names, ", ")),
		}, list)
		make("UIPadding", { PaddingLeft = UDim.new(0, 26) }, row)
		if p.Winner then
			make("ImageLabel", { Position = UDim2.new(0, -22, 0.5, -9), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1, Image = Icons.Get("Crown"), ImageColor3 = Color3.fromRGB(255, 220, 90) }, row)
		end
	end
	gui.Enabled = true
end

Remotes:WaitForChild("MatchState").OnClientEvent:Connect(function(state, _endsAt, _alive, result)
	if state == "Result" and type(result) == "table" and type(result.Players) == "table" then
		show(result)
	else
		gui.Enabled = false
	end
end)

return {}
