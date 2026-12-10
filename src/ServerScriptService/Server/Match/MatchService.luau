-- Máquina de estados da partida: Waiting → Countdown → Drop → InMatch → Result → (reset).
-- Preparada para Solo, Duplas e Esquadrões (times via MatchRules; modo em Config/Match).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Balance = require(RS.Shared.Config.Balance)
local MatchConfig = require(RS.Shared.Config.Match)
local Signal = require(RS.Shared.Utilities.Signal)
local Clock = require(RS.Shared.Utilities.Clock)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local PowerService = require(script.Parent.Parent.Powers.PowerService)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local MatchRules = require(script.Parent.MatchRules)
local DropService = require(script.Parent.DropService)
local PlayerData = require(script.Parent.Parent.PlayerData.PlayerData)
local MatchLog = require(script.Parent.Parent.Core.MatchLog)
local RunService = game:GetService("RunService")

local MatchService = {}
MatchService.StateChanged = Signal.new() -- (novoEstado)

-- Jogadores falsos (bots): o BotService liga este gancho (o MatchService não depende dele, evita ciclo de require).
--   Count(reais) -> quantos bots entram com `reais` jogadores de verdade
--   Fill(reais) -> lista de entidades de bots já registradas e prontas para a queda (bloqueia até terminar)
--   Clear() -> remove os bots da partida
-- Para a partida, um bot é um participante comum (roster com Player = nil).
MatchService.BotHook = nil

Players.CharacterAutoLoads = false
EntityService.AllyCheck = MatchRules.AreAllies

local state = "Waiting"
local stateEndsAt = 0
local roster = {}             -- { { Player, Entity, Name } } da partida atual
local rosterByEntity = {}     -- [entity] = entry
local eliminationOrder = {}   -- entidades na ordem em que foram eliminadas
local lastResult = nil
local matchStart = 0

-- Atributos Dev* só valem no Studio: em servidores publicados são ignorados (nada de teste vaza para produção).
local function devAttr(name: string)
	if not RunService:IsStudio() then return nil end
	return Workspace:GetAttribute(name)
end

-- Tempos configuráveis para teste (atributos do Workspace; remover antes de publicar).
local function countdownSeconds(): number
	return devAttr("DevCountdown") or Balance.Match.Countdown
end

local function resultSeconds(): number
	return devAttr("DevResultTime") or Balance.Match.ResultTime
end

local function dropSeconds(): number
	return devAttr("DevDropSeconds") or MatchConfig.Drop.MaxSeconds
end

local function minPlayers(): number
	return devAttr("DevMinPlayers") or Balance.Match.MinPlayers
end

-- Quantos participantes a partida deve ter (jogadores de verdade + bots que vão entrar): o loot é dimensionado por isso.
function MatchService.GetExpectedParticipants(): number
	local real = #Players:GetPlayers()
	local hook = MatchService.BotHook
	return real + (hook and hook.Count(real) or 0)
end

local function rosterEntities()
	local list = {}
	for _, r in roster do table.insert(list, r.Entity) end
	return list
end

local function aliveCount(): number
	local n = 0
	for _, r in roster do
		if r.Entity.Alive and (r.Player == nil or r.Player.Parent) then n += 1 end
	end
	return n
end

local function broadcast()
	Workspace:SetAttribute("MatchState", state)
	Remotes.MatchState:FireAllClients(state, stateEndsAt, aliveCount(), lastResult)
end

local function setState(newState: string, duration: number?)
	state = newState
	stateEndsAt = duration and (Clock.Now() + duration) or 0
	MatchService.StateChanged:Fire(newState)
	broadcast()
end

function MatchService.GetState(): string
	return state
end

function MatchService.GetResult()
	return lastResult
end

function MatchService.IsCombatAllowed(): boolean
	return state == "InMatch" or devAttr("DevCombatAlways") == true
end

-- Pegar itens: libera para cada um assim que POUSA (e.Dropping = false), sem esperar os outros (bots e jogadores) terminarem a
-- queda. Antes, o estado Drop só acabava quando o último pousava e quem caía primeiro ficava parado sem poder coletar.
-- Combate continua só em InMatch (ninguém é atacado enquanto outros ainda caem).
function MatchService.CanLoot(e: any): boolean
	if state == "InMatch" or devAttr("DevCombatAlways") == true then return true end
	return state == "Drop" and e ~= nil and e.Dropping ~= true
end

-- Participantes da partida atual (roster): o espectador (Match/EliminationService) escolhe quem acompanhar entre os vivos.
function MatchService.IsParticipant(e: any): boolean
	return e ~= nil and rosterByEntity[e] ~= nil
end

function MatchService.AliveParticipants(): { any }
	local out = {}
	for _, r in roster do
		if r.Entity.Alive and (r.Player == nil or r.Player.Parent) then table.insert(out, r.Entity) end
	end
	return out
end

local function lobbyOpen(): boolean
	return state ~= "Drop" and state ~= "InMatch"
end

local function loadCharacter(player: Player)
	if player.Parent then
		pcall(function() player:LoadCharacter() end)
	end
end

local function markEliminated(e)
	if rosterByEntity[e] and not table.find(eliminationOrder, e) then
		table.insert(eliminationOrder, e)
	end
end

-- Jogadores ------------------------------------------------------------------------------

Players.PlayerAdded:Connect(function(player)
	if lobbyOpen() then task.defer(loadCharacter, player) end
end)
for _, p in Players:GetPlayers() do
	if lobbyOpen() and not p.Character then task.defer(loadCharacter, p) end
end

-- Fora da partida (treino no lobby) o jogador renasce; dentro da partida, ele é eliminado.
EntityService.Died:Connect(function(e)
	if state == "InMatch" or state == "Drop" then markEliminated(e) end
	if e.Player and lobbyOpen() then
		-- (o estado pode mudar nesses 3 s: se a partida começou, quem decide é o roster, não este respawn)
		task.delay(3, function()
			if lobbyOpen() then loadCharacter(e.Player) end
		end)
	end
	broadcast()
end)

Players.PlayerRemoving:Connect(function(player)
	for _, r in roster do
		if r.Player == player then markEliminated(r.Entity) end
	end
end)

-- Quem sai no meio da partida também registra a partida (Matches, Kills, Damage, recompensa pela colocação em que saiu).
-- Roda antes do Save de saída (PlayerData.OnLeaving), senão o perfil já teria sido gravado e removido.
PlayerData.OnLeaving(function(player)
	if state ~= "InMatch" and state ~= "Drop" then return end
	for _, r in roster do
		if r.Player == player and not r.Recorded then
			markEliminated(r.Entity)
			local placement = #roster - (table.find(eliminationOrder, r.Entity) or #eliminationOrder) + 1
			local kills = r.Entity.MatchStats.Kills
			PlayerData.RecordMatch(player, {
				Placement = placement, Kills = kills, Damage = math.floor(r.Entity.MatchStats.Damage),
				Winner = false, Reward = MatchRules.ComputeReward(placement, kills), Mode = MatchConfig.Mode,
			})
			r.Recorded = true
		end
	end
end)

-- Resultado ---------------------------------------------------------------------------------

local function buildResult()
	local total = #roster
	local winners, winnerNames = {}, {}
	for _, r in roster do
		if r.Entity.Alive and (r.Player == nil or r.Player.Parent) then
			winners[r.Entity] = true
			table.insert(winnerNames, r.Name)
		end
	end

	local placementOf = {}
	for e in winners do placementOf[e] = 1 end
	for k, e in eliminationOrder do
		placementOf[e] = total - k + 1
	end

	local players = {}
	for _, r in roster do
		local e = r.Entity
		local used = {}
		for id in e.MatchStats.PowersUsed do table.insert(used, id) end
		table.sort(used)
		local cardIds = {}
		for _, c in e.Cards do table.insert(cardIds, c.Id) end
		local placement = placementOf[e] or total
		local kills = e.MatchStats.Kills
		table.insert(players, {
			Name = r.Name, Placement = placement, Kills = kills, Damage = math.floor(e.MatchStats.Damage),
			PowersUsed = used, CardsCollected = e.MatchStats.CardsCollected, Cards = cardIds,
			Reward = MatchRules.ComputeReward(placement, kills), Winner = winners[e] == true,
		})
	end
	table.sort(players, function(a, b)
		if a.Placement ~= b.Placement then return a.Placement < b.Placement end
		return a.Name < b.Name
	end)

	for _, r in roster do
		for _, entry in players do
			if entry.Name == r.Name and r.Player and r.Player.Parent and not r.Recorded then
				PlayerData.RecordMatch(r.Player, {
					Placement = entry.Placement, Kills = entry.Kills, Damage = entry.Damage,
					Winner = entry.Winner, Reward = entry.Reward, Mode = MatchConfig.Mode,
				})
			end
		end
	end

	return {
		Mode = MatchConfig.Mode, Winners = winnerNames, Duration = math.floor(Clock.Now() - matchStart),
		Players = players,
	}
end

-- Ciclo ---------------------------------------------------------------------------------------

local function prepareRoster()
	table.clear(roster)
	table.clear(rosterByEntity)
	table.clear(eliminationOrder)
	for _, p in Players:GetPlayers() do
		local e = EntityService.GetFromPlayer(p)
		if not p.Character or (e and not e.Alive) then
			-- sem personagem, ou morto no lobby (o respawn de 3 s não vale mais): nasce de novo para entrar na partida
			loadCharacter(p)
			e = nil
		end
		if not e then
			for _ = 1, 30 do
				task.wait(0.1)
				e = EntityService.GetFromPlayer(p)
				if e and e.Alive then break end
			end
		end
		if e and e.Alive then
			PowerService.ResetEntity(e)
			local entry = { Player = p, Entity = e, Name = p.Name }
			table.insert(roster, entry)
			rosterByEntity[e] = entry
		end
	end
	-- completa com bots (jogadores falsos) até o tamanho da partida
	local hook = MatchService.BotHook
	if hook and #roster > 0 then
		local ok, bots = pcall(hook.Fill, #roster)
		if ok and bots then
			for _, e in bots do
				PowerService.ResetEntity(e)
				local entry = { Player = nil, Entity = e, Name = e.Model.Name, Bot = true }
				table.insert(roster, entry)
				rosterByEntity[e] = entry
			end
		elseif not ok then
			warn("[Bots] falha ao criar os bots: " .. tostring(bots))
		end
	end
end

local function clearMatch(entities)
	local hook = MatchService.BotHook
	if hook then pcall(hook.Clear) end
	MatchLog.Abort() -- (no fim normal o relatório já foi gerado; aqui só descarta uma partida interrompida)
	for _, e in entities do e.TeamId = nil end
	table.clear(roster)
	table.clear(rosterByEntity)
	table.clear(eliminationOrder)
	lastResult = nil
end

local function runMatch()
	lastResult = nil
	setState("Drop", dropSeconds())
	prepareRoster()
	local entities = rosterEntities()
	local mode = devAttr("DevMode") or MatchConfig.Mode
	local teamSize = devAttr("DevTeamSize") or MatchRules.TeamSizeForMode(mode)
	MatchRules.AssignTeams(entities, teamSize)
	MatchLog.Begin(roster, { Mode = mode, TeamSize = teamSize })
	MatchLog.Phase("Drop")
	DropService.Run(entities, nil, { MaxSeconds = dropSeconds() })
	if #Players:GetPlayers() == 0 then clearMatch(entities) return end -- todos saíram durante a descida

	matchStart = Clock.Now()
	MatchLog.Phase("InMatch")
	setState("InMatch")
	local total = #roster
	while true do
		task.wait(0.5)
		local teams = MatchRules.AliveTeams(entities)
		if (total > 1 and teams <= 1) or teams == 0 then break end
		if #Players:GetPlayers() == 0 then clearMatch(entities) return end -- todos saíram: limpa e volta ao Waiting
	end

	lastResult = buildResult()
	MatchLog.End(lastResult)
	setState("Result", resultSeconds())
	task.wait(resultSeconds())

	-- Reset: descarta progressão temporária recarregando os personagens.
	clearMatch(entities)
	for _, p in Players:GetPlayers() do loadCharacter(p) end
end

task.spawn(function()
	while true do
		setState("Waiting")
		while #Players:GetPlayers() < minPlayers() do task.wait(1) end

		-- Este é o lugar da partida: o lobby (outro lugar) já reuniu os jogadores. Com Countdown = 0 não há
		-- contagem: a queda começa assim que há jogador suficiente.
		local aborted = false
		if countdownSeconds() > 0 then
			setState("Countdown", countdownSeconds())
			local endsAt = Clock.Now() + countdownSeconds()
			while Clock.Now() < endsAt do
				task.wait(0.5)
				if #Players:GetPlayers() < minPlayers() then aborted = true break end
			end
		end
		if not aborted then runMatch() end
	end
end)

return MatchService
