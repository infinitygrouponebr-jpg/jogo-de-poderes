-- Testes da Etapa 7 (Loot). Rodar em playtest, datamodel Server:
--   print(require(game.ServerScriptService.Server.Tests.LootTests).RunAll())
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local Config = require(RS.Shared.Config.Loot)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Server = SSS.Server
local EntityService = require(Server.Combat.EntityService)
local CombatService = require(Server.Combat.CombatService)
local PowerService = require(Server.Powers.PowerService)
local LootService = require(Server.Loot.LootService)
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
	local me = EntityService.GetFromPlayer(player)
	local deadline = os.clock() + 10
	while (not me or not me.Alive) and os.clock() < deadline do task.wait(0.2); me = EntityService.GetFromPlayer(player) end
	assert(me, "entidade do jogador não registrada")

	me.Root.Anchored = true -- evita que o teleporte para perto de cobertura ejete/mate o jogador de teste
	local origPending, origRespawn = Config.Pending.Seconds, Config.Spawn.Respawn.Altar
	local function loadout(list)
		EntityService.ResetMatchState(me)
		me.Slots = {}
		for _, id in list do PowerService.Equip(me, id) end
		me.Humanoid.Health = me.Humanoid.MaxHealth
		me.NextLevelUpAt = 0
	end
	local function goTo(item)
		me.Model:PivotTo(CFrame.new(item.Base.Position + Vector3.new(0, 4, 4)))
		task.wait(0.1)
	end
	local function snapshot()
		local keys = {}
		for _, it in LootService.Items do
			table.insert(keys, ("%s:%s:%d,%d"):format(it.Kind, it.Data.PowerId or it.Data.Tier or "-", it.Position.X, it.Position.Z))
		end
		table.sort(keys)
		return table.concat(keys, "|")
	end
	local function count(kind)
		local n = 0
		for _, it in LootService.Items do if it.Kind == kind then n += 1 end end
		return n
	end
	local function firstOf(kind, pred)
		for _, it in LootService.Items do
			if it.Kind == kind and (not pred or pred(it)) then return it end
		end
	end

	-- 1. Distribuição
	loadout({ "Fireball" })
	local npoints = LootService.StartMatch(111, false)
	local snapA = snapshot()
	local orbs, chests, altars = count("Orb"), count("Chest"), count("Altar")
	check("Distribuição: gera loot dentro dos limites por tipo", orbs > 0 and chests > 0 and orbs <= Config.Spawn.MaxActive.Orb
		and chests <= Config.Spawn.MaxActive.Chest and altars == 3, ("orb=%d chest=%d altar=%d pontos=%d"):format(orbs, chests, altars, npoints))
	LootService.StartMatch(111, false)
	check("Distribuição: mesma semente reproduz o mesmo mapa", snapshot() == snapA)
	LootService.StartMatch(222, false)
	check("Distribuição: semente diferente muda posições/itens (imprevisível)", snapshot() ~= snapA)

	-- 2. Orbe com slot livre, distância, duplicata
	loadout({ "Fireball" })
	local orb = firstOf("Orb", function(it) return it.Data.PowerId ~= "Fireball" and it.Base.Position.Magnitude > 40 end)
	local far = firstOf("Chest")
	me.Model:PivotTo(CFrame.new(0, 6, 0))
	task.wait(0.1)
	local ok, why = LootService.Collect(orb, player)
	check("Coleta: longe demais é rejeitada (servidor valida distância)", not ok and why == "TooFar", why)
	goTo(orb)
	local pid = orb.Data.PowerId
	ok, why = LootService.Collect(orb, player)
	check("Orbe: poder equipado no slot livre e orbe removido", ok and me.Slots[2] and me.Slots[2].Id == pid and orb.Model.Parent == nil, why)
	ok, why = LootService.Collect(orb, player)
	check("Coleta dupla do mesmo orbe rejeitada", not ok and why == "Unavailable", why)
	ok, why = LootService.Collect(nil, player)
	check("Coleta de item inexistente rejeitada", not ok)
	ok, why = LootService.Collect(far, nil)
	check("Coleta sem jogador/entidade rejeitada", not ok, why)

	loadout({ "Fireball" })
	local dup = LootService.CreateItem("Orb", me.Root.Position + Vector3.new(0, -2, 3), { PowerId = "Fireball" }, false)
	ok, why = LootService.Collect(dup, player)
	check("Orbe: poder duplicado rejeitado e orbe permanece", not ok and why == "Duplicate" and dup.Model.Parent ~= nil, why)

	-- 3. Inventário cheio: pendente, substituir, cancelar, expirar
	loadout({ "Fireball", "ElectricFist", "Singularity" })
	local spareA, spareB = TestEnv.AddPower("TestePoderA"), TestEnv.AddPower("TestePoderB") -- poderes falsos: o jogo tem só 3
	local o1 = LootService.CreateItem("Orb", me.Root.Position + Vector3.new(0, -2, 3), { PowerId = spareA }, false)
	ok = LootService.Collect(o1, player)
	check("Pendente: inventário cheio cria pickup pendente e trava o orbe",
		ok and me.PendingPickup and me.PendingPickup.PowerId == spareA and o1.Claimed and o1.Prompt.Enabled == false)
	local o2 = LootService.CreateItem("Orb", me.Root.Position + Vector3.new(0, -2, 4), { PowerId = spareB }, false)
	ok, why = LootService.Collect(o2, player)
	check("Pendente: segundo pickup enquanto há um pendente é rejeitado", not ok and why == "Rejected", why)
	PowerService.PickupResolver(me, 2)
	check("Pendente: escolher slot 2 substitui o poder e consome o orbe", me.Slots[2].Id == spareA and me.PendingPickup == nil and o1.Model.Parent == nil)
	check("Pendente: substituição zera nível/XP do slot", me.Slots[2].Level == 1 and me.Slots[2].XP == 0)

	ok = LootService.Collect(o2, player)
	PowerService.PickupResolver(me, 0)
	check("Pendente: cancelar libera o orbe novamente", me.PendingPickup == nil and o2.Claimed == false and o2.Prompt.Enabled == true and o2.Model.Parent ~= nil)
	Config.Pending.Seconds = 1
	LootService.Collect(o2, player)
	task.wait(1.4)
	check("Pendente: expira sozinho e libera o orbe", me.PendingPickup == nil and o2.Claimed == false)
	Config.Pending.Seconds = origPending

	-- 4. Baús
	loadout({ "Fireball" })
	local gained = 0
	local chestOk = true
	local dbg = ""
	for i = 1, 20 do
		local c = LootService.CreateItem("Chest", me.Root.Position + Vector3.new(0, -2, 3), { Tier = 1 }, false)
		local o, w = LootService.Collect(c, player)
		if not o then chestOk = false; dbg = tostring(w) .. " alive=" .. tostring(me.Alive) .. " st=" .. require(Server.Match.MatchService).GetState() end
		if #me.Cards > 0 then gained += 1 end
	end
	check("Baú: abrir 20 baús consome todos e entrega recompensas (cartas/poderes/XP)", chestOk and (#me.Cards > 0 or me.Slots[2] ~= nil), #me.Cards .. " " .. dbg)
	loadout({ "Fireball", "ElectricFist", "Singularity" })
	local spilled = false
	for _ = 1, 40 do
		local c = LootService.CreateItem("Chest", me.Root.Position + Vector3.new(0, -2, 3), { Tier = 2 }, false)
		LootService.Collect(c, player)
		for _, it in LootService.Items do
			if it.Kind == "Orb" and not it.Counted then spilled = true end
		end
		if spilled then break end
	end
	check("Baú: poder sem espaço no inventário cai como orbe no chão (nada se perde)", spilled)

	-- 5. Altar
	loadout({ "Fireball" })
	Config.Spawn.Respawn.Altar = 1
	local altar = LootService.CreateItem("Altar", me.Root.Position + Vector3.new(0, -2, 4), {}, false)
	ok, why = LootService.Collect(altar, player)
	local rarePower = me.Slots[2] and PowerRegistry.Get(me.Slots[2].Id).Rarity == "Rare"
	local rareCard = false
	for _, c in me.Cards do if c.Rarity == "Rare" then rareCard = true end end
	check("Altar: concede poder raro e carta rara", ok and rarePower and rareCard, ("%s power=%s card=%s"):format(tostring(why), tostring(rarePower), tostring(rareCard)))
	ok, why = LootService.Collect(altar, player)
	check("Altar: entra em recarga e rejeita nova coleta", not ok, why)
	task.wait(1.4)
	check("Altar: reaparece após o tempo configurado", altar.Prompt.Enabled == true and altar.Cooling == false)
	Config.Spawn.Respawn.Altar = origRespawn

	-- 6. Eventos
	loadout({ "Fireball", "ElectricFist", "Singularity" })
	me.Model:PivotTo(CFrame.new(0, 6, 0))
	task.wait(0.3)
	local hp = me.Humanoid.Health
	local crystal = LootService.StrikeMeteor(me.Root.Position - Vector3.new(0, 3, 0))
	check("Meteoro: causa dano ambiental em área (18)", math.abs((hp - me.Humanoid.Health) - 18) < 0.5, hp - me.Humanoid.Health)
	check("Meteoro: deixa um cristal no impacto", crystal and crystal.Model.Parent ~= nil)
	me.Energy = 10; me.EnergyStamp = require(RS.Shared.Utilities.Clock).Now(); me.EnergyBlockedUntil = me.EnergyStamp + 5
	me.Model:PivotTo(CFrame.new(crystal.Base.Position + Vector3.new(0, 3, 3)))
	task.wait(0.1)
	ok = LootService.Collect(crystal, player)
	local xpAny = 0
	for _, s in me.Slots do xpAny += s.XP end
	check("Cristal: +35 de energia, XP de evento e item consumido", ok and me.Energy >= 44 and xpAny > 0 and crystal.Model.Parent == nil, ("energia=%s xp=%s"):format(me.Energy, xpAny))

	LootService.Events.SupplyCapsule(LootService.GetToken())
	local capsule = firstOf("Chest", function(it) return it.Data.Beacon end)
	check("Cápsula: baú raro com sinalizador surge no mapa", capsule ~= nil and capsule.Data.Tier == Config.Events.Capsule.Tier)
	LootService.Events.EnergyCrystals(LootService.GetToken())
	check("Cristais de energia: cluster de 6 surge", count("Crystal") >= Config.Events.Crystals.Count)

	-- 7. Queda de poderes ao morrer
	local d = DevTools.SpawnDummy(me.Root.Position + Vector3.new(0, 0, -30), "TestDummyL1")
	task.wait(0.3)
	PowerService.Equip(d, "Fireball"); PowerService.Equip(d, "ElectricFist")
	local before = count("Orb")
	CombatService.ApplyDamage(d, 60, { Source = me }); CombatService.ApplyDamage(d, 60, { Source = me })
	task.wait(0.4)
	local dropped = {}
	for _, it in LootService.Items do
		if it.Kind == "Orb" and not it.Counted and (it.Data.PowerId == "Fireball" or it.Data.PowerId == "ElectricFist") then dropped[it.Data.PowerId] = true end
	end
	check("Morte: poderes do eliminado viram orbes", dropped.Fireball and dropped.ElectricFist and count("Orb") >= before + 2)

	-- 8. Limpeza
	LootService.Cleanup()
	check("Limpeza: remove todos os itens e interrompe a partida de loot", next(LootService.Items) == nil
		and #workspace.LootItems:GetChildren() == 0 and LootService.IsRunning() == false)

	for _, m in workspace:GetChildren() do
		if m:IsA("Model") and m.Name:match("^TestDummyL") then m:Destroy() end
	end
	loadout({ "Fireball", "ElectricFist", "Singularity" })
	me.Model:PivotTo(CFrame.new(0, 6, 0))
	me.Root.Anchored = false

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
