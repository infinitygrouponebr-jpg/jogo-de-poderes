-- Testes dos bots (jogadores falsos). Rodar em playtest, datamodel Server, com DevMinPlayers = 99 (sem partida automática) e
-- DevCombatAlways = true:
--   print(require(game.ServerScriptService.Server.Tests.BotTests).RunAll())
-- Cobre: quantidade de bots por jogadores reais, nomes, corpo/entidade, navegação até um ponto, coleta de orbe e golpe/poder pelas
-- mesmas APIs dos jogadores. A partida completa com bots foi verificada jogando (ver docs/BOTS.md).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local BotsConfig = require(RS.Shared.Config.Bots)
local Server = SSS.Server
local EntityService = require(Server.Combat.EntityService)
local MeleeService = require(Server.Combat.MeleeService)
local PowerService = require(Server.Powers.PowerService)
local LootService = require(Server.Loot.LootService)
local BotService = require(Server.Bots.BotService)
local BotNav = require(Server.Bots.BotNav)

local Tests = {}

local function spawnBody(name: string, pos: Vector3): any
	local m = StarterPlayer.StarterCharacter:Clone()
	m.Name = name
	m:PivotTo(CFrame.new(pos))
	m.Parent = Workspace
	local e = EntityService.Register(m, nil)
	e.IsBot = true
	return e
end

function Tests.RunAll()
	local results = {}
	local function check(name: string, cond: any, detail: any?)
		table.insert(results, { name = name, pass = cond and true or false, detail = detail ~= nil and tostring(detail) or nil })
	end
	local cleanup: { Instance } = {}

	-- A. Quantidade de bots -----------------------------------------------------------------------------------------------
	local f = BotsConfig.Fill
	check("Fill: 1 jogador real => bots completam até o alvo (limitado por MaxBots)", BotService.CountFor(1) == math.min(f.MaxBots, f.Target - 1), BotService.CountFor(1))
	check("Fill: metade da sala real => metade de bots", BotService.CountFor(f.Target // 2) == math.max(f.MinBots, f.Target - f.Target // 2))
	check("Fill: sala cheia de jogadores reais => nenhum bot (ou só MinBots)", BotService.CountFor(f.Target) == f.MinBots and BotService.CountFor(f.Target + 10) == f.MinBots)
	check("Fill: nunca negativo", BotService.CountFor(1000) >= 0)

	-- B/C. Corpo, nomes e entidade --------------------------------------------------------------------------------------
	local list = BotService.Fill(1)
	local expected = BotService.CountFor(1)
	check("Fill cria o número esperado de entidades", #list == expected, #list)
	local names, unique, allBots, allRegistered, allR6, allNamed = {}, true, true, true, true, true
	for _, e in list do
		if names[e.Model.Name] then unique = false end
		names[e.Model.Name] = true
		if e.Player ~= nil or e.IsBot ~= true then allBots = false end
		if EntityService.Get(e.Model) ~= e then allRegistered = false end
		if e.Humanoid.RigType ~= Enum.HumanoidRigType.R6 then allR6 = false end
		if e.Humanoid.DisplayName ~= e.Model.Name or #e.Model.Name < 3 then allNamed = false end
	end
	check("Bots: nomes únicos", unique)
	check("Bots: entidade sem Player e marcada só no servidor (IsBot)", allBots)
	check("Bots: registrados no EntityService (mesmo combate dos jogadores)", allRegistered)
	check("Bots: corpo R6 e DisplayName igual ao nome", allR6 and allNamed)
	local noLeak = true
	for _, e in list do
		for k in e.Model:GetAttributes() do
			if k == "IsBot" or k == "Bot" then noLeak = false end
		end
		if e.Model:FindFirstChild("BotTag") then noLeak = false end
	end
	check("Bots: nenhum atributo/etiqueta que revele ser bot para os clientes", noLeak)
	local names2 = BotService.Fill(1)
	local stillAlive = 0
	for _, e in list do if e.Model.Parent then stillAlive += 1 end end
	check("Fill de novo limpa os bots anteriores", stillAlive == 0 and #names2 == expected, stillAlive)
	BotService.Clear()
	local left = 0
	for _, m in Workspace:GetChildren() do
		if m:IsA("Model") and m:FindFirstChild("Humanoid") and not Players:GetPlayerFromCharacter(m) and EntityService.Get(m) and EntityService.Get(m).IsBot then left += 1 end
	end
	check("Clear remove todos os bots", left == 0, left)

	-- D. Navegação ---------------------------------------------------------------------------------------------------------
	local points = {}
	for _, p in Workspace.LootPoints:GetChildren() do
		if p:IsA("BasePart") and not p:GetAttribute("Roof") then table.insert(points, p.Position) end
	end
	local a = points[1]
	local b, bestD
	for _, p in points do
		local d = (Vector3.new(p.X, 0, p.Z) - Vector3.new(a.X, 0, a.Z)).Magnitude
		if d > 110 and d < 170 and (not bestD or d < bestD) then b, bestD = p, d end
	end
	local nb = spawnBody("TestBotNav", a + Vector3.new(0, 4, 0))
	table.insert(cleanup, nb.Model)
	local navBot = { Entity = nb, Model = nb.Model, Humanoid = nb.Humanoid, Root = nb.Root }
	BotNav.Init(navBot)
	task.wait(1)
	BotNav.SetDestination(navBot, b)
	local arrived, deadline = false, os.clock() + 40
	while os.clock() < deadline do
		local dir, jump = BotNav.Update(navBot, 0.1)
		nb.Humanoid:Move(dir, false)
		if jump then nb.Humanoid.Jump = true end
		local st = BotNav.Status(navBot)
		if st == "Arrived" then arrived = true break end
		if st == "Failed" then break end
		task.wait(0.1)
	end
	local final = (Vector3.new(nb.Root.Position.X, 0, nb.Root.Position.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
	check("Navegação: bot anda ~130 studs de um ponto a outro da cidade", arrived and final < 8, ("status=%s dist=%.1f"):format(BotNav.Status(navBot), final))
	nb.Humanoid:Move(Vector3.zero, false)

	-- E. Coleta de orbe pelas regras dos jogadores ---------------------------------------------------------------------
	local col = spawnBody("TestBotLoot", Vector3.new(a.X + 40, a.Y + 4, a.Z))
	table.insert(cleanup, col.Model)
	PowerService.ResetEntity(col)
	task.wait(1)
	local item = LootService.CreateItem("Orb", col.Root.Position - Vector3.new(0, 3, 0), { PowerId = "Fireball" }, false)
	local began = LootService.BeginHold(item, col)
	check("Coleta: bot começa a segurar F (BeginHold por entidade)", began == true)
	local early = LootService.CompleteHold(item, col)
	check("Coleta: completar cedo demais é recusado (mesma validação)", early == false)
	local began2 = LootService.BeginHold(item, col)
	task.wait(1.3)
	local done = LootService.CompleteHold(item, col)
	check("Coleta: depois do tempo, o poder entra no inventário do bot", began2 and done and col.Slots[1] ~= nil and col.Slots[1].Id == "Fireball", col.Slots[1] and col.Slots[1].Id)

	-- F. Golpe e poder pelas APIs dos jogadores ---------------------------------------------------------------------
	local atk = spawnBody("TestBotAtk", Vector3.new(a.X + 80, a.Y + 4, a.Z))
	local vic = spawnBody("TestBotVic", Vector3.new(a.X + 84, a.Y + 4, a.Z))
	table.insert(cleanup, atk.Model)
	table.insert(cleanup, vic.Model)
	PowerService.ResetEntity(atk)
	PowerService.ResetEntity(vic)
	task.wait(1.2)
	atk.Model:PivotTo(CFrame.lookAt(atk.Root.Position, vic.Root.Position))
	local hp0 = vic.Humanoid.Health
	local swung = MeleeService.Attack(atk, false)
	task.wait(0.5)
	check("Combate: bot golpeia e causa dano (MeleeService.Attack)", swung and vic.Humanoid.Health < hp0, vic.Humanoid.Health)
	PowerService.Equip(atk, "Fireball")
	local hp1 = vic.Humanoid.Health
	local okCast, why = PowerService.TryCast(atk, 1, (vic.Root.Position - atk.Root.Position).Unit)
	task.wait(1.5)
	check("Combate: bot lança poder pelo PowerService.TryCast", okCast == true and vic.Humanoid.Health < hp1, tostring(why) .. " hp=" .. vic.Humanoid.Health)
	MeleeService.SetBlocking(vic, true)
	check("Combate: bot paga estamina para bloquear (como jogador)", vic.Stamina ~= nil and vic.Stamina < 100 and vic.Melee.Blocking == true, vic.Stamina)
	MeleeService.SetBlocking(vic, false)

	for _, m in cleanup do
		if m.Parent then m:Destroy() end
	end
	if item and item.Model.Parent then item.Model:Destroy() end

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
