--!strict
-- Troca as árvores/arbustos simples (peças) pelos modelos prontos de ServerStorage.PackNatureza (origem no atributo "Fontes") e espalha
-- pedras. Os geradores da cidade/montanha continuam só marcando o LUGAR; rode este por último, no Edit:
--   local N = require(game.ServerStorage.GerarNatureza:Clone()) ; N.Trocar() ; N.Pedras()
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
		local spots: { Vector3 } = {}
		for _ = 1, 1500 do
			if big >= 42 then break end
			local x, z = rng:NextNumber(-190, 190), rng:NextNumber(-1036, -784)
			local hit = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -260, 0))
			if not hit or hit.Instance ~= workspace.Terrain or hit.Position.Y < 6 or hit.Normal.Y > 0.86 or hit.Normal.Y < 0.35 then continue end
			local ok = true
			for _, q in spots do if (q - hit.Position).Magnitude < 22 then ok = false break end end
			local op = OverlapParams.new()
			op.FilterType = Enum.RaycastFilterType.Include
			op.FilterDescendantsInstances = { hill, objects }
			if not ok or #workspace:GetPartBoundsInRadius(hit.Position, 11, op) > 0 then continue end -- longe da trilha e das árvores
			local k = rng:NextNumber(1.6, 3.6)
			place(f, "Rochedo", pick("PedraClara"), hit.Position - Vector3.new(0, k * 1.1, 0), k)
			table.insert(spots, hit.Position)
			big += 1
		end
		f.Parent = hill
	end
	return ("pedras=%d rochedos=%d"):format(small, big)
end

return N
