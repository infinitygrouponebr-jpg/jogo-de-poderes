-- Testes dos bots com as caixas de suprimentos: com SÓ uma caixa livre no mapa, um bot vai até ela, segura F e a abre (no chão e,
-- depois, num telhado, passando pela escalada do BotParkour). PRECISA rodar no jogo REAL com uma partida em andamento e bots
-- (como o BotParkourTests): Script temporário no ServerScriptService (compartilha os módulos do jogo), resultado num atributo:
--   workspace:SetAttribute("DevDropSeconds", 5); workspace:SetAttribute("DevNoMovementCheck", true)  -- só vale na sessão de Play
--   workspace:SetAttribute("CrateBotResult", require(game.ServerScriptService.Server.Tests.CrateBotTests).RunAll())
local Server = script.Parent.Parent
local MatchService = require(Server.Match.MatchService)
local LootService = require(Server.Loot.LootService)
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

-- deixa SÓ `target` livre: o resto do loot fica "reivindicado" (o cérebro ignora) até o fim do teste
local function isolate(target)
	local saved = {}
	for _, item in LootService.Items do
		if item ~= target and not item.Claimed then
			item.Claimed = true
			table.insert(saved, item)
		end
	end
	return function()
		for _, item in saved do
			if item.Model.Parent and not item.Taken then item.Claimed = false end
		end
	end
end

function Tests.RunAll()
	local results = {}
	local function check(name: string, cond: any, detail: any?)
		table.insert(results, { name = name, pass = cond and true or false, detail = detail ~= nil and tostring(detail) or nil })
	end

	local inMatch = waitFor(function() return MatchService.GetState() == "InMatch" end, 150)
	check("Partida chegou em InMatch", inMatch, MatchService.GetState())
	if not inMatch then return Tests._report(results) end

	local ground, roof
	local center = ZoneService.Current() or Vector3.zero
	for _, item in LootService.Items do
		if item.Kind == "Crate" and not item.Taken and item.Model.Parent and ZoneService.IsInside(item.Position) then
			if item.Position.Y > BotParkour.ROOF_Y then
				if #BotParkour.Plan(item.Position) > 0 and (not roof or item.Position.Y > roof.Position.Y) then roof = item end
			elseif not ground or (item.Position - center).Magnitude < (ground.Position - center).Magnitude then
				ground = item -- a mais perto do centro da zona (os bots estão por perto no começo)
			end
		end
	end
	check("Há caixa no chão dentro da zona", ground ~= nil)
	check("Há caixa de telhado dentro da zona com subida planejada", roof ~= nil)

	for _, case in { { "chão", ground }, { "telhado", roof } } do
		local label, target = case[1], case[2]
		if target then
			target.Data.Contents = { { Type = "Card", CardId = "Vitality", Rarity = "Rare" }, { Type = "Card", CardId = "Agility", Rarity = "Common" } }
			local restore = isolate(target)
			local before = BotParkour.Stats.Ok
			local t0 = os.clock()
			local got = waitFor(function() return target.Taken or not target.Model.Parent end, 150)
			local took = os.clock() - t0
			restore()
			check(("Bot abriu a caixa do %s (y=%.0f, %.0f s)"):format(label, target.Position.Y, took), got and true or false)
			if label == "telhado" then
				check(("Bot subiu para pegar a caixa do telhado (escaladas concluídas +%d)"):format(BotParkour.Stats.Ok - before), BotParkour.Stats.Ok > before)
			end
			check("A caixa aberta saiu da lista de loot e o prompt foi desligado", target.Taken and not target.Prompt.Enabled and LootService.Items[target.Model] == nil)
			-- as 2 cartas saltam da caixa e um bot (que não está de cartas cheias) as pega do chão
			local drops = {}
			waitFor(function()
				for _, it in LootService.Items do
					if it.Kind == "Card" and not table.find(drops, it) then table.insert(drops, it) end
				end
				return #drops >= 2
			end, 3)
			check(("As cartas saíram da caixa do %s (%d itens)"):format(label, #drops), #drops == 2)
			local t1 = os.clock()
			local grabbed = waitFor(function()
				for _, it in drops do
					if not it.Taken then return false end
				end
				return #drops > 0
			end, 90)
			check(("Bots pegaram as cartas do chão (%.0f s)"):format(os.clock() - t1), grabbed and true or false)
		end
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
