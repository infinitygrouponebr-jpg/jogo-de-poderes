-- Cenário de teste MULTIPLAYER (só roda quando o Studio inicia o teste com o argumento "mp"):
--   StudioTestService:ExecuteMultiplayerTestAsync(3, "mp")
-- Usa os módulos reais do servidor: partida completa com 3 jogadores (Solo), depois Duplas com desconexão.
local STS = game:GetService("StudioTestService")
local ok, args = pcall(function() return STS:GetTestArgs() end)
if not ok or type(args) ~= "string" or args:sub(1, 2) ~= "mp" then return end

local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Server = script.Parent.Server

local EntityService = require(Server.Combat.EntityService)
local CombatService = require(Server.Combat.CombatService)
local PowerService = require(Server.Powers.PowerService)
local MatchService = require(Server.Match.MatchService)
local MatchRules = require(Server.Match.MatchRules)
local LootService = require(Server.Loot.LootService)
local PlayerData = require(Server.PlayerData.PlayerData)

local EXPECTED = tonumber(args:match(":(%d+)")) or 3
local results = {}
local function check(name, cond, detail)
	table.insert(results, { name = name, pass = cond and true or false, detail = detail ~= nil and tostring(detail) or nil })
end

local function waitFor(fn, timeout)
	local t = os.clock()
	while os.clock() - t < timeout do
		local v = fn()
		if v then return v end
		task.wait(0.2)
	end
	return nil
end

local function waitState(name, timeout)
	return waitFor(function() return workspace:GetAttribute("MatchState") == name end, timeout)
end

local function finish(extra)
	local pass, fail, lines = 0, 0, {}
	for _, r in results do
		if r.pass then pass += 1 else fail += 1 end
		table.insert(lines, ("%s %s%s"):format(r.pass and "PASS" or "FAIL", r.name, (not r.pass and r.detail) and (" [" .. r.detail .. "]") or ""))
	end
	table.insert(lines, ("== %d passaram, %d falharam%s =="):format(pass, fail, extra and (" (" .. extra .. ")") or ""))
	print("[MP-TEST]\n" .. table.concat(lines, "\n"))
	task.wait(1)
	STS:EndTest(table.concat(lines, "\n"))
end

task.spawn(function()
	local okRun, err = pcall(function()
		-- tempos curtos e sem atalhos de desenvolvimento (validador de movimento ligado)
		workspace:SetAttribute("DevCombatAlways", nil)
		workspace:SetAttribute("DevAutoLoadout", nil)
		workspace:SetAttribute("DevNoMovementCheck", nil)
		workspace:SetAttribute("DevMinPlayers", EXPECTED)
		workspace:SetAttribute("DevCountdown", 2)
		workspace:SetAttribute("DevDropSeconds", 8)
		workspace:SetAttribute("DevResultTime", 5)
		workspace:SetAttribute("DevTeamSize", 1)

		local joined = waitFor(function() return #Players:GetPlayers() >= EXPECTED end, 60)
		check("Jogadores: 3 clientes simulados conectaram", joined ~= nil, #Players:GetPlayers())
		if not joined then return finish("sem jogadores") end
		local list = Players:GetPlayers()
		table.sort(list, function(a, b) return a.UserId < b.UserId end)
		local A, B, C = list[1], list[2], list[3]

		-- ===== Rodada 1: Solo =====
		check("Partida: entra em contagem com 3 jogadores", waitState("Countdown", 30) ~= nil)
		check("Partida: fase de queda", waitState("Drop", 15) ~= nil)
		task.wait(1)
		local altitudes, dropping = {}, 0
		for _, p in list do
			local e = EntityService.GetFromPlayer(p)
			if e then
				table.insert(altitudes, e.Root.Position.Y)
				if e.Dropping then dropping += 1 end
			end
		end
		local high = 0
		for _, y in altitudes do if y > 100 then high += 1 end end
		check("Queda: os 3 jogadores estão no ar em alturas altas", high == 3 and dropping == 3, ("%d no ar / %d caindo"):format(high, dropping))
		check("Partida: começa a fase de combate", waitState("InMatch", 30) ~= nil)
		task.wait(1)

		local eA, eB, eC = EntityService.GetFromPlayer(A), EntityService.GetFromPlayer(B), EntityService.GetFromPlayer(C)
		check("Entidades dos 3 jogadores vivas e registradas", eA and eB and eC and eA.Alive and eB.Alive and eC.Alive)
		local noPowers = true
		for _, e in { eA, eB, eC } do if e.Slots[1] or e.Slots[2] or e.Slots[3] then noPowers = false end end
		check("Começam sem poderes", noPowers)
		check("Cada jogador em seu time (Solo)", eA.TeamId ~= eB.TeamId and eB.TeamId ~= eC.TeamId and eA.TeamId ~= eC.TeamId)
		check("Zona ativa e loot distribuído", RS.ZoneState:GetAttribute("Active") == true and #workspace.LootItems:GetChildren() > 0, #workspace.LootItems:GetChildren())

		-- combate entre jogadores reais
		PowerService.Equip(eA, "Fireball")
		eA.Root.Anchored = true; eB.Root.Anchored = true
		eA.Model:PivotTo(CFrame.new(0, 20, 0)); eB.Model:PivotTo(CFrame.new(0, 20, -25))
		eA.Model:SetAttribute("MoveGrace", workspace:GetServerTimeNow() + 60); eB.Model:SetAttribute("MoveGrace", workspace:GetServerTimeNow() + 60)
		task.wait(0.5)
		local hpBefore = eB.Humanoid.Health
		local castOk, why = PowerService.TryCast(eA, 1, (eB.Root.Position - eA.Root.Position).Unit)
		task.wait(1.6)
		check("Combate: A acerta B com projétil (dano do servidor)", castOk and hpBefore - eB.Humanoid.Health > 15, ("%s dano=%s"):format(tostring(why), hpBefore - eB.Humanoid.Health))
		eA.Root.Anchored = false; eB.Root.Anchored = false

		-- eliminações: B e depois C por A
		local safety = 0
		while eB.Alive and safety < 20 do CombatService.ApplyDamage(eB, 60, { Source = eA, PowerId = "Fireball" }); safety += 1 end
		task.wait(0.8)
		check("B eliminado; partida continua (2 vivos)", not eB.Alive and workspace:GetAttribute("MatchState") == "InMatch")
		task.wait(1.2)
		safety = 0
		while eC.Alive and safety < 20 do CombatService.ApplyDamage(eC, 60, { Source = eA, PowerId = "Fireball" }); safety += 1 end
		check("Resultado: partida termina com um sobrevivente", waitState("Result", 10) ~= nil)
		workspace:SetAttribute("DevMinPlayers", 99) -- impede a próxima partida automática até a rodada 2
		local result = MatchService.GetResult()
		check("Resultado: vencedor é A", result and #result.Winners == 1 and result.Winners[1] == A.Name, result and table.concat(result.Winners, ","))
		local placements = {}
		if result then for _, p in result.Players do placements[p.Name] = p end end
		check("Colocações: A=1, C=2, B=3", placements[A.Name] and placements[A.Name].Placement == 1 and placements[C.Name].Placement == 2 and placements[B.Name].Placement == 3)
		check("Estatísticas: A com 2 eliminações e poder usado", placements[A.Name].Kills == 2 and #placements[A.Name].PowersUsed >= 1, placements[A.Name].Kills)
		check("Recompensa de A = 10 + 2×15 + 100", placements[A.Name].Reward == MatchRules.ComputeReward(1, 2) and placements[A.Name].Reward == 140, placements[A.Name].Reward)
		task.wait(1)
		check("Persistência: vitória e moedas de A registradas", A:GetAttribute("Wins") == 1 and A:GetAttribute("Matches") == 1 and A:GetAttribute("Coins") == 140, ("%s/%s/%s"):format(tostring(A:GetAttribute("Wins")), tostring(A:GetAttribute("Matches")), tostring(A:GetAttribute("Coins"))))
		check("Persistência: B e C jogaram sem vitória", B:GetAttribute("Wins") == 0 and B:GetAttribute("Matches") == 1 and C:GetAttribute("Matches") == 1)

		check("Reset: volta ao lobby (Waiting)", waitState("Waiting", 20) ~= nil)
		task.wait(2)
		local reloaded = 0
		for _, p in list do
			local e = EntityService.GetFromPlayer(p)
			if e and e.Alive then reloaded += 1 end
		end
		check("Reset: todos com personagem novo e vivo", reloaded == 3, reloaded)
		check("Reset: loot e zona limpos", #workspace.LootItems:GetChildren() == 0 and RS.ZoneState:GetAttribute("Active") == false)

		-- ===== Rodada 2: Duplas + desconexão =====
		local winsBefore = {}
		for _, p in list do winsBefore[p] = p:GetAttribute("Wins") or 0 end
		workspace:SetAttribute("DevTeamSize", 2)
		workspace:SetAttribute("DevMinPlayers", EXPECTED)
		check("Duplas: nova partida inicia", waitState("InMatch", 60) ~= nil)
		task.wait(1)
		local entities = {}
		for _, p in Players:GetPlayers() do
			local e = EntityService.GetFromPlayer(p)
			if e then table.insert(entities, { P = p, E = e }) end
		end
		local teamCount = {}
		for _, x in entities do teamCount[x.E.TeamId] = (teamCount[x.E.TeamId] or 0) + 1 end
		local sizes = {}
		for _, n in teamCount do table.insert(sizes, n) end
		table.sort(sizes)
		check("Duplas: times de tamanho 1 e 2", #sizes == 2 and sizes[1] == 1 and sizes[2] == 2, table.concat(sizes, ","))
		local soloPlayer, mates = nil, {}
		for _, x in entities do
			if teamCount[x.E.TeamId] == 1 then soloPlayer = x else table.insert(mates, x) end
		end
		check("Duplas: companheiros não se ferem", (function()
			local hp = mates[2].E.Humanoid.Health
			CombatService.ApplyDamage(mates[2].E, 30, { Source = mates[1].E })
			return mates[2].E.Humanoid.Health == hp
		end)())
		local soloName = soloPlayer.P.Name
		soloPlayer.P:Kick("desconexão simulada")
		check("Resultado: desconexão do time solo leva à vitória da dupla", waitState("Result", 20) ~= nil)
		workspace:SetAttribute("DevMinPlayers", 99)
		local r2 = MatchService.GetResult()
		local winnerSet = {}
		if r2 then for _, n in r2.Winners do winnerSet[n] = true end end
		check("Resultado: dupla inteira vence (2 vencedores)", r2 and #r2.Winners == 2 and winnerSet[mates[1].P.Name] and winnerSet[mates[2].P.Name])
		local kicked
		if r2 then for _, p in r2.Players do if p.Name == soloName then kicked = p end end end
		check("Resultado: jogador desconectado aparece em último", kicked and kicked.Placement == 3 and not kicked.Winner)
		task.wait(1)
		check("Persistência: vitória da dupla gravada", mates[1].P:GetAttribute("Wins") == winsBefore[mates[1].P] + 1 and mates[2].P:GetAttribute("Wins") == winsBefore[mates[2].P] + 1)

		-- sem correções de movimento indevidas
		local violations = 0
		for _, x in entities do violations += x.E.Violations or 0 end
		check("Anti-exploit: nenhuma correção de movimento indevida em jogo normal (queda, caminhada)", violations == 0, violations)
	end)
	if not okRun then check("Cenário sem erros internos", false, err) end
	finish()
end)
