-- Cartas passivas: coleta, acúmulo com tetos globais e aplicação dos atributos.
-- Os atributos são sempre recalculados a partir da lista de cartas (nunca incrementados), então
-- não existe forma de ultrapassar os tetos de Config/Cards.Caps.
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Cards)
local Balance = require(RS.Shared.Config.Balance)
local Clock = require(RS.Shared.Utilities.Clock)
local Validate = require(RS.Shared.Utilities.Validate)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local StatusService = require(script.Parent.Parent.Combat.StatusService)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)

local CardService = {}

local regenSet = {}

local function recompute(e)
	local totals = {}
	for _, c in e.Cards do
		local def = Config.Cards[c.Id]
		totals[def.Stat] = (totals[def.Stat] or 0) + def.Values[c.Rarity]
	end
	local agg = {}
	for stat, cap in Config.Caps do
		agg[stat] = math.min(totals[stat] or 0, cap)
	end
	e.CardTotals, e.CardAgg = totals, agg

	if e.Alive and e.Humanoid.Parent then
		local hum = e.Humanoid
		local newMax = Balance.Health.Max * (1 + agg.Health)
		local old = hum.MaxHealth
		hum.MaxHealth = newMax
		if newMax > old then
			hum.Health += newMax - old
		else
			hum.Health = math.min(hum.Health, newMax)
		end
	end

	e.Resist = agg.Resist
	e.SpeedBonus = agg.Speed
	e.EnergyMax = Balance.Energy.Max * (1 + agg.Energy)
	e.Precision = agg.Precision
	e.Lifesteal = agg.Lifesteal
	e.RegenRate = agg.Regen
	regenSet[e] = agg.Regen > 0 or nil

	StatusService.Refresh(e)
	EntityService.Changed:Fire(e)
end

-- Retorna ok, uid | motivo
function CardService.Grant(e, cardId: string, rarity: string)
	local def = Config.Cards[cardId]
	if not def then return false, "UnknownCard" end
	if not def.Values[rarity] then return false, "UnknownRarity" end
	if not e.Alive then return false, "Dead" end
	if #e.Cards >= Config.MaxCards then return false, "Full" end
	e.NextCardUid += 1
	table.insert(e.Cards, { Uid = e.NextCardUid, Id = cardId, Rarity = rarity })
	e.MatchStats.CardsCollected += 1
	recompute(e)
	if e.Player then Feedback.To(e.Player, "CardGranted", { CardId = cardId, Rarity = rarity }) end
	return true, e.NextCardUid
end

function CardService.Discard(e, uid: number): boolean
	for i, c in e.Cards do
		if c.Uid == uid then
			table.remove(e.Cards, i)
			recompute(e)
			return true
		end
	end
	return false
end

-- Sorteia uma carta (raridade ponderada). Usado pelo sistema de loot.
function CardService.Roll(rng: Random?)
	rng = rng or Random.new()
	local total = 0
	for _, w in Config.RarityWeights do total += w end
	local pick = rng:NextNumber(0, total)
	local rarity = "Common"
	for _, r in Config.RarityOrder do
		pick -= Config.RarityWeights[r]
		if pick <= 0 then rarity = r break end
	end
	local ids = {}
	for id in Config.Cards do table.insert(ids, id) end
	table.sort(ids)
	return ids[rng:NextInteger(1, #ids)], rarity
end

EntityService.Reset:Connect(recompute)

-- Vampirismo: cura limitada por segundo.
CombatService.DamageDealt:Connect(function(victim, source, dealt: number)
	if not source or source == victim or not source.Alive or source.Lifesteal <= 0 then return end
	local now = Clock.Now()
	local win = source.LifestealWin
	if now - win.t0 >= 1 then
		win.t0, win.healed = now, 0
	end
	local allowed = math.max(0, Config.Lifesteal.MaxHealPerSecond - win.healed)
	local heal = math.min(dealt * source.Lifesteal, allowed)
	if heal > 0 then
		win.healed += CombatService.Heal(source, heal)
	end
end)

-- Regeneração: um único loop barato, só percorre quem tem a carta e saiu de combate.
task.spawn(function()
	while true do
		task.wait(Config.Regen.TickSeconds)
		local now = Clock.Now()
		for e in regenSet do
			if not e.Alive then
				regenSet[e] = nil
			elseif not Config.Regen.Enabled then
				-- regeneração automática desligada (Config/Cards Regen.Enabled): nada de cura sozinha
			elseif now - e.LastDamagedAt >= Config.Regen.DelayAfterDamage and e.Humanoid.Health < e.Humanoid.MaxHealth then
				CombatService.Heal(e, e.RegenRate * Config.Regen.TickSeconds)
			end
		end
	end
end)

Remotes.DiscardCard.OnServerEvent:Connect(function(player: Player, uid)
	if not RateLimiter.Check(player, "DiscardCard") then return end
	if not Validate.IsInt(uid, 1, 1e9) then return end
	local e = EntityService.GetFromPlayer(player)
	if e and e.Alive then CardService.Discard(e, uid) end
end)

return CardService
