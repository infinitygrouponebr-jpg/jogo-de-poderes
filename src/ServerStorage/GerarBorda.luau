--!strict
-- Serra em volta da cidade (limite do mapa), em Terrain, no mesmo estilo da montanha do túnel. Rodar no Studio, em Edit, depois de GerarMontanha:
--   require(game.ServerStorage.GerarBorda:Clone()).Build()
-- Pode rodar de novo: apaga a anterior. Ocupa o anel de IN a OUT (a mata da cidade acaba em 1220; a parede invisível fica em 1500).
local M = {}
local IN, OUT = 1224, 1464
local TOP = 216
local rng = Random.new(2112)

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- picos ao longo do anel: altos e baixos alternados, com larguras diferentes (uma serra, não uma muralha)
type Peak = { X: number, Z: number, H: number, S: number, L: number, V: boolean }
local peaks: { Peak } = {}
do
	local tall = true
	for side = 0, 3 do
		local t = -1330
		while t < 1330 do
			local h = if tall then rng:NextNumber(112, 190) else rng:NextNumber(62, 118)
			local d = rng:NextNumber(1328, 1384)
			local s = if side % 2 == 0 then 1 else -1
			local v = side < 2
			local x, z = if v then d * s else t, if v then t else d * s
			table.insert(peaks, { X = x, Z = z, H = h, S = rng:NextNumber(50, 68), L = if tall then rng:NextNumber(84, 150) else rng:NextNumber(70, 130), V = v })
			if tall and rng:NextNumber() < 0.7 then -- ombro: um cume menor colado no maior, mais perto da cidade
				local o = rng:NextNumber(48, 84) * (if rng:NextNumber() < 0.5 then 1 else -1)
				local e = (d - rng:NextNumber(26, 46)) * s
				table.insert(peaks, { X = if v then e else t + o, Z = if v then t + o else e, H = h * rng:NextNumber(0.5, 0.72), S = rng:NextNumber(34, 46), L = rng:NextNumber(42, 70), V = v })
			end
			t += rng:NextNumber(92, 205)
			tall = rng:NextNumber() < 0.55
		end
	end
end
-- só os picos que alcançam cada faixa de 64 studs (a conta por coluna fica curta)
local grid: { [Vector3]: { Peak } } = {}
for _, p in peaks do
	for gx = (p.X - 340) // 64, (p.X + 340) // 64 do
		for gz = (p.Z - 340) // 64, (p.Z + 340) // 64 do
			local k = Vector3.new(gx, 0, gz)
			local l = grid[k]
			if l then table.insert(l, p) else grid[k] = { p } end
		end
	end
end

function M.Height(x: number, z: number): number
	local d = math.max(math.abs(x), math.abs(z))
	if d <= IN or d >= OUT then return 0 end
	local h = 34 + 14 * math.noise(x / 120, z / 120, 4.4) -- pé da serra, sem buracos entre os picos
	for _, p in grid[Vector3.new(x // 64, 0, z // 64)] or {} do
		local a, b = x - p.X, z - p.Z
		if p.V then a, b = b, a end
		h = math.max(h, p.H * math.exp(-(a / p.L) ^ 2 - (b / p.S) ^ 2))
	end
	h *= 1 + 0.22 * math.noise(x / 95, z / 95, 12.6) -- quebra a silhueta: cristas irregulares em vez de cones
	local mass = math.clamp(h / 70, 0, 1)
	local ridge = 1 - 2 * math.abs(math.noise(x / 74, z / 74, 3.7))
	h += mass * (ridge * 26 - 10 + math.noise(x / 26, z / 26, 9.1) * 13 + math.noise(x / 11, z / 11, 1.3) * 4)
	h += mass * 4 * math.sin(h / 6.5)
	-- a borda de dentro ondula: a serra não começa numa linha reta
	local edge = 10 + 12 * (math.noise(x / 60, z / 60, 7.7) + 0.5)
	return math.max(h, 0) * smooth((d - IN - edge) / 58) * smooth((OUT - d) / 44)
end

local function terrain()
	local T = workspace.Terrain
	local ny = (TOP + 4) // 4
	local function block(x0: number, z0: number, nx: number, nz: number)
		local H = table.create(nx)
		local top = 0
		for i = 0, nx + 1 do
			H[i] = {}
			for k = 0, nz + 1 do
				local h = M.Height(x0 + i * 4 - 2, z0 + k * 4 - 2)
				H[i][k] = h
				top = math.max(top, h)
			end
		end
		if top < 0.6 then return end
		local n = math.min(ny, (top + 4) // 4 + 1)
		local mat, occ = table.create(nx), table.create(nx)
		for i = 1, nx do
			mat[i], occ[i] = table.create(n), table.create(n)
			for j = 1, n do mat[i][j], occ[i][j] = table.create(nz, Enum.Material.Air), table.create(nz, 0) end
			for k = 1, nz do
				local h = H[i][k]
				if h > 0.6 then
					local cx, cz = x0 + i * 4 - 2, z0 + k * 4 - 2
					local slope = math.max(math.abs(H[i + 1][k] - H[i - 1][k]), math.abs(H[i][k + 1] - H[i][k - 1])) / 8
					local q = math.noise(cx / 19, cz / 19, 5.5)
					local m = Enum.Material.Grass
					if slope > 1.15 + q * 0.5 or h > 138 + q * 44 then m = if q > 0.05 then Enum.Material.Slate else Enum.Material.Rock
					elseif q > 0.12 then m = Enum.Material.LeafyGrass end
					for j = 1, n do
						local o = math.clamp((h - (-4 + (j - 1) * 4)) / 4, 0, 1)
						if o <= 0 then break end
						occ[i][j][k] = o
						mat[i][j][k] = m
					end
				end
			end
		end
		T:WriteVoxels(Region3.new(Vector3.new(x0, -4, z0), Vector3.new(x0 + nx * 4, -4 + n * 4, z0 + nz * 4)), 4, mat, occ)
	end
	local S = 64
	local n = 0
	for x = -1472, 1408, S do
		for z = -1472, 1408, S do
			if math.max(math.abs(x), math.abs(z), math.abs(x + S), math.abs(z + S)) > IN then
				block(x, z, S // 4, S // 4)
				n += 1
				if n % 6 == 0 then task.wait() end
			end
		end
	end
end

-- mata e rochedos (fixos: ficam no Relevo, que nenhum poder solta)
local function dress(root: Instance): (number, number)
	local N = require(((script.Parent :: any) or game:GetService("ServerStorage")):FindFirstChild("GerarNatureza"):Clone()) :: any
	local PACK = game:GetService("ServerStorage"):FindFirstChild("PackNatureza") :: any
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local cells: { [Vector3]: boolean } = {}
	local trees = 0
	local function group(name: string): Model
		local l = PACK[name]:GetChildren()
		table.sort(l, function(a: Instance, b: Instance) return a.Name < b.Name end)
		return l[rng:NextInteger(1, #l)]
	end
	for try = 1, 9000 do
		if trees >= 430 then break end
		if try % 300 == 0 then task.wait() end
		local a, d = rng:NextNumber(-1400, 1400), rng:NextNumber(IN + 14, 1372) -- só a encosta que se vê da cidade
		local s = if rng:NextNumber() < 0.5 then 1 else -1
		local x, z = d * s, a
		if rng:NextNumber() < 0.5 then x, z = z, x end
		if math.max(math.abs(x), math.abs(z)) < IN + 14 or math.noise(x / 40, z / 40, 2.2) < -0.18 then continue end
		local key = Vector3.new(x // 13, 0, z // 13)
		if cells[key] then continue end
		local hit = workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -310, 0), params)
		if not hit or hit.Normal.Y < 0.68 or hit.Position.Y < 2 or hit.Position.Y > 140 then continue end
		cells[key] = true
		local roll = rng:NextNumber()
		local kind = if hit.Position.Y > 46 or roll < 0.55 then "Pinheiro" elseif roll < 0.62 then "Cerejeira" else "Larga"
		local k = rng:NextNumber(1, 1.6)
		local sink = 0.4 + (1 - hit.Normal.Y) * 2.4 * k
		N.Place(root, "ArvoreSerra", group(kind), hit.Position - Vector3.new(0, sink, 0), k)
		trees += 1
	end
	local rocks = 0
	for side = 1, 4 do
		local r = ({ { IN, -1380, 1376, 1380 }, { -1376, -1380, -IN, 1380 }, { -1220, IN, 1220, 1376 }, { -1220, -1376, 1220, -IN } })[side]
		rocks += N.Rochedos(root, r, 26, 40, 2.4, 5.2, { root })
	end
	return trees, rocks
end

function M.Build(): string
	local relief = (workspace :: any).Cidade.Mundo.Relevo
	for _, m in relief:GetChildren() do if m.Name == "MontanhaBorda" then m:Destroy() end end
	local T = workspace.Terrain
	for _, s in { -1, 1 } do -- limpa só o anel (a montanha do túnel acaba em z = -1048)
		T:FillBlock(CFrame.new(s * 1348, 110, 0), Vector3.new(248, 236, 2944), Enum.Material.Air)
		T:FillBlock(CFrame.new(0, 110, s * 1348), Vector3.new(2944, 236, 248), Enum.Material.Air)
	end
	terrain()
	local root = Instance.new("Folder")
	root.Name = "MontanhaBorda"
	root.Parent = relief
	local t, r = dress(root)
	return ("picos=%d arvores=%d rochedos=%d"):format(#peaks, t, r)
end

return M
