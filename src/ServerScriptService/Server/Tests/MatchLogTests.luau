-- Testes do log de partida. Rodar em playtest (datamodel Server):
--   print(require(game.ServerScriptService.Server.Tests.MatchLogTests).RunAll())
-- Monta uma "partida" com dois participantes (um jogador e um bot), gera dano/poder/golpe/abate/zona de verdade pelo
-- CombatService e confere o relatório (totais, matriz jogador x bot, poderes, corpo a corpo, abates, JSON).
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local Server = SSS.Server
local EntityService = require(Server.Combat.EntityService)
local CombatService = require(Server.Combat.CombatService)
local MatchLog = require(Server.Core.MatchLog)

local Tests = {}

local function spawnBody(name: string, pos: Vector3, isBot: boolean)
	local m = StarterPlayer.StarterCharacter:Clone()
	m.Name = name
	m:PivotTo(CFrame.new(pos))
	m.Parent = Workspace
	local e = EntityService.Register(m, nil)
	if isBot then
		e.IsBot = true
		e.BotInfo = { Tier = "Normal", Personality = "Brawler" }
	end
	return e
end

local function near(a: number?, b: number, tol: number?): boolean
	return a ~= nil and math.abs(a - b) <= (tol or 0.51)
end

function Tests.RunAll()
	local results = {}
	local function check(name: string, cond: any, detail: any?)
		table.insert(results, { name = name, pass = cond and true or false, detail = detail ~= nil and tostring(detail) or nil })
	end

	local base = Vector3.new(0, 300, 0)
	local a = spawnBody("TLogPlayer", base, false)
	local b = spawnBody("TLogBot", base + Vector3.new(6, 0, 0), true)

	-- fora de partida nada é gravado
	check("Fora de partida o log está inativo", MatchLog.IsActive() == false)
	CombatService.ApplyDamage(b, 5, { Source = a, PowerId = "Fireball" })

	MatchLog.Begin({ { Entity = a, Name = "TLogPlayer" }, { Entity = b, Name = "TLogBot" } }, { Mode = "Solo", TeamSize = 1 })
	check("Begin ativa o log", MatchLog.IsActive() == true)
	MatchLog.Phase("Drop")
	MatchLog.Landed(a)
	MatchLog.Landed(b)
	MatchLog.Phase("InMatch")

	-- poder: lançamento + dano
	MatchLog.Cast(a, "Fireball", 1, 1, 20)
	local hpB0 = b.Humanoid.Health
	local d1 = CombatService.ApplyDamage(b, 20, { Source = a, PowerId = "Fireball" })
	-- golpes: leve (bot -> jogador), pesado e defendido (jogador -> bot)
	MatchLog.Swing(b, false, 1)
	local d2 = CombatService.ApplyDamage(a, 10, { Source = b, Tag = "Light" })
	MatchLog.SwingResolved(b, false, 1, 1, 0, 0)
	MatchLog.Swing(a, true, 1)
	local d3 = CombatService.ApplyDamage(b, 6, { Source = a, Tag = "Heavy" })
	MatchLog.SwingResolved(a, true, 1, 1, 0, 0)
	local d4 = CombatService.ApplyDamage(b, 2, { Source = a, Tag = "Blocked" })
	-- ambiente
	local d5 = CombatService.ApplyDamage(a, 3, { True = true, PowerId = "Zone" })
	MatchLog.Zone({ Phase = 1, Stage = "Hold", Radius = 400, Damage = 3 })
	MatchLog.Loot(a, "Orb", "ElectricFist")
	MatchLog.Evolution(a, "Fireball", 2, "Wide")
	MatchLog.BotGoal(b, "Fight")
	-- abate (pelo caminho real: a vida chega a 0 → EntityService.Died → CombatService → MatchLog.Kill)
	local d6 = CombatService.ApplyDamage(b, 9999, { Source = a, PowerId = "Fireball" }) -- (o teto por golpe é menor que a vida: precisa de mais de um)
	for _ = 1, 3 do d6 += CombatService.ApplyDamage(b, 9999, { Source = a, PowerId = "Fireball" }) end
	task.wait(0.3)

	MatchLog.End({
		Players = { { Name = "TLogPlayer", Placement = 1 }, { Name = "TLogBot", Placement = 2 } },
		Winners = { "TLogPlayer" },
	})
	check("End desativa o log", MatchLog.IsActive() == false)
	local rep = MatchLog.GetLastReport()
	check("Relatório gerado", rep ~= nil)
	if rep then
		local playerDealt = d1 + d3 + d4 + d6
		check("Dano do jogador no bot = matriz Jogador→Bot", near(rep.Matrix.PlayerToBot, playerDealt, 0.2), rep.Matrix.PlayerToBot .. " vs " .. playerDealt)
		check("Dano do bot no jogador = matriz Bot→Jogador", near(rep.Matrix.BotToPlayer, d2, 0.2), rep.Matrix.BotToPlayer .. " vs " .. d2)
		check("Dano do ambiente (zona) registrado", near(rep.Environment.Zone, d5, 0.2), rep.Environment.Zone)
		check("Grupos: 1 jogador e 1 bot", rep.Groups.Player.Count == 1 and rep.Groups.Bot.Count == 1)
		check("Grupo jogador: dano total e 1 abate", near(rep.Groups.Player.TotalDealt, playerDealt, 0.2) and rep.Groups.Player.AvgKills == 1, rep.Groups.Player.TotalDealt)
		check("Dano de fora da partida (antes do Begin) não entra", rep.Groups.Player.TotalDealt < playerDealt + 4.9)
		local fb = rep.Powers.Fireball
		check("Poder: 1 uso, 1 acerto, dano e abate do jogador", fb and fb.Player.Casts == 1 and fb.Player.CastHits == 1 and fb.Player.Damage > 20 and fb.Player.Kills == 1,
			fb and ("casts=%s hits=%s dmg=%s kills=%s"):format(fb.Player.Casts, fb.Player.CastHits, fb.Player.Damage, fb.Player.Kills))
		check("Corpo a corpo: pesado e defendido do jogador, leve do bot",
			rep.Melee.Player.Heavy.Swings == 1 and rep.Melee.Player.Heavy.Hits == 1 and near(rep.Melee.Player.Heavy.Damage, d3, 0.2)
				and rep.Melee.Player.Blocked.Hits == 1 and rep.Melee.Bot.Light.Swings == 1 and near(rep.Melee.Bot.Light.Damage, d2, 0.2))
		check("Abate na linha do tempo (causa Fireball, jogador → bot)", #rep.Kills == 1 and rep.Kills[1].cause == "Fireball" and rep.Kills[1].victim == "TLogBot"
			and rep.Kills[1].killerKind == "Player" and rep.Kills[1].victimKind == "Bot")
		check("Vencedor identificado", rep.Match.Winners[1] and rep.Match.Winners[1].Name == "TLogPlayer" and rep.Match.Winners[1].Kind == "Player")
		local ea
		for _, e in rep.Entities do if e.Name == "TLogPlayer" then ea = e end end
		check("Entidade: orbe, evolução e pouso registrados", ea and ea.Orbs.ElectricFist == 1 and ea.Evolutions == 1 and ea.LandedAt ~= nil and ea.FirstLootAt ~= nil)
		local eb
		for _, e in rep.Entities do if e.Name == "TLogBot" then eb = e end end
		check("Bot: nível, morte, quem matou e objetivo", eb and eb.Tier == "Normal" and eb.KilledBy == "TLogPlayer" and eb.DeathCause == "Fireball" and eb.GoalTime.Fight ~= nil)
		check("Zona registrada", #rep.Zone == 1 and rep.Zone[1].phase == 1)
		local text = MatchLog.GetLastText() or ""
		check("Texto do relatório tem as seções", text:find("JOGADOR x BOT") ~= nil and text:find("PODERES") ~= nil and text:find("CORPO A CORPO") ~= nil and text:find("ABATES") ~= nil)
		local json = MatchLog.ExportReportJson()
		local okJson, decoded = pcall(function() return HttpService:JSONDecode(json) end)
		check("Relatório exporta em JSON válido", okJson and decoded.Match ~= nil and decoded.Matrix ~= nil)
		local nd = MatchLog.ExportEvents()
		local lines, validLines = 0, 0
		for line in string.gmatch(nd, "[^\n]+") do
			lines += 1
			if pcall(HttpService.JSONDecode, HttpService, line) then validLines += 1 end
		end
		check("Eventos exportam em NDJSON válido", lines >= 10 and lines == validLines, lines .. "/" .. validLines)
	end

	-- depois do fim, dano não é gravado
	local before = MatchLog.GetLastReport()
	CombatService.ApplyDamage(a, 1, { Source = b, Tag = "Light" })
	check("Depois do End nada novo é gravado", MatchLog.GetLastReport() == before)

	for _, e in { a, b } do
		if e.Model.Parent then e.Model:Destroy() end
	end

	local pass, fail, lines = 0, 0, {}
	for _, r in results do
		if r.pass then pass += 1 else fail += 1 end
		table.insert(lines, ("%s %s%s"):format(r.pass and "PASS" or "FAIL", r.name, (not r.pass and r.detail) and (" [" .. r.detail .. "]") or ""))
	end
	table.insert(lines, ("== %d passaram, %d falharam =="):format(pass, fail))
	return table.concat(lines, "\n")
end

local TestEnv = require(script.Parent.TestEnv)
local innerRunAll = Tests.RunAll
function Tests.RunAll(...)
	local restore = TestEnv.HideTrainingDummies()
	local ok, res = pcall(innerRunAll, ...)
	restore()
	if not ok then error(res, 0) end
	return res
end

return Tests
