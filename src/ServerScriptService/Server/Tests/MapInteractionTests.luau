-- Testes da interação dos poderes com o mapa (peças da cidade soltas pela Singularidade). Rodar em playtest, datamodel Server,
-- com o atributo workspace DevCombatAlways = true (o poder só dispara com o combate liberado):
--   print(require(game.ServerScriptService.Server.Tests.MapInteractionTests).RunAll())
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local PhysicsService = game:GetService("PhysicsService")
local Workspace = game:GetService("Workspace")

local Config = require(RS.Shared.Config.MapInteraction)
local Server = SSS.Server
local EntityService = require(Server.Combat.EntityService)
local PowerService = require(Server.Powers.PowerService)
local MapInteraction = require(Server.Powers.MapInteraction)

local Tests = {}

-- um ponto no meio de uma casa/prédio da cidade com várias peças soltáveis em volta
local function findHouseSpot(): Vector3?
	local cidade = Workspace:FindFirstChild("Cidade")
	local quart = cidade and cidade:FindFirstChild("Quarteiroes")
	if not quart then return nil end
	local tried = 0
	for _, d in quart:GetDescendants() do
		if d:IsA("BasePart") and d.Position.Y < 12 and MapInteraction.IsDisplaceable(d, 16) then -- térreo: o conjurador consegue mirar
			tried += 1
			if tried % 25 == 0 then
				local got = MapInteraction.Gather(d.Position, 24, 24, 16)
				if #got >= 12 then return d.Position end
			end
			if tried > 4000 then break end
		end
	end
	return nil
end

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

	local spot = findHouseSpot()
	check("Mapa: existe uma casa/prédio com peças soltáveis na cidade", spot ~= nil)
	if not spot then return "FAIL sem casa para testar" end

	-- 1. Seleção
	local got = MapInteraction.Gather(spot, 24, 24, 16)
	local bad = 0
	for _, p in got do
		if not MapInteraction.IsDisplaceable(p, 16) or math.max(p.Size.X, p.Size.Y, p.Size.Z) > 16 then bad += 1 end
		for _, bannedName in { "Chao", "Ruas", "Limite", "Relevo", "Agua", "Lote" } do
			if p:FindFirstAncestor(bannedName) then bad += 1 end
		end
	end
	check("Seleção: só peças permitidas, até 16 studs, nunca chão/rua/limite", #got > 0 and bad == 0, ("%d peças, %d ruins"):format(#got, bad))
	check("Seleção: respeita o máximo pedido", #MapInteraction.Gather(spot, 24, 5, 16) <= 5)

	-- ruas, calçadas e chão nunca entram
	local cidade = Workspace.Cidade
	local road
	for _, d in cidade.Ruas:GetChildren() do if d:IsA("BasePart") then road = d break end end
	check("Seleção: peça de rua não é soltável", road ~= nil and not MapInteraction.IsDisplaceable(road, 100))
	local grass = cidade.Chao:FindFirstChildWhichIsA("BasePart")
	check("Seleção: chão (grama) não é soltável", grass ~= nil and not MapInteraction.IsDisplaceable(grass, 100))
	local wall = cidade.Limite:FindFirstChildWhichIsA("BasePart")
	check("Seleção: parede invisível do limite não é soltável", wall ~= nil and not MapInteraction.IsDisplaceable(wall, 100))
	check("Seleção: personagem não é soltável", me.Root ~= nil and not MapInteraction.IsDisplaceable(me.Root, 100))

	-- 2. Soltar e restaurar
	local p = got[1]
	local cf0, anch0, grp0, col0 = p.CFrame, p.Anchored, p.CollisionGroup, p.CanCollide
	local before = MapInteraction.ActiveCount()
	check("Soltar: aceita", MapInteraction.Release(p, 30) == true)
	check("Soltar: peça fica solta, no grupo Debris, e conta como ativa",
		p.Anchored == false and p.CollisionGroup == Config.CollisionGroup and MapInteraction.ActiveCount() == before + 1 and MapInteraction.IsDisplaced(p))
	check("Soltar de novo a mesma peça não conta duas vezes", MapInteraction.Release(p, 30) and MapInteraction.ActiveCount() == before + 1)
	check("Grupos: peças soltas não colidem com personagens nem entre si, mas colidem com o mapa",
		PhysicsService:CollisionGroupsAreCollidable(Config.CollisionGroup, Config.CharacterGroup) == false
		and PhysicsService:CollisionGroupsAreCollidable(Config.CollisionGroup, Config.CollisionGroup) == false
		and PhysicsService:CollisionGroupsAreCollidable(Config.CollisionGroup, "Default") == true)
	MapInteraction.RestoreAll()
	check("RestoreAll: volta ao lugar, ancorada, colisão e grupo originais",
		p.Anchored == anch0 and (p.CFrame.Position - cf0.Position).Magnitude < 0.01 and p.CollisionGroup == grp0 and p.CanCollide == col0
		and MapInteraction.ActiveCount() == before)

	-- 3. Volta sozinha
	MapInteraction.Release(p, 0.4)
	p.AssemblyLinearVelocity = Vector3.new(30, 40, 0)
	task.wait(0.4 + Config.ReturnSeconds + 0.6)
	check("Volta sozinha ao lugar depois do tempo", p.Anchored and (p.CFrame.Position - cf0.Position).Magnitude < 0.05 and not MapInteraction.IsDisplaced(p),
		(p.CFrame.Position - cf0.Position).Magnitude)

	-- 4. Vazio
	MapInteraction.Release(p, 30)
	p.CFrame = CFrame.new(p.Position.X, Config.FallY - 100, p.Position.Z)
	task.wait(0.3)
	check("Cair no vazio: a peça volta na hora para o lugar (o motor apagaria abaixo de -500)",
		p.Parent ~= nil and p.Anchored and (p.CFrame.Position - cf0.Position).Magnitude < 0.05 and not MapInteraction.IsDisplaced(p))

	-- 5. Teto global
	local saved = Config.MaxActive
	Config.MaxActive = MapInteraction.ActiveCount() + 3
	local many = MapInteraction.Gather(spot, 24, 24, 16)
	check("Teto: Gather devolve só o que cabe no limite de peças ativas", #many <= 3, #many)
	for _, q in many do MapInteraction.Release(q, 30) end
	local extra
	for _, cand in MapInteraction.Gather(spot, 40, 60, 16) do extra = cand end
	check("Teto: com o limite cheio nada novo é solto", Config.MaxActive - MapInteraction.ActiveCount() <= 0 and #MapInteraction.Gather(spot, 24, 24, 16) == 0 and (extra == nil or MapInteraction.Release(extra, 5) == false))
	Config.MaxActive = saved
	MapInteraction.RestoreAll()

	-- 6. Singularidade de verdade: arranca pedaços da casa, depois tudo volta
	local snap = {}
	for _, d in Workspace:GetPartBoundsInRadius(spot, 45) do
		if MapInteraction.IsDisplaceable(d, 16) then snap[d] = d.CFrame end
	end
	for _, id in { "Fireball", "ElectricFist", "Singularity" } do PowerService.Equip(me, id) end
	local slot
	for i, sl in me.Slots do if sl.Id == "Singularity" then slot = i end end
	-- o anti-teleporte do servidor devolveria o jogador ao lugar anterior: desliga só durante o teste
	Workspace:SetAttribute("DevNoMovementCheck", true)
	me.Model:PivotTo(CFrame.new(spot + Vector3.new(0, 6, 34)))
	task.wait(1.5) -- cai no chão e assenta
	me.Energy = me.EnergyMax
	local dir = (spot + Vector3.new(0, 3, 0) - me.Root.Position).Unit
	local ok, why = PowerService.TryCast(me, slot, dir)
	check("Singularidade: lançamento aceito", ok == true, why)
	task.wait(3.2) -- conjuração 0,7 + voo + vórtice já aberto
	local loose, orbiting = 0, 0
	for d, cf in snap do
		if not d.Anchored then
			loose += 1
			if (d.Position - cf.Position).Magnitude > 3 then orbiting += 1 end
		end
	end
	check("Singularidade: arranca pedaços da casa (peças soltas e fora do lugar)", loose >= 5 and orbiting >= 3, ("soltas=%d fora=%d"):format(loose, orbiting))
	local capped = loose <= 24
	check("Singularidade: respeita MaxObjects (24)", capped, loose)
	task.wait(13) -- resto do efeito (2,4 s) + BlockReturn (7 s) + deslize
	local stillLoose, offPlace = 0, 0
	for d, cf in snap do
		if not d.Parent then offPlace += 1
		else
			if not d.Anchored then stillLoose += 1 end
			if (d.Position - cf.Position).Magnitude > 0.1 then offPlace += 1 end
		end
	end
	check("Singularidade: depois do efeito toda peça volta ao lugar, ancorada", stillLoose == 0 and offPlace == 0, ("soltas=%d fora=%d"):format(stillLoose, offPlace))

	MapInteraction.RestoreAll()
	Workspace:SetAttribute("DevNoMovementCheck", nil)
	local pass, fail, lines = 0, 0, {}
	for _, r in results do
		if r.pass then pass += 1 else fail += 1 end
		table.insert(lines, ("%s %s%s"):format(r.pass and "PASS" or "FAIL", r.name, (not r.pass and r.detail) and (" [" .. r.detail .. "]") or ""))
	end
	table.insert(lines, ("== %d passaram, %d falharam =="):format(pass, fail))
	return table.concat(lines, "\n")
end

return Tests
