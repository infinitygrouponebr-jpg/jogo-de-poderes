-- Estilo e disposição únicos dos botões de toque (combate, movimento e poderes).
-- Disposição: arco em volta do botão de pulo do Roblox, só na zona do polegar direito (nada na zona do analógico).
-- Unidade = diâmetro do botão de pulo (70 px em celular, 120 px em tablet), então escala sozinho por aparelho.
-- Cada botão: círculo escuro translúcido, anel na cor da ação, ícone branco no centro, encolhe ao tocar (dispara no
-- toque, não na soltura). O jogador ainda pode arrastar tudo no editor de layout (LayoutManager).
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local TouchStyle = {}

-- Disposição calculada em PIXELS DE TELA a partir do botão de pulo real (ou do padrão do Roblox enquanto ele não existe):
--   u = tamanho base = 15% do menor lado da tela, entre 50 e 84 px (celular ~57, tablet 84: não fica gigante).
--   Anel interno: GOLPE à esquerda do pulo, ESQUIVA acima; DEFESA à esquerda do golpe.
--   Anel externo (raio fora do golpe): 3 poderes em arco (160°, 136°, 112°); GANCHO acima da esquiva.
-- Validado sem sobreposição/saída da tela em 11 aparelhos (Galaxy A06 até iPad Pro 13 e Android TV).
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")

TouchStyle.Colors = {
	Attack = Color3.fromRGB(255, 96, 72), Heavy = Color3.fromRGB(255, 176, 60), Defense = Color3.fromRGB(110, 175, 255),
	Dodge = Color3.fromRGB(110, 235, 255), Slide = Color3.fromRGB(150, 255, 170), Pound = Color3.fromRGB(255, 120, 200),
	Hook = Color3.fromRGB(150, 255, 170),
	Crouch = Color3.fromRGB(200, 200, 215), CrouchOn = Color3.fromRGB(255, 220, 90),
	Lock = Color3.fromRGB(200, 200, 215), LockOn = Color3.fromRGB(255, 80, 80),
}

local SLOT_ANGLES = { 160, 136, 112 }

local function screenSize(): Vector2
	local cam = Workspace.CurrentCamera
	return cam and cam.ViewportSize or Vector2.new(1280, 720)
end

local function realJump(): GuiObject?
	local pg = Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local tg = pg and pg:FindFirstChild("TouchGui")
	local jump = tg and tg:FindFirstChild("JumpButton", true)
	if jump and jump:IsA("GuiObject") and jump.AbsoluteSize.X > 0 then return jump end
	return nil
end

-- centro (px de tela) e diâmetro do botão de pulo
function TouchStyle.Jump(): (Vector2, number)
	local inset = GuiService:GetGuiInset()
	local jump = realJump()
	if jump then
		return jump.AbsolutePosition + jump.AbsoluteSize / 2 + inset, jump.AbsoluteSize.X
	end
	local s = screenSize()
	if math.min(s.X, s.Y - inset.Y) <= 500 then -- mesma regra do TouchJump do Roblox
		return Vector2.new(s.X - 60, s.Y - 55), 70
	end
	return Vector2.new(s.X - 110, s.Y - 150), 120
end

function TouchStyle.Unit(): number
	local s = screenSize()
	return math.clamp(math.min(s.X, s.Y) * 0.15, 50, 84)
end

-- { [nome] = { c = Vector2 (px de tela), r = raio } }
function TouchStyle.Layout()
	local jc, js = TouchStyle.Jump()
	local J, u = js / 2, TouchStyle.Unit()
	local g = 0.16 * u
	local s = screenSize()
	local L = {}
	local aR = 0.6 * u
	local attack = jc + Vector2.new(-(J + g + aR), 0.1 * u)
	L.Attack = { c = attack, r = aR }
	local dR = 0.4 * u
	L.Defense = { c = attack + Vector2.new(-(aR + g + dR), 0.3 * u), r = dR }
	local oR = 0.42 * u
	L.Dodge = { c = jc + Vector2.new(0, -(J + g + oR)), r = oR }
	local sR = 0.42 * u
	local R = J + g + 2 * aR + g + sR
	for i, ang in SLOT_ANGLES do
		local rad = math.rad(ang)
		L["Slot" .. i] = { c = jc + Vector2.new(math.cos(rad) * R, -math.sin(rad) * R), r = sR }
	end
	local hR = 0.36 * u
	L.Hook = { c = Vector2.new(math.min(jc.X, s.X - hR - 8), L.Dodge.c.Y - (oR + g + hR)), r = hR }
	L.Crouch = L.Hook -- AGACHAR fica no lugar do antigo gancho (acima da esquiva)
	local lR = 0.34 * u
	L.Lock = { c = Vector2.new(math.min(jc.X, s.X - lR - 8), L.Crouch.c.Y - (hR + g + lR)), r = lR } -- MIRA (o Ctrl do PC)
	return L
end

-- fração (para LayoutManager) do ponto numa ScreenGui de tamanho guiSize (com ou sem IgnoreGuiInset)
function TouchStyle.Frac(spotName: string, guiSize: Vector2): Vector2
	local spot = TouchStyle.Layout()[spotName]
	local top = screenSize().Y - guiSize.Y -- 0 se a gui ignora o inset
	return Vector2.new(spot.c.X / guiSize.X, (spot.c.Y - top) / guiSize.Y)
end

function TouchStyle.Default(spotName: string)
	return function(vp: Vector2)
		return TouchStyle.Frac(spotName, vp)
	end
end

local fitted: { [GuiObject]: string } = setmetatable({}, { __mode = "k" }) :: any
local function applyFit(obj: GuiObject, spotName: string)
	local g = obj:FindFirstAncestorOfClass("ScreenGui")
	local sc = g and g:FindFirstChildOfClass("UIScale")
	local px = 2 * TouchStyle.Layout()[spotName].r / (sc and sc.Scale or 1)
	obj.Size = UDim2.fromOffset(px, px)
end

-- tamanho em px de tela (compensa o UIScale da ScreenGui); acompanha tela e pulo
function TouchStyle.Fit(obj: GuiObject, spotName: string)
	fitted[obj] = spotName
	applyFit(obj, spotName)
	local g = obj:FindFirstAncestorOfClass("ScreenGui")
	local sc = g and g:FindFirstChildOfClass("UIScale")
	if sc then sc:GetPropertyChangedSignal("Scale"):Connect(function() applyFit(obj, spotName) end) end
end

-- reaplica tudo quando a tela muda ou o botão de pulo aparece/muda (o TouchGui nasce depois do HUD)
local pending = false
local function refresh()
	if pending then return end
	pending = true
	task.defer(function()
		pending = false
		for obj, spot in fitted do if obj.Parent then applyFit(obj, spot) end end
		local ok, LayoutManager = pcall(require, script.Parent:FindFirstChild("LayoutManager"))
		if ok and LayoutManager and LayoutManager.Reapply then LayoutManager.Reapply() end
	end)
end
task.spawn(function()
	local cam = Workspace.CurrentCamera
	if cam then cam:GetPropertyChangedSignal("ViewportSize"):Connect(refresh) end
	local player = Players.LocalPlayer
	local pg = player and player:WaitForChild("PlayerGui")
	if not pg then return end
	local hooked: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local function hookJump()
		local tg = pg:FindFirstChild("TouchGui")
		local jump = tg and tg:FindFirstChild("JumpButton", true)
		if jump and not hooked[jump] then
			hooked[jump] = true
			jump:GetPropertyChangedSignal("AbsolutePosition"):Connect(refresh)
			jump:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
			refresh()
		end
	end
	pg.DescendantAdded:Connect(function(d) if d.Name == "JumpButton" then task.defer(hookJump) end end)
	hookJump()
end)

-- veste um botão redondo existente (TextButton/ImageButton/Frame) com o visual padrão
function TouchStyle.Dress(b: GuiObject, color: Color3, iconId: string?, strokeThickness: number?)
	b.BackgroundColor3 = Color3.fromRGB(14, 18, 26)
	b.BackgroundTransparency = 0.3
	b.BorderSizePixel = 0
	if b:IsA("TextButton") then b.Text = ""; b.AutoButtonColor = false end
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	local corner = b:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = b
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 155, 170))
	grad.Parent = b
	local stroke = b:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = strokeThickness or 2.5
	stroke.Transparency = 0.1
	stroke.Parent = b
	-- brilho interno da cor da ação
	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.fromScale(0.86, 0.86)
	glow.BackgroundColor3 = color
	glow.BackgroundTransparency = 0.82
	glow.BorderSizePixel = 0
	glow.ZIndex = b.ZIndex
	local gc = Instance.new("UICorner"); gc.CornerRadius = UDim.new(0.5, 0); gc.Parent = glow
	glow.Parent = b
	if iconId then
		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromScale(0.58, 0.58)
		icon.BackgroundTransparency = 1
		icon.Image = iconId
		icon.ScaleType = Enum.ScaleType.Fit
		icon.ZIndex = b.ZIndex + 1
		icon.Parent = b
	end
	local scale = Instance.new("UIScale")
	scale.Name = "PressScale"
	scale.Parent = b
	return stroke
end

local PRESS = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RELEASE = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
function TouchStyle.Press(b: GuiObject, down: boolean)
	local s = b:FindFirstChild("PressScale")
	if s then
		local user = b:GetAttribute("UserScale") -- tamanho escolhido no editor de layout (LayoutManager)
		TweenService:Create(s, down and PRESS or RELEASE, { Scale = (down and 0.88 or 1) * (type(user) == "number" and user or 1) }):Play()
	end
	local glow = b:FindFirstChild("Glow")
	if glow then TweenService:Create(glow, PRESS, { BackgroundTransparency = down and 0.45 or 0.82 }):Play() end
end

-- troca a cor do anel/brilho (estado contextual: esquiva -> deslizar, etc.)
function TouchStyle.Tint(b: GuiObject, color: Color3)
	local stroke = b:FindFirstChildOfClass("UIStroke")
	if stroke then stroke.Color = color end
	local glow = b:FindFirstChild("Glow")
	if glow then glow.BackgroundColor3 = color end
end

return TouchStyle
