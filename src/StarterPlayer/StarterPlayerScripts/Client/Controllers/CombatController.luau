-- Entrada do combate corpo a corpo. PC: clique esquerdo = golpe leve (sai NO CLIQUE), V = golpe pesado,
-- botão direito ou F (segurar) = bloquear (atacar com a guarda levantada derruba a guarda e bate). (C = esquiva do movimento LXSTRZG) Celular: GOLPE, PESADO, DEFESA (segurar) e DASH, móveis no editor de layout.
-- Combos: 5 leves seguidos, ou N leves + pesado (o pesado muda conforme N). Golpes do MMA Animation Pack (R6).
-- O cliente toca a animação na hora (resposta imediata) e só PEDE ao servidor; dano/hitbox/combo são do servidor.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")

local Melee = require(RS.Shared.Config.Melee)
local Settings = require(script.Parent.Parent.Settings)
local Keybinds = require(script.Parent.Parent.Keybinds)
local Remotes = RS:WaitForChild("Remotes")
local MeleeRemote = Remotes:WaitForChild("Melee")
local BlockRemote = Remotes:WaitForChild("Block")
local DashRemote = Remotes:WaitForChild("BasicDash")
local PropController = require(script.Parent.PropController)

local player = Players.LocalPlayer
local CombatController = { Blocking = false }

-- lightTracks[slot] = { A = {track, hit}, B = {track, hit}? }; heavyTracks[i] = {track, hit}
local lightTracks: { any } = {}
local heavyTracks: { any } = {}
local blockTrack: AnimationTrack? = nil
local dashTrack: AnimationTrack? = nil
local current: AnimationTrack? = nil
local comboIndex, lastAttackAt, nextAttackAt, dashReadyAt = 0, -math.huge, 0, 0
local variant = "A" -- alterna A/B a cada nova sequência
local blockKeys = 0 -- F e botão direito podem ser segurados juntos
local blockReadyAt = 0 -- depois de baixar a guarda, só levanta de novo depois de Melee.Block.RaiseCooldown (o servidor também confere)
local queuedAttack = false -- golpe pedido um pouco cedo fica na fila (Melee.Buffer)

local function humanoid(): Humanoid?
	local c = player.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end

local function load(animator: Animator, id: number | string, name: string, priority: Enum.AnimationPriority): AnimationTrack
	local a = Instance.new("Animation")
	a.Name = name
	a.AnimationId = type(id) == "string" and id or "rbxassetid://" .. id
	local t = animator:LoadAnimation(a)
	t.Priority = priority
	t.Looped = false
	return t
end

local function onCharacter(char: Model)
	table.clear(lightTracks)
	table.clear(heavyTracks)
	current, dashTrack, blockTrack = nil, nil, nil
	comboIndex, lastAttackAt, nextAttackAt = 0, -math.huge, 0
	CombatController.Blocking = false
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local animator = hum:WaitForChild("Animator") :: Animator
	local anims = Melee.AnimationsFor(hum)
	local mma = hum.RigType == Enum.HumanoidRigType.R6 and Melee.MMA or nil
	for slot = 1, #Melee.Hits do
		local set = {}
		local def = mma and mma.Lights[slot]
		for _, v in { "A", "B" } do
			local a = def and def[v]
			local aid = Melee.AnimId(a)
			if aid then
				set[v] = { track = load(animator, aid, "Light" .. slot .. v, Enum.AnimationPriority.Action), hit = a.Hit }
			end
		end
		if not set.A and anims.Hits[slot] then -- sem MMA publicado: animações antigas
			set.A = { track = load(animator, anims.Hits[slot], "Light" .. slot, Enum.AnimationPriority.Action) }
		end
		lightTracks[slot] = set
	end
	for i = 1, #Melee.Heavies do
		local a = mma and mma.Heavies[i]
		local aid = Melee.AnimId(a)
		if aid then
			heavyTracks[i] = { track = load(animator, aid, "Heavy" .. i, Enum.AnimationPriority.Action), hit = a.Hit }
		end
	end
	local blockId = mma and Melee.AnimId(mma.Block)
	if blockId then
		blockTrack = load(animator, blockId, "Block", Enum.AnimationPriority.Action)
		blockTrack.Looped = true
	end
	dashTrack = load(animator, anims.Dash, "BasicDash", Enum.AnimationPriority.Action2)
	-- o servidor derruba a guarda (sem stamina / quebrada / recusada): solta a animação aqui também
	local pendingSince = 0
	char:GetAttributeChangedSignal("Blocking"):Connect(function()
		if char:GetAttribute("Blocking") == nil and CombatController.Blocking then
			CombatController.Blocking = false
			if blockTrack then blockTrack:Stop(0.15) end
		end
	end)
	task.spawn(function()
		while char.Parent do
			task.wait(0.25)
			if CombatController.Blocking and char:GetAttribute("Blocking") == nil then
				pendingSince += 0.25
				if pendingSince >= 0.5 then -- servidor recusou (ex.: sem stamina para levantar a guarda)
					CombatController.Blocking = false
					if blockTrack then blockTrack:Stop(0.15) end
				end
			else
				pendingSince = 0
			end
		end
	end)
end

-- Toca o golpe ajustando a velocidade para o impacto da animação (hit) cair no HitTime do servidor.
local function playMove(entry: any, hitTime: number, recovery: number)
	if not entry then return end
	local track: AnimationTrack = entry.track
	if current and current ~= track and current.IsPlaying then current:Stop(0.05) end
	current = track
	local speed
	if entry.hit then
		speed = math.clamp(entry.hit / hitTime, 0.8, 1.6)
	else
		speed = track.Length > 0 and math.max(1, track.Length / (recovery + 0.08)) or 1
	end
	track:Play(0.05, 1, speed)
end

local function canAct(): boolean
	local hum = humanoid()
	local char = player.Character
	-- WalkSpeed 0 = atordoado/enraizado pelo servidor; HitLocked = acabou de levar um golpe (o servidor recusaria o ataque)
	return hum ~= nil and hum.Health > 0 and hum.WalkSpeed > 0 and not (char and char:GetAttribute("HitLocked"))
end

-- Mesma regra do servidor (só para escolher a animação; o servidor decide o golpe de verdade).
function CombatController.Attack(heavy: boolean?)
	if not canAct() then return end
	if PropController.IsCarrying() then return end -- com um objeto na mão o botão de golpe CARREGA o arremesso (PropController.Begin/Release)
	local now = os.clock()
	if now < nextAttackAt then
		-- cedo demais: dentro da janela de buffer o golpe fica na fila e sai assim que der (o servidor faz o mesmo)
		if nextAttackAt - now <= Melee.Buffer and not queuedAttack then
			queuedAttack = true
			task.delay(nextAttackAt - now + 0.01, function()
				queuedAttack = false
				CombatController.Attack(heavy)
			end)
		end
		return
	end
	if CombatController.Blocking then
		-- atacar da guarda: ela cai (o servidor derruba junto com o golpe) e o golpe sai
		CombatController.Blocking = false
		if blockTrack then blockTrack:Stop(0.1) end
		blockReadyAt = now + Melee.Block.RaiseCooldown
	end
	local chained = now - lastAttackAt <= Melee.ComboReset and comboIndex < #Melee.Hits
	if not chained or comboIndex == 0 then
		-- nova sequência: alterna as variações dos golpes leves
		if not heavy then variant = variant == "A" and "B" or "A" end
	end
	lastAttackAt = now
	if heavy then
		local i = (chained and comboIndex or 0) + 1
		local hit = Melee.Heavies[i]
		comboIndex = 0
		nextAttackAt = now + hit.Recovery + Melee.HeavyEndLag
		playMove(heavyTracks[i] or (lightTracks[#Melee.Hits] and lightTracks[#Melee.Hits].A), hit.HitTimes[1], hit.Recovery)
	else
		comboIndex = chained and comboIndex + 1 or 1
		local hit = Melee.Hits[comboIndex]
		nextAttackAt = now + hit.Recovery + (comboIndex == #Melee.Hits and Melee.EndLag or 0)
		local set = lightTracks[comboIndex]
		playMove(set and (set[variant] or set.A), hit.HitTime, hit.Recovery)
	end
	MeleeRemote:FireServer(heavy == true)
end

function CombatController.Heavy()
	CombatController.Attack(true)
end

function CombatController.SetBlocking(on: boolean)
	if on and PropController.IsCarrying() then PropController.Drop() return end -- defesa com objeto na mão = soltar
	if on and not canAct() then on = false end
	if on == CombatController.Blocking then return end
	if on and os.clock() < blockReadyAt then
		-- guarda recém-baixada: se o botão continuar apertado, levanta quando liberar
		task.delay(blockReadyAt - os.clock() + 0.02, function()
			if blockKeys > 0 and not CombatController.Blocking then CombatController.SetBlocking(true) end
		end)
		return
	end
	if not on then blockReadyAt = os.clock() + Melee.Block.RaiseCooldown end
	CombatController.Blocking = on
	if blockTrack then
		if on then
			if current and current.IsPlaying then current:Stop(0.05) end
			blockTrack:Play(0.1)
		else
			blockTrack:Stop(0.15)
		end
	end
	BlockRemote:FireServer(on)
end

function CombatController.Dash()
	local hum = humanoid()
	if not hum or not canAct() then return end
	local now = os.clock()
	if now < dashReadyAt then return end
	dashReadyAt = now + Melee.Dash.Cooldown
	local dir = hum.MoveDirection
	if dir.Magnitude < 0.1 then
		local look = workspace.CurrentCamera.CFrame.LookVector
		dir = Vector3.new(look.X, 0, look.Z)
	end
	if dir.Magnitude < 0.01 then return end
	dir = dir.Unit
	if dashTrack then
		dashTrack:Play(0.05, 1, dashTrack.Length > 0 and math.max(1, dashTrack.Length / 0.45) or 1)
	end
	DashRemote:FireServer(dir)
end

-- PC -----------------------------------------------------------------------------------------------------------------------
-- clique esquerdo = golpe leve (sai no clique); V = golpe pesado
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or Settings.IsTouch then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if PropController.IsCarrying() then PropController.Begin() else CombatController.Attack() end
	elseif Keybinds.Matches("Heavy", input) then
		CombatController.Heavy()
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 or Keybinds.Matches("Block", input) then
		blockKeys += 1
		CombatController.SetBlocking(true)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then PropController.Release() end
	if input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.Keyboard then
		-- (a tecla pode ter sido trocada com a defesa segurada: soltar qualquer tecla que não seja a de defesa não conta)
		if input.UserInputType == Enum.UserInputType.Keyboard and not Keybinds.Matches("Block", input) then return end
		blockKeys = math.max(0, blockKeys - 1)
		if blockKeys == 0 then CombatController.SetBlocking(false) end
	end
end)
UserInputService.WindowFocusReleased:Connect(function() blockKeys = 0; CombatController.SetBlocking(false) end)

player.CharacterAdded:Connect(onCharacter)
if player.Character then task.spawn(onCharacter, player.Character) end

-- Celular -------------------------------------------------------------------------------------------------------------------
if Settings.IsTouch then
	local LayoutManager = require(script.Parent.Parent.UI.LayoutManager)
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatButtons"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local function button(name: string, text: string, size: number, color: Color3): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Size = UDim2.fromOffset(size, size)
		b.Text = text
		b.Font = Enum.Font.GothamBold
		b.TextSize = size >= 80 and 15 or 12
		b.TextColor3 = Color3.fromRGB(240, 240, 245)
		b.BackgroundColor3 = Color3.fromRGB(30, 34, 44)
		b.BackgroundTransparency = 0.15
		b.Parent = gui
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = b
		local s = Instance.new("UIStroke"); s.Color = color; s.Thickness = 2; s.Parent = b
		return b
	end

	-- Visual e posições: UI.TouchStyle (arco ao redor do pulo, ícones). GOLPE: toque = golpe leve; SEGURAR = golpe
	-- pesado (dispara sozinho ao completar a carga, o anel enche de laranja). Assim não precisa de um botão PESADO.
	local TouchStyle = require(script.Parent.Parent.UI.TouchStyle)
	local Icons = require(game:GetService("ReplicatedStorage").Shared.Config.Icons)
	local HOLD = 0.32
	-- Segurar o GOLPE e arrastar o dedo gira a câmera (AttackAim). Mirando, o golpe pesado automático fica de lado: quem arrasta
	-- quer apontar e soltar para bater (levar a carga cheia no meio da mira disparava o pesado sem querer).
	local AttackAim = require(script.Parent.AttackAim)

	local function roundButton(name: string): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Parent = gui
		return b
	end

	local attack = roundButton("Attack")
	local attackStroke = TouchStyle.Dress(attack, TouchStyle.Colors.Attack, Icons.Get("TouchAttack"), 3)
	TouchStyle.Fit(attack, "Attack")
	LayoutManager.Register("Attack", attack, "Golpe (segure: pesado)", TouchStyle.Default("Attack"))
	-- anel de carga do golpe pesado
	local charge = Instance.new("Frame")
	charge.Name = "Charge"
	charge.AnchorPoint = Vector2.new(0.5, 0.5)
	charge.Position = UDim2.fromScale(0.5, 0.5)
	charge.Size = UDim2.fromScale(0, 0)
	charge.BackgroundColor3 = TouchStyle.Colors.Heavy
	charge.BackgroundTransparency = 0.55
	charge.BorderSizePixel = 0
	charge.ZIndex = attack.ZIndex
	local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0.5, 0); cc.Parent = charge
	charge.Parent = attack

	local holdInput: InputObject? = nil
	local holdStart, heavyFired = 0, false
	attack.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		if holdInput then return end
		holdInput, holdStart, heavyFired = input, os.clock(), false
		if PropController.IsCarrying() then PropController.Begin() end
		TouchStyle.Press(attack, true)
		if not LayoutManager.Editing then AttackAim.Begin(input) end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if holdInput and (input == holdInput or (input.UserInputType == Enum.UserInputType.MouseButton1 and holdInput.UserInputType == Enum.UserInputType.MouseButton1)) then
			holdInput = nil
			AttackAim.End(input)
			TouchStyle.Press(attack, false)
			charge.Size = UDim2.fromScale(0, 0)
			attackStroke.Color = TouchStyle.Colors.Attack
			if PropController.IsCharging() then PropController.Release() elseif not heavyFired then CombatController.Attack() end
		end
	end)
	game:GetService("RunService").RenderStepped:Connect(function()
		if not holdInput or heavyFired or PropController.IsCharging() then return end
		if AttackAim.IsDragging() then
			charge.Size = UDim2.fromScale(0, 0)
			attackStroke.Color = TouchStyle.Colors.Attack
			return
		end
		local t = (os.clock() - holdStart) / HOLD
		if t < 0.25 then return end -- toque rápido: nada de carga visível
		local f = math.clamp((t - 0.25) / 0.75, 0, 1)
		charge.Size = UDim2.fromScale(f * 0.92, f * 0.92)
		attackStroke.Color = TouchStyle.Colors.Attack:Lerp(TouchStyle.Colors.Heavy, f)
		if t >= 1 then
			heavyFired = true
			charge.Size = UDim2.fromScale(0, 0)
			attackStroke.Color = TouchStyle.Colors.Attack
			CombatController.Heavy()
		end
	end)

	local block = roundButton("Block")
	TouchStyle.Dress(block, TouchStyle.Colors.Defense, Icons.Get("TouchDefense"))
	TouchStyle.Fit(block, "Defense")
	block.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			TouchStyle.Press(block, true)
			CombatController.SetBlocking(true)
		end
	end)
	block.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			TouchStyle.Press(block, false)
			CombatController.SetBlocking(false)
		end
	end)
	LayoutManager.Register("Block", block, "Defesa", TouchStyle.Default("Defense"))
end

return CombatController
