-- Troca (Config/Powers/Swap). O poder LANÇA um disparo de marca (ProjectileService com OnHit, sem dano).
--   1º acerto  -> marca o alvo (jogador/bot ou objeto solto) por MarkDuration s.
--   2º acerto em OUTRO alvo -> ativação: ActivationDelay s depois os dois marcados trocam de lugar.
--   Agachar com 1 marca (remote SwapActivate / Swap.Activate) -> ativação: SelfActivationDelay s depois VOCÊ troca com o marcado
--   (sem limite de distância enquanto a marca durar). Se não der, o dono recebe SwapFail { Reason } (aviso na tela).
-- Posições: cada um vai para a BASE do outro. Base de objeto = fundo da caixa do objeto no mundo (peça tombada também); quem vai para o
-- lugar de um objeto pisa no chão que estiver embaixo dele (raio que ignora o próprio objeto e o entulho que não colide com corpos).
-- Sem chão embaixo do destino de uma entidade (vazio) -> a troca é cancelada.
-- Tudo no servidor; os clientes só desenham (SwapMark / SwapMarkEnd / SwapCharge / SwapDone). Estado na entidade (e.SwapState) e,
-- para a interface do dono, no atributo SwapMarks (1 = tem um alvo marcado) do modelo dele.
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")
local Clock = require(RS.Shared.Utilities.Clock)
local EntityService = require(script.Parent.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Parent.Combat.CombatService)
local StatusService = require(script.Parent.Parent.Parent.Combat.StatusService)
local ProjectileService = require(script.Parent.Parent.Parent.Combat.ProjectileService)
local ProjectileBehavior = require(script.Parent.Projectile)
local Feedback = require(script.Parent.Parent.Parent.Core.Feedback)
local Remotes = require(script.Parent.Parent.Parent.Core.Remotes)
local RateLimiter = require(script.Parent.Parent.Parent.AntiExploit.RateLimiter)
local MovementValidator = require(script.Parent.Parent.Parent.AntiExploit.MovementValidator)
local MapInteraction = require(script.Parent.Parent.MapInteraction)

local GRACE = 1.5 -- graça do anti-trapaça para quem foi teleportado
local POWER = "Swap"

local function powerService()
	return require(script.Parent.Parent.PowerService) -- (lazy: o PowerService carrega os comportamentos)
end

-- último soco que cada entidade acertou (nível 3: devolve recarga ao trocar você com quem você acabou de acertar)
CombatService.DamageDealt:Connect(function(victim, source, _dealt, powerId)
	if source and powerId == nil then source.SwapLastHit = { Target = victim, T = Clock.Now() } end
end)

-- objeto solto que pode ser trocado? (entulho da Singularidade ou peça sem âncora fora de personagens/loot)
local function isSwappableObject(p: Instance?, s): boolean
	if not p or not p:IsA("BasePart") or p:IsA("Terrain") or not p:IsDescendantOf(Workspace) then return false end
	if CollectionService:HasTag(p, "NoSwap") then return false end
	local big = math.max(p.Size.X, p.Size.Y, p.Size.Z)
	if big < s.ObjectMinSize or big > s.ObjectMaxSize then return false end
	if MapInteraction.IsDisplaced(p) then return true end
	if p.Anchored then return false end
	local cur: Instance? = p.Parent
	while cur and cur ~= Workspace do
		if cur:FindFirstChildOfClass("Humanoid") then return false end
		if CollectionService:HasTag(cur, "Loot") or cur.Name == "Loot" or cur.Name == "LootFolder" then return false end
		cur = cur.Parent
	end
	return #p:GetJoints() == 0
end

-- alvo marcado: { Kind = "Entity", Entity = e } | { Kind = "Object", Part = p }
local function targetAlive(t): boolean
	if t.Kind == "Entity" then return t.Entity.Alive and t.Entity.Root ~= nil and t.Entity.Root.Parent ~= nil end
	return t.Part.Parent ~= nil and t.Part:IsDescendantOf(Workspace)
end
local function targetPos(t): Vector3
	return if t.Kind == "Entity" then t.Entity.Root.Position else t.Part.Position
end
local function targetInstance(t): Instance
	return if t.Kind == "Entity" then t.Entity.Model else t.Part
end
local function sameTarget(a, b): boolean
	return a.Kind == b.Kind and a.Entity == b.Entity and a.Part == b.Part
end

local function setMarksAttr(caster, n: number?)
	if caster.Model.Parent then caster.Model:SetAttribute("SwapMarks", n) end
end

-- apaga a marca (e a ativação pendente) do conjurador
local function clear(caster, reason: string)
	local st = caster.SwapState
	if not st then return end
	caster.SwapState = nil
	setMarksAttr(caster, nil)
	Feedback.Broadcast("SwapMarkEnd", { Caster = caster.Model, Reason = reason })
end

local function setCooldown(caster, slotIndex: number?, slotRef, seconds: number)
	if not slotRef or not slotIndex or caster.Slots[slotIndex] ~= slotRef then return end
	slotRef.ReadyAt = Clock.Now() + seconds
	slotRef.CooldownLen = seconds
	powerService().Sync(caster)
end

-- leva uma entidade para `pos` (mantém para onde ela olha), sem velocidade sobrando
local function teleport(e, pos: Vector3)
	MovementValidator.Grant(e, GRACE)
	local look = e.Root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.1 then flat = Vector3.zAxis end
	e.Model:PivotTo(CFrame.lookAt(pos, pos + flat.Unit))
	e.Root.AssemblyLinearVelocity = Vector3.zero
end

-- meia altura da caixa da peça no mundo (vale para peça tombada: o Size.Y local não é a altura dela)
local function halfHeight(p: BasePart): number
	local cf, sz = p.CFrame, p.Size
	return 0.5 * (math.abs(cf.XVector.Y) * sz.X + math.abs(cf.YVector.Y) * sz.Y + math.abs(cf.ZVector.Y) * sz.Z)
end

local VOID_CHECK = 600 -- studs: sem chão até aqui embaixo = vazio
local FLOOR_BELOW_OBJECT = 14 -- até onde procura o chão embaixo de um objeto que está no alto (entulho caindo, peça pendurada)

-- chão embaixo de `from` (o que um corpo pisaria: respeita o grupo de colisão dos personagens), ignorando `ignore`
local function floorBelow(from: Vector3, depth: number, ignore: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = false
	params.RespectCanCollide = true
	params.CollisionGroup = MapInteraction.CharacterGroup()
	for _ = 1, 6 do
		local r = Workspace:Raycast(from, Vector3.new(0, -depth, 0), params)
		if not r then return nil end
		local m = r.Instance:FindFirstAncestorOfClass("Model")
		if m and m:FindFirstChildOfClass("Humanoid") then
			table.insert(ignore, m) -- corpo de alguém: atravessa
			params.FilterDescendantsInstances = ignore
		else
			return r
		end
	end
	return nil
end

-- base (pés) de cada alvo: entidades pelo quadril, objetos pelo fundo da caixa
local function feetOf(t): Vector3
	if t.Kind == "Entity" then
		local e = t.Entity
		local hip = (e.Humanoid and e.Humanoid.HipHeight or 2) + e.Root.Size.Y * 0.5
		return e.Root.Position - Vector3.new(0, hip, 0)
	end
	return t.Part.Position - Vector3.new(0, halfHeight(t.Part), 0)
end

-- onde a entidade fica quando vai para o lugar de `other`: no lugar de um objeto, pisa no chão embaixo dele (se o objeto estiver no
-- alto, até FLOOR_BELOW_OBJECT abaixo do fundo dele; senão fica na altura do fundo, como estaria em cima de algo). nil = vazio.
local function entityDestination(other, ignore: { Instance }): Vector3?
	local base = feetOf(other)
	if other.Kind == "Object" then
		local top = other.Part.Position + Vector3.new(0, halfHeight(other.Part) + 1, 0)
		local depth = (top.Y - base.Y) + FLOOR_BELOW_OBJECT
		local hit = floorBelow(top, depth, ignore)
		if hit then return Vector3.new(base.X, hit.Position.Y, base.Z) end
	end
	-- não achou chão perto: confere que há algum chão lá embaixo (não manda ninguém para o vazio)
	if not floorBelow(base + Vector3.new(0, 1, 0), VOID_CHECK, ignore) then return nil end
	return base
end

local function placeAt(t, feet: Vector3)
	if t.Kind == "Entity" then
		local e = t.Entity
		local hip = (e.Humanoid and e.Humanoid.HipHeight or 2) + e.Root.Size.Y * 0.5
		teleport(e, feet + Vector3.new(0, hip + 0.2, 0))
	else
		local p = t.Part
		-- o servidor assume a física da peça (perto de um jogador ela é simulada pelo cliente dele e a posição nova "voltava")
		if not p.Anchored then pcall(function() p:SetNetworkOwner(nil) end) end
		p.AssemblyLinearVelocity = Vector3.zero
		p.AssemblyAngularVelocity = Vector3.zero
		p.CFrame = (p.CFrame - p.Position) + feet + Vector3.new(0, halfHeight(p) + 0.05, 0)
		if MapInteraction.IsDisplaced(p) then
			MapInteraction.Release(p, 0.1) -- entulho: religa a física para assentar no lugar novo (e congelar de novo)
		elseif not p.Anchored then
			task.delay(3, function()
				if p.Parent and not p.Anchored then pcall(function() p:SetNetworkOwnershipAuto() end) end
			end)
		end
	end
end

local function notify(caster, reason: string)
	if caster.Player then Feedback.To(caster.Player, "SwapFail", { Reason = reason }) end
end

-- executa a troca entre dois alvos (posições de agora). Devolve false se não deu (destino no vazio).
local function doSwap(caster, s, flags, a, b): boolean
	local ignore = { targetInstance(a), targetInstance(b) }
	local fa, fb = feetOf(a), feetOf(b)
	if a.Kind == "Entity" then fb = entityDestination(b, table.clone(ignore)) end
	if b.Kind == "Entity" then fa = entityDestination(a, table.clone(ignore)) end
	if not fa or not fb then return false end
	local pa, pb = targetPos(a), targetPos(b)
	placeAt(a, fb)
	placeAt(b, fa)
	Feedback.Broadcast("SwapDone", { From = pa, To = pb, A = targetInstance(a), B = targetInstance(b), PowerId = POWER })
	for _, t in { a, b } do
		local v = t.Kind == "Entity" and t.Entity or nil
		if v and v ~= caster then
			if v.Casting then StatusService.Interrupt(v) end -- quem é trocado perde a conjuração (como ser puxado)
			if flags and flags.Stagger and not EntityService.AreAllies(caster, v) then
				StatusService.ApplyControl(v, "Stun", s.StaggerStun)
			end
		end
	end
	return true
end

-- começa a ativação: avisa os clientes, espera `delay` s e troca (se os dois ainda existirem)
local function activate(caster, st, a, b, cooldown: number, delay: number)
	local s = st.Stats
	st.Pending = true
	setMarksAttr(caster, nil)
	setCooldown(caster, st.SlotIndex, st.Slot, cooldown)
	Feedback.Broadcast("SwapCharge", { Caster = caster.Model, A = targetInstance(a), B = targetInstance(b), Delay = delay, PowerId = POWER })
	task.delay(delay, function()
		if caster.SwapState ~= st then return end
		caster.SwapState = nil
		Feedback.Broadcast("SwapMarkEnd", { Caster = caster.Model, Reason = "Used" })
		if not caster.Alive then return end
		if not (targetAlive(a) and targetAlive(b)) then
			notify(caster, "Lost")
			setCooldown(caster, st.SlotIndex, st.Slot, s.MarkExpireCooldown) -- o alvo sumiu: recarga curta, não a da troca
			return
		end
		if not powerService().CombatGate() then return end
		if not doSwap(caster, s, st.Flags, a, b) then
			notify(caster, "Void")
			setCooldown(caster, st.SlotIndex, st.Slot, s.MarkExpireCooldown) -- não aconteceu: recarga curta, não a da troca
		end
	end)
end

-- o disparo acertou algo
local function onHit(caster, s, flags, slotIndex, slotRef, ent, inst)
	if not caster.Alive then return end
	local t
	if ent then
		if ent == caster or not ent.Alive or ent.Dropping then return end
		t = { Kind = "Entity", Entity = ent }
	elseif inst and isSwappableObject(inst, s) then
		t = { Kind = "Object", Part = inst }
	else
		return -- errou (parede, chão, nada)
	end
	local st = caster.SwapState
	if st and st.Pending then return end
	if st and (Clock.Now() > st.Until or not targetAlive(st.First)) then clear(caster, "Lost"); st = nil end
	if not st then
		st = { First = t, Until = Clock.Now() + s.MarkDuration, Stats = s, Flags = flags, SlotIndex = slotIndex, Slot = slotRef }
		caster.SwapState = st
		setMarksAttr(caster, 1)
		Feedback.Broadcast("SwapMark", { Caster = caster.Model, Target = targetInstance(t), Duration = s.MarkDuration, PowerId = POWER })
		task.delay(s.MarkDuration, function()
			if caster.SwapState ~= st or st.Pending then return end
			clear(caster, "Expired")
			setCooldown(caster, slotIndex, slotRef, s.MarkExpireCooldown)
		end)
		return
	end
	if sameTarget(st.First, t) then return end -- acertou o mesmo de novo: nada muda
	Feedback.Broadcast("SwapMark", { Caster = caster.Model, Target = targetInstance(t), Duration = s.ActivationDelay + 0.2, PowerId = POWER, Second = true })
	activate(caster, st, st.First, t, s.PairCooldown, s.ActivationDelay)
end

local Swap = {}
Swap.IsSwappableObject = isSwappableObject

-- não deixa disparar enquanto uma troca está para acontecer
function Swap.Plan(caster)
	local st = caster.SwapState
	if st and st.Pending then return nil, "Busy" end
	return {}
end

function Swap.Execute(ctx)
	local caster, s, flags = ctx.Caster, ctx.Stats, ctx.Flags
	local slotIndex, slotRef = ctx.SlotIndex, ctx.Slot
	local default = caster.Root.Position + Vector3.new(0, 1.5, 0) + ctx.Dir * 2
	local origin = ProjectileBehavior.HandOrigin(caster, ctx.Def.Id, ctx.Dir, default) -- sai da mão (Config/CastAnimations)
	ProjectileService.Spawn({
		Owner = caster, PowerId = ctx.Def.Id, Origin = origin, Direction = ctx.Dir,
		Speed = s.ProjectileSpeed, Radius = s.ProjectileRadius or 1, Range = s.Range, Damage = 0, AreaRadius = 0,
		OnHit = function(ent, inst) onHit(caster, s, flags, slotIndex, slotRef, ent, inst) end,
	})
end

-- Agachar com uma marca: você troca com o marcado (depois do tempo de ativação). Retorna ok, motivo.
function Swap.Activate(caster)
	local st = caster.SwapState
	if not st then return false, "NoMark" end
	if st.Pending then return false, "Busy" end
	if not caster.Alive or caster.Dropping then return false, "Dead" end
	if not StatusService.CanCast(caster) then return false, "Stunned" end
	if not powerService().CombatGate() then return false, "CombatDisabled" end
	local s = st.Stats
	if Clock.Now() > st.Until or not targetAlive(st.First) then clear(caster, "Lost") return false, "Lost" end
	local cd = if st.First.Kind == "Object" then s.SelfObjectCooldown else s.SelfPlayerCooldown
	local lh = caster.SwapLastHit
	if st.Flags and st.Flags.HitRefund and st.First.Kind == "Entity" and lh and lh.Target == st.First.Entity and Clock.Now() - lh.T <= s.HitRefundWindow then
		cd *= 1 - s.HitRefundFraction
	end
	activate(caster, st, { Kind = "Entity", Entity = caster }, st.First, cd, s.SelfActivationDelay or s.ActivationDelay)
	return true
end

Remotes.SwapActivate.OnServerEvent:Connect(function(player: Player)
	if not RateLimiter.Check(player, "SwapActivate") then return end
	local e = EntityService.GetFromPlayer(player)
	if not e then return end
	local ok, why = Swap.Activate(e)
	if not ok and why ~= "CombatDisabled" then notify(e, why) end
end)

-- morte / reset: a marca (e a troca pendente) some
EntityService.Died:Connect(function(e)
	if e.SwapState then clear(e, "Dead") end
end)
EntityService.Reset:Connect(function(e)
	if e.SwapState then clear(e, "Reset") end
	e.SwapLastHit = nil
end)

return Swap
