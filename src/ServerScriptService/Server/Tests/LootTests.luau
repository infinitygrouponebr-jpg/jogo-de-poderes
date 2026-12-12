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
local ConsumableService = require(Server.Loot.ConsumableService)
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
	local origPending = Config.Pending.Seconds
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
	check("Distribuição: gera orbes de poder dentro do limite", orbs > 0 and orbs <= Config.Spawn.MaxActive.Orb, ("orb=%d pontos=%d"):format(orbs, npoints))
	check("Distribuição: não há baús nem altares", chests == 0 and altars == 0, ("baus=%d altares=%d"):format(chests, altars))
	LootService.StartMatch(111, false)
	check("Distribuição: mesma semente reproduz o mesmo mapa", snapshot() == snapA)
	LootService.StartMatch(222, false)
	check("Distribuição: semente diferente muda posições/itens (imprevisível)", snapshot() ~= snapA)

	-- 1b. Marcadores para o mapa (o cliente só vê as orbes próximas por causa do StreamingEnabled)
	local markers = RS:FindFirstChild("LootMarkers")
	local nOrbs, allMarked = 0, markers ~= nil
	for _, it in LootService.Items do
		if it.Kind == "Orb" then
			nOrbs += 1
			local m = markers and markers:FindFirstChild(it.Model.Name)
			if not (m and m:IsA("Vector3Value") and m.Value == it.Position and m:GetAttribute("PowerId") == it.Data.PowerId) then allMarked = false end
		end
	end
	check("Mapa: cada orbe tem um marcador replicado com posição e PowerId", allMarked and nOrbs > 0 and #markers:GetChildren() == nOrbs + count("Crate"),
		("orbes=%d caixas=%d marcadores=%d"):format(nOrbs, count("Crate"), markers and #markers:GetChildren() or -1))

	-- 2. Orbe com slot livre, distância, duplicata
	loadout({ "Fireball" })
	local orb = firstOf("Orb", function(it) return it.Data.PowerId ~= "Fireball" and it.Base.Position.Magnitude > 40 end)
	local far = firstOf("Orb")
	me.Model:PivotTo(CFrame.new(0, 6, 0))
	task.wait(0.1)
	local ok, why = LootService.Collect(orb, player)
	check("Coleta: longe demais é rejeitada (servidor valida distância)", not ok and why == "TooFar", why)
	goTo(orb)
	local pid = orb.Data.PowerId
	ok, why = LootService.Collect(orb, player)
	check("Orbe: servidor expõe Kind/PowerId e a base é invisível (a arte é do cliente)",
		orb.Model:GetAttribute("Kind") == "Orb" and orb.Model:GetAttribute("PowerId") == pid and orb.Base.Transparency == 1)
	check("Orbe: poder equipado no slot livre e orbe removido", ok and me.Slots[2] and me.Slots[2].Id == pid and orb.Model.Parent == nil, why)
	check("Mapa: o marcador some junto com a orbe coletada", markers ~= nil and markers:FindFirstChild(orb.Model.Name) == nil)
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

	-- 3b. Coleta com tempo (segurar F): início, cancelamento por dano, completar cedo demais
	loadout({ "Fireball" })
	local secs = Config.Orb.CollectSeconds
	local function newOrb(id, dist) return LootService.CreateItem("Orb", me.Root.Position + Vector3.new(0, -2, dist or 3), { PowerId = id }, false) end
	local h1 = newOrb("ElectricFist")
	check("Coleta com tempo: o prompt exige segurar F", math.abs(h1.Prompt.HoldDuration - secs) < 0.001 and secs > 0, h1.Prompt.HoldDuration)
	-- alertas do mapa: ReplicatedStorage.LootAlerts (State = Channel / Done / Cancel), na posição da orbe
	local alertsF = RS:FindFirstChild("LootAlerts")
	local function alertsAt(item, state)
		local n = 0
		for _, a in alertsF and alertsF:GetChildren() or {} do
			if a:IsA("Vector3Value") and a.Value == item.Position and a:GetAttribute("State") == state then n += 1 end
		end
		return n
	end
	check("Coleta com tempo: início da segurada abre o canal", LootService.BeginHold(h1, player) and LootService.IsChanneling(me))
	check("Mapa: quem começa a canalizar fica exposto (alerta Channel na posição da orbe)", alertsAt(h1, "Channel") == 1, alertsAt(h1, "Channel"))
	local okEarly, whyEarly = LootService.CompleteHold(h1, player)
	check("Coleta com tempo: completar cedo demais é rejeitado e o orbe fica", not okEarly and whyEarly == "NotHeld" and h1.Model.Parent ~= nil and #me.Slots == 1, whyEarly)
	check("Coleta com tempo: o canal fecha depois do pedido", not LootService.IsChanneling(me))
	check("Mapa: completar cedo demais deixa o alerta como Cancel (some em poucos segundos)", alertsAt(h1, "Cancel") == 1 and alertsAt(h1, "Channel") == 0)
	LootService.BeginHold(h1, player)
	task.wait(secs + 0.1)
	local okHeld, whyHeld = LootService.CompleteHold(h1, player)
	check("Coleta com tempo: segurou o tempo todo e coletou", okHeld and me.Slots[2] and me.Slots[2].Id == "ElectricFist" and h1.Model.Parent == nil, whyHeld)
	check("Mapa: depois da coleta o alerta continua (Done) mesmo sem a orbe", alertsAt(h1, "Done") == 1 and markers:FindFirstChild(h1.Model.Name) == nil, alertsAt(h1, "Done"))

	-- ordem real do motor: HoldEnded chega junto e ANTES do Triggered
	local hr = newOrb("Singularity")
	LootService.BeginHold(hr, player)
	task.wait(secs + 0.1)
	LootService.EndHold(hr, player)
	local okReal = LootService.CompleteHold(hr, player)
	check("Coleta com tempo: HoldEnded antes do Triggered (ordem real do motor) ainda coleta", okReal and me.Slots[3] and me.Slots[3].Id == "Singularity" and hr.Model.Parent == nil)
	loadout({ "Fireball", "ElectricFist" })
	local hq = newOrb("Singularity")
	LootService.BeginHold(hq, player)
	task.wait(secs * 0.4)
	LootService.EndHold(hq, player)
	check("Coleta com tempo: soltar antes do tempo cancela de verdade", not LootService.IsChanneling(me) and not LootService.CompleteHold(hq, player))
	loadout({ "Fireball", "ElectricFist" })

	local h2 = newOrb("Singularity")
	LootService.BeginHold(h2, player)
	task.wait(secs * 0.5)
	CombatService.ApplyDamage(me, 5, {})
	check("Coleta com tempo: dano no meio cancela o canal", not LootService.IsChanneling(me))
	task.wait(secs * 0.7)
	local okHit, whyHit = LootService.CompleteHold(h2, player)
	check("Coleta com tempo: depois do dano o prompt antigo não coleta (tem de segurar de novo)", not okHit and h2.Model.Parent ~= nil and not (me.Slots[3] and me.Slots[3].Id == "Singularity"), whyHit)
	LootService.BeginHold(h2, player)
	task.wait(secs + 0.1)
	check("Coleta com tempo: segurando de novo depois do dano coleta", LootService.CompleteHold(h2, player) and me.Slots[3] and me.Slots[3].Id == "Singularity")

	loadout({ "Fireball" })
	local h3 = newOrb("ElectricFist", 40)
	check("Coleta com tempo: longe demais não abre canal", not LootService.BeginHold(h3, player) and not LootService.IsChanneling(me))
	local h4 = newOrb("ElectricFist")
	LootService.BeginHold(h4, player)
	LootService.EndHold(h4, player)
	check("Coleta com tempo: soltar a tecla fecha o canal", not LootService.IsChanneling(me))
	loadout({ "Fireball", "ElectricFist", "Singularity" })

	-- 4. Eventos
	loadout({ "Fireball", "ElectricFist", "Singularity" })
	me.Model:PivotTo(CFrame.new(0, 6, 0))
	task.wait(0.3)
	local hp = me.Humanoid.Health
	local crystal = LootService.StrikeMeteor(me.Root.Position - Vector3.new(0, 3, 0), true) -- (forçado: o sorteio normal só deixa cristal às vezes)
	check("Meteoro: causa dano ambiental em área (18)", math.abs((hp - me.Humanoid.Health) - 18) < 0.5, hp - me.Humanoid.Health)
	check("Meteoro: deixa um cristal no impacto (quando sorteado)", crystal and crystal.Model.Parent ~= nil)
	me.Energy = 10; me.EnergyStamp = require(RS.Shared.Utilities.Clock).Now(); me.EnergyBlockedUntil = me.EnergyStamp + 5
	me.Model:PivotTo(CFrame.new(crystal.Base.Position + Vector3.new(0, 3, 3)))
	task.wait(0.1)
	ok = LootService.Collect(crystal, player)
	local xpAny = 0
	for _, s in me.Slots do xpAny += s.XP end
	check("Cristal: +35 de energia, XP de evento e item consumido", ok and me.Energy >= 44 and xpAny > 0 and crystal.Model.Parent == nil, ("energia=%s xp=%s"):format(me.Energy, xpAny))

	LootService.Cleanup()
	LootService.StartMatch(555, false) -- (Cleanup apagou os cristais; recomeça limpo)
	LootService.Events.EnergyCrystals(LootService.GetToken())
	local cry = {}
	for _, it in LootService.Items do if it.Kind == "Crystal" then table.insert(cry, it) end end
	check("Cristais de energia: poucos (no máximo Count) e pelo menos 1", #cry >= 1 and #cry <= Config.Events.Crystals.Count, #cry)
	local minGap = math.huge
	for i = 1, #cry do
		for j = i + 1, #cry do
			minGap = math.min(minGap, Vector3.new(cry[i].Position.X - cry[j].Position.X, 0, cry[i].Position.Z - cry[j].Position.Z).Magnitude)
		end
	end
	check("Cristais de energia: nunca colados (afastamento mínimo respeitado)", minGap >= Config.Events.Crystals.MinSpacing, minGap)
	-- meteoro: com chance 0 nunca deixa cristal; com chance 1 só deixa se não houver cristal perto e abaixo do teto
	local origChance = Config.Events.Meteor.CrystalChance
	Config.Events.Meteor.CrystalChance = 0
	local none = LootService.StrikeMeteor(Vector3.new(0, 0, 400))
	check("Meteoro: com chance 0 não deixa cristal", none == nil)
	Config.Events.Meteor.CrystalChance = 1
	local near = LootService.StrikeMeteor(cry[1].Position + Vector3.new(10, 0, 0))
	check("Meteoro: não deixa cristal perto de outro cristal", near == nil)
	local far = LootService.StrikeMeteor(Vector3.new(-900, 0, -900))
	check("Meteoro: deixa cristal quando está longe dos outros", far ~= nil and far.Kind == "Crystal")
	Config.Events.Meteor.CrystalChance = origChance
	for _ = 1, 10 do LootService.StrikeMeteor(Vector3.new(math.random(-1000, 1000), 0, math.random(-1000, 1000)), true) end
	local capBefore = count("Crystal")
	Config.Events.Meteor.CrystalChance = 1
	local capped = LootService.StrikeMeteor(Vector3.new(1100, 0, 1100))
	Config.Events.Meteor.CrystalChance = origChance
	check("Meteoro: respeita o teto de cristais (MaxActive)", capBefore >= Config.Events.Crystals.MaxActive and capped == nil, capBefore)

	-- 4b. Telhados e reposição
	LootService.StartMatch(777, false, 20) -- 20 jogadores: 80 orbes
	local nOrb, nRoof, minD = 0, 0, math.huge
	local list = {}
	for _, it in LootService.Items do
		if it.Kind == "Orb" then
			nOrb += 1
			table.insert(list, it.Position)
			if it.Position.Y > 5 then nRoof += 1 end
		end
	end
	for i = 1, #list do
		for j = i + 1, #list do
			minD = math.min(minD, Vector3.new(list[i].X - list[j].X, 0, list[i].Z - list[j].Z).Magnitude)
		end
	end
	check("Distribuição: 20 jogadores geram 80 orbes", nOrb == 80, nOrb)
	check("Distribuição: parte dos orbes nasce em telhados", nRoof >= 15 and nRoof <= 40, nRoof)
	check("Distribuição: orbes seguem afastados entre si", minD >= Config.Spawn.MinSpacing * 0.49 * 1.0, minD)
	local roofOrb = firstOf("Orb", function(it) return it.Position.Y > 5 end)
	check("Orbe de telhado: fica em cima do telhado (a base flutua 3 studs acima do ponto)", roofOrb and roofOrb.Base.Position.Y > 5, roofOrb and roofOrb.Base.Position.Y)

	local origPer = Config.Resupply.PerAlive
	LootService.StartMatch(888, false)
	local before = count("Orb")
	local made0 = LootService.Resupply() -- 1 jogador vivo e 12 orbes: nada a repor
	check("Reposição: com orbes de sobra na zona não cria nenhum", made0 == 0 and count("Orb") == before, made0)
	Config.Resupply.PerAlive = 1000
	local made = LootService.Resupply()
	Config.Resupply.PerAlive = origPer
	check("Reposição: com poucos orbes cria até Count", made >= 1 and made <= Config.Resupply.Count and count("Orb") == before + made, made)
	LootService.StartMatch(111, false)

	-- 5. Queda de poderes ao morrer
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

	-- 5b. Soltar do inventário: o poder vira orbe nova no chão
	loadout({ "Fireball", "ElectricFist" })
	me.Slots[2].Level = 2; me.Slots[2].XP = 50
	local orbsBefore = 0
	for _ in LootService.Items do orbsBefore += 1 end
	local ok2, why2, dropped = LootService.DropPower(me, 2, "ElectricFist")
	check("Soltar poder: aceito", ok2 == true and dropped ~= nil, why2)
	check("Soltar poder: o slot fica vazio e o outro poder fica", me.Slots[2] == nil and me.Slots[1] ~= nil and me.Slots[1].Id == "Fireball")
	check("Soltar poder: cai uma orbe do poder no chão, perto do jogador",
		dropped ~= nil and dropped.Kind == "Orb" and dropped.Data.PowerId == "ElectricFist" and dropped.Model.Parent ~= nil
		and (dropped.Base.Position - me.Root.Position).Magnitude <= 12, dropped and (dropped.Base.Position - me.Root.Position).Magnitude)
	check("Soltar poder: a orbe é coletável (prompt ligado, nasce livre)", dropped ~= nil and dropped.Prompt.Enabled and not dropped.Claimed and not dropped.Taken)
	local orbsAfter = 0
	for _ in LootService.Items do orbsAfter += 1 end
	check("Soltar poder: só uma orbe nova", orbsAfter == orbsBefore + 1, orbsAfter - orbsBefore)
	if dropped then
		goTo(dropped)
		LootService.Collect(dropped, player)
		check("Soltar poder: pegar a orbe de volta devolve o poder como NOVO (Nv1)", me.Slots[2] ~= nil and me.Slots[2].Id == "ElectricFist" and me.Slots[2].Level == 1)
		check("Soltar poder: a orbe some depois de coletada", dropped.Taken == true)
	end
	local okb, whyb = LootService.DropPower(me, 3, "Fireball")
	check("Soltar poder: slot vazio rejeitado", not okb and whyb == "NoPower", whyb)
	okb, whyb = LootService.DropPower(me, 1, "ElectricFist")
	check("Soltar poder: id que não bate com o slot rejeitado", not okb and whyb == "Mismatch" and me.Slots[1] ~= nil, whyb)
	okb, whyb = LootService.DropPower(me, 1, 123)
	check("Soltar poder: id que não é texto rejeitado", not okb and whyb == "BadPower", whyb)
	okb, whyb = LootService.DropPower(me, 1, nil)
	check("Soltar poder: id nulo rejeitado", not okb and whyb == "BadPower", whyb)
	okb, whyb = LootService.DropPower(me, 9, "Fireball")
	check("Soltar poder: slot 9 rejeitado", not okb and whyb == "BadSlot", whyb)
	me.Casting = { Slot = 1 }
	okb, whyb = LootService.DropPower(me, 1, "Fireball")
	check("Soltar poder: bloqueado durante conjuração", not okb and whyb == "Busy" and me.Slots[1] ~= nil, whyb)
	me.Casting = nil
	local okc, whyc = LootService.DropCard(me, 1)
	check("Soltar carta: desligado por enquanto (Config Drop.Cards)", not okc and whyc == "Disabled", whyc)

	-- 5b. Caixas de suprimentos (cartas e mais)
	local CrateCfg = Config.Crate
	local CardService = require(Server.Cards.CardService)
	local CardsConfig = require(RS.Shared.Config.Cards)
	local ServerStorage = game:GetService("ServerStorage")
	LootService.StartMatch(333, false, 20)
	local crates = {}
	for _, it in LootService.Items do if it.Kind == "Crate" then table.insert(crates, it) end end
	check("Caixas: 20 jogadores geram a quantidade configurada, dentro de Min/Max",
		#crates >= CrateCfg.Spawn.Min and #crates <= CrateCfg.Spawn.Max and #crates == math.clamp(20 * CrateCfg.Spawn.PerPlayer, CrateCfg.Spawn.Min, CrateCfg.Spawn.Max), #crates)
	local minGap, minOrb, roofCrates, bad = math.huge, math.huge, 0, 0
	for i, c in crates do
		if c.Position.Y > 12 then roofCrates += 1 end
		for j = i + 1, #crates do
			minGap = math.min(minGap, Vector3.new(c.Position.X - crates[j].Position.X, 0, c.Position.Z - crates[j].Position.Z).Magnitude)
		end
		for _, it in LootService.Items do
			if it.Kind == "Orb" then
				minOrb = math.min(minOrb, Vector3.new(c.Position.X - it.Position.X, 0, c.Position.Z - it.Position.Z).Magnitude)
			end
		end
	end
	check("Caixas: afastadas entre si (relaxa no máximo 0,7^4 do MinSpacing) e das orbes (MinOrbDistance)",
		minGap >= CrateCfg.Spawn.MinSpacing * 0.7 ^ 4 - 0.01 and minOrb >= CrateCfg.Spawn.MinOrbDistance - 0.01, ("gap=%.0f orb=%.0f"):format(minGap, minOrb))
	check("Caixas: parte vai para telhados (RoofShare)", roofCrates >= 1 and roofCrates <= math.ceil(#crates * CrateCfg.Spawn.RoofShare) + 1,
		("telhado=%d de %d"):format(roofCrates, #crates))
	local sample = crates[1]
	local template = ServerStorage:FindFirstChild("LootCrate")
	check("Caixas: modelo real (Body + Lid), Kind e prompt de segurar F configurados",
		sample.Model:FindFirstChild("Lid") ~= nil and sample.Base.Name == "Body" and sample.Model:GetAttribute("Kind") == "Crate"
			and math.abs(sample.Prompt.HoldDuration - CrateCfg.CollectSeconds) < 1e-3 and sample.Prompt.ActionText == "Abrir" and sample.Prompt.KeyboardKeyCode == Enum.KeyCode.F,
		template and "modelo ok" or "SEM ServerStorage.LootCrate (caixa simples)")
	check("Caixas: o modelo do lugar existe e tem o tamanho configurado (Scale)",
		template ~= nil and math.abs(sample.Base.Size.Z - template.Body.Size.Z * CrateCfg.Scale) < 0.05, template and sample.Base.Size.Z)
	for _, c in crates do
		local cf, size = c.Model:GetBoundingBox()
		local below = workspace:Raycast(Vector3.new(c.Position.X, cf.Position.Y - size.Y / 2 + 2, c.Position.Z), Vector3.new(0, -8, 0))
		if not below or math.abs(below.Position.Y - (cf.Position.Y - size.Y / 2)) > 1.2 then bad += 1 end
	end
	check("Caixas: todas apoiadas no chão ou telhado (sem flutuar nem afundar)", bad == 0, ("%d de %d fora"):format(bad, #crates))
	local mk = RS.LootMarkers:FindFirstChild(sample.Model.Name)
	check("Caixas: marcador no mapa com Kind = Crate", mk ~= nil and mk:GetAttribute("Kind") == "Crate" and mk.Value == sample.Position)

	-- sorteio do conteúdo: taxas configuráveis e reproduzível
	local function tally(seed, n)
		local r, t = Random.new(seed), { Card = 0, Fragment = 0, Energy = 0, Heal = 0, total = 0, Common = 0, Rare = 0, Epic = 0, cards = 0 }
		for _ = 1, n do
			for _, entry in LootService.RollCrate(r) do
				t[entry.Type] += 1
				t.total += 1
				if entry.Type == "Card" then
					t[entry.Rarity] += 1
					t.cards += 1
					if not CardsConfig.Cards[entry.CardId] then t.badCard = true end
				end
			end
		end
		return t
	end
	local t1, t2 = tally(77, 20000), tally(77, 20000)
	local wsum = 0
	for _, w in CrateCfg.Contents.Weights do wsum += w end
	local okRates = true
	for kind, w in CrateCfg.Contents.Weights do
		if math.abs(t1[kind] / t1.total - w / wsum) > 0.02 then okRates = false end
	end
	check("Caixas: taxa de cada conteúdo segue Contents.Weights (±2%, 20000 caixas)", okRates,
		("carta=%.3f frag=%.3f energia=%.3f vida=%.3f"):format(t1.Card / t1.total, t1.Fragment / t1.total, t1.Energy / t1.total, t1.Heal / t1.total))
	local rsum = 0
	for _, w in CrateCfg.CardRarityWeights do rsum += w end
	local okRar = true
	for r, w in CrateCfg.CardRarityWeights do
		if math.abs(t1[r] / t1.cards - w / rsum) > 0.02 then okRar = false end
	end
	check("Caixas: raridade das cartas segue CardRarityWeights e só sai carta que existe", okRar and not t1.badCard,
		("comum=%.3f rara=%.3f épica=%.3f"):format(t1.Common / t1.cards, t1.Rare / t1.cards, t1.Epic / t1.cards))
	check("Caixas: mesma semente, mesmo sorteio", t1.Card == t2.Card and t1.Heal == t2.Heal and t1.Epic == t2.Epic and t1.total == t2.total)
	check("Caixas: de Rolls.Min a Rolls.Max coisas por caixa",
		t1.total / 20000 >= CrateCfg.Rolls.Min and t1.total / 20000 <= CrateCfg.Rolls.Max, t1.total / 20000)

	-- abrir: servidor valida distância, entrega o que entra direto, a tampa levanta e não abre duas vezes
	loadout({ "Fireball" })
	me.Humanoid.Health = 40
	me.Energy = 10
	me.EnergyStamp = require(RS.Shared.Utilities.Clock).Now()
	local c1 = crates[1]
	me.Model:PivotTo(CFrame.new(0, 6, 0))
	task.wait(0.1)
	local okFar, whyFar = LootService.Collect(c1, player)
	check("Caixa: longe demais é rejeitada", not okFar and whyFar == "TooFar", whyFar)
	goTo(c1)
	c1.Data.Contents = { { Type = "Card", CardId = "Vitality", Rarity = "Rare" }, { Type = "Card", CardId = "Agility", Rarity = "Epic" },
		{ Type = "Energy" }, { Type = "Heal" } }
	local lid = c1.Model:FindFirstChild("Lid")
	local hx = lid.Size.X / 2
	local edgeBefore = lid.CFrame:PointToWorldSpace(Vector3.new(hx, 0, 0)).Y
	local cardsBefore, hpBefore = #me.Cards, me.Humanoid.Health
	local activeBefore = count("Crate")
	local okOpen, whyOpen = LootService.Collect(c1, player)
	check("Caixa: abrir NÃO entrega a carta direto (ela sai física da caixa)", okOpen and #me.Cards == cardsBefore, whyOpen)
	check("Caixa: vida e energia NÃO são aplicadas direto (saem como consumíveis)",
		EntityService.GetEnergy(me) < 10 + Config.Consumables.Kinds.Energy.Amount - 10 and me.Humanoid.Health <= hpBefore + 0.5,
		("energia=%.0f vida=%.0f"):format(EntityService.GetEnergy(me), me.Humanoid.Health))
	check("Caixa: sai do loot (item, prompt e marcador), e a contagem cai",
		LootService.Items[c1.Model] == nil and not c1.Prompt.Enabled and RS.LootMarkers:FindFirstChild(c1.Model.Name) == nil and count("Crate") == activeBefore - 1)
	task.wait(0.7)
	local edgeAfter = lid.CFrame:PointToWorldSpace(Vector3.new(hx, 0, 0)).Y
	check("Caixa: a tampa levanta ao abrir (a borda livre sobe)", edgeAfter > edgeBefore + hx, ("%.2f -> %.2f"):format(edgeBefore, edgeAfter))
	check("Caixa: não abre duas vezes", select(2, LootService.Collect(c1, player)) == "Unavailable")

	-- cartas físicas: caem em volta da caixa, apoiadas, com os dados da carta, e só dá para pegar depois do salto
	local cardItems = {}
	for _, it in LootService.Items do if it.Kind == "Card" then table.insert(cardItems, it) end end
	check("Cartas: as 2 cartas sorteadas viraram 2 itens físicos (Kind Card)", #cardItems == 2, #cardItems)
	local vit, agi
	for _, it in cardItems do
		if it.Data.CardId == "Vitality" then vit = it elseif it.Data.CardId == "Agility" then agi = it end
	end
	check("Cartas: guardam carta e raridade sorteadas (Vitalidade Rara, Agilidade Épica)",
		vit ~= nil and vit.Data.Rarity == "Rare" and vit.Model:GetAttribute("Rarity") == "Rare" and vit.Model:GetAttribute("CardId") == "Vitality"
			and agi ~= nil and agi.Data.Rarity == "Epic" and agi.Model:GetAttribute("Rarity") == "Epic")
	local dropCfg = CrateCfg.CardDrop
	local nearOk, groundOk = true, true
	for _, it in cardItems do
		local d = Vector3.new(it.Position.X - c1.Position.X, 0, it.Position.Z - c1.Position.Z).Magnitude
		if d < dropCfg.MinRadius - 0.1 or d > dropCfg.MaxRadius + 0.1 then nearOk = false end
		local g = workspace:Raycast(it.Position + Vector3.new(0, 1, 0), Vector3.new(0, -3, 0))
		if not g or math.abs(g.Position.Y - it.Position.Y) > 0.6 then groundOk = false end
		if math.abs(it.Base.Position.Y - it.Position.Y - dropCfg.Hover) > 0.01 then groundOk = false end
	end
	check("Cartas: caem em volta da caixa (MinRadius a MaxRadius)", nearOk)
	check("Cartas: apoiadas na superfície e flutuando Hover acima dela", groundOk)
	check("Cartas: vêm com origem (From) e instante (Born) para o salto no cliente",
		typeof(vit.Model:GetAttribute("From")) == "Vector3" and typeof(vit.Model:GetAttribute("Born")) == "number")
	check("Cartas: prompt 'Pegar' com F e sem segurar; desligado durante o salto", vit.Prompt.ActionText == "Pegar"
		and vit.Prompt.HoldDuration == 0 and vit.Prompt.KeyboardKeyCode == Enum.KeyCode.F and not vit.Prompt.Enabled)
	task.wait(dropCfg.PopSeconds + 0.15)
	check("Cartas: o prompt liga quando o salto termina", vit.Prompt.Enabled and agi.Prompt.Enabled)

	-- consumíveis físicos: a vida e a energia sorteadas saem da caixa do mesmo jeito que as cartas
	local CC = Config.Consumables
	local capHealth, capEnergy, nCaps = nil, nil, 0
	for _, it in LootService.Items do
		if it.Kind == "Capsule" then
			nCaps += 1
			if it.Data.CapsuleKind == "Health" then capHealth = it elseif it.Data.CapsuleKind == "Energy" then capEnergy = it end
		end
	end
	check("Consumíveis: o de vida e o de energia sorteados viraram 2 itens físicos (Kind Capsule)", nCaps == 2 and capHealth ~= nil and capEnergy ~= nil, nCaps)
	check("Consumíveis: atributos para o cliente (Kind, CapsuleKind, From, Born) e flutuam Hover acima do chão",
		capHealth.Model:GetAttribute("Kind") == "Capsule" and capHealth.Model:GetAttribute("CapsuleKind") == "Health"
			and typeof(capHealth.Model:GetAttribute("From")) == "Vector3" and typeof(capHealth.Model:GetAttribute("Born")) == "number"
			and math.abs(capHealth.Base.Position.Y - capHealth.Position.Y - CC.Hover) < 0.01)
	check("Consumíveis: prompt 'Pegar' com F, sem segurar, ligado depois do salto", capHealth.Prompt.ActionText == "Pegar" and capHealth.Prompt.HoldDuration == 0
		and capHealth.Prompt.KeyboardKeyCode == Enum.KeyCode.F and capHealth.Prompt.Enabled)
	local capDist = Vector3.new(capHealth.Position.X - c1.Position.X, 0, capHealth.Position.Z - c1.Position.Z).Magnitude
	check("Consumíveis: caem em volta da caixa (MinRadius a MaxRadius)", capDist >= dropCfg.MinRadius - 0.1 and capDist <= dropCfg.MaxRadius + 0.1, capDist)

	-- pegar e guardar na mochila (slots 1 e 2), empilhar até MaxStack
	me.Model:PivotTo(CFrame.new(0, 6, 0))
	task.wait(0.1)
	local okFarCap, whyFarCap = LootService.Collect(capHealth, player)
	check("Consumível: longe demais é rejeitada", not okFarCap and whyFarCap == "TooFar", whyFarCap)
	goTo(capHealth)
	local okCapH = LootService.Collect(capHealth, player)
	goTo(capEnergy)
	local okCapE = LootService.Collect(capEnergy, player)
	check("Consumível: pegar guarda na mochila (vida no slot 1, energia no slot 2) e o item some do chão",
		okCapH and okCapE and me.Consumables[1] and me.Consumables[1].Kind == "Health" and me.Consumables[1].Count == 1
			and me.Consumables[2] and me.Consumables[2].Kind == "Energy" and LootService.Items[capHealth.Model] == nil and LootService.Items[capEnergy.Model] == nil)
	ConsumableService.Grant(me, "Health")
	ConsumableService.Grant(me, "Health")
	local _, slotFull = ConsumableService.Grant(me, "Health")
	check("Consumível: empilha até MaxStack e a seguinte vai para um slot livre", me.Consumables[1].Count == CC.MaxStack and slotFull == 3 and me.Consumables[3].Kind == "Health",
		me.Consumables[1].Count)
	check("Consumível: o estado vai para o cliente (StateSync) sem passar de Slots", CC.Slots == 4 and ConsumableService.Count(me, "Health") == CC.MaxStack + 1)

	-- usar: leva UseSeconds, uma de cada vez, o efeito vem no fim e consome 1
	me.Humanoid.Health = 40
	me.Energy = 10
	me.EnergyStamp = require(RS.Shared.Utilities.Clock).Now()
	local okUse = ConsumableService.Use(player, 1)
	local okBusy, whyBusy = ConsumableService.Use(player, 2)
	check("Consumível: usar começa o consumo (e só uma por vez)", okUse == true and not okBusy and whyBusy == "Busy", whyBusy)
	check("Consumível: o efeito não vem de imediato (leva UseSeconds)", me.Humanoid.Health < 41 and me.Consumables[1].Count == CC.MaxStack)
	task.wait(CC.UseSeconds + 0.2)
	check("Consumível de vida: cura o valor configurado no fim e gasta 1", me.Humanoid.Health >= 40 + CC.Kinds.Health.Amount - 0.5 and me.Consumables[1].Count == CC.MaxStack - 1,
		("vida=%.0f count=%d"):format(me.Humanoid.Health, me.Consumables[1] and me.Consumables[1].Count or -1))
	local okUseE = ConsumableService.Use(player, 2)
	task.wait(CC.UseSeconds + 0.2)
	check("Consumível de energia: recarrega o valor configurado e o slot esvazia", okUseE and EntityService.GetEnergy(me) >= 10 + CC.Kinds.Energy.Amount - 0.5 and me.Consumables[2] == nil,
		EntityService.GetEnergy(me))
	me.Humanoid.Health = me.Humanoid.MaxHealth
	local okFullHp, whyFullHp = ConsumableService.Use(player, 1)
	check("Consumível: vida cheia recusa (não gasta à toa)", not okFullHp and whyFullHp == "Full" and me.Consumables[1].Count == CC.MaxStack - 1, whyFullHp)
	local okEmpty, whyEmpty = ConsumableService.Use(player, 2)
	local okBad, whyBad = ConsumableService.Use(player, 9)
	check("Consumível: slot vazio e slot inválido recusados", not okEmpty and whyEmpty == "Empty" and not okBad and whyBad == "BadSlot")
	local swapped = ConsumableService.Swap(me, 1, 2)
	check("Consumível: trocar de lugar muda a tecla (slot vazio também)", swapped and me.Consumables[1] == nil and me.Consumables[2] and me.Consumables[2].Kind == "Health")
	check("Consumível: troca inválida recusada", not ConsumableService.Swap(me, 1, 1) and not ConsumableService.Swap(me, 0, 2) and not ConsumableService.Swap(me, 1, 9))
	EntityService.ResetMatchState(me)
	check("Consumível: reiniciar a partida esvazia a mochila de consumíveis", next(me.Consumables) == nil)

	-- pegar a carta
	me.Model:PivotTo(CFrame.new(0, 6, 0))
	task.wait(0.1)
	local okF, whyF = LootService.Collect(vit, player)
	check("Carta: longe demais é rejeitada", not okF and whyF == "TooFar", whyF)
	goTo(vit)
	local okC = LootService.Collect(vit, player)
	local got = me.Cards[#me.Cards]
	check("Carta: pegar entrega a carta certa (Vitalidade Rara) e conta nas estatísticas",
		okC and #me.Cards == cardsBefore + 1 and got and got.Id == "Vitality" and got.Rarity == "Rare")
	check("Carta: o item some do mapa depois de pega e não pega duas vezes",
		LootService.Items[vit.Model] == nil and vit.Model.Parent == nil and select(2, LootService.Collect(vit, player)) == "Unavailable")

	-- cartas cheias: a carta fica no chão (e vale de novo quando abre espaço)
	for _ = #me.Cards + 1, CardsConfig.MaxCards do CardService.Grant(me, "Vitality", "Common") end
	goTo(agi)
	local okFull, whyFull = LootService.Collect(agi, player)
	check("Carta: com as cartas cheias não pega, avisa e a carta fica no chão",
		not okFull and whyFull == "Full" and LootService.Items[agi.Model] ~= nil and agi.Model.Parent ~= nil and #me.Cards == CardsConfig.MaxCards, whyFull)
	CardService.Discard(me, me.Cards[1].Uid)
	local okAfter = LootService.Collect(agi, player)
	check("Carta: abrindo espaço (descartar uma), a carta do chão pode ser pega", okAfter and me.Cards[#me.Cards].Id == "Agility" and me.Cards[#me.Cards].Rarity == "Epic")

	-- fragmento sem poder para evoluir vira energia (Fallback)
	loadout({})
	me.Energy = 5
	me.EnergyStamp = require(RS.Shared.Utilities.Clock).Now()
	local c2 = crates[2]
	goTo(c2)
	c2.Data.Contents = { { Type = "Fragment" } }
	local okFrag = LootService.Collect(c2, player)
	task.wait(CrateCfg.CardDrop.Delay + 0.25)
	local fbCapsule = false
	for _, it in LootService.Items do
		if it.Kind == "Capsule" and it.Data.CapsuleKind == "Energy" then fbCapsule = true end
	end
	check("Caixa: fragmento sem poder para evoluir vira um consumível de energia", okFrag and fbCapsule)
	EntityService.ResetMatchState(me)

	-- segurar F (mesmo canal da orbe): cedo demais não vale, depois do tempo abre
	loadout({ "Fireball" })
	local c3 = crates[3]
	goTo(c3)
	c3.Data.Contents = { { Type = "Heal" } }
	check("Caixa: segurar F inicia o canal (alerta no mapa)", LootService.BeginHold(c3, player) == true and LootService.IsChanneling(me))
	-- a caixa vira para o jogador: a face livre da tampa (+X local) aponta para ele, em qualquer giro de partida
	do
		local lid3 = c3.Model:FindFirstChild("Lid")
		task.wait(0.35)
		local toMe = me.Root.Position - c3.Model:GetBoundingBox().Position
		toMe = Vector3.new(toMe.X, 0, toMe.Z).Unit
		local face = lid3.CFrame.RightVector
		face = Vector3.new(face.X, 0, face.Z).Unit
		check("Caixa: ao abrir, vira a tampa para o jogador (+X aponta para ele)", face:Dot(toMe) > 0.98,
			("dot %.3f face %s toMe %s"):format(face:Dot(toMe), tostring(face), tostring(toMe)))
	end
	local okEarly, whyEarly = LootService.CompleteHold(c3, player)
	check("Caixa: completar antes do tempo é rejeitado", not okEarly and whyEarly == "NotHeld", whyEarly)
	LootService.BeginHold(c3, player)
	task.wait(CrateCfg.CollectSeconds + 0.1)
	local okHeld = LootService.CompleteHold(c3, player)
	check("Caixa: segurando o tempo todo abre", okHeld == true and LootService.Items[c3.Model] == nil)
	check("Caixa: o canal termina ao abrir", not LootService.IsChanneling(me))

	-- Cleanup remove as abertas também
	LootService.Cleanup()
	task.wait(0.1)

	-- 6. Limpeza
	LootService.Cleanup()
	check("Limpeza: remove todos os itens e interrompe a partida de loot", next(LootService.Items) == nil
		and #workspace.LootItems:GetChildren() == 0 and LootService.IsRunning() == false)
	check("Limpeza: remove todos os marcadores do mapa", markers ~= nil and #markers:GetChildren() == 0)
	check("Limpeza: remove todos os alertas do mapa", alertsF ~= nil and #alertsF:GetChildren() == 0)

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
