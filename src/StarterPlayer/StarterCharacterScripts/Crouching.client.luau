-- Agachar (sem deitar/rastejar). PC: X alterna. Celular: botão AGACHAR (TouchControls) dispara o BindableEvent
-- "CrouchToggle" deste script. PULAR estando agachado levanta e pula. O Motor do movimento manda na WalkSpeed
-- fora do agachado; aqui só a velocidade agachada, animações, câmera e vinheta.
local Players      = game:GetService("Players")
local AnimIds = require(game:GetService("ReplicatedStorage"):WaitForChild("LXSTRZG_Movement"):WaitForChild("AnimIds"))
local RunService   = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS          = game:GetService("UserInputService")

local plr       = Players.LocalPlayer
local Character = script.Parent
local Humanoid  = Character:WaitForChild("Humanoid")
local RootPart  = Character:WaitForChild("HumanoidRootPart")

local CONFIG = {
	CrouchSpeed = 6,
	CrouchCamOffset = -1.5,
	CrouchCooldown = 0.2,
	MaxFreefallTime = 0.5,
	VignetteVisible = 0.3,
	VignetteFade = 0.4,
	CrouchKey = Enum.KeyCode.X,
}

-- vinheta
local PlayerGui = plr:WaitForChild("PlayerGui")
local VignetteGui = PlayerGui:FindFirstChild("Vignette")
local Vignette = VignetteGui and (VignetteGui:FindFirstChildWhichIsA("ImageLabel") or VignetteGui:FindFirstChildWhichIsA("Frame"))
if VignetteGui then VignetteGui.IgnoreGuiInset = true; VignetteGui.ScreenInsets = Enum.ScreenInsets.None end
if Vignette then
	Vignette.AnchorPoint, Vignette.Position, Vignette.Size = Vector2.zero, UDim2.new(), UDim2.fromScale(1, 1)
	if Vignette:IsA("ImageLabel") then Vignette.ImageTransparency = 1 else Vignette.BackgroundTransparency = 1 end
end
local vignetteTween
local function setVignette(t: number)
	if not Vignette then return end
	if vignetteTween then vignetteTween:Cancel() end
	local prop = if Vignette:IsA("ImageLabel") then { ImageTransparency = t } else { BackgroundTransparency = t }
	vignetteTween = TweenService:Create(Vignette, TweenInfo.new(CONFIG.VignetteFade, Enum.EasingStyle.Quad), prop)
	vignetteTween:Play()
end

-- animações (clipes do movimento)
local Animator = Humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", Humanoid)
local CLIP = { Crouching = "Base/Crouch", CrouchWalk = "Base/CrouchWalk" }
local function load(name: string)
	local a = script:FindFirstChild(name)
	if not a then return nil end
	a.AnimationId = AnimIds.get(CLIP[name])
	local ok, track = pcall(Animator.LoadAnimation, Animator, a)
	return ok and track or nil
end
local CrouchIdle, CrouchWalk = load("Crouching"), load("CrouchWalk")

local isCrouching, debounce, freefall, current = false, true, 0, nil

-- velocidade do corpo, no chão e correndo, a partir da qual agachar vira deslizar (o mínimo do Slide: run / 2)
local SLIDE_SPEED = 11
do
	local okCfg, cfg = pcall(function()
		return require(game:GetService("ReplicatedStorage"):WaitForChild("LXSTRZG_Movement"):WaitForChild("MovementConfig"))
	end)
	if okCfg and type(cfg) == "table" and type(cfg.run) == "number" then SLIDE_SPEED = cfg.run * 0.5 end
end

local function tweenCam(y: number, t: number)
	TweenService:Create(Humanoid, TweenInfo.new(t, Enum.EasingStyle.Quad), { CameraOffset = Vector3.new(0, y, 0) }):Play()
end
local function stopAnims()
	if CrouchIdle and CrouchIdle.IsPlaying then CrouchIdle:Stop(0.2) end
	if CrouchWalk and CrouchWalk.IsPlaying then CrouchWalk:Stop(0.2) end
	current = nil
end
local function updateAnims()
	if not isCrouching then return end
	local moving = Humanoid.MoveDirection.Magnitude >= 0.1
	local want = moving and "walk" or "idle"
	if want == current then return end
	current = want
	local on, off = (moving and CrouchWalk or CrouchIdle), (moving and CrouchIdle or CrouchWalk)
	if off and off.IsPlaying then off:Stop(0.2) end
	if on and not on.IsPlaying then on:Play(0.2) end
end
local function obstructed(): boolean
	local head = Character:FindFirstChild("Head")
	if not head then return false end
	local p = RaycastParams.new()
	p.FilterDescendantsInstances = { Character }
	return workspace:Raycast(head.Position, Vector3.new(0, 2.5, 0), p) ~= nil
end

local function crouch()
	if isCrouching or not debounce then return end
	if Humanoid.FloorMaterial == Enum.Material.Air then return end
	debounce = false
	isCrouching = true
	RootPart:SetAttribute("IsCrouching", true)
	RootPart:SetAttribute("FovOffset", -8)
	Humanoid.WalkSpeed = CONFIG.CrouchSpeed
	updateAnims()
	setVignette(1 - CONFIG.VignetteVisible)
	tweenCam(CONFIG.CrouchCamOffset, 0.25)
	task.delay(CONFIG.CrouchCooldown, function() debounce = true end)
end

-- force: levanta mesmo com teto baixo (pulo, queda, morte)
local function stand(force: boolean?)
	if not isCrouching then return end
	if not force and obstructed() then return end
	isCrouching = false
	RootPart:SetAttribute("IsCrouching", false)
	RootPart:SetAttribute("FovOffset", 0)
	stopAnims()
	setVignette(1)
	tweenCam(0, 0.25)
end

local swapCrouchId = 0
local function toggle()
	swapCrouchId += 1 -- agachar/levantar à mão cancela o levantar automático da Troca
	if isCrouching then stand() else crouch() end
end

local Toggle = Instance.new("BindableEvent")
Toggle.Name = "CrouchToggle"
Toggle.Parent = script
Toggle.Event:Connect(toggle)

-- poder Troca: com um alvo marcado, agachar = trocar você com ele. Pede a troca ao servidor e AGACHA de verdade: a troca
-- acontece no meio do agachar (SelfActivationDelay do servidor, 0,3 s); logo depois dela levanta sozinho (se foi a troca que
-- agachou). Teclado e botão AGACHAR do celular (BindableEvent "SwapCrouch") passam aqui.
local SWAP_STAND_AFTER = 0.65
do
	local okCfg, swapCfg = pcall(function()
		return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Powers"):WaitForChild("Swap"))
	end)
	local d = okCfg and type(swapCfg) == "table" and swapCfg.Stats and swapCfg.Stats.SelfActivationDelay
	if type(d) == "number" then SWAP_STAND_AFTER = d + 0.35 end
end
local function swapCrouch()
	local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
	local ev = remotes and remotes:FindFirstChild("SwapActivate")
	if ev then ev:FireServer() end
	if isCrouching then return end
	debounce = true
	crouch()
	if not isCrouching then return end
	swapCrouchId += 1
	local id = swapCrouchId
	task.delay(SWAP_STAND_AFTER, function()
		if id == swapCrouchId and isCrouching then stand() end
	end)
end
local SwapCrouch = Instance.new("BindableEvent")
SwapCrouch.Name = "SwapCrouch"
SwapCrouch.Parent = script
SwapCrouch.Event:Connect(swapCrouch)

-- a tecla é a da ação "Agachar" (configurável em Configurações > Controles); sem o módulo, cai no X padrão
local okKeys, Keybinds = pcall(function()
	return require(plr:WaitForChild("PlayerScripts"):WaitForChild("Client", 10):WaitForChild("Keybinds", 10))
end)
UIS.InputBegan:Connect(function(input, typing)
	if typing or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	local want = okKeys and Keybinds.Get("Crouch") or CONFIG.CrouchKey
	if input.KeyCode ~= want then return end
	if plr:GetAttribute("MovementLock") == true then return end -- queda do primeiro spawn: essa tecla MERGULHA (DropController)
	-- poder Troca: com um alvo marcado, agachar = trocar você com ele (agacha e troca no fim da ativação)
	if Character:GetAttribute("SwapMarks") == 1 then
		swapCrouch()
		return
	end
	local rift = RootPart:GetAttribute("RiftState")
	-- correndo (run/sprint, em velocidade de deslize) + agachar = DESLIZAR (Moves/Slide, pelo MoveSet): não agacha
	if rift == "Sliding" then return end
	if (rift == "Running" or rift == "Sprinting") and Humanoid.FloorMaterial ~= Enum.Material.Air then
		local v = RootPart.AssemblyLinearVelocity
		if Vector3.new(v.X, 0, v.Z).Magnitude >= SLIDE_SPEED then return end
	end
	toggle()
end)

-- pular agachado: sai do agachado (e o pulo acontece normalmente)
UIS.JumpRequest:Connect(function()
	if isCrouching then stand(true) end
end)
Humanoid.StateChanged:Connect(function(_, new)
	if new == Enum.HumanoidStateType.Jumping or new == Enum.HumanoidStateType.Dead or new == Enum.HumanoidStateType.Climbing
		or new == Enum.HumanoidStateType.Swimming or new == Enum.HumanoidStateType.Seated then
		stand(true)
	end
end)

RunService.Heartbeat:Connect(function(dt)
	if not isCrouching then freefall = 0 return end
	Humanoid.WalkSpeed = CONFIG.CrouchSpeed
	if Humanoid.FloorMaterial == Enum.Material.Air then
		freefall += dt
		if freefall >= CONFIG.MaxFreefallTime then stand(true) end
	else
		freefall = 0
	end
	updateAnims()
end)

RootPart:SetAttribute("IsCrouching", false)
RootPart:SetAttribute("IsCrawling", false)
RootPart:SetAttribute("CrawlLock", false)
RootPart:SetAttribute("CanSprint", true)
RootPart:SetAttribute("ForceStopSprint", false)
Humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
