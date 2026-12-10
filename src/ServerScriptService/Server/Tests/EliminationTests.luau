-- Testes da eliminação (Match/EliminationService): corpo desmaia, quem morreu escolhe assistir/sair, bots entram na lista, alvo que morre troca.
-- PRECISA rodar dentro do jogo REAL, com uma partida em andamento e um jogador de verdade (as outras suítes montam o próprio mundo; esta
-- usa os serviços do jogo, porque o EliminationService reage a eventos deles). Como o `require` do execute_luau cria cópias separadas, rode
-- por um Script temporário no ServerScriptService (ele compartilha os módulos do jogo):
--   workspace:SetAttribute("DevDropSeconds", 5)  -- no início do Script (só vale na sessão de Play)
--   local T = require(game.ServerScriptService.Server.Tests.EliminationTests)
--   workspace:SetAttribute("EliminationTestResult", T.RunAll())   -- espera sozinho a partida chegar em InMatch
local Players = game:GetService("Players")

local Server = script.Parent.Parent
local EntityService = require(Server.Combat.EntityService)
local CombatService = require(Server.Combat.CombatService)
local MatchService = require(Server.Match.MatchService)
local EliminationService = require(Server.Match.EliminationService)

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

local function kill(victim, source, powerId: string)
	-- o teto por golpe (Balance.Damage.MaxSingleHit) é menor que a vida: vários golpes
	for _ = 1, 8 do
		if not victim.Alive then break end
		CombatService.ApplyDamage(victim, 9999, { Source = source, PowerId = powerId })
	end
end

function Tests.RunAll()
	local results = {}
	local function check(name: string, cond: any, detail: any?)
		table.insert(results, { name = name, pass = cond and true or false, detail = detail ~= nil and tostring(detail) or nil })
	end

	local player = waitFor(function() return Players:GetPlayers()[1] end, 30)
	if not player then return "FAIL sem jogador na partida de teste" end
	check("Fora da partida/sem eliminação: Handle recusa", EliminationService.Handle(player, "Next") == false)
	check("Fora da partida/sem eliminação: Leave recusa", EliminationService.Leave(player) == "Denied")

	local inMatch = waitFor(function() return MatchService.GetState() == "InMatch" end, 150)
	check("Partida chegou em InMatch", inMatch, MatchService.GetState())
	if not inMatch then return Tests._report(results) end

	local e = waitFor(function()
		local x = EntityService.GetFromPlayer(player)
		return x and x.Alive and MatchService.IsParticipant(x) and x or nil
	end, 10)
	check("Jogador é participante vivo", e ~= nil)
	if not e then return Tests._report(results) end

	local bots = {}
	for _, x in MatchService.AliveParticipants() do
		if x.IsBot then table.insert(bots, x) end
	end
	check("Há bots vivos para ser matador e alvo", #bots >= 3, #bots)
	if #bots < 3 then return Tests._report(results) end
	local killerBot = bots[1]

	local char = e.Model
	kill(e, killerBot, "Fireball")
	task.wait(0.4)
	local st = EliminationService.GetState(player)
	check("Eliminado: fase Eliminated", st ~= nil and st.Phase == "Eliminated", st and st.Phase)
	check("Eliminado: matador e poder corretos", st ~= nil and st.Killer == killerBot and st.PowerId == "Fireball")
	check("Corpo recebe o Ragdoll", char:FindFirstChild("Ragdoll") ~= nil)
	task.wait(1.8)
	local torso = char:FindFirstChild("Torso") :: BasePart?
	local motorsOff = true
	local folder = char:FindFirstChild("RagdollConstraints")
	local motors = folder and folder:FindFirstChild("Motors")
	if motors then
		for _, v in motors:GetChildren() do
			if v:IsA("ObjectValue") and v.Value and (v.Value :: Motor6D).Enabled then motorsOff = false end
		end
	else
		motorsOff = false
	end
	check("Ragdoll ativo: juntas desligadas", motorsOff)
	check("Corpo caiu (torso fora da vertical)", torso ~= nil and math.abs(torso.CFrame.UpVector.Y) < 0.7, torso and torso.CFrame.UpVector.Y)

	-- ações
	check("Assistir quem eliminou", EliminationService.Handle(player, "Killer") == true)
	st = EliminationService.GetState(player)
	check("Spectating no matador", st.Phase == "Spectating" and st.Target == killerBot)
	check("Servidor move o foco de replicação para o alvo", player.ReplicationFocus == killerBot.Root)
	check("Pedidos seguidos são limitados", EliminationService.Handle(player, "Next") == false)
	task.wait(0.25)
	check("Próximo alvo", EliminationService.Handle(player, "Next") == true and EliminationService.GetState(player).Target ~= killerBot and EliminationService.GetState(player).Target ~= nil)
	local second = EliminationService.GetState(player).Target
	check("Alvo é bot vivo (bots entram na lista)", second.IsBot == true and second.Alive)
	task.wait(0.25)
	check("Anterior volta ao primeiro", EliminationService.Handle(player, "Prev") == true and EliminationService.GetState(player).Target == killerBot)
	task.wait(0.25)
	check("Nunca assiste a si mesmo", EliminationService.GetState(player).Target ~= e)

	-- o alvo morre: a câmera passa para outro vivo
	local watched = EliminationService.GetState(player).Target
	local other = bots[2] == watched and bots[3] or bots[2]
	kill(watched, other, "ElectricFist")
	local moved = waitFor(function()
		local s = EliminationService.GetState(player)
		return s and s.Target ~= watched and s.Target ~= nil and s.Target.Alive and s
	end, 5)
	check("Alvo eliminado: passa para outro vivo", moved ~= nil and moved.Phase == "Spectating")
	check("Novo alvo é o matador do anterior ou um vivo", moved ~= nil and moved.Target ~= watched)

	-- voltar/sair
	task.wait(0.25)
	check("Parar de assistir volta à escolha", EliminationService.Handle(player, "Stop") == true and EliminationService.GetState(player).Phase == "Eliminated")
	check("Foco de replicação volta ao normal", player.ReplicationFocus == nil)
	task.wait(0.25)
	local leave = EliminationService.Leave(player)
	check("Sair da partida (sem lobby configurado: só deixa o espectador)", leave == "Left" and EliminationService.GetState(player).Phase == "Left", leave)
	check("Depois de sair não há alvo", EliminationService.GetState(player).Target == nil and player.ReplicationFocus == nil)
	task.wait(0.25)
	check("Assistir de novo depois de sair", EliminationService.Handle(player, "Next") == true and EliminationService.GetState(player).Phase == "Spectating")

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
