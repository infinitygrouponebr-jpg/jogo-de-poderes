-- Corrente (Config/Powers/Chain). Lança um projétil de efeito (ProjectileService com OnHit, sem dano).
--   Acertou superfície/objeto -> Swing: o dono balança (a física roda no cliente: Client/Controllers/ChainController) até soltar.
--   Acertou entidade          -> Pull: o servidor puxa a entidade até o dono e, ao chegar, aplica o stun curto.
-- Eventos para os clientes (VFX): ChainFire, ChainAttach, ChainPull, ChainStun, ChainEnd. Estado no dono: e.ChainState.
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")
local Clock = require(RS.Shared.Utilities.Clock)
local EntityService = require(script.Parent.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Parent.Combat.CombatService)
local StatusService = require(script.Parent.Parent.Parent.Combat.StatusService)
local MotionService = require(script.Parent.Parent.Parent.Combat.MotionService)
local ProjectileService = require(script.Parent.Parent.Parent.Combat.ProjectileService)
local ProjectileBehavior = require(script.Parent.Projectile)
local Feedback = require(script.Parent.Parent.Parent.Core.Feedback)
local Remotes = require(script.Parent.Parent.Parent.Core.Remotes)
local RateLimiter = require(script.Parent.Parent.Parent.AntiExploit.RateLimiter)
local MovementValidator = require(script.Parent.Parent.Parent.AntiExploit.MovementValidator)
local PropService = require(script.Parent.Parent.Parent.Props.PropService)

local POWER = "Chain"
local PULL_STEP = 0.08
local MIN_ROPE = 6

local function powerService()
	return require(script.Parent.Parent.PowerService) -- (lazy: o PowerService carrega os comportamentos)
end

local function setCooldown(caster, slotIndex: number?, slotRef, seconds: number)
	if not slotRef or not slotIndex or caster.Slots[slotIndex] ~= slotRef then return end
	slotRef.ReadyAt = Clock.Now() + seconds
	slotRef.CooldownLen = seconds
	powerService().Sync(caster)
end

local Chain = {}

-- encerra o balanço/puxão do dono (recarga conforme o tipo)
local function finish(caster, st, reason: string)
	if caster.ChainState ~= st then return end
	caster.ChainState = nil
	if caster.Model.Parent then caster.Model:SetAttribute("ChainSwinging", nil) end
	if st.Kind == "Swing" then
		MovementValidator.Grant(caster, 2)
		setCooldown(caster, st.SlotIndex, st.Slot, st.Stats.ObjectCooldown)
		if caster.Player then Feedback.To(caster.Player, "ChainStop", { Reason = reason }) end
	end
	Feedback.Broadcast("ChainEnd", { Caster = caster.Model, Reason = reason, PowerId = POWER })
end

-- só um uso por vez: enquanto pendurado ou puxando, não dispara de novo (o mesmo botão solta)
function Chain.Plan(caster, s)
	if caster.ChainState then return nil, "Busy" end
	return { Cooldown = s.MissCooldown }
end

local function startPull(caster, s, flags, slotIndex, slotRef, target)
	local st = { Kind = "Pull", Target = target, Stats = s, SlotIndex = slotIndex, Slot = slotRef, Start = Clock.Now() }
	caster.ChainState = st
	setCooldown(caster, slotIndex, slotRef, s.EntityCooldown)
	Feedback.Broadcast("ChainPull", { Caster = caster.Model, Target = target.Model, PowerId = POWER })
	task.spawn(function()
		while caster.ChainState == st do
			if not (caster.Alive and target.Alive and target.Root and target.Root.Parent) then break end
			local goal = caster.Root.Position
			local delta = goal - target.Root.Position
			local dist = delta.Magnitude
			if dist <= s.PullStopDistance or Clock.Now() - st.Start > s.PullMaxTime then break end
			local speed = math.min(s.PullSpeed, dist / PULL_STEP)
			local dir = delta.Unit
			-- levanta um pouco: a corrente arranca o alvo do chão, sem atrito arrastando
			MotionService.Move(target, dir * speed + Vector3.new(0, 4, 0), PULL_STEP + 0.06)
			task.wait(PULL_STEP)
		end
		if caster.ChainState ~= st then return end
		if target.Alive and caster.Alive and (caster.Root.Position - target.Root.Position).Magnitude <= s.PullStopDistance + 3 then
			if not EntityService.AreAllies(caster, target) then
				if (s.PullDamage or 0) > 0 then CombatService.ApplyDamage(target, s.PullDamage, { Source = caster, PowerId = POWER }) end
				StatusService.ApplyControl(target, "Stun", s.StunDuration)
			end
			if target.Casting then StatusService.Interrupt(target) end
			Feedback.Broadcast("ChainStun", { Target = target.Model, Caster = caster.Model, Duration = s.StunDuration, PowerId = POWER })
		end
		finish(caster, st, "Pulled")
	end)
end

local function startSwing(caster, s, slotIndex, slotRef, point: Vector3)
	local player = caster.Player
	if not player then return false end -- bots não balançam
	local st = { Kind = "Swing", Point = point, Stats = s, SlotIndex = slotIndex, Slot = slotRef, Start = Clock.Now() }
	caster.ChainState = st
	caster.Model:SetAttribute("ChainSwinging", 1)
	MovementValidator.Grant(caster, s.MaxSwing + 2)
	setCooldown(caster, slotIndex, slotRef, s.MaxSwing + 2) -- (a recarga de verdade começa ao soltar)
	local length = math.max((caster.Root.Position - point).Magnitude, MIN_ROPE)
	Feedback.Broadcast("ChainAttach", { Caster = caster.Model, Point = point, PowerId = POWER })
	Feedback.To(player, "ChainSwing", { Point = point, Length = length, MaxTime = s.MaxSwing, ReelSpeed = s.ReelSpeed,
		Gravity = s.SwingGravity, Steer = s.SteerAccel, MaxSpeed = s.MaxSpeed })
	task.delay(s.MaxSwing, function() finish(caster, st, "Time") end)
	return true
end

local function onHit(caster, s, flags, slotIndex, slotRef, ent, inst, pos)
	if not caster.Alive or caster.ChainState then return end
	if ent then
		if ent == caster or not ent.Alive or ent.Dropping then return end
		startPull(caster, s, flags, slotIndex, slotRef, ent)
		return
	end
	if not inst or not inst:IsA("BasePart") or not pos then return end
	local m = inst:FindFirstAncestorOfClass("Model")
	if m and m:FindFirstChildOfClass("Humanoid") then return end -- corpo de alguém sem entidade: ignora
	if (pos - caster.Root.Position).Magnitude > s.Range + 6 then return end
	-- objeto solto (prop quebrado, entulho pequeno): a corrente o PUXA até o dono (recarga de objeto)
	local target = PropService.PullTarget(inst)
	if target then
		local st = { Kind = "PullObject", Stats = s, SlotIndex = slotIndex, Slot = slotRef, Start = Clock.Now() }
		caster.ChainState = st
		setCooldown(caster, slotIndex, slotRef, s.ObjectCooldown)
		if PropService.Pull(caster, target, s.PullSpeed, s.PullMaxTime, s.PullStopDistance + 1, function() finish(caster, st, "Pulled") end) then
			Feedback.Broadcast("ChainPull", { Caster = caster.Model, Target = target, PowerId = POWER })
		else
			caster.ChainState = nil
		end
		return
	end
	startSwing(caster, s, slotIndex, slotRef, pos)
end

function Chain.Execute(ctx)
	local caster, s, flags = ctx.Caster, ctx.Stats, ctx.Flags
	local slotIndex, slotRef = ctx.SlotIndex, ctx.Slot
	local default = caster.Root.Position + Vector3.new(0, 1.5, 0) + ctx.Dir * 2
	local origin = ProjectileBehavior.HandOrigin(caster, ctx.Def.Id, ctx.Dir, default)
	Feedback.Broadcast("ChainFire", { Caster = caster.Model, Origin = origin, Direction = ctx.Dir, Speed = s.ProjectileSpeed, Range = s.Range, PowerId = POWER })
	ProjectileService.Spawn({
		Owner = caster, PowerId = ctx.Def.Id, Origin = origin, Direction = ctx.Dir,
		Speed = s.ProjectileSpeed, Radius = s.ProjectileRadius or 1, Range = s.Range, Damage = 0, AreaRadius = 0,
		OnHit = function(ent, inst, pos) onHit(caster, s, flags, slotIndex, slotRef, ent, inst, pos) end,
	})
end

-- soltar o balanço (botão do poder de novo / pulo): remote do dono
function Chain.Release(caster)
	local st = caster.ChainState
	if st and st.Kind == "Swing" then finish(caster, st, "Release") end
end

Remotes.ChainRelease.OnServerEvent:Connect(function(player: Player)
	if not RateLimiter.Check(player, "ChainRelease") then return end
	local e = EntityService.GetFromPlayer(player)
	if e then Chain.Release(e) end
end)

EntityService.Died:Connect(function(e)
	if e.ChainState then finish(e, e.ChainState, "Dead") end
end)
EntityService.Reset:Connect(function(e)
	if e.ChainState then finish(e, e.ChainState, "Reset") end
end)

return Chain
