-- Log de partida: registra TUDO o que acontece (dano, golpes, poderes, coletas, evoluções, zona, abates, decisões dos bots) e
-- gera, no fim, um relatório para análise e balanceamento — inclusive a comparação jogador x bot.
--
-- Como funciona
--   * Os serviços de jogo chamam MatchLog.* (CombatService, MeleeService, PowerService, LootService, EvolutionService, DropService,
--     ZoneService, MatchService, BotBrain). Todas as chamadas são seguras: erro no log nunca derruba o jogo e, fora de uma partida
--     (testes, lobby, bonecos de treino), nada é gravado.
--   * Durante a partida guarda (a) estatísticas por participante, somadas na hora, e (b) a lista cronológica de eventos
--     (limitada por Config.MaxEvents).
--   * No fim: MatchLog.End monta o relatório (tabelas + texto), imprime e guarda os últimos Config.KeepReports.
--   * No Studio (ou Config.StoreInstances = true) o relatório e os eventos (NDJSON) vão para ServerStorage/MatchLogs, onde dá para
--     ler/copiar; Workspace.DevLogVerbose = true imprime cada evento na hora.
--
-- Tempo `t` dos eventos = segundos desde o início da queda. `Kind` de cada participante: "Player" ou "Bot" (só aqui no servidor).
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(RS.Shared.Config.MatchLog)
local Clock = require(RS.Shared.Utilities.Clock)

local MatchLog = {}

local active = false
local counter = 0
local matchId = ""
local t0 = 0
local tIn: number? = nil -- início do estado InMatch (relativo a t0)
local events: { any } = {}
local droppedEvents = 0
local stats: { [any]: any } = {}
local order: { any } = {}
local meta: { [string]: any } = {}
local zoneLog: { any } = {}
local reports: { any } = {}
local warned: { [string]: boolean } = {}

local ENV_CAUSES = { Zone = true, Fall = true, Meteor = true, Env = true }
local MELEE_CAUSES = { MeleeLight = "Light", MeleeHeavy = "Heavy", MeleeBlocked = "Blocked" }
local KINDS = { "Player", "Bot" }
local FIGHT_GAP = 10 -- s sem levar dano que separam duas lutas (tempo de luta no relatório)

local function rel(): number
	return Clock.Now() - t0
end

local function r1(x: number): number
	return math.floor(x * 10 + 0.5) / 10
end

local function r2(x: number): number
	return math.floor(x * 100 + 0.5) / 100
end

local function kindOf(e): string
	return e.IsBot and "Bot" or "Player"
end

local function verbose(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute("DevLogVerbose") == true
end

local function storeEnabled(): boolean
	if Config.StoreInstances ~= nil then return Config.StoreInstances end
	return RunService:IsStudio()
end

local function push(kind: string, data: { [string]: any })
	data.t = r2(rel())
	data.k = kind
	if #events < Config.MaxEvents then
		events[#events + 1] = data
	else
		droppedEvents += 1
	end
	if verbose() then print("[MatchLog] " .. HttpService:JSONEncode(data)) end
end

local function bump(map: { [string]: any }, key: string, field: string, v: number)
	local row = map[key]
	if not row then
		row = { Dmg = 0, Hits = 0, Max = 0 }
		map[key] = row
	end
	if field == "Dmg" then
		row.Dmg += v
		row.Hits += 1
		if v > row.Max then row.Max = v end
	end
end

local function newStats(e, name: string)
	local info = e.BotInfo
	return {
		Entity = e, Name = name, Kind = kindOf(e), Tier = info and info.Tier or nil, Personality = info and info.Personality or nil,
		Dealt = 0, Taken = 0, Healed = 0, Absorbed = 0,
		DealtBy = {}, TakenBy = {}, KillsBy = {},
		DealtToKind = { Player = 0, Bot = 0 }, TakenFromKind = { Player = 0, Bot = 0, Env = 0 },
		Kills = 0, Deaths = 0,
		Casts = {}, CastHits = {}, CastCancels = 0, LastCast = {}, Rejected = {},
		Swings = { Light = 0, Heavy = 0 }, SwingHits = { Light = 0, Heavy = 0 }, BlockedHits = 0, GuardBreaks = 0,
		BlocksRaised = 0, Dashes = 0,
		Loot = {}, Orbs = {}, Evolutions = 0,
		GoalTime = {}, Goal = nil, GoalSince = nil,
	}
end

local function safe(name: string, fn: (...any) -> ())
	return function(...)
		if not active then return end
		local ok, err = pcall(fn, ...)
		if not ok and not warned[name] then
			warned[name] = true
			warn(("[MatchLog] erro em %s: %s"):format(name, tostring(err)))
		end
	end
end

-- Ciclo da partida --------------------------------------------------------------------------------------------------------------

-- roster: { { Entity, Name } } ; info: { Mode, TeamSize }
function MatchLog.Begin(roster: { any }, info: { [string]: any }?)
	if not Config.Enabled then return end
	local ok, err = pcall(function()
		active = true
		counter += 1
		matchId = ("%s-%03d"):format(os.date("!%Y%m%d-%H%M%S"), counter)
		t0 = Clock.Now()
		tIn = nil
		events, stats, order, zoneLog, droppedEvents = {}, {}, {}, {}, 0
		local players, bots = 0, 0
		local list = {}
		for _, r in roster do
			local s = newStats(r.Entity, r.Name)
			stats[r.Entity] = s
			table.insert(order, s)
			if s.Kind == "Bot" then bots += 1 else players += 1 end
			table.insert(list, { n = s.Name, kind = s.Kind, tier = s.Tier, pers = s.Personality })
		end
		meta = {
			Id = matchId, Mode = info and info.Mode, TeamSize = info and info.TeamSize, Studio = RunService:IsStudio(),
			Players = players, Bots = bots, PlaceVersion = game.PlaceVersion,
		}
		push("MatchBegin", { mode = meta.Mode, players = players, bots = bots, roster = list })
	end)
	if not ok then
		active = false
		warn("[MatchLog] erro ao iniciar: " .. tostring(err))
	end
end

MatchLog.Phase = safe("Phase", function(name: string)
	if name == "InMatch" then tIn = rel() end
	push("Phase", { name = name })
end)

-- Participantes ----------------------------------------------------------------------------------------------------------------

MatchLog.Landed = safe("Landed", function(e)
	local s = stats[e]
	if not s or s.LandedAt then return end
	s.LandedAt = r2(rel())
	push("Landed", { n = s.Name, kind = s.Kind, pos = { math.floor(e.Root.Position.X), math.floor(e.Root.Position.Z) } })
end)

-- target/source: entidades; dealt = vida realmente tirada; info = o mesmo `info` do ApplyDamage; d = { Raw, Absorbed, Resisted }
MatchLog.Damage = safe("Damage", function(target, source, dealt: number, info, d)
	local ts = stats[target]
	if not ts then return end
	local ss = source and stats[source] or nil
	if source and not ss then return end -- origem de fora da partida (boneco de treino)
	local cause = (info and info.PowerId) or (source and ("Melee" .. ((info and info.Tag) or ""))) or "Env"
	-- luta: começa no primeiro dano depois de FIGHT_GAP s sem levar dano (para medir quanto tempo cada luta dura)
	local nowRel = rel()
	if not ts.LastHitT or nowRel - ts.LastHitT > FIGHT_GAP then ts.FightStart = nowRel end
	ts.LastHitT = nowRel
	ts.Taken += dealt
	ts.LastCause = cause
	bump(ts.TakenBy, cause, "Dmg", dealt)
	ts.Absorbed += (d and d.Absorbed) or 0
	local dist = nil
	if ss then
		ss.Dealt += dealt
		bump(ss.DealtBy, cause, "Dmg", dealt)
		ss.DealtToKind[ts.Kind] += dealt
		ts.TakenFromKind[ss.Kind] += dealt
		dist = (source.Root.Position - target.Root.Position).Magnitude
		-- acerto de poder (aprox.): o primeiro dano depois de cada lançamento, em até 8 s
		local lc = ss.LastCast[cause]
		if lc and not lc.Hit and rel() - lc.T <= 8 then
			lc.Hit = true
			ss.CastHits[cause] = (ss.CastHits[cause] or 0) + 1
		end
	else
		ts.TakenFromKind.Env += dealt
	end
	push("Damage", {
		a = ss and ss.Name or nil, ak = ss and ss.Kind or "Env", v = ts.Name, vk = ts.Kind,
		amt = r2(dealt), raw = d and r2(d.Raw) or nil, c = cause, hp = r1(target.Humanoid.Health),
		dist = dist and r1(dist) or nil,
	})
end)

MatchLog.Heal = safe("Heal", function(e, amount: number)
	local s = stats[e]
	if not s or amount <= 0 then return end
	s.Healed += amount
end)

MatchLog.Kill = safe("Kill", function(victim, killer, powerId: string?)
	local vs = stats[victim]
	if not vs or vs.DeathAt then return end
	vs.Deaths += 1
	vs.DeathAt = r2(rel())
	local ks = killer and stats[killer] or nil
	local cause = powerId or vs.LastCause or "Env"
	if ks then
		ks.Kills += 1
		ks.KillsBy[cause] = (ks.KillsBy[cause] or 0) + 1
	end
	vs.KilledBy = ks and ks.Name or nil
	vs.KilledByKind = ks and ks.Kind or "Env"
	vs.DeathCause = cause
	local fight = vs.FightStart and r1(rel() - vs.FightStart) or nil
	local killerHp = (killer and killer.Humanoid) and r1(math.max(killer.Humanoid.Health, 0)) or nil
	vs.FightSeconds, vs.KillerHp = fight, killerHp
	push("Kill", { v = vs.Name, vk = vs.Kind, a = ks and ks.Name or nil, ak = ks and ks.Kind or "Env", c = cause, fs = fight, khp = killerHp })
end)

-- Poderes ------------------------------------------------------------------------------------------------------------------------

MatchLog.Cast = safe("Cast", function(e, powerId: string, slot: number, level: number?, cost: number?)
	local s = stats[e]
	if not s then return end
	s.Casts[powerId] = (s.Casts[powerId] or 0) + 1
	s.LastCast[powerId] = { T = rel(), Hit = false }
	push("Cast", { n = s.Name, kind = s.Kind, p = powerId, slot = slot, lv = level, cost = cost })
end)

MatchLog.CastCancelled = safe("CastCancelled", function(e, powerId: string)
	local s = stats[e]
	if not s then return end
	s.CastCancels += 1
	push("CastCancelled", { n = s.Name, p = powerId })
end)

-- Tentativas recusadas só viram contador (bots tentam com frequência).
MatchLog.CastRejected = safe("CastRejected", function(e, reason: string)
	local s = stats[e]
	if not s then return end
	s.Rejected[reason] = (s.Rejected[reason] or 0) + 1
end)

-- Corpo a corpo ------------------------------------------------------------------------------------------------------------------

MatchLog.Swing = safe("Swing", function(e, heavy: boolean, index: number)
	local s = stats[e]
	if not s then return end
	local k = heavy and "Heavy" or "Light"
	s.Swings[k] += 1
	push("Swing", { n = s.Name, kind = s.Kind, type = k, i = index })
end)

MatchLog.SwingResolved = safe("SwingResolved", function(e, heavy: boolean, index: number, hits: number, blocked: number, broke: number)
	local s = stats[e]
	if not s then return end
	local k = heavy and "Heavy" or "Light"
	if hits > 0 then s.SwingHits[k] += 1 end
	s.BlockedHits += blocked
	s.GuardBreaks += broke
	if hits > 0 or blocked > 0 then
		push("SwingResolved", { n = s.Name, type = k, i = index, hit = hits, blocked = blocked, broke = broke })
	end
end)

MatchLog.Block = safe("Block", function(e, on: boolean)
	local s = stats[e]
	if not s or not on then return end
	s.BlocksRaised += 1
end)

MatchLog.Dash = safe("Dash", function(e)
	local s = stats[e]
	if not s then return end
	s.Dashes += 1
	push("Dash", { n = s.Name, kind = s.Kind })
end)

-- Itens, evolução, zona, bots -----------------------------------------------------------------------------------------------------

MatchLog.Loot = safe("Loot", function(e, kind: string, powerId: string?)
	local s = stats[e]
	if not s then return end
	s.Loot[kind] = (s.Loot[kind] or 0) + 1
	if powerId then s.Orbs[powerId] = (s.Orbs[powerId] or 0) + 1 end
	if not s.FirstLootAt then s.FirstLootAt = r2(rel()) end
	push("Loot", { n = s.Name, kind = s.Kind, item = kind, p = powerId })
end)

MatchLog.Evolution = safe("Evolution", function(e, powerId: string, level: number, choice: string?)
	local s = stats[e]
	if not s then return end
	s.Evolutions += 1
	push("Evolution", { n = s.Name, kind = s.Kind, p = powerId, lv = level, choice = choice })
end)

MatchLog.Zone = safe("Zone", function(info)
	local row = {
		t = r2(rel()), phase = info.Phase, stage = info.Stage, radius = info.Radius and r1(info.Radius) or nil,
		dps = info.Damage,
	}
	table.insert(zoneLog, row)
	push("Zone", { phase = info.Phase, stage = info.Stage, radius = row.radius, dps = info.Damage })
end)

-- Decisão do bot (objetivo atual): acumula o tempo gasto em cada objetivo, por bot.
MatchLog.BotGoal = safe("BotGoal", function(e, goal: string)
	local s = stats[e]
	if not s then return end
	local now = rel()
	if s.Goal and s.GoalSince then s.GoalTime[s.Goal] = (s.GoalTime[s.Goal] or 0) + (now - s.GoalSince) end
	s.Goal, s.GoalSince = goal, now
	if verbose() then push("BotGoal", { n = s.Name, goal = goal }) end
end)

-- Relatório -----------------------------------------------------------------------------------------------------------------------

local function sortedKeys(map: { [string]: any }, by: ((string) -> number)?): { string }
	local keys = {}
	for k in map do table.insert(keys, k) end
	table.sort(keys, function(a, b)
		if by then
			local x, y = by(a), by(b)
			if x ~= y then return x > y end
		end
		return a < b
	end)
	return keys
end

local function newAgg(): { [string]: any }
	return {
		Count = 0, Dealt = 0, Taken = 0, Kills = 0, Deaths = 0, AliveSeconds = 0, Casts = 0, Swings = 0, SwingHits = 0, Orbs = 0,
		Evolutions = 0, Placement = 0, Wins = 0, FirstLootSum = 0, FirstLootN = 0, Healed = 0,
	}
end

local function addToAgg(a, s, survival: number, placement: number)
	a.Count += 1
	a.Dealt += s.Dealt
	a.Taken += s.Taken
	a.Kills += s.Kills
	a.Deaths += s.Deaths
	a.AliveSeconds += survival
	a.Healed += s.Healed
	for _, n in s.Casts do a.Casts += n end
	a.Swings += s.Swings.Light + s.Swings.Heavy
	a.SwingHits += s.SwingHits.Light + s.SwingHits.Heavy
	for _, n in s.Orbs do a.Orbs += n end
	a.Evolutions += s.Evolutions
	a.Placement += placement
	if placement == 1 then a.Wins += 1 end
	if s.FirstLootAt then
		a.FirstLootSum += s.FirstLootAt
		a.FirstLootN += 1
	end
end

local function finishAgg(a)
	local n = math.max(a.Count, 1)
	return {
		Count = a.Count, AvgDealt = r1(a.Dealt / n), AvgTaken = r1(a.Taken / n), AvgKills = r2(a.Kills / n),
		AvgSurvival = r1(a.AliveSeconds / n), DPS = r2(a.Dealt / math.max(a.AliveSeconds, 1)),
		AvgCasts = r1(a.Casts / n), AvgSwings = r1(a.Swings / n),
		MeleeHitRate = a.Swings > 0 and r2(a.SwingHits / a.Swings) or 0,
		AvgOrbs = r2(a.Orbs / n), AvgEvolutions = r2(a.Evolutions / n), AvgPlacement = r1(a.Placement / n),
		AvgFirstLoot = a.FirstLootN > 0 and r1(a.FirstLootSum / a.FirstLootN) or nil, Wins = a.Wins, TotalDealt = r1(a.Dealt),
		Healed = r1(a.Healed),
	}
end

local function buildReport(result, endT: number)
	local placementByName = {}
	local winnerSet = {}
	if result then
		for _, p in result.Players do placementByName[p.Name] = p.Placement end
		for _, n in result.Winners do winnerSet[n] = true end
	end
	local matchStart = tIn or 0
	local groups = { Player = newAgg(), Bot = newAgg() }
	local tiers: { [string]: any } = {}
	local powers: { [string]: any } = {}
	local melee = { Player = {}, Bot = {} }
	for _, k in KINDS do
		melee[k] = {
			Light = { Swings = 0, SwingHits = 0, Hits = 0, Damage = 0 }, Heavy = { Swings = 0, SwingHits = 0, Hits = 0, Damage = 0 },
			Blocked = { Hits = 0, Damage = 0 }, GuardBreaks = 0, Dashes = 0, BlocksRaised = 0,
		}
	end
	local env: { [string]: number } = {}
	local matrix = { PlayerToPlayer = 0, PlayerToBot = 0, BotToPlayer = 0, BotToBot = 0 }
	local entities = {}

	for _, s in order do
		local placement = placementByName[s.Name] or #order
		local deathAt = s.DeathAt or endT
		local survival = math.max(deathAt - matchStart, 0)
		s.Placement = placement
		s.Survival = survival
		addToAgg(groups[s.Kind], s, survival, placement)
		if s.Kind == "Bot" and s.Tier then
			tiers[s.Tier] = tiers[s.Tier] or newAgg()
			addToAgg(tiers[s.Tier], s, survival, placement)
		end
		matrix[s.Kind .. "ToPlayer"] += s.DealtToKind.Player
		matrix[s.Kind .. "ToBot"] += s.DealtToKind.Bot

		local mk = melee[s.Kind]
		mk.Light.Swings += s.Swings.Light
		mk.Heavy.Swings += s.Swings.Heavy
		mk.Light.SwingHits += s.SwingHits.Light
		mk.Heavy.SwingHits += s.SwingHits.Heavy
		mk.GuardBreaks += s.GuardBreaks
		mk.Dashes += s.Dashes
		mk.BlocksRaised += s.BlocksRaised
		for cause, row in s.DealtBy do
			local m = MELEE_CAUSES[cause]
			if m == "Blocked" then
				mk.Blocked.Hits += row.Hits
				mk.Blocked.Damage += row.Dmg
			elseif m then
				mk[m].Hits += row.Hits
				mk[m].Damage += row.Dmg
			elseif not ENV_CAUSES[cause] then
				local p = powers[cause]
				if not p then
					p = {}
					for _, k in KINDS do p[k] = { Casts = 0, CastHits = 0, Hits = 0, Damage = 0, Kills = 0, Max = 0 } end
					powers[cause] = p
				end
				p[s.Kind].Hits += row.Hits
				p[s.Kind].Damage += row.Dmg
				if row.Max > p[s.Kind].Max then p[s.Kind].Max = row.Max end
			end
		end
		for pid, n in s.Casts do
			local p = powers[pid]
			if not p then
				p = {}
				for _, k in KINDS do p[k] = { Casts = 0, CastHits = 0, Hits = 0, Damage = 0, Kills = 0, Max = 0 } end
				powers[pid] = p
			end
			p[s.Kind].Casts += n
			p[s.Kind].CastHits += s.CastHits[pid] or 0
		end
		for cause, n in s.KillsBy do
			if powers[cause] then powers[cause][s.Kind].Kills += n end
		end
		for cause, row in s.TakenBy do
			if ENV_CAUSES[cause] then env[cause] = (env[cause] or 0) + row.Dmg end
		end

		local dealtBy = {}
		for cause, row in s.DealtBy do dealtBy[cause] = { Dmg = r1(row.Dmg), Hits = row.Hits, Max = r1(row.Max) } end
		local takenBy = {}
		for cause, row in s.TakenBy do takenBy[cause] = { Dmg = r1(row.Dmg), Hits = row.Hits } end
		local casts = {}
		for pid, n in s.Casts do casts[pid] = { Casts = n, CastHits = s.CastHits[pid] or 0 } end
		table.insert(entities, {
			Name = s.Name, Kind = s.Kind, Tier = s.Tier, Personality = s.Personality, Placement = placement,
			Winner = winnerSet[s.Name] == true, Kills = s.Kills, Dealt = r1(s.Dealt), Taken = r1(s.Taken),
			Healed = r1(s.Healed), Absorbed = r1(s.Absorbed),
			DPS = r2(s.Dealt / math.max(survival, 1)), Survival = r1(survival), LandedAt = s.LandedAt, FirstLootAt = s.FirstLootAt,
			DeathAt = s.DeathAt, KilledBy = s.KilledBy, KilledByKind = s.KilledByKind, DeathCause = s.DeathCause,
			Casts = casts, CastCancels = s.CastCancels, Rejected = s.Rejected,
			Swings = s.Swings, SwingHits = s.SwingHits, BlockedHits = s.BlockedHits, GuardBreaks = s.GuardBreaks,
			BlocksRaised = s.BlocksRaised, Dashes = s.Dashes, Loot = s.Loot, Orbs = s.Orbs, Evolutions = s.Evolutions,
			DealtBy = dealtBy, TakenBy = takenBy, GoalTime = s.GoalTime,
		})
	end
	table.sort(entities, function(a, b)
		if a.Placement ~= b.Placement then return a.Placement < b.Placement end
		return a.Name < b.Name
	end)

	local groupOut = {}
	for k, a in groups do groupOut[k] = finishAgg(a) end
	local tierOut = {}
	for k, a in tiers do tierOut[k] = finishAgg(a) end

	local timeline = {}
	for _, ev in events do
		if ev.k == "Kill" then
			table.insert(timeline, { t = ev.t, victim = ev.v, victimKind = ev.vk, killer = ev.a, killerKind = ev.ak, cause = ev.c,
				fight = ev.fs, killerHp = ev.khp })
		end
	end

	local winners = {}
	if result then
		for _, n in result.Winners do
			local kind = "Player"
			for _, s in order do if s.Name == n then kind = s.Kind end end
			table.insert(winners, { Name = n, Kind = kind })
		end
	end

	return {
		Match = {
			Id = matchId, Mode = meta.Mode, Studio = meta.Studio, PlaceVersion = meta.PlaceVersion, Players = meta.Players, Bots = meta.Bots,
			DropSeconds = r1(matchStart), InMatchSeconds = r1(math.max(endT - matchStart, 0)), Winners = winners,
			Events = #events, EventsDropped = droppedEvents,
		},
		Groups = groupOut, Tiers = tierOut, Powers = powers, Melee = melee, Matrix = matrix, Environment = env,
		Zone = zoneLog, Kills = timeline, Entities = entities,
	}
end

-- Texto -----------------------------------------------------------------------------------------------------------------------------

-- (conta caracteres, não bytes: "º" e acentos ocupam 2 bytes)
local function pad(v: any, n: number): string
	local s = tostring(v)
	local len = utf8.len(s) or #s
	if len >= n then return s end
	return s .. string.rep(" ", n - len)
end

local function padL(v: any, n: number): string
	local s = tostring(v)
	local len = utf8.len(s) or #s
	if len >= n then return s end
	return string.rep(" ", n - len) .. s
end

local function pct(x: number): string
	return ("%d%%"):format(math.floor(x * 100 + 0.5))
end

function MatchLog.Format(report): string
	local L = {}
	local function add(s: string) table.insert(L, s) end
	local m = report.Match
	add(("======== RELATÓRIO DA PARTIDA %s ========"):format(m.Id))
	local winners = {}
	for _, w in m.Winners do table.insert(winners, ("%s (%s)"):format(w.Name, w.Kind)) end
	add(("Modo %s | %d jogadores + %d bots | queda %.0fs | partida %.0fs | vencedor: %s"):format(
		tostring(m.Mode), m.Players, m.Bots, m.DropSeconds, m.InMatchSeconds, #winners > 0 and table.concat(winners, ", ") or "-"))
	add(("Eventos registrados: %d%s"):format(m.Events, m.EventsDropped > 0 and (" (+%d acima do limite)"):format(m.EventsDropped) or ""))

	add("")
	add("--- JOGADOR x BOT (médias por participante) ---")
	add(pad("", 8) .. padL("N", 4) .. padL("Dano", 8) .. padL("Sofrido", 9) .. padL("Abates", 8) .. padL("Vida(s)", 9) .. padL("DPS", 7)
		.. padL("Poderes", 8) .. padL("Golpes", 7) .. padL("Acerto", 7) .. padL("Orbes", 6) .. padL("1ºLoot", 7) .. padL("Coloc.", 7) .. padL("Vit.", 5))
	for _, k in KINDS do
		local g = m and report.Groups[k]
		if g and g.Count > 0 then
			add(pad(k, 8) .. padL(g.Count, 4) .. padL(g.AvgDealt, 8) .. padL(g.AvgTaken, 9) .. padL(g.AvgKills, 8) .. padL(g.AvgSurvival, 9)
				.. padL(g.DPS, 7) .. padL(g.AvgCasts, 8) .. padL(g.AvgSwings, 7) .. padL(pct(g.MeleeHitRate), 7) .. padL(g.AvgOrbs, 6)
				.. padL(g.AvgFirstLoot or "-", 7) .. padL(g.AvgPlacement, 7) .. padL(g.Wins, 5))
		end
	end
	local tierNames = sortedKeys(report.Tiers)
	if #tierNames > 0 then
		add("  por nível de bot:")
		for _, k in tierNames do
			local g = report.Tiers[k]
			add("  " .. pad(k, 6) .. padL(g.Count, 4) .. padL(g.AvgDealt, 8) .. padL(g.AvgTaken, 9) .. padL(g.AvgKills, 8) .. padL(g.AvgSurvival, 9)
				.. padL(g.DPS, 7) .. padL(g.AvgCasts, 8) .. padL(g.AvgSwings, 7) .. padL(pct(g.MeleeHitRate), 7) .. padL(g.AvgOrbs, 6)
				.. padL(g.AvgFirstLoot or "-", 7) .. padL(g.AvgPlacement, 7) .. padL(g.Wins, 5))
		end
	end

	add("")
	add("--- QUEM CAUSOU DANO EM QUEM ---")
	local mx = report.Matrix
	add(("Jogador -> Jogador %.0f | Jogador -> Bot %.0f | Bot -> Jogador %.0f | Bot -> Bot %.0f"):format(
		mx.PlayerToPlayer, mx.PlayerToBot, mx.BotToPlayer, mx.BotToBot))
	local envParts = {}
	for _, k in sortedKeys(report.Environment) do table.insert(envParts, ("%s %.0f"):format(k, report.Environment[k])) end
	add("Ambiente (zona/queda/meteoro): " .. (#envParts > 0 and table.concat(envParts, " | ") or "nada"))

	add("")
	add("--- PODERES (J = jogadores, B = bots) ---")
	add(pad("Poder", 14) .. pad("", 3) .. padL("Usos", 6) .. padL("Acertou", 9) .. padL("Acertos", 8) .. padL("Dano", 9) .. padL("Dano/uso", 9) .. padL("Máx", 7) .. padL("Abates", 7))
	local powerNames = sortedKeys(report.Powers, function(id)
		local p = report.Powers[id]
		return p.Player.Damage + p.Bot.Damage
	end)
	for _, id in powerNames do
		for _, k in KINDS do
			local p = report.Powers[id][k]
			if p.Casts > 0 or p.Damage > 0 then
				add(pad(id, 14) .. pad(k == "Player" and "J" or "B", 3) .. padL(p.Casts, 6)
					.. padL(p.Casts > 0 and pct(p.CastHits / p.Casts) or "-", 9) .. padL(p.Hits, 8) .. padL(r1(p.Damage), 9)
					.. padL(p.Casts > 0 and r1(p.Damage / p.Casts) or "-", 9) .. padL(r1(p.Max), 7) .. padL(p.Kills, 7))
			end
		end
	end

	add("")
	add("--- CORPO A CORPO ---")
	add(pad("", 8) .. pad("Golpe", 8) .. padL("Usos", 6) .. padL("Acertou", 9) .. padL("Acertos", 8) .. padL("Dano", 9) .. padL("Dano/uso", 9))
	for _, k in KINDS do
		local mk = report.Melee[k]
		for _, t in { "Light", "Heavy" } do
			local row = mk[t]
			if row.Swings > 0 then
				add(pad(k, 8) .. pad(t == "Light" and "leve" or "pesado", 8) .. padL(row.Swings, 6) .. padL(pct(row.SwingHits / row.Swings), 9)
					.. padL(row.Hits, 8) .. padL(r1(row.Damage), 9) .. padL(r1(row.Damage / row.Swings), 9))
			end
		end
		add(("%s: golpes defendidos %d (dano %.0f) | guardas quebradas %d | bloqueios levantados %d | dashes %d"):format(
			pad(k, 8), mk.Blocked.Hits, mk.Blocked.Damage, mk.GuardBreaks, mk.BlocksRaised, mk.Dashes))
	end

	add("")
	add("--- CLASSIFICAÇÃO (maiores danos) ---")
	add(pad("#", 4) .. pad("Nome", 18) .. pad("Tipo", 8) .. pad("Nível", 8) .. padL("Dano", 8) .. padL("Sofrido", 9) .. padL("Abates", 7)
		.. padL("Vida(s)", 8) .. "  Eliminado por")
	local top = table.clone(report.Entities)
	table.sort(top, function(a, b) return a.Dealt > b.Dealt end)
	for i = 1, math.min(Config.TopDamage, #top) do
		local e = top[i]
		local by = e.Winner and "VENCEU" or (e.KilledBy and ("%s [%s] %s"):format(e.KilledBy, e.KilledByKind, e.DeathCause or "") or (e.DeathCause or "-"))
		add(pad("#" .. e.Placement, 4) .. pad(e.Name, 18) .. pad(e.Kind, 8) .. pad(e.Tier or "-", 8) .. padL(e.Dealt, 8) .. padL(e.Taken, 9)
			.. padL(e.Kills, 7) .. padL(e.Survival, 8) .. "  " .. by)
	end

	add("")
	add("--- ABATES (linha do tempo) ---")
	local fightSum, fightN, hpSum, hpN = 0, 0, 0, 0
	for _, k in report.Kills do
		local extra = ""
		if k.fight then extra ..= (" luta %.1fs"):format(k.fight); fightSum += k.fight; fightN += 1 end
		if k.killerHp then extra ..= (" | matador com %.0f de vida"):format(k.killerHp); hpSum += k.killerHp; hpN += 1 end
		add(("%6.1fs  %s [%s] <- %s [%s] (%s)%s"):format(k.t, k.victim, k.victimKind, k.killer or "ambiente", k.killerKind or "Env", k.cause or "?", extra))
	end
	if #report.Kills == 0 then add("(nenhum abate)") end
	if fightN > 0 or hpN > 0 then
		add(("Média: luta %s s | vida de quem matou %s"):format(fightN > 0 and ("%.1f"):format(fightSum / fightN) or "-",
			hpN > 0 and ("%.0f"):format(hpSum / hpN) or "-"))
	end

	if #report.Zone > 0 then
		add("")
		add("--- ZONA ---")
		for _, z in report.Zone do
			add(("%6.1fs  fase %s %s  raio %s  dano %s/s"):format(z.t, tostring(z.phase), tostring(z.stage), tostring(z.radius), tostring(z.dps)))
		end
	end
	add("======== FIM DO RELATÓRIO ========")
	return table.concat(L, "\n")
end

-- Armazenamento / exportação -----------------------------------------------------------------------------------------------------------

local function eventsToNdjson(): { string }
	local chunks, cur, curLen = {}, {}, 0
	for _, ev in events do
		local ok, line = pcall(HttpService.JSONEncode, HttpService, ev)
		if ok then
			if curLen + #line + 1 > Config.ChunkChars then
				table.insert(chunks, table.concat(cur, "\n"))
				cur, curLen = {}, 0
			end
			table.insert(cur, line)
			curLen += #line + 1
		end
	end
	if #cur > 0 then table.insert(chunks, table.concat(cur, "\n")) end
	return chunks
end

local function jsonChunks(text: string): { string }
	local out = {}
	for i = 1, #text, Config.ChunkChars do table.insert(out, text:sub(i, i + Config.ChunkChars - 1)) end
	return out
end

local function store(entry)
	if not storeEnabled() then return end
	local root = ServerStorage:FindFirstChild("MatchLogs")
	if not root then
		root = Instance.new("Folder")
		root.Name = "MatchLogs"
		root.Parent = ServerStorage
	end
	local folder = Instance.new("Folder")
	folder.Name = entry.Id
	local function sv(name: string, text: string)
		local v = Instance.new("StringValue")
		v.Name = name
		v.Value = text
		v.Parent = folder
	end
	sv("Report", entry.Text)
	for i, c in jsonChunks(entry.Json) do sv(("ReportJson_%02d"):format(i), c) end
	for i, c in entry.EventChunks do sv(("Events_%02d"):format(i), c) end
	folder.Parent = root
	local kids = root:GetChildren()
	table.sort(kids, function(a, b) return a.Name < b.Name end)
	while #kids > Config.KeepReports do
		kids[1]:Destroy()
		table.remove(kids, 1)
	end
end

function MatchLog.End(result)
	if not active then return end
	active = false
	local ok, err = pcall(function()
		local endT = rel()
		for _, s in order do
			if s.Goal and s.GoalSince then
				s.GoalTime[s.Goal] = (s.GoalTime[s.Goal] or 0) + (endT - s.GoalSince)
				s.Goal = nil
			end
			for k, v in s.GoalTime do s.GoalTime[k] = r1(v) end
		end
		local report = buildReport(result, endT)
		-- o fim também entra na linha do tempo de eventos
		events[#events + 1] = { t = r2(endT), k = "MatchEnd", winners = report.Match.Winners }
		local text = MatchLog.Format(report)
		local entry = {
			Id = matchId, Report = report, Text = text, Json = HttpService:JSONEncode(report), EventChunks = eventsToNdjson(),
			Events = events,
		}
		table.insert(reports, entry)
		while #reports > Config.KeepReports do table.remove(reports, 1) end
		store(entry)
		if Config.PrintReport then print(text) end
	end)
	if not ok then warn("[MatchLog] erro ao gerar o relatório: " .. tostring(err)) end
end

-- Partida interrompida (todos saíram): descarta sem relatório.
function MatchLog.Abort()
	active = false
end

function MatchLog.IsActive(): boolean
	return active
end

function MatchLog.GetLastReport()
	local e = reports[#reports]
	return e and e.Report or nil
end

function MatchLog.GetLastText(): string?
	local e = reports[#reports]
	return e and e.Text or nil
end

-- Eventos da partida (a atual, se estiver rodando; senão a última), um por linha (NDJSON).
function MatchLog.ExportEvents(): string
	local list = events
	if not active and reports[#reports] then list = reports[#reports].Events end
	local lines = {}
	for _, ev in list do
		local ok, line = pcall(HttpService.JSONEncode, HttpService, ev)
		if ok then table.insert(lines, line) end
	end
	return table.concat(lines, "\n")
end

function MatchLog.ExportReportJson(): string?
	local e = reports[#reports]
	return e and e.Json or nil
end

return MatchLog
