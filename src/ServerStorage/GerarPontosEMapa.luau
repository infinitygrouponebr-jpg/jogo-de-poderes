--!strict
-- Refaz os pontos de caixa (Workspace.LootPoints) e o minimapa (Shared.Config.MapGrid) a partir da cidade montada.
-- Rodar no Studio, em Edit, depois de mudar a cidade ou a montanha:
--   local G = require(game.ServerStorage.GerarPontosEMapa:Clone()) G.Loot() G.Minimapa()
local M = {}
local HALF = 1185

local function spaced(c: { Vector3 }, gap: number, rng: Random): { Vector3 }
	for i = #c, 2, -1 do
		local j = rng:NextInteger(1, i)
		c[i], c[j] = c[j], c[i]
	end
	local grid: { [number]: { Vector3 } }, out: { Vector3 } = {}, {}
	for _, p in c do
		local gx, gz, ok = p.X // gap, p.Z // gap, true
		for dx = -1, 1 do for dz = -1, 1 do
			for _, q in grid[(gx + dx) * 1000 + gz + dz] or {} do if (q - p).Magnitude < gap then ok = false end end
		end end
		if ok then
			table.insert(out, p)
			local k = gx * 1000 + gz
			grid[k] = grid[k] or {}
			table.insert(grid[k], p)
		end
	end
	return out
end

-- Tier 2 (melhor): centro/comércio, dentro dos prédios, telhados e mirante. Tier 1: resto das ruas.
function M.Loot(): string
	local city, folder = workspace.Cidade, workspace.LootPoints
	folder:ClearAllChildren()
	local rng = Random.new(7)
	local solid = OverlapParams.new()
	solid.RespectCanCollide = true
	local function free(p: Vector3, size: Vector3): boolean
		return #workspace:GetPartBoundsInBox(CFrame.new(p + Vector3.new(0, 1 + size.Y / 2, 0)), size, solid) == 0
	end
	local function point(p: Vector3, tier: number, roof: boolean)
		local q = Instance.new("Part")
		q.Name, q.Size, q.Position = if roof then "RoofPoint" else "LootPoint", Vector3.new(2, 0.2, 2), p + Vector3.new(0, 0.1, 0)
		q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch, q.CastShadow, q.Transparency = true, false, false, false, false, 1
		q:SetAttribute("Tier", tier)
		if roof then q:SetAttribute("Roof", true) end
		q.Parent = folder
	end
	local ground: { Vector3 }, inside: { Vector3 }, roofs: { Vector3 } = {}, {}, {}
	for x = -HALF, HALF, 12 do
		for z = -HALF, HALF, 12 do
			local r = workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -700, 0))
			if r and r.Instance ~= workspace.Terrain and r.Position.Y <= 1 and r.Normal.Y > 0.97 and not r.Instance:IsDescendantOf(city.Objetos) and free(r.Position, Vector3.new(8, 5, 8)) then table.insert(ground, r.Position) end
		end
		task.wait()
	end
	local n = 0
	for _, block in city.Predios:GetChildren() do
		for _, b in block:GetChildren() do
			if not (b:IsA("Model") and b:FindFirstChild("Laje")) then continue end
			n += 1
			local pv = b:GetPivot()
			if n % 4 == 0 and b.Name ~= "Estacionamento" then
				local p = (pv * CFrame.new(rng:NextNumber(-3, 3), 0, -2)).Position
				if free(p, Vector3.new(4, 5, 4)) then table.insert(inside, p) end
			end
			local floors = b:GetAttribute("Andares")
			if b:FindFirstChild("Platibanda") and floors then
				local ys = string.split(floors, ",")
				local y = tonumber(ys[#ys]) or 999
				if y <= 90 then
					for _ = 1, 3 do
						local p = (pv * CFrame.new(rng:NextNumber(-7, 7), y, rng:NextNumber(-7, 3))).Position
						if free(p + Vector3.new(0, 0.1, 0), Vector3.new(5, 5, 5)) then table.insert(roofs, p) break end
					end
				end
			end
		end
	end
	ground, roofs = spaced(ground, 45, rng), spaced(roofs, 28, rng)
	for _, p in ground do point(p, if math.max(math.abs(p.X), math.abs(p.Z)) < 420 then 2 else 1, false) end
	for _, p in inside do point(p, 2, false) end
	for _, p in roofs do point(p, 2, true) end
	for _, p in { Vector3.new(6, 80, -868), Vector3.new(27, 80, -871) } do point(p, 2, false) end -- mirante da montanha
	return ("chao %d, dentro %d, telhado %d"):format(#ground, #inside, #roofs)
end

function M.Minimapa(): string
	local city = workspace.Cidade
	local rows, hs = {}, {}
	local D = "0123456789abcdefghijklmnopqrstuvwxyz"
	for zi = 0, 59 do
		local a, b = "", ""
		for xi = 0, 59 do
			local count: { [string]: number }, top = {}, 0
			for i = 0, 2 do for k = 0, 2 do -- 9 amostras por célula de 40 studs
				local x, z = -1200 + xi * 40 + 6.7 + i * 13.3, -1200 + zi * 40 + 6.7 + k * 13.3
				local r = workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -700, 0))
				local c = "g"
				if r then
					local hit, y = r.Instance, r.Position.Y
					if r.Material == Enum.Material.Water or y < -1.5 then c = "w"
					elseif hit == workspace.Terrain or hit:IsDescendantOf(city.Mundo.Relevo) then
						c = "m"
						top = math.max(top, y)
					elseif hit:IsDescendantOf(city.Ruas) or hit:IsDescendantOf(city.Mundo.Pontes) then c = "r"
					elseif hit:IsDescendantOf(city.Predios) and y > 7 and (hit.Parent :: Instance).Name ~= "PosteRede" and (hit.Parent :: Instance).Name ~= "Passarela" then
						c = "b"
						top = math.max(top, y)
					elseif hit.Name == "Folhas" then
						if math.abs(x) < 204 and z > -1048 and z < -772 then c = "m" elseif math.abs(x) > 1133 or math.abs(z) > 1133 then c = "f" end
					end
				end
				count[c] = (count[c] or 0) + 1
			end end
			local best, bn = "g", 0
			for _, c in { "b", "w", "r", "m", "g", "f" } do
				local v = (count[c] or 0) * (if c == "b" then 1.5 elseif c == "r" then 1.2 else 1)
				if v > bn then best, bn = c, v end
			end
			local h = if best == "b" or best == "m" then math.clamp(math.round(top / 6), 1, 35) else 0
			a ..= best
			b ..= D:sub(h + 1, h + 1)
		end
		table.insert(rows, '		"' .. a .. '",')
		table.insert(hs, '		"' .. b .. '",')
		task.wait()
	end
	local grid = game.ReplicatedStorage.Shared.Config.MapGrid
	local s = grid.Source:gsub("\r\n", "\n")
	for name, list in { Rows = rows, Heights = hs } do
		local from = select(2, s:find(name .. " = {\n", 1, true)) :: number
		local to = s:find("\n	},", from, true) :: number
		s = s:sub(1, from) .. table.concat(list, "\n") .. s:sub(to)
	end
	game:GetService("ScriptEditorService"):UpdateSourceAsync(grid, function() return s end)
	return table.concat(rows, "\n")
end

return M
