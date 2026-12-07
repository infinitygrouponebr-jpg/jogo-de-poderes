-- Testes da Etapa 8 (zona, queda, times, recompensas). Rodar em playtest, datamodel Server:
--   print(require(game.ServerScriptService.Server.Tests.MatchTests).RunAll())
-- A partida completa (Waiting→Result→reset) é testada pelos atributos Dev* do Workspace.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")

local ZoneMath = require(RS.Shared.Utilities.ZoneMath)
local ZoneConfig = require(RS.Shared.Config.Zone)
local MatchConfig = require(RS.Shared.Config.Match)
local Clock = require(RS.Shared.Utilities.Clock)
local Server = SSS.Server
local EntityService = require(Server.Combat.EntityService)
local CombatService = require(Server.Combat.CombatService)
local PowerService = require(Server.Powers.PowerService)
local MatchRules = require(Server.Match.MatchRules)
local DropService = require(Server.Match.DropService)
local ZoneService = require(Server.Zone.ZoneService)
local DevTools = require(Server.Dev.DevTools)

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
	me.Root.Anchored = true

	-- A. Matemática da zona -------------------------------------------------------------
	local s = { StartCenter = Vector3.new(0, 0, 0), StartRadius = 100, TargetCenter = Vector3.new(40, 0, 0), TargetRadius = 20, ShrinkStart = 10, ShrinkEnd = 20 }
	local c0, r0 = ZoneMath.Current(s, 5)
	local c1, r1 = ZoneMath.Current(s, 15)
	local c2, r2 = ZoneMath.Current(s, 25)
	check("ZoneMath: antes do encolhimento mantém a zona inicial", c0 == s.StartCenter and r0 == 100)
	check("ZoneMath: no meio interpola centro e raio", math.abs(r1 - 60) < 1e-6 and math.abs(c1.X - 20) < 1e-6, r1)
	check("ZoneMath: depois do fim fica no alvo", c2 == s.TargetCenter and r2 == 20)
	check("ZoneMath: dentro/fora por distância horizontal (ignora altura)",
		ZoneMath.IsInside(s, Vector3.new(50, 500, 0), 5) and not ZoneMath.IsInside(s, Vector3.new(150, 0, 0), 5))

	local nested, decreasing = true, true
	for seed = 1, 300 do
		local plan = ZoneMath.BuildPlan(ZoneConfig.Initial.Center, ZoneConfig.Initial.Radius, ZoneConfig.Phases, Random.new(seed))
		local pc, pr = ZoneConfig.Initial.Center, ZoneConfig.Initial.Radius
		for _, z in plan do
			if (z.Center - pc).Magnitude + z.Radius > pr + 1e-6 then nested = false end
			if z.Radius >= pr then decreasing = false end
			pc, pr = z.Center, z.Radius
		end
	end
	check("Plano: cada nova zona fica totalmente dentro da anterior (300 sementes)", nested)
	check("Plano: raios sempre decrescentes", decreasing)

	-- B. Times, vencedor e recompensas ----------------------------------------------------
	local fake = {}
	for i = 1, 6 do fake[i] = { Alive = true, Name = "F" .. i } end
	local teams = MatchRules.AssignTeams(fake, 2, Random.new(5))
	local sizes = true
	for _, t in teams do if #t.Members ~= 2 then sizes = false end end
	check("Times: 6 jogadores em duplas formam 3 times de 2", #teams == 3 and sizes)
	check("Times: Solo (tamanho 1) cria um time por jogador", #MatchRules.AssignTeams(fake, 1, Random.new(5)) == 6)
	MatchRules.AssignTeams(fake, 2, Random.new(5))
	check("Times: AliveTeams conta times vivos", MatchRules.AliveTeams(fake) == 3)
	local t1 = teams[1]
	t1.Members[1].Alive = false
	check("Times: um membro vivo mantém o time vivo", MatchRules.AliveTeams(fake) == 3)
	t1.Members[2].Alive = false
	check("Times: time sem vivos sai da contagem (vitória por último time)", MatchRules.AliveTeams(fake) == 2)
	check("Times: aliados reconhecidos só dentro do mesmo time", MatchRules.AreAllies(teams[2].Members[1], teams[2].Members[2]) and not MatchRules.AreAllies(teams[2].Members[1], teams[3].Members[1]))
	check("Recompensa: vitória com 3 kills = 10 + 45 + 100", MatchRules.ComputeReward(1, 3) == 155, MatchRules.ComputeReward(1, 3))
	check("Recompensa: sem colocação no pódio só participação + kills", MatchRules.ComputeReward(9, 0) == 10)
	check("Modos: Solo/Duplas/Esquadrões mapeiam para 1/2/4", MatchRules.TeamSizeForMode("Solo") == 1 and MatchRules.TeamSizeForMode("Duos") == 2 and MatchRules.TeamSizeForMode("Squads") == 4)

	-- Aliados não se ferem (usa o gancho de times)
	local prevHook = EntityService.AllyCheck
	EntityService.AllyCheck = MatchRules.AreAllies
	local a1 = DevTools.SpawnDummy(Vector3.new(0, 6, -60), "TestDummyM1")
	local a2 = DevTools.SpawnDummy(Vector3.new(5, 6, -60), "TestDummyM2")
	local b1 = DevTools.SpawnDummy(Vector3.new(10, 6, -60), "TestDummyM3")
	task.wait(0.3)
	a1.TeamId, a2.TeamId, b1.TeamId = 1, 1, 2
	local before = a2.Humanoid.Health
	CombatService.ApplyDamage(a2, 30, { Source = a1 })
	check("Times: fogo amigo não causa dano", a2.Humanoid.Health == before)
	CombatService.ApplyDamage(a2, 30, { Source = b1 })
	check("Times: inimigo de outro time causa dano normal", math.abs(before - a2.Humanoid.Health - 30) < 0.01, before - a2.Humanoid.Health)
	EntityService.AllyCheck = prevHook

	-- C. Zona em execução ---------------------------------------------------------------------
	me.Dropping = true -- imune à zona durante o teste (e testa a regra de queda)
	local fast = { { Hold = 0.5, Shrink = 1, Radius = 40, Damage = 10 } }
	ZoneService.Start({ Phases = fast, Seed = 77 })
	task.wait(0.2)
	local zoneState = RS:FindFirstChild("ZoneState")
	check("Zona: estado replicado em ZoneState (ativo, fase 1, aguardando)", zoneState:GetAttribute("Active") == true and zoneState:GetAttribute("Phase") == 1 and zoneState:GetAttribute("Stage") == "Hold")
	task.wait(1.8)
	local st = ZoneService.GetState()
	check("Zona: depois do encolhimento o raio vale o da fase (40)", math.abs(select(2, ZoneService.Current()) - 40) < 0.01)
	local cx, cr = ZoneService.Current()
	local inside = DevTools.SpawnDummy(cx + Vector3.new(5, 6, 0), "TestDummyM4")
	local outside = DevTools.SpawnDummy(cx + Vector3.new(cr + 30, 6, 0), "TestDummyM5")
	local immune = DevTools.SpawnDummy(cx + Vector3.new(0, 6, cr + 30), "TestDummyM6")
	task.wait(0.3)
	immune.Dropping = true
	outside.Shield = { Amount = 500, Until = Clock.Now() + 30 }
	outside.Resist = 0.2
	local hpIn, hpOut, hpImm = inside.Humanoid.Health, outside.Humanoid.Health, immune.Humanoid.Health
	check("Zona: ponto dentro/fora classificado corretamente", ZoneService.IsInside(inside.Root.Position) and not ZoneService.IsInside(outside.Root.Position))
	task.wait(2.6)
	check("Zona: quem está dentro não sofre dano", inside.Humanoid.Health == hpIn, inside.Humanoid.Health)
	check("Zona: fora causa dano verdadeiro (ignora escudo e resistência, 10/s)", hpOut - outside.Humanoid.Health >= 19.9 and outside.Shield.Amount == 500, hpOut - outside.Humanoid.Health)
	check("Zona: quem ainda está caindo é imune", immune.Humanoid.Health == hpImm)
	ZoneService.Stop()
	local hpAfter = outside.Humanoid.Health
	task.wait(1.6)
	check("Zona: parar encerra o estado e o dano", outside.Humanoid.Health == hpAfter and zoneState:GetAttribute("Active") == false and not ZoneService.IsRunning())
	me.Dropping = false

	-- D. Queda -----------------------------------------------------------------------------------
	local dd1 = DevTools.SpawnDummy(Vector3.new(0, 6, 80), "TestDummyM7")
	local dd2 = DevTools.SpawnDummy(Vector3.new(20, 6, 80), "TestDummyM8")
	task.wait(0.3)
	local maxY, castReason, spread = 0, nil, 0
	task.spawn(function()
		task.wait(0.4)
		for _, e in { me, dd1, dd2 } do maxY = math.max(maxY, e.Root.Position.Y) end
		spread = (me.Root.Position - dd1.Root.Position).Magnitude
		castReason = select(2, PowerService.TryCast(me, 1, Vector3.new(1, 0, 0)))
	end)
	me.Slots = {}
	PowerService.Equip(me, "Fireball")
	local t0 = Clock.Now()
	-- (2 s: ninguém chega ao chão sozinho de 800 studs, então todos passam pela colocação forçada do limite de tempo;
	-- com 3 s os bonecos chegavam ao chão quase no mesmo instante do limite e o resultado oscilava)
	DropService.Run({ me, dd1, dd2 }, Random.new(3), { MaxSeconds = 2 })
	local elapsed = Clock.Now() - t0
	check("Queda: todos começam em altitude (>= 200)", maxY >= 200, maxY)
	check("Queda: posições iniciais distribuídas na linha de voo", spread > 50, spread)
	check("Queda: poderes bloqueados enquanto cai", castReason == "Dropping", castReason)
	check("Queda: respeita o tempo máximo", elapsed <= 4.5, elapsed)
	local grounded = true
	-- (na cidade o "chão" pode ser um telhado alto: vale estar pousado em cima de algo, não uma altura fixa)
	local function onGround(e)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { e.Model }
		return workspace:Raycast(e.Root.Position, Vector3.new(0, -8, 0), params) ~= nil
	end
	for _, e in { me, dd1, dd2 } do
		if e.Dropping or not onGround(e) then grounded = false end
	end
	check("Queda: todos pousam e voltam ao controle normal", grounded, ("%.0f/%.0f/%.0f"):format(me.Root.Position.Y, dd1.Root.Position.Y, dd2.Root.Position.Y))

	for _, m in workspace:GetChildren() do
		if m:IsA("Model") and m.Name:match("^TestDummyM") then m:Destroy() end
	end
	me.Root.Anchored = false
	me.Model:PivotTo(CFrame.new(0, 6, 0))
	me.Slots = {}
	for _, id in { "Fireball", "ElectricFist", "Singularity" } do PowerService.Equip(me, id) end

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
