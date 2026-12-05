-- Ambiente dos testes de integração: os bonecos de treino do mapa (tag CombatDummy + Respawn) ficam no caminho dos
-- projéteis e da área dos testes (o Projétil de Fogo explode neles, a corrente do raio os escolhe como alvo) e
-- contaminam os resultados. Os testes os guardam em ServerStorage e os tiram da lista de alvos (Alive = false)
-- enquanto rodam, e devolvem tudo ao mapa no fim.
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local EntityService = require(script.Parent.Parent.Combat.EntityService)
local PowerRegistry = require(game:GetService("ReplicatedStorage").Shared.Config.PowerRegistry)

local TestEnv = {}

local fakes = {}

-- Poder falso (cópia do Projétil de Fogo, raridade Rare) só para testar inventário/loot/substituição; sai do registro
-- quando o teste termina (a função devolvida por HideTrainingDummies).
function TestEnv.AddPower(id: string): string
	local def = table.clone(PowerRegistry.Get("Fireball"))
	def.Id = id
	def.Name = "Poder de Teste " .. id
	def.Rarity = "Rare"
	PowerRegistry.AddTestPower(def)
	table.insert(fakes, id)
	return id
end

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
		for _, id in fakes do PowerRegistry.RemoveTestPower(id) end
		table.clear(fakes)
		for _, h in hidden do
			if h.Model.Parent == ServerStorage and h.Parent and h.Parent.Parent then h.Model.Parent = h.Parent end
			local hum = h.Model:FindFirstChildOfClass("Humanoid")
			if h.Entity and hum and hum.Health > 0 then h.Entity.Alive = true end
		end
	end
end

return TestEnv
