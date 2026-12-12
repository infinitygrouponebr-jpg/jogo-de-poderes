-- Indicador textual da zona + aviso "fora da zona". Posicionado abaixo do banner, sem cobrir o HUD.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Clock = require(RS.Shared.Utilities.Clock)
local ZoneConfig = require(RS.Shared.Config.Zone)
local ZoneController = require(script.Parent.Parent.Controllers.ZoneController)
local Icons = require(RS.Shared.Config.Icons)

local player = Players.LocalPlayer

local function make(class: string, props: { [string]: any }, parent: Instance?)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end

local gui = make("ScreenGui", { Name = "ZoneUI", ResetOnSpawn = false, DisplayOrder = 3 }, player:WaitForChild("PlayerGui"))
local scale = make("UIScale", {}, gui)
local function updateScale()
	local v = gui.AbsoluteSize
	scale.Scale = math.clamp(math.min(v.X / 900, v.Y / 600), 0.6, 1.3)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
updateScale()

-- a tinta do gás cobre a tela inteira: vai numa ScreenGui própria, sem margem de área segura (no celular com entalhe a tinta ficava recuada)
local tintGui = make("ScreenGui", { Name = "ZoneTint", ResetOnSpawn = false, DisplayOrder = 3, IgnoreGuiInset = true,
	ScreenInsets = Enum.ScreenInsets.None }, player:WaitForChild("PlayerGui"))
local tint = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(120, 108, 130), BackgroundTransparency = 0.86,
	BorderSizePixel = 0, Visible = false, Active = false }, tintGui)

local label = make("TextLabel", { Name = "ZoneLabel", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 86), Size = UDim2.fromOffset(300, 24),
	BackgroundColor3 = Color3.fromRGB(20, 20, 25), BackgroundTransparency = 0.3, Font = Enum.Font.GothamBold, TextSize = 14,
	TextColor3 = Color3.new(1, 1, 1), Text = "", Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, label)
make("UIPadding", { PaddingLeft = UDim.new(0, 24) }, label)
make("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, -20, 0.5, 0), Size = UDim2.fromOffset(16, 16), BackgroundTransparency = 1, Image = Icons.Get("Pin"), ImageColor3 = Color3.fromRGB(255, 120, 100) }, label)

local warning = make("TextLabel", { Name = "ZoneWarning", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 114), Size = UDim2.fromOffset(300, 28),
	BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 22, TextColor3 = Color3.fromRGB(240, 170, 100),
	TextStrokeTransparency = 0.3, Text = "VOCÊ ESTÁ NO GÁS!", Visible = false }, gui)

RunService.RenderStepped:Connect(function()
	if gui:GetAttribute("AuditForce") then
		label.Text = "Zona 5/5 — FECHANDO 99s"
		label.Visible = true
		warning.Visible = true
		return
	end
	local stage = ZoneController.Stage
	if stage == "Idle" then
		label.Visible = false
		warning.Visible = false
		tint.Visible = false
		return
	end
	local now = Clock.Now()
	local remaining = math.max(0, ZoneController.NextChange - now)
	local total = #ZoneConfig.Phases
	if stage == "Hold" then
		label.Text = ("Gás %d/%d — avança em %ds"):format(ZoneController.Phase, total, math.ceil(remaining))
		label.TextColor3 = Color3.new(1, 1, 1)
	elseif stage == "Shrink" then
		label.Text = ("Gás %d/%d — AVANÇANDO %ds"):format(ZoneController.Phase, total, math.ceil(remaining))
		label.TextColor3 = Color3.fromRGB(240, 170, 100)
	elseif stage == "Final" then
		label.Text = "Gás final"
		label.TextColor3 = Color3.fromRGB(240, 140, 90)
	else
		label.Text = ("Gás %d/%d parado"):format(ZoneController.Phase, total)
	end
	label.Visible = true
	warning.Visible = ZoneController.Outside
	tint.Visible = ZoneController.Outside
end)

return {}
