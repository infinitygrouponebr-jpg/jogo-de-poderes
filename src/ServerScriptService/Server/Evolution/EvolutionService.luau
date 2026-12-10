-- Evolução dos poderes durante a partida. Fontes de XP: dano, eliminações, fragmentos e eventos.
-- Limites: teto por ação, teto por vítima, soma máxima de níveis, intervalo entre evoluções e catch-up.
-- Nível 2 exige escolha do jogador; nível 3 é aplicado automaticamente.
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Evolution)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Clock = require(RS.Shared.Utilities.Clock)
local Validate = require(RS.Shared.Utilities.Validate)
local Balance = require(RS.Shared.Config.Balance)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local PowerService = require(script.Parent.Parent.Powers.PowerService)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local MatchLog = require(script.Parent.Parent.Core.MatchLog)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)

local EvolutionService = {}

local function totalLevels(e): number
	local n = 0
	for i = 1, Balance.Slots do
		local s = e.Slots[i]
		if s then n += s.Level end
	end
	return n
end

local function slotIndexFor(e, powerId: string?): number?
	if not powerId then return nil end
	for i = 1, Balance.Slots do
		if e.Slots[i] and e.Slots[i].Id == powerId then return i end
	end
	return nil
end

-- Slot menos evoluído que ainda pode evoluir (usado por fragmentos/eventos).
local function weakestSlot(e): number?
	local best, bestKey
	for i = 1, Balance.Slots do
		local s = e.Slots[i]
		if s and s.Level < 3 then
			local key = s.Level * 1000 + s.XP
			if not bestKey or key < bestKey then best, bestKey = i, key end
		end
	end
	return best
end

-- Multiplicador de recuperação em relação à média dos jogadores vivos.
local function catchUp(e): number
	local sum, n = 0, 0
	for _, o in EntityService.All() do
		if (o.Player or o.IsBot) and o.Alive then
			sum += totalLevels(o)
			n += 1
		end
	end
	if n == 0 then return 1 end
	local diff = sum / n - totalLevels(e)
	local c = Config.CatchUp
	return math.clamp(1 + diff * c.PerLevelDifference, c.Min, c.Max)
end

local tryLevelUp

local function applyLevel(e, slotIndex: number, level: number, choiceId: string?): boolean
	local slot = e.Slots[slotIndex]
	if not slot then return false end
	local cost = Config.Thresholds[level]
	local ok = PowerService.SetLevel(e, slotIndex, level, choiceId)
	if not ok then return false end
	slot.XP = math.max(0, slot.XP - cost)
	local nextCost = Config.Thresholds[level + 1]
	slot.XP = nextCost and math.min(slot.XP, nextCost) or 0
	e.NextLevelUpAt = Clock.Now() + Config.LevelUpCooldown
	MatchLog.Evolution(e, slot.Id, level, choiceId)
	Feedback.Broadcast("Evolve", { Model = e.Model, PowerId = slot.Id, Level = level })
	PowerService.Sync(e)
	task.defer(tryLevelUp, e)
	return true
end

tryLevelUp = function(e)
	if not e.Alive or e.PendingUpgrade then return end
	local now = Clock.Now()
	if now < e.NextLevelUpAt then
		if not e.EvoRetry then
			e.EvoRetry = true
			task.delay(e.NextLevelUpAt - now + 0.05, function()
				e.EvoRetry = false
				tryLevelUp(e)
			end)
		end
		return
	end
	if totalLevels(e) >= Config.TotalLevelCap then return end

	local bestSlot, bestRatio
	for i = 1, Balance.Slots do
		local s = e.Slots[i]
		local need = s and Config.Thresholds[s.Level + 1]
		if s and need and s.XP >= need then
			local ratio = s.XP / need
			if not bestRatio or ratio > bestRatio then bestSlot, bestRatio = i, ratio end
		end
	end
	if not bestSlot then return end

	local slot = e.Slots[bestSlot]
	local nextLevel = slot.Level + 1
	local def = PowerRegistry.Get(slot.Id)
	if def.Choices and def.Choices[nextLevel] then
		e.PendingUpgrade = { Slot = bestSlot, Level = nextLevel }
		PowerService.Sync(e)
		if e.Player then Feedback.To(e.Player, "UpgradeReady", { PowerId = slot.Id, Level = nextLevel }) end
	else
		applyLevel(e, bestSlot, nextLevel, nil)
	end
end

-- Concede XP. slotIndex nil = slot menos evoluído. Retorna o XP efetivamente concedido.
function EvolutionService.AddXP(e, slotIndex: number?, amount: number, _source: string?): number
	if not e.Alive or amount ~= amount or amount <= 0 then return 0 end
	slotIndex = slotIndex or weakestSlot(e)
	local slot = slotIndex and e.Slots[slotIndex]
	if not slot or slot.Level >= 3 then return 0 end

	amount = math.min(amount * catchUp(e), Config.MaxXPPerAction)
	local cap = Config.Thresholds[slot.Level + 1]
	local before = slot.XP
	slot.XP = math.min(slot.XP + amount, cap)
	PowerService.Sync(e)
	tryLevelUp(e)
	return slot.XP - before
end

function EvolutionService.GrantFragment(e)
	return EvolutionService.AddXP(e, nil, Config.Fragment.XP, "Fragment")
end

function EvolutionService.GrantEventReward(e)
	return EvolutionService.AddXP(e, nil, Config.Event.XP, "Event")
end

-- Escolha do jogador para o nível 2 (validada contra o pendente do servidor).
function EvolutionService.Choose(e, slotIndex: number, choiceId: string): boolean
	local pu = e.PendingUpgrade
	if not e.Alive or not pu or pu.Slot ~= slotIndex then return false end
	local ok = applyLevel(e, pu.Slot, pu.Level, choiceId)
	if ok then
		e.PendingUpgrade = nil
		PowerService.Sync(e)
	end
	return ok
end

-- Fontes de XP ---------------------------------------------------------------------

CombatService.DamageDealt:Connect(function(victim, source, dealt: number, powerId: string?)
	if not source or source == victim or EntityService.IsTraining(victim) then return end
	local idx = slotIndexFor(source, powerId)
	if not idx then return end
	local used = source.EvoDamageXP[victim] or 0
	local room = Config.Damage.PerVictimCap - used
	if room <= 0 then return end
	local xp = math.min(dealt * Config.Damage.XPPerDamage, room)
	source.EvoDamageXP[victim] = used + xp
	EvolutionService.AddXP(source, idx, xp, "Damage")
end)

CombatService.Eliminated:Connect(function(victim, killer, powerId: string?)
	if not killer then return end
	local bounty = Config.Kill.Base + Config.Kill.PerVictimLevel * totalLevels(victim)
	EvolutionService.AddXP(killer, slotIndexFor(killer, powerId), bounty, "Kill")
end)

Remotes.ChooseUpgrade.OnServerEvent:Connect(function(player: Player, slot, choiceId)
	if not RateLimiter.Check(player, "ChooseUpgrade") then return end
	if not Validate.IsInt(slot, 1, Balance.Slots) or type(choiceId) ~= "string" or #choiceId > 32 then return end
	local e = EntityService.GetFromPlayer(player)
	if e then EvolutionService.Choose(e, slot, choiceId) end
end)

return EvolutionService
