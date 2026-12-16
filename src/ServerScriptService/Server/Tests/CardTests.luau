-- Testes da Etapa 6 (Cartas). Rodar em playtest, datamodel Server:
--   print(require(game.ServerScriptService.Server.Tests.CardTests).RunAll())
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local Config = require(RS.Shared.Config.Cards)
local Balance = require(RS.Shared.Config.Balance)
local Server = SSS.Server
local EntityService = require(Server.Combat.EntityService)
local CombatService = require(Server.Combat.CombatService)
local PowerService = require(Server.Powers.PowerService)
local ProjectileService = require(Server.Combat.ProjectileService)
local CardService = require(Server.Cards.CardService)
local DevTools = require(Server.Dev.DevTools)
local BalanceLint = require(Server.Tests.BalanceLint)

local Tests = {}

function Tests.RunAll()
	local results = {}
	local function check(name: string, cond: any, detail: any?)
		table.insert(results, { name = name, pass = cond and true or false, detail = detail ~= nil and tostring(detail) or nil })
	end

	local player = Players:GetPlayers()[1]
	assert(player, "precisa de um jogador no playtest")
	local me = EntityService.GetFromPlayer(player)
	local deadline = os.clock() + 10
	while (not me or not me.Alive) and os.clock() < deadline do task.wait(0.2); me = EntityService.GetFromPlayer(player) end
	assert(me, "entidade do jogador não registrada")

	local function clean()
		EntityService.ResetMatchState(me)
		me.Humanoid.Health = me.Humanoid.MaxHealth
		me.Slots = {}
		for _, id in { "Fireball", "ElectricFist", "Singularity" } do PowerService.Equip(me, id) end
		me.LastDamagedAt = 0
	end
	local function give(id, rarity, n)
		for _ = 1, n do CardService.Grant(me, id, rarity) end
	end

	clean()
	check("Lint: regras de cartas e poderes sem problemas", #BalanceLint.Run() == 0, table.concat(BalanceLint.Run(), "; "))
	check("Sem regeneração gratuita do Roblox (script Health vazio)",
		game:GetService("StarterPlayer").StarterCharacterScripts:FindFirstChild("Health") ~= nil)

	-- Vitalidade
	local hp0 = me.Humanoid.Health
	CardService.Grant(me, "Vitality", "Common")
	check("Vitalidade comum: vida máxima 104 e vida atual sobe junto", math.abs(me.Humanoid.MaxHealth - 104) < 0.01 and math.abs(me.Humanoid.Health - 104) < 0.01, me.Humanoid.MaxHealth)
	clean()
	give("Vitality", "Epic", 5)
	check("Teto: 5 Vitalidades épicas (40% bruto) limitam a +20% (120)", math.abs(me.Humanoid.MaxHealth - 120) < 0.01 and math.abs(me.CardTotals.Health - 0.4) < 0.001, me.Humanoid.MaxHealth)

	-- Capacidade e entrada inválida
	give("Agility", "Common", 3)
	local ok, why = CardService.Grant(me, "Agility", "Common")
	check("Capacidade: 9ª carta rejeitada (máx. 8)", not ok and why == "Full", why)
	ok, why = CardService.Grant(me, "Fake", "Common")
	check("Entrada: carta desconhecida rejeitada", not ok and why == "UnknownCard", why)
	ok, why = CardService.Grant(me, "Vitality", "Mythic")
	check("Entrada: raridade desconhecida rejeitada", not ok and why == "UnknownRarity", why)
	check("Entrada: descartar uid inexistente falha", CardService.Discard(me, 99999) == false)
	local firstUid = me.Cards[1].Uid
	check("Descartar: remove a carta e recalcula (Vitalidade 4 épicas = 32% bruto → ainda 120)",
		CardService.Discard(me, firstUid) and #me.Cards == 7 and math.abs(me.Humanoid.MaxHealth - 120) < 0.01)

	-- Resistência
	clean()
	give("Resistance", "Epic", 4)
	check("Resistência: 32% bruto limitado a 20%", math.abs(me.Resist - 0.2) < 1e-6, me.Resist)
	local d = DevTools.SpawnDummy(me.Root.Position + Vector3.new(0, 0, -25), "TestDummyC1")
	task.wait(0.3)
	d.Humanoid.MaxHealth = 1e6; d.Humanoid.Health = 1e6
	local before = me.Humanoid.Health
	CombatService.ApplyDamage(me, 50, { Source = d })
	check("Resistência: 50 de dano vira 40", math.abs((before - me.Humanoid.Health) - 40) < 0.01, before - me.Humanoid.Health)

	-- Agilidade
	clean()
	give("Agility", "Epic", 5)
	check("Agilidade: teto de +10% de velocidade (17.6)", math.abs(me.Humanoid.WalkSpeed - 17.6) < 0.01, me.Humanoid.WalkSpeed)

	-- Energia
	clean()
	give("Energy", "Epic", 4)
	check("Energia: máximo limitado a +30% (130)", math.abs(me.EnergyMax - 130) < 0.01, me.EnergyMax)

	-- Precisão
	clean()
	give("Precision", "Epic", 4)
	me.Energy = me.EnergyMax
	local slot = 1
	local ok2, why2 = PowerService.TryCast(me, slot, ((d.Root.Position - me.Root.Position)).Unit)
	task.wait(0.8) -- o projétil nasce ao fim do tempo de conjuração (0.5s)
	local spec = ProjectileService.Last()
	check("Precisão: projétil de fogo 90 → 103.5 (teto +15%), alcance intacto",
		ok2 and spec and math.abs(spec.Speed - 103.5) < 0.01 and spec.Range == 70, ("%s %s"):format(tostring(why2), spec and spec.Speed or "nil"))
	task.wait(1.2)

	-- Vampirismo
	clean()
	give("Vampirism", "Epic", 3)
	check("Vampirismo: 12% bruto limitado a 8%", math.abs(me.Lifesteal - 0.08) < 1e-6, me.Lifesteal)
	me.Humanoid.Health = 50
	CombatService.ApplyDamage(d, 50, { Source = me, PowerId = "Fireball" })
	check("Vampirismo: 50 de dano curam 4", math.abs(me.Humanoid.Health - 54) < 0.01, me.Humanoid.Health)
	me.Humanoid.Health = 50
	task.wait(1.1)
	for _ = 1, 5 do CombatService.ApplyDamage(d, 60, { Source = me, PowerId = "Fireball" }) end
	check("Vampirismo: cura limitada a 6 HP por segundo", math.abs((me.Humanoid.Health - 50) - 6) < 0.05, me.Humanoid.Health - 50)

	-- Regeneração (a regeneração natural de Balance.Health.PassiveRegen fica desligada durante estes testes)
	local passive = Balance.Health.PassiveRegen.Enabled
	Balance.Health.PassiveRegen.Enabled = false
	clean()
	me.Humanoid.Health = 50
	task.wait(3)
	check("Regeneração: sem carta não há cura gratuita", me.Humanoid.Health == 50, me.Humanoid.Health)
	give("Recovery", "Epic", 3)
	check("Regeneração: 2.4/s bruto limitado a 2.0/s", math.abs(me.RegenRate - 2.0) < 1e-6, me.RegenRate)
	CombatService.ApplyDamage(me, 10, { Source = d })
	local hpHit = me.Humanoid.Health
	-- desligada (padrão do jogo): mesmo com a carta e depois do atraso, a vida NÃO volta sozinha
	check("Regeneração: está desligada por padrão", Config.Regen.Enabled == false)
	task.wait(Config.Regen.DelayAfterDamage + 2)
	check("Regeneração desligada: com a carta a vida não volta sozinha", me.Humanoid.Health == hpHit, me.Humanoid.Health - hpHit)
	-- ligada (só neste teste): o mecanismo ainda funciona para quando houver meios de curar
	Config.Regen.Enabled = true
	CombatService.ApplyDamage(me, 10, { Source = d })
	hpHit = me.Humanoid.Health
	task.wait(2)
	check("Regeneração: não cura logo após receber dano (atraso 4s)", me.Humanoid.Health == hpHit, me.Humanoid.Health - hpHit)
	task.wait(4)
	local healed = me.Humanoid.Health - hpHit
	check("Regeneração: após o atraso cura ~2 HP/s (limitado)", healed > 2 and healed <= 8.1, healed)
	Config.Regen.Enabled = false
	Balance.Health.PassiveRegen.Enabled = passive

	-- Reset da partida
	clean()
	give("Vitality", "Epic", 3); give("Resistance", "Epic", 2); give("Agility", "Epic", 2)
	EntityService.ResetMatchState(me)
	check("Reset: cartas e atributos temporários zerados",
		#me.Cards == 0 and me.Resist == 0 and me.SpeedBonus == 0 and math.abs(me.Humanoid.MaxHealth - 100) < 0.01 and me.Humanoid.WalkSpeed == 16)

	-- Sorteio
	local counts = { Common = 0, Rare = 0, Epic = 0 }
	local rng = Random.new(1234)
	for _ = 1, 2000 do
		local id, rarity = CardService.Roll(rng)
		if Config.Cards[id] and counts[rarity] then counts[rarity] += 1 end
	end
	check("Sorteio: raridades seguem os pesos (70/25/5%)",
		counts.Common > 1250 and counts.Common < 1550 and counts.Rare > 400 and counts.Rare < 600 and counts.Epic > 50 and counts.Epic < 160,
		("%d/%d/%d"):format(counts.Common, counts.Rare, counts.Epic))

	for _, m in workspace:GetChildren() do
		if m:IsA("Model") and m.Name:match("^TestDummyC") then m:Destroy() end
	end
	clean()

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
