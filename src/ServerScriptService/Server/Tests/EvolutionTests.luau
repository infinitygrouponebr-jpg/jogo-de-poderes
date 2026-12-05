-- Testes da Etapa 5 (Evolução). Rodar em playtest, datamodel Server:
--   print(require(game.ServerScriptService.Server.Tests.EvolutionTests).RunAll())
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local Config = require(RS.Shared.Config.Evolution)
local Clock = require(RS.Shared.Utilities.Clock)
local Server = SSS.Server
local EntityService = require(Server.Combat.EntityService)
local CombatService = require(Server.Combat.CombatService)
local PowerService = require(Server.Powers.PowerService)
local EvolutionService = require(Server.Evolution.EvolutionService)
local DevTools = require(Server.Dev.DevTools)
local TestEnv = require(script.Parent.TestEnv)

local Tests = {}

function Tests.RunAll()
	local results = {}
	local function check(name: string, cond: any, detail: any?)
		table.insert(results, { name = name, pass = cond and true or false, detail = detail ~= nil and tostring(detail) or nil })
	end

	local player = Players:GetPlayers()[1]
	assert(player, "precisa de um jogador no playtest")
	local deadline = os.clock() + 10
	local me = EntityService.GetFromPlayer(player)
	while (not me or not me.Alive) and os.clock() < deadline do task.wait(0.2); me = EntityService.GetFromPlayer(player) end
	assert(me, "entidade do jogador não registrada")

	local function fresh()
		me.Slots = {}
		for _, id in { "Fireball", "ElectricFist", "Singularity" } do PowerService.Equip(me, id) end
		me.PendingUpgrade = nil; me.NextLevelUpAt = 0; me.EvoDamageXP = {}
		me.Humanoid.Health = me.Humanoid.MaxHealth
	end
	local function xp(i) return me.Slots[i].XP end

	fresh()
	local dummy = DevTools.SpawnDummy(me.Root.Position + Vector3.new(0, 0, -30), "TestDummyE1")
	task.wait(0.3)
	dummy.Humanoid.MaxHealth = 1e6
	dummy.Humanoid.Health = 1e6

	-- XP de dano
	CombatService.ApplyDamage(dummy, 20, { Source = me, PowerId = "Fireball" })
	check("XP: dano concede 0.6 XP por ponto ao slot do poder usado", math.abs(xp(1) - 12) < 0.1, xp(1))
	CombatService.ApplyDamage(dummy, 20, { Source = me, PowerId = "NaoEquipado" })
	check("XP: dano de poder não equipado não concede XP", math.abs(xp(1) - 12) < 0.1 and xp(2) == 0 and xp(3) == 0)
	for _ = 1, 100 do CombatService.ApplyDamage(dummy, 5, { Source = me, PowerId = "Fireball" }) end
	check("XP: teto por vítima (45) impede farm em um alvo", math.abs(me.EvoDamageXP[dummy] - 45) < 0.1 and xp(1) <= 45.1, xp(1))

	-- Teto por ação
	local granted = EvolutionService.AddXP(me, 3, 500)
	check("XP: ação isolada limitada a 60", math.abs(granted - 60) < 0.01, granted)

	-- Nível 2 pendente com escolha
	EvolutionService.AddXP(me, 3, 500)
	check("Evolução: Nv2 fica pendente aguardando escolha", me.PendingUpgrade and me.PendingUpgrade.Slot == 3 and me.PendingUpgrade.Level == 2 and me.Slots[3].Level == 1)
	EvolutionService.AddXP(me, 1, 60); EvolutionService.AddXP(me, 1, 60)
	check("Evolução: só uma escolha pendente por vez", me.PendingUpgrade.Slot == 3 and me.Slots[1].Level == 1)

	check("Escolha: id inválido rejeitado", EvolutionService.Choose(me, 3, "Hack") == false)
	check("Escolha: slot diferente do pendente rejeitado", EvolutionService.Choose(me, 1, "Heavy") == false)
	-- slot 3 é a Singularidade: Nv2 = dano x1,2 e a escolha "Crush" = dano x1,3 (22 x 1,2 x 1,3 = 34,32)
	check("Escolha: válida aplica Nv2 e a melhoria", EvolutionService.Choose(me, 3, "Crush") and me.Slots[3].Level == 2 and math.abs(me.Slots[3].Stats.Damage - 34.32) < 0.01, me.Slots[3].Stats.Damage)
	check("Escolha: pendência limpa e XP restante descontado", me.PendingUpgrade == nil and xp(3) < 5, xp(3))

	-- Intervalo entre evoluções
	check("Intervalo: slot 1 já tem XP mas não evolui durante o cooldown", me.PendingUpgrade == nil and me.Slots[1].Level == 1 and me.NextLevelUpAt > Clock.Now() + 15)
	me.NextLevelUpAt = 0
	EvolutionService.AddXP(me, 1, 1)
	check("Intervalo: após o cooldown a evolução fica disponível", me.PendingUpgrade and me.PendingUpgrade.Slot == 1)
	check("Escolha: Fogo Nv2 'Fast' aumenta velocidade do projétil", EvolutionService.Choose(me, 1, "Fast") and math.abs(me.Slots[1].Stats.ProjectileSpeed - 117) < 0.01, me.Slots[1].Stats.ProjectileSpeed)

	-- Nível 3 automático
	me.NextLevelUpAt = 0
	for _ = 1, 4 do EvolutionService.AddXP(me, 3, 60) end
	-- Singularidade Nv3: duração x1,15 (2,4 -> 2,76)
	check("Evolução: Nv3 é aplicado automaticamente (Singularidade dura 2.76s)", me.Slots[3].Level == 3 and math.abs(me.Slots[3].Stats.Duration - 2.76) < 0.01, me.Slots[3].Level)

	-- Teto da soma de níveis (3 + 2 + 1 = 6 → chega a 7 e trava)
	me.NextLevelUpAt = 0
	EvolutionService.AddXP(me, 2, 60); EvolutionService.AddXP(me, 2, 60)
	check("Teto: Nv2 do Punho Elétrico pendente (total 6 < 7)", me.PendingUpgrade and me.PendingUpgrade.Slot == 2)
	EvolutionService.Choose(me, 2, "Long")
	me.NextLevelUpAt = 0
	for _ = 1, 4 do EvolutionService.AddXP(me, 1, 60) end
	check("Teto: soma de níveis = 7 impede nova evolução", me.Slots[1].Level == 2 and me.PendingUpgrade == nil, me.Slots[1].Level)
	check("Teto: XP do slot fica retido no limite do próximo nível", xp(1) <= Config.Thresholds[3] + 0.01, xp(1))

	-- Substituição de slot descarta progresso
	local spare = TestEnv.AddPower("TestePoderA") -- poder falso: o jogo tem só 3 poderes
	PowerService.Equip(me, spare, 1)
	check("Substituição: slot novo começa no Nv1 sem XP", me.Slots[1].Id == spare and me.Slots[1].Level == 1 and xp(1) == 0)

	-- Eliminação concede recompensa
	fresh()
	local d2 = DevTools.SpawnDummy(me.Root.Position + Vector3.new(10, 0, -30), "TestDummyE2")
	task.wait(0.3)
	CombatService.ApplyDamage(d2, 60, { Source = me, PowerId = "Fireball" })
	CombatService.ApplyDamage(d2, 60, { Source = me, PowerId = "Fireball" })
	task.wait(0.3)
	check("Eliminação: recompensa base (50) + dano limitado (45) no poder usado", xp(1) >= 90 and xp(1) <= 100, xp(1))

	-- Catch-up
	fresh()
	local rich = DevTools.SpawnDummy(me.Root.Position + Vector3.new(-10, 0, -30), "TestDummyE3")
	task.wait(0.3)
	rich.Player = player -- finge ser jogador para entrar na média
	rich.Slots = { { Level = 3 }, { Level = 3 }, { Level = 3 } }
	local g = EvolutionService.AddXP(me, 1, 10)
	rich.Player = nil
	check("Catch-up: jogador atrás da média ganha até +30% (13)", math.abs(g - 13) < 0.01, g)
	fresh()
	me.Slots[1].Level = 3; me.Slots[2].Level = 3; me.Slots[3].Level = 3
	me.Slots[1].Level = 2
	rich.Player = player; rich.Slots = { { Level = 1 }, { Level = 1 }, { Level = 1 } }
	g = EvolutionService.AddXP(me, 1, 10)
	rich.Player = nil
	check("Catch-up: jogador à frente da média ganha menos (mín. 80%)", g >= 7.99 and g < 10, g)

	-- Entrada inválida
	check("Entrada: XP negativo/NaN/inf ignorado",
		EvolutionService.AddXP(me, 1, -10) == 0 and EvolutionService.AddXP(me, 1, 0 / 0) == 0)

	for _, m in workspace:GetChildren() do
		if m:IsA("Model") and m.Name:match("^TestDummyE") then m:Destroy() end
	end
	me.Slots = {}
	for _, id in { "Fireball", "ElectricFist", "Singularity" } do PowerService.Equip(me, id) end
	me.PendingUpgrade = nil; me.NextLevelUpAt = 0

	local pass, fail, lines = 0, 0, {}
	for _, r in results do
		if r.pass then pass += 1 else fail += 1 end
		table.insert(lines, ("%s %s%s"):format(r.pass and "PASS" or "FAIL", r.name, (not r.pass and r.detail) and (" [" .. r.detail .. "]") or ""))
	end
	table.insert(lines, ("== %d passaram, %d falharam =="):format(pass, fail))
	return table.concat(lines, "\n")
end

local innerRunAll = Tests.RunAll
function Tests.RunAll(...)
	local restore = TestEnv.HideTrainingDummies()
	local ok, res = pcall(innerRunAll, ...)
	restore()
	if not ok then error(res, 0) end
	return res
end

return Tests
