-- Gerador da cidade inteira (rodar no Edit, leva ~1 min): require(game.ServerStorage.GerarCidade:Clone()).Build(semente)
-- Cria Workspace.CidadeNova (2400 x 2400, bairro japonês de anime). Não mexe no relevo, água, pontes e túneis (Cidade.Mundo).
-- Como a cidade é montada:
--   1) avenidas fixas em x = ±75 e z = ±75 (as que têm ponte e túnel) + anel em ±1120;
--   2) o resto é repartido em quadras de tamanhos diferentes (Split), desviando de lagos, serra e praça do lobby;
--   3) cada quadra vira prédios colados na rua, becos na diagonal, parque... Um prédio só entra se couber inteiro sem encostar em outro.
-- Regras de ACESSO: todo prédio tem porta aberta no térreo (7 studs), escada com degraus até o telhado e saída na casinha do telhado;
-- toda passarela tem abertura na grade onde a escada chega.
-- Regras da DESTRUIÇÃO: ver docs/DESTRUICAO.md (tag Destructible, Andares, Est, Fragil). A pasta Predios tem a tag DestructibleRoot.
-- Espaço local de cada prédio: frente = -Z, y = 0 na calçada.
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local M = {}
local rng
local T = 1
local WALK = 0.5 -- altura da calçada

local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local function v3(x, y, z) return Vector3.new(x, y, z) end
local MAT = Enum.Material
local C = {
	asfalto = rgb(74, 76, 84), calcada = rgb(186, 184, 178), meio = rgb(150, 149, 146), faixa = rgb(236, 234, 226), amarelo = rgb(240, 190, 60),
	concreto = rgb(176, 174, 170), escuro = rgb(58, 60, 68), metal = rgb(120, 126, 134), branco = rgb(238, 234, 226), vidro = rgb(130, 190, 215),
	vidroQuente = rgb(255, 222, 150), madeira = rgb(120, 78, 52), madeiraClara = rgb(176, 124, 82), madeiraEscura = rgb(92, 62, 46), telha = rgb(62, 74, 92),
	vermelho = rgb(206, 62, 54), laranja = rgb(236, 138, 58), verde = rgb(92, 150, 104), azul = rgb(70, 116, 176), rosa = rgb(232, 142, 156),
	creme = rgb(236, 218, 184), terracota = rgb(190, 104, 78), petroleo = rgb(62, 116, 122), mostarda = rgb(218, 170, 76), lilas = rgb(156, 138, 186),
	grama = rgb(112, 168, 92), caminho = rgb(214, 196, 166), folha = rgb(78, 142, 72), folha2 = rgb(108, 172, 86), cerejeira = rgb(244, 170, 194),
}

local function pick(t) return t[rng:NextInteger(1, #t)] end
local function chance(p) return rng:NextNumber() < p end

local function part(parent, name, size, cf, color, mat, o)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if o then
		if o.Shape then p.Shape = o.Shape end
		if o.T then p.Transparency = o.T end
		if o.NoCollide then p.CanCollide = false end
		if o.NoShadow then p.CastShadow = false end
		if o.Est then p:SetAttribute("Est", true) end
		if o.Fragil then p:SetAttribute("Fragil", true) end
	end
	p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat or MAT.SmoothPlastic
	p.Parent = parent
	return p
end
local EST = { Est = true }
local GLASS = { T = 0.3, Fragil = true, NoShadow = true }
local CYL = Enum.PartType.Cylinder

local function model(parent, name, cf, tagged)
	local b = Instance.new("Model")
	b.Name = name
	b.WorldPivot = cf
	if tagged then CollectionService:AddTag(b, "Destructible") end
	b.Parent = parent
	return b
end

-- ESCADA: uma peça só (união) com degraus de verdade; o molde é feito uma vez e clonado
local stairs = {}
local function stairMold(n)
	if stairs[n] then return stairs[n] end
	local f = Instance.new("Folder")
	f.Parent = Workspace
	local list = {}
	for i = 1, n do
		local p = Instance.new("Part")
		p.Anchored, p.Size, p.CFrame, p.Material = true, v3(1.05, 1.3, 1), CFrame.new(i - 0.5, 5000 + i - 0.65, 0), MAT.Concrete
		p.Parent = f
		table.insert(list, p)
	end
	local u = table.remove(list, 1):UnionAsync(list, Enum.CollisionFidelity.PreciseConvexDecomposition)
	u.Anchored, u.UsePartColor, u.Name = true, true, "Escada"
	u:SetAttribute("Est", true)
	f:Destroy()
	stairs[n] = u
	return u
end
-- base: pé da escada (X sobe), run = comprimento, H = altura, w = largura
local function stair(b, base, run, H, w, color, mat)
	local n = H > 13 and 12 or 8
	local u = stairMold(n):Clone()
	local k = H / n
	u.Size = v3(run * (n + 0.05) / n, (n + 0.3) * k, w)
	u.CFrame = base * CFrame.new(run / 2, (n - 0.3) * k / 2, 0)
	u.Color, u.Material = color, mat or MAT.Concrete
	u.Parent = b
	return u
end

local function sign(b, size, cf, text, bg, fg, faces, vertical)
	local p = part(b, "Letreiro", size, cf, bg, MAT.SmoothPlastic, { Fragil = true })
	for _, f in faces or { Enum.NormalId.Front } do
		local g = Instance.new("SurfaceGui")
		g.Face, g.SizingMode, g.PixelsPerStud = f, Enum.SurfaceGuiSizingMode.PixelsPerStud, 20
		g.LightInfluence, g.Brightness, g.MaxDistance = 0, 1.4, 220
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency, t.Size, t.Position = 1, UDim2.fromScale(0.9, 0.86), UDim2.fromScale(0.05, 0.07)
		t.TextScaled, t.Font, t.TextColor3 = true, Enum.Font.GothamBlack, fg
		t.Text = vertical and table.concat(string.split(text, ""), "\n") or text
		t.Parent = g
		g.Parent = p
	end
	return p
end

-- PRÉDIO -----------------------------------------------------------------------------------------------------------------------
-- s: Name, Sign, W, D, H (altura de cada andar), Base, Base2, Accent, Trim, Mat, Ground = shop|lobby|open, Front/Back/Left/Right =
-- windows|curtain|balcony|open|blank, Tiled, Vertical = {texto, cor, corTexto}, Billboard, Tank, Antenna, Lanterns
local function acUnit(b, cf) part(b, "ArCond", v3(2.6, 2, 1.2), cf * CFrame.new(0, 0, -0.6), rgb(214, 214, 208)) end

-- parede dos andares de cima, de y0 (piso do 2º andar) a y1. w = CFrame no centro da base (X ao longo, -Z para fora)
local function upperWall(b, kind, w, L, ys, i0, s)
	local n = #ys - 1
	local function columns(name, xs, sx, sz, off, col, mat, o)
		-- colunas verticais inteiras (até 4 andares por peça)
		local i = i0
		while i <= n do
			local j = math.min(i + 4, n + 1)
			for _, x in xs do part(b, name, v3(sx, ys[j] - ys[i], sz), w * CFrame.new(x, (ys[i] + ys[j]) / 2, off), col, mat, o or EST) end
			i = j
		end
	end
	if kind == "blank" then
		columns("Parede", { 0 }, L, T, 0, s.Base, s.Mat)
		return
	end
	local bay = kind == "curtain" and 9 or kind == "balcony" and 11 or kind == "open" and 15 or s.Bay or 9
	local k = math.max(1, math.floor(L / bay + 0.3))
	local xs = {}
	local pw = kind == "curtain" and 1.2 or kind == "open" and 2 or 1.8
	for i = 0, k do table.insert(xs, math.clamp(-L / 2 + i * L / k, -L / 2 + pw / 2, L / 2 - pw / 2)) end
	columns(kind == "open" and "Coluna" or "Pilar", xs, pw, T + 0.3, -0.15, kind == "curtain" and s.Trim or s.Base, kind == "curtain" and MAT.Metal or s.Mat)
	if kind == "balcony" then columns("Divisoria", xs, 0.6, 4, -T / 2 - 2, s.Base2 or s.Base, s.Mat) end
	for i = i0, n do
		local y, h = ys[i], ys[i + 1] - ys[i]
		local sill, top = 2.6, 2
		if kind == "curtain" then sill, top = 1.3, 1.3 elseif kind == "balcony" then sill, top = 0, 2.6 elseif kind == "open" then sill, top = 3, 0 end
		if sill > 0 then part(b, "Peitoril", v3(L, sill, T), w * CFrame.new(0, y + sill / 2, 0), s.Base2 and kind ~= "curtain" and s.Base2 or s.Base, s.Mat, EST) end
		if top > 0 then part(b, "Verga", v3(L, top, T), w * CFrame.new(0, y + h - top / 2, 0), s.Base, s.Mat, EST) end
		if kind ~= "open" then
			local m = L > 26 and 2 or 1
			for q = 1, m do
				local lit = chance(0.28)
				part(b, "Vidro", v3(L / m - 0.1, h - sill - top, 0.3), w * CFrame.new(-L / 2 + (q - 0.5) * L / m, y + sill + (h - sill - top) / 2, 0.15), lit and C.vidroQuente or s.Glass or C.vidro, MAT.Glass, GLASS)
			end
		end
		if kind == "balcony" then
			part(b, "LajeSacada", v3(L, 0.8, 4.4), w * CFrame.new(0, y - 0.4, -T / 2 - 2.2), C.branco, MAT.Concrete, EST)
			part(b, "Guarda", v3(L, 3.2, 0.4), w * CFrame.new(0, y + 1.6, -T / 2 - 4.1), s.Rail or s.Accent, s.RailMat or MAT.SmoothPlastic, { Fragil = true, T = s.RailT })
			if chance(0.5) then acUnit(b, w * CFrame.new(xs[rng:NextInteger(1, k)] + 3, y + 1.2, -T / 2 - 0.1)) end
			if chance(0.4) then
				local x = xs[rng:NextInteger(1, k)] + 5
				for q = 0, 1 do part(b, "Roupa", v3(1.6, 2.6, 0.15), w * CFrame.new(x + q * 2, y + h - 4.4, -T / 2 - 2.8), pick({ C.branco, C.rosa, C.azul, C.mostarda, C.verde }), MAT.Fabric, { NoCollide = true, Fragil = true }) end
			end
		elseif kind == "windows" and s.AC and chance(s.AC) then
			acUnit(b, w * CFrame.new((xs[1] + xs[2]) / 2, y + 1.3, -T / 2))
		end
	end
end

local function groundFront(b, w, L, h, s)
	local door = 7
	local dx = s.Ground == "shop" and (chance(0.5) and -L / 4 or L / 4) or 0
	dx = math.clamp(dx, -L / 2 + door / 2 + 1.6, L / 2 - door / 2 - 1.6)
	local top = s.Ground == "open" and 1 or 4
	part(b, "Verga", v3(L, top, T), w * CFrame.new(0, h - top / 2, 0), s.Base, s.Mat, EST)
	for _, r in { { -L / 2, dx - door / 2 }, { dx + door / 2, L / 2 } } do
		local a, c = r[1], r[2]
		local len, mid = c - a, (a + c) / 2
		if len <= 4 then
			part(b, "Pilar", v3(len, h - top, T), w * CFrame.new(mid, (h - top) / 2, 0), s.Base, s.Mat, EST)
		else
			for _, x in { a + 0.8, c - 0.8 } do part(b, "Pilar", v3(1.6, h - top, T), w * CFrame.new(x, (h - top) / 2, 0), s.Base, s.Mat, EST) end
			if s.Ground == "shop" then
				part(b, "Mureta", v3(len - 3.2, 1.6, T), w * CFrame.new(mid, 0.8, 0), s.Accent, MAT.SmoothPlastic, EST)
				part(b, "Vitrine", v3(len - 3.2, h - top - 1.6, 0.3), w * CFrame.new(mid, 1.6 + (h - top - 1.6) / 2, 0.1), C.vidroQuente, MAT.Glass, { T = 0.45, Fragil = true, NoShadow = true })
			elseif s.Ground == "open" then
				part(b, "Mureta", v3(len - 3.2, 3, T), w * CFrame.new(mid, 1.5, 0), s.Accent, MAT.Concrete, EST)
			else
				part(b, "Parede", v3(len - 3.2, 3, T), w * CFrame.new(mid, 1.5, 0), s.Base2 or s.Base, s.Mat, EST)
				part(b, "Vidro", v3(len - 3.2, h - top - 3, 0.3), w * CFrame.new(mid, 3 + (h - top - 3) / 2, 0.1), chance(0.4) and C.vidroQuente or C.vidro, MAT.Glass, GLASS)
			end
		end
	end
	if s.Ground == "shop" then
		sign(b, v3(L - 1, 3.2, 0.6), w * CFrame.new(0, h - 1.9, -T / 2 - 0.4), s.Sign or s.Name, s.Accent, s.SignText or C.branco)
		local n = math.max(3, math.floor(L / 5))
		for i = 1, n do
			part(b, "Toldo", v3(L / n, 0.3, 4), w * CFrame.new(-L / 2 + (i - 0.5) * L / n, h - 4.4, -T / 2 - 1.9) * CFrame.Angles(math.rad(-16), 0, 0), i % 2 == 0 and C.branco or s.Accent, MAT.Fabric, { Fragil = true })
		end
	elseif s.Ground == "lobby" then
		part(b, "Marquise", v3(11, 0.6, 4), w * CFrame.new(dx, h - 3.6, -T / 2 - 2), s.Accent, MAT.Concrete, { Fragil = true })
	end
end

local function roofFlat(b, base, s, y, hole)
	local W, D = s.W, s.D
	for _, e in { { 0, -D / 2 + 0.5, W, 1 }, { 0, D / 2 - 0.5, W, 1 }, { -W / 2 + 0.5, 0, 1, D - 2 }, { W / 2 - 0.5, 0, 1, D - 2 } } do
		part(b, "Platibanda", v3(e[3], 2.6, e[4]), base * CFrame.new(e[1], y + 1.3, e[2]), s.Base, s.Mat, EST)
	end
	part(b, "Rufo", v3(W + 0.6, 0.5, 1.6), base * CFrame.new(0, y + 2.85, -D / 2 + 0.4), s.Trim)
	-- casinha da escada: a parede da frente termina 2 antes do patamar (hole.X1), que é a saída (5,4 de largura)
	local len, xr = hole.X1 - hole.X0, W / 2 - 1
	local col = s.Base2 or s.Base
	part(b, "Casinha", v3(len - 2, 8, 0.6), base * CFrame.new((hole.X0 + hole.X1) / 2 - 1, y + 4, hole.Z0 - 0.3), col, s.Mat, EST)
	part(b, "Casinha", v3(xr - hole.X0, 8, 0.6), base * CFrame.new((hole.X0 + xr) / 2, y + 4, hole.Z1 - 0.3), col, s.Mat, EST)
	part(b, "Casinha", v3(0.6, 8, hole.Z1 - hole.Z0 - 0.6), base * CFrame.new(xr - 0.3, y + 4, (hole.Z0 + hole.Z1) / 2 - 0.3), col, s.Mat, EST)
	part(b, "CasinhaTeto", v3(xr - hole.X0 + 1, 0.7, hole.Z1 - hole.Z0 + 1.4), base * CFrame.new((hole.X0 + xr) / 2, y + 8.35, (hole.Z0 + hole.Z1) / 2), s.Trim, MAT.Concrete, EST)
	local zf = hole.Z0 - 4 -- até onde vai a parte livre do telhado
	for _ = 1, rng:NextInteger(1, 2) do
		part(b, "Condensadora", v3(4, 3, 3), base * CFrame.new(rng:NextNumber(-W / 2 + 4, W / 2 - 4), y + 1.5, rng:NextNumber(math.min(-D / 2 + 7, zf - 1), zf - 0.5)), rgb(200, 202, 204), MAT.Metal)
	end
	if s.Tank then
		local x, z = -W / 2 + 6, D / 2 - 6
		part(b, "Plataforma", v3(5, 3.4, 5), base * CFrame.new(x, y + 1.7, z), C.metal, MAT.DiamondPlate, EST)
		part(b, "CaixaDagua", v3(6, 5.6, 5.6), base * CFrame.new(x, y + 6.4, z) * CFrame.Angles(0, 0, math.rad(90)), s.TankColor or C.creme, MAT.SmoothPlastic, { Shape = CYL })
	end
	if s.Billboard then
		for _, x in { -W / 3, W / 3 } do part(b, "SuporteOutdoor", v3(0.7, 12, 0.7), base * CFrame.new(x, y + 6, -D / 2 + 3), C.escuro, MAT.Metal, EST) end
		sign(b, v3(W * 0.86, 8.4, 0.7), base * CFrame.new(0, y + 8.6, -D / 2 + 2.3), s.Billboard, s.Accent, s.SignText or C.branco)
	end
	if s.Antenna then part(b, "Antena", v3(0.6, 18, 0.6), base * CFrame.new(-W / 4, y + 9, 0), C.vermelho, MAT.Metal, EST) end
end

local function roofTiled(b, base, s, y)
	local W, D = s.W + 3, s.D + 4
	local rise = s.Rise or 6
	local len, ang = math.sqrt((D / 2) ^ 2 + rise ^ 2), math.atan2(rise, D / 2)
	local col = s.RoofColor or C.telha
	for _, sgn in { -1, 1 } do
		part(b, "Telhado", v3(W, 0.9, len + 0.4), base * CFrame.new(0, y + rise / 2, sgn * D / 4) * CFrame.Angles(sgn * ang, 0, 0), col, MAT.Slate, EST)
	end
	part(b, "Cumeeira", v3(W + 0.6, 1, 1.4), base * CFrame.new(0, y + rise + 0.4, 0), col:Lerp(Color3.new(), 0.25), MAT.Slate, EST)
	for _, x in { -s.W / 2 + 0.5, s.W / 2 - 0.5 } do
		for k = 0, 1 do part(b, "Oitao", v3(1, rise / 2, s.D * (k == 0 and 0.72 or 0.3)), base * CFrame.new(x, y + (k + 0.5) * rise / 2 - 0.3, 0), s.Base, s.Mat, EST) end
	end
end

local SIMPLE -- objetos de rua (definidos abaixo)

local function building(parent, s, cf)
	local b = model(parent, s.Name, cf)
	local W, D, n = s.W, s.D, #s.H
	local ys = { 0 }
	for _, h in s.H do table.insert(ys, ys[#ys] + h) end
	local y1 = ys[n + 1]
	local run = math.min(16, W - 9)
	local hole = { X1 = W / 2 - 5, Z0 = D / 2 - 7, Z1 = D / 2 - 1 }
	hole.X0 = hole.X1 - run
	local faces = {
		{ s.Front, cf * CFrame.new(0, 0, -D / 2 + T / 2), W },
		{ s.Back or "windows", cf * CFrame.new(0, 0, D / 2 - T / 2) * CFrame.Angles(0, math.pi, 0), W },
		{ s.Left or "blank", cf * CFrame.new(W / 2 - T / 2, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), D - 2 * T },
		{ s.Right or "blank", cf * CFrame.new(-W / 2 + T / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), D - 2 * T },
	}
	groundFront(b, faces[1][2], W, s.H[1], s)
	for i, f in faces do
		if i > 1 then
			if s.Ground == "open" then upperWall(b, "open", f[2], f[3], { 0, s.H[1] }, 1, s)
			else part(b, "Parede", v3(f[3], s.H[1], T), f[2] * CFrame.new(0, s.H[1] / 2, 0), s.Base2 or s.Base, s.Mat, EST) end
		end
		if n > 1 then upperWall(b, f[1], f[2], f[3], ys, 2, s) end
	end
	for i, H in s.H do
		local ly = ys[i + 1] - 0.5
		local function slab(x0, x1, z0, z1) part(b, "Laje", v3(x1 - x0, 1, z1 - z0), cf * CFrame.new((x0 + x1) / 2, ly, (z0 + z1) / 2), C.concreto, MAT.Concrete, EST) end
		local xw, zw = W / 2 - 1, D / 2 - 1
		if i == n and s.Tiled then
			slab(-xw, xw, -zw, zw)
		else
			slab(-xw, xw, -zw, hole.Z0)
			slab(-xw, hole.X0, hole.Z0, zw)
			slab(hole.X1, xw, hole.Z0, zw)
			stair(b, cf * CFrame.new(hole.X0, ys[i], (hole.Z0 + hole.Z1) / 2), run, H, 5.4, s.Tiled and C.madeiraClara or C.metal, s.Tiled and MAT.Wood or MAT.Concrete)
		end
	end
	if W >= 34 and s.Front ~= "open" then
		local i = 1
		while i <= n do
			local j = math.min(i + 4, n + 1)
			part(b, "ColunaInterna", v3(2, ys[j] - ys[i], 2), cf * CFrame.new(-W / 6, (ys[i] + ys[j]) / 2, 0), C.concreto, MAT.Concrete, EST)
			i = j
		end
	end
	if s.Vertical and n > 1 then
		local h = math.min(y1 - ys[2] - 1, math.max(12, #s.Vertical[1] * 3.6))
		sign(b, v3(0.7, h, 3.6), cf * CFrame.new(-W / 2 + 1, ys[2] + h / 2 + 0.5, -D / 2 - 2.5), s.Vertical[1], s.Vertical[2], s.Vertical[3] or C.branco, { Enum.NormalId.Left, Enum.NormalId.Right }, true)
		part(b, "SuportePlaca", v3(0.3, 0.3, 3), cf * CFrame.new(-W / 2 + 1, ys[2] + h + 0.3, -D / 2 - 1.4), C.escuro, MAT.Metal)
	end
	if (s.Left or "blank") == "blank" and n > 1 then
		part(b, "Cano", v3(0.6, math.min(y1 - 1, 47), 0.6), cf * CFrame.new(W / 2 + 0.25, math.min(y1 - 1, 47) / 2, -D / 2 + 3), C.metal, MAT.Metal, { NoShadow = true })
		if chance(0.7) then acUnit(b, cf * CFrame.new(W / 2 - 0.05, ys[2] + 4, rng:NextNumber(-D / 4, D / 4)) * CFrame.Angles(0, -math.pi / 2, 0)) end
	end
	if s.Tiled then roofTiled(b, cf, s, y1) else roofFlat(b, cf, s, y1, hole) end
	if s.Lanterns then
		part(b, "BarraLanternas", v3(W - 2, 0.25, 0.25), cf * CFrame.new(0, s.H[1] - 5.2, -D / 2 - 4.6), C.madeira, MAT.Wood)
		for i = 0, s.Lanterns - 1 do
			part(b, "Lanterna", v3(1.5, 2, 1.5), cf * CFrame.new(-W / 2 + 2.5 + i * (W - 5) / math.max(s.Lanterns - 1, 1), s.H[1] - 6.3, -D / 2 - 4.6), C.vermelho, MAT.Neon, { Fragil = true, NoCollide = true })
		end
	end
	if s.Ground == "shop" and chance(0.6) then -- móveis que dá para pegar e arremessar
		local k = pick({ { "Mesa", "Cadeira", "Cadeira" }, { "Caixa", "Caixa" }, { "Balcao", "Caixa" } })
		for i, name in k do SIMPLE[name](M.Props, cf * CFrame.new(-W / 2 + 4 + (i - 1) * 3.6, 0, 1) * CFrame.Angles(0, i == 3 and math.pi or 0, 0)) end
	end
	local t = {}
	for i, y in ys do t[i] = tostring(y) end
	b:SetAttribute("Andares", table.concat(t, ","))
	CollectionService:AddTag(b, "Destructible")
	M.Count.Predios += 1
	return b
end

-- OBJETOS (nomes de Config/Props: dá para quebrar, pegar e arremessar) -----------------------------------------------------------
local function thing(parent, name, cf, list)
	local b = model(parent, name, cf)
	for _, p in list do part(b, p[1], p[2], cf * p[3], p[4], p[5], p[6]) end
	return b
end
local at = CFrame.new
SIMPLE = {
	Cadeira = function(r, cf) thing(r, "Cadeira", cf, { { "Assento", v3(2, 0.4, 2), at(0, 2, 0), C.madeiraClara, MAT.Wood }, { "Encosto", v3(2, 2.2, 0.3), at(0, 3.2, 0.85), C.madeiraClara, MAT.Wood }, { "Pes", v3(1.5, 1.8, 1.5), at(0, 0.9, 0), C.madeira, MAT.Wood } }) end,
	Mesa = function(r, cf) thing(r, "Mesa", cf, { { "Tampo", v3(4, 0.4, 4), at(0, 3.2, 0), C.madeiraClara, MAT.Wood }, { "Pe", v3(1, 3, 1), at(0, 1.5, 0), C.escuro, MAT.Metal }, { "BasePe", v3(2.4, 0.3, 2.4), at(0, 0.15, 0), C.escuro, MAT.Metal } }) end,
	Caixa = function(r, cf) thing(r, "Caixa", cf, { { "Corpo", v3(2.4, 2.2, 2.4), at(0, 1.1, 0), C.madeiraClara, MAT.WoodPlanks }, { "Tampa", v3(2.6, 0.3, 2.6), at(0, 2.3, 0), C.madeira, MAT.WoodPlanks } }) end,
	Balcao = function(r, cf) thing(r, "Balcao", cf, { { "Corpo", v3(6, 3.4, 2.4), at(0, 1.7, 0), C.madeira, MAT.Wood }, { "Tampo", v3(6.4, 0.4, 2.8), at(0, 3.6, 0), C.branco } }) end,
	Banco = function(r, cf) thing(r, "Banco", cf, { { "Assento", v3(6.4, 0.4, 2), at(0, 1.9, 0), C.madeiraClara, MAT.Wood }, { "Encosto", v3(6.4, 1.6, 0.3), at(0, 3.2, 0.95), C.madeiraClara, MAT.Wood }, { "Pe", v3(0.5, 1.8, 1.8), at(-2.6, 0.9, 0), C.escuro, MAT.Metal }, { "Pe", v3(0.5, 1.8, 1.8), at(2.6, 0.9, 0), C.escuro, MAT.Metal } }) end,
	Lixeira = function(r, cf) thing(r, "Lixeira", cf, { { "Corpo", v3(2, 3.2, 2), at(0, 1.6, 0), C.petroleo, MAT.Metal }, { "Tampa", v3(2.3, 0.5, 2.3), at(0, 3.4, 0), C.escuro, MAT.Metal } }) end,
	Hidrante = function(r, cf) thing(r, "Hidrante", cf, { { "Corpo", v3(1.2, 2.6, 1.2), at(0, 1.3, 0), C.vermelho, MAT.Metal }, { "Topo", v3(1.6, 0.5, 1.6), at(0, 2.8, 0), C.vermelho, MAT.Metal }, { "Bico", v3(2.2, 0.7, 0.7), at(0, 1.7, 0), C.branco, MAT.Metal } }) end,
	Vaso = function(r, cf) thing(r, "Vaso", cf, { { "Pote", v3(2.6, 2, 2.6), at(0, 1, 0), C.terracota, MAT.Concrete }, { "Folhas", v3(3.4, 2.6, 3.4), at(0, 3.2, 0), C.folha, MAT.Grass } }) end,
	Arbusto = function(r, cf) thing(r, "Arbusto", cf, { { "Folhas", v3(5, 2.8, 3.6), at(0, 1.4, 0), C.folha, MAT.Grass }, { "Topo", v3(3, 1.4, 2.4), at(0.3, 3.4, 0), C.folha2, MAT.Grass } }) end,
	Canteiro = function(r, cf) thing(r, "Canteiro", cf, { { "Borda", v3(10, 1.4, 4), at(0, 0.7, 0), C.concreto, MAT.Concrete }, { "Terra", v3(9, 1.2, 3), at(0, 1.6, 0), C.folha, MAT.Grass }, { "Flores", v3(7, 0.6, 1.8), at(0, 2.4, 0), C.rosa, MAT.Grass } }) end,
	ArvoreRedonda = function(r, cf)
		local k = rng:NextNumber(0.9, 1.2)
		local pink = chance(0.22)
		local a, b = pink and C.cerejeira or C.folha, pink and rgb(252, 200, 214) or C.folha2
		thing(r, "ArvoreRedonda", cf, { { "Tronco", v3(1.4, 6 * k, 1.4), at(0, 3 * k, 0), C.madeira, MAT.Wood }, { "Folhas", v3(8, 3.6, 8) * k, at(0, 7 * k, 0), a, MAT.Grass }, { "Folhas", v3(6, 3, 6) * k, at(0.4, 9.8 * k, -0.3), b, MAT.Grass }, { "Folhas", v3(3.2, 1.8, 3.2) * k, at(-0.3, 12 * k, 0.2), a, MAT.Grass } })
	end,
	Pinheiro = function(r, cf)
		thing(r, "Pinheiro", cf, { { "Tronco", v3(1.4, 4, 1.4), at(0, 2, 0), C.madeira, MAT.Wood }, { "Folhas", v3(8, 3.4, 8), at(0, 5, 0), rgb(58, 112, 72), MAT.Grass }, { "Folhas", v3(5.8, 3.2, 5.8), at(0, 8.2, 0), rgb(68, 126, 80), MAT.Grass }, { "Folhas", v3(3.2, 3.4, 3.2), at(0, 11.4, 0), rgb(58, 112, 72), MAT.Grass } })
	end,
}

local function car(parent, cf, color, van)
	local b = model(parent, "Carro", cf, true)
	local L, W = van and 13 or 14, 6.4
	for _, sz in { -1, 1 } do part(b, "Rodas", v3(W + 0.1, 2.4, 2.4), cf * at(0, 1.2, sz * L * 0.31), rgb(34, 34, 38), MAT.SmoothPlastic, { Shape = CYL, Est = true }) end
	part(b, "Chassi", v3(W, 2.2, L), cf * at(0, 2.1, 0), color, nil, EST)
	if van then
		part(b, "Cabine", v3(W - 0.2, 4, L - 1.6), cf * at(0, 5.2, 0.6), color, nil, EST)
		part(b, "Vidro", v3(W + 0.1, 1.9, 3.2), cf * at(0, 5.8, -L / 2 + 2.6), C.escuro, MAT.Glass, { Fragil = true })
	else
		part(b, "Cabine", v3(W - 1, 1.9, L * 0.5), cf * at(0, 4.15, 0.6), C.escuro, MAT.Glass, { T = 0.1, Est = true })
		part(b, "Teto", v3(W - 1.2, 0.4, L * 0.42), cf * at(0, 5.3, 0.6), color, nil, EST)
	end
	part(b, "Farol", v3(5.4, 0.6, 0.3), cf * at(0, 2.4, -L / 2 - 0.1), rgb(255, 244, 210), MAT.Neon, { Fragil = true })
	part(b, "Lanterna", v3(5.4, 0.6, 0.3), cf * at(0, 2.4, L / 2 + 0.1), C.vermelho, MAT.Neon, { Fragil = true })
	M.Count.Carros += 1
end

local function vending(parent, cf)
	local b = model(parent, "MaquinaBebidas", cf, true)
	part(b, "Corpo", v3(4, 7, 2.8), cf * at(0, 3.5, 0), pick({ C.vermelho, C.azul, C.branco, C.verde }), nil, EST)
	part(b, "Vitrine", v3(3.3, 3, 0.2), cf * at(0, 4.9, -1.45), rgb(224, 244, 255), MAT.Neon, { Fragil = true })
	part(b, "Saida", v3(2.6, 0.9, 0.2), cf * at(0, 1.3, -1.45), C.escuro)
end

-- poste com luz e fiação até o próximo (nextCf)
local function pole(parent, cf, nextCf)
	local b = model(parent, "PosteRede", cf)
	part(b, "Fuste", v3(1.1, 26, 1.1), cf * at(0, 13, 0), rgb(150, 148, 142), MAT.Concrete, EST)
	part(b, "Cruzeta", v3(6, 0.4, 0.4), cf * at(0, 24.5, 0), C.metal, MAT.Metal, EST)
	part(b, "BracoLuz", v3(0.3, 0.3, 5), cf * at(0, 17, -2.5), C.metal, MAT.Metal, EST)
	part(b, "Luz", v3(1.2, 0.4, 2.2), cf * at(0, 16.8, -5), rgb(255, 240, 200), MAT.Neon, { Fragil = true })
	if chance(0.4) then part(b, "Transformador", v3(3, 2, 2), cf * at(1.7, 19.5, 0) * CFrame.Angles(0, 0, math.rad(90)), rgb(168, 172, 172), MAT.Metal, { Shape = CYL }) end
	if nextCf then
		for _, x in { -2.6, 0.9, 2.6 } do
			local p0, p1 = (cf * at(x, 24.9, 0)).Position, (nextCf * at(x, 24.9, 0)).Position
			part(b, "Fio", v3(0.14, 0.14, (p1 - p0).Magnitude), CFrame.lookAt((p0 + p1) / 2, p1), rgb(32, 32, 36), nil, { NoCollide = true, NoShadow = true })
		end
	end
	b:SetAttribute("Andares", "0,26")
	CollectionService:AddTag(b, "Destructible")
end

-- PASSARELA: cf no centro da avenida; Z local atravessa, X local segue a avenida. A escada chega por uma ABERTURA na grade.
local function footbridge(parent, cf, text)
	local b = model(parent, "Passarela", cf)
	local H, HALF, SZ = 18, 25, 20.5 -- piso, meia largura, centro da escada
	part(b, "Tabuleiro", v3(8, 1.2, HALF * 2), cf * at(0, H - 0.6, 0), C.concreto, MAT.Concrete, EST)
	part(b, "Guarda", v3(0.4, 3.4, HALF * 2), cf * at(3.8, H + 1.7, 0), C.petroleo, MAT.Metal)
	part(b, "Guarda", v3(0.4, 3.4, (SZ - 3) * 2), cf * at(-3.8, H + 1.7, 0), C.petroleo, MAT.Metal)
	sign(b, v3(24, 3, 0.5), cf * at(-4.3, H + 1.7, 0) * CFrame.Angles(0, math.pi / 2, 0), text, C.verde, C.branco)
	for _, sz in { -1, 1 } do
		part(b, "Guarda", v3(8, 3.4, 0.4), cf * at(0, H + 1.7, sz * (HALF - 0.2)), C.petroleo, MAT.Metal)
		part(b, "Guarda", v3(0.4, 3.4, HALF - SZ - 3.2), cf * at(-3.8, H + 1.7, sz * (HALF + SZ + 3) / 2), C.petroleo, MAT.Metal)
		for _, sx in { -1, 1 } do part(b, "Pilar", v3(1.6, H - 1.2, 1.6), cf * at(sx * 3, (H - 1.2) / 2, sz * (HALF - 1)), C.concreto, MAT.Concrete, EST) end
		local run = 26
		local foot = cf * at(-4 - run, WALK, sz * SZ)
		stair(b, foot, run, H - WALK, 5.4, C.concreto)
		part(b, "PilarEscada", v3(1.4, H / 2 - 1.6, 3), cf * at(-4 - run / 2, H / 4 - 0.8, sz * SZ), C.concreto, MAT.Concrete, EST)
		local ang, len = math.atan2(H - WALK, run), math.sqrt(run ^ 2 + (H - WALK) ^ 2)
		for _, e in { -1, 1 } do part(b, "Corrimao", v3(len, 0.35, 0.35), foot * at(run / 2, (H - WALK) / 2 + 3.4, e * 2.6) * CFrame.Angles(0, 0, ang), C.petroleo, MAT.Metal, { NoCollide = true }) end
	end
	b:SetAttribute("Andares", "0,17")
	CollectionService:AddTag(b, "Destructible")
	M.Count.Passarelas += 1
end

-- ESTILOS -------------------------------------------------------------------------------------------------------------------------
local WALLCOL = { C.creme, C.branco, C.rosa, C.mostarda, C.petroleo, C.lilas, C.terracota, rgb(168, 196, 204), rgb(206, 196, 182), rgb(150, 166, 140), rgb(120, 134, 160) }
local ACC = { C.vermelho, C.verde, C.azul, C.laranja, C.petroleo, C.lilas, C.rosa, rgb(60, 72, 96) }
local SHOPS = { "RAMEN", "KARAOKE", "MERCADO", "FARMACIA", "CAFE", "LIVRARIA", "PADARIA", "GAMES", "MANGA", "SAPATOS", "FLORES", "OPTICA", "SORVETE", "PIZZA", "BURGER", "LAVANDERIA", "ACADEMIA", "BARBEIRO", "DISCOS", "RELOGIOS", "BRINQUEDOS", "SURF", "SKATE", "PET SHOP", "DOCERIA", "MODA", "TECH", "BAZAR", "HOTEL", "CINEMA" }
local VERT = { "GAMES", "KARAOKE", "HOTEL", "CAFE", "SPA", "BAR", "24H", "FOTO", "YOGA", "MANGA", "SALAO", "DARTS", "JUDO", "MUSICA", "BANHO", "CHA" }
local TRAD = { "RAMEN", "SUSHI", "YAKITORI", "CHA", "SAQUE", "DOCES", "BANHO", "UDON", "TEMPURA", "PAPEL", "FACAS", "SEDA" }
local function fl(first, h, n) local t = { first } for _ = 2, n do table.insert(t, h) end return t end
local function acc(base) local a repeat a = pick(ACC) until a ~= base return a end

local S = {}
function S.zak(n, w)
	local base = pick(WALLCOL)
	local a = acc(base)
	local name = pick(SHOPS)
	return { Name = "Comercio", Sign = name, W = w or rng:NextInteger(22, 34), D = rng:NextInteger(24, 32), H = fl(14, 12, n), Base = base, Accent = a, Trim = C.escuro, Mat = pick({ MAT.Concrete, MAT.SmoothPlastic, MAT.Brick }), Ground = "shop", Front = "windows", Bay = rng:NextInteger(8, 12),
		Vertical = n > 2 and { pick(VERT), acc(a) } or nil, Tank = chance(0.45), Billboard = chance(0.35) and name or nil, AC = 0.25, Back = "windows" }
end
function S.apt(n)
	local base = pick(WALLCOL)
	local glass = chance(0.35)
	return { Name = "Residencial", W = rng:NextInteger(30, 44), D = rng:NextInteger(26, 31), H = fl(13, 11, n), Base = base, Base2 = C.branco, Accent = acc(base), Trim = C.escuro, Mat = pick({ MAT.SmoothPlastic, MAT.Brick }), Ground = "lobby", Front = "balcony", Back = "windows", Bay = 11, Tank = chance(0.7), TankColor = pick({ C.creme, C.vermelho, C.azul }), AC = 0.3, Out = 5,
		Rail = glass and C.vidro or nil, RailMat = glass and MAT.Glass or nil, RailT = glass and 0.4 or nil }
end
function S.torre(n)
	local base = pick({ rgb(92, 104, 122), rgb(214, 208, 196), rgb(70, 78, 92), rgb(160, 170, 180) })
	return { Name = "Torre", Sign = pick({ "TORRE NORTE", "TORRE SOL", "BANCO", "TECH", "SEGUROS", "ESCRITORIOS", "GALERIA" }), W = rng:NextInteger(38, 50), D = rng:NextInteger(32, 38), H = fl(16, 12, n), Base = base, Accent = pick({ C.azul, C.laranja, rgb(60, 72, 96) }), Trim = pick({ rgb(206, 214, 222), C.laranja, C.branco }), Mat = MAT.Metal, Ground = "shop", Front = "curtain", Back = "curtain", Left = "curtain", Right = "curtain", Glass = pick({ rgb(110, 170, 205), rgb(140, 200, 210), rgb(120, 150, 190) }), Antenna = true }
end
function S.izk()
	local two = chance(0.75)
	return { Name = "CasaMadeira", Sign = pick(TRAD), W = rng:NextInteger(20, 27), D = rng:NextInteger(18, 23), H = two and { 12, 10 } or { 12 }, Base = pick({ C.madeira, C.madeiraClara, C.madeiraEscura }), Base2 = C.creme, Accent = pick({ C.vermelho, C.azul, C.verde, C.laranja, C.petroleo }), Trim = rgb(74, 48, 34), Mat = MAT.WoodPlanks, Ground = "shop", Front = "windows", Bay = 7, Tiled = true, Lanterns = chance(0.7) and 3 or nil, Rise = rng:NextInteger(5, 7), Out = 5.6 }
end
function S.casa()
	local base = pick({ C.creme, C.branco, rgb(206, 196, 182), rgb(168, 196, 204), rgb(220, 190, 170) })
	return { Name = "Casa", W = rng:NextInteger(22, 30), D = rng:NextInteger(20, 25), H = { 11, 10 }, Base = base, Base2 = pick({ C.madeiraClara, base, C.concreto }), Accent = C.madeira, Trim = C.madeira, Mat = MAT.SmoothPlastic, Ground = "lobby", Front = chance(0.35) and "balcony" or "windows", Rail = C.madeiraClara, Bay = 9, Tiled = true, Rise = rng:NextInteger(5, 8), RoofColor = pick({ C.telha, rgb(96, 62, 56), rgb(70, 92, 84), rgb(64, 66, 78) }), Out = 5 }
end
function S.garagem(n) return { Name = "Estacionamento", Sign = "P", W = rng:NextInteger(44, 58), D = 34, H = fl(13, 11, n), Base = C.concreto, Accent = pick({ C.mostarda, C.verde, C.azul }), Trim = C.escuro, Mat = MAT.Concrete, Ground = "open", Front = "open", Back = "open", Left = "open", Right = "open", Vertical = { "PARK", C.azul } } end
function S.galpao() return { Name = "Galpao", Sign = pick({ "OFICINA", "DEPOSITO", "PEIXARIA", "METALURGICA", "TRANSPORTES" }), W = rng:NextInteger(38, 54), D = rng:NextInteger(30, 38), H = { 16 }, Base = pick({ C.metal, rgb(150, 110, 92), C.petroleo, rgb(168, 176, 170) }), Accent = pick(ACC), Trim = C.escuro, Mat = MAT.CorrodedMetal, Ground = "shop", Front = "windows", Tiled = chance(0.6), Rise = 5, RoofColor = C.metal } end

local function district(x, z)
	local m = math.max(math.abs(x), math.abs(z))
	if m < 330 then return "centro" end
	if x < -92 and z > 92 and m < 860 then return "antigo" end
	if x > 640 and math.abs(z) < 800 then return "porto" end
	if m < 640 then return "comercio" end
	return "casas"
end
local function spec(d, small)
	local r = rng:NextNumber()
	if d == "centro" then
		if small then return S.zak(rng:NextInteger(3, 7), 22) end
		return r < 0.3 and S.torre(rng:NextInteger(6, 12)) or r < 0.8 and S.zak(rng:NextInteger(4, 8)) or r < 0.94 and S.apt(rng:NextInteger(5, 8)) or S.garagem(4)
	elseif d == "comercio" then
		if small then return S.zak(rng:NextInteger(2, 4), 22) end
		return r < 0.55 and S.zak(rng:NextInteger(2, 5)) or r < 0.88 and S.apt(rng:NextInteger(3, 6)) or r < 0.94 and S.garagem(3) or S.torre(rng:NextInteger(5, 7))
	elseif d == "antigo" then
		return (small or r < 0.86) and S.izk() or S.zak(rng:NextInteger(2, 3))
	elseif d == "porto" then
		if small then return S.izk() end
		return r < 0.5 and S.galpao() or r < 0.75 and S.zak(rng:NextInteger(2, 4)) or S.apt(rng:NextInteger(3, 4))
	end
	if small then return S.casa() end
	return r < 0.7 and S.casa() or r < 0.86 and S.apt(rng:NextInteger(3, 4)) or r < 0.95 and S.zak(2) or S.izk()
end

-- ENCAIXE (retângulos girados: nada encosta em nada) --------------------------------------------------------------------------------
type Obb = { X: number, Z: number, W: number, D: number, C: number, S: number }
local function obb(x, z, w, d, deg) local a = math.rad(deg) return { X = x, Z = z, W = w / 2, D = d / 2, C = math.cos(a), S = math.sin(a) } end
local function corners(o)
	local t = {}
	for _, c in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		local lx, lz = c[1] * o.W, c[2] * o.D
		table.insert(t, { o.X + lx * o.C + lz * o.S, o.Z - lx * o.S + lz * o.C })
	end
	return t
end
local function hits(a, b)
	local dx, dz = b.X - a.X, b.Z - a.Z
	if dx * dx + dz * dz > (a.W + a.D + b.W + b.D) ^ 2 then return false end
	for _, ax in { { a.C, -a.S }, { a.S, a.C }, { b.C, -b.S }, { b.S, b.C } } do
		local function rad(o) return o.W * math.abs(ax[1] * o.C - ax[2] * o.S) + o.D * math.abs(ax[1] * o.S + ax[2] * o.C) end
		if math.abs(dx * ax[1] + dz * ax[2]) >= rad(a) + rad(b) then return false end
	end
	return true
end

-- CIDADE --------------------------------------------------------------------------------------------------------------------------
local AV, HALF, RING, RH = 75, 17, 1120, 13 -- avenida, meia largura, anel, meia largura do anel
local IN, OUT, LIM = AV - HALF, AV + HALF, RING - RH -- 58, 92, 1107
local R0, R1 = 838, 962 -- faixa do rio (água de 860 a 940)
-- { x0, z0, x1, z1, tipo }: lugares onde não entra prédio
local KEEP = {
	{ -1030, -1030, -770, -770, "lago" }, { -1030, 770, -770, 1030, "lago" }, { 770, -1070, 1030, -830, "lago" }, { 760, 760, 1040, 1040, "lago" },
	{ -212, -1055, 212, -762, "serra" }, { -505, -358, -395, -242, "lagoinha" }, { 395, 395, 505, 505, "lagoinha" }, { 285, -58, 395, 58, "praca" },
}

function M.Build(seed)
	rng = Random.new(seed or 21)
	stairs = {}
	M.Count = { Predios = 0, Carros = 0, Passarelas = 0, Quadras = 0, Parques = 0 }
	local old = Workspace:FindFirstChild("CidadeNova")
	if old then old:Destroy() end
	local root = Instance.new("Model")
	root.Name = "CidadeNova"
	local function folder(name) local f = Instance.new("Folder") f.Name = name f.Parent = root return f end
	local chao, ruas, predios, objs = folder("Chao"), folder("Ruas"), folder("Predios"), folder("Objetos")
	CollectionService:AddTag(predios, "DestructibleRoot")
	M.Props = objs
	root.Parent = Workspace
	local rua = model(predios, "Rua", CFrame.new())

	-- r = { x0, z0, x1, z1 }
	local function plate(parent, name, x0, z0, x1, z1, top, thick, col, mat)
		-- em pedaços de até 1000 studs (limite de peça é 2048)
		local nx, nz = math.ceil((x1 - x0) / 1000), math.ceil((z1 - z0) / 1000)
		for i = 0, nx - 1 do for k = 0, nz - 1 do
			local a, c = (x1 - x0) / nx, (z1 - z0) / nz
			part(parent, name, v3(a, thick, c), CFrame.new(x0 + (i + 0.5) * a, top - thick / 2, z0 + (k + 0.5) * c), col, mat, { NoShadow = true })
		end end
	end
	local roads = {}
	local function road(x0, z0, x1, z1, top)
		local alongX = x1 - x0 > z1 - z0
		local w = math.min(x1 - x0, z1 - z0)
		top = top or 0.12
		if w <= 13 then plate(ruas, "Calcadao", x0, z0, x1, z1, 0.3, 0.6, rgb(168, 120, 96), MAT.Brick)
		else
			plate(ruas, "Asfalto", x0, z0, x1, z1, top, 0.4, C.asfalto, MAT.Asphalt)
			local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
			if alongX then plate(ruas, "LineCenter", x0 + 4, cz - 0.3, x1 - 4, cz + 0.3, top + 0.05, 0.1, w > 25 and C.amarelo or C.faixa)
			else plate(ruas, "LineCenter", cx - 0.3, z0 + 4, cx + 0.3, z1 - 4, top + 0.05, 0.1, w > 25 and C.amarelo or C.faixa) end
		end
		table.insert(roads, { x0, z0, x1, z1, W = w, X = alongX })
	end

	-- avenidas (param nas pontes que já existem: 850..950) e anel
	for _, s in { -1, 1 } do
		road(s * AV - HALF, -LIM, s * AV + HALF, 850, 0.14)
		road(s * AV - HALF, 950, s * AV + HALF, LIM, 0.14)
		for _, e in { { -LIM, -OUT }, { -IN, IN }, { OUT, 850 }, { 950, LIM } } do road(e[1], s * AV - HALF, e[2], s * AV + HALF) end
		road(-RING - RH, s * RING - RH, RING + RH, s * RING + RH)
		road(s * RING - RH, -LIM, s * RING + RH, LIM)
	end
	for _, sx in { -1, 1 } do for _, sz in { -1, 1 } do -- faixas de pedestre dos cruzamentos
		for _, e in { -1, 1 } do for i = 0, 5 do
			local o = -14 + i * 5.6
			plate(ruas, "Crosswalk", sx * AV + o - 1.3, sz * AV + e * 23 - 4, sx * AV + o + 1.3, sz * AV + e * 23 + 4, 0.22, 0.1, C.faixa)
			plate(ruas, "Crosswalk", sx * AV + e * 23 - 4, sz * AV + o - 1.3, sx * AV + e * 23 + 4, sz * AV + o + 1.3, 0.22, 0.1, C.faixa)
		end end
	end end

	-- QUADRAS: reparte cada região; ruas de larguras diferentes, cruzamentos em T
	local blocks = {}
	local function split(x0, z0, x1, z1)
		local w, d = x1 - x0, z1 - z0
		if w < 14 or d < 14 then return end
		for _, k in KEEP do
			if k[1] < x1 - 1 and k[3] > x0 + 1 and k[2] < z1 - 1 and k[4] > z0 + 1 then
				local sw = 18
				if k[1] - x0 > 60 then split(x0, z0, k[1] - sw, z1) road(k[1] - sw, z0, k[1], z1) split(k[1], z0, x1, z1) return end
				if x1 - k[3] > 60 then split(k[3] + sw, z0, x1, z1) road(k[3], z0, k[3] + sw, z1) split(x0, z0, k[3], z1) return end
				if k[2] - z0 > 60 then split(x0, z0, x1, k[2] - sw) road(x0, k[2] - sw, x1, k[2]) split(x0, k[2], x1, z1) return end
				if z1 - k[4] > 60 then split(x0, k[4] + sw, x1, z1) road(x0, k[4], x1, k[4] + sw) split(x0, z0, x1, k[4]) return end
				table.insert(blocks, { x0, z0, x1, z1, Kind = k[5], Keep = k })
				return
			end
		end
		local dist = district((x0 + x1) / 2, (z0 + z1) / 2)
		local max = dist == "centro" and 175 or dist == "antigo" and 185 or dist == "comercio" and 190 or 215
		if math.max(w, d) <= max * rng:NextNumber(0.85, 1.1) or math.max(w, d) < 150 then
			table.insert(blocks, { x0, z0, x1, z1, Kind = dist })
			return
		end
		local L = math.max(w, d)
		local sw = L > 420 and 24 or dist == "antigo" and chance(0.5) and 12 or 18
		local c = L * rng:NextNumber(0.37, 0.63)
		if w >= d then
			split(x0, z0, x0 + c - sw / 2, z1) road(x0 + c - sw / 2, z0, x0 + c + sw / 2, z1) split(x0 + c + sw / 2, z0, x1, z1)
		else
			split(x0, z0, x1, z0 + c - sw / 2) road(x0, z0 + c - sw / 2, x1, z0 + c + sw / 2) split(x0, z0 + c + sw / 2, x1, z1)
		end
	end
	local xs = { { -LIM, -OUT }, { -IN, IN }, { OUT, R0 }, { R1, LIM } }
	for _, a in xs do for _, b in xs do split(a[1], b[1], a[2], b[2]) end end

	-- margens do rio: calçadão dos dois lados, árvores e pontes de pedestre
	local function bank(x0, z0, x1, z1) plate(ruas, "Calcadao", x0, z0, x1, z1, 0.3, 0.6, C.caminho, MAT.Pavement) end
	for _, e in { { -830, -OUT }, { -IN, IN }, { OUT, 760 } } do
		bank(R0, e[1], R0 + 18, e[2]) bank(R1 - 18, e[1], R1, e[2])
		for z = e[1] + 20, e[2] - 12, 44 do for _, x in { R0 + 4, R1 - 4 } do SIMPLE[chance(0.75) and "ArvoreRedonda" or "Banco"](objs, CFrame.new(x, 0.3, z) * CFrame.Angles(0, math.pi / 2, 0)) end end
	end
	for _, e in { { -770, -OUT }, { -IN, IN }, { OUT, 760 } } do
		bank(e[1], R0, e[2], R0 + 18) bank(e[1], R1 - 18, e[2], R1)
		for x = e[1] + 20, e[2] - 12, 44 do for _, z in { R0 + 4, R1 - 4 } do SIMPLE[chance(0.75) and "ArvoreRedonda" or "Banco"](objs, CFrame.new(x, 0.3, z)) end end
	end
	local function riverBridge(cf)
		local b = model(predios, "PontePedestre", cf)
		part(b, "Tabuleiro", v3(94, 1.2, 9), cf * at(0, 0.5, 0), C.madeiraClara, MAT.WoodPlanks)
		for _, s in { -1, 1 } do
			part(b, "Guarda", v3(94, 0.4, 0.4), cf * at(0, 4.2, s * 4.2), C.vermelho, MAT.Wood)
			for x = -46, 46, 23 do part(b, "Mourao", v3(0.8, 4.4, 0.8), cf * at(x, 2.9, s * 4.2), C.vermelho, MAT.Wood) end
			for _, x in { -22, 22 } do part(b, "Pilar", v3(2, 7, 2), cf * at(x, -3.6, s * 3), C.concreto, MAT.Concrete) end
		end
	end
	for _, p in { -640, -420, -230, 0, 240, 430, 630 } do
		riverBridge(CFrame.new(900, 0, p))
		riverBridge(CFrame.new(p, 0, 900) * CFrame.Angles(0, math.pi / 2, 0))
	end

	-- PASSARELAS: onde os dois lados da avenida têm calçada livre de rua por ~45 studs
	local reserved = {}
	local function covered(x0, z0, x1, z1)
		for _, b in blocks do if not b.Keep and b[1] <= x0 and b[2] <= z0 and b[3] >= x1 and b[4] >= z1 then return true end end
		return false
	end
	for _, s in { -1, 1 } do
		for _, vertical in { true, false } do
			local last = -1e9
			for p = -720, 700, 8 do
				if p - last > 300 and math.abs(math.abs(p) - 75) > 60 then
					local a, c = s * AV - 26, s * AV + 26
					-- X local segue a avenida; a escada ocupa de -31 a 4
					local ok
					if vertical then ok = covered(a, p - 6, a + 8, p + 33) and covered(c - 8, p - 6, c, p + 33)
					else ok = covered(p - 33, a, p + 6, a + 8) and covered(p - 33, c - 8, p + 6, c) end
					if ok then
						last = p
						local cf = vertical and CFrame.new(s * AV, 0, p) * CFrame.Angles(0, math.pi / 2, 0) or CFrame.new(p, 0, s * AV)
						footbridge(rua, cf, pick({ "CENTRO", "ESTACAO", "PORTO", "MERCADO", "PARQUE" }))
						if vertical then table.insert(reserved, obb(s * AV, p + 14, 54, 44, 0)) else table.insert(reserved, obb(p - 14, s * AV, 44, 54, 0)) end
					end
				end
			end
		end
	end
	local function free(o)
		for _, r in reserved do if hits(o, r) then return false end end
		return true
	end
	local function drop(name, x, z, deg, y)
		if not free(obb(x, z, 5, 5, 0)) then return end
		SIMPLE[name](objs, CFrame.new(x, y or WALK, z) * CFrame.Angles(0, math.rad(deg or 0), 0))
	end

	local function trees(x0, z0, x1, z1, n, avoid, y)
		local used = {}
		for _ = 1, n * 4 do
			if #used >= n or x1 - x0 < 12 or z1 - z0 < 12 then break end
			local x, z = rng:NextNumber(x0 + 5, x1 - 5), rng:NextNumber(z0 + 5, z1 - 5)
			local o = obb(x, z, 11, 11, 0)
			local ok = free(o)
			for _, u in used do if hits(o, u) then ok = false break end end
			for _, u in avoid or {} do if ok and hits(o, u) then ok = false end end
			if ok then
				table.insert(used, o)
				SIMPLE[chance(0.3) and "Pinheiro" or "ArvoreRedonda"](objs, CFrame.new(x, y or 0, z))
			end
		end
	end

	local function gazebo(parent, cf)
		local g = model(parent, "Coreto", cf)
		part(g, "Base", v3(14, 1, 14), cf * at(0, 0.5, 0), C.concreto, MAT.Concrete, EST)
		for _, a in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do part(g, "Coluna", v3(1, 9, 1), cf * at(a[1] * 6, 5.5, a[2] * 6), C.vermelho, MAT.Wood, EST) end
		for k = 0, 2 do part(g, "Teto", v3(17 - k * 5, 1, 17 - k * 5), cf * at(0, 10.5 + k, 0), k % 2 == 0 and C.telha or rgb(48, 58, 74), MAT.Slate, EST) end
		g:SetAttribute("Andares", "1,10")
		CollectionService:AddTag(g, "Destructible")
	end
	local function torii(parent, cf)
		local g = model(parent, "Torii", cf)
		for _, x in { -6, 6 } do part(g, "Coluna", v3(1.6, 15, 1.6), cf * at(x, 7.5, 0), C.vermelho, MAT.Wood, EST) end
		part(g, "Viga", v3(16, 1.2, 1.4), cf * at(0, 11.6, 0), C.vermelho, MAT.Wood, EST)
		part(g, "Topo", v3(19, 1.6, 2.2), cf * at(0, 15.6, 0), C.escuro, MAT.Wood, EST)
		g:SetAttribute("Andares", "0,15")
		CollectionService:AddTag(g, "Destructible")
	end

	local function park(bm, b, shrine)
		local x0, z0, x1, z1 = b[1], b[2], b[3], b[4]
		local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
		plate(chao, "Sidewalk", x0, z0, x1, z1, WALK, 1, C.calcada, MAT.Pavement)
		for _, q in { { x0 + 7, z0 + 7, cx - 4, cz - 4 }, { cx + 4, z0 + 7, x1 - 7, cz - 4 }, { x0 + 7, cz + 4, cx - 4, z1 - 7 }, { cx + 4, cz + 4, x1 - 7, z1 - 7 } } do
			if q[3] - q[1] > 6 and q[4] - q[2] > 6 then plate(chao, "Grass", q[1], q[2], q[3], q[4], WALK + 0.15, 0.6, C.grama, MAT.Grass) end
		end
		local avoid = { obb(cx, cz, 30, 30, 0), obb(cx, cz, 10, z1 - z0, 0), obb(cx, cz, x1 - x0, 10, 0) }
		if shrine then
			local s = S.izk()
			s.Name, s.Sign, s.Base, s.Accent, s.W, s.D, s.H, s.Rise = "Santuario", "SANTUARIO", C.vermelho, C.vermelho, 30, 22, { 13 }, 8
			building(bm, s, CFrame.new(cx, WALK, cz + 4))
			torii(bm, CFrame.new(cx, WALK, z0 + 10)) torii(bm, CFrame.new(cx, WALK, z0 + 26))
			table.insert(avoid, obb(cx, cz + 4, 42, 40, 0)) table.insert(avoid, obb(cx, z0 + 18, 24, 40, 0))
		else gazebo(bm, CFrame.new(cx, WALK, cz)) end
		trees(x0 + 8, z0 + 8, x1 - 8, z1 - 8, math.clamp(math.floor((x1 - x0) * (z1 - z0) / 1500), 4, 16), avoid, WALK)
		for _, p in { { cx - 7, cz - 24, 90 }, { cx + 7, cz + 26, -90 }, { cx - 24, cz + 7, 180 }, { cx + 24, cz - 7, 0 } } do if not shrine and x1 - x0 > 70 and z1 - z0 > 70 then drop("Banco", p[1], p[2], p[3], WALK + 0.1) end end
		M.Count.Parques += 1
	end

	local function fill(bm, b)
		local kind = b.Kind
		local x0, z0, x1, z1 = b[1], b[2], b[3], b[4]
		local w, d = x1 - x0, z1 - z0
		plate(chao, "Sidewalk", x0, z0, x1, z1, WALK, 1, C.calcada, MAT.Pavement)
		-- calçada mais larga nas avenidas (cabe a escada das passarelas)
		local function m(v) local a = math.abs(v) return (a == IN or a == OUT) and 10 or 5.5 end
		local ix0, iz0, ix1, iz1 = x0 + m(x0), z0 + m(z0), x1 - m(x1), z1 - m(z1)
		local placed = {}
		local function try(s, x, z, deg)
			local o = obb(x, z, s.W + 1.4, s.D + 1.4, deg)
			for _, c in corners(o) do if c[1] < ix0 - 0.8 or c[1] > ix1 + 0.8 or c[2] < iz0 - 0.8 or c[2] > iz1 + 0.8 then return false end end
			for _, p in placed do if hits(o, p) then return false end end
			if not free(o) then return false end
			table.insert(placed, o)
			building(bm, s, CFrame.new(x, WALK, z) * CFrame.Angles(0, math.rad(deg), 0))
			return true
		end
		-- beco na diagonal, com casas dos dois lados
		if math.min(w, d) > 105 and chance(kind == "antigo" and 0.8 or kind == "comercio" and 0.3 or kind == "centro" and 0.2 or 0.12) then
			local ang = rng:NextNumber(16, 32) * (chance(0.5) and 1 or -1) + (d > w and 0 or 90)
			local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
			local ax = CFrame.new(cx, 0, cz) * CFrame.Angles(0, math.rad(ang), 0)
			local dir = ax.LookVector
			local function reach(sg) local t = 0 while true do local q = ax.Position + dir * (t + 2) * sg if q.X < x0 + 5 or q.X > x1 - 5 or q.Z < z0 + 5 or q.Z > z1 - 5 then return t end t += 2 end end
			local ta, tb = reach(1), reach(-1)
			part(chao, "Beco", v3(11, 0.3, ta + tb), ax * at(0, WALK - 0.02, -(ta - tb) / 2), rgb(168, 120, 96), MAT.Brick, { NoShadow = true })
			table.insert(placed, obb(cx + dir.X * (ta - tb) / 2, cz + dir.Z * (ta - tb) / 2, 11.5, ta + tb + 8, ang))
			for _, side in { -1, 1 } do
				local t = -tb + 12
				while t < ta - 8 do
					local s = kind == "casas" and S.casa() or S.izk()
					local c = ax * at(side * (6.6 + (s.Out or 0) * 0.55 + s.D / 2), 0, -(t + s.W / 2))
					if try(s, c.X, c.Z, ang + side * 90) then t += s.W + rng:NextNumber(2, 4) else t += 7 end
				end
			end
		end
		-- as quatro frentes de rua: 0 = norte (-Z), 180 = sul, 90 = oeste (-X), -90 = leste
		local order = w >= d and { 0, 180, 90, -90 } or { 90, -90, 0, 180 }
		for _, deg in order do
			local alongX = deg == 0 or deg == 180
			local a, e = alongX and ix0 or iz0, alongX and ix1 or iz1
			local t = a + rng:NextNumber(0, 3)
			local fails = 0
			while t < e - 18 do
				local s = spec(kind, fails > 0)
				local back = (s.Out or 0) + (kind == "casas" and rng:NextNumber(1, 6) or chance(0.35) and rng:NextNumber(1, 5) or 0)
				local x, z
				local off = back + s.D / 2 + 0.7
				if deg == 0 then x, z = t + s.W / 2, iz0 + off elseif deg == 180 then x, z = t + s.W / 2, iz1 - off
				elseif deg == 90 then x, z = ix0 + off, t + s.W / 2 else x, z = ix1 - off, t + s.W / 2 end
				local turn = (kind == "antigo" or kind == "casas") and rng:NextNumber(-4, 4) or 0
				if try(s, x, z, deg + turn) then
					fails = 0
					t += s.W + (kind == "casas" and rng:NextNumber(5, 12) or chance(0.3) and rng:NextNumber(5, 9) or rng:NextNumber(1.6, 3))
				else
					fails += 1
					if fails % 2 == 0 then t += 7 end
				end
			end
		end
		-- miolo da quadra: jardim ou pátio com objetos
		local n = 0
		for _ = 1, 24 do
			if n >= (kind == "casas" and 8 or 5) then break end
			local x, z = rng:NextNumber(ix0 + 5, ix1 - 5), rng:NextNumber(iz0 + 5, iz1 - 5)
			local o = obb(x, z, 11, 11, 0)
			local ok = free(o)
			for _, p in placed do if hits(o, p) then ok = false break end end
			if ok then
				n += 1
				table.insert(placed, o)
				drop(pick({ "ArvoreRedonda", "ArvoreRedonda", "Canteiro", "Caixa", "Mesa", "Arbusto", "Pinheiro" }), x, z, pick({ 0, 90, 30 }))
			end
		end
		-- calçada: postes com fios no lado norte e sul, árvores e mobiliário nos outros
		local wires = kind ~= "centro"
		for _, sd in { { z0 + 1.6, 0 }, { z1 - 1.6, 180 } } do
			local prev
			local cnt = math.max(2, math.floor(w / 46) + 1)
			for i = 0, cnt - 1 do
				local cf = CFrame.new(x0 + 5 + i * (w - 10) / (cnt - 1), WALK, sd[1]) * CFrame.Angles(0, math.rad(sd[2]), 0)
				if not free(obb(cf.X, cf.Z, 7, 7, 0)) then cf = nil end
				if prev then pole(bm, prev, wires and sd[2] == 0 and cf or nil) end
				prev = cf
			end
			if prev then pole(bm, prev) end
			for x = x0 + 24, x1 - 16, 38 do if chance(0.75) then drop(pick({ "ArvoreRedonda", "Lixeira", "Banco", "Hidrante", "Vaso", "Arbusto" }), x + rng:NextNumber(-3, 3), sd[1] + (sd[2] == 0 and 0.8 or -0.8), sd[2]) end end
		end
		for _, sd in { { x0 + 2.4, 90 }, { x1 - 2.4, -90 } } do
			for z = z0 + 18, z1 - 14, 34 do
				if chance(0.75) then drop(pick({ "ArvoreRedonda", "ArvoreRedonda", "Lixeira", "Banco", "Vaso", "Hidrante" }), sd[1], z + rng:NextNumber(-3, 3), sd[2]) end
			end
			if chance(0.5) and free(obb(sd[1], z0 + 9, 5, 5, 0)) then vending(bm, CFrame.new(sd[1], WALK, z0 + 9) * CFrame.Angles(0, math.rad(sd[2]), 0)) end
		end
	end

	for i, b in blocks do
		local x0, z0, x1, z1 = b[1], b[2], b[3], b[4]
		local w, d = x1 - x0, z1 - z0
		local bm = model(predios, "Quadra_" .. i, CFrame.new((x0 + x1) / 2, 0, (z0 + z1) / 2))
		M.Count.Quadras += 1
		local k = b.Keep
		if b.Kind == "praca" then -- praça do lobby: miolo livre
			plate(chao, "Sidewalk", x0, z0, x1, z1, WALK, 1, C.caminho, MAT.Pavement)
			torii(bm, CFrame.new(x0 + 8, WALK, 0) * CFrame.Angles(0, math.pi / 2, 0)) torii(bm, CFrame.new(x1 - 8, WALK, 0) * CFrame.Angles(0, math.pi / 2, 0))
			for x = x0 + 16, x1 - 12, 20 do for _, z in { z0 + 14, z1 - 14 } do drop((x // 20) % 2 == 0 and "ArvoreRedonda" or "Banco", x, z, z < 0 and 180 or 0) end end
		elseif k then
			local avoid = { obb((k[1] + k[3]) / 2, (k[2] + k[4]) / 2, k[3] - k[1], k[4] - k[2], 0) }
			if b.Kind == "lago" then avoid[1] = obb((k[1] + k[3]) / 2, (k[2] + k[4]) / 2, 250, 250, 0) elseif b.Kind == "lagoinha" then avoid[1] = obb((k[1] + k[3]) / 2, (k[2] + k[4]) / 2, 104, 104, 0) end
			trees(x0, z0, x1, z1, 10, avoid, 0)
		elseif math.min(w, d) < 44 then
			plate(chao, "Grass", x0, z0, x1, z1, 0.3, 0.8, C.grama, MAT.Grass)
			trees(x0, z0, x1, z1, math.floor(math.max(w, d) / 18), nil, 0.3)
		elseif chance(b.Kind == "centro" and 0.05 or b.Kind == "casas" and 0.16 or 0.1) then park(bm, b, b.Kind == "antigo" or chance(0.25))
		else fill(bm, b) end
		if i % 3 == 0 then task.wait() end
	end

	-- carros estacionados junto ao meio-fio
	for _, r in roads do
		if r.W >= 17 then
			local a, e = r.X and r[1] or r[2], r.X and r[3] or r[4]
			for t = a + 22, e - 22, 58 do
				if chance(0.42) then
					local s = chance(0.5) and 1 or -1
					local c = (r.X and (r[2] + r[4]) or (r[1] + r[3])) / 2 + s * (r.W / 2 - 4.2)
					local p = t + rng:NextNumber(0, 18)
					local x, z = r.X and p or c, r.X and c or p
					local dx, dz = math.abs(math.abs(x) - AV), math.abs(math.abs(z) - AV)
					local tunnel = math.abs(x) < 215 and z < -740 and z > -1070
					if not (dx < 34 and dz < 34) and not tunnel then car(rua, CFrame.new(x, 0.12, z) * CFrame.Angles(0, (r.X and math.pi / 2 or 0) + (s > 0 and math.pi or 0), 0), pick({ C.vermelho, C.branco, C.mostarda, C.azul, C.petroleo, C.escuro, C.rosa }), chance(0.25)) end
				end
			end
		end
	end

	-- mata entre o anel e as montanhas
	for _, s in { -1, 1 } do
		trees(-1220, s > 0 and 1138 or -1220, 1220, s > 0 and 1220 or -1138, 110, nil, 0)
		trees(s > 0 and 1138 or -1220, -1130, s > 0 and 1220 or -1138, 1130, 100, nil, 0)
	end
	for _, u in stairs do u:Destroy() end
	return root, M.Count
end

return M
