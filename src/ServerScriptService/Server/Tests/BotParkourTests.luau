-- Testes do parkour dos bots (Bots/BotParkour): telhados, subida, descida e coleta de uma orbe de telhado pelo cérebro.
-- PRECISA rodar no jogo REAL com uma partida em andamento e bots (como as EliminationTests): use um Script temporário no
-- ServerScriptService (compartilha os módulos do jogo) e leia o resultado de um atributo:
--   workspace:SetAttribute("DevDropSeconds", 5); workspace:SetAttribute("DevNoMovementCheck", true)  -- só vale na sessão de Play
--   local T = require(game.ServerScriptService.Server.Tests.BotParkourTests)
--   workspace:SetAttribute("BotParkourResult", T.RunAll())
local Workspace = game:GetService("Workspace")

local Server = script.Parent.Parent
local MatchService = require(Server.Match.MatchService)
local LootService = require(Server.Loot.LootService)
local BotService = require(Server.Bots.BotService)
local BotParkour = require(Server.Bots.BotParkour)
local ZoneService = require(Server.Zone.ZoneService)

local Tests = {}

local function waitFor(cond: () -> any, seconds: number): any
	local t0 = os.clock()
	while os.clock() - t0 < seconds do
		local v = cond()
		if v then return v end
		task.wait(0.1)
	end
	return cond()
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Tests.RunAll()
	local results = {}
	local function check(name: string, cond: any, detail: any?)
		table.insert(results, { name = name, pass = cond and true or false, detail = detail ~= nil and tostring(detail) or nil })
	end

	-- A. cobertura: quantos pontos de telhado têm pelo menos uma subida planejada --------------------------------------
	local roofPoints = {}
	for _, p in Workspace.LootPoints:GetChildren() do
		if p:IsA("BasePart") and p:GetAttribute("Roof") then table.insert(roofPoints, p) end
	end
	local withPlan, minH, maxH, cands = 0, math.huge, 0, 0
	local planned = {}
	local t0 = os.clock()
	for i, p in roofPoints do
		local plan = BotParkour.Plan(p.Position)
		if #plan > 0 then
			withPlan += 1
			cands += #plan
			table.insert(planned, { Point = p, Plan = plan })
			for _, c in plan do
				minH, maxH = math.min(minH, c.Height), math.max(maxH, c.Height)
			end
		end
		if i % 20 == 0 then task.wait() end
	end
	local pct = #roofPoints > 0 and (withPlan / #roofPoints * 100) or 0
	check(("Telhados com subida planejada: %d/%d (%.0f%%), %.1f candidatos por ponto, alturas %.0f-%.0f, %.1f s"):format(
		withPlan, #roofPoints, pct, withPlan > 0 and cands / withPlan or 0, withPlan > 0 and minH or 0, maxH, os.clock() - t0), #roofPoints > 0 and pct >= 50)

	-- partida com bots vivos ----------------------------------------------------------------------------------------------
	local inMatch = waitFor(function() return MatchService.GetState() == "InMatch" end, 150)
	check("Partida chegou em InMatch", inMatch, MatchService.GetState())
	if not inMatch then return Tests._report(results) end
	local function freeBot(used)
		for _, bot in BotService.GetBots() do
			if bot.Entity.Alive and not bot.Entity.Dropping and not used[bot] and not bot.Climb and not bot.Descent then return bot end
		end
	end

	-- B/C. subir e descer, direto pelas APIs (amostra espalhada) ---------------------------------------------------------
	local used = {}
	-- amostra espalhada por ALTURA (do telhado baixo ao mais alto)
	table.sort(planned, function(a, b) return a.Plan[1].Height < b.Plan[1].Height end)
	local N = math.min(8, #planned)
	local climbed, descended, tried = 0, 0, 0
	local report = {}
	for k = 1, N + 1 do
		-- (o último é o telhado mais alto do mapa)
		local entry = k == N + 1 and planned[#planned] or planned[math.max(1, math.floor((k - 0.5) * #planned / N))]
		local cand = BotParkour.Choose(entry.Plan, entry.Point.Position)
		local bot = freeBot(used)
		if not bot or not cand then continue end
		used[bot] = true
		tried += 1
		-- (sem esperar: o cérebro do bot andaria para outro lado antes de a subida começar)
		bot.Model:PivotTo(CFrame.lookAt(cand.Base, cand.Base + cand.WallDir))
		bot.Root.AssemblyLinearVelocity = Vector3.zero
		bot.ClimbResult = nil
		BotParkour.StartClimb(bot, cand)
		local expected = cand.Height / 17 + 6
		local done = waitFor(function() return not bot.Climb end, expected)
		local pos = bot.Root.Position
		local onTop = done and bot.ClimbResult == "ok" and pos.Y > cand.RoofY + 1.5 and flat(pos - cand.Edge).Magnitude < 14
		if onTop then climbed += 1 end
		local note = ("h=%.0f %s y=%.1f roof=%.1f"):format(cand.Height, onTop and "subiu" or ("FALHOU:" .. tostring(bot.ClimbReason or bot.ClimbResult)), pos.Y, cand.RoofY)
		-- sem orbe para pegar lá em cima: o cérebro manda descer; confere que chega ao chão
		local down = false
		if onTop then
			down = waitFor(function() return bot.Humanoid.FloorMaterial ~= Enum.Material.Air and bot.Root.Position.Y < BotParkour.ROOF_Y end, 25) and true or false
			if down then descended += 1 end
			note ..= down and " desceu" or (" NÃO DESCEU y=" .. math.floor(bot.Root.Position.Y))
		end
		table.insert(report, note)
	end
	check(("Subida: %d/%d bots chegaram ao telhado | %s"):format(climbed, tried, table.concat(report, " ; ")), tried > 0 and climbed == tried)
	check(("Descida: %d/%d bots voltaram ao chão sozinhos"):format(descended, climbed), climbed > 0 and descended == climbed)

	-- D. o cérebro: com SÓ uma orbe de telhado no mapa, um bot vai buscá-la --------------------------------------------------
	local target
	for _, item in LootService.Items do
		if item.Kind == "Orb" and not item.Taken and item.Model.Parent and item.Position.Y > BotParkour.ROOF_Y and #BotParkour.Plan(item.Position) > 0 then
			-- dentro da zona segura (fora dela o gás encolhe e remove o loot) e, entre essas, a mais alta
			if ZoneService.IsInside(item.Position) and (not target or item.Position.Y > target.Position.Y) then target = item end
		end
	end
	check("Há uma orbe de telhado com subida planejada para o teste do cérebro", target ~= nil)
	local startedBefore, okBefore = BotParkour.Stats.Started, BotParkour.Stats.Ok
	if target then
		local saved = {}
		for _, item in LootService.Items do
			if item ~= target and not item.Claimed then
				item.Claimed = true
				table.insert(saved, item)
			end
		end
		local t1 = os.clock()
		local got = waitFor(function() return target.Taken or not target.Model.Parent end, 120)
		local took = os.clock() - t1
		for _, item in saved do
			if item.Model.Parent and not item.Taken then item.Claimed = false end
		end
		check(("Cérebro: um bot coletou a orbe do telhado (y=%.0f, %.0f s)"):format(target.Position.Y, took), got and true or false)
		check(("Cérebro: a coleta passou pela escalada (subidas começadas +%d, concluídas +%d)"):format(
			BotParkour.Stats.Started - startedBefore, BotParkour.Stats.Ok - okBefore), BotParkour.Stats.Ok > okBefore)
	end

	return Tests._report(results)
end

function Tests._report(results): string
	local pass, fail, lines = 0, 0, {}
	for _, r in results do
		if r.pass then pass += 1 else fail += 1 end
		table.insert(lines, ("%s %s%s"):format(r.pass and "PASS" or "FAIL", r.name, (not r.pass and r.detail) and (" [" .. r.detail .. "]") or ""))
	end
	table.insert(lines, ("== %d passaram, %d falharam =="):format(pass, fail))
	return table.concat(lines, "\n")
end

return Tests
