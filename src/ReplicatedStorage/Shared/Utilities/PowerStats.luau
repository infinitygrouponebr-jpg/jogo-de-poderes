-- Resolve estatísticas e flags de um poder para um nível e escolhas de evolução.
local PowerStats = {}

local function shallowCopy(t)
	local c = {}
	for k, v in t do c[k] = v end
	return c
end

local function apply(stats, flags, mod)
	if mod.Set then for k, v in mod.Set do stats[k] = v end end
	if mod.Mult then
		for k, v in mod.Mult do
			if stats[k] ~= nil then stats[k] = stats[k] * v end
		end
	end
	if mod.Flags then for k, v in mod.Flags do flags[k] = v end end
end

-- choices: { [nível] = idDaEscolha }
function PowerStats.Resolve(def, level: number, choices)
	local stats = shallowCopy(def.Stats)
	local flags = {}
	for lvl = 2, math.clamp(level, 1, 3) do
		local lv = def.Levels and def.Levels[lvl]
		if lv then apply(stats, flags, lv) end
		local cid = choices and choices[lvl]
		local options = def.Choices and def.Choices[lvl]
		if cid and options then
			for _, opt in options do
				if opt.Id == cid then apply(stats, flags, opt) end
			end
		end
	end
	return stats, flags
end

return PowerStats
