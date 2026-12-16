-- Simulador de balanceamento (1 contra 1, alvo parado, TODO golpe acerta e ninguém bloqueia = teto teórico).
-- Simula o combo leve (Config/Melee) + os poderes atuais (Projétil de Fogo, Punho Elétrico, Singularidade) com energia,
-- recarga e tempo de conjuração, em todos os níveis e escolhas de evolução, e compara com Balance.Targets.
--   local r = require(game.ServerScriptService.Server.Tests.BalanceSim).Run(); print(r.Report); print(table.concat(r.Issues, "\n"))
-- O raio em cadeia do Punho Elétrico só acerta OUTRO inimigo (perto do alvo): aparece à parte, em "raio em outros".
local RS = game:GetService("ReplicatedStorage")
local Balance = require(RS.Shared.Config.Balance)
local Melee = require(RS.Shared.Config.Melee)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local PowerStats = require(RS.Shared.Utilities.PowerStats)

local BalanceSim = {}

local HORIZON, DT = 30, 0.05
local ORDER = { "Singularity", "Fireball", "ElectricFist" } -- prioridade de uso quando mais de um está pronto

local function resolve(id: string, level: number, choiceId: string?)
	local def = PowerRegistry.Get(id)
	if not def then return nil end
	local stats, flags = PowerStats.Resolve(def, level, choiceId and { [2] = choiceId } or {})
	return { Id = id, Stats = stats, Flags = flags }
end

-- build: { [id] = poder resolvido }. Retorna métricas de um combate de HORIZON segundos.
local function simulate(build)
	local energy = Balance.Energy.Max
	local busyUntil = 0           -- ocupado (conjurando ou no meio de um golpe)
	local energyBlockedUntil = 0
	local ready = {}
	local damage, burst5, chainOther = 0, 0, 0
	local killAt = {}             -- [vida] = instante em que o dano acumulado passou dessa vida
	local events = {}             -- { At, Amount }
	local comboStep = 1
	local fist = nil              -- { Until, Bonus, Chain, ChainEvery, Fraction, Charges, NextDash }

	local function deal(at: number, amount: number)
		table.insert(events, { At = at, Amount = amount })
	end

	local t = 0
	while t < HORIZON do
		if t >= energyBlockedUntil then energy = math.min(Balance.Energy.Max, energy + Balance.Energy.RegenPerSecond * DT) end
		if fist and t >= fist.Until then fist = nil end

		if t >= busyUntil then
			local cast = nil
			for _, id in ORDER do
				local p = build[id]
				if p and t >= (ready[id] or 0) and energy >= (p.Stats.EnergyCost or 0) and not (id == "ElectricFist" and fist) then
					cast = p
					break
				end
			end
			if cast then
				local s = cast.Stats
				energy -= s.EnergyCost or 0
				energyBlockedUntil = t + Balance.Energy.RegenDelayAfterCast
				ready[cast.Id] = t + s.Cooldown
				local at = t + (s.CastTime or 0)
				busyUntil = at
				if cast.Id == "Fireball" then
					deal(at, s.Damage)
				elseif cast.Id == "Singularity" then
					local ticks = math.floor(s.Duration / s.TickEvery + 1e-6)
					for i = 1, ticks do deal(at + i * s.TickEvery, s.TickDamage) end
					deal(at + s.Duration, s.Damage)
				elseif cast.Id == "ElectricFist" then
					fist = {
						Until = at + s.Duration, Bonus = s.Damage, Chain = s.ChainDamage, ChainEvery = cast.Flags.ChainEvery == true,
						Fraction = s.ChainEveryFraction or 1, Charges = math.max(1, math.floor(s.DashCharges + 0.01)), NextDash = at,
						DashDamage = s.DashDamage,
					}
				end
			elseif fist and fist.Charges > 0 and t >= fist.NextDash then
				-- descarga no dash (atravessa o alvo)
				fist.Charges -= 1
				fist.NextDash = t + Melee.Dash.Cooldown
				deal(t + Melee.Dash.Duration, fist.DashDamage)
				busyUntil = t + Melee.Dash.Duration
			else
				local hit = Melee.Hits[comboStep]
				local at = t + hit.HitTime
				deal(at, hit.Damage)
				local final = comboStep == #Melee.Hits
				if fist and at < fist.Until then
					deal(at, fist.Bonus)
					if final then chainOther += fist.Chain
					elseif fist.ChainEvery then chainOther += fist.Chain * fist.Fraction end
				end
				busyUntil = t + hit.Recovery + (final and Melee.EndLag or 0)
				comboStep = final and 1 or comboStep + 1
			end
		end
		t += DT
	end

	table.sort(events, function(a, b) return a.At < b.At end)
	local acc = 0
	for _, ev in events do
		if ev.At <= HORIZON then
			acc += ev.Amount
			if ev.At <= 5 then burst5 += ev.Amount end
			for _, hp in { 100, 120 } do
				if not killAt[hp] and acc >= hp then killAt[hp] = ev.At end
			end
		end
	end
	damage = acc
	return {
		Damage = damage, DPS = damage / HORIZON, Burst5 = burst5, ChainOther = chainOther,
		TTK100 = killAt[100] or math.huge, TTK120 = killAt[120] or math.huge,
	}
end

-- Todas as variantes de um poder num nível (uma por escolha de nível 2).
local function variants(id: string, level: number)
	local def = PowerRegistry.Get(id)
	if not def then return {} end
	if level < 2 or not (def.Choices and def.Choices[2]) then return { { P = resolve(id, level, nil), Label = "" } } end
	local out = {}
	for _, c in def.Choices[2] do table.insert(out, { P = resolve(id, level, c.Id), Label = c.Id }) end
	return out
end

-- Avalia um conjunto de poderes num nível: devolve a pior variante (maior dano em 5 s / menor TTK) entre as escolhas.
local function evaluate(ids: { string }, level: number)
	local lists = {}
	for _, id in ids do table.insert(lists, variants(id, level)) end
	local worst, worstLabel = nil, ""
	local function rec(i: number, build, labels)
		if i > #lists then
			local m = simulate(build)
			if not worst or m.Burst5 > worst.Burst5 or (m.Burst5 == worst.Burst5 and m.TTK100 < worst.TTK100) then
				worst, worstLabel = m, table.concat(labels, ",")
			end
			return
		end
		for _, v in lists[i] do
			build[ids[i]] = v.P
			if v.Label ~= "" then table.insert(labels, ids[i] .. "/" .. v.Label) end
			rec(i + 1, build, labels)
			if v.Label ~= "" then table.remove(labels) end
			build[ids[i]] = nil
		end
	end
	rec(1, {}, {})
	return worst, worstLabel
end

local BUILDS = {
	{ Name = "Só soco", Ids = {} },
	{ Name = "Soco + Fogo", Ids = { "Fireball" } },
	{ Name = "Soco + Punho", Ids = { "ElectricFist" } },
	{ Name = "Soco + Singularidade", Ids = { "Singularity" } },
	{ Name = "Os 3 poderes", Ids = { "Fireball", "ElectricFist", "Singularity" } },
}

local function fmtTTK(x: number): string
	return x == math.huge and ">30" or ("%.1f"):format(x)
end

function BalanceSim.Run()
	local issues, lines = {}, {}
	local targets = Balance.Targets
	table.insert(lines, "Teto teórico 1x1 em 30 s (tudo acerta, sem bloqueio). TTK = segundos para tirar 100 / 120 de vida.")
	for _, level in { 1, 2, 3 } do
		table.insert(lines, ("== Nível %d dos poderes =="):format(level))
		for _, b in BUILDS do
			local m, label = evaluate(b.Ids, level)
			if m then
				table.insert(lines, ("  %-22s dano30 %4.0f | DPS %4.1f | 5s %4.0f | TTK %5s / %5s | raio em outros %3.0f%s"):format(
					b.Name, m.Damage, m.DPS, m.Burst5, fmtTTK(m.TTK100), fmtTTK(m.TTK120), m.ChainOther,
					label ~= "" and ("  (pior: " .. label .. ")") or ""))
				if m.Burst5 > targets.MaxBurst5 then
					table.insert(issues, ("N%d %s: dano em 5 s %.0f > meta %d"):format(level, b.Name, m.Burst5, targets.MaxBurst5))
				end
				if m.TTK100 < targets.MinTimeToKill then
					table.insert(issues, ("N%d %s: mata 100 de vida em %.1f s < meta %.1f s"):format(level, b.Name, m.TTK100, targets.MinTimeToKill))
				end
			end
		end
	end
	return { Issues = issues, Report = table.concat(lines, "\n") }
end

BalanceSim.Simulate = simulate
BalanceSim.Resolve = resolve

return BalanceSim
