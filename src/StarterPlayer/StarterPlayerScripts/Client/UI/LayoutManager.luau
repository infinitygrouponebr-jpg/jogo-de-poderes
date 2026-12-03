-- Posição de todos os elementos móveis do HUD + modo de edição (arrastar). Posições são frações da tela (centro do
-- elemento), então funcionam em qualquer resolução. O botão de engrenagem NÃO é registrado (fixo).
-- Também move o botão de pulo do Roblox (TouchGui) quando existir.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local RS = game:GetService("ReplicatedStorage")

local Icons = require(RS.Shared.Config.Icons)
local Signal = require(RS.Shared.Utilities.Signal)
local Settings = require(script.Parent.Parent.Settings)
local UIKit = require(script.Parent.UIKit)
local make, Colors = UIKit.make, UIKit.Colors

local player = Players.LocalPlayer
local MIN_F, MAX_F = 0.04, 0.96

local LayoutManager = { Editing = false, EditingChanged = Signal.new() }
local items: { [string]: any } = {}

local function guiScale(obj: Instance): number
	local g = obj:FindFirstAncestorOfClass("ScreenGui")
	local s = g and g:FindFirstChildOfClass("UIScale")
	return s and s.Scale or 1
end

local function guiSize(obj: Instance): Vector2
	local g = obj:FindFirstAncestorOfClass("ScreenGui")
	return g and g.AbsoluteSize or workspace.CurrentCamera.ViewportSize
end

local function clampF(v: Vector2): Vector2
	return Vector2.new(math.clamp(v.X, MIN_F, MAX_F), math.clamp(v.Y, MIN_F, MAX_F))
end

local function currentFrac(item): Vector2
	local custom = Settings.Layout[item.id]
	if custom then return custom end
	if item.default then return clampF(item.default(guiSize(item.obj), guiScale(item.obj), GuiService:GetGuiInset().Y)) end
	-- elemento externo sem padrão: deduz da posição atual
	local vp = workspace.CurrentCamera.ViewportSize
	local c = item.obj.AbsolutePosition + GuiService:GetGuiInset() + item.obj.AbsoluteSize / 2
	return Vector2.new(c.X / vp.X, c.Y / vp.Y)
end

local function apply(item)
	local obj = item.obj
	if not obj or not obj.Parent then return end
	local custom = Settings.Layout[item.id]
	if item.external then
		if custom then
			obj.AnchorPoint = Vector2.new(0.5, 0.5)
			obj.Position = UDim2.fromScale(custom.X, custom.Y)
		elseif item.origPos then
			obj.AnchorPoint, obj.Position = item.origAnchor, item.origPos
		end
		return
	end
	obj.AnchorPoint = Vector2.new(0.5, 0.5)
	local f = currentFrac(item)
	obj.Position = UDim2.fromScale(f.X, f.Y)
end

-- id, objeto, rótulo, padrão: function(tamanhoDaTela, escalaDaGui, inset) -> Vector2 (frações)
function LayoutManager.Register(id: string, obj: GuiObject, label: string, default: any)
	local item = { id = id, obj = obj, label = label, default = default }
	items[id] = item
	apply(item)
	local g = obj:FindFirstAncestorOfClass("ScreenGui")
	if g then
		g:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() apply(item) end)
	end
end

function LayoutManager.Set(id: string, frac: Vector2)
	local item = items[id]
	if not item then return end
	Settings.Layout[id] = clampF(frac)
	apply(item)
	Settings.LayoutChanged:Fire()
end

-- reaplica as posições padrão/customizadas (TouchStyle chama quando a tela ou o pulo mudam)
function LayoutManager.Reapply()
	for _, item in items do
		-- externos (pulo do Roblox) sem posição personalizada ficam onde o PlayerModule os põe (a origPos pode ser de outra tela)
		if not (item.external and not Settings.Layout[item.id]) then apply(item) end
	end
end

function LayoutManager.Reset()
	table.clear(Settings.Layout)
	for _, item in items do apply(item) end
	Settings.LayoutChanged:Fire()
end

-- Botão de pulo do Roblox (aparece só em dispositivos de toque) ------------------------------------------------------------
local function findJump(): GuiObject?
	local touchGui = player.PlayerGui:FindFirstChild("TouchGui")
	local frame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	local jump = frame and frame:FindFirstChild("JumpButton")
	return jump and jump:IsA("GuiObject") and jump or nil
end

local function bindJump()
	local jump = findJump()
	local item = items.Jump
	if jump and (not item or item.obj ~= jump) then
		item = { id = "Jump", obj = jump, label = "Pular", external = true, origPos = jump.Position, origAnchor = jump.AnchorPoint }
		items.Jump = item
		apply(item)
	end
end

-- o PlayerModule reposiciona o botão de pulo em alguns eventos: reaplicamos a posição personalizada
local acc = 0
local makeHandle: any -- definida abaixo
local handles: { [string]: Frame } = {}
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.25 then return end
	acc = 0
	bindJump()
	if LayoutManager.Editing and items.Jump and not handles.Jump then handles.Jump = makeHandle(items.Jump) end
	local item = items.Jump
	if item and Settings.Layout.Jump and item.obj.Parent and not LayoutManager.Editing then
		local f = Settings.Layout.Jump
		if item.obj.Position ~= UDim2.fromScale(f.X, f.Y) then apply(item) end
	end
end)

-- Editor ---------------------------------------------------------------------------------------------------------------------
local editorGui: ScreenGui? = nil
local syncConn: RBXScriptConnection? = nil
local dragging: any = nil

local function buildEditor()
	local g = make("ScreenGui", { Name = "LayoutEditor", ResetOnSpawn = false, DisplayOrder = 60, IgnoreGuiInset = true }, player.PlayerGui)
	local dim = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.6, BorderSizePixel = 0, Active = true }, g)

	local bar = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(440, 46), BackgroundColor3 = Colors.PanelDark, BorderSizePixel = 0, ZIndex = 100 }, g)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, bar)
	make("UIStroke", { Color = Colors.Accent, Thickness = 2 }, bar)
	make("UIScale", { Scale = 0.85 }, bar)
	make("ImageLabel", { BackgroundTransparency = 1, Image = Icons.Get("Wheel"), ImageColor3 = Colors.Accent, Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(30, 30), ZIndex = 101 }, bar)
	make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(44, 0), Size = UDim2.fromOffset(190, 46), Font = Enum.Font.GothamBold, TextSize = 14,
		TextColor3 = Colors.Text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "Arraste os botões para onde quiser", ZIndex = 101 }, bar)

	local function barButton(text: string, iconKey: string, x: number, color: Color3)
		local b = make("TextButton", { Position = UDim2.fromOffset(x, 5), Size = UDim2.fromOffset(100, 36), BackgroundColor3 = color, Font = Enum.Font.GothamBold, TextSize = 13,
			TextColor3 = Colors.Text, Text = text, AutoButtonColor = true, ZIndex = 101 }, bar)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
		make("UIPadding", { PaddingLeft = UDim.new(0, 26) }, b)
		make("ImageLabel", { BackgroundTransparency = 1, Image = Icons.Get(iconKey), ImageColor3 = Colors.Text, Position = UDim2.new(0, -22, 0.5, -9), Size = UDim2.fromOffset(18, 18), ZIndex = 102 }, b)
		return b
	end
	local reset = barButton("Padrão", "Rebirth", 236, Color3.fromRGB(80, 60, 40))
	local done = barButton("Concluir", "Verify", 338, Color3.fromRGB(40, 100, 60))
	reset.Activated:Connect(function() LayoutManager.Reset() end)
	done.Activated:Connect(function() LayoutManager.SetEditing(false) end)
	return g
end

function makeHandle(item)
	local h = make("Frame", { Name = item.id, BackgroundColor3 = Colors.Accent, BackgroundTransparency = 0.82, BorderSizePixel = 0, Active = true, ZIndex = 50 }, editorGui)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, h)
	make("UIStroke", { Color = Colors.Accent, Thickness = 2, Transparency = 0.1 }, h)
	make("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -2), Size = UDim2.fromOffset(110, 16), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 12, TextColor3 = Colors.Accent, TextStrokeTransparency = 0.4, Text = item.label, ZIndex = 51 }, h)
	h.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = { id = item.id, input = input, start = input.Position, startFrac = currentFrac(item) }
		end
	end)
	return h
end

-- durante a edição, os controles do Roblox ficam desativados (o personagem não anda/pula enquanto arrasta botões)
local function setCharacterControls(enabled: boolean)
	task.spawn(pcall, function()
		local pm = require(player.PlayerScripts:WaitForChild("PlayerModule", 2))
		local controls = pm:GetControls()
		if enabled then controls:Enable() else controls:Disable() end
	end)
end

function LayoutManager.SetEditing(on: boolean)
	if on == LayoutManager.Editing then return end
	LayoutManager.Editing = on
	setCharacterControls(not on)
	if on then
		bindJump()
		editorGui = buildEditor()
		for id, item in items do handles[id] = makeHandle(item) end
		syncConn = RunService.RenderStepped:Connect(function()
			for id, h in handles do
				local obj = items[id].obj
				if obj and obj.Parent then
					local p, s = obj.AbsolutePosition, obj.AbsoluteSize
					-- AbsolutePosition é relativo à origem abaixo do inset; o editor usa a tela inteira
					local inset = GuiService:GetGuiInset()
					h.Position = UDim2.fromOffset(p.X + inset.X, p.Y + inset.Y)
					h.Size = UDim2.fromOffset(s.X, s.Y)
					h.ZIndex = 50 + math.clamp(math.floor(300000 / math.max(s.X * s.Y, 1)), 0, 40) -- menores ficam por cima
					h.Visible = true
				else
					h.Visible = false
				end
			end
		end)
	else
		dragging = nil
		if syncConn then syncConn:Disconnect() syncConn = nil end
		table.clear(handles)
		if editorGui then editorGui:Destroy() editorGui = nil end
	end
	LayoutManager.EditingChanged:Fire(on)
end

UserInputService.InputChanged:Connect(function(input)
	if not dragging or not editorGui then return end
	local isMove = input == dragging.input
		or (input.UserInputType == Enum.UserInputType.MouseMovement and dragging.input.UserInputType == Enum.UserInputType.MouseButton1)
	if not isMove then return end
	local vp = editorGui.AbsoluteSize
	local d = input.Position - dragging.start
	LayoutManager.Set(dragging.id, dragging.startFrac + Vector2.new(d.X / vp.X, d.Y / vp.Y))
end)

UserInputService.InputEnded:Connect(function(input)
	if dragging and (input == dragging.input or input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		dragging = nil
	end
end)

return LayoutManager
