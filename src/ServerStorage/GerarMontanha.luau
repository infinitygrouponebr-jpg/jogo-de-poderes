--!strict
-- Montanha dos túneis (norte da cidade), feita de Terrain. Rodar no Studio, em Edit:
--   require(game.ServerStorage.GerarMontanha:Clone()).Build()
-- Pode rodar de novo: apaga a anterior. As avenidas x = ±75 passam por baixo, em túneis; uma trilha com degraus sobe do lado sul até o mirante.
local M = {}
local X0, X1, Z0, Z1 = -204, 204, -1048, -772 -- área ocupada pelo relevo
local ROADS = { -75, 75 }
local PLAZA = Vector3.new(16, 80, -880)
-- trechos da trilha (início e fim de cada lance de degraus)
local TRAIL = {
	{ Vector3.new(0, 0, -770), Vector3.new(0, 20, -812) },
	{ Vector3.new(-7, 20, -819), Vector3.new(-49, 40, -819) },
	{ Vector3.new(-56, 40, -826), Vector3.new(-56, 60, -868) },
	{ Vector3.new(-49, 60, -875), Vector3.new(-7, 80, -875) },
}
local LANDINGS = { Vector3.new(0, 20, -819), Vector3.new(-56, 40, -819), Vector3.new(-56, 60, -875) }
local WIDTH = 10

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function gauss(x: number, z: number, h: number, cx: number, cz: number, sx: number, sz: number): number
	return h * math.exp(-((x - cx) / sx) ^ 2 - ((z - cz) / sz) ^ 2)
end

-- distância até a trilha e altura dela no ponto mais próximo
local function trailAt(x: number, z: number): (number, number)
	local best, y = math.huge, 0
	for _, s in TRAIL do
		local a, b = s[1], s[2]
		local dx, dz = b.X - a.X, b.Z - a.Z
		local t = math.clamp(((x - a.X) * dx + (z - a.Z) * dz) / (dx * dx + dz * dz), 0, 1)
		local d = math.sqrt((x - a.X - dx * t) ^ 2 + (z - a.Z - dz * t) ^ 2)
		if d < best then best, y = d, a.Y + (b.Y - a.Y) * t end
	end
	for _, p in LANDINGS do
		local d = math.max(math.abs(x - p.X), math.abs(z - p.Z))
		if d < best then best, y = d, p.Y end
	end
	local d = math.max(math.abs(x - PLAZA.X), math.abs(z - PLAZA.Z)) - 13
	if d < best then best, y = d, PLAZA.Y end
	return best, y
end

function M.Height(x: number, z: number): number
	local h = math.max(gauss(x, z, 148, 10, -925, 82, 72), gauss(x, z, 108, 122, -905, 56, 62), gauss(x, z, 94, -128, -935, 52, 62))
	local mass = math.clamp(h / 70, 0, 1)
	local ridge = 1 - 2 * math.abs(math.noise(x / 74, z / 74, 3.7)) -- cristas
	h += mass * (ridge * 24 - 10 + math.noise(x / 26, z / 26, 9.1) * 13 + math.noise(x / 11, z / 11, 1.3) * 4)
	h += mass * 4 * math.sin(h / 6.5) -- faixas de rocha
	h *= smooth(math.min(x - X0, X1 - x) / 34) * smooth(math.min(z - Z0, Z1 - z) / 30)
	for _, rx in ROADS do -- cobertura dos túneis
		local dx = math.abs(x - rx)
		h = math.max(h, 32 + math.min(z - Z0, Z1 - z) * 0.35 - math.max(0, dx - 27) * 1.25)
	end
	local d, y = trailAt(x, z)
	return y - 3 + (h - y + 3) * smooth((d - 6) / 20) -- 3 abaixo: a terra não cobre os degraus
end

local function part(parent: Instance, name: string, cf: CFrame, size: Vector3, color: string, mat: Enum.Material?, class: string?): BasePart
	local p = Instance.new(class or "Part") :: BasePart
	p.Name, p.Size, p.CFrame, p.Anchored, p.Color, p.Material = name, size, cf, true, Color3.fromHex(color), mat or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function terrain()
	local T = workspace.Terrain
	T:SetMaterialColor(Enum.Material.Grass, Color3.fromHex("5fae48"))
	T:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromHex("4a8f3e"))
	T:SetMaterialColor(Enum.Material.Rock, Color3.fromHex("7c756f"))
	T:SetMaterialColor(Enum.Material.Slate, Color3.fromHex("918981"))
	T:SetMaterialColor(Enum.Material.Ground, Color3.fromHex("8a7354"))
	local top = 172
	local nz, ny = (Z1 - Z0) // 4, (top + 4) // 4
	for x = X0, X1 - 4, 32 do
		local nx = math.min(8, (X1 - x) // 4)
		local mat, occ = table.create(nx), table.create(nx)
		for i = 1, nx do
			mat[i], occ[i] = table.create(ny), table.create(ny)
			for j = 1, ny do mat[i][j], occ[i][j] = table.create(nz, Enum.Material.Air), table.create(nz, 0) end
			local cx = x + i * 4 - 2
			for k = 1, nz do
				local cz = Z0 + k * 4 - 2
				local h = M.Height(cx, cz)
				if h > 0.6 then
					local slope = math.max(math.abs(M.Height(cx + 3, cz) - M.Height(cx - 3, cz)), math.abs(M.Height(cx, cz + 3) - M.Height(cx, cz - 3))) / 6
					local n = math.noise(cx / 19, cz / 19, 5.5)
					local m = Enum.Material.Grass
					if trailAt(cx, cz) < 8 then m = Enum.Material.Ground
					elseif slope > 1.15 + n * 0.5 or h > 128 + n * 16 then m = if n > 0.05 then Enum.Material.Slate else Enum.Material.Rock
					elseif n > 0.12 then m = Enum.Material.LeafyGrass end
					local tunnel = math.abs(cx - 75) < 25 or math.abs(cx + 75) < 25
					for j = 1, ny do
						local y = -4 + (j - 1) * 4
						local o = math.clamp((h - y) / 4, 0, 1)
						if o <= 0 then break end
						if not (tunnel and y < 25) then occ[i][j][k] = o mat[i][j][k] = m end
					end
				end
			end
		end
		T:WriteVoxels(Region3.new(Vector3.new(x, -4, Z0), Vector3.new(x + nx * 4, top, Z0 + nz * 4)), 4, mat, occ)
		task.wait()
	end
end

local function tunnels(root: Instance)
	local LIGHT, DARK = "b9b4aa", "8d887f"
	local mid, len = (Z0 + Z1) / 2, Z1 - Z0
	for _, x in ROADS do
		for _, s in { -1, 1 } do
			part(root, "ParedeTunel", CFrame.new(x + s * 23, 12, mid), Vector3.new(6, 28, len), LIGHT, Enum.Material.Concrete)
			part(root, "FaixaTunel", CFrame.new(x + s * 19.9, 4, mid), Vector3.new(0.4, 5, len), "d8b13a")
			part(root, "GuiaTunel", CFrame.new(x + s * 18.5, 0.3, mid), Vector3.new(3, 0.6, len), DARK, Enum.Material.Concrete)
		end
		part(root, "TetoTunel", CFrame.new(x, 24.5, mid), Vector3.new(52, 5, len), DARK, Enum.Material.Concrete)
		for _, e in { { z = Z1 + 2.5, o = 1 }, { z = Z0 - 2.5, o = -1 } } do
			part(root, "FachadaTunel", CFrame.new(x, 30.5, e.z), Vector3.new(58, 9, 5), LIGHT, Enum.Material.Concrete)
			part(root, "CornijaTunel", CFrame.new(x, 35.8, e.z + e.o * 0.6), Vector3.new(61, 1.6, 7), DARK, Enum.Material.Concrete)
			for _, s in { -1, 1 } do
				part(root, "FachadaTunel", CFrame.new(x + s * 25, 13, e.z), Vector3.new(8, 26, 5), LIGHT, Enum.Material.Concrete)
				part(root, "PilastraTunel", CFrame.new(x + s * 27.5, 17.5, e.z + e.o * 0.8), Vector3.new(4, 35, 6.6), DARK, Enum.Material.Concrete)
				-- muro de arrimo que desce para o lado
				local c = Vector3.new(x + s * 42, 16.5, e.z)
				part(root, "ArrimoTunel", CFrame.lookAt(c, c + Vector3.new(s, 0, 0)), Vector3.new(5, 33, 26), "9c968c", Enum.Material.Cobblestone, "WedgePart")
			end
		end
	end
end

local function torii(root: Instance, cf: CFrame, k: number)
	local RED, BLACK = "c8362b", "2b2a30"
	for _, s in { -1, 1 } do
		part(root, "ToriiPilar", cf * CFrame.new(s * 6 * k, 6.5 * k, 0), Vector3.new(1.3, 13, 1.3) * k, RED)
		part(root, "ToriiBase", cf * CFrame.new(s * 6 * k, 0.8 * k, 0), Vector3.new(1.9, 1.6, 1.9) * k, BLACK)
		part(root, "ToriiPonta", cf * CFrame.new(s * 8.4 * k, 14 * k, 0) * CFrame.Angles(0, 0, s * 0.16), Vector3.new(3.4, 1, 1.9) * k, BLACK)
	end
	part(root, "ToriiViga", cf * CFrame.new(0, 10.4 * k, 0), Vector3.new(14.6, 1, 1) * k, RED)
	part(root, "ToriiViga", cf * CFrame.new(0, 12.9 * k, 0), Vector3.new(15.4, 1, 1.4) * k, RED)
	part(root, "ToriiTopo", cf * CFrame.new(0, 13.75 * k, 0), Vector3.new(14, 1, 1.9) * k, BLACK)
	part(root, "ToriiPlaca", cf * CFrame.new(0, 11.6 * k, 0), Vector3.new(1.5, 1.9, 1.2) * k, BLACK)
end

local function lantern(root: Instance, p: Vector3)
	part(root, "Lanterna", CFrame.new(p + Vector3.new(0, 1.6, 0)), Vector3.new(1, 3.2, 1), "a29d94", Enum.Material.Concrete)
	local l = part(root, "Lanterna", CFrame.new(p + Vector3.new(0, 3.9, 0)), Vector3.new(1.5, 1.4, 1.5), "ffd890", Enum.Material.Neon)
	part(root, "Lanterna", CFrame.new(p + Vector3.new(0, 4.9, 0)), Vector3.new(2.6, 0.6, 2.6), "7d786f", Enum.Material.Concrete)
	local g = Instance.new("PointLight")
	g.Color, g.Range, g.Brightness, g.Parent = Color3.fromHex("ffd890"), 14, 0.7, l
end

local function trail(root: Instance)
	local STONE = { "a7a199", "9a948b", "b2aca3" }
	for _, s in TRAIL do
		local a, b = s[1], s[2]
		local n = math.round(b.Y - a.Y)
		local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local run, dir = flat.Magnitude / n, flat.Unit
		for i = 1, n do -- cada degrau sobe 1 stud
			local c = a + dir * (run * (i - 0.5)) + Vector3.new(0, i - 3, 0)
			part(root, "DegrauTrilha", CFrame.lookAt(c, c + dir), Vector3.new(WIDTH, 6, run + 0.25), STONE[i % 3 + 1], Enum.Material.Concrete)
		end
	end
	for _, p in LANDINGS do
		part(root, "PatamarTrilha", CFrame.new(p - Vector3.new(0, 3, 0)), Vector3.new(14, 6, 14), "a7a199", Enum.Material.Concrete)
	end
	part(root, "PatamarTrilha", CFrame.new(-4, 77, -875), Vector3.new(7, 6, WIDTH), "a7a199", Enum.Material.Concrete) -- liga o último lance ao mirante
	for _, p in { Vector3.new(6.2, 20, -825), Vector3.new(-62, 40, -812.8), Vector3.new(-62, 60, -881) } do lantern(root, p) end
	torii(root, CFrame.new(0, 0, -767.5), 1)
	-- mirante
	part(root, "Mirante", CFrame.new(PLAZA - Vector3.new(0, 4, 0)), Vector3.new(34, 8, 34), "b2aca3", Enum.Material.Concrete)
	part(root, "MiranteBorda", CFrame.new(PLAZA + Vector3.new(0, 0.05, 0)), Vector3.new(26, 0.1, 26), "9a948b", Enum.Material.Cobblestone)
	-- guarda-corpo ao sul e a leste (a oeste chega a trilha, ao norte segue a encosta)
	local WOOD = "7a4a2e"
	for x = -16, 16, 8 do part(root, "GuardaMirante", CFrame.new(PLAZA + Vector3.new(x, 1.8, 16)), Vector3.new(0.7, 3.6, 0.7), WOOD) end
	for z = -16, 8, 8 do part(root, "GuardaMirante", CFrame.new(PLAZA + Vector3.new(16, 1.8, z)), Vector3.new(0.7, 3.6, 0.7), WOOD) end
	for _, y in { 1.7, 3.3 } do
		part(root, "GuardaMirante", CFrame.new(PLAZA + Vector3.new(0, y, 16)), Vector3.new(33, 0.5, 0.45), WOOD)
		part(root, "GuardaMirante", CFrame.new(PLAZA + Vector3.new(16, y, 0)), Vector3.new(0.45, 0.5, 33), WOOD)
	end
	-- santuário pequeno, virado para o sul, com o torii na frente
	local o = CFrame.new(PLAZA + Vector3.new(2, 0, -10))
	part(root, "Santuario", o * CFrame.new(0, 0.5, 0), Vector3.new(15, 1, 11), "8d887f", Enum.Material.Concrete)
	part(root, "Santuario", o * CFrame.new(0, 0.25, 6.2), Vector3.new(7, 0.5, 1.6), "8d887f", Enum.Material.Concrete)
	for _, sx in { -1, 1 } do for _, sz in { -1, 1 } do part(root, "SantuarioPilar", o * CFrame.new(sx * 6, 5, sz * 4), Vector3.new(0.9, 8, 0.9), "a8322a") end end
	part(root, "Santuario", o * CFrame.new(0, 5, -4), Vector3.new(11.1, 8, 0.5), "efe6d2")
	for _, s in { -1, 1 } do part(root, "Santuario", o * CFrame.new(s * 6, 5, -2), Vector3.new(0.5, 8, 3.4), "efe6d2") end
	part(root, "Santuario", o * CFrame.new(0, 2.2, -2.4), Vector3.new(4, 2.4, 1.8), "6b3f28")
	part(root, "Santuario", o * CFrame.new(0, 3.8, -2.4), Vector3.new(1.6, 0.8, 1.2), "e2b84a", Enum.Material.Metal)
	part(root, "SantuarioViga", o * CFrame.new(0, 9.3, 0), Vector3.new(14, 0.7, 10), "a8322a")
	for _, s in { -1, 1 } do -- telhado de duas águas com beiral
		part(root, "SantuarioTelhado", o * CFrame.new(0, 11.4, s * 3.6) * CFrame.Angles(s * math.rad(28), 0, 0), Vector3.new(18, 0.9, 8.8), "39434f")
	end
	for _, s in { -1, 1 } do part(root, "SantuarioOitao", o * CFrame.new(s * 6.8, 11, 0) * CFrame.Angles(0, 0, 0), Vector3.new(0.5, 2.8, 5), "efe6d2") end
	part(root, "SantuarioCumeeira", o * CFrame.new(0, 13.7, 0), Vector3.new(19, 1, 1.3), "2b2a30")
	torii(root, CFrame.new(PLAZA + Vector3.new(2, 0, 6)), 0.72)
	for _, x in { -7, 11 } do lantern(root, PLAZA + Vector3.new(x, 0, 1)) end
end

local function trees(objects: Instance)
	local pine, round = objects:FindFirstChild("Pinheiro"), objects:FindFirstChild("ArvoreRedonda")
	if not (pine and round) then return end
	local rng = Random.new(12)
	local placed: { Vector3 } = {}
	local function put(model: Instance, x: number, z: number, k: number, pink: boolean): boolean
		for _, q in placed do if (q - Vector3.new(x, 0, z)).Magnitude < 11 then return false end end
		local hit = workspace.Terrain and workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -260, 0))
		if not hit or hit.Instance ~= workspace.Terrain or hit.Normal.Y < 0.66 then return false end
		local m = model:Clone() :: Model
		m:ScaleTo(m:GetScale() * k)
		local cf, size = m:GetBoundingBox()
		local base = cf.Position - Vector3.new(0, size.Y / 2, 0)
		m:PivotTo(CFrame.new(hit.Position - Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0) * CFrame.new(-base) * m:GetPivot())
		if pink then for _, p in m:GetDescendants() do if p:IsA("BasePart") and p.Name == "Folhas" then p.Color = Color3.fromHex(if rng:NextNumber() < 0.5 then "f3b3cb" else "eb9bba") end end end
		m:SetAttribute("Montanha", true)
		m.Parent = objects
		table.insert(placed, Vector3.new(x, 0, z))
		return true
	end
	for _, p in { { 10, -790 }, { -11, -793 }, { 12, -834 }, { -38, -806 }, { -70, -845 }, { -40, -858 }, { -30, -890 }, { 42, -872 }, { 40, -895 }, { -10, -900 } } do
		put(round, p[1], p[2], rng:NextNumber(0.95, 1.2), true)
	end
	local n = 0
	for _ = 1, 900 do
		if n >= 95 then break end
		local x, z = rng:NextNumber(X0 + 8, X1 - 8), rng:NextNumber(Z0 + 8, Z1 - 8)
		local d = trailAt(x, z)
		local h = M.Height(x, z)
		if d > 11 and h > 4 and h < 126 and math.noise(x / 40, z / 40, 2.2) > -0.22 then
			if put(if h > 45 or rng:NextNumber() < 0.45 then pine else round, x, z, rng:NextNumber(0.9, 1.35), false) then n += 1 end
		end
	end
end

function M.Build()
	local city = workspace.Cidade
	local relief, tun = city.Mundo.Relevo, city.Mundo.Tuneis
	for _, name in { "SerraTunel", "MontanhaTunel" } do local old = relief:FindFirstChild(name) if old then old:Destroy() end end
	for _, m in city.Objetos:GetChildren() do if m:GetAttribute("Montanha") then m:Destroy() end end
	workspace.Terrain:FillBlock(CFrame.new((X0 + X1) / 2, 88, (Z0 + Z1) / 2), Vector3.new(X1 - X0, 184, Z1 - Z0), Enum.Material.Air)
	for _, p in tun:GetChildren() do
		if p.Name == "PlacaTunel" then p.Position = Vector3.new(p.Position.X, 30.5, if p.Position.Z > -900 then Z1 + 5.4 else Z0 - 5.4) end
		if p.Name == "PortalVerga" or p.Name == "PortalPilar" then p:Destroy() end
	end
	local root = Instance.new("Model")
	root.Name = "MontanhaTunel"
	root.Parent = relief
	-- chão do mundo: grama lisa, da mesma cor do relevo
	for _, p in city.Mundo.Chao:GetChildren() do
		if p:IsA("BasePart") and p.Name == "Laje" then
			p.Material, p.TopSurface, p.Color = Enum.Material.Grass, Enum.SurfaceType.Smooth, Color3.fromHex("5fae48")
		end
	end
	terrain()
	tunnels(root)
	trail(root)
	trees(city.Objetos)
	return root
end

return M
