-- Regras puras de partida (sem efeitos colaterais): times, vencedor e recompensas.
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config.Match)

local MatchRules = {}

-- Divide entidades em times do tamanho pedido. Define e.TeamId. Retorna lista de times.
function MatchRules.AssignTeams(entities, teamSize: number, rng: Random?)
	rng = rng or Random.new()
	local shuffled = table.clone(entities)
	for i = #shuffled, 2, -1 do
		local j = rng:NextInteger(1, i)
		shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
	end
	local teams = {}
	for i, e in shuffled do
		local idx = math.floor((i - 1) / math.max(1, teamSize)) + 1
		teams[idx] = teams[idx] or { Id = idx, Members = {} }
		table.insert(teams[idx].Members, e)
		e.TeamId = idx
	end
	return teams
end

-- Quantidade de times com pelo menos um membro vivo (sem time = time de um).
function MatchRules.AliveTeams(entities): number
	local seen, count = {}, 0
	for _, e in entities do
		if e.Alive then
			local key = e.TeamId or e
			if not seen[key] then
				seen[key] = true
				count += 1
			end
		end
	end
	return count
end

function MatchRules.AreAllies(a, b): boolean
	return a.TeamId ~= nil and a.TeamId == b.TeamId
end

function MatchRules.ComputeReward(placement: number, kills: number): number
	local r = Config.Rewards
	return r.Participation + r.PerKill * kills + (r.Placement[placement] or 0)
end

function MatchRules.TeamSizeForMode(mode: string): number
	return Config.TeamSize[mode] or 1
end

return MatchRules
