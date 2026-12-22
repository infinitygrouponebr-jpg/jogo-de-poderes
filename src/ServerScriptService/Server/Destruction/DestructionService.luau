-- Destruição de prédios: golpes, explosões, objetos arremessados e corpos jogados contra a parede abrem buracos de verdade.
--   Carve(centro, raio)  corta das peças só o que está na esfera (grade de blocos no espaço de cada peça); o resto da peça vira poucas
--                        peças grandes. O buraco é real: dá para atravessar, atirar e enxergar por ele.
--   Sustentação          depois do corte, cada prédio confere (1) se cada andar ainda tem parede/coluna suficiente e (2) o que ficou sem
--                        ligação com o chão. O que não se sustenta treme e desaba (física do MapInteraction: assenta e vira entulho).
--   RestoreAll           (gancho do MapInteraction.RestoreAll, no reset da partida) apaga os pedaços e devolve as peças originais.
-- Atributos lidos: no Model, "Andares" = "0,14,26" (altura local do piso de cada andar, com o topo no fim); nas peças, "Est" = true
-- (parede, coluna, laje: sustenta) e "Fragil" = true (vidro, letreiro: quebra inteira com qualquer golpe).
-- Tudo aqui é servidor. Os cacos que voam são só visuais e nascem no cliente (evento Crumble).
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Destruction)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local StatusService = require(script.Parent.Parent.Combat.StatusService)
local MapInteraction = require(script.Parent.Parent.Powers.MapInteraction)
local WireService = require(script.Parent.WireService)

local Destruction = {}

type Box = { Min: Vector3, Max: Vector3, S: boolean }
type Snap = { Parent: Instance?, Cf: CFrame, Collide: boolean, Group: string, Transp: number, Box: Box }
type Building = {
	Model: Model, Inv: CFrame, Boxes: { [BasePart]: Box }, Snap: { [BasePart]: Snap }, Touched: { [BasePart]: boolean },
	Pieces: { [BasePart]: boolean }, Floating: { [BasePart]: BasePart }, Levels: { { Y: number, Area: number } }, Base: number,
	Dirty: boolean, Source: any?,
}
local buildings: { [Instance]: Building } = {}
local pieceTotal = 0
local epoch = 0 -- muda a cada reset: um desabamento em andamento não pode derrubar o prédio já restaurado
local rng = Random.new()

-- onde há prédio destrutível: a pasta com a tag DestructibleRoot (a cidade tem ~2 mil modelos; listar um por um pesa). Sem ela, os modelos.
local function containers(): { Instance }
	local roots = CollectionService:GetTagged(Config.RootTag)
	return #roots > 0 and roots or CollectionService:GetTagged(Config.Tag)
end

-- REGISTRO ---------------------------------------------------------------------------------------------------------------------
local function boxOf(inv: CFrame, p: BasePart): Box
	local rel = inv * p.CFrame
	local s = p.Size / 2
	local r, u, l = rel.RightVector, rel.UpVector, rel.LookVector
	local h = Vector3.new(
		math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
		math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
		math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z)
	return { Min = rel.Position - h, Max = rel.Position + h, S = p:GetAttribute("Est") == true }
end

local function sectionArea(b: Building, y: number): number
	local a = 0
	for _, bx in b.Boxes do
		if bx.S and bx.Min.Y <= y and bx.Max.Y >= y then a += (bx.Max.X - bx.Min.X) * (bx.Max.Z - bx.Min.Z) end
	end
	return a
end

local CELL = 8
local TOUCH = 0.3
-- peças ligadas ao chão (caminho de peças que se encostam). Enfeite não sustenta parede.
local function supported(b: Building): { [BasePart]: boolean }
	local grid: { [Vector3]: { BasePart } } = {}
	local function each(bx: Box, fn: (Vector3) -> ())
		for x = (bx.Min.X - TOUCH) // CELL, (bx.Max.X + TOUCH) // CELL do
			for y = (bx.Min.Y - TOUCH) // CELL, (bx.Max.Y + TOUCH) // CELL do
				for z = (bx.Min.Z - TOUCH) // CELL, (bx.Max.Z + TOUCH) // CELL do fn(Vector3.new(x, y, z)) end
			end
		end
	end
	local reached, queue = {}, {}
	for p, bx in b.Boxes do
		each(bx, function(k)
			local list = grid[k]
			if list then table.insert(list, p) else grid[k] = { p } end
		end)
		if bx.Min.Y <= b.Base + 0.7 then
			reached[p] = true
			table.insert(queue, p)
		end
	end
	local i = 1
	while i <= #queue do
		local bx = b.Boxes[queue[i]]
		i += 1
		each(bx, function(k)
			for _, q in grid[k] or {} do
				if not reached[q] then
					local o = b.Boxes[q]
					if (bx.S or not o.S)
						and o.Min.X <= bx.Max.X + TOUCH and o.Max.X >= bx.Min.X - TOUCH
						and o.Min.Y <= bx.Max.Y + TOUCH and o.Max.Y >= bx.Min.Y - TOUCH
						and o.Min.Z <= bx.Max.Z + TOUCH and o.Max.Z >= bx.Min.Z - TOUCH then
						reached[q] = true
						table.insert(queue, q)
					end
				end
			end
		end)
	end
	return reached
end

local function register(model: Instance): Building?
	if buildings[model] then return buildings[model] end
	if not model:IsA("Model") or not model:IsDescendantOf(Workspace) then return nil end
	local inv = model:GetPivot():Inverse()
	local b: Building = { Model = model, Inv = inv, Boxes = {}, Snap = {}, Touched = {}, Pieces = {}, Floating = {}, Levels = {},
		Base = 0, Dirty = false }
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Anchored and p.Name ~= "Fio" and not CollectionService:HasTag(p, Config.SolidTag) then
			local bx = boxOf(inv, p)
			b.Boxes[p] = bx
			b.Snap[p] = { Parent = p.Parent, Cf = p.CFrame, Collide = p.CanCollide, Group = p.CollisionGroup, Transp = p.Transparency, Box = bx }
		end
	end
	local floors = {}
	for n in string.gmatch(tostring(model:GetAttribute("Andares") or ""), "[%-%d%.]+") do table.insert(floors, tonumber(n)) end
	if floors[1] then b.Base = floors[1] end
	for i = 1, #floors - 1 do
		for _, t in { 0.2, 0.5, 0.8 } do
			local y = floors[i] + (floors[i + 1] - floors[i]) * t
			local a = sectionArea(b, y)
			if a > 0 then table.insert(b.Levels, { Y = y, Area = a }) end
		end
	end
	local ok = supported(b)
	-- enfeite que não encosta em nada (roupa no varal, vidro recuado): fica preso à peça apoiada mais próxima e cai junto com ela
	for p, bx in b.Boxes do
		if not ok[p] then
			local best, bestD = nil, math.huge
			for q in ok do
				local o = b.Boxes[q]
				local d = (bx.Min - o.Max):Max(o.Min - bx.Max):Max(Vector3.zero).Magnitude
				if d < bestD then best, bestD = q, d end
			end
			if best then b.Floating[p] = best end
		end
	end
	buildings[model] = b
	model.Destroying:Connect(function() buildings[model] = nil end)
	return b
end

function Destruction.Info(model: Instance): any
	return register(model)
end

local function buildingOf(p: Instance): Building?
	local cur = p.Parent
	while cur and cur ~= Workspace do
		if CollectionService:HasTag(cur, Config.Tag) then return register(cur) end
		cur = cur.Parent
	end
	return nil
end

-- TIRAR / CRIAR PEÇAS ------------------------------------------------------------------------------------------------------------
local function drop(b: Building, p: BasePart)
	b.Boxes[p] = nil
	MapInteraction.Forget(p)
	if b.Snap[p] then
		b.Touched[p] = true
		p.Parent = nil -- original: guardada para o reset
	else
		if b.Pieces[p] then
			b.Pieces[p] = nil
			pieceTotal -= 1
		end
		p:Destroy()
	end
end

local function template(p: BasePart): BasePart
	local t = p:Clone()
	for _, c in t:GetChildren() do if not c:IsA("Texture") then c:Destroy() end end
	return t
end

local function addPiece(b: Building, t: BasePart, parent: Instance?, base: CFrame, lo: Vector3, hi: Vector3): BasePart?
	local s = hi - lo
	if math.min(s.X, s.Y, s.Z) < 0.05 then return nil end
	local c = t:Clone()
	c.Size = s
	c.CFrame = base * CFrame.new((lo + hi) / 2)
	c.Parent = parent
	b.Pieces[c] = true
	b.Boxes[c] = boxOf(b.Inv, c)
	pieceTotal += 1
	return c
end

type Bit = { P: Vector3, S: Vector3, C: Color3, M: string, T: number }
local function bitOf(p: BasePart, pos: Vector3?, size: Vector3?): Bit
	return { P = pos or p.Position, S = size or p.Size, C = p.Color, M = p.Material.Name, T = p.Transparency }
end

-- corta da peça o que está na esfera. Devolve true se tirou alguma coisa; `bits` recebe os blocos arrancados.
local function carvePart(b: Building, p: BasePart, center: Vector3, radius: number, voxel: number, bits: { Bit }): boolean
	local size, base = p.Size, p.CFrame
	local c = base:PointToObjectSpace(center)
	local h = size / 2
	local near = Vector3.new(math.clamp(c.X, -h.X, h.X), math.clamp(c.Y, -h.Y, h.Y), math.clamp(c.Z, -h.Z, h.Z))
	local dist = (near - c).Magnitude
	if dist > radius then return false end
	local block = p:IsA("Part") and p.Shape == Enum.PartType.Block
	local big = math.max(size.X, size.Y, size.Z)
	if not block or MapInteraction.IsDisplaced(p) or p:GetAttribute("Fragil") or big <= voxel * 1.5 then
		-- peça pequena, vidro, entulho ou forma que não dá para cortar: sai inteira se o golpe pegou de verdade
		if big <= voxel * 1.5 and (p.Position - center).Magnitude > radius * 1.05 then return false end
		if not block and dist > radius * 0.8 then return false end
		table.insert(bits, bitOf(p))
		drop(b, p)
		return true
	end

	local n, cell, lo, hi = {}, {}, {}, {}
	local S, C = { size.X, size.Y, size.Z }, { c.X, c.Y, c.Z }
	for a = 1, 3 do
		n[a] = math.max(1, math.round(S[a] / voxel))
		cell[a] = S[a] / n[a]
		lo[a] = math.clamp(math.floor((C[a] - radius + S[a] / 2) / cell[a]) + 1, 1, n[a])
		hi[a] = math.clamp(math.floor((C[a] + radius + S[a] / 2) / cell[a]) + 1, 1, n[a])
	end
	local function off(a: number, i: number): number -- distância do centro da célula ao centro da esfera, num eixo
		if n[a] == 1 then return math.max(math.abs(C[a]) - S[a] / 2, 0) end
		return C[a] - (-S[a] / 2 + (i - 0.5) * cell[a])
	end
	local keep, removed = {}, 0
	local nx, ny, nz = hi[1] - lo[1] + 1, hi[2] - lo[2] + 1, hi[3] - lo[3] + 1
	for x = 1, nx do
		local dx = off(1, lo[1] + x - 1)
		for y = 1, ny do
			local dy = off(2, lo[2] + y - 1)
			for z = 1, nz do
				local dz = off(3, lo[3] + z - 1)
				local r = radius * (0.88 + rng:NextNumber() * 0.24)
				local out = dx * dx + dy * dy + dz * dz <= r * r
				keep[((x - 1) * ny + (y - 1)) * nz + z] = not out
				if out then
					removed += 1
					local pos = Vector3.new(-h.X + (lo[1] + x - 1.5) * cell[1], -h.Y + (lo[2] + y - 1.5) * cell[2], -h.Z + (lo[3] + z - 1.5) * cell[3])
					table.insert(bits, bitOf(p, base * pos, Vector3.new(cell[1], cell[2], cell[3])))
				end
			end
		end
	end
	if removed == 0 then return false end

	local t = template(p)
	local parent = p.Parent
	local function v(x: number, y: number, z: number): Vector3 -- canto (em células, 0..n) no espaço da peça
		return Vector3.new(-h.X + x * cell[1], -h.Y + y * cell[2], -h.Z + z * cell[3])
	end
	-- o que está fora da área do golpe: até 6 peças grandes
	local x0, x1, y0, y1, z0, z1 = lo[1] - 1, hi[1], lo[2] - 1, hi[2], lo[3] - 1, hi[3]
	addPiece(b, t, parent, base, v(0, 0, 0), v(x0, n[2], n[3]))
	addPiece(b, t, parent, base, v(x1, 0, 0), v(n[1], n[2], n[3]))
	addPiece(b, t, parent, base, v(x0, 0, 0), v(x1, y0, n[3]))
	addPiece(b, t, parent, base, v(x0, y1, 0), v(x1, n[2], n[3]))
	addPiece(b, t, parent, base, v(x0, y0, 0), v(x1, y1, z0))
	addPiece(b, t, parent, base, v(x0, y0, z1), v(x1, y1, n[3]))
	-- a borda do buraco: junta as células que sobraram em blocos maiores
	local function at(x: number, y: number, z: number): boolean
		return keep[((x - 1) * ny + (y - 1)) * nz + z]
	end
	for x = 1, nx do
		for y = 1, ny do
			for z = 1, nz do
				if at(x, y, z) then
					local ex, ey, ez = x, y, z
					while ez < nz and at(x, y, ez + 1) do ez += 1 end
					local grow = true
					while grow and ey < ny do
						for k = z, ez do if not at(x, ey + 1, k) then grow = false break end end
						if grow then ey += 1 end
					end
					grow = true
					while grow and ex < nx do
						for j = y, ey do
							for k = z, ez do if not at(ex + 1, j, k) then grow = false break end end
							if not grow then break end
						end
						if grow then ex += 1 end
					end
					for i = x, ex do for j = y, ey do for k = z, ez do keep[((i - 1) * ny + (j - 1)) * nz + k] = false end end end
					addPiece(b, t, parent, base, v(x0 + x - 1, y0 + y - 1, z0 + z - 1), v(x0 + ex, y0 + ey, z0 + ez))
				end
			end
		end
	end
	t:Destroy()
	drop(b, p)
	return true
end

-- blocos para o cliente desenhar (amostra: no máximo MaxBlocks)
local function crumble(center: Vector3, radius: number, bits: { Bit }, dir: Vector3?, kind: string?)
	if #bits == 0 then return end
	local pick = {}
	local step = math.max(1, #bits / Config.MaxBlocks)
	local i = 1
	while i <= #bits and #pick < Config.MaxBlocks do
		table.insert(pick, bits[math.floor(i)])
		i += step
	end
	Feedback.Broadcast("Crumble", { Position = center, Radius = radius, Direction = dir, Bits = pick, Count = #bits, Kind = kind })
end

-- DESABAR ---------------------------------------------------------------------------------------------------------------------
local function splitFalling(b: Building, p: BasePart): { BasePart }
	local s = p.Size
	if math.max(s.X, s.Y, s.Z) <= Config.FallPiece * 1.2 or not (p:IsA("Part") and p.Shape == Enum.PartType.Block) then return { p } end
	local function cnt(d: number): number return math.clamp(math.ceil(d / Config.FallPiece), 1, 6) end
	local nx, ny, nz = cnt(s.X), cnt(s.Y), cnt(s.Z)
	local t, out, h = template(p), {}, s / 2
	for i = 0, nx - 1 do
		for j = 0, ny - 1 do
			for k = 0, nz - 1 do
				local lo = Vector3.new(-h.X + i * s.X / nx, -h.Y + j * s.Y / ny, -h.Z + k * s.Z / nz)
				local q = addPiece(b, t, p.Parent, p.CFrame, lo, lo + Vector3.new(s.X / nx, s.Y / ny, s.Z / nz))
				if q then table.insert(out, q) end
			end
		end
	end
	t:Destroy()
	drop(b, p)
	return out
end

local function crush(b: Building, lo: Vector3, hi: Vector3, source: any?)
	local mid = b.Model:GetPivot() * CFrame.new((lo.X + hi.X) / 2, 0, (lo.Z + hi.Z) / 2)
	for _, e in EntityService.All() do
		if e.Alive and e.Root.Parent then
			local l = mid:PointToObjectSpace(e.Root.Position)
			if math.abs(l.X) < (hi.X - lo.X) / 2 + 1 and math.abs(l.Z) < (hi.Z - lo.Z) / 2 + 1 and l.Y < hi.Y and l.Y > b.Base - 2 then
				local by = source ~= e and source or nil
				if not (by and EntityService.AreAllies(by, e)) then
					CombatService.ApplyDamage(e, Config.CrushDamage, { Source = by, PowerId = "Collapse" })
					if e.Alive then StatusService.ApplyControl(e, "Stun", 0.6) end
				end
			end
		end
	end
end

local function fall(b: Building, list: { BasePart })
	local lo, hi = Vector3.one * math.huge, Vector3.one * -math.huge
	local parts, born = {}, epoch
	for _, p in list do
		local bx = b.Boxes[p]
		if bx then
			lo, hi = lo:Min(bx.Min), hi:Max(bx.Max)
			for _, q in splitFalling(b, p) do table.insert(parts, q) end
		end
	end
	if #parts == 0 then return end
	table.sort(parts, function(x, y) return x.Size.X * x.Size.Y * x.Size.Z > y.Size.X * y.Size.Y * y.Size.Z end)
	local big = #parts > 12
	local center = b.Model:GetPivot() * ((lo + hi) / 2)
	local bits, falling = {}, {}
	for i, p in parts do
		if i > Config.MaxFall or p.Transparency > 0.3 or not MapInteraction.Release(p, 0.3) then
			table.insert(bits, bitOf(p))
			drop(b, p)
		else
			b.Boxes[p] = nil
			if b.Snap[p] then b.Touched[p] = true end
			local away = Vector3.new(p.Position.X - center.X, 0, p.Position.Z - center.Z)
			away = away.Magnitude > 0.5 and away.Unit or Vector3.zero
			p.AssemblyLinearVelocity = away * rng:NextNumber(2, 9) + Vector3.new(0, rng:NextNumber(-14, -4), 0)
			p.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-1.4, 1.4), rng:NextNumber(-0.8, 0.8), rng:NextNumber(-1.4, 1.4))
			table.insert(falling, p)
		end
		if i % 60 == 0 then
			task.wait()
			if epoch ~= born then return end
		end
	end
	local span = math.max(hi.X - lo.X, hi.Z - lo.Z)
	crumble(center, math.clamp(span / 2, 3, 30), bits, nil, big and "Fall" or nil)
	if big then
		local floor = b.Model:GetPivot() * Vector3.new((lo.X + hi.X) / 2, b.Base, (lo.Z + hi.Z) / 2)
		local t = math.clamp(math.sqrt(2 * math.max(lo.Y - b.Base, 2) / Workspace.Gravity), 0.15, 1)
		task.delay(t, function()
			if epoch ~= born then return end
			Feedback.Broadcast("BuildingFall", { Position = floor, Size = hi - lo, Rotation = b.Model:GetPivot().Rotation })
			crush(b, lo, hi, b.Source)
		end)
	end
	task.delay(Config.RubbleSeconds, function()
		for i, p in falling do
			if epoch ~= born then return end
			if p.Parent and MapInteraction.IsDisplaced(p) and rng:NextNumber() > Config.RubbleKeep then drop(b, p) end
			if i % 12 == 0 then task.wait(0.1) end
		end
	end)
end

local function verify(b: Building)
	-- peças que outro poder já levou não contam mais
	for p in b.Boxes do
		if not p.Parent or MapInteraction.IsDisplaced(p) or p.Transparency >= 1 then
			b.Boxes[p] = nil
			if b.Snap[p] then b.Touched[p] = true end
		end
	end
	local list, cut = {}, nil
	for _, lv in b.Levels do
		if sectionArea(b, lv.Y) < lv.Area * Config.Support then cut = lv.Y break end
	end
	if cut then
		for p, bx in b.Boxes do
			if (bx.Min.Y + bx.Max.Y) / 2 > cut then table.insert(list, p) end
		end
	end
	if #list == 0 then
		local ok = supported(b)
		for p in b.Boxes do
			if not ok[p] then
				local hook = b.Floating[p]
				if not hook or not b.Boxes[hook] then table.insert(list, p) end
			end
		end
	end
	if #list == 0 then return end
	if #list > 12 then
		local bx0, bx1 = Vector3.one * math.huge, Vector3.one * -math.huge
		for _, p in list do bx0, bx1 = bx0:Min(b.Boxes[p].Min), bx1:Max(b.Boxes[p].Max) end
		Feedback.Broadcast("BuildingShake", { Position = b.Model:GetPivot() * Vector3.new((bx0.X + bx1.X) / 2, bx0.Y, (bx0.Z + bx1.Z) / 2),
			Size = bx1 - bx0, Rotation = b.Model:GetPivot().Rotation, Duration = Config.Warn })
		local born = epoch
		task.wait(Config.Warn)
		if epoch ~= born then return end
	end
	fall(b, list)
	b.Dirty = true -- confere de novo: o que caiu podia estar segurando outra parte
end

local function schedule(b: Building, source: any?)
	if source then b.Source = source end
	if b.Dirty then return end
	b.Dirty = true
	task.delay(Config.CheckDelay, function()
		for _ = 1, 4 do
			b.Dirty = false
			if not b.Model.Parent then return end
			local ok, err = pcall(verify, b)
			WireService.Check(b.Model)
			if not ok then warn("[Destruction] " .. tostring(err)) b.Dirty = false return end
			if not b.Dirty then return end
			task.wait(Config.CheckDelay)
		end
		b.Dirty = false
	end)
end

-- API --------------------------------------------------------------------------------------------------------------------------
local function overlap(): OverlapParams
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = containers()
	return op
end

-- Abre um buraco. opts: Source (entidade), Direction, FragileOnly. Devolve quantos blocos saíram.
function Destruction.Carve(center: Vector3, radius: number, opts: any?): number
	opts = opts or {}
	local found = Workspace:GetPartBoundsInRadius(center, radius, overlap())
	if #found == 0 then return 0 end
	if not opts.FragileOnly then WireService.CutNear(center, radius) end
	local voxel = math.clamp(radius * Config.VoxelPerRadius, Config.VoxelMin, Config.VoxelMax)
	if pieceTotal > Config.MaxPieces * 0.6 then voxel = math.max(voxel, 2.8) end
	if pieceTotal > Config.MaxPieces then voxel = math.max(voxel, 5) end
	table.sort(found, function(x, y) return (x.Position - center).Magnitude < (y.Position - center).Magnitude end)
	local bits, hit, cut = {}, {}, 0
	for _, p in found do
		if cut >= Config.MaxCarveParts then break end
		if p.Name ~= "Fio" and p.Transparency < 1 and not CollectionService:HasTag(p, Config.SolidTag) and (not opts.FragileOnly or p:GetAttribute("Fragil")) then
			local b = buildingOf(p)
			if b and carvePart(b, p, center, radius, voxel, bits) then
				hit[b] = true
				cut += 1
			end
		end
	end
	crumble(center, radius, bits, opts.Direction)
	for b in hit do schedule(b, opts.Source) end
	return #bits
end

-- golpe corpo a corpo: strong = 5º golpe, heavy = pesado. O leve só quebra o que é frágil (vidro, letreiro).
function Destruction.Swing(e, hit, look: Vector3, heavy: boolean, strong: boolean)
	local list = containers()
	if #list == 0 then return end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = list
	local from = e.Root.Position - look * 0.5
	local r = Workspace:Raycast(from, look * (hit.Range + 1.5), params) or Workspace:Spherecast(from, 1, look * (hit.Range + 1), params)
	if not r or CollectionService:HasTag(r.Instance, Config.SolidTag) then return end
	local pos = r.Position
	if heavy or strong then
		Destruction.Carve(pos + look * 0.6, heavy and Config.Heavy or Config.Strong, { Source = e, Direction = look })
	elseif Destruction.Carve(pos, 2, { Source = e, Direction = look, FragileOnly = true }) == 0 then
		Feedback.Broadcast("Crumble", { Position = pos, Radius = 1, Direction = r.Normal, Bits = { bitOf(r.Instance :: BasePart, pos, Vector3.one * 0.5) }, Count = 1, Kind = "Chip" })
	end
end

-- corpo empurrado: se bater numa parede destrutível, atravessa
function Destruction.Slam(t, velocity: Vector3, source: any?)
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	if flat.Magnitude < 25 or #containers() == 0 then return end
	local dir = flat.Unit
	task.spawn(function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = containers()
		local t0 = os.clock()
		while os.clock() - t0 < Config.SlamWindow and t.Alive and t.Root.Parent do
			local r = Workspace:Raycast(t.Root.Position, dir * 4.5, params)
			if r and not CollectionService:HasTag(r.Instance, Config.SolidTag) then
				if Destruction.Carve(r.Position + dir, Config.Slam, { Source = source, Direction = dir }) > 0 then
					CombatService.ApplyDamage(t, Config.SlamDamage, { Source = source, Tag = "Slam" })
				end
				return
			end
			task.wait(0.04)
		end
	end)
end

-- depois que outro poder mexeu nas peças (Singularidade): registra os blocos novos e confere a sustentação em volta
function Destruction.Refresh(center: Vector3, radius: number, source: any?)
	local hit = {}
	WireService.CutNear(center, radius * 0.6)
	for _, p in Workspace:GetPartBoundsInRadius(center, radius, overlap()) do
		if p.Name ~= "Fio" and not CollectionService:HasTag(p, Config.SolidTag) then
			local b = buildingOf(p)
			if b then
				hit[b] = true
				if not b.Boxes[p] and p.Anchored and p.Transparency < 1 and not MapInteraction.IsDisplaced(p) then b.Boxes[p] = boxOf(b.Inv, p) end
			end
		end
	end
	for b in hit do schedule(b, source) end
end

function Destruction.PieceCount(): number
	return pieceTotal
end

function Destruction.RestoreAll()
	epoch += 1
	for _, b in buildings do
		for p in b.Pieces do
			MapInteraction.Forget(p)
			p:Destroy()
		end
		table.clear(b.Pieces)
		table.clear(b.Boxes)
		for p, s in b.Snap do
			if b.Touched[p] then
				MapInteraction.Forget(p)
				p.Anchored = true
				p.CFrame = s.Cf
				p.CanCollide = s.Collide
				p.CollisionGroup = s.Group
				p.Transparency = s.Transp
				p.Parent = s.Parent
			end
			b.Boxes[p] = s.Box
		end
		table.clear(b.Touched)
		b.Source = nil
	end
	pieceTotal = 0
	WireService.RestoreAll()
end
MapInteraction.OnRestore(Destruction.RestoreAll)

-- (cada prédio é registrado no primeiro golpe que leva: guardar as ~100 mil peças da cidade de antemão gastaria memória à toa)

return Destruction
