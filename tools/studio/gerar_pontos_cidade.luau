-- Gera os pontos de loot (Workspace.LootPoints) da cidade. Roda no Studio (execute_luau, modo Edit) no lugar "cidade". Leva ~30 s.
-- 1) amostra o chão a cada 10 studs na área jogável (|x|,|z| <= 1190); 2) só vale chão ao ar livre (o primeiro raio vindo do
-- céu bate em y <= 2,5, normal quase vertical, não é terreno/água) e sem nada sólido numa caixa 8 x 5 x 8 logo acima dele
-- (por isso nada nasce encostado ou dentro de casas, árvores, muros); 3) sorteio com afastamento mínimo de 45 studs;
-- 4) tier 2 dentro dos quarteirões Q_* e dos distritos "predios" (+15 studs), tier 1 no resto.
local params = RaycastParams.new()
local boxParams = OverlapParams.new()
boxParams.RespectCanCollide = true
local terrain = workspace.Terrain

local cands = {}
for x = -1190, 1190, 10 do
	for z = -1190, 1190, 10 do
		local r = workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -700, 0), params)
		if r and r.Instance ~= terrain and r.Position.Y <= 2.5 and r.Normal.Y > 0.97 then
			if #workspace:GetPartBoundsInBox(CFrame.new(r.Position + Vector3.new(0, 3.5, 0)), Vector3.new(8, 5, 8), boxParams) == 0 then
				table.insert(cands, { x, r.Position.Y, z })
			end
		end
	end
	task.wait()
end

local function bounds(root)
	local mn, mx = Vector3.new(1e9, 0, 1e9), Vector3.new(-1e9, 0, -1e9)
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			local p = d.Position
			mn = Vector3.new(math.min(mn.X, p.X), 0, math.min(mn.Z, p.Z))
			mx = Vector3.new(math.max(mx.X, p.X), 0, math.max(mx.Z, p.Z))
		end
	end
	return { mn.X - 15, mx.X + 15, mn.Z - 15, mx.Z + 15 }
end
local zones = {}
for _, c in workspace.Cidade.Distritos:GetChildren() do
	if c.Name:match("_predios$") then table.insert(zones, bounds(c)) end
end
for _, q in workspace.Cidade.Quarteiroes:GetChildren() do table.insert(zones, bounds(q)) end
local function tierOf(x, z)
	for _, b in zones do
		if x >= b[1] and x <= b[2] and z >= b[3] and z <= b[4] then return 2 end
	end
	return 1
end

local rng, SP = Random.new(7), 45
for i = #cands, 2, -1 do
	local j = rng:NextInteger(1, i)
	cands[i], cands[j] = cands[j], cands[i]
end
local grid, pool = {}, {}
for _, p in cands do
	local gx, gz = p[1] // SP, p[3] // SP
	local ok = true
	for dx = -1, 1 do
		for dz = -1, 1 do
			for _, q in grid[(gx + dx) .. "," .. (gz + dz)] or {} do
				if (q[1] - p[1]) ^ 2 + (q[3] - p[3]) ^ 2 < SP * SP then ok = false end
			end
		end
	end
	if ok then
		table.insert(pool, p)
		local k = gx .. "," .. gz
		grid[k] = grid[k] or {}
		table.insert(grid[k], p)
	end
end

workspace.LootPoints:ClearAllChildren()
for _, p in pool do
	local part = Instance.new("Part")
	part.Name = "LootPoint"
	part.Size = Vector3.new(2, 0.2, 2)
	part.Position = Vector3.new(p[1], p[2] + 0.1, p[3])
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.Transparency = 1
	part:SetAttribute("Tier", tierOf(p[1], p[3]))
	part.Parent = workspace.LootPoints
end
print("pontos de loot:", #pool)
