-- Único ponto onde dano e cura são aplicados. Nenhum valor de dano vem do cliente.
local RS = game:GetService("ReplicatedStorage")
local Balance = require(RS.Shared.Config.Balance)
local Clock = require(RS.Shared.Utilities.Clock)
local Signal = require(RS.Shared.Utilities.Signal)
local EntityService = require(script.Parent.EntityService)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local MatchLog = require(script.Parent.Parent.Core.MatchLog)

local CombatService = {}
CombatService.Eliminated = Signal.new()  -- (victim, killer?, powerId?)
CombatService.DamageDealt = Signal.new() -- (victim, source?, amount, powerId?)

local KILL_CREDIT_WINDOW = 10

-- info: { Source = entity?, PowerId = string?, True = boolean? }  (Source ausente = dano ambiental, ex.: queda)
function CombatService.ApplyDamage(target, amount: number, info): number
	info = info or {}
	if not target.Alive or amount ~= amount or amount <= 0 then return 0 end
	local source = info.Source
	-- contrato: Source é uma entidade (tabela com MatchStats) ou nil (dano ambiental). Qualquer outra coisa vira nil.
	if source ~= nil and (type(source) ~= "table" or source.MatchStats == nil) then source = nil end
	if source and source == target then return 0 end
	if source and EntityService.AreAllies(source, target) then return 0 end

	local cfg = Balance.Damage
	local now = Clock.Now()
	target.LastDamagedAt = now

	local rawAmount = amount -- (para o MatchLog: dano pedido antes de teto/resistência/escudo)
	local absorbedTotal = 0
	amount = math.min(amount, cfg.MaxSingleHit)
	local resist = info.True and 0 or math.clamp(target.Resist, 0, cfg.MaxResistance)
	amount = math.max(amount * (1 - resist), amount * cfg.MinFractionAfterResist)

	local shield = (not info.True) and target.Shield or nil
	if shield and shield.Until > now and shield.Amount > 0 then
		local absorbed = math.min(shield.Amount, amount)
		shield.Amount -= absorbed
		amount -= absorbed
		absorbedTotal = absorbed
		if shield.Amount <= 0 then
			target.Shield = nil
			Feedback.Broadcast("ShieldBreak", { Model = target.Model })
		end
	end
	if amount <= 0 then return 0 end

	local hum = target.Humanoid
	local dealt = math.min(hum.Health, amount)
	if source then
		target.LastDamager = { Entity = source, PowerId = info.PowerId, Time = now }
		if not EntityService.IsTraining(target) then source.MatchStats.Damage += dealt end
	end
	hum.Health = hum.Health - amount
	Feedback.Broadcast("Hit", { Model = target.Model, Amount = dealt, PowerId = info.PowerId })
	if source and source.Player then
		Feedback.To(source.Player, "HitConfirm", { Amount = dealt, Kill = hum.Health <= 0 })
	end
	if target.Player then
		Feedback.To(target.Player, "DamageTaken", { Amount = dealt, From = source and source.Root.Position or nil, PowerId = info.PowerId })
	end
	MatchLog.Damage(target, source, dealt, info, { Raw = rawAmount, Absorbed = absorbedTotal })
	CombatService.DamageDealt:Fire(target, source, dealt, info.PowerId)
	return dealt
end

function CombatService.Heal(target, amount: number): number
	if not target.Alive or amount <= 0 then return 0 end
	local hum = target.Humanoid
	local healed = math.min(hum.MaxHealth - hum.Health, amount)
	hum.Health += healed
	MatchLog.Heal(target, healed)
	return healed
end

EntityService.Died:Connect(function(victim)
	local credit = victim.LastDamager
	local killer, powerId
	if credit and Clock.Now() - credit.Time <= KILL_CREDIT_WINDOW then
		killer = credit.Entity
		powerId = credit.PowerId
		if EntityService.IsTraining(victim) then
			killer = nil -- boneco de treino: sem abate, XP ou estatística (ver EntityService.IsTraining)
		else
			killer.MatchStats.Kills += 1
		end
	end
	MatchLog.Kill(victim, killer, powerId)
	Feedback.Broadcast("Elimination", {
		Victim = victim.Model.Name,
		Position = victim.Root.Position,
		Killer = killer and killer.Model.Name or nil,
		PowerId = powerId,
	})
	CombatService.Eliminated:Fire(victim, killer, powerId)
end)

return CombatService
