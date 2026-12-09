-- Testes da interação dos poderes com o mapa (peças da cidade soltas pela Singularidade; viram entulho até a próxima partida).
-- Rodar em playtest, datamodel Server, com os atributos workspace DevCombatAlways = true (o poder só dispara com o combate liberado)
-- e DevMinPlayers = 99 (sem partida automática):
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
local SingStats = require(RS.Shared.Config.Powers.Singularity).Stats

local Tests = {}

-- um ponto no meio de uma casa/prédio do térreo com bastante peças soltáveis em volta
local function findHouseSpot(): Vector3?
	local cidade = Workspace:FindFirstChild("Cidade")
	local quart = cidade and cidade:FindFirstChild("Quarteiroes")
	if not quart then return nil end
	local tried = 0
	for _, d in quart:GetDescendants() do
		if d:IsA("BasePart") and d.Position.Y < 12 and MapInteraction.IsDisplaceable(d, 30) then
			tried += 1
			if tried % 25 == 0 then
				local got = MapInteraction.Gather(d.Position, SingStats.ObjectRadius, SingStats.MaxObjects, SingStats.MaxObjectSize)
				if #got >= 40 then return d.Position end
			end
			if tried > 6000 then break end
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

	-- o anti-teleporte do servidor devolveria o jogador ao lugar anterior: desliga só durante o teste
	Workspace:SetAttribute("DevNoMovementCheck", true)
	local savedSettleTimeout = Config.SettleTimeout

	local spot = findHouseSpot()
	check("Mapa: existe uma casa/prédio com peças soltáveis na cidade", spot ~= nil)
	if not spot then
		Workspace:SetAttribute("DevNoMovementCheck", nil)
		return "FAIL sem casa para testar"
	end

	-- 1. Seleção
	local got = MapInteraction.Gather(spot, SingStats.ObjectRadius, SingStats.MaxObjects, SingStats.MaxObjectSize)
	local bad, biggest = 0, 0
	for _, p in got do
		local big = math.max(p.Size.X, p.Size.Y, p.Size.Z)
		biggest = math.max(biggest, big)
		if not MapInteraction.IsDisplaceable(p, SingStats.MaxObjectSize) or big > SingStats.MaxObjectSize then bad += 1 end
		for _, bannedName in { "Chao", "Ruas", "Limite", "Relevo", "Agua", "Lote" } do
			if p:FindFirstAncestor(bannedName) then bad += 1 end
		end
	end
	check("Seleção: só peças permitidas, até o tamanho máximo, nunca chão/rua/limite", #got > 0 and bad == 0, ("%d peças, %d ruins"):format(#got, bad))
	check("Seleção: pega bastante da casa (>= 40 peças por uso)", #got >= 40, #got)
	check("Seleção: inclui peças maiores que 16 studs (paredes/telhados)", biggest > 16, biggest)
	check("Seleção: respeita o máximo pedido", #MapInteraction.Gather(spot, 24, 5, 30) <= 5)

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
	-- (a ordem de Gather varia entre execuções: peças sem colisão, como o caule de uma flor, atravessam o chão e voltam pelo
	-- "cair no vazio"; para testar o assentamento escolhemos peças sólidas e de tamanho razoável)
	local solid = {}
	for _, g in got do
		if g.CanCollide and math.min(g.Size.X, g.Size.Y, g.Size.Z) >= 0.9 then table.insert(solid, g) end
	end
	local p = solid[1] or got[1]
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

	-- 3. NÃO volta sozinha: assenta e congela onde parou (entulho)
	Config.SettleTimeout = 2
	local rub0 = MapInteraction.RubbleCount()
	MapInteraction.Release(p, 0.3)
	p.AssemblyLinearVelocity = Vector3.new(30, 40, 0)
	task.wait(0.3 + 2 + 1.5)
	local moved = (p.CFrame.Position - cf0.Position).Magnitude
	check("Entulho: depois do tempo a peça congela (ancorada) onde parou, longe do lugar de origem",
		p.Anchored and MapInteraction.IsFrozen(p) and moved > 2, moved)
	check("Entulho: conta como entulho e sai da contagem ativa", MapInteraction.RubbleCount() == rub0 + 1 and MapInteraction.ActiveCount() == before)
	check("Entulho: peça congelada volta a colidir como o resto do mapa", p.CollisionGroup == grp0 and p.CanCollide == col0)
	task.wait(4)
	check("Entulho: continua no mesmo lugar depois de um tempo (não volta sozinha)",
		MapInteraction.IsFrozen(p) and (p.CFrame.Position - cf0.Position).Magnitude > 2)
	-- outra Singularidade pode puxar o entulho de novo
	check("Entulho: pode ser solto de novo", MapInteraction.Release(p, 30) and not p.Anchored and not MapInteraction.IsFrozen(p) and MapInteraction.RubbleCount() == rub0)
	MapInteraction.RestoreAll()
	check("RestoreAll: devolve o entulho ao lugar de origem",
		(p.CFrame.Position - cf0.Position).Magnitude < 0.01 and p.Anchored and MapInteraction.RubbleCount() == 0 and MapInteraction.ActiveCount() == 0)

	-- 4. Vazio
	MapInteraction.Release(p, 30)
	p.CFrame = CFrame.new(p.Position.X, Config.FallY - 100, p.Position.Z)
	task.wait(0.3)
	check("Cair no vazio: a peça volta na hora para o lugar (o motor apagaria abaixo de -500)",
		p.Parent ~= nil and p.Anchored and (p.CFrame.Position - cf0.Position).Magnitude < 0.05 and not MapInteraction.IsDisplaced(p))

	-- 5. Não prende jogador: peça parada dentro de um personagem não congela até ele sair
	local q = solid[2] or got[2]
	MapInteraction.Release(q, 0.1)
	q.CFrame = me.Root.CFrame
	q.AssemblyLinearVelocity = Vector3.zero
	task.wait(3)
	check("Jogador: peça dentro do personagem não congela (não prende ninguém)", MapInteraction.IsDisplaced(q) and not MapInteraction.IsFrozen(q))
	me.Model:PivotTo(me.Root.CFrame + Vector3.new(60, 4, 0))
	task.wait(2.5)
	check("Jogador: quando ele sai de dentro, a peça congela", MapInteraction.IsFrozen(q))
	MapInteraction.RestoreAll()
	me.Model:PivotTo(CFrame.new(spot + Vector3.new(0, 6, 40)))
	Config.SettleTimeout = savedSettleTimeout

	-- 6. Tetos globais
	local saved, savedRubble = Config.MaxActive, Config.MaxRubble
	Config.MaxActive = MapInteraction.ActiveCount() + 3
	local many = MapInteraction.Gather(spot, 32, 70, 30)
	check("Teto: Gather devolve só o que cabe no limite de peças ativas", #many <= 3, #many)
	for _, r in many do MapInteraction.Release(r, 30) end
	check("Teto: com o limite cheio nada novo é solto", #MapInteraction.Gather(spot, 32, 70, 30) == 0)
	Config.MaxActive = saved
	MapInteraction.RestoreAll()
	Config.MaxRubble = MapInteraction.ActiveCount() + MapInteraction.RubbleCount() + 2
	check("Teto: o máximo de peças fora do lugar na partida vale (2 novas)", #MapInteraction.Gather(spot, 32, 70, 30) <= 2)
	Config.MaxRubble = savedRubble

	-- 6b. Peças grandes (blocos de prédio, paredes) são quebradas em blocos
	local bigPart
	for _, d in cidade.Quarteiroes:GetDescendants() do
		if d:IsA("Part") and d.Name == "Block" and MapInteraction.IsFracturable(d, SingStats.MaxObjectSize) then bigPart = d break end
	end
	check("Quebra: existe um bloco de prédio grande para quebrar", bigPart ~= nil)
	if bigPart then
		local transp0, coll0 = bigPart.Transparency, bigPart.CanCollide
		local near = bigPart.Position + bigPart.CFrame.LookVector * 0 -- centro do bloco: o núcleo está dentro dele
		local noFracture = MapInteraction.Gather(near, 32, 70, 30, false)
		check("Quebra: sem pedir quebra, o bloco grande não é tocado", bigPart.Transparency == transp0 and MapInteraction.ChunkCount() == 0 and #noFracture >= 0)
		local withFracture = MapInteraction.Gather(near, 32, 70, 30, true)
		local chunks, maxChunk = 0, 0
		for _, c in withFracture do
			if c:GetAttribute("MapChunk") then
				chunks += 1
				maxChunk = math.max(maxChunk, c.Size.X, c.Size.Y, c.Size.Z)
			end
		end
		check("Quebra: o bloco original some (invisível, sem colisão) e viram blocos", bigPart.Transparency == 1 and bigPart.CanCollide == false and MapInteraction.ChunkCount() > 1)
		check("Quebra: blocos entram na lista, ficam dentro do limite de tamanho e são uma parte dela",
			chunks >= 5 and maxChunk <= SingStats.MaxObjectSize and chunks <= math.floor(70 * Config.ChunkShare + 0.5) + 1, ("blocos=%d maior=%.1f"):format(chunks, maxChunk))
		local sample
		for _, c in withFracture do -- (outras peças grandes também podem ter sido quebradas: pega um bloco do bloco de prédio)
			if c:GetAttribute("MapChunk") and c.Name == bigPart.Name and c.Parent == bigPart.Parent then sample = c break end
		end
		check("Quebra: bloco tem a cor e o material do original", sample ~= nil and sample.Color == bigPart.Color and sample.Material == bigPart.Material and sample.Anchored)
		check("Quebra: bloco é um clone seguro (sem scripts)", sample ~= nil and sample:FindFirstChildWhichIsA("LuaSourceContainer", true) == nil)
		if sample then
			MapInteraction.Release(sample, 30)
			check("Quebra: bloco pode ser solto como qualquer peça", not sample.Anchored and MapInteraction.IsDisplaced(sample))
		end
		MapInteraction.RestoreAll()
		check("Quebra: RestoreAll apaga os blocos e mostra o bloco original de novo",
			bigPart.Transparency == transp0 and bigPart.CanCollide == coll0 and MapInteraction.ChunkCount() == 0 and (sample == nil or sample.Parent == nil))
	end

	-- 7. Singularidade de verdade: desmonta a casa e o entulho FICA
	local snap = {}
	for _, d in Workspace:GetPartBoundsInRadius(spot, 55) do
		if MapInteraction.IsDisplaceable(d, 30) then snap[d] = d.CFrame end
	end
	for _, id in { "Fireball", "ElectricFist", "Singularity" } do PowerService.Equip(me, id) end
	local slot
	for i, sl in me.Slots do if sl.Id == "Singularity" then slot = i end end
	-- o vórtice abre no fim do alcance (se nada atrapalha no caminho): fica a (alcance - 3) studs do ponto para abrir em cima da casa
	me.Model:PivotTo(CFrame.new(spot + Vector3.new(0, 6, (SingStats.Range or 55) - 3)))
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
	check("Singularidade: arranca muitos pedaços da casa (>= 30 soltos e fora do lugar)", loose >= 30 and orbiting >= 25, ("soltas=%d fora=%d"):format(loose, orbiting))
	check("Singularidade: respeita MaxObjects (70)", loose <= SingStats.MaxObjects, loose)
	task.wait(16) -- resto do efeito + SettleDelay + queda e assentar
	local stillLoose, offPlace, gone = 0, 0, 0
	for d, cf in snap do
		if not d.Parent then gone += 1
		else
			if not d.Anchored then stillLoose += 1 end
			if (d.Position - cf.Position).Magnitude > 1 then offPlace += 1 end
		end
	end
	check("Singularidade: o entulho assentou e congelou (nada ainda solto)", stillLoose == 0, stillLoose)
	check("Singularidade: a casa FICOU desmontada (>= 30 peças longe do lugar de origem)", offPlace >= 30, ("fora=%d apagadas=%d"):format(offPlace, gone))
	check("Singularidade: o entulho conta como fora do lugar", MapInteraction.RubbleCount() >= 30, MapInteraction.RubbleCount())
	check("Singularidade: quebrou blocos de prédio (peças grandes viraram blocos)", MapInteraction.ChunkCount() > 0, MapInteraction.ChunkCount())

	-- 8. Fim de partida
	MapInteraction.RestoreAll()
	local still = 0
	for d, cf in snap do
		if d.Parent and ((d.Position - cf.Position).Magnitude > 0.1 or not d.Anchored) then still += 1 end
	end
	check("Fim de partida: RestoreAll devolve toda a casa ao lugar", still == 0, still)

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
