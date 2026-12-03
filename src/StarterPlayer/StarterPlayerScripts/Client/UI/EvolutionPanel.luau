-- Painel de escolha de evolução (nível 2). A escolha é só um pedido; o servidor valida.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Icons = require(RS.Shared.Config.Icons)
local Remotes = RS:WaitForChild("Remotes")
local ChooseRemote = Remotes:WaitForChild("ChooseUpgrade")

local player = Players.LocalPlayer

local function make(class: string, props: { [string]: any }, parent: Instance?)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end

local gui = make("ScreenGui", { Name = "EvolutionPanel", ResetOnSpawn = false, DisplayOrder = 8, Enabled = false }, player:WaitForChild("PlayerGui"))
local scale = make("UIScale", {}, gui)
local function updateScale()
	local v = gui.AbsoluteSize
	scale.Scale = math.clamp(math.min(v.X / 900, v.Y / 600), 0.6, 1.3)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
updateScale()

local panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.38), Size = UDim2.fromOffset(380, 60),
	BackgroundColor3 = Color3.fromRGB(22, 22, 30), BorderSizePixel = 0, AutomaticSize = Enum.AutomaticSize.Y }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 10) }, panel)
make("UIStroke", { Color = Color3.fromRGB(255, 220, 90), Thickness = 2 }, panel)
make("UIPadding", { PaddingTop = UDim.new(0, 12), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, panel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center }, panel)

local title = make("TextLabel", { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
	TextSize = 16, TextColor3 = Color3.fromRGB(255, 220, 90), Text = "" }, panel)
make("UIPadding", { PaddingLeft = UDim.new(0, 30) }, title)
make("ImageLabel", { Position = UDim2.fromOffset(0, 2), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Image = Icons.Get("Upgrade"), ImageColor3 = Color3.fromRGB(255, 220, 90) }, title)

local buttons = {}
local function clear()
	for _, b in buttons do b:Destroy() end
	table.clear(buttons)
end

local shownKey = nil
local function refresh()
	local pu = StateController.PendingUpgrade
	if not pu then
		gui.Enabled = false
		shownKey = nil
		clear()
		return
	end
	local key = pu.Slot .. ":" .. pu.Level .. ":" .. pu.PowerId
	gui.Enabled = true
	if key == shownKey then return end
	shownKey = key
	clear()
	title.Text = ("%s → Nível %d: escolha uma melhoria"):format(pu.PowerName, pu.Level)
	for i, opt in pu.Options do
		local b = make("TextButton", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Color3.fromRGB(40, 40, 55),
			Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = Color3.new(1, 1, 1), Text = opt.Name, AutoButtonColor = true }, panel)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
		b.Activated:Connect(function()
			ChooseRemote:FireServer(pu.Slot, opt.Id)
		end)
		table.insert(buttons, b)
	end
end

StateController.Changed:Connect(refresh)
refresh()

return {}
