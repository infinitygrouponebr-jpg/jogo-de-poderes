-- Balanço da Corrente (poder Chain): a física do pêndulo roda aqui, no cliente do dono, para ficar suave sem lag. O servidor decide
-- o ponto, o tempo máximo e a graça do anti-trapaça (ChainSwing / ChainStop em CombatFeedback); soltar = botão do poder de novo,
-- pulo, chegar ao ponto, tocar o chão ou o tempo acabar (então o remote ChainRelease avisa o servidor, que começa a recarga).
--   corda: o corpo não passa do comprimento L; a corda encurta devagar (ReelSpeed), então um ponto alto leva o jogador até ele
--   gravidade (SwingGravity x), direcional lateral (SteerAccel), velocidade máxima (MaxSpeed); paredes tiram a parte da velocidade contra elas
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local Remotes = RS:WaitForChild("Remotes")
local Keybinds = require(script.Parent.Parent.Keybinds)
local StateController = require(script.Parent.StateController)

local player = Players.LocalPlayer
local ARRIVE = 7          -- studs do ponto: chegou
local MIN_ROPE = 4
local DRAG = 0.12         -- perda de velocidade por segundo
local YANK = 26           -- puxão inicial na direção do ponto
local HOP_ON_JUMP = 20    -- soltar pulando dá um impulso para cima
local HOP_ON_ARRIVE = 24  -- chegar a um ponto alto sobe num pulo (para passar a borda de um telhado)
local MIN_HOLD = 0.7      -- antes disto o toque no chão não solta (saindo do chão)
local WINCH = 75          -- studs/s² de puxão na direção do ponto (dobra no começo)
local LIFT = 2.6           -- ao sair do chão o corpo é erguido (senão o atrito do chão o arrasta)
local LAUNCH_UP = 38       -- velocidade vertical mínima na largada
local CLIMB_TIME = 0.5     -- por este tempo a subida não cai abaixo de CLIMB_UP (arco no ar antes de ir ao ponto)
local CLIMB_UP = 20
local ASSIST_TIME = 1.5    -- no começo a gravidade pesa menos: o voo vai reto ao ponto mesmo que ele esteja no nível do chão
local ASSIST_GRAV = 0.3
local HOMING_DIST = 22     -- perto do ponto a trajetória se curva para ele
local HOMING_SPEED = 32
local HOMING_RATE = 9

local ChainController = {}
ChainController.Active = false

local conn: RBXScriptConnection? = nil
local lv: LinearVelocity? = nil
local att: Attachment? = nil
local cur: any = nil

local function stop(reason: string, hop: number?)
	if not cur then return end
	local c = cur
	cur = nil
	ChainController.Active = false
	if conn then conn:Disconnect() conn = nil end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if lv then lv:Destroy() lv = nil end
	if att then att:Destroy() att = nil end
	if root then
		local v = c.V
		if hop then v = Vector3.new(v.X, math.max(v.Y, 0) + hop, v.Z) end
		root.AssemblyLinearVelocity = v -- sai com a velocidade que tinha (o momento do balanço)
	end
	if reason ~= "Server" then Remotes.ChainRelease:FireServer() end
end

local function rayParams(char: Model)
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = { char }
	p.RespectCanCollide = true
	return p
end

local function begin(d: any)
	if typeof(d.Point) ~= "Vector3" then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then return end
	if cur then stop("Server") end
	local G = workspace.Gravity
	cur = {
		P = d.Point, L = math.max(tonumber(d.Length) or 30, MIN_ROPE), Reel = tonumber(d.ReelSpeed) or 14,
		Grav = (tonumber(d.Gravity) or 0.9) * G, Steer = tonumber(d.Steer) or 30, Max = tonumber(d.MaxSpeed) or 95,
		Start = os.clock(), MaxTime = tonumber(d.MaxTime) or 6, Params = rayParams(char),
	}
	local toward = (cur.P - root.Position)
	cur.V = root.AssemblyLinearVelocity * 0.5 + (toward.Magnitude > 0.1 and toward.Unit or Vector3.yAxis) * YANK + Vector3.new(0, 6, 0)
	-- saindo do chão: ergue o corpo e dá um impulso para cima, assim ele já parte no ar em arco (não se arrasta no piso)
	cur.Air = hum.FloorMaterial == Enum.Material.Air
	if not cur.Air then
		local up = rayParams(char)
		local hit = workspace:Raycast(root.Position, Vector3.new(0, LIFT + 3, 0), up)
		local lift = hit and math.max(hit.Distance - 3.2, 0) or LIFT
		root.CFrame += Vector3.new(0, lift, 0)
		cur.V = Vector3.new(cur.V.X, math.max(cur.V.Y, LAUNCH_UP), cur.V.Z)
	end
	ChainController.Active = true
	att = Instance.new("Attachment")
	att.Name = "ChainAtt"
	att.Parent = root
	lv = Instance.new("LinearVelocity")
	lv.Name = "ChainLV"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = 1e7
	lv.VectorVelocity = cur.V
	lv.Parent = root
	hum:ChangeState(Enum.HumanoidStateType.Freefall)
	conn = RunService.Heartbeat:Connect(function(dt)
		local c = cur
		if not c then return end
		local char2 = player.Character
		local r = char2 and char2:FindFirstChild("HumanoidRootPart") :: BasePart?
		local h = char2 and char2:FindFirstChildOfClass("Humanoid")
		if not r or not h or h.Health <= 0 then stop("Dead") return end
		local now = os.clock()
		if now - c.Start > c.MaxTime + 0.3 then stop("Time") return end
		dt = math.min(dt, 1 / 20)
		local pos = r.Position
		local v: Vector3 = c.V
		-- gravidade e direcional (no plano, pela câmera: W = para onde a câmera olha)
		local assist = (now - c.Start < ASSIST_TIME and (c.P - pos).Magnitude > 10) and ASSIST_GRAV or 1
		v += Vector3.new(0, -c.Grav * assist * dt, 0)
		local move = h.MoveDirection
		if move.Magnitude > 0.05 then v += Vector3.new(move.X, 0, move.Z) * c.Steer * dt end
		-- a corda acompanha o corpo e encurta (nunca fica frouxa): leva o jogador até o ponto
		local rel = pos - c.P
		local dist = rel.Magnitude
		c.L = math.max(MIN_ROPE, math.min(c.L, dist) - c.Reel * dt)
		if dist <= ARRIVE then stop("Arrive", HOP_ON_ARRIVE) return end
		-- o guincho: puxa na direção do ponto (como a teia do Homem-Aranha), mais forte no começo para tirar do chão
		local winch = WINCH * (1 + math.clamp(1 - (now - c.Start) / 0.6, 0, 1))
		v += (-rel / math.max(dist, 0.1)) * winch * dt
		if dist > c.L then
			local n = rel / dist
			local out = v:Dot(n)
			if out > 0 then v -= n * out end -- tira a parte da velocidade que estica a corda
			v -= n * math.min((dist - c.L) * 8, 40) -- e traz de volta para dentro do comprimento
		end
		v *= 1 - DRAG * dt
		-- começo: mantém uma subida mínima (o arco) para não raspar o chão antes do guincho pegar força
		local elapsed = now - c.Start
		if elapsed < CLIMB_TIME and dist > 14 and v.Y < CLIMB_UP then v = Vector3.new(v.X, CLIMB_UP, v.Z) end
		-- perto do ponto: a velocidade se curva para ele (não passa direto nem cai antes de chegar)
		if dist < HOMING_DIST and now - c.Start < c.MaxTime then
			local want = (-rel / math.max(dist, 0.1)) * math.min(v.Magnitude, math.max(dist * 3.5, HOMING_SPEED))
			v = v:Lerp(want, math.min(dt * HOMING_RATE, 1))
		end
		if v.Magnitude > c.Max then v = v.Unit * c.Max end
		-- parede à frente: tira a parte da velocidade contra ela (o LinearVelocity empurraria o corpo para dentro)
		local ahead = v * dt + (v.Magnitude > 0.1 and v.Unit * 1.6 or Vector3.zero)
		if ahead.Magnitude > 0.01 then
			local hit = workspace:Raycast(pos, ahead, c.Params)
			if hit then
				local n = hit.Normal
				v -= n * math.min(v:Dot(n), 0)
			end
		end
		c.V = v
		if lv then lv.VectorVelocity = v end
		-- chão: encostou depois de um tempo, solta (senão arrastaria pelo chão)
		if h.FloorMaterial == Enum.Material.Air then c.Air = true end
		if c.Air and now - c.Start > (dist > 12 and ASSIST_TIME or MIN_HOLD) and h.FloorMaterial ~= Enum.Material.Air and v.Y <= 1 then
			stop("Ground")
		end
	end)
end

Remotes:WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if type(kind) ~= "string" or type(data) ~= "table" then return end
	if kind == "ChainSwing" then begin(data)
	elseif kind == "ChainStop" then stop("Server") end
end)

-- soltar: o botão do poder de novo (qualquer slot: só vale enquanto está pendurado) ou pular
UserInputService.InputBegan:Connect(function(input, processed)
	if not cur or processed or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	for slot = 1, 3 do
		if input.KeyCode == Keybinds.Get("Cast" .. slot) then
			local s = StateController.Slots[slot]
			if s and s.Id == "Chain" then stop("Release") return end
		end
	end
end)
UserInputService.JumpRequest:Connect(function()
	if cur then stop("Jump", HOP_ON_JUMP) end
end)

return ChainController
