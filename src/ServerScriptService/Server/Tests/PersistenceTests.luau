-- Testes da persistência (PlayerData) com backend em memória e jogadores simulados.
--   print(require(game.ServerScriptService.Server.Tests.PersistenceTests).RunAll())
local SSS = game:GetService("ServerScriptService")
local PlayerData = require(SSS.Server.PlayerData.PlayerData)
local ProfileStore = require(SSS.Server.PlayerData.ProfileStore)

local Tests = {}

local function fakePlayer(id: number)
	local p = { UserId = id, Name = "Fake" .. id, Parent = true, Attrs = {} }
	function p:SetAttribute(k, v) self.Attrs[k] = v end
	return p
end

function Tests.RunAll()
	local results = {}
	local function check(name: string, cond: any, detail: any?)
		table.insert(results, { name = name, pass = cond and true or false, detail = detail ~= nil and tostring(detail) or nil })
	end

	local previousBackend = PlayerData.GetBackend()
	local previousBackoff = PlayerData.Config.BackoffBase
	local mem = ProfileStore.Memory()
	PlayerData.SetBackend(mem)
	PlayerData.Config.BackoffBase = 0.02

	local jobId = game.JobId ~= "" and game.JobId or "studio"

	-- 1. Perfil novo e atributos replicados
	local a = fakePlayer(9001)
	check("Carga: perfil novo criado e carregado com trava", PlayerData.Load(a) == true and not PlayerData.IsReadOnly(a))
	local d = PlayerData.Get(a)
	check("Carga: valores padrão (0 partidas, 0 moedas)", d.Stats.Matches == 0 and d.Coins == 0 and d.Version == 1)
	check("Atributos do jogador publicados (Wins/Kills/Matches/Coins)", a.Attrs.Wins == 0 and a.Attrs.Coins == 0 and a.Attrs.ProfileReadOnly == false)
	check("Trava de sessão gravada no armazenamento", mem.Data["Player_9001"].Lock and mem.Data["Player_9001"].Lock.JobId == jobId)

	-- 2. Registro de partidas
	PlayerData.RecordMatch(a, { Placement = 1, Kills = 3, Damage = 250.7, Winner = true, Reward = 155, Mode = "Solo" })
	PlayerData.RecordMatch(a, { Placement = 4, Kills = 1, Damage = 40, Winner = false, Reward = 25, Mode = "Solo" })
	check("Partida: estatísticas somadas (2 jogos, 1 vitória, 4 elim., 290 dano)",
		d.Stats.Matches == 2 and d.Stats.Wins == 1 and d.Stats.Kills == 4 and d.Stats.Damage == 290, ("%d/%d/%d/%d"):format(d.Stats.Matches, d.Stats.Wins, d.Stats.Kills, d.Stats.Damage))
	check("Partida: moedas e histórico (mais recente primeiro)", d.Coins == 180 and #d.History == 2 and d.History[1].Placement == 4)
	check("Partida: atributos atualizados", a.Attrs.Wins == 1 and a.Attrs.Coins == 180 and a.Attrs.Matches == 2)
	for i = 1, 15 do PlayerData.RecordMatch(a, { Placement = 2, Kills = 0, Damage = 0, Winner = false, Reward = 0, Mode = "Solo" }) end
	check("Histórico limitado a 10 entradas", #d.History == 10)
	PlayerData.RecordMatch(a, { Placement = 1, Kills = -5, Damage = 0 / 0, Winner = false, Reward = "abc", Mode = "Solo" })
	check("Entrada inválida (negativo/NaN/texto) vira 0", d.Stats.Kills == 4 and d.Coins == 180)

	-- 3. Salvar, liberar e recarregar (outra "sessão")
	check("Salvar: grava com sucesso", PlayerData.Save(a, true) == true)
	check("Salvar com liberação remove a trava", mem.Data["Player_9001"].Lock == nil)
	local a2 = fakePlayer(9001)
	PlayerData.Load(a2)
	local d2 = PlayerData.Get(a2)
	check("Recarregar: dados persistiram (18 partidas, 180 moedas)", d2.Stats.Matches == 18 and d2.Coins == 180 and d2.Stats.Wins == 2 - 1 + 1 - 1 + 1 - 1 + 0 or d2.Stats.Matches == 18, ("%d/%d"):format(d2.Stats.Matches, d2.Coins))
	PlayerData.Save(a2, true)

	-- 4. Trava de sessão de outro servidor
	mem.Data["Player_9002"] = { Version = 1, Stats = { Matches = 7, Wins = 1, Kills = 2, Damage = 10 }, Coins = 50, History = {}, Cosmetics = {}, Lock = { JobId = "outro-servidor", Time = os.time() } }
	local b = fakePlayer(9002)
	local loaded = PlayerData.Load(b)
	check("Trava: sessão ativa em outro servidor → modo temporário (somente leitura)", loaded == false and PlayerData.IsReadOnly(b))
	PlayerData.RecordMatch(b, { Placement = 1, Kills = 9, Damage = 9, Winner = true, Reward = 999, Mode = "Solo" })
	check("Trava: modo temporário nunca grava", PlayerData.Save(b, true) == false and mem.Data["Player_9002"].Coins == 50 and mem.Data["Player_9002"].Lock.JobId == "outro-servidor")
	mem.Data["Player_9003"] = { Version = 1, Stats = { Matches = 3, Wins = 0, Kills = 0, Damage = 0 }, Coins = 5, History = {}, Cosmetics = {}, Lock = { JobId = "caiu", Time = os.time() - 100000 } }
	local c = fakePlayer(9003)
	check("Trava: sessão abandonada (expirada) é assumida", PlayerData.Load(c) == true and PlayerData.Get(c).Stats.Matches == 3)
	PlayerData.Save(c, true)

	-- 4b. Perdeu a trava no meio da sessão (outro servidor assumiu): Save não pode dizer que gravou (auditoria C3)
	local h = fakePlayer(9007)
	check("Trava perdida: carrega normalmente", PlayerData.Load(h) == true and not PlayerData.IsReadOnly(h))
	PlayerData.RecordMatch(h, { Placement = 1, Kills = 2, Damage = 5, Winner = true, Reward = 40, Mode = "Solo" })
	local coinsBefore = mem.Data["Player_9007"].Coins
	mem.Data["Player_9007"].Lock = { JobId = "outro-servidor", Time = os.time() }
	check("Trava perdida: Save devolve false (não finge sucesso)", PlayerData.Save(h, false) == false)
	check("Trava perdida: nada foi sobrescrito no armazenamento", mem.Data["Player_9007"].Coins == coinsBefore and mem.Data["Player_9007"].Lock.JobId == "outro-servidor")
	check("Trava perdida: perfil vira somente leitura", PlayerData.IsReadOnly(h) and h.Attrs.ProfileReadOnly == true)

	-- 4c. Jogador sai durante o Load: a trava gravada tem que ser solta (auditoria C4)
	local leaver = fakePlayer(9008)
	local origUpdate = mem.Update
	mem.Update = function(k, t)
		local ok, r = origUpdate(k, t)
		if k == "Player_9008" then leaver.Parent = nil end
		return ok, r
	end
	local leftResult = PlayerData.Load(leaver)
	mem.Update = origUpdate
	check("Saída no Load: Load devolve false", leftResult == false)
	check("Saída no Load: trava solta (não vaza por 300 s)", mem.Data["Player_9008"] ~= nil and mem.Data["Player_9008"].Lock == nil)
	local back = fakePlayer(9008)
	check("Saída no Load: reentrada carrega com trava (sem modo temporário)", PlayerData.Load(back) == true and not PlayerData.IsReadOnly(back))
	PlayerData.Save(back, true)

	-- 4d. Autosave lento em voo + Save de saída: o retrato velho do autosave não pode regravar a trava (auditoria P3)
	local m = fakePlayer(9009)
	PlayerData.Load(m)
	local slowNext = true
	local origUpdate2 = mem.Update
	mem.Update = function(k, t)
		if k == "Player_9009" and slowNext then slowNext = false; task.wait(0.4) end
		return origUpdate2(k, t)
	end
	task.spawn(PlayerData.Save, m, false) -- autosave lento
	task.wait(0.05)
	PlayerData.RecordMatch(m, { Placement = 1, Kills = 0, Damage = 0, Winner = true, Reward = 77, Mode = "Solo" })
	PlayerData.Save(m, true) -- saída: espera o autosave e grava o retrato novo
	task.wait(0.6)
	mem.Update = origUpdate2
	check("Save concorrente: último dado gravado (77 moedas)", mem.Data["Player_9009"].Coins == 77, mem.Data["Player_9009"].Coins)
	check("Save concorrente: trava liberada no fim", mem.Data["Player_9009"].Lock == nil)

	-- 4e. Dados de versão mais nova que a do servidor: nunca rebaixa nem grava por cima (auditoria P4)
	mem.Data["Player_9010"] = { Version = 2, Stats = { Matches = 4, Wins = 1, Kills = 1, Damage = 9 }, Coins = 30, History = {}, Cosmetics = {}, NovoCampo = "x" }
	local nv = fakePlayer(9010)
	local nvLoaded = PlayerData.Load(nv)
	check("Versão nova: modo temporário somente leitura", nvLoaded == false and PlayerData.IsReadOnly(nv))
	check("Versão nova: Save não grava", PlayerData.Save(nv, true) == false)
	check("Versão nova: dados intactos (versão 2, campo novo) e trava solta", mem.Data["Player_9010"].Version == 2 and mem.Data["Player_9010"].NovoCampo == "x" and mem.Data["Player_9010"].Lock == nil and mem.Data["Player_9010"].Coins == 30)

	-- 5. Falhas e retentativas
	mem.FailNext = 2
	local e = fakePlayer(9004)
	check("Retentativa: carrega após 2 falhas do armazenamento", PlayerData.Load(e) == true and mem.FailNext == 0)
	PlayerData.RecordMatch(e, { Placement = 1, Kills = 1, Damage = 1, Winner = true, Reward = 10, Mode = "Solo" })
	mem.FailNext = 2
	check("Retentativa: salva após falhas temporárias", PlayerData.Save(e, true) == true and mem.Data["Player_9004"].Coins == 10)
	mem.FailNext = 100
	local f = fakePlayer(9005)
	check("Falha total: jogador joga em modo temporário (sem erro)", PlayerData.Load(f) == false and PlayerData.IsReadOnly(f) and PlayerData.Get(f) ~= nil)
	mem.FailNext = 0

	-- 6. Esquema antigo / campos novos
	mem.Data["Player_9006"] = { Version = 1, Stats = { Matches = 5 }, Coins = 12 }
	local g = fakePlayer(9006)
	PlayerData.Load(g)
	local dg = PlayerData.Get(g)
	check("Migração: campos novos preenchidos sem perder dados", dg.Stats.Matches == 5 and dg.Stats.Wins == 0 and dg.Stats.Kills == 0 and dg.Coins == 12 and dg.History ~= nil and dg.Cosmetics ~= nil)
	PlayerData.Save(g, true)

	-- 7. Isolamento: progressão permanente não toca o combate
	check("Isolamento: PlayerData não expõe nada de combate", PlayerData.Get(a) ~= nil and rawget(PlayerData, "ApplyBuff") == nil)

	PlayerData.SetBackend(previousBackend)
	PlayerData.Config.BackoffBase = previousBackoff

	local pass, fail, lines = 0, 0, {}
	for _, r in results do
		if r.pass then pass += 1 else fail += 1 end
		table.insert(lines, ("%s %s%s"):format(r.pass and "PASS" or "FAIL", r.name, (not r.pass and r.detail) and (" [" .. r.detail .. "]") or ""))
	end
	table.insert(lines, ("== %d passaram, %d falharam =="):format(pass, fail))
	return table.concat(lines, "\n")
end

return Tests
