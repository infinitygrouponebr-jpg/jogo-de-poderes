-- Progressão PERMANENTE (estatísticas, moedas, histórico, cosméticos). Nada aqui afeta o combate.
--  * UpdateAsync com trava de sessão (JobId + horário): outro servidor não sobrescreve a sessão ativa.
--  * Retentativas com backoff; se não conseguir carregar, o jogador joga em modo temporário (sem salvar).
--  * Autosave escalonado, salvamento ao sair e em BindToClose; esquema versionado com reconciliação.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ProfileStore = require(script.Parent.ProfileStore)

local PlayerData = {}

local STORE_NAME = "PowerBR_Profiles_v1"
local SCHEMA_VERSION = 1
local CONFIG = {
	LockTimeout = 300,       -- s: trava considerada abandonada (servidor caiu)
	AutosaveInterval = 120,  -- s
	LoadAttempts = 5,
	SaveAttempts = 4,
	BackoffBase = 1,         -- s (1, 2, 4, 8...)
	HistoryLimit = 10,
}
PlayerData.Config = CONFIG

local backend = ProfileStore.Real(STORE_NAME)
local fallbackWarned = false
local profiles = {}   -- [Player] = { Data, ReadOnly, Dirty, Key, Loaded }

local function newProfile()
	return {
		Version = SCHEMA_VERSION,
		Stats = { Matches = 0, Wins = 0, Kills = 0, Damage = 0 },
		Coins = 0,
		History = {},
		Cosmetics = {},
	}
end

-- Completa campos que faltam (novas versões) sem apagar nada existente.
local function reconcile(data, template)
	for k, v in template do
		if data[k] == nil then
			data[k] = ProfileStore.DeepCopy(v)
		elseif type(v) == "table" and type(data[k]) == "table" and k ~= "History" and k ~= "Cosmetics" then
			reconcile(data[k], v)
		end
	end
end

local migrations = {} -- [versãoOrigem] = function(data) -> data  (ex.: migrations[1] migra 1→2)
local function migrate(data)
	while (data.Version or 1) < SCHEMA_VERSION do
		local m = migrations[data.Version or 1]
		if not m then break end
		data = m(data)
	end
	data.Version = SCHEMA_VERSION
	reconcile(data, newProfile())
	return data
end

function PlayerData.SetBackend(b)
	backend = b
end

function PlayerData.GetBackend()
	return backend
end

local function jobId(): string
	return game.JobId ~= "" and game.JobId or "studio"
end

-- Tenta executar op() com backoff. Em Studio sem acesso à API, cai para memória (uma vez, com aviso).
local function withRetry(attempts: number, op)
	local lastErr
	for i = 1, attempts do
		local ok, result = op()
		if ok then return true, result end
		lastErr = result
		local msg = tostring(result):lower()
		if RunService:IsStudio() and backend.Kind == "Real" and (msg:find("studio") or msg:find("publish") or msg:find("api services") or msg:find("not allowed")) then
			if not fallbackWarned then
				fallbackWarned = true
				warn("[PlayerData] DataStore indisponível no Studio (" .. tostring(result) .. "). Usando armazenamento em memória.")
			end
			backend = ProfileStore.Memory()
			return withRetry(attempts, op)
		end
		if i < attempts then task.wait(CONFIG.BackoffBase * 2 ^ (i - 1)) end
	end
	return false, lastErr
end

local function keyFor(player: Player): string
	return "Player_" .. player.UserId
end

local function publish(player: Player)
	local p = profiles[player]
	if not p then return end
	local d = p.Data
	player:SetAttribute("Wins", d.Stats.Wins)
	player:SetAttribute("Kills", d.Stats.Kills)
	player:SetAttribute("Matches", d.Stats.Matches)
	player:SetAttribute("Coins", d.Coins)
	player:SetAttribute("ProfileReadOnly", p.ReadOnly)
end

-- Solta a nossa trava sem mexer nos dados (jogador saiu durante o Load; dados de versão que este servidor não entende).
local function releaseLock(key: string)
	withRetry(CONFIG.SaveAttempts, function()
		return backend.Update(key, function(old)
			if old and old.Lock and old.Lock.JobId == jobId() then
				old.Lock = nil
				return old
			end
			return nil
		end)
	end)
end

-- Carrega (bloqueia). Retorna true se carregou com trava; false = modo temporário.
function PlayerData.Load(player: Player): boolean
	local key = keyFor(player)
	local locked = false
	local ok, result = withRetry(CONFIG.LoadAttempts, function()
		locked = false
		return backend.Update(key, function(old)
			old = old or newProfile()
			local lock = old.Lock
			if lock and lock.JobId ~= jobId() and os.time() - lock.Time < CONFIG.LockTimeout then
				locked = true
				return nil -- sessão ativa em outro servidor: não altera nada
			end
			old.Lock = { JobId = jobId(), Time = os.time() }
			return old
		end)
	end)

	local profile
	if ok and result and not locked and (result.Version or 1) > SCHEMA_VERSION then
		-- dados gravados por uma versão mais nova do jogo (rollback): este servidor não os entende. Nunca rebaixa nem grava por
		-- cima; solta a trava e joga em modo temporário.
		releaseLock(key)
		profile = { Data = newProfile(), ReadOnly = true, Dirty = false, Key = key, Loaded = false }
		warn(("[PlayerData] %s: dados na versão %d, este servidor entende até a %d. Modo temporário, nada será gravado."):format(player.Name, result.Version, SCHEMA_VERSION))
	elseif ok and result and not locked then
		profile = { Data = migrate(result), ReadOnly = false, Dirty = false, Key = key, Loaded = true }
	else
		-- sem acesso ou preso por outro servidor: dados temporários, nunca gravados (evita sobrescrever)
		profile = { Data = newProfile(), ReadOnly = true, Dirty = false, Key = key, Loaded = false }
		warn(("[PlayerData] %s em modo temporário (%s)"):format(player.Name, locked and "sessão ativa em outro servidor" or tostring(result)))
	end
	if player.Parent == nil then
		-- o jogador saiu durante o Load: a transformação já gravou a nossa trava e ninguém a solta (onLeave não vê perfil).
		-- Solta aqui, sem mexer nos dados, para ele entrar em outro servidor sem cair em modo temporário.
		if profile.Loaded then releaseLock(key) end
		return false
	end
	profiles[player] = profile
	publish(player)
	return profile.Loaded
end

-- Grava (e opcionalmente libera a trava). Retorna true se gravou.
local function saveNow(player: Player, release: boolean?): boolean
	local p = profiles[player]
	if not p or p.ReadOnly then return false end
	if not p.Dirty and not release then
		-- apenas renova a trava
	end
	local snapshot = ProfileStore.DeepCopy(p.Data)
	local lost = false
	local ok = withRetry(CONFIG.SaveAttempts, function()
		lost = false -- a transformação pode rodar mais de uma vez
		return backend.Update(p.Key, function(old)
			if old and old.Lock and old.Lock.JobId ~= jobId() and os.time() - old.Lock.Time < CONFIG.LockTimeout then
				lost = true
				return nil -- perdemos a trava: não sobrescreve a sessão de outro servidor
			end
			local new = ProfileStore.DeepCopy(snapshot)
			new.Lock = (not release) and { JobId = jobId(), Time = os.time() } or nil
			return new
		end)
	end)
	if ok and lost then
		-- nada foi gravado: não é sucesso. O perfil vira somente leitura para não tentar sobrescrever o outro servidor.
		p.ReadOnly = true
		warn(("[PlayerData] %s perdeu a trava de sessão para outro servidor; progresso desta sessão NÃO foi salvo"):format(player.Name))
		publish(player)
		return false
	end
	if ok then p.Dirty = false end
	return ok
end

-- Um Save por jogador de cada vez: o autosave que ainda está no ar não pode confirmar depois do Save de saída e regravar
-- um retrato mais velho com a trava de volta. Quem chega depois espera e tira o retrato novo.
function PlayerData.Save(player: Player, release: boolean?): boolean
	local p = profiles[player]
	if not p or p.ReadOnly then return false end
	while p.Saving do task.wait(0.05) end
	if p.ReadOnly then return false end
	p.Saving = true
	local ok, result = pcall(saveNow, player, release)
	p.Saving = false
	if not ok then error(result, 0) end
	return result
end

function PlayerData.Get(player: Player)
	local p = profiles[player]
	return p and p.Data or nil
end

function PlayerData.IsReadOnly(player: Player): boolean
	local p = profiles[player]
	return p == nil or p.ReadOnly
end

-- Registra o resultado de uma partida (única porta de escrita das estatísticas).
-- info: { Placement, Kills, Damage, Winner, Reward, Mode }
function PlayerData.RecordMatch(player: Player, info)
	local p = profiles[player]
	if not p then return false end
	local d = p.Data
	local function clean(n): number
		n = tonumber(n) or 0
		if n ~= n or n < 0 then return 0 end
		return math.floor(math.min(n, 1e9))
	end
	local kills, damage, reward = clean(info.Kills), clean(info.Damage), clean(info.Reward)
	d.Stats.Matches += 1
	d.Stats.Kills += kills
	d.Stats.Damage += damage
	if info.Winner then d.Stats.Wins += 1 end
	d.Coins += reward
	table.insert(d.History, 1, { Time = os.time(), Placement = info.Placement, Kills = kills, Mode = info.Mode, Reward = reward, Winner = info.Winner == true })
	while #d.History > CONFIG.HistoryLimit do table.remove(d.History) end
	p.Dirty = true
	publish(player)
	return true
end

-- Ciclo de vida -------------------------------------------------------------------------------------------
local loading = {}
local function onJoin(player: Player)
	if profiles[player] or loading[player] then return end -- evita carga dupla (PlayerAdded + laço inicial)
	loading[player] = true
	task.spawn(function()
		PlayerData.Load(player)
		loading[player] = nil
	end)
end

-- Ganchos chamados antes do Save de saída (ex.: a partida registra quem sai no meio dela).
local leaveHooks = {}
function PlayerData.OnLeaving(fn: (Player) -> ())
	table.insert(leaveHooks, fn)
end

function PlayerData.RunLeaveHooks(player: Player)
	for _, fn in leaveHooks do
		local ok, err = pcall(fn, player)
		if not ok then warn("[PlayerData] gancho de saída falhou: " .. tostring(err)) end
	end
end

local function onLeave(player: Player)
	PlayerData.RunLeaveHooks(player)
	local p = profiles[player]
	if p then
		PlayerData.Save(player, true)
		profiles[player] = nil
	end
end

Players.PlayerAdded:Connect(onJoin)
for _, pl in Players:GetPlayers() do onJoin(pl) end
Players.PlayerRemoving:Connect(onLeave)

-- Autosave escalonado (um jogador por vez para não estourar o limite de requisições)
task.spawn(function()
	while true do
		task.wait(CONFIG.AutosaveInterval)
		for pl, p in table.clone(profiles) do
			if pl.Parent and not p.ReadOnly then
				PlayerData.Save(pl, false)
				task.wait(1)
			end
		end
	end
end)

game:BindToClose(function()
	if RunService:IsStudio() then
		-- no Studio o fechamento é rápido; ainda assim tenta salvar tudo
	end
	local pending = 0
	for pl in table.clone(profiles) do
		pending += 1
		task.spawn(function()
			PlayerData.Save(pl, true)
			pending -= 1
		end)
	end
	local t = os.clock()
	while pending > 0 and os.clock() - t < 25 do task.wait(0.1) end
end)

PlayerData._Migrations = migrations
return PlayerData
