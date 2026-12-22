-- Combate corpo a corpo autoritativo: combo de 5 golpes, bloqueio e dash básico.
-- O cliente só PEDE ("ataquei", "estou bloqueando", "dash nesta direção"). O servidor decide o golpe do combo,
-- a cadência, a hitbox, o dano, o hitstun, o empurrão e o bloqueio. Valores em Shared.Config.Melee.
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Melee = require(RS.Shared.Config.Melee)
local Clock = require(RS.Shared.Utilities.Clock)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local MatchLog = require(script.Parent.Parent.Core.MatchLog)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)
local EntityService = require(script.Parent.EntityService)
local StatusService = require(script.Parent.StatusService)
local CombatService = require(script.Parent.CombatService)
local ElectricFistService = require(script.Parent.ElectricFistService)
local MotionService = require(script.Parent.MotionService)
local StaminaService = require(script.Parent.StaminaService)
local Balance = require(RS.Shared.Config.Balance)
local PropService = require(script.Parent.Parent.Props.PropService)
local Destruction = require(script.Parent.Parent.Destruction.DestructionService)

local MeleeService = {}
-- Ligação com a partida (Main): fora do combate (lobby/queda) não há ataque.
MeleeService.CombatGate = function(): boolean return true end

local function state(e)
	local m = e.Melee
	if not m then
		m = { Index = 0, LastAt = -math.huge, NextAt = 0, AttackUntil = 0, Blocking = false, DashReadyAt = 0, BlockAt = -math.huge, BlockReadyAt = 0, HitLockUntil = 0 }
		e.Melee = m
	end
	return m
end
MeleeService.State = state

local function canAct(e): boolean
	return e ~= nil and e.Alive and not e.Dropping and StatusService.CanCast(e) and StatusService.CanMove(e)
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return f.Magnitude > 1e-3 and f.Unit or Vector3.zero
end

function MeleeService.SetBlocking(e, on: boolean)
	if not e or not e.Alive then return end
	local m = state(e)
	local now = Clock.Now()
	if on and e.Carry then PropService.Drop(e) on = false end -- apertar DEFESA com um objeto na mão solta o objeto
	if on and (not canAct(e) or now < m.HitLockUntil or now < m.BlockReadyAt) then on = false end
	if m.Blocking == on then return end
	if on then m.BlockAt = now else m.BlockReadyAt = now + Melee.Block.RaiseCooldown end
	-- levantar a guarda custa stamina (bonecos de treino não pagam)
	if on and (e.Player or e.IsBot) and not StaminaService.Spend(e, Balance.Stamina.BlockStart) then return end
	m.Blocking = on
	MatchLog.Block(e, on)
	e.Model:SetAttribute("Blocking", on or nil) -- apresentação (VFX/animação nos clientes)
	StatusService.Refresh(e)
end

-- Hitstun silencioso: lentidão curta sem o evento "Control" (que tocaria som/efeito a cada soco) e sem DR,
-- para o combo de 5 golpes funcionar. Interrompe conjuração que pode ser interrompida.
-- lock = golpe leve sem empurrão: a vítima também fica sem atacar e sem levantar a guarda por Melee.HitLock (combo garantido;
-- quem bateu primeiro vence a troca). O atributo HitLocked avisa o cliente (para não tocar animação que o servidor vai recusar).
local function hitstun(t, duration: number, lock: boolean?)
	local now = Clock.Now()
	local cur = t.Status.Slow
	t.Status.Slow = { Until = math.max(cur and cur.Until or 0, now + duration), Factor = math.min(cur and cur.Factor or 1, Melee.HitstunFactor) }
	StatusService.Refresh(t)
	task.delay(duration + 0.05, StatusService.Refresh, t)
	StatusService.Interrupt(t)
	if lock then
		local m = state(t)
		m.HitLockUntil = now + Melee.HitLock
		t.Model:SetAttribute("HitLocked", true)
		task.delay(Melee.HitLock + 0.02, function()
			if t.Melee and Clock.Now() >= t.Melee.HitLockUntil then t.Model:SetAttribute("HitLocked", nil) end
		end)
	end
end

-- O alvo está bloqueando E virado para quem bate?
local function facingBlock(target, attacker): boolean
	local toAttacker = flat(attacker.Root.Position - target.Root.Position)
	return toAttacker:Dot(flat(target.Root.CFrame.LookVector)) > Melee.Block.FacingDot
end
local function blocks(target, attacker): boolean
	local tm = target.Melee
	return tm ~= nil and tm.Blocking and facingBlock(target, attacker)
end
-- Resultado do golpe contra quem está na guarda:
--   "none"    = não está bloqueando;  "block" = defendeu (pela frente, pagou a stamina do golpe);
--   "perfect" = defesa perfeita (guarda levantada há menos de PerfectWindow, de frente): anula o golpe, mesmo os que quebram guarda
--   "break"   = guarda quebrada (golpe pelas COSTAS/LADO, golpe que quebra guarda, ou sem stamina para segurar o golpe)
local function guardResult(t, e, hit): string
	local tm = t.Melee
	if not tm or not tm.Blocking then return "none" end
	if not facingBlock(t, e) then return "break" end
	if Clock.Now() - (tm.BlockAt or -math.huge) <= Melee.Block.PerfectWindow then return "perfect" end
	if hit.GuardBreak then return "break" end
	if (t.Player or t.IsBot) and not StaminaService.Spend(t, Balance.Stamina.BlockHit) then return "break" end
	return "block"
end

-- Inimigos dentro da hitbox do golpe, na direção `dir`.
local function enemiesIn(e, hit, dir: Vector3, params: OverlapParams): { any }
	local root = e.Root
	local center = CFrame.lookAt(root.Position, root.Position + dir) * CFrame.new(0, 0, -(hit.Range / 2 + 0.5))
	local out, seen = {}, {}
	for _, part in Workspace:GetPartBoundsInBox(center, Vector3.new(hit.Width + Melee.AimAssist, 6, hit.Range), params) do
		local t = EntityService.GetFromInstance(part)
		if t and not seen[t] and t ~= e and t.Alive and not EntityService.AreAllies(e, t) then
			seen[t] = true
			table.insert(out, t)
		end
	end
	return out
end

-- hit = entrada de Melee.Hits ou Melee.Heavies; last = último acerto do golpe (só ele empurra); look0 = direção no clique.
local function resolveHit(e, hit, index: number, heavy: boolean, last: boolean, look0: Vector3?)
	if not e.Alive or not StatusService.CanCast(e) then return end
	if e.Melee and Clock.Now() < e.Melee.HitLockUntil then return end -- levou golpe durante o seu: o seu é cancelado
	local root = e.Root
	local look = flat(root.CFrame.LookVector)
	if look == Vector3.zero then look = look0 or Vector3.zero end
	if look == Vector3.zero then return end

	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { e.Model }
	local list = enemiesIn(e, hit, look, params)
	-- ninguém na frente de agora: tenta a direção em que o golpe foi pedido (o alvo não escapa só por você girar um pouco)
	if #list == 0 and look0 and look0 ~= Vector3.zero and look0:Dot(look) < 0.99 then
		list = enemiesIn(e, hit, look0, params)
		if #list > 0 then look = look0 end
	end

	-- objetos do mapa na frente (cadeira, árvore...): o mais perto leva o golpe (pesado e finalizador valem 2)
	PropService.OnSwing(e, hit, look, (heavy or index >= #Melee.Hits) and 2 or 1)
	Destruction.Swing(e, hit, look, heavy, index >= #Melee.Hits) -- parede na frente: pesado e finalizador abrem buraco

	local pressed = false
	local nHit, nBlocked, nBroke = 0, 0, 0
	for _, t in list do
		local pos = t.Root.Position
		local knock = last and hit.Knockback or nil
		local guard = guardResult(t, e, hit)
		if guard == "perfect" then
			nBlocked += 1
			t.Model:SetAttribute("PerfectBlockAt", Clock.Now())
			StatusService.ApplyControl(e, "Stun", Melee.Block.PerfectStun)
			local em = state(e)
			em.Index, em.NextAt = 0, math.max(em.NextAt, Clock.Now() + Melee.Block.PerfectStun)
			StaminaService.Give(t, Melee.Block.PerfectRefund)
			Feedback.Broadcast("MeleeHit", { Model = t.Model, Position = pos, Index = index, Heavy = heavy or nil, Blocked = true, Perfect = true })
		elseif guard == "block" then
			nBlocked += 1
			CombatService.ApplyDamage(t, hit.Damage * Melee.Block.DamageFraction, { Source = e, Tag = "Blocked" })
			MotionService.Move(t, look * 8, 0.1) -- pequeno recuo de quem defendeu
			if not pressed then
				-- quem ataca acompanha o recuo (pressão): mantém a distância e o combo no alcance
				pressed = true
				MotionService.Move(e, look * 8, 0.1)
			end
			Feedback.Broadcast("MeleeHit", { Model = t.Model, Position = pos, Index = index, Heavy = heavy or nil, Blocked = true })
		else
			local broke = guard == "break"
			nHit += 1
			if broke then nBroke += 1 end
			if broke then
				MeleeService.SetBlocking(t, false)
				StatusService.ApplyControl(t, "Stun", Melee.Block.GuardBreakStun)
			end
			CombatService.ApplyDamage(t, hit.Damage, { Source = e, Tag = heavy and "Heavy" or "Light" })
			ElectricFistService.OnHit(e, t, (heavy or index >= #Melee.Hits) and true or false) -- forte: golpe pesado ou 5º golpe
			if t.Alive then
				if hit.Stun then
					StatusService.ApplyControl(t, "Stun", hit.Stun)
				elseif not broke then
					hitstun(t, hit.Hitstun or 0.45, knock == nil)
				end
				if knock then
					MotionService.Move(t, look * knock + Vector3.new(0, 18, 0), 0.22)
					Destruction.Slam(t, look * knock, e) -- jogado contra a parede: atravessa
				end
			end
			Feedback.Broadcast("MeleeHit", {
				Model = t.Model, Position = pos, Index = index, Heavy = heavy or nil,
				Final = (knock ~= nil or heavy) or nil, -- impacto forte (VFX/som)
				Knock = knock ~= nil or nil,              -- arremessado (reação de knockback)
				GuardBreak = broke or nil,
			})
		end
	end
	MatchLog.SwingResolved(e, heavy, index, nHit, nBlocked, nBroke)
end

-- heavy = golpe pesado. Leve: avança o combo (1..5). Pesado: escolhe Heavies[leves feitos + 1] e encerra a sequência.
function MeleeService.Attack(e, heavy: boolean?): boolean
	if not canAct(e) or e.Casting or not MeleeService.CombatGate() then return false end
	local m = state(e)
	local now = Clock.Now()
	if e.Carry then return false end -- com um objeto na mão o ataque é arremessar (PropService)
	if now < m.HitLockUntil then return false end
	if now < m.NextAt - Melee.Tolerance then
		-- cedo demais: dentro da janela de buffer, o golpe fica na fila e sai assim que a cadência deixar
		local wait = m.NextAt - now
		if wait <= Melee.Buffer and not m.Queued then
			m.Queued = true
			task.delay(wait + 0.01, function()
				m.Queued = nil
				if e.Alive then MeleeService.Attack(e, heavy) end
			end)
			return true
		end
		return false
	end
	if m.Blocking then MeleeService.SetBlocking(e, false) end -- atacar da guarda: a guarda cai e o golpe sai
	local look0 = flat(e.Root.CFrame.LookVector)

	local chained = now - m.LastAt <= Melee.ComboReset and m.Index < #Melee.Hits
	local index, hit, times
	if heavy then
		index = (chained and m.Index or 0) + 1
		hit = Melee.Heavies[index]
		times = hit.HitTimes
		m.Index = 0 -- o pesado fecha a sequência
		m.NextAt = now + hit.Recovery + Melee.HeavyEndLag
	else
		index = chained and m.Index + 1 or 1
		hit = Melee.Hits[index]
		times = { hit.HitTime }
		m.Index = index
		m.NextAt = now + hit.Recovery + (index == #Melee.Hits and Melee.EndLag or 0)
	end
	m.LastAt = now
	m.AttackUntil = now + hit.Recovery
	StatusService.Refresh(e)
	task.delay(hit.Recovery + 0.02, StatusService.Refresh, e)

	MatchLog.Swing(e, heavy == true, index)
	Feedback.Broadcast("MeleeSwing", { Model = e.Model, Index = index, Heavy = heavy or nil })
	for i, t in times do
		task.delay(t, resolveHit, e, hit, index, heavy == true, i == #times, look0)
	end
	return true
end

function MeleeService.Dash(e, dir: Vector3): boolean
	if not canAct(e) or e.Casting then return false end
	local m = state(e)
	local now = Clock.Now()
	if now < m.DashReadyAt then return false end
	local d = flat(dir)
	if d == Vector3.zero then d = flat(e.Root.CFrame.LookVector) end
	if d == Vector3.zero then return false end
	m.DashReadyAt = now + Melee.Dash.Cooldown
	MeleeService.SetBlocking(e, false)
	MotionService.Move(e, d * Melee.Dash.Speed, Melee.Dash.Duration)
	MatchLog.Dash(e)
	Feedback.Broadcast("BasicDash", { Model = e.Model, Direction = d, Duration = Melee.Dash.Duration })
	return true
end

-- stamina acabou segurando a guarda: ela cai (sem atordoar; atordoa quando um golpe a quebra)
StaminaService.OnEmpty = function(e)
	if e.Melee and e.Melee.Blocking then
		MeleeService.SetBlocking(e, false)
		Feedback.Broadcast("GuardDrop", { Model = e.Model })
	end
end

-- Remotes ---------------------------------------------------------------------------------------------------------
Remotes.Melee.OnServerEvent:Connect(function(player: Player, heavy: any)
	if heavy ~= nil and type(heavy) ~= "boolean" then return end
	if not RateLimiter.Check(player, "Melee") then return end
	local e = EntityService.GetFromPlayer(player)
	if e then MeleeService.Attack(e, heavy == true) end
end)

Remotes.Block.OnServerEvent:Connect(function(player: Player, on: any)
	if type(on) ~= "boolean" or not RateLimiter.Check(player, "Block") then return end
	MeleeService.SetBlocking(EntityService.GetFromPlayer(player), on)
end)

Remotes.BasicDash.OnServerEvent:Connect(function(player: Player, dir: any)
	if typeof(dir) ~= "Vector3" or dir ~= dir or dir.Magnitude > 2 then return end
	if not RateLimiter.Check(player, "BasicDash") then return end
	local e = EntityService.GetFromPlayer(player)
	if e then MeleeService.Dash(e, dir) end
end)

-- Teste no Studio: boneco de treino (CombatDummy) bloqueia quando o atributo DevBlock = true no modelo.
if game:GetService("RunService"):IsStudio() then
	EntityService.Registered:Connect(function(e)
		if e.Player then return end
		e.Model:GetAttributeChangedSignal("DevBlock"):Connect(function()
			MeleeService.SetBlocking(e, e.Model:GetAttribute("DevBlock") == true)
		end)
	end)
end

-- atordoado/enraizado não segura defesa
EntityService.Changed:Connect(function(e)
	if e.Melee and e.Melee.Blocking and not canAct(e) then MeleeService.SetBlocking(e, false) end
end)

return MeleeService
