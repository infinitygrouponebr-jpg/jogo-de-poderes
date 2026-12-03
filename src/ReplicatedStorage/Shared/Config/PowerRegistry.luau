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
return PowerRegistry
