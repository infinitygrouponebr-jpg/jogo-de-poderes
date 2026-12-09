-- Envia eventos de apresentação (VFX/UI/áudio) aos clientes. Nunca carrega lógica.
-- Relevância: eventos com posição só vão a quem está perto (Balance.Feedback.Radius). Jogadores sem personagem
-- (espectadores) recebem tudo. Projéteis guardam seus destinatários para o evento de fim chegar aos mesmos clientes.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local Balance = require(RS.Shared.Config.Balance)
local Remotes = require(script.Parent.Remotes)

local Feedback = {}

local GLOBAL = { Announce = true, Elimination = true }
local projectileRecipients = {}

local function positionOf(data): Vector3?
	if data.Position then return data.Position end
	if data.Origin then return data.Origin end
	if data.To then return data.To end
	local m = data.Model
	local root = m and m:FindFirstChild("HumanoidRootPart")
	return root and root.Position or nil
end

local function isNear(player: Player, pos: Vector3, radius: number): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return true end
	return (root.Position - pos).Magnitude <= radius
end

-- Observadores do servidor (ex.: bots tocam as animações dos golpes no próprio corpo). Só leem; nunca mudam o evento.
local observers: { [string]: { (any) -> () } } = {}
function Feedback.Observe(kind: string, fn: (any) -> ())
	local list = observers[kind]
	if not list then
		list = {}
		observers[kind] = list
	end
	table.insert(list, fn)
end

function Feedback.Broadcast(kind: string, data)
	local list = observers[kind]
	if list then
		for _, fn in list do task.spawn(fn, data) end
	end
	if GLOBAL[kind] then
		Remotes.CombatFeedback:FireAllClients(kind, data)
		return
	end

	if kind == "ProjectileEnd" then
		local set = projectileRecipients[data.Id]
		projectileRecipients[data.Id] = nil
		if set then
			for p in set do
				if p.Parent then Remotes.CombatFeedback:FireClient(p, kind, data) end
			end
		end
		return
	end

	local pos = positionOf(data)
	if not pos then
		Remotes.CombatFeedback:FireAllClients(kind, data)
		return
	end

	local radius = Balance.Feedback.Radius
	if kind == "ProjectileSpawn" then
		local finish = data.Direction and data.Range and (pos + data.Direction * data.Range) or pos
		local set = {}
		for _, p in Players:GetPlayers() do
			if isNear(p, pos, radius) or isNear(p, finish, radius) then
				set[p] = true
				Remotes.CombatFeedback:FireClient(p, kind, data)
			end
		end
		projectileRecipients[data.Id] = set
		return
	end

	for _, p in Players:GetPlayers() do
		if isNear(p, pos, radius) then
			Remotes.CombatFeedback:FireClient(p, kind, data)
		end
	end
end

function Feedback.To(player: Player, kind: string, data)
	Remotes.CombatFeedback:FireClient(player, kind, data)
end

return Feedback
