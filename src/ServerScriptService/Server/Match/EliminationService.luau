-- Eliminação: o que acontece com quem morre numa partida.
--   • O corpo desmaia (ragdoll) em vez de ficar "travado em pé": a morte põe um NumberValue "Ragdoll" no personagem (o R6Ragdoll
--     faz o resto; vale para jogadores e bots).
--   • O jogador eliminado escolhe: ASSISTIR quem o eliminou (e depois trocar de alvo ◀ ▶) ou SAIR DA PARTIDA.
--   • Com StreamingEnabled o cliente só enxerga o que está perto do personagem dele: por isso quem decide o alvo é o servidor, que
--     move o `Player.ReplicationFocus` para a pessoa assistida (bots entram na lista: são jogadores falsos) e avisa o cliente
--     por SpectateState (ele só aponta a câmera).
--   • Sair: com Config/Lobby.PlaceId definido, teleporta para o lobby; sem lobby (hoje) o jogador só deixa o espectador e espera
--     o fim da partida (renasce na próxima).
-- Fases enviadas ao cliente: "Eliminated" (acabou de morrer: ver quem o eliminou), "Spectating", "Left", "None".
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local LobbyConfig = require(RS.Shared.Config.Lobby)
local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local MatchService = require(script.Parent.MatchService)
local Remotes = require(script.Parent.Parent.Core.Remotes)

local EliminationService = {}

-- [Player] = { Phase, Killer (entidade?), KillerName, PowerId, Cause, Target (entidade?), LastAction, LastTeleport }
local states: { [Player]: any } = {}

local ACTION_GAP = 0.15 -- intervalo mínimo entre pedidos do mesmo jogador

local function inMatchState(): boolean
	local st = MatchService.GetState()
	return st == "Drop" or st == "InMatch"
end

-- causas sem matador: o texto que o cliente mostra
local function causeText(powerId: string?): string?
	if powerId == "Zone" then return "pelo gás" end
	if powerId == "Fall" then return "por uma queda" end
	if powerId == "Meteor" then return "por um meteoro" end
	return "pelo ambiente"
end

local function push(player: Player)
	local st = states[player]
	if not player.Parent then return end
	if not st then
		Remotes.SpectateState:FireClient(player, { Phase = "None" })
		return
	end
	local target = st.Target
	local killerAlive = st.Killer ~= nil and st.Killer.Alive == true
	Remotes.SpectateState:FireClient(player, {
		Phase = st.Phase,
		KillerName = st.Killer and st.Killer.Model.Name or nil,
		KillerAlive = killerAlive,
		PowerId = st.PowerId,
		Cause = st.Cause,
		TargetName = target and target.Model.Name or nil,
		Alive = #MatchService.AliveParticipants(),
		CanTeleport = LobbyConfig.PlaceId ~= nil,
	})
end

local function setFocus(player: Player, entity: any?)
	-- ReplicationFocus: o servidor manda carregar o mundo em volta de quem está sendo assistido
	pcall(function()
		player.ReplicationFocus = entity and entity.Root or nil
	end)
end

local function clear(player: Player)
	if states[player] then
		states[player] = nil
		setFocus(player, nil)
		push(player)
	end
end

-- candidatos a alvo: participantes vivos, menos o próprio jogador
local function candidates(player: Player): { any }
	local list = {}
	for _, e in MatchService.AliveParticipants() do
		if e.Player ~= player and e.Root and e.Root.Parent then table.insert(list, e) end
	end
	-- ordem estável (nome) para o ◀ ▶ andar sempre na mesma sequência
	table.sort(list, function(a, b) return a.Model.Name < b.Model.Name end)
	return list
end

local function setTarget(player: Player, entity: any?)
	local st = states[player]
	if not st then return end
	st.Target = entity
	st.Phase = entity and "Spectating" or "Eliminated"
	setFocus(player, entity)
	push(player)
end

function EliminationService.GetState(player: Player)
	return states[player]
end

-- Pedido do jogador: "Killer" | "Next" | "Prev" | "Stop". Retorna true se mudou alguma coisa.
function EliminationService.Handle(player: Player, action: string): boolean
	local st = states[player]
	if not st or not inMatchState() then return false end
	local now = os.clock()
	if now - (st.LastAction or 0) < ACTION_GAP then return false end
	st.LastAction = now

	if action == "Stop" then
		setTarget(player, nil)
		return true
	elseif action == "Killer" then
		if st.Killer and st.Killer.Alive and st.Killer.Root and st.Killer.Root.Parent then
			setTarget(player, st.Killer)
			return true
		end
		-- quem eliminou já caiu (ou foi o gás): assiste o próximo vivo
		action = "Next"
	end
	if action == "Next" or action == "Prev" then
		local list = candidates(player)
		if #list == 0 then
			setTarget(player, nil)
			return false
		end
		local at = st.Target and table.find(list, st.Target) or nil
		local step = action == "Next" and 1 or -1
		local nextIndex
		if at then
			nextIndex = ((at - 1 + step) % #list) + 1
		else
			nextIndex = step > 0 and 1 or #list
		end
		setTarget(player, list[nextIndex])
		return true
	end
	return false
end

-- Sair da partida. Com lobby configurado teleporta; sem lobby, só encerra o espectador ("Left").
-- Retorna "Teleport" | "Left" | "Denied" | "Failed".
function EliminationService.Leave(player: Player): string
	local st = states[player]
	if not st or not inMatchState() then return "Denied" end
	local now = os.clock()
	if now - (st.LastAction or 0) < ACTION_GAP then return "Denied" end
	st.LastAction = now
	st.Target = nil
	setFocus(player, nil)
	if LobbyConfig.PlaceId then
		if now - (st.LastTeleport or -math.huge) < LobbyConfig.TeleportCooldown then return "Denied" end
		st.LastTeleport = now
		local ok, err = pcall(function()
			TeleportService:Teleport(LobbyConfig.PlaceId, player)
		end)
		if ok then
			st.Phase = "Left"
			push(player)
			return "Teleport"
		end
		warn("[Eliminação] teleporte para o lobby falhou: " .. tostring(err))
		st.Phase = "Left"
		push(player)
		return "Failed"
	end
	st.Phase = "Left"
	push(player)
	return "Left"
end

-- Morte: corpo desmaia (todos) e, se for jogador da partida, abre a escolha assistir/sair.
local function ragdoll(e)
	task.delay(0.05, function()
		local model = e.Model
		if model and model.Parent and not model:FindFirstChild("Ragdoll") then
			local v = Instance.new("NumberValue")
			v.Name = "Ragdoll"
			v.Value = 0 -- (força do impulso de rotação: 0 = só cai)
			v.Parent = model
		end
	end)
end

EntityService.Died:Connect(function(e)
	if EntityService.IsTraining(e) then return end
	ragdoll(e)
	-- quem assistia esta pessoa passa para quem a eliminou (ou o próximo vivo), depois de ver a queda
	task.delay(1.5, function()
		for player, st in states do
			if st.Target == e and st.Phase == "Spectating" and not e.Alive then
				local credit = e.LastDamager
				local killer = credit and credit.Entity
				if killer and killer.Alive and killer ~= (EntityService.GetFromPlayer(player)) and killer.Root and killer.Root.Parent then
					setTarget(player, killer)
				else
					local list = candidates(player)
					setTarget(player, list[1])
				end
			end
		end
	end)
end)

CombatService.Eliminated:Connect(function(victim, killer, powerId)
	local player = victim.Player
	if not player or not player.Parent or not inMatchState() then return end
	if not MatchService.IsParticipant(victim) then return end
	local cause = (killer == nil) and causeText(powerId) or nil
	states[player] = {
		Phase = "Eliminated", Killer = killer, PowerId = powerId, Cause = cause, Target = nil, LastAction = 0,
		LastTeleport = states[player] and states[player].LastTeleport or nil,
	}
	push(player)
end)

-- Fim da partida (ou nova): todo mundo volta ao normal.
MatchService.StateChanged:Connect(function(state)
	if state ~= "Drop" and state ~= "InMatch" then
		for player in states do clear(player) end
	end
end)

local function onCharacter(player: Player)
	player.CharacterAdded:Connect(function()
		-- renasceu (fim da partida ou lobby): sem espectador
		task.defer(clear, player)
	end)
end
Players.PlayerAdded:Connect(onCharacter)
for _, p in Players:GetPlayers() do onCharacter(p) end

Players.PlayerRemoving:Connect(function(player)
	states[player] = nil
end)

Remotes.Spectate.OnServerEvent:Connect(function(player, action)
	if type(action) ~= "string" or #action > 12 then return end
	EliminationService.Handle(player, action)
end)

Remotes.LeaveMatch.OnServerEvent:Connect(function(player)
	EliminationService.Leave(player)
end)

return EliminationService
