--!strict
-- Troca as árvores/arbustos simples (peças) pelos modelos prontos de ServerStorage.PackNatureza (origem no atributo "Fontes") e espalha
-- pedras. Os geradores da cidade/montanha continuam só marcando o LUGAR; rode este por último, no Edit:
--   local N = require(game.ServerStorage.GerarNatureza:Clone()) ; N.Trocar() ; N.Pedras() ; N.Assentar() ; N.Canteiros()
-- Os modelos mantêm os nomes de Config/Props (quebrar, pegar e arremessar). A copa não colide enquanto a árvore está de pé.
local N = {}

local PACK = game:GetService("ServerStorage"):WaitForChild("PackNatureza")
local rng = Random.new(77)

local function city(): Instance return (workspace :: any).Cidade end
local function pick(group: string): Model
	local l = PACK[group]:GetChildren()
	table.sort(l, function(a, b) return a.Name < b.Name end)
	return l[rng:NextInteger(1, #l)] :: Model
end

-- cópia do molde em pé em `pos` (chão), giro livre; k = escala sobre o molde
local function place(parent: Instance, name: string, mold: Model, pos: Vector3, k: number): Model
	local m = mold:Clone()
	m.Name = name
	m:ScaleTo(mold:GetScale() * k)
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, 6.283), 0))
	m.Parent = parent
	return m
end
N.Place = place

local function solidNear(pos: Vector3, radius: number, inside: { Instance }): boolean
	local p = OverlapParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = inside
	return #workspace:GetPartBoundsInBox(CFrame.new(pos + Vector3.new(0, 10, 0)), Vector3.new(radius * 2, 11, radius * 2), p) > 0
end

-- PEDRA NO RELEVO: deita a pedra na inclinação do terreno e enterra até NENHUM ponto da borda ficar no ar.
-- `bury` = quanto da altura fica enterrado no ponto mais raso. nil se o lugar é torto demais (sobraria pouca pedra de fora).
local onlyTerrain = RaycastParams.new()
onlyTerrain.FilterType = Enum.RaycastFilterType.Include
onlyTerrain.FilterDescendantsInstances = { workspace.Terrain }
function N.Encaixe(pos: Vector3, normal: Vector3, size: Vector3, bury: number, yaw: number): CFrame?
	local up = Vector3.yAxis:Lerp(normal, 0.8).Unit
	local side = up:Cross(Vector3.new(math.cos(yaw), 0, math.sin(yaw))).Unit
	local base = CFrame.fromMatrix(pos, side, up)
	local h, low, high = size.Y, math.huge, -math.huge
	for i = 0, 16 do
		local r = if i == 0 then 0 elseif i <= 10 then 0.5 else 0.28
		local a = i * 0.6283
		local o = base * Vector3.new(math.cos(a) * size.X * r, h * 1.6, math.sin(a) * size.Z * r)
		local hit = workspace:Raycast(o, -up * h * 4, onlyTerrain)
		if not hit then return nil end
		local y = base:PointToObjectSpace(hit.Position).Y
		low, high = math.min(low, y), math.max(high, y)
	end
	local down = low - h * bury
	if high - down > h * 0.72 then return nil end
	return base * CFrame.new(0, down, 0)
end

-- espalha rochedos no terreno de `region` {x0, z0, x1, z1}; `ok(pos)` pode recusar um ponto
function N.Rochedos(parent: Instance, region: { number }, n: number, gap: number, kmin: number, kmax: number, avoid: { Instance }, ok: ((Vector3) -> boolean)?): number
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = avoid
	local spots: { Vector3 }, big = {}, 0
	for try = 1, n * 60 do
		if big >= n then break end
		if try % 400 == 0 then task.wait() end
		local x, z = rng:NextNumber(region[1], region[3]), rng:NextNumber(region[2], region[4])
		local hit = workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -310, 0), onlyTerrain)
		if not hit or hit.Position.Y < 5 or hit.Normal.Y > 0.93 or hit.Normal.Y < 0.45 then continue end
		if ok and not ok(hit.Position) then continue end
		local far = true
		for _, q in spots do if (q - hit.Position).Magnitude < gap then far = false break end end
		if not far or #workspace:GetPartBoundsInRadius(hit.Position, 11, op) > 0 then continue end
		local mold, k = pick("PedraClara"), rng:NextNumber(kmin, kmax)
		local _, size = mold:GetBoundingBox()
		local cf = N.Encaixe(hit.Position, hit.Normal, size * k, 0.26, rng:NextNumber(0, 6.283))
		if not cf then continue end
		local m = place(parent, "Rochedo", mold, hit.Position, k)
		m:PivotTo(cf)
		for _, q in m:GetDescendants() do -- mesma rocha e mesma cor do terreno em volta (a textura do pack é branca e destoa)
			if q:IsA("MeshPart") then
				q.TextureID = ""
				q.Material = if hit.Material == Enum.Material.Slate then Enum.Material.Slate else Enum.Material.Rock
				q.Color = Color3.fromHex(if hit.Material == Enum.Material.Slate then "8a827a" else "7c756f")
			end
		end
		table.insert(spots, hit.Position)
		big += 1
	end
	return big
end

-- árvores e pedras soltas da montanha: desce cada tronco até a base inteira ficar dentro da terra; pedra acompanha a encosta
function N.Assentar(): string
	local trees, rocks = 0, 0
	for _, m in (city() :: any).Objetos:GetChildren() do
		if not m:GetAttribute("Montanha") then continue end
		local p = m:GetPivot().Position
		local hit = workspace:Raycast(p + Vector3.new(0, 12, 0), Vector3.new(0, -40, 0), onlyTerrain)
		if not hit then continue end
		if m.Name == "Pedra" then
			local _, size = m:GetBoundingBox()
			local cf = N.Encaixe(hit.Position, hit.Normal, size, 0.14, rng:NextNumber(0, 6.283))
			if cf then m:PivotTo(cf) rocks += 1 else m:Destroy() end
		elseif m:FindFirstChild("Tronco") then
			local r = (if (m:GetAttribute("Pack") == "Outono" or m.Tronco.Size.Y / m:GetScale() < 13) then 1.7 else 0.8) * m:GetScale()
			local low = hit.Position.Y
			for i = 0, 7 do
				local q = workspace:Raycast(hit.Position + Vector3.new(math.cos(i * 0.785) * r, 8, math.sin(i * 0.785) * r), Vector3.new(0, -20, 0), onlyTerrain)
				if q then low = math.min(low, q.Position.Y) end
			end
			m:PivotTo(m:GetPivot() + Vector3.new(0, math.max(low, hit.Position.Y - 2) - 0.15 - p.Y, 0))
			trees += 1
		end
	end
	return ("arvores=%d pedras=%d"):format(trees, rocks)
end

-- CANTEIROS: toda árvore plantada em piso (calçada, praça, calçadão) ganha um quadro de terra com meio-fio em volta do tronco. Cada lado
-- vai até onde cabe, sem invadir rua, prédio ou objeto. Fica em Cidade.Chao (não quebra: a árvore sai e o canteiro permanece).
function N.Canteiros(): string
	local c = city() :: any
	local old = c.Chao:FindFirstChild("Canteiros")
	if old then old:Destroy() end
	local root = Instance.new("Folder")
	root.Name = "Canteiros"
	local floor = RaycastParams.new()
	floor.FilterType = Enum.RaycastFilterType.Include
	floor.FilterDescendantsInstances = { c.Chao, c.Ruas, c.Mundo, workspace.Terrain }
	local solid = OverlapParams.new()
	solid.FilterType = Enum.RaycastFilterType.Include
	solid.FilterDescendantsInstances = { c.Predios, c.Objetos }
	local CURB, SOIL, W = Color3.fromRGB(172, 167, 158), Color3.fromRGB(96, 72, 52), 0.42
	local function part(parent: Instance, name: string, size: Vector3, pos: Vector3, color: Color3, mat: Enum.Material)
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame, p.Color, p.Material, p.Anchored = name, size, CFrame.new(pos), color, mat, true
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = parent
	end
	local made, small = 0, 0
	for i, m in c.Objetos:GetChildren() do
		if i % 250 == 0 then task.wait() end
		if (m.Name ~= "ArvoreRedonda" and m.Name ~= "Pinheiro") or not m:GetAttribute("Pack") then continue end
		local p = m:GetPivot().Position
		local g = workspace:Raycast(p + Vector3.new(0, 2, 0), Vector3.new(0, -5, 0), floor)
		if not g or g.Material ~= Enum.Material.Pavement then continue end
		local o = g.Position
		local function clear(x0: number, z0: number, x1: number, z1: number): boolean
			for _, q in workspace:GetPartBoundsInBox(CFrame.new(o.X + (x0 + x1) / 2, o.Y + 1.2, o.Z + (z0 + z1) / 2), Vector3.new(x1 - x0, 1.8, z1 - z0), solid) do
				if q.Name ~= "Folhas" and q.Name ~= "Fio" and not q:IsDescendantOf(m) then return false end
			end
			return true
		end
		local function reach(dx: number, dz: number): number
			for _, e in { 2.4, 2.1, 1.8, 1.5, 1.2 } do
				local f = workspace:Raycast(o + Vector3.new(dx * (e + 0.1), 2, dz * (e + 0.1)), Vector3.new(0, -4, 0), floor)
				if f and f.Material == Enum.Material.Pavement and math.abs(f.Position.Y - o.Y) < 0.06
					and clear(math.min(dx * e, -0.9 * math.abs(dz)), math.min(dz * e, -0.9 * math.abs(dx)), math.max(dx * e, 0.9 * math.abs(dz)), math.max(dz * e, 0.9 * math.abs(dx))) then return e end
			end
			return 0.95
		end
		local x0, x1, z0, z1 = -reach(-1, 0), reach(1, 0), -reach(0, -1), reach(0, 1)
		for _ = 1, 5 do -- cantos
			if clear(x0, z0, x1, z1) then break end
			x0, x1, z0, z1 = math.min(x0 + 0.3, -0.95), math.max(x1 - 0.3, 0.95), math.min(z0 + 0.3, -0.95), math.max(z1 - 0.3, 0.95)
		end
		if math.min(x1 - x0, z1 - z0) < 2.6 then small += 1 end
		local f = Instance.new("Model")
		f.Name = "CanteiroArvore"
		local cx, cz, sx, sz = o.X + (x0 + x1) / 2, o.Z + (z0 + z1) / 2, x1 - x0, z1 - z0
		local y = o.Y
		part(f, "TreePit", Vector3.new(sx, 0.8, W), Vector3.new(cx, y + 0.2, o.Z + z0 + W / 2), CURB, Enum.Material.Concrete)
		part(f, "TreePit", Vector3.new(sx, 0.8, W), Vector3.new(cx, y + 0.2, o.Z + z1 - W / 2), CURB, Enum.Material.Concrete)
		part(f, "TreePit", Vector3.new(W, 0.8, sz - 2 * W), Vector3.new(o.X + x0 + W / 2, y + 0.2, cz), CURB, Enum.Material.Concrete)
		part(f, "TreePit", Vector3.new(W, 0.8, sz - 2 * W), Vector3.new(o.X + x1 - W / 2, y + 0.2, cz), CURB, Enum.Material.Concrete)
		part(f, "TreeSoil", Vector3.new(sx - 2 * W, 0.6, sz - 2 * W), Vector3.new(cx, y + 0.12, cz), SOIL, Enum.Material.Ground)
		if math.min(sx, sz) >= 3.6 and rng:NextNumber() < 0.45 then -- flores em dois cantos
			local s = if rng:NextNumber() < 0.5 then 1 else -1
			for _, d in { 1, -1 } do
				local at = Vector3.new(cx + d * (sx / 2 - W - 0.62), y + 0.3, cz + d * s * (sz / 2 - W - 0.62))
				local fl = place(f, "Flor", pick("Flor"), at, 0.44)
				local leaf = fl:FindFirstChild("Folhas") :: BasePart
				leaf.CanCollide, leaf.CanQuery, leaf.Name = false, false, "FlorCanteiro"
				leaf.Parent = f
				fl:Destroy()
			end
		end
		f.Parent = root
		made += 1
	end
	root.Parent = c.Chao
	return ("canteiros=%d estreitos=%d"):format(made, small)
end

function N.Trocar(): string
	local objects, count = city():FindFirstChild("Objetos") :: Instance, {} :: { [string]: number }
	local buildings = { city():FindFirstChild("Predios") :: Instance }
	for i, m in objects:GetChildren() do
		if i % 200 == 0 then task.wait() end
		if not m:IsA("Model") or m:GetAttribute("Pack") then continue end
		local kind: string? = nil
		local k = 1
		local bb, size = m:GetBoundingBox()
		local ground = bb.Position - Vector3.new(0, size.Y / 2, 0)
		local hill = m:GetAttribute("Montanha") == true
		if hill then ground += Vector3.new(0, 0.3, 0) end
		if m.Name == "Pinheiro" then
			kind, k = "Pinheiro", if hill then rng:NextNumber(0.95, 1.5) else rng:NextNumber(0.8, 1.02)
		elseif m.Name == "ArvoreRedonda" then
			local leaf = m:FindFirstChild("Folhas") :: BasePart
			local pink = leaf.Color.R > 0.8 and leaf.Color.B > 0.6
			local tight = solidNear(ground, 6.5, buildings)
			if pink then kind = if tight then "CerejeiraEsguia" else "Cerejeira"
			elseif tight then kind = "Esguia"
			elseif rng:NextNumber() < 0.12 then kind = "Outono"
			else kind = if rng:NextNumber() < 0.3 then "Esguia" else "Larga" end
			k = if tight then rng:NextNumber(0.72, 0.9) elseif hill then rng:NextNumber(0.9, 1.15) else rng:NextNumber(0.84, 1.02)
		elseif m.Name == "Arbusto" then
			kind, k = "Arbusto", rng:NextNumber(0.8, 1.05)
		elseif m.Name == "Vaso" or m.Name == "Canteiro" then
			-- só a planta muda; o vaso/borda fica
			local plant = m:FindFirstChild(if m.Name == "Vaso" then "Folhas" else "Flores") :: BasePart?
			if plant then
				local top = plant.CFrame * CFrame.new(0, -plant.Size.Y / 2, 0)
				local spots = if m.Name == "Vaso" then { 0 } else { -3, 0, 3 }
				local group = if m.Name == "Vaso" and rng:NextNumber() < 0.5 then "Arbusto" else "Flor"
				plant:Destroy()
				for _, x in spots do
					local mold = pick(group)
					local s = place(m, "Planta", mold, (top * CFrame.new(x, 0, 0)).Position, if group == "Arbusto" then 0.62 else 1.05)
					local f = s:FindFirstChild("Folhas") :: BasePart
					f.Parent = m
					s:Destroy()
				end
				m:SetAttribute("Pack", group)
				count[m.Name] = (count[m.Name] or 0) + 1
			end
		end
		if kind then
			local new = place(objects, m.Name, pick(kind), ground, k)
			new:SetAttribute("Pack", kind)
			if hill then new:SetAttribute("Montanha", true) end
			m:Destroy()
			count[kind] = (count[kind] or 0) + 1
		end
	end
	local t = {}
	for k, v in count do table.insert(t, k .. "=" .. v) end
	table.sort(t)
	return table.concat(t, " ")
end

-- pedras: soltas no gramado (dá para pegar e arremessar) e rochedos fixos na montanha
function N.Pedras(): string
	local objects = city():FindFirstChild("Objetos") :: Instance
	for _, m in objects:GetChildren() do if m.Name == "Pedra" then m:Destroy() end end
	local hill = (city() :: any).Mundo.Relevo:FindFirstChild("MontanhaTunel") :: Instance?
	local small, big = 0, 0
	local trees = {}
	for _, m in objects:GetChildren() do if m:IsA("Model") and m:GetAttribute("Pack") and (m.Name == "ArvoreRedonda" or m.Name == "Pinheiro") then table.insert(trees, m) end end
	for _, t in trees do
		if small >= 150 then break end
		if rng:NextNumber() > 0.3 then continue end
		local a, d = rng:NextNumber(0, 6.283), rng:NextNumber(3.5, 7)
		local p = t:GetPivot().Position + Vector3.new(math.cos(a) * d, 0, math.sin(a) * d)
		local hit = workspace:Raycast(p + Vector3.new(0, 6, 0), Vector3.new(0, -14, 0))
		if not hit or hit.Normal.Y < 0.85 or (hit.Material ~= Enum.Material.Grass and hit.Material ~= Enum.Material.LeafyGrass) or hit.Instance.Name == "Folhas" then continue end
		local m = place(objects, "Pedra", pick(if rng:NextNumber() < 0.6 then "PedraClara" else "PedraMarrom"), hit.Position - Vector3.new(0, 0.25, 0), rng:NextNumber(0.6, 1.15))
		m:SetAttribute("Pack", "Pedra")
		if t:GetAttribute("Montanha") then m:SetAttribute("Montanha", true) end
		small += 1
	end
	if hill then
		local old = hill:FindFirstChild("Rochedos")
		if old then old:Destroy() end
		local f = Instance.new("Folder")
		f.Name = "Rochedos"
		big = N.Rochedos(f, { -190, -1036, 190, -784 }, 42, 22, 1.8, 3.8, { hill, objects }) -- longe da trilha e das árvores
		f.Parent = hill
	end
	return ("pedras=%d rochedos=%d"):format(small, big)
end

return N
