-- Ambiente dos testes de integração: os bonecos de treino do mapa (tag CombatDummy + Respawn) ficam no caminho dos
-- projéteis e da área dos testes (o Projétil de Fogo explode neles, a corrente do raio os escolhe como alvo) e
-- contaminam os resultados. Os testes os guardam em ServerStorage e os tiram da lista de alvos (Alive = false)
-- enquanto rodam, e devolvem tudo ao mapa no fim.
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local EntityService = require(script.Parent.Parent.Combat.EntityService)

local TestEnv = {}

function TestEnv.HideTrainingDummies(): () -> ()
	local hidden = {}
	for _, m in CollectionService:GetTagged("CombatDummy") do
		if m:IsA("Model") and m:GetAttribute("Respawn") == true and m:IsDescendantOf(workspace) then
			local e = EntityService.Get(m)
			table.insert(hidden, { Model = m, Parent = m.Parent, Entity = e })
			if e then e.Alive = false end
			m.Parent = ServerStorage
		end
	end
	return function()
		for _, h in hidden do
			if h.Model.Parent == ServerStorage and h.Parent and h.Parent.Parent then h.Model.Parent = h.Parent end
			local hum = h.Model:FindFirstChildOfClass("Humanoid")
			if h.Entity and hum and hum.Health > 0 then h.Entity.Alive = true end
		end
	end
end

return TestEnv
