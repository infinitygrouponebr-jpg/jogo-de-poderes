-- Backends de armazenamento com a mesma interface: Update(key, transform) -> ok, valor|erro.
-- transform(old) retorna o novo valor, ou nil para cancelar (nada é gravado). Real = DataStoreService; Memory = testes/Studio sem API.
local DataStoreService = game:GetService("DataStoreService")

local ProfileStore = {}

local function deepCopy(t)
	if type(t) ~= "table" then return t end
	local c = {}
	for k, v in t do c[k] = deepCopy(v) end
	return c
end
ProfileStore.DeepCopy = deepCopy

-- Backend real ------------------------------------------------------------------------------------------
function ProfileStore.Real(name: string)
	local ok, store = pcall(function() return DataStoreService:GetDataStore(name) end)
	local self = { Kind = "Real" }
	function self.Update(key: string, transform)
		if not ok then return false, tostring(store) end
		local success, result = pcall(function()
			return store:UpdateAsync(key, transform)
		end)
		return success, result
	end
	return self
end

-- Backend em memória (com injeção de falhas para testes) ----------------------------------------------
function ProfileStore.Memory()
	local data = {}
	local self = { Kind = "Memory", FailNext = 0, Calls = 0, Data = data }
	function self.Update(key: string, transform)
		self.Calls += 1
		if self.FailNext > 0 then
			self.FailNext -= 1
			return false, "falha simulada"
		end
		local new = transform(deepCopy(data[key]))
		if new == nil then return true, deepCopy(data[key]) end
		data[key] = deepCopy(new)
		return true, deepCopy(new)
	end
	return self
end

return ProfileStore
