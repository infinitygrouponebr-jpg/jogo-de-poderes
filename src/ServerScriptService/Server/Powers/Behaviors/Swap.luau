-- Troca (Config/Powers/Swap). Dois apertos:
--   1º: Plan acha o alvo pela mira (linha de visão, até Range) e devolve um plano "Mark" (grátis). Execute marca o alvo.
--   2º (marca ativa): mirando OUTRO jogador -> "Pair" (troca os dois entre si); senão -> "Self" (você troca com o marcado).
--       O custo/recarga depende do alvo (objeto barato, jogador caro, par mais caro). Execute faz a troca.
-- Tudo no servidor; os clientes só desenham (SwapMark / SwapMarkEnd / SwapDone). Estado da marca fica na entidade (e.SwapMark) e,
-- para a interface do dono, nos atributos SwapMarkUntil / SwapMarkKind do modelo dele.
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")
local Clock = require(RS.Shared.Utilities.Clock)
local EntityService = require(script.Parent.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Parent.Combat.CombatService)
local StatusService = require(script.Parent.Parent.Parent.Combat.StatusService)
local Feedback = require(script.Parent.Parent.Parent.Core.Feedback)
local MovementValidator = require(script.Parent.Parent.Parent.AntiExploit.MovementValidator)
local MapInteraction = require(script.Parent.Parent.MapInteraction)
local PowerUtil = require(script.Parent.Parent.PowerUtil)

local GRACE = 1.5 -- graça do anti-trapaça para quem foi teleportado

-- último soco que cada entidade acertou (para o nível 3: devolve recarga ao trocar com quem você acabou de acertar)
CombatService.DamageDealt:Connect(function(victim, source, _dealt, powerId)
	if source and powerId == nil then source.SwapLastHit = { Target = victim, T = Clock.Now() } end
end)

local function eyeOf(e): Vector3
	return e.Root.Position + Vector3.new(0, 1.5, 0)
end

-- objeto solto que pode ser trocado? (entulho da Singularidade ou peça sem âncora fora de personagens/loot)
local function isSwappableObject(p: Instance?, s): boolean
	if not p or not p:IsA("BasePart") or p:IsA("Terrain") or not p:IsDescendantOf(Workspace) then return false end
	if CollectionService:HasTag(p, "NoSwap") then return false end
	local big = math.max(p.Size.X, p.Size.Y, p.Size.Z)
	if big < s.ObjectMinSize or big > s.ObjectMaxSize then return false end
	if MapInteraction.IsDisplaced(p) then return true end
	if p.Anchored or p.AssemblyRootPart ~= p and p.AssemblyRootPart and p.AssemblyRootPart.Anchored then return false end
	-- nada de personagens, loot, armas/itens soltos ou peças presas a algo ancorado
	local cur: Instance? = p.Parent
	while cur and cur ~= Workspace do
		if cur:FindFirstChildOfClass("Humanoid") then return false end
		if CollectionService:HasTag(cur, "Loot") or cur.Name == "Loot" or cur.Name == "LootFolder" then return false end
		cur = cur.Parent
	end
	return #p:GetJoints() == 0 or MapInteraction.IsDisplaced(p)
end

local function validEntity(caster, e): boolean
	return e ~= nil and e ~= caster and e.Alive and not e.Dropping and e.Root ~= nil and e.Root.Parent ~= nil
end

-- linha de visão livre entre dois pontos (ignorando quem está nas pontas)
local function clearLine(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	return Workspace:Raycast(from, to - from, params) == nil
end

-- alvo pela mira: primeiro o que a esfera bate; se não bater em ninguém, o jogador mais perto do centro da mira (assistência)
local function findTarget(caster, s, dir: Vector3, excludeEntity)
	local origin = eyeOf(caster)
	local params = PowerUtil.ParamsExcluding(caster.Model)
	local hit = Workspace:Spherecast(origin, s.AimRadius, dir * s.Range, params)
	if hit then
		local e = EntityService.GetFromInstance(hit.Instance)
		if e and validEntity(caster, e) and e ~= excludeEntity then return "Entity", e end
		if not e and isSwappableObject(hit.Instance, s) then return "Object", hit.Instance end
	end
	-- assistência: jogador dentro do cone, no alcance, com linha livre
	local best, bestAng = nil, s.AimAssistDeg
	for _, e in EntityService.InRadius(origin, s.Range) do
		if validEntity(caster, e) and e ~= excludeEntity then
			local to = e.Root.Position - origin
			if to.Magnitude > 0.5 then
				local ang = math.deg(math.acos(math.clamp(to.Unit:Dot(dir), -1, 1)))
				if ang < bestAng and clearLine(origin, e.Root.Position, { caster.Model, e.Model }) then best, bestAng = e, ang end
			end
		end
	end
	if best then return "Entity", best end
	return nil
end

local function markAlive(m, s): boolean
	if not m or Clock.Now() > m.Until then return false end
	if m.Kind == "Entity" then return m.Target.Alive and m.Target.Root.Parent ~= nil end
	return m.Target.Parent ~= nil and m.Target:IsDescendantOf(Workspace)
end

local function positionOf(kind: string, target): Vector3
	return if kind == "Entity" then target.Root.Position else target.Position
end

local function clearMark(caster, reason: string?)
	local m = caster.SwapMark
	caster.SwapMark = nil
	if caster.Model.Parent then
		caster.Model:SetAttribute("SwapMarkUntil", nil)
		caster.Model:SetAttribute("SwapMarkKind", nil)
	end
	if m then Feedback.Broadcast("SwapMarkEnd", { Caster = caster.Model, Reason = reason }) end
end

local Swap = {}
Swap.IsSwappableObject = isSwappableObject

function Swap.Plan(caster, s, flags, dir: Vector3, _def, slot)
	local m = caster.SwapMark
	if m and not markAlive(m, s) then clearMark(caster, "Lost"); m = nil end
	if not m then
		local kind, target = findTarget(caster, s, dir, nil)
		if not kind then return nil, "NoTarget" end
		return { Mode = "Mark", Kind = kind, Target = target, EnergyCost = 0, Cooldown = s.MarkCooldown, CastTime = 0 }
	end
	-- confirmar: mirando outro jogador com a marca num jogador = troca os dois
	local maxDist = s.Range * s.ConfirmRangeMult
	if m.Kind == "Entity" then
		local kind2, other = findTarget(caster, s, dir, m.Target)
		if kind2 == "Entity" and other ~= m.Target then
			if (other.Root.Position - caster.Root.Position).Magnitude > maxDist then return nil, "OutOfRange" end
			if (m.Target.Root.Position - caster.Root.Position).Magnitude > maxDist then return nil, "OutOfRange" end
			return { Mode = "Pair", A = m.Target, B = other, EnergyCost = s.PairEnergy, Cooldown = s.PairCooldown, CastTime = s.PairCastTime }
		end
	end
	if (positionOf(m.Kind, m.Target) - caster.Root.Position).Magnitude > maxDist then return nil, "OutOfRange" end
	if m.Kind == "Object" then
		return { Mode = "Self", Kind = "Object", Target = m.Target, EnergyCost = s.ObjectEnergy, Cooldown = s.ObjectCooldown, CastTime = s.ObjectCastTime }
	end
	local cd = s.Cooldown
	local lh = caster.SwapLastHit
	if flags and flags.HitRefund and lh and lh.Target == m.Target and Clock.Now() - lh.T <= s.HitRefundWindow then
		cd *= 1 - s.HitRefundFraction
	end
	return { Mode = "Self", Kind = "Entity", Target = m.Target, EnergyCost = s.PlayerEnergy, Cooldown = cd, CastTime = s.CastTime }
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

local function afterSwap(caster, s, flags, victims)
	for _, v in victims do
		if flags and flags.Stagger and v ~= caster and not EntityService.AreAllies(caster, v) then
			StatusService.ApplyControl(v, "Stun", s.StaggerStun)
		end
		-- quem é trocado perde a conjuração em andamento (como ser puxado)
		if v ~= caster and v.Casting then StatusService.Interrupt(v) end
	end
end

function Swap.Execute(ctx)
	local caster, s, plan, flags = ctx.Caster, ctx.Stats, ctx.Plan, ctx.Flags
	if not plan then return end
	local now = Clock.Now()

	if plan.Mode == "Mark" then
		local mark = { Kind = plan.Kind, Target = plan.Target, Until = now + s.MarkDuration }
		caster.SwapMark = mark
		caster.Model:SetAttribute("SwapMarkUntil", Workspace:GetServerTimeNow() + s.MarkDuration)
		caster.Model:SetAttribute("SwapMarkKind", plan.Kind)
		Feedback.Broadcast("SwapMark", {
			Caster = caster.Model, Target = plan.Kind == "Entity" and plan.Target.Model or plan.Target,
			Duration = s.MarkDuration, PowerId = ctx.Def.Id,
		})
		-- marca vencida sem uso: some e deixa uma recarga curta (o "fingir" custa pouco, mas não dá para marcar sem parar)
		task.delay(s.MarkDuration, function()
			if caster.SwapMark ~= mark then return end
			clearMark(caster, "Expired")
			local slot = ctx.Slot
			if slot and caster.Slots[ctx.SlotIndex] == slot then
				local t = Clock.Now() + s.MarkExpireCooldown
				if t > slot.ReadyAt then slot.ReadyAt = t; slot.CooldownLen = s.MarkExpireCooldown end
				local PowerService = require(script.Parent.Parent.PowerService) -- (lazy: PowerService carrega os comportamentos)
				PowerService.Sync(caster)
			end
		end)
		return
	end

	local mark = caster.SwapMark
	clearMark(caster, "Used")
	if plan.Mode == "Pair" then
		local a, b = plan.A, plan.B
		if not (validEntity(caster, a) and validEntity(caster, b)) then return end
		local pa, pb = a.Root.Position, b.Root.Position
		teleport(a, pb)
		teleport(b, pa)
		Feedback.Broadcast("SwapDone", { From = pa, To = pb, A = a.Model, B = b.Model, PowerId = ctx.Def.Id })
		afterSwap(caster, s, flags, { a, b })
		return
	end

	if not caster.Alive then return end
	local myPos = caster.Root.Position
	if plan.Kind == "Entity" then
		local t = plan.Target
		if not validEntity(caster, t) or (mark and mark.Target ~= t) then return end
		local tp = t.Root.Position
		teleport(caster, tp)
		teleport(t, myPos)
		Feedback.Broadcast("SwapDone", { From = myPos, To = tp, A = caster.Model, B = t.Model, PowerId = ctx.Def.Id })
		afterSwap(caster, s, flags, { t })
	else
		local p: BasePart = plan.Target
		if not p.Parent then return end
		local op = p.Position
		local up = p.Size.Y * 0.5 + 3
		-- o objeto vai para onde você estava (apoiado no chão), você vai para cima dele
		local hum = caster.Humanoid
		local feet = myPos - Vector3.new(0, (hum and hum.HipHeight or 2) + caster.Root.Size.Y * 0.5, 0)
		local wasAnchored = p.Anchored
		p.AssemblyLinearVelocity = Vector3.zero
		p.AssemblyAngularVelocity = Vector3.zero
		p.CFrame = (p.CFrame - p.Position) + feet + Vector3.new(0, p.Size.Y * 0.5, 0)
		p.Anchored = wasAnchored
		teleport(caster, op + Vector3.new(0, up, 0))
		Feedback.Broadcast("SwapDone", { From = myPos, To = op, A = caster.Model, B = p, PowerId = ctx.Def.Id })
	end
end

-- morte / reset: a marca some
EntityService.Died:Connect(function(e)
	if e.SwapMark then clearMark(e, "Dead") end
end)
EntityService.Reset:Connect(function(e)
	if e.SwapMark then clearMark(e, "Reset") end
	e.SwapLastHit = nil
end)

return Swap
