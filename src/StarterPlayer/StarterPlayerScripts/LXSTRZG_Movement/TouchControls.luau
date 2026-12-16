--[[
TouchControls (adaptado ao jogo): os botões de movimento no toque, no mesmo estilo e arco dos botões de combate
(Client.UI.TouchStyle) e móveis pelo editor de layout (LayoutManager).

- ESQUIVA (contextual): no chão = esquiva; no ar = dash no ar; no ar sem dash disponível = ground pound (MoveSet).
- AGACHAR (contextual): parado/andando = agacha/levanta; CORRENDO (velocidade de deslize) = DESLIZAR (segurar mantém,
  como o X do PC: correr + agachar).
- NA QUEDA DO PRIMEIRO SPAWN (atributo MovementLock do DropController): AGACHAR vira MERGULHAR e ESQUIVA vira FREAR (segurar).
  Eles só ligam os atributos DropDive / DropBrake do jogador; o DropController lê (e o PC usa as teclas de agachar e esquiva).
  O anel muda de cor e a legenda mostra o que vai acontecer.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local UI = player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("UI")
local TouchStyle = require(UI:WaitForChild("TouchStyle"))
local LayoutManager = require(UI:WaitForChild("LayoutManager"))
local Icons = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Icons"))

local Settings = require(player.PlayerScripts.Client:WaitForChild("Settings"))
local SLIDE_SPEED = 21 -- velocidade no chão a partir da qual AGACHAR vira deslizar (run - 1, como o Slide)

local TouchControls = {}
TouchControls.__index = TouchControls

local function caption(parent: GuiObject): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = "Caption"
	t.AnchorPoint = Vector2.new(0.5, 1)
	t.Position = UDim2.new(0.5, 0, 1, -3)
	t.Size = UDim2.fromScale(0.9, 0.2)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.5
	t.ZIndex = parent.ZIndex + 2
	local c = Instance.new("UITextSizeConstraint"); c.MaxTextSize = 11; c.Parent = t
	t.Parent = parent
	return t
end

function TouchControls.new(input, _hookButton)
	local self = setmetatable({}, TouchControls)
	self.input = input
	self.pressing = {} :: { [string]: InputObject }
	local gui = Instance.new("ScreenGui")
	gui.Name = "MovementTouch"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	self.gui = gui

	local function make(name: string, spot: string, color: Color3, icon: string, label: string)
		local b = Instance.new("TextButton")
		b.Name = name
		b.Parent = gui
		TouchStyle.Dress(b, color, icon)
		TouchStyle.Fit(b, spot)
		LayoutManager.Register(name, b, label, TouchStyle.Default(spot))
		b.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
				if self.pressing[name] then return end
				self.pressing[name] = io
				self:press(name, true)
			end
		end)
		return b
	end
	self.dodge = make("Dodge", "Dodge", TouchStyle.Colors.Dodge, Icons.Get("TouchDodge"), "Esquiva")
	self.dodgeCaption = caption(self.dodge)
	-- (sem botão de gancho no toque: o deslizar/dash correndo já cobre esse deslocamento)
	self.mode = "Dodge"
	-- AGACHAR (acima da esquiva) e MIRA (o Ctrl do PC: trava a câmera no ombro e o poder vai para o centro da tela)
	self.crouch = make("Crouch", "Crouch", TouchStyle.Colors.Crouch, nil, "Agachar / deslizar")
	self.crouchCaption = caption(self.crouch)
	self.crouchCaption.Text = "AGACHAR"
	local glyph = Instance.new("TextLabel")
	glyph.Name = "Glyph"
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.42)
	glyph.Size = UDim2.fromScale(0.5, 0.42)
	glyph.BackgroundTransparency = 1
	glyph.Font = Enum.Font.GothamBlack
	glyph.TextScaled = true
	glyph.Text = "v"
	glyph.TextColor3 = Color3.new(1, 1, 1)
	glyph.ZIndex = self.crouch.ZIndex + 2
	glyph.Parent = self.crouch
	self.lock = make("Lock", "Lock", TouchStyle.Colors.Lock, nil, "Mira (travar câmera)")
	do -- retícula desenhada (anel + ponto)
		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Size = UDim2.fromScale(0.5, 0.5)
		ring.BackgroundTransparency = 1
		ring.ZIndex = self.lock.ZIndex + 2
		local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0.5, 0); rc.Parent = ring
		local st = Instance.new("UIStroke"); st.Color = Color3.new(1, 1, 1); st.Thickness = 2; st.Parent = ring
		ring.Parent = self.lock
		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(0.5, 0.5)
		dot.Size = UDim2.fromScale(0.14, 0.14)
		dot.BackgroundColor3 = Color3.new(1, 1, 1)
		dot.ZIndex = self.lock.ZIndex + 3
		local dc = Instance.new("UICorner"); dc.CornerRadius = UDim.new(0.5, 0); dc.Parent = dot
		dot.Parent = self.lock
	end

	self.links = {
		UserInputService.InputEnded:Connect(function(io)
			for name, held in self.pressing do
				if io == held or (io.UserInputType == Enum.UserInputType.MouseButton1
					and held.UserInputType == Enum.UserInputType.MouseButton1) then
					self.pressing[name] = nil
					self:press(name, false)
				end
			end
		end),
		RunService.Heartbeat:Connect(function()
			self:_step()
		end),
	}
	return self
end

-- o que a esquiva faz agora
function TouchControls:_mode(): string
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return "Dodge" end
	if hum.FloorMaterial == Enum.Material.Air then return "Air" end
	return "Dodge"
end

-- correndo em velocidade de deslize, no chão, sem estar agachado: AGACHAR desliza
function TouchControls:_canSlide(): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.FloorMaterial == Enum.Material.Air then return false end
	if root:GetAttribute("IsCrouching") == true or root:GetAttribute("IsCrawling") == true then return false end
	local rift = root:GetAttribute("RiftState")
	if rift ~= "Running" and rift ~= "Sprinting" then return false end
	local v = root.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude >= SLIDE_SPEED
end

local MODE_LOOK = {
	Dodge = { TouchStyle.Colors.Dodge, "ESQUIVA" },
	Air = { TouchStyle.Colors.Pound, "DASH AR" },
}

function TouchControls:press(name: string, down: boolean)
	local b = if name == "Dodge" then self.dodge elseif name == "Crouch" then self.crouch elseif name == "Lock" then self.lock else nil
	if b then TouchStyle.Press(b, down) end
	-- queda do primeiro spawn: agachar mergulha, esquiva freia (segurando); nada do kit de movimento dispara
	if name == "Crouch" or name == "Dodge" then
		local attr = if name == "Crouch" then "DropDive" else "DropBrake"
		if player:GetAttribute("MovementLock") == true then
			player:SetAttribute(attr, if down then true else nil)
			return
		elseif not down and player:GetAttribute(attr) then
			player:SetAttribute(attr, nil)
			return
		end
	end
	local input = self.input
	if name == "Hook" then
		input:hook(down, true)
	elseif name == "Dodge" then
		if down then
			input:press("dodge")
		end
	elseif name == "Crouch" then
		local char0 = player.Character
		if down and char0 and char0:GetAttribute("SwapMarks") == 1 then
			-- poder Troca: com um alvo marcado, AGACHAR vira TROCAR (você agacha e troca de lugar com o marcado; Crouching)
			local cs = char0:FindFirstChild("Crouching")
			local ev = cs and cs:FindFirstChild("SwapCrouch")
			if ev then
				ev:Fire()
			else
				local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
				local rem = remotes and remotes:FindFirstChild("SwapActivate")
				if rem then rem:FireServer() end
			end
			return
		end
		if down then
			if self:_canSlide() then -- correr + agachar = deslizar (segurar mantém: o jato/slide-hop do Slide)
				self.sliding = true
				input:crouchButton(true)
			else
				local char = player.Character
				local cs = char and char:FindFirstChild("Crouching")
				local ev = cs and cs:FindFirstChild("CrouchToggle")
				if ev then ev:Fire() end
			end
		elseif self.sliding then
			self.sliding = false
			input:crouchButton(false)
		end
	elseif name == "Lock" then
		local char = player.Character
		local sl = char and char:FindFirstChild("CustomShiftLock")
		local mod = sl and sl:FindFirstChild("SmoothShiftLock")
		local key = mod and mod:FindFirstChild("ShiftLockKey")
		if down and key then key:Fire() end
	end
end

function TouchControls:_step()
	local touch = Settings.IsTouch or self.input:isTouch() -- (o jogo trata tela de toque como celular, mesmo com teclado)
	if self.gui.Enabled ~= touch then
		self.gui.Enabled = touch
		if not touch then
			for name in self.pressing do self:press(name, false) end
			table.clear(self.pressing)
		end
	end
	if not touch then return end
	do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local crouched = root ~= nil and root:GetAttribute("IsCrouching") == true
		local slide = not crouched and (self.sliding == true or self:_canSlide())
		local swap = char ~= nil and char:GetAttribute("SwapMarks") == 1 -- poder Troca com alvo marcado: o botão vira TROCAR
		if crouched ~= self.crouched or slide ~= self.slideReady or swap ~= self.swapReady then
			self.crouched, self.slideReady, self.swapReady = crouched, slide, swap
			TouchStyle.Tint(self.crouch, if swap then Color3.fromRGB(32, 224, 208) elseif crouched then TouchStyle.Colors.CrouchOn elseif slide then TouchStyle.Colors.Slide else TouchStyle.Colors.Crouch)
			self.crouchCaption.Text = if swap then "TROCAR" elseif crouched then "LEVANTAR" elseif slide then "DESLIZAR" else "AGACHAR"
		end
		local locked = player:GetAttribute("ShiftLocked") == true
		if locked ~= self.locked then
			self.locked = locked
			TouchStyle.Tint(self.lock, locked and TouchStyle.Colors.LockOn or TouchStyle.Colors.Lock)
			local g = self.lock:FindFirstChild("Glow")
			if g then g.BackgroundTransparency = locked and 0.5 or 0.82 end
		end
	end
	-- queda do primeiro spawn: legendas e cores de mergulhar / frear
	local falling = player:GetAttribute("MovementLock") == true
	if falling ~= self.falling then
		self.falling = falling
		if not falling then
			self.crouched, self.slideReady, self.mode = nil, nil, nil -- o código abaixo repinta o normal
		end
	end
	if falling then
		TouchStyle.Tint(self.crouch, TouchStyle.Colors.Heavy)
		TouchStyle.Tint(self.dodge, TouchStyle.Colors.CrouchOn)
		self.crouchCaption.Text = "MERGULHAR"
		self.dodgeCaption.Text = "FREAR"
		return
	end
	local mode = self:_mode()
	if mode ~= self.mode or not self.shown then
		self.mode, self.shown = mode, true
		local look = MODE_LOOK[mode]
		TouchStyle.Tint(self.dodge, look[1])
		self.dodgeCaption.Text = look[2]
	end
end

function TouchControls:destroy()
	for _, link in self.links do link:Disconnect() end
	self.gui:Destroy()
end

return TouchControls
