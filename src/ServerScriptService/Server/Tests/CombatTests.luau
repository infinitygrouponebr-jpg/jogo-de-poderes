-- Testes de integração do servidor. Rodar em playtest (datamodel Server):
--   print(require(game.ServerScriptService.Server.Tests.CombatTests).RunAll())
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local Balance = require(RS.Shared.Config.Balance)
local Validate = require(RS.Shared.Utilities.Validate)
local Clock = require(RS.Shared.Utilities.Clock)
local Server = SSS.Server
local EntityService = require(Server.Combat.EntityService)
local CombatService = require(Server.Combat.CombatService)
local StatusService = require(Server.Combat.StatusService)
local PowerService = require(Server.Powers.PowerService)
local ProjectileService = require(Server.Combat.ProjectileService)
local RateLimiter = require(Server.AntiExploit.RateLimiter)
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

	local function setLoadout(list)
		me.Slots = {}
		for _, id in list do PowerService.Equip(me, id) end
	end
	local function slotOf(id: string)
		for i = 1, 3 do if me.Slots[i] and me.Slots[i].Id == id then return i end end
	end
	local function reset()
		me.Energy = me.EnergyMax; me.EnergyStamp = Clock.Now(); me.EnergyBlockedUntil = 0
		me.LastCastAt = 0; me.Casting = nil; me.MobilityLog = {}; me.DefenseLockedUntil = 0; me.Shield = nil
		me.Status = {}; me.ControlImmuneUntil = 0; me.StaggerImmuneUntil = 0; me.DR = { Count = 0, WindowEnd = 0 }
		StatusService.Refresh(me)
		for _, s in me.Slots do s.ReadyAt = 0 end
		me.Humanoid.Health = me.Humanoid.MaxHealth
	end
	local function placeDummy(offset: Vector3, name: string)
		local pos = me.Root.Position + offset
		local d = DevTools.SpawnDummy(pos, name)
		task.wait(0.3)
		return d
	end
	local function aimAt(e)
		return (e.Root.Position - me.Root.Position).Unit
	end

	-- 1. Inventário
	setLoadout({ "Fireball", "ElectricFist", "Singularity" })
	check("Inventário: 3 poderes equipados", slotOf("Fireball") and slotOf("ElectricFist") and slotOf("Singularity"))
	local ok, why = PowerService.Equip(me, "Fireball")
	check("Inventário: duplicata rejeitada", not ok and why == "Duplicate", why)
	local spare = TestEnv.AddPower("TestePoderA") -- poder falso: o jogo tem só 3 poderes
	ok, why = PowerService.Equip(me, spare)
	check("Inventário: 4º poder rejeitado (cheio)", not ok and why == "Full", why)
	ok, why = PowerService.Equip(me, "Inexistente", 1)
	check("Inventário: poder desconhecido rejeitado", not ok and why == "UnknownPower", why)
	ok, why = PowerService.Equip(me, spare, 7)
	check("Inventário: slot inválido rejeitado", not ok, why)

	-- 1b. Trocar poderes de slot (a tecla acompanha o slot: Q/E/R = 1/2/3)
	setLoadout({ "Fireball", "ElectricFist", "Singularity" })
	me.Slots[1].Level = 2; me.Slots[1].ReadyAt = 123
	local s1, s2 = me.Slots[1], me.Slots[2]
	ok, why = PowerService.SwapSlots(me, 1, 2)
	check("Troca de slot: 1↔2 aceita", ok == true, why)
	check("Troca de slot: poderes trocaram de lugar", me.Slots[1] == s2 and me.Slots[2] == s1 and me.Slots[1].Id == "ElectricFist" and me.Slots[2].Id == "Fireball")
	check("Troca de slot: nível e recarga acompanham o poder", me.Slots[2].Level == 2 and me.Slots[2].ReadyAt == 123)
	PowerService.SwapSlots(me, 1, 2)
	check("Troca de slot: trocar de novo desfaz", me.Slots[1].Id == "Fireball" and me.Slots[2].Id == "ElectricFist" and me.Slots[3].Id == "Singularity")
	ok, why = PowerService.SwapSlots(me, 2, 2)
	check("Troca de slot: mesmo slot rejeitado", not ok and why == "BadSlot", why)
	ok, why = PowerService.SwapSlots(me, 0, 2)
	check("Troca de slot: slot 0 rejeitado", not ok and why == "BadSlot", why)
	ok, why = PowerService.SwapSlots(me, 1, 4)
	check("Troca de slot: slot 4 rejeitado", not ok and why == "BadSlot", why)
	ok, why = PowerService.SwapSlots(me, 1.5, 2)
	check("Troca de slot: número quebrado rejeitado", not ok and why == "BadSlot", why)
	ok, why = PowerService.SwapSlots(me, 0 / 0, 2)
	check("Troca de slot: NaN rejeitado", not ok and why == "BadSlot", why)
	ok, why = PowerService.SwapSlots(me, "1", 2)
	check("Troca de slot: texto rejeitado", not ok and why == "BadSlot", why)
	me.Slots[3] = nil
	ok = PowerService.SwapSlots(me, 1, 3)
	check("Troca de slot: com slot vazio move o poder", ok and me.Slots[1] == nil and me.Slots[3] ~= nil and me.Slots[3].Id == "Fireball")
	me.Casting = { Slot = 2 }
	ok, why = PowerService.SwapSlots(me, 2, 3)
	check("Troca de slot: bloqueada durante conjuração", not ok and why == "Busy" and me.Slots[2].Id == "ElectricFist", why)
	me.Casting = nil
	me.PendingUpgrade = { Slot = 2, Level = 2 }
	PowerService.SwapSlots(me, 2, 3)
	check("Troca de slot: evolução pendente acompanha o poder", me.PendingUpgrade.Slot == 3)
	me.PendingUpgrade = nil
	setLoadout({ "Fireball", "ElectricFist", "Singularity" })

	-- 1c. Tirar poder do slot
	ok, why = PowerService.RemoveSlot(me, 0, nil)
	check("Tirar poder do slot: slot 0 rejeitado", not ok and why == "BadSlot", why)
	ok, why = PowerService.RemoveSlot(me, 2.5, nil)
	check("Tirar poder do slot: slot quebrado rejeitado", not ok and why == "BadSlot", why)
	ok, why = PowerService.RemoveSlot(me, 2, "Fireball")
	check("Tirar poder do slot: id diferente do slot rejeitado", not ok and why == "Mismatch" and me.Slots[2] ~= nil, why)
	me.Casting = { Slot = 1 }
	ok, why = PowerService.RemoveSlot(me, 2, "ElectricFist")
	check("Tirar poder do slot: bloqueado durante conjuração", not ok and why == "Busy" and me.Slots[2] ~= nil, why)
	me.Casting = nil
	me.PendingUpgrade = { Slot = 2, Level = 2 }
	ok, why = PowerService.RemoveSlot(me, 2, "ElectricFist")
	check("Tirar poder do slot: aceito, slot fica vazio", ok == true and me.Slots[2] == nil and me.Slots[1].Id == "Fireball" and me.Slots[3].Id == "Singularity", why)
	check("Tirar poder do slot: evolução pendente do slot some", me.PendingUpgrade == nil)
	ok, why = PowerService.RemoveSlot(me, 2, nil)
	check("Tirar poder do slot: slot vazio rejeitado", not ok and why == "NoPower", why)
	ok = PowerService.Equip(me, "ElectricFist")
	check("Tirar poder do slot: o poder pode ser pego de novo no slot livre", ok == true and me.Slots[2] ~= nil and me.Slots[2].Id == "ElectricFist" and me.Slots[2].Level == 1)
	setLoadout({ "Fireball", "ElectricFist", "Singularity" })

	-- 2. Validação de cast e projétil
	reset()
	local fire, dash, barrier = slotOf("Fireball"), slotOf("ElectricFist"), slotOf("Singularity")
	local dummy = placeDummy(Vector3.new(0, 0, -30) , "TestDummy1")
	check("Dummy registrado como entidade", dummy ~= nil)
	-- mira em linha reta para o dummy, independentemente de para onde o personagem olha
	local aim = aimAt(dummy)

	me.Energy = 5; me.EnergyStamp = Clock.Now()
	ok, why = PowerService.TryCast(me, fire, aim)
	check("Cast: energia insuficiente rejeitado", not ok and why == "Energy", why)

	reset()
	ok, why = PowerService.TryCast(me, fire, aim, me.Root.Position + Vector3.new(500, 0, 0))
	check("Cast: origem falsificada rejeitada", not ok and why == "BadOrigin", why)

	reset()
	local hpBefore = dummy.Humanoid.Health
	ok, why = PowerService.TryCast(me, fire, aim)
	check("Cast: Projétil de Fogo aceito", ok, why)
	ok, why = PowerService.TryCast(me, fire, aim)
	check("Cast: segundo cast imediato rejeitado", not ok and (why == "GlobalCooldown" or why == "Cooldown" or why == "Busy"), why)
	task.wait(1.5)
	local dealt = hpBefore - dummy.Humanoid.Health
	check("Projétil: dano do servidor aplicado (22)", math.abs(dealt - 22) < 0.5, dealt)
	check("Projétil: removido após o impacto", ProjectileService.ActiveCount() == 0, ProjectileService.ActiveCount())
	task.wait(0.4)
	ok, why = PowerService.TryCast(me, fire, aim)
	check("Cast: recarga (3.5s) bloqueia", not ok and why == "Cooldown", why)
	reset(); me.Slots[3] = nil
	ok, why = PowerService.TryCast(me, 3, aim)
	check("Cast: slot vazio rejeitado", not ok and why == "NoPower", why)
	setLoadout({ "Fireball", "ElectricFist", "Singularity" })
	fire, dash, barrier = slotOf("Fireball"), slotOf("ElectricFist"), slotOf("Singularity")

	-- 3. Escudo, resistência e teto de dano
	dummy.Humanoid.Health = dummy.Humanoid.MaxHealth
	dummy.Shield = { Amount = 40, Until = Clock.Now() + 5 }
	CombatService.ApplyDamage(dummy, 30, { Source = me })
	check("Escudo absorve dano (30 < 40)", dummy.Humanoid.Health == dummy.Humanoid.MaxHealth and dummy.Shield.Amount == 10, dummy.Shield and dummy.Shield.Amount)
	CombatService.ApplyDamage(dummy, 30, { Source = me })
	check("Escudo quebra e vaza o restante (20)", math.abs((dummy.Humanoid.MaxHealth - dummy.Humanoid.Health) - 20) < 0.01 and dummy.Shield == nil, dummy.Humanoid.Health)
	dummy.Humanoid.Health = dummy.Humanoid.MaxHealth
	dummy.Resist = 0.9
	CombatService.ApplyDamage(dummy, 50, { Source = me })
	check("Resistência limitada ao teto (20%) → 40 de dano", math.abs((dummy.Humanoid.MaxHealth - dummy.Humanoid.Health) - 40) < 0.01, dummy.Humanoid.Health)
	dummy.Resist = 0
	dummy.Humanoid.Health = dummy.Humanoid.MaxHealth
	CombatService.ApplyDamage(dummy, 9999, { Source = me })
	check("Dano máximo por golpe respeitado (60)", math.abs((dummy.Humanoid.MaxHealth - dummy.Humanoid.Health) - 60) < 0.01, dummy.Humanoid.Health)
	check("Dano negativo/NaN/autodano ignorado", CombatService.ApplyDamage(dummy, -5, {}) == 0 and CombatService.ApplyDamage(dummy, 0 / 0, {}) == 0 and CombatService.ApplyDamage(me, 10, { Source = me }) == 0)

	-- 4. Controle: DR, imunidade e teto
	local d3 = placeDummy(Vector3.new(15, 0, 0), "TestDummy2")
	local a = StatusService.ApplyControl(d3, "Root", 1.5)
	local b = StatusService.ApplyControl(d3, "Root", 1.5)
	check("Controle: 1ª aplicação integral (1.5s)", math.abs(a - 1.5) < 0.01, a)
	check("Controle: reaplicação imediata ignorada (imunidade)", b == 0, b)
	check("Controle: alvo preso não anda (WalkSpeed 0)", d3.Humanoid.WalkSpeed == 0, d3.Humanoid.WalkSpeed)
	d3.ControlImmuneUntil = 0; d3.Status = {}
	local c = StatusService.ApplyControl(d3, "Root", 1.5)
	d3.ControlImmuneUntil = 0; d3.Status = {}
	local dd = StatusService.ApplyControl(d3, "Root", 1.5)
	check("Controle: DR reduz 2ª e 3ª (0.75 / 0.375)", math.abs(c - 0.75) < 0.01 and math.abs(dd - 0.375) < 0.01, c .. "/" .. dd)
	d3.ControlImmuneUntil = 0; d3.DR = { Count = 0, WindowEnd = 0 }
	local e5 = StatusService.ApplyControl(d3, "Stun", 10)
	check("Controle: duração máxima absoluta (2s)", math.abs(e5 - Balance.Control.MaxDuration) < 0.01, e5)
	d3.Status = {}; StatusService.Refresh(d3)
	check("Controle: velocidade restaurada ao fim", d3.Humanoid.WalkSpeed == Balance.Movement.WalkSpeed, d3.Humanoid.WalkSpeed)

	-- 5. Interrupção (Singularidade) e dano ao fim da conjuração (Projétil de Fogo)
	reset()
	d3.Humanoid.Health = d3.Humanoid.MaxHealth
	local hpD = d3.Humanoid.Health
	ok, why = PowerService.TryCast(me, barrier, aimAt(d3))
	check("Conjuração: Singularidade inicia cast (0.7s)", ok and me.Casting ~= nil, why)
	StatusService.ApplyControl(me, "Stagger", 0.3)
	check("Conjuração: Stagger interrompe o cast", me.Casting == nil)
	task.wait(1.2)
	check("Conjuração: interrompida não causa dano", d3.Humanoid.Health == hpD, d3.Humanoid.Health)
	reset()
	ok, why = PowerService.TryCast(me, fire, aimAt(d3))
	task.wait(1.4)
	local sd = hpD - d3.Humanoid.Health
	check("Projétil de Fogo: dano ao fim da conjuração (0.5s)", sd > 0, sd)
	setLoadout({ "Fireball", "ElectricFist", "Singularity" })

	-- 6. Reflexão
	reset()
	dummy.Humanoid.Health = dummy.Humanoid.MaxHealth; dummy.Shield = nil
	dummy.ReflectUntil = Clock.Now() + 5; dummy.ReflectMult = 1
	local myBefore = me.Humanoid.Health
	ok, why = PowerService.TryCast(me, fire, aimAt(dummy))
	task.wait(2.2)
	check("Reflexão: dummy não recebe dano", dummy.Humanoid.Health == dummy.Humanoid.MaxHealth, dummy.Humanoid.Health)
	check("Reflexão: projétil volta ao atirador (22)", myBefore - me.Humanoid.Health >= 20, ("%s hp=%s"):format(tostring(why), myBefore - me.Humanoid.Health))
	dummy.ReflectUntil = 0

	-- 7. Controle
	setLoadout({ "Fireball", "ElectricFist", "Singularity" })
	reset()
	ok, why = PowerService.TryCast(me, barrier, Vector3.new(1, 0, 0))
	check("Controle: Singularidade conjurada", ok, why)

	-- 8. Evolução de poderes: validação das escolhas
	reset()
	ok, why = PowerService.SetLevel(me, fire, 3, nil)
	check("Evolução: pular nível rejeitado", not ok and why == "BadLevel", why)
	ok, why = PowerService.SetLevel(me, fire, 2, "Hack")
	check("Evolução: escolha inválida rejeitada", not ok and why == "BadChoice", why)
	ok, why = PowerService.SetLevel(me, fire, 2, "Far")
	check("Evolução: Fogo Nv2 com escolha Far (alcance 70 → 91)", ok and math.abs(me.Slots[fire].Stats.Range - 91) < 0.01, why)
	setLoadout({ "Fireball", "ElectricFist", "Singularity" })

	-- 9. Rate limit e validação
	local blocked = false
	for _ = 1, 30 do if not RateLimiter.Check(player, "CastPower") then blocked = true end end
	check("Rate limit: spam de CastPower é bloqueado", blocked)
	check("Validate: NaN/inf/tipos inválidos rejeitados",
		not Validate.IsInt(0 / 0, 1, 3) and not Validate.IsInt(2.5, 1, 3) and not Validate.IsInt("1", 1, 3)
		and not Validate.IsFiniteVector3(Vector3.new(0 / 0, 0, 0)) and not Validate.IsFiniteVector3({}) and Validate.IsFiniteVector3(Vector3.one))

	-- 10. Eliminação com crédito
	local killed = nil
	local conn = CombatService.Eliminated:Connect(function(victim, killer, powerId) killed = { victim, killer, powerId } end)
	local d4 = placeDummy(Vector3.new(-10, 0, 0), "TestDummy4")
	CombatService.ApplyDamage(d4, 60, { Source = me, PowerId = "Fireball" })
	CombatService.ApplyDamage(d4, 60, { Source = me, PowerId = "Fireball" })
	task.wait(0.3)
	check("Eliminação: crédito ao autor + poder", killed ~= nil and killed[2] == me and killed[3] == "Fireball")
	conn.Disconnect()

	-- limpeza
	for _, m in workspace:GetChildren() do
		if m:IsA("Model") and m.Name:match("^TestDummy") then m:Destroy() end
	end
	setLoadout({ "Fireball", "ElectricFist", "Singularity" })
	reset()

	local pass, fail = 0, 0
	local lines = {}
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
