-- Simulador de balanceamento: avalia TODAS as combinações de 3 poderes (e todas as escolhas de evolução) em 30 s
-- contra um alvo único, com energia, recarga, tempo de conjuração, DR de controle e fadiga de defesa.
-- Compara com Balance.Targets e lista as combinações fora da meta.
--   local r = require(...BalanceSim).Run(); print(r.Report); print(table.concat(r.Issues, "\n"))
local RS = game:GetService("ReplicatedStorage")
local Balance = require(RS.Shared.Config.Balance)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local PowerStats = require(RS.Shared.Utilities.PowerStats)

local BalanceSim = {}

local HORIZON, DT = 30, 0.1
local HIT_PROJECTILE, HIT_AREA_AIM, HIT_AREA_SELF, HIT_OTHER = 0.75, 0.7, 0.9, 0.9

local function resolved(def, level, choiceIndex)
	local choices = {}
	if level >= 2 and def.Choices and def.Choices[2] then
		choices[2] = def.Choices[2][choiceIndex].Id
	end
	local stats, flags = PowerStats.Resolve(def, level, choices)
	return { Def = def, Stats = stats, Flags = flags }
end

local function hitFactor(p)
	local a, s = p.Def.Archetype, p.Stats
	if a == "Projectile" then return HIT_PROJECTILE end
	if a == "AreaBurst" then return s.CenteredOn == "Aim" and HIT_AREA_AIM or HIT_AREA_SELF end
	return HIT_OTHER
end

-- Simula uma build (lista de 3 poderes resolvidos). Retorna métricas.
local function simulate(build)
	local energy, maxEnergy = Balance.Energy.Max, Balance.Energy.Max
	local regen, delay = Balance.Energy.RegenPerSecond, Balance.Energy.RegenDelayAfterCast
	local blockedUntil, castingUntil = 0, 0
	local ready = {}
	for i = 1, #build do ready[i] = 0 end

	local damage, burst5, controlSec, defenseSec, absorb = 0, 0, 0, 0, 0
	local defenseLockedUntil = 0
	local drCount, drEnd, immuneUntil = 0, 0, 0
	local mobilityDist, lastMobility = 0, {}

	local pending = {}
	local t = 0
	while t < HORIZON do
		if t >= blockedUntil then energy = math.min(maxEnergy, energy + regen * DT) end

		-- efeitos que terminam a conjuração agora
		for i = #pending, 1, -1 do
			local e = pending[i]
			if t >= e.At then
				local s, d = e.P.Stats, e.P.Def
				local h = hitFactor(e.P)
				if (s.Damage or 0) > 0 then
					local dealt = s.Damage * h
					damage += dealt
					if e.At <= 5 then burst5 += dealt end
				end
				if s.ControlKind == "Root" or s.ControlKind == "Stun" then
					if t >= immuneUntil then
						if t > drEnd then drCount = 0 end
						drCount += 1
						drEnd = t + Balance.Control.DRWindow
						local mult = Balance.Control.DiminishingReturns[math.min(drCount, #Balance.Control.DiminishingReturns)]
						local applied = math.min((s.ControlDuration or 0) * mult, Balance.Control.MaxDuration)
						controlSec += applied * h
						immuneUntil = t + applied + Balance.Control.ImmunityAfter
					end
				end
				if d.Category == "Defense" then
					defenseSec += s.Duration or 0
					absorb += s.Absorb or 0
				end
				table.remove(pending, i)
			end
		end

		if t >= castingUntil then
			-- prioridade: ataque (dano/energia), controle, defesa; mobilidade só se causar dano
			local best, bestScore
			for i, p in build do
				local s, cat = p.Stats, p.Def.Category
				if t >= ready[i] and energy >= (s.EnergyCost or 0) and not (cat == "Defense" and t < defenseLockedUntil) then
					local score
					if cat == "Attack" then score = 1000 + (s.Damage or 0) / math.max(1, s.EnergyCost)
					elseif cat == "Control" then score = 500
					elseif cat == "Defense" then score = 200
					elseif (s.Damage or 0) > 0 then score = 300
					end
					if score and (not bestScore or score > bestScore) then best, bestScore = i, score end
				end
			end
			if best then
				local p = build[best]
				local s = p.Stats
				energy -= s.EnergyCost or 0
				blockedUntil = t + delay
				ready[best] = t + (s.Cooldown or 0)
				if p.Def.Category == "Defense" then defenseLockedUntil = t + (s.Duration or 0) + math.max(Balance.Defense.FatigueSeconds, (s.Duration or 0) * Balance.Defense.FatigueFactor) end
				castingUntil = t + (s.CastTime or 0)
				table.insert(pending, { P = p, At = t + (s.CastTime or 0) })
			end
		end
		t += DT
	end

	-- mobilidade: casts possíveis limitados pelo orçamento de distância por janela
	for _, p in build do
		if p.Def.Category == "Mobility" then
			local casts = math.floor(HORIZON / p.Stats.Cooldown) + 1
			local perWindow = math.floor(Balance.Mobility.MaxDistancePerWindow / math.max(1, p.Stats.Range))
			mobilityDist += math.min(casts, math.max(1, perWindow) * math.ceil(HORIZON / Balance.Mobility.WindowSeconds)) * p.Stats.Range
		end
	end

	return {
		Damage = damage, DPS = damage / HORIZON, Burst5 = burst5, AbsorbPerSecond = absorb / HORIZON,
		ControlUptime = controlSec / HORIZON, DefenseUptime = defenseSec / HORIZON, Absorb = absorb, Mobility = mobilityDist,
	}
end

local function combos(list)
	local out = {}
	for i = 1, #list do
		for j = i + 1, #list do
			for k = j + 1, #list do
				table.insert(out, { list[i], list[j], list[k] })
			end
		end
	end
	return out
end

local function median(values)
	table.sort(values)
	return values[math.ceil(#values / 2)]
end

-- profile: "Base" (nível 1) | "Max" (nível 3, pior caso entre as escolhas)
function BalanceSim.EvaluateProfile(profile: string)
	local defs = PowerRegistry.All()
	local rows = {}
	for _, trio in combos(defs) do
		local worst = { Damage = 0, DPS = 0, Burst5 = 0, ControlUptime = 0, DefenseUptime = 0, Absorb = 0, Mobility = 0, AbsorbPerSecond = 0 }
		local choiceCombos = 1
		if profile == "Max" then
			-- todas as escolhas de nível 2 dos 3 poderes
			for ci = 1, 3 do
				for cj = 1, 3 do
					for ck = 1, 3 do
						local build = { resolved(trio[1], 3, ci), resolved(trio[2], 3, cj), resolved(trio[3], 3, ck) }
						local m = simulate(build)
						for k, v in m do if v > worst[k] then worst[k] = v end end
					end
				end
			end
		else
			local m = simulate({ resolved(trio[1], 1, 1), resolved(trio[2], 1, 1), resolved(trio[3], 1, 1) })
			worst = m
		end
		worst.Names = trio[1].Id .. "+" .. trio[2].Id .. "+" .. trio[3].Id
		table.insert(rows, worst)
	end
	return rows
end

function BalanceSim.Run()
	local issues, lines = {}, {}
	local targets = Balance.Targets
	for _, profile in { "Base", "Max" } do
		local rows = BalanceSim.EvaluateProfile(profile)
		local dmgs = {}
		for _, r in rows do table.insert(dmgs, r.Damage) end
		local med = median(table.clone(dmgs))
		table.sort(rows, function(a, b) return a.Damage > b.Damage end)
		local best = rows[1]
		local p90 = rows[math.max(2, math.ceil(#rows * 0.1))].Damage
		table.insert(lines, ("== Perfil %s: %d combinações; dano em 30s: mediana %.0f, p90 %.0f, melhor %.0f (%s) razão/p90 %.2f"):format(profile, #rows, med, p90, best.Damage, best.Names, best.Damage / p90))
		for i = 1, 3 do
			local r = rows[i]
			table.insert(lines, ("  top%d dano %.0f DPS %.1f burst5 %.0f | %s"):format(i, r.Damage, r.DPS, r.Burst5, r.Names))
		end

		local maxCtrl, maxDef, minTTK = rows[1], rows[1], math.huge
		local ctrlRow, defRow, ttkRow = rows[1], rows[1], rows[1]
		for _, r in rows do
			if r.ControlUptime > ctrlRow.ControlUptime then ctrlRow = r end
			if r.DefenseUptime > defRow.DefenseUptime then defRow = r end
			local ttk = r.DPS > 0 and 100 / r.DPS or math.huge
			if ttk < minTTK then minTTK, ttkRow = ttk, r end
		end
		table.insert(lines, ("  maior controle %.0f%% (%s); maior defesa %.0f%% (%s); menor TTK sustentado %.1fs (%s)"):format(
			ctrlRow.ControlUptime * 100, ctrlRow.Names, defRow.DefenseUptime * 100, defRow.Names, minTTK, ttkRow.Names))

		if best.Damage / p90 > targets.MaxDamageRatio then
			table.insert(issues, ("%s: combinação dominante em dano: %s (%.2fx o p90, meta %.2f)"):format(profile, best.Names, best.Damage / p90, targets.MaxDamageRatio))
		end
		local maxAbs, maxBurst = rows[1], rows[1]
		for _, r in rows do
			if r.AbsorbPerSecond > maxAbs.AbsorbPerSecond then maxAbs = r end
			if r.Burst5 > maxBurst.Burst5 then maxBurst = r end
		end
		table.insert(lines, ("  maior absorção %.1f/s (%s); maior burst em 5s %.0f (%s)"):format(maxAbs.AbsorbPerSecond, maxAbs.Names, maxBurst.Burst5, maxBurst.Names))
		if maxAbs.AbsorbPerSecond > targets.MaxAbsorbPerSecond then
			table.insert(issues, ("%s: absorção excessiva: %s (%.1f/s > %d/s)"):format(profile, maxAbs.Names, maxAbs.AbsorbPerSecond, targets.MaxAbsorbPerSecond))
		end
		if maxBurst.Burst5 > targets.MaxBurst5 then
			table.insert(issues, ("%s: burst excessivo: %s (%.0f > %d em 5s)"):format(profile, maxBurst.Names, maxBurst.Burst5, targets.MaxBurst5))
		end
		if ctrlRow.ControlUptime > targets.MaxControlUptime then
			table.insert(issues, ("%s: controle excessivo: %s (%.0f%% > %.0f%%)"):format(profile, ctrlRow.Names, ctrlRow.ControlUptime * 100, targets.MaxControlUptime * 100))
		end
		if defRow.DefenseUptime > targets.MaxDefenseUptime then
			table.insert(issues, ("%s: defesa excessiva: %s (%.0f%% > %.0f%%)"):format(profile, defRow.Names, defRow.DefenseUptime * 100, targets.MaxDefenseUptime * 100))
		end
		if minTTK < targets.MinTimeToKill then
			table.insert(issues, ("%s: dano sustentado alto demais: %s (TTK %.1fs < %.1fs)"):format(profile, ttkRow.Names, minTTK, targets.MinTimeToKill))
		end
	end
	return { Issues = issues, Report = table.concat(lines, "\n") }
end

return BalanceSim
