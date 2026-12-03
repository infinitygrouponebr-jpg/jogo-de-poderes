-- Ferramenta de balanceamento: valida regras obrigatórias para TODAS as combinações de nível/escolha
-- e imprime tabelas comparativas (dano, recarga, DPS, uptime defensivo, mobilidade).
local RS = game:GetService("ReplicatedStorage")
local Balance = require(RS.Shared.Config.Balance)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local PowerStats = require(RS.Shared.Utilities.PowerStats)

local BalanceLint = {}

-- Gera todas as variantes: nível 1, 2 (cada escolha), 3 (cada escolha de nível 2).
local function variants(def)
	local out = { { Level = 1, Choices = {} } }
	local opts2 = def.Choices and def.Choices[2] or { false }
	for _, o in opts2 do
		local c2 = o and { [2] = o.Id } or {}
		table.insert(out, { Level = 2, Choices = c2, Label = o and o.Id or "-" })
		table.insert(out, { Level = 3, Choices = c2, Label = o and o.Id or "-" })
	end
	return out
end

function BalanceLint.Run(): { string }
	local issues = {}
	local function bad(id, v, msg)
		table.insert(issues, ("%s L%d%s: %s"):format(id, v.Level, v.Label and ("/" .. v.Label) or "", msg))
	end
	for _, def in PowerRegistry.All() do
		if type(def.Weakness) ~= "string" or #def.Weakness < 10 then
			table.insert(issues, def.Id .. ": falta Weakness (regra 1)")
		end
		if not (def.Levels and def.Levels[2] and def.Levels[3]) then
			table.insert(issues, def.Id .. ": faltam níveis 2/3")
		end
		if not (def.Choices and def.Choices[2] and #def.Choices[2] >= 2) then
			table.insert(issues, def.Id .. ": nível 2 precisa de >= 2 escolhas")
		end
		for _, v in variants(def) do
			local s, f = PowerStats.Resolve(def, v.Level, v.Choices)
			local dur = s.Duration or 0
			if (s.EnergyCost or 0) > Balance.Energy.Max then bad(def.Id, v, "custo de energia > máximo") end
			if (s.Cooldown or 0) <= 0 then bad(def.Id, v, "Cooldown inválido") end
			if (s.Damage or 0) > Balance.Damage.MaxSingleHit then bad(def.Id, v, "dano acima do teto por golpe") end
			if def.Category == "Control" then
				if (s.ControlDuration or 0) > Balance.Control.MaxDuration then bad(def.Id, v, "controle acima do teto") end
				if s.Cooldown < (s.ControlDuration or 0) * 3 then bad(def.Id, v, "controle com recarga curta demais (regra 3)") end
			elseif def.Category == "Defense" then
				if s.Cooldown < dur * Balance.Defense.MinCooldownToDuration then bad(def.Id, v, "defesa com uptime alto demais (regra 5)") end
			elseif def.Category == "Mobility" then
				if (s.Range or 0) > Balance.Mobility.MaxDistancePerWindow then bad(def.Id, v, "mobilidade acima do orçamento (regra 4)") end
			elseif def.Category == "Attack" then
				if (s.Damage or 0) >= 30 and (s.CastTime or 0) < 0.5 and s.Cooldown < 10 then
					bad(def.Id, v, "dano alto sem limitação (regra 2)")
				end
			end
			if def.Category ~= "Defense" and s.Interruptible == false then
				bad(def.Id, v, "poder ofensivo/mobilidade não interrompível")
			end
		end
	end
	for _, msg in BalanceLint.RunCards() do table.insert(issues, msg) end
	return issues
end

-- Regras das cartas: tetos coerentes, nenhuma carta sozinha passa de 50% do teto, raridades crescentes.
function BalanceLint.RunCards(): { string }
	local Cards = require(RS.Shared.Config.Cards)
	local issues = {}
	if Cards.Caps.Resist > Balance.Damage.MaxResistance + 1e-9 then
		table.insert(issues, "Cartas: teto de Resistência maior que Balance.Damage.MaxResistance")
	end
	for id, def in Cards.Cards do
		local cap = Cards.Caps[def.Stat]
		if not cap then
			table.insert(issues, "Cartas: " .. id .. " usa atributo sem teto: " .. tostring(def.Stat))
		else
			local prev = 0
			for _, r in Cards.RarityOrder do
				local v = def.Values[r]
				if not v then
					table.insert(issues, ("Cartas: %s sem valor para %s"):format(id, r))
				else
					if v <= prev then table.insert(issues, ("Cartas: %s valores não crescem em %s"):format(id, r)) end
					if v > cap * 0.5 + 1e-9 then table.insert(issues, ("Cartas: %s %s passa de 50%% do teto"):format(id, r)) end
					prev = v
				end
			end
		end
	end
	return issues
end

-- Tabela comparativa (retorna string para imprimir).
function BalanceLint.Report(): string
	local lines = { "Id | Cat | Lv | Dano | Recarga | DPS | Energia | Dur | Uptime% | Alcance/Raio" }
	for _, def in PowerRegistry.All() do
		for lvl = 1, 3 do
			local s = PowerStats.Resolve(def, lvl, { [2] = def.Choices and def.Choices[2] and def.Choices[2][1].Id })
			local dmg = s.Damage or 0
			local cd = s.Cooldown
			local dur = s.Duration or s.ControlDuration or 0
			table.insert(lines, ("%s | %s | %d | %.0f | %.1f | %.1f | %d | %.1f | %.0f | %s"):format(
				def.Id, def.Category, lvl, dmg, cd, dmg / cd, s.EnergyCost or 0, dur, (dur / cd) * 100,
				tostring(s.Range or s.AreaRadius or "-")))
		end
	end
	return table.concat(lines, "\n")
end

return BalanceLint
