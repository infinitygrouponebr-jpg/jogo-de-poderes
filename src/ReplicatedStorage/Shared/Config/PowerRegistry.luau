-- Índice único de todos os poderes. Para adicionar um poder: crie um ModuleScript em Config/Powers.
local Powers = script.Parent:WaitForChild("Powers")

local registry = {}
local list = {}
for _, m in Powers:GetChildren() do
	if m:IsA("ModuleScript") then
		local def = require(m)
		assert(def.Id == m.Name, "Id do poder deve ser igual ao nome do módulo: " .. m.Name)
		registry[def.Id] = def
		table.insert(list, def)
	end
end
table.sort(list, function(a, b) return a.Id < b.Id end)

local PowerRegistry = {}
function PowerRegistry.Get(id: string) return registry[id] end
function PowerRegistry.All() return list end

-- Somente para testes: registra/remove um poder falso (os testes de inventário precisam de poderes além dos 3 do jogo).
function PowerRegistry.AddTestPower(def)
	registry[def.Id] = def
	table.insert(list, def)
end
function PowerRegistry.RemoveTestPower(id: string)
	registry[id] = nil
	for i = #list, 1, -1 do
		if list[i].Id == id then table.remove(list, i) end
	end
end
return PowerRegistry
