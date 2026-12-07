-- Gera os pontos de loot (Workspace.LootPoints) da cidade. Roda no Studio (execute_luau, modo Edit) no lugar "cidade". Leva ~40 s.
-- WHAT = "all" (chão + telhados), "ground" (só chão, apaga e refaz os pontos do chão) ou "roofs" (só telhados: mantém o chão).
--
-- CHÃO: 1) amostra o chão a cada 10 studs na área jogável (|x|,|z| <= 1190); 2) só vale chão ao ar livre (o primeiro raio vindo do
-- céu bate em y <= 2,5, normal quase vertical, não é terreno/água) e sem nada sólido numa caixa 8 x 5 x 8 logo acima dele
-- (por isso nada nasce encostado ou dentro de casas, árvores, muros); 3) sorteio com afastamento mínimo de 45 studs;
-- 4) tier 2 dentro dos quarteirões Q_* e dos distritos "predios" (+15 studs), tier 1 no resto.
--
-- TELHADOS (atributo Roof = true, sempre tier 2: subir lá é o risco, o poder raro é a recompensa): o primeiro raio vindo do céu
-- bate numa peça SÓLIDA de prédio/casa/loja/posto (lista em isRoofPart: nada de relevo, tronco, portal ou pedra), a 6..90 studs
-- de altura, com normal de no máximo ~37 graus de inclinação (telhado de casa é inclinado: quase nenhum é plano); os 4 pontos a
-- 2,5 studs em volta também são telhado e a no máximo 2,2 studs de diferença de altura (nada de beirada nem ponta de telhado) e a
-- caixa 5 x 4 x 5 uns 2 a 6 studs acima do ponto está livre (chaminé, antena e parede ficam de fora). Fontes dos candidatos:
-- grade de 10 studs no mapa todo + amostras de 5 em 5 studs no topo de cada peça grande (a grade erra telhado pequeno).
-- Afastamento mínimo de 28 studs entre eles (o sorteio da partida impõe o afastamento maior). O LootService usa a posição do
-- ponto como está (não faz raio de novo, para não "cair" no teto de cima).
local WHAT = "all"

local params = RaycastParams.new()
local boxParams = OverlapParams.new()
boxParams.RespectCanCollide = true
local terrain = workspace.Terrain

local rng = Random.new(7)

local function spaced(cands, SP)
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
	return pool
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

local function addPoint(p, tier, roof)
	local part = Instance.new("Part")
	part.Name = roof and "RoofPoint" or "LootPoint"
	part.Size = Vector3.new(2, 0.2, 2)
	part.Position = Vector3.new(p[1], p[2] + 0.1, p[3])
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
	part.Transparency = 1
	part:SetAttribute("Tier", tier)
	if roof then part:SetAttribute("Roof", true) end
	part.Parent = workspace.LootPoints
end

-- CHÃO -----------------------------------------------------------------------------------------------------------------------
local groundCount = 0
if WHAT == "all" or WHAT == "ground" then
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
	local pool = spaced(cands, 45)
	for _, c in workspace.LootPoints:GetChildren() do
		if not c:GetAttribute("Roof") then c:Destroy() end
	end
	for _, p in pool do addPoint(p, tierOf(p[1], p[3]), false) end
	groundCount = #pool
end

-- TELHADOS -------------------------------------------------------------------------------------------------------------------
local roofCount = 0
if WHAT == "all" or WHAT == "roofs" then
	local cidade = workspace.Cidade
	local roots = { cidade.Distritos, cidade.Quarteiroes, cidade:FindFirstChild("SkateShop"), workspace:FindFirstChild("Condominios"),
		cidade.Mundo:FindFirstChild("Chacaras") }
	for _, c in cidade:GetChildren() do
		if c.Name:match("^PostoDeGasolina") then table.insert(roots, c) end
	end
	local function isRoofPart(inst: BasePart): boolean
		if not inst.CanCollide or inst.Transparency >= 0.95 then return false end -- (peça invisível não é telhado)
		if inst.Name == "Rocha" or inst.Name == "PortalVerga" or inst.Name:match("^Tronco") then return false end
		for _, r in roots do
			if r and inst:IsDescendantOf(r) then return true end
		end
		return false
	end
	local function roofAt(x, z)
		local r = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -800, 0), params)
		if r and r.Instance ~= terrain and r.Normal.Y >= 0.8 and r.Position.Y >= 6 and r.Position.Y <= 90 and isRoofPart(r.Instance) then
			return r
		end
		return nil
	end
	local cands = {}
	local function consider(x: number, z: number)
		local r = roofAt(x, z)
		if not r then return end
		local y = r.Position.Y
		for _, d in { { 2.5, 2.5 }, { -2.5, 2.5 }, { 2.5, -2.5 }, { -2.5, -2.5 } } do
			local r2 = roofAt(x + d[1], z + d[2])
			if not r2 or math.abs(r2.Position.Y - y) > 2.2 then return end
		end
		if #workspace:GetPartBoundsInBox(CFrame.new(r.Position + Vector3.new(0, 4, 0)), Vector3.new(5, 4, 5), boxParams) == 0 then
			table.insert(cands, { x, y, z })
		end
	end
	-- (a) grade de 10 studs sobre o mapa todo
	for x = -1190, 1190, 10 do
		for z = -1190, 1190, 10 do consider(x, z) end
		task.wait()
	end
	-- (b) por peça: telhado de casa é pequeno e a grade erra; amostra o topo de cada peça grande o bastante (a cada 5 studs)
	local nParts = 0
	for _, root in roots do
		if root then
			for _, d in root:GetDescendants() do
				if d:IsA("BasePart") and isRoofPart(d) and d.Size.X >= 7 and d.Size.Z >= 7 then
					local hx, hz = d.Size.X / 2 - 3.5, d.Size.Z / 2 - 3.5
					local nx, nz = math.max(1, math.floor(hx * 2 / 5) + 1), math.max(1, math.floor(hz * 2 / 5) + 1)
					for i = 0, nx - 1 do
						for j = 0, nz - 1 do
							local lx = nx == 1 and 0 or -hx + (hx * 2) * i / (nx - 1)
							local lz = nz == 1 and 0 or -hz + (hz * 2) * j / (nz - 1)
							local w = d.CFrame:PointToWorldSpace(Vector3.new(lx, d.Size.Y / 2, lz))
							if math.abs(w.X) <= 1190 and math.abs(w.Z) <= 1190 then consider(w.X, w.Z) end
						end
					end
					nParts += 1
					if nParts % 150 == 0 then task.wait() end
				end
			end
		end
	end
	local pool = spaced(cands, 28)
	for _, c in workspace.LootPoints:GetChildren() do
		if c:GetAttribute("Roof") then c:Destroy() end
	end
	for _, p in pool do addPoint(p, 2, true) end
	roofCount = #pool
end

print("pontos de loot: chão", groundCount, "telhados", roofCount, "total no mapa", #workspace.LootPoints:GetChildren())
