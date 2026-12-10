-- Engrenagem fixa (canto superior direito) + painel de configurações com abas: Áudio, Gráficos, Controles.
-- Controles: editor de layout (mover e redimensionar os botões do HUD, inclusive o mapa; mover o pulo do Roblox), restaurar padrão
-- e, no PC, a troca das teclas (dash, agachar, poderes, defender, coletar, mapa, mochila...: Client.Keybinds).
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")

local Icons = require(RS.Shared.Config.Icons)
local UIKit = require(script.Parent.UIKit)
local Settings = require(script.Parent.Parent.Settings)
local LayoutManager = require(script.Parent.LayoutManager)
local Keybinds = require(script.Parent.Parent.Keybinds)
local ContextActionService = game:GetService("ContextActionService")
local make, Colors = UIKit.make, UIKit.Colors

local player = Players.LocalPlayer
local SettingsPanel = {}

-- Botão da engrenagem (fixo, não registrado no LayoutManager) -------------------------------------------------------------
local gearGui = UIKit.screenGui(player, "SettingsButton", 8, 900, 600, 0.9, 1.3)
gearGui.IgnoreGuiInset = true
local gear = make("TextButton", { Name = "Gear", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(Settings.IsTouch and 0.965 or 0.975, Settings.IsTouch and 0.15 or 0.08),
	Size = UDim2.fromOffset(52, 52), BackgroundColor3 = Colors.Panel, BackgroundTransparency = 0.1, Text = "", AutoButtonColor = true }, gearGui)
make("UICorner", { CornerRadius = UDim.new(0, 12) }, gear)
make("UIStroke", { Color = Colors.Accent, Thickness = 2 }, gear)
make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1,
	Image = Icons.Get("Settings"), ImageColor3 = Colors.Accent }, gear)

-- Painel -------------------------------------------------------------------------------------------------------------------
local gui = UIKit.screenGui(player, "SettingsPanel", 13, 600, 480, 0.5, 1.2)
gui.Enabled = false

local panel = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(520, 420),
	BackgroundColor3 = Colors.PanelDark, BorderSizePixel = 0 }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, panel)
make("UIStroke", { Color = Colors.Accent, Thickness = 2 }, panel)

local header = make("Frame", { Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = Color3.fromRGB(30, 30, 44), BorderSizePixel = 0 }, panel)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, header)
make("ImageLabel", { Position = UDim2.fromOffset(14, 9), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 1, Image = Icons.Get("Settings"), ImageColor3 = Colors.Accent }, header)
make("TextLabel", { Position = UDim2.fromOffset(52, 0), Size = UDim2.new(1, -120, 1, 0), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 22,
	TextColor3 = Colors.Accent, TextXAlignment = Enum.TextXAlignment.Left, Text = "CONFIGURAÇÕES" }, header)
local closeButton = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(46, 34),
	BackgroundColor3 = Color3.fromRGB(80, 38, 38), Text = "" }, header)
make("UICorner", { CornerRadius = UDim.new(0, 8) }, closeButton)
make("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Image = Icons.Get("Close"), ImageColor3 = Colors.Text }, closeButton)

-- abas
local tabsBar = make("Frame", { Position = UDim2.fromOffset(12, 56), Size = UDim2.new(1, -24, 0, 42), BackgroundTransparency = 1 }, panel)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8) }, tabsBar)
local content = make("Frame", { Position = UDim2.fromOffset(12, 106), Size = UDim2.new(1, -24, 1, -118), BackgroundTransparency = 1 }, panel)

local tabs: { [string]: { button: TextButton, page: ScrollingFrame, refresh: (() -> ())? } } = {}
local currentTab = "Audio"

local function newPage()
	local page = make("ScrollingFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = false }, content)
	make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, page)
	return page
end

local function selectTab(name: string)
	currentTab = name
	for n, t in tabs do
		local on = n == name
		t.page.Visible = on
		t.button.BackgroundColor3 = on and Color3.fromRGB(70, 60, 24) or Colors.Row
		t.button:FindFirstChildOfClass("UIStroke").Transparency = on and 0 or 1
	end
end

local function addTab(name: string, label: string, iconKey: string)
	local b = make("TextButton", { Size = UDim2.fromOffset(150, 40), BackgroundColor3 = Colors.Row, Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Colors.Text,
		Text = label, AutoButtonColor = true }, tabsBar)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	make("UIStroke", { Color = Colors.Accent, Thickness = 2, Transparency = 1 }, b)
	make("UIPadding", { PaddingLeft = UDim.new(0, 30) }, b)
	make("ImageLabel", { Position = UDim2.new(0, -26, 0.5, -11), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Image = Icons.Get(iconKey), ImageColor3 = Colors.Accent }, b)
	local page = newPage()
	tabs[name] = { button = b, page = page }
	b.Activated:Connect(function() selectTab(name) end)
	return page
end

-- Componentes ---------------------------------------------------------------------------------------------------------------
local function row(page: Instance, order: number, height: number?)
	local r = make("Frame", { LayoutOrder = order, Size = UDim2.new(1, -8, 0, height or 52), BackgroundColor3 = Colors.Row, BorderSizePixel = 0 }, page)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, r)
	return r
end

local function rowLabel(r: Instance, text: string, iconKey: string)
	make("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, Image = Icons.Get(iconKey), ImageColor3 = Colors.Accent }, r)
	make("TextLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 46, 0.5, 0), Size = UDim2.fromOffset(120, 24), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 14, TextColor3 = Colors.Text, TextXAlignment = Enum.TextXAlignment.Left, Text = text }, r)
end

local function pill(r: Instance, text: string, x: number, w: number)
	local b = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, x, 0.5, 0), Size = UDim2.fromOffset(w, 36), BackgroundColor3 = Color3.fromRGB(50, 50, 70),
		Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Colors.Text, Text = text, AutoButtonColor = true }, r)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end

-- slider horizontal (arrastar com mouse ou toque)
local function slider(r: Instance, getValue: () -> number, setValue: (number) -> ())
	local hit = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -118, 0.5, 0), Size = UDim2.fromOffset(150, 36), BackgroundTransparency = 1, Text = "" }, r)
	local track = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 8), BackgroundColor3 = Color3.fromRGB(14, 14, 20), BorderSizePixel = 0 }, hit)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
	local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Colors.Accent, BorderSizePixel = 0 }, track)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
	local knob = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(20, 20), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, track)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)
	local pct = make("TextLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -272, 0.5, 0), Size = UDim2.fromOffset(40, 20), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 13, TextColor3 = Colors.Muted, Text = "" }, r)
	local function show()
		local v = getValue()
		fill.Size = UDim2.fromScale(v, 1)
		knob.Position = UDim2.fromScale(v, 0.5)
		pct.Text = math.round(v * 100) .. "%"
	end
	local active: InputObject? = nil
	local function fromX(x: number)
		setValue(math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1))
	end
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			active = input
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if active and (input == active or (input.UserInputType == Enum.UserInputType.MouseMovement and active.UserInputType == Enum.UserInputType.MouseButton1)) then
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if active and (input == active or input.UserInputType == Enum.UserInputType.MouseButton1) then active = nil end
	end)
	return show
end

-- Aba Áudio ----------------------------------------------------------------------------------------------------------------
local audioPage = addTab("Audio", "Áudio", "MusicOn")
local refreshers: { () -> () } = {}

do
	local r1 = row(audioPage, 1)
	local icon1 = make("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, ImageColor3 = Colors.Accent }, r1)
	make("TextLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 46, 0.5, 0), Size = UDim2.fromOffset(120, 24), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 14, TextColor3 = Colors.Text, TextXAlignment = Enum.TextXAlignment.Left, Text = "Música" }, r1)
	local t1 = pill(r1, "", -8, 100)
	local show1 = slider(r1, function() return Settings.MusicVolume end, function(v) Settings.SetVolume("Music", v) end)
	t1.Activated:Connect(function() Settings.ToggleMusic() end)
	table.insert(refreshers, function()
		t1.Text = Settings.MusicOn and "Ligada" or "Desligada"
		icon1.Image = Icons.Get(Settings.MusicOn and "MusicOn" or "MusicOff")
		show1()
	end)

	local r2 = row(audioPage, 2)
	local icon2 = make("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0), Size = UDim2.fromOffset(28, 28), BackgroundTransparency = 1, ImageColor3 = Colors.Accent }, r2)
	make("TextLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 46, 0.5, 0), Size = UDim2.fromOffset(120, 24), BackgroundTransparency = 1, Font = Enum.Font.GothamBold,
		TextSize = 14, TextColor3 = Colors.Text, TextXAlignment = Enum.TextXAlignment.Left, Text = "Efeitos sonoros" }, r2)
	local t2 = pill(r2, "", -8, 100)
	local show2 = slider(r2, function() return Settings.SfxVolume end, function(v) Settings.SetVolume("Sfx", v) end)
	t2.Activated:Connect(function() Settings.ToggleSound() end)
	table.insert(refreshers, function()
		t2.Text = Settings.SoundOn and "Ligados" or "Desligados"
		icon2.Image = Icons.Get(Settings.SoundOn and "SoundOn" or "SoundOff")
		show2()
	end)
end

-- Aba Gráficos --------------------------------------------------------------------------------------------------------------
local gfxPage = addTab("Graphics", "Gráficos", "Stats")
do
	local r = row(gfxPage, 1)
	rowLabel(r, "Efeitos visuais", "Fire")
	local b = pill(r, "", -8, 150)
	b.Activated:Connect(function() Settings.ToggleQuality() end)
	table.insert(refreshers, function()
		b.Text = Settings.EffectsQuality == "High" and "Qualidade: Alta" or "Qualidade: Baixa"
	end)
	local note = make("TextLabel", { LayoutOrder = 2, Size = UDim2.new(1, -8, 0, 40), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Colors.Muted,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "Qualidade baixa reduz partículas e números de dano. Recomendado em celulares." }, gfxPage)
end

-- Aba Controles -----------------------------------------------------------------------------------------------------------
local ctrlPage = addTab("Controls", "Controles", "Wheel")
do
	local r = row(ctrlPage, 1, 64)
	rowLabel(r, "Posição dos botões", "Hoverboard")
	local edit = pill(r, "Editar layout", -8, 130)
	edit.BackgroundColor3 = Color3.fromRGB(40, 100, 60)
	edit.Activated:Connect(function()
		SettingsPanel.Toggle(false)
		LayoutManager.SetEditing(true)
	end)

	local r2 = row(ctrlPage, 2, 64)
	rowLabel(r2, "Layout padrão", "Rebirth")
	local reset = pill(r2, "Restaurar", -8, 130)
	reset.BackgroundColor3 = Color3.fromRGB(100, 70, 40)
	reset.Activated:Connect(function() LayoutManager.Reset() end)

	make("TextLabel", { LayoutOrder = 3, Size = UDim2.new(1, -8, 0, 64), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Colors.Muted,
		TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		Text = "No modo de edição, arraste qualquer botão (poderes, vida, mochila, mapa, botão de pulo do Roblox, etc.) para onde preferir e arraste o canto ◢ para mudar o tamanho. Só a engrenagem é fixa. As posições e tamanhos valem enquanto você estiver no jogo." }, ctrlPage)

	-- Teclas (só no PC) -------------------------------------------------------------------------------------------------
	if Keybinds.Available() then
		make("TextLabel", { LayoutOrder = 10, Size = UDim2.new(1, -8, 0, 40), BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = Colors.Accent,
			TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
			Text = "TECLAS  —  clique na tecla de uma ação e aperte a nova (Esc cancela). Se a tecla já era de outra ação, as duas trocam de lugar." }, ctrlPage)
		local status = make("TextLabel", { LayoutOrder = 11, Size = UDim2.new(1, -8, 0, 18), BackgroundTransparency = 1, Font = Enum.Font.Gotham, TextSize = 12,
			TextColor3 = Colors.Muted, TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, ctrlPage)
		local keyButtons: { [string]: TextButton } = {}
		local listening: string? = nil

		local function showKeys()
			for id, b in keyButtons do
				b.Text = id == listening and "Aperte uma tecla…" or Keybinds.Label(id)
				b.BackgroundColor3 = id == listening and Color3.fromRGB(110, 90, 30) or Color3.fromRGB(50, 50, 70)
			end
		end

		local function stopListening()
			listening = nil
			ContextActionService:UnbindAction("KeybindCapture")
			showKeys()
		end

		local function startListening(id: string)
			if listening == id then stopListening() return end
			listening = id
			status.Text = ""
			-- prioridade acima de tudo e Sink: a tecla apertada aqui não dispara poder, golpe, etc.
			ContextActionService:BindActionAtPriority("KeybindCapture", function(_, state, input)
				if state ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Sink end
				local target = listening
				if not target then return Enum.ContextActionResult.Pass end
				if input.KeyCode == Enum.KeyCode.Escape then
					stopListening()
					return Enum.ContextActionResult.Sink
				end
				local ok, msg = Keybinds.Set(target, input.KeyCode)
				if ok then
					status.Text = msg or ""
					stopListening()
				else
					status.Text = ("Não dá para usar %s: %s."):format(Keybinds.KeyName(input.KeyCode), msg or "tecla inválida")
				end
				return Enum.ContextActionResult.Sink
			end, false, Enum.ContextActionPriority.High.Value + 1000, Enum.UserInputType.Keyboard)
			showKeys()
		end

		for i, a in Keybinds.Actions do
			local kr = row(ctrlPage, 11 + i, 40)
			make("TextLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0), Size = UDim2.fromOffset(200, 24), BackgroundTransparency = 1,
				Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Colors.Text, TextXAlignment = Enum.TextXAlignment.Left, Text = a.Label }, kr)
			local b = pill(kr, "", -8, 140)
			keyButtons[a.Id] = b
			b.Activated:Connect(function() startListening(a.Id) end)
		end

		local rk = row(ctrlPage, 40, 52)
		rowLabel(rk, "Teclas padrão", "Rebirth")
		local resetKeys = pill(rk, "Restaurar", -8, 130)
		resetKeys.BackgroundColor3 = Color3.fromRGB(100, 70, 40)
		resetKeys.Activated:Connect(function()
			stopListening()
			Keybinds.Reset()
			status.Text = "Teclas restauradas."
		end)

		table.insert(refreshers, showKeys)
		Keybinds.Changed:Connect(showKeys)
		-- fechar o painel cancela a captura
		gui:GetPropertyChangedSignal("Enabled"):Connect(function()
			if not gui.Enabled and listening then stopListening() end
		end)
	end
end

local function refresh()
	for _, f in refreshers do f() end
end

function SettingsPanel.Toggle(open: boolean?)
	local want = open
	if want == nil then want = not gui.Enabled end
	if LayoutManager.Editing then want = false end
	gui.Enabled = want
	if want then refresh() selectTab(currentTab) end
end

function SettingsPanel.IsOpen(): boolean
	return gui.Enabled
end

gear.Activated:Connect(function() SettingsPanel.Toggle() end)
closeButton.Activated:Connect(function() SettingsPanel.Toggle(false) end)
Settings.Changed:Connect(function() if gui.Enabled then refresh() end end)
LayoutManager.EditingChanged:Connect(function(on)
	gearGui.Enabled = true
	if on then gui.Enabled = false end
end)

-- ganchos de teste local (atributos do próprio jogador; só afetam a interface do cliente)
player:GetAttributeChangedSignal("UIOpenSettings"):Connect(function()
	SettingsPanel.Toggle(player:GetAttribute("UIOpenSettings") == true)
	local t = player:GetAttribute("UITab")
	if t and tabs[t] then selectTab(t) end
end)
player:GetAttributeChangedSignal("UIEditLayout"):Connect(function()
	SettingsPanel.Toggle(false)
	LayoutManager.SetEditing(player:GetAttribute("UIEditLayout") == true)
end)

-- (mais ganchos de teste local: "Poder1=V" / "reset" para teclas; "Slot1=1.5" / "reset" para o tamanho no layout)
player:GetAttributeChangedSignal("UIKeys"):Connect(function()
	local v = player:GetAttribute("UIKeys")
	if type(v) ~= "string" then return end
	if v == "reset" then
		Keybinds.Reset()
		player:SetAttribute("UIKeysResult", "reset")
		return
	end
	local id, key = v:match("^(%w+)=(%w+)$")
	local code = key and (Enum.KeyCode :: any)[key]
	if not id or not code then
		player:SetAttribute("UIKeysResult", "fail:formato")
		return
	end
	local ok, msg = Keybinds.Set(id, code)
	player:SetAttribute("UIKeysResult", (ok and "ok:" or "fail:") .. (msg or ""))
end)
player:GetAttributeChangedSignal("UIScale"):Connect(function()
	local v = player:GetAttribute("UIScale")
	if type(v) ~= "string" then return end
	if v == "reset" then
		LayoutManager.Reset()
		return
	end
	local id, n = v:match("^(%w+)=([%d%.]+)$")
	if id and n then LayoutManager.SetScale(id, tonumber(n) :: number) end
end)

selectTab("Audio")
refresh()
return SettingsPanel
