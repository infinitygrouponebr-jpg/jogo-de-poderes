-- Gerador do quarteirão de teste (rodar no Edit): require(game.ServerStorage.GerarQuarteirao:Clone()).Build()
-- Apaga e refaz Workspace.QuarteiraoTeste. Estilo: bairro urbano japonês de anime. Regras para a destruição funcionar:
--   * cada prédio é um Model com a tag "Destructible", pivô no chão e atributo "Andares" (alturas locais dos pisos + topo);
--   * paredes, colunas e lajes são Parts retangulares com "Est" = true; vidro e letreiro têm "Fragil" = true;
--   * chão, rua e calçada ficam na pasta "Chao" com a tag "NoDestroy".
-- Espaço local de cada prédio: frente = -Z, y = 0 na calçada.
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local M = {}
local ORIGIN = CFrame.new(3400, 0, 0)
local rng
local T = 1 -- espessura da parede

local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local MAT = Enum.Material
local C = {
	asfalto = rgb(74, 76, 84), calcada = rgb(186, 184, 178), meio = rgb(150, 149, 146), faixa = rgb(236, 234, 226), amarelo = rgb(240, 190, 60),
	concreto = rgb(176, 174, 170), escuro = rgb(58, 60, 68), metal = rgb(120, 126, 134), branco = rgb(238, 234, 226), vidro = rgb(130, 190, 215),
	vidroQuente = rgb(255, 222, 150), madeira = rgb(120, 78, 52), madeiraClara = rgb(176, 124, 82), telha = rgb(62, 74, 92), vermelho = rgb(206, 62, 54),
	laranja = rgb(236, 138, 58), verde = rgb(92, 150, 104), azul = rgb(70, 116, 176), rosa = rgb(232, 142, 156), creme = rgb(236, 218, 184),
	terracota = rgb(190, 104, 78), petroleo = rgb(62, 116, 122), mostarda = rgb(218, 170, 76), lilas = rgb(156, 138, 186),
}

local function part(parent, name, size, cf, color, mat, o)
	o = o or {}
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	if o.Shape then p.Shape = o.Shape end
	p.Size, p.CFrame, p.Color, p.Material = size, cf, color, mat or MAT.SmoothPlastic
	if o.T then p.Transparency = o.T end
	if o.NoCollide then p.CanCollide = false end
	if o.NoShadow then p.CastShadow = false end
	if o.Est then p:SetAttribute("Est", true) end
	if o.Fragil then p:SetAttribute("Fragil", true) end
	p.Parent = parent
	return p
end

local EST = { Est = true }
local function v3(x, y, z) return Vector3.new(x, y, z) end

local function label(p, faces, text, fg, vertical)
	for _, f in faces do
		local g = Instance.new("SurfaceGui")
		g.Face = f
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 24
		g.LightInfluence = 0
		g.Brightness = 1.4
		g.MaxDistance = 260
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(0.9, 0.86)
		t.Position = UDim2.fromScale(0.05, 0.07)
		t.TextScaled = true
		t.Font = Enum.Font.GothamBlack
		t.TextColor3 = fg
		t.Text = vertical and table.concat(string.split(text, ""), "\n") or text
		t.Parent = g
		g.Parent = p
	end
end

local function sign(b, size, cf, text, bg, fg, faces, vertical)
	local p = part(b, "Letreiro", size, cf, bg, MAT.SmoothPlastic, { Fragil = true })
	label(p, faces or { Enum.NormalId.Front }, text, fg, vertical)
	return p
end

-- PAREDES ----------------------------------------------------------------------------------------------------------------------
-- w = CFrame no centro da base da parede (X ao longo, -Z para fora); L comprimento; h altura
local function wallBlank(b, w, L, h, col, mat)
	part(b, "Parede", v3(L, h, T), w * CFrame.new(0, h / 2, 0), col, mat, EST)
end

local function acUnit(b, cf)
	part(b, "ArCond", v3(2.6, 2, 1.2), cf * CFrame.new(0, 0, -0.6), rgb(214, 214, 208), MAT.SmoothPlastic)
	part(b, "ArGrade", v3(1.5, 1.5, 0.12), cf * CFrame.new(-0.3, 0, -1.25), rgb(70, 74, 80), MAT.Metal, { NoShadow = true })
end

-- janelas: peitoril e verga inteiros, pilares entre os vãos, vidro com moldura
local function wallWindows(b, w, L, h, s, o)
	local sill, win = o.Sill or 3, o.Win or 5.5
	local top = h - sill - win
	local n = math.max(1, math.floor(L / (o.Bay or 8)))
	local pier = o.Pier or 1.8
	local gap = (L - pier * (n + 1)) / n
	part(b, "Peitoril", v3(L, sill, T), w * CFrame.new(0, sill / 2, 0), s.Base2 or s.Base, s.Mat, EST)
	part(b, "Verga", v3(L, top, T), w * CFrame.new(0, sill + win + top / 2, 0), s.Base, s.Mat, EST)
	for i = 0, n do
		part(b, "Pilar", v3(pier, win, T), w * CFrame.new(-L / 2 + pier / 2 + i * (gap + pier), sill + win / 2, 0), s.Base, s.Mat, EST)
	end
	for i = 1, n do
		local x = -L / 2 + pier + gap / 2 + (i - 1) * (gap + pier)
		local lit = rng:NextNumber() < 0.28
		part(b, "Vidro", v3(gap, win, 0.3), w * CFrame.new(x, sill + win / 2, 0.15), lit and C.vidroQuente or C.vidro, MAT.Glass, { T = lit and 0.15 or 0.35, Fragil = true, NoShadow = true })
		part(b, "Moldura", v3(0.35, win, 0.5), w * CFrame.new(x, sill + win / 2, -0.05), s.Trim, MAT.Metal, { NoShadow = true })
	end
	if o.Ledge then part(b, "Friso", v3(L + 0.6, 0.5, 0.7), w * CFrame.new(0, sill, -T / 2 - 0.3), s.Trim, MAT.SmoothPlastic) end
	if o.AC then
		for i = 1, n do
			if rng:NextNumber() < o.AC then acUnit(b, w * CFrame.new(-L / 2 + pier + gap / 2 + (i - 1) * (gap + pier), 1.6, -T / 2)) end
		end
	end
end

-- vidro do chão ao teto com montantes verticais (escritório)
local function wallCurtain(b, w, L, h, s)
	local n = math.max(2, math.floor(L / 6))
	local step = L / n
	part(b, "Rodape", v3(L, 1.4, T), w * CFrame.new(0, 0.7, 0), s.Base, s.Mat, EST)
	part(b, "Verga", v3(L, 1.6, T), w * CFrame.new(0, h - 0.8, 0), s.Base, s.Mat, EST)
	for i = 0, n do
		local x = math.clamp(-L / 2 + i * step, -L / 2 + 0.6, L / 2 - 0.6)
		part(b, "Montante", v3(1.2, h - 3, T), w * CFrame.new(x, 1.4 + (h - 3) / 2, 0), s.Base, s.Mat, EST)
		if i % 2 == 0 then part(b, "Aleta", v3(0.4, h + 1, 1.3), w * CFrame.new(x, h / 2 + 0.5, -T / 2 - 0.6), s.Trim, MAT.Metal) end
	end
	for i = 1, n do
		part(b, "Vidro", v3(step - 1.2, h - 3, 0.3), w * CFrame.new(-L / 2 + (i - 0.5) * step, 1.4 + (h - 3) / 2, 0.1), rng:NextNumber() < 0.18 and C.vidroQuente or s.Glass or C.vidro, MAT.Glass, { T = 0.25, Fragil = true, NoShadow = true })
	end
end

-- sacadas de apartamento
local function wallBalcony(b, w, L, h, s)
	local n = math.max(1, math.floor(L / 11))
	local u = L / n
	part(b, "Verga", v3(L, 2.6, T), w * CFrame.new(0, h - 1.3, 0), s.Base, s.Mat, EST)
	for i = 0, n do
		local x = math.clamp(-L / 2 + i * u, -L / 2 + 1, L / 2 - 1)
		part(b, "Pilar", v3(2, h - 2.6, T), w * CFrame.new(x, (h - 2.6) / 2, 0), s.Base, s.Mat, EST)
		part(b, "Divisoria", v3(0.6, h - 1, 4), w * CFrame.new(x, (h - 1) / 2, -T / 2 - 2), s.Base2 or s.Base, s.Mat, EST)
	end
	part(b, "LajeSacada", v3(L, 0.8, 4.4), w * CFrame.new(0, -0.4, -T / 2 - 2.2), s.Trim2 or C.branco, MAT.Concrete, EST)
	part(b, "Corrimao", v3(L, 0.35, 0.6), w * CFrame.new(0, 3.6, -T / 2 - 4.1), s.Trim, MAT.Metal)
	for i = 1, n do
		local x = -L / 2 + (i - 0.5) * u
		part(b, "Guarda", v3(u - 0.6, 3.2, 0.35), w * CFrame.new(x, 1.8, -T / 2 - 4.1), s.Rail or s.Accent, s.RailMat or MAT.SmoothPlastic, { Fragil = true, T = s.RailT })
		local lit = rng:NextNumber() < 0.35
		part(b, "Vidro", v3(u - 5, h - 3.2, 0.3), w * CFrame.new(x - 1, (h - 3.2) / 2 + 0.3, 0.1), lit and C.vidroQuente or C.vidro, MAT.Glass, { T = 0.25, Fragil = true, NoShadow = true })
		part(b, "Parede", v3(2, h - 2.6, T), w * CFrame.new(x + u / 2 - 2, (h - 2.6) / 2, 0), s.Base2 or s.Base, s.Mat, EST)
		local r = rng:NextNumber()
		if r < 0.45 then acUnit(b, w * CFrame.new(x + u / 2 - 3, 1.4, -T / 2 - 0.1))
		elseif r < 0.8 then
			local cloth = { C.branco, C.rosa, C.azul, C.mostarda, C.verde }
			part(b, "Varal", v3(u - 3, 0.15, 0.15), w * CFrame.new(x, h - 3.4, -T / 2 - 2.6), C.metal, MAT.Metal, { NoCollide = true })
			for k = 1, 3 do
				part(b, "Roupa", v3(1.4, rng:NextNumber(1.8, 3), 0.15), w * CFrame.new(x - 2.6 + k * 1.8, h - 4.8, -T / 2 - 2.6), cloth[rng:NextInteger(1, #cloth)], MAT.Fabric, { NoCollide = true, Fragil = true })
			end
		end
	end
end

-- térreo de loja: vitrine, porta aberta, toldo listrado e letreiro grande
local function wallShop(b, w, L, h, s, text)
	local door = 7
	local dx = rng:NextInteger(0, 1) == 0 and -L / 4 or L / 4
	part(b, "Verga", v3(L, 4, T), w * CFrame.new(0, h - 2, 0), s.Base, s.Mat, EST)
	local xs = { { -L / 2, dx - door / 2 }, { dx + door / 2, L / 2 } }
	for _, r in xs do
		local a, c = r[1], r[2]
		local len = c - a
		part(b, "Pilar", v3(1.6, h - 4, T), w * CFrame.new(a + 0.8, (h - 4) / 2, 0), s.Base, s.Mat, EST)
		part(b, "Pilar", v3(1.6, h - 4, T), w * CFrame.new(c - 0.8, (h - 4) / 2, 0), s.Base, s.Mat, EST)
		if len > 5 then
			part(b, "Mureta", v3(len - 3.2, 1.6, T), w * CFrame.new((a + c) / 2, 0.8, 0), s.Accent, MAT.SmoothPlastic, EST)
			part(b, "Vitrine", v3(len - 3.2, h - 5.6, 0.3), w * CFrame.new((a + c) / 2, 1.6 + (h - 5.6) / 2, 0.1), C.vidroQuente, MAT.Glass, { T = 0.45, Fragil = true, NoShadow = true })
		end
	end
	sign(b, v3(L - 1, 3.4, 0.6), w * CFrame.new(0, h - 1.9, -T / 2 - 0.4), text or s.Name, s.Accent, s.SignText or C.branco)
	local n = math.floor(L / 2.4)
	for i = 1, n do
		part(b, "Toldo", v3(L / n, 0.3, 4.2), w * CFrame.new(-L / 2 + (i - 0.5) * L / n, h - 4.6, -T / 2 - 1.9) * CFrame.Angles(math.rad(-16), 0, 0), i % 2 == 0 and C.branco or s.Accent, MAT.Fabric, { Fragil = true })
	end
end

local function wallOpen(b, w, L, h, s) -- estacionamento: colunas e mureta
	local n = math.max(2, math.floor(L / 13))
	for i = 0, n do
		part(b, "Coluna", v3(2, h, 2), w * CFrame.new(math.clamp(-L / 2 + i * L / n, -L / 2 + 1, L / 2 - 1), h / 2, 0.5), s.Base, s.Mat, EST)
	end
	part(b, "Mureta", v3(L, 3, 0.8), w * CFrame.new(0, 1.5, 0), s.Accent, MAT.Concrete, EST)
end

-- PRÉDIO ------------------------------------------------------------------------------------------------------------------------
-- s: Name, W, D, H (tabela de alturas por andar), Base, Base2, Accent, Trim, Mat, Front / Side / Back (tipo por parede), Roof, Vertical (letreiro)
local function roofFlat(b, base, s, y)
	local W, D = s.W, s.D
	for _, e in { { 0, -D / 2 + 0.5, W, 1 }, { 0, D / 2 - 0.5, W, 1 }, { -W / 2 + 0.5, 0, 1, D - 2 }, { W / 2 - 0.5, 0, 1, D - 2 } } do
		part(b, "Platibanda", v3(e[3], 3, e[4]), base * CFrame.new(e[1], y + 1.5, e[2]), s.Base, s.Mat, EST)
	end
	part(b, "Rufo", v3(W + 0.6, 0.5, 1.6), base * CFrame.new(0, y + 3.2, -D / 2 + 0.4), s.Trim, MAT.SmoothPlastic)
	-- casa da escada (cobre a abertura da laje)
	local hx, hz = W / 2 - 10, D / 2 - 4.5
	part(b, "Casinha", v3(18, 7, 0.8), base * CFrame.new(hx, y + 3.5, hz - 4), s.Base2 or s.Base, s.Mat, EST)
	part(b, "Casinha", v3(0.8, 7, 7.4), base * CFrame.new(hx + 8.6, y + 3.5, hz), s.Base2 or s.Base, s.Mat, EST)
	part(b, "Casinha", v3(18, 7, 0.8), base * CFrame.new(hx, y + 3.5, hz + 3.6), s.Base2 or s.Base, s.Mat, EST)
	part(b, "CasinhaTeto", v3(18.8, 0.7, 9), base * CFrame.new(hx, y + 7.3, hz), s.Trim, MAT.Concrete, EST)
	for _ = 1, rng:NextInteger(1, 3) do
		local x, z = rng:NextNumber(-W / 2 + 4, W / 2 - 4), rng:NextNumber(-D / 2 + 4, D / 2 - 13)
		part(b, "Condensadora", v3(4, 3, 3), base * CFrame.new(x, y + 1.5, z), rgb(200, 202, 204), MAT.Metal)
		part(b, "Helice", v3(0.3, 2.4, 2.4), base * CFrame.new(x, y + 3.1, z) * CFrame.Angles(0, 0, math.rad(90)), C.escuro, MAT.Metal, { Shape = Enum.PartType.Cylinder })
	end
	if s.Tank then
		local x, z = -W / 2 + 7, D / 2 - 7
		for _, o in { { -2, -2 }, { 2, -2 }, { -2, 2 }, { 2, 2 } } do part(b, "PePedestal", v3(0.6, 4, 0.6), base * CFrame.new(x + o[1], y + 2, z + o[2]), C.metal, MAT.Metal, EST) end
		part(b, "Plataforma", v3(6, 0.5, 6), base * CFrame.new(x, y + 4.2, z), C.metal, MAT.DiamondPlate, EST)
		part(b, "CaixaDagua", v3(6.5, 5.6, 5.6), base * CFrame.new(x, y + 7.7, z) * CFrame.Angles(0, 0, math.rad(90)), s.TankColor or C.creme, MAT.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	end
	if s.Billboard then
		for _, x in { -W / 3, 0, W / 3 } do part(b, "SuporteOutdoor", v3(0.7, 12, 0.7), base * CFrame.new(x, y + 6, -D / 2 + 3), C.escuro, MAT.Metal, EST) end
		sign(b, v3(W * 0.86, 9, 0.7), base * CFrame.new(0, y + 8.4, -D / 2 + 2.3), s.Billboard, s.Accent, C.branco)
	end
	if s.Antenna then
		part(b, "Antena", v3(0.5, 16, 0.5), base * CFrame.new(W / 4, y + 8, -D / 6), C.vermelho, MAT.Metal, EST)
		for k = 1, 3 do part(b, "AntenaBraco", v3(5 - k, 0.25, 0.25), base * CFrame.new(W / 4, y + 8 + k * 2, -D / 6), C.branco, MAT.Metal, { NoCollide = true }) end
	end
end

local function roofTiled(b, base, s, y) -- telhado de telha inclinado (duas águas) com beiral
	local W, D = s.W + 4, s.D + 5
	local rise = 6
	local len = math.sqrt((D / 2) ^ 2 + rise ^ 2)
	local ang = math.atan2(rise, D / 2)
	for _, sgn in { -1, 1 } do
		part(b, "Telhado", v3(W, 0.9, len + 0.6), base * CFrame.new(0, y + rise / 2, sgn * D / 4) * CFrame.Angles(sgn * ang, 0, 0), C.telha, MAT.Slate, EST)
		for i = 0, 5 do
			part(b, "Ripa", v3(0.45, 0.35, len + 0.4), base * CFrame.new(-W / 2 + 1 + i * (W - 2) / 5, y + rise / 2 + 0.55, sgn * D / 4) * CFrame.Angles(sgn * ang, 0, 0), rgb(48, 58, 74), MAT.Slate, { NoShadow = true })
		end
	end
	part(b, "Cumeeira", v3(W + 0.6, 1, 1.4), base * CFrame.new(0, y + rise + 0.4, 0), rgb(48, 58, 74), MAT.Slate, EST)
	for _, x in { -s.W / 2 + 0.5, s.W / 2 - 0.5 } do -- oitão em degraus (retangular: dá para cortar)
		for k = 0, 2 do
			part(b, "Oitao", v3(1, rise / 3, s.D * (1 - (k + 0.6) / 3.4)), base * CFrame.new(x, y + (k + 0.5) * rise / 3 - 0.2, 0), s.Base, s.Mat, EST)
		end
	end
end

local WALLS = { blank = wallBlank, windows = wallWindows, curtain = wallCurtain, balcony = wallBalcony, shop = wallShop, open = wallOpen }

local function building(root, s, cf)
	local b = Instance.new("Model")
	b.Name = s.Name
	b.WorldPivot = cf
	b.Parent = root
	local W, D = s.W, s.D
	local y = 0
	local floors = { 0 }
	local n = #s.H
	local hole = { X0 = W / 2 - 19, X1 = W / 2 - 1.5, Z0 = D / 2 - 7.5, Z1 = D / 2 - 1 } -- abertura da escada (fundo, à direita)
	for i, H in s.H do
		local h = H - 1
		local base = cf * CFrame.new(0, y, 0)
		local front = i == 1 and s.Ground or s.Front
		local win = i == 1 and (s.GroundWin or { Bay = 9 }) or s.Win or {}
		local function wall(kind, w, L)
			if kind == "blank" then wallBlank(b, w, L, h, s.Base, s.Mat)
			elseif kind == "shop" then wallShop(b, w, L, h, s, s.Sign)
			else WALLS[kind](b, w, L, h, s, win) end
		end
		wall(front, base * CFrame.new(0, 0, -D / 2 + T / 2), W)
		wall(i == 1 and "blank" or s.Back or "windows", base * CFrame.new(0, 0, D / 2 - T / 2) * CFrame.Angles(0, math.pi, 0), W)
		wall(s.Left or "blank", base * CFrame.new(W / 2 - T / 2, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), D - 2 * T)
		wall(s.Right or "blank", base * CFrame.new(-W / 2 + T / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), D - 2 * T)
		-- laje de cima com abertura para a escada
		local ly = y + H - 0.5
		local slab = function(x0, x1, z0, z1) part(b, "Laje", v3(x1 - x0, 1, z1 - z0), cf * CFrame.new((x0 + x1) / 2, ly, (z0 + z1) / 2), C.concreto, MAT.Concrete, EST) end
		if i < n or not s.Tiled then
			slab(-W / 2, W / 2, -D / 2, hole.Z0)
			slab(-W / 2, hole.X0, hole.Z0, D / 2)
			slab(hole.X1, W / 2, hole.Z0, D / 2)
			slab(hole.X0, hole.X1, hole.Z1, D / 2)
			-- escada: rampa com degraus finos
			local run = hole.X1 - hole.X0 - 2.5
			local len, ang = math.sqrt(run * run + H * H), math.atan2(H, run)
			local dir = 1
			part(b, "Escada", v3(len, 0.8, hole.Z1 - hole.Z0 - 0.4), cf * CFrame.new(hole.X0 + run / 2 + 0.2, y + H / 2 - 0.35, (hole.Z0 + hole.Z1) / 2) * CFrame.Angles(0, 0, dir * ang), C.metal, MAT.DiamondPlate, EST)
		else
			slab(-W / 2, W / 2, -D / 2, D / 2)
		end
		-- faixa entre andares
		if s.Band and i < n then
			part(b, "Faixa", v3(W + 0.8, 1, 0.8), cf * CFrame.new(0, ly, -D / 2 - 0.3), s.Trim, MAT.SmoothPlastic)
		end
		-- colunas internas nos vãos grandes
		if W >= 32 and s.Front ~= "open" then
			part(b, "ColunaInterna", v3(2, h, 2), cf * CFrame.new(-W / 6, y + h / 2, 0), C.concreto, MAT.Concrete, EST)
		end
		-- letreiros verticais empilhados na esquina da fachada
		if s.Vertical and i > 1 and s.Vertical[i - 1] then
			local t = s.Vertical[i - 1]
			sign(b, v3(0.7, h - 0.6, 3.6), cf * CFrame.new(-W / 2 + 1, y + h / 2, -D / 2 - 2.4), t[1], t[2], t[3] or C.branco, { Enum.NormalId.Left, Enum.NormalId.Right }, true)
			part(b, "SuportePlaca", v3(0.3, 0.3, 3), cf * CFrame.new(-W / 2 + 1, y + h - 0.2, -D / 2 - 1.4), C.escuro, MAT.Metal)
		end
		y += H
		table.insert(floors, y)
	end
	-- cano de descida e quadro de luz numa lateral cega
	if (s.Left or "blank") == "blank" then
		part(b, "Cano", v3(0.6, y - 1, 0.6), cf * CFrame.new(W / 2 + 0.25, (y - 1) / 2, -D / 2 + 3), C.metal, MAT.Metal, { NoShadow = true })
		for i = 2, n do
			if rng:NextNumber() < 0.7 then acUnit(b, cf * CFrame.new(W / 2 - 0.05, floors[i] + 4, rng:NextNumber(-D / 4, D / 4)) * CFrame.Angles(0, -math.pi / 2, 0)) end
		end
	end
	if s.Tiled then roofTiled(b, cf, s, y) else roofFlat(b, cf, s, y) end
	if s.Escape then -- escada de incêndio na lateral direita
		for i = 2, n do
			local fy = floors[i]
			part(b, "Patamar", v3(4, 0.4, 14), cf * CFrame.new(-W / 2 - 2, fy - 0.2, 0), C.escuro, MAT.DiamondPlate, EST)
			part(b, "Grade", v3(0.25, 3, 14), cf * CFrame.new(-W / 2 - 3.9, fy + 1.5, 0), C.escuro, MAT.Metal, { T = 0.35 })
			local H = s.H[i - 1]
			if i > 2 then part(b, "Lance", v3(3, 0.4, math.sqrt(H * H + 100)), cf * CFrame.new(-W / 2 - 2.2, fy - H / 2, 0) * CFrame.Angles((i % 2 == 0 and 1 or -1) * math.atan2(H, 10), 0, 0), C.escuro, MAT.DiamondPlate) end
		end
	end
	if s.Lanterns then
		for i = 0, s.Lanterns - 1 do
			local x = -W / 2 + 2.5 + i * (W - 5) / math.max(s.Lanterns - 1, 1)
			part(b, "Fio", v3(0.12, 1, 0.12), cf * CFrame.new(x, s.H[1] - 1.8, -D / 2 - 1.6), C.escuro, MAT.Metal, { NoCollide = true })
			part(b, "Lanterna", v3(1.5, 2, 1.5), cf * CFrame.new(x, s.H[1] - 3.2, -D / 2 - 1.6), C.vermelho, MAT.Neon, { Fragil = true, NoCollide = true })
		end
		part(b, "BarraLanternas", v3(W - 2, 0.25, 0.25), cf * CFrame.new(0, s.H[1] - 1.3, -D / 2 - 1.6), C.madeira, MAT.Wood)
		for _, x in { -W / 2 + 1.4, W / 2 - 1.4 } do part(b, "Mao", v3(0.25, 0.25, 1.8), cf * CFrame.new(x, s.H[1] - 1.3, -D / 2 - 0.9), C.madeira, MAT.Wood) end
	end
	b:SetAttribute("Andares", table.concat(floors, ","))
	CollectionService:AddTag(b, "Destructible")
	return b
end

local function rep(h1, h, n) local t = { h1 } for _ = 2, n do table.insert(t, h) end return t end

-- RUA ---------------------------------------------------------------------------------------------------------------------------
local function car(root, cf, color, kind)
	local b = Instance.new("Model")
	b.Name = "Carro"
	b.WorldPivot = cf
	b.Parent = root
	local van = kind == "van"
	local L, W2 = van and 13 or 14, 6.4
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part(b, "Roda", v3(1, 2.4, 2.4), cf * CFrame.new(sx * 2.8, 1.2, sz * L * 0.31), rgb(34, 34, 38), MAT.SmoothPlastic, { Shape = Enum.PartType.Cylinder, Est = true })
		end
	end
	part(b, "Chassi", v3(W2, 2.2, L), cf * CFrame.new(0, 2, 0), color, MAT.SmoothPlastic, EST)
	if van then
		part(b, "Cabine", v3(W2 - 0.2, 4, L - 1.6), cf * CFrame.new(0, 5.1, 0.6), color, MAT.SmoothPlastic, EST)
		part(b, "Vidro", v3(W2 - 0.6, 2, 0.3), cf * CFrame.new(0, 5.6, -L / 2 + 1.3), C.escuro, MAT.Glass, { Fragil = true })
		for _, sx in { -1, 1 } do part(b, "Vidro", v3(0.3, 1.8, 3.4), cf * CFrame.new(sx * W2 / 2, 5.7, -L / 2 + 4), C.escuro, MAT.Glass, { Fragil = true }) end
	else
		part(b, "Cabine", v3(W2 - 1, 1.9, L * 0.5), cf * CFrame.new(0, 4.05, 0.6), C.escuro, MAT.Glass, { T = 0.1, Est = true })
		part(b, "Teto", v3(W2 - 1.2, 0.4, L * 0.42), cf * CFrame.new(0, 5.2, 0.6), color, MAT.SmoothPlastic, EST)
	end
	part(b, "ParaChoque", v3(W2 + 0.2, 0.8, 0.6), cf * CFrame.new(0, 1.3, -L / 2 - 0.1), C.metal, MAT.Metal)
	part(b, "ParaChoque", v3(W2 + 0.2, 0.8, 0.6), cf * CFrame.new(0, 1.3, L / 2 + 0.1), C.metal, MAT.Metal)
	for _, sx in { -1, 1 } do
		part(b, "Farol", v3(1.2, 0.7, 0.3), cf * CFrame.new(sx * 2.3, 2.4, -L / 2 - 0.1), rgb(255, 244, 210), MAT.Neon, { Fragil = true })
		part(b, "Lanterna", v3(1.2, 0.7, 0.3), cf * CFrame.new(sx * 2.3, 2.4, L / 2 + 0.1), C.vermelho, MAT.Neon, { Fragil = true })
	end
	CollectionService:AddTag(b, "Destructible")
end

local function vending(root, cf, color)
	local b = Instance.new("Model")
	b.Name = "MaquinaBebidas"
	b.WorldPivot = cf
	b.Parent = root
	part(b, "Corpo", v3(4, 7, 2.8), cf * CFrame.new(0, 3.5, 0), color, MAT.SmoothPlastic, EST)
	part(b, "Vitrine", v3(3.3, 3, 0.2), cf * CFrame.new(0, 4.9, -1.45), rgb(224, 244, 255), MAT.Neon, { Fragil = true })
	for i = 0, 3 do part(b, "Lata", v3(0.5, 0.9, 0.2), cf * CFrame.new(-1.2 + i * 0.8, 5, -1.6), ({ C.vermelho, C.azul, C.mostarda, C.verde })[i + 1], MAT.SmoothPlastic, { NoCollide = true }) end
	part(b, "Saida", v3(2.6, 0.9, 0.2), cf * CFrame.new(0, 1.3, -1.45), C.escuro, MAT.SmoothPlastic)
	CollectionService:AddTag(b, "Destructible")
end

local function pole(root, cf, nextCf)
	local b = Instance.new("Model")
	b.Name = "PosteRede"
	b.WorldPivot = cf
	b.Parent = root
	part(b, "Fuste", v3(1.1, 26, 1.1), cf * CFrame.new(0, 13, 0), rgb(150, 148, 142), MAT.Concrete, EST)
	for k = 0, 1 do part(b, "Cruzeta", v3(6, 0.4, 0.4), cf * CFrame.new(0, 24.5 - k * 2.4, 0), C.metal, MAT.Metal, EST) end
	part(b, "Transformador", v3(3, 2, 2), cf * CFrame.new(1.7, 19.5, 0) * CFrame.Angles(0, 0, math.rad(90)), rgb(168, 172, 172), MAT.Metal, { Shape = Enum.PartType.Cylinder })
	part(b, "BracoLuz", v3(0.3, 0.3, 5), cf * CFrame.new(0, 17, -2.5), C.metal, MAT.Metal, EST)
	part(b, "Luz", v3(1.2, 0.4, 2.2), cf * CFrame.new(0, 16.8, -5), rgb(255, 240, 200), MAT.Neon, { Fragil = true })
	if nextCf then
		for _, o in { { -2.7, 24.9 }, { 0.9, 24.9 }, { 2.7, 24.9 }, { -2.2, 22.5 }, { 2.2, 22.5 } } do
			local p0 = (cf * CFrame.new(o[1], o[2], 0)).Position
			local p1 = (nextCf * CFrame.new(o[1], o[2], 0)).Position
			local mid = (p0 + p1) / 2 - v3(0, 1.5, 0)
			for _, seg in { { p0, mid }, { mid, p1 } } do
				part(b, "Fio", v3(0.14, 0.14, (seg[2] - seg[1]).Magnitude), CFrame.lookAt((seg[1] + seg[2]) / 2, seg[2]), rgb(32, 32, 36), MAT.SmoothPlastic, { NoCollide = true, NoShadow = true })
			end
		end
	end
	b:SetAttribute("Andares", "0,26")
	CollectionService:AddTag(b, "Destructible")
end

-- clona um objeto que já existe na cidade (pega, quebra e arremessa pelo PropService)
local function prop(root, name, cf)
	local src = Workspace.Cidade:FindFirstChild(name, true)
	if not src or not src:IsA("Model") then return end
	local c = src:Clone()
	for k in c:GetAttributes() do c:SetAttribute(k, nil) end
	local bb, size = c:GetBoundingBox()
	local rot = cf.Rotation * (src:GetPivot().Rotation:Inverse() * src:GetPivot().Rotation)
	c:PivotTo(CFrame.new(cf.Position + v3(0, size.Y / 2, 0)) * rot * bb:ToObjectSpace(c:GetPivot()))
	c.Parent = root
	return c
end

function M.Build(seed)
	rng = Random.new(seed or 11)
	local old = Workspace:FindFirstChild("QuarteiraoTeste")
	local open = true
	if old then open = old:GetAttribute("AbrirNoPlay") old:Destroy() end
	local root = Instance.new("Model")
	root.Name = "QuarteiraoTeste"
	root.WorldPivot = ORIGIN
	root:SetAttribute("AbrirNoPlay", open)
	local O = ORIGIN
	local function at(x, z, deg, y) return O * CFrame.new(x, y or 0.5, z) * CFrame.Angles(0, math.rad(deg or 0), 0) end

	-- chão
	local chao = Instance.new("Folder")
	chao.Name = "Chao"
	chao.Parent = root
	local function ground(name, size, cf, col, mat) CollectionService:AddTag(part(chao, name, size, cf, col, mat), "NoDestroy") end
	ground("Base", v3(320, 8, 260), O * CFrame.new(0, -4, 0), C.asfalto, MAT.Asphalt)
	ground("CalcadaNorte", v3(320, 0.5, 60), O * CFrame.new(0, 0.25, -108), C.calcada, MAT.Pavement)
	ground("CalcadaSul", v3(320, 0.5, 170), O * CFrame.new(0, 0.25, 35), C.calcada, MAT.Pavement)
	ground("MeioFio", v3(320, 0.6, 0.8), O * CFrame.new(0, 0.3, -78.2), C.meio, MAT.Concrete)
	ground("MeioFio", v3(320, 0.6, 0.8), O * CFrame.new(0, 0.3, -49.8), C.meio, MAT.Concrete)
	for x = -152, 152, 13 do if math.abs(x + 22) > 12 then ground("Faixa", v3(6, 0.06, 0.6), O * CFrame.new(x, 0.03, -64), C.faixa, MAT.SmoothPlastic) end end
	for _, z in { -76.6, -51.4 } do ground("Borda", v3(320, 0.06, 0.4), O * CFrame.new(0, 0.03, z), C.faixa, MAT.SmoothPlastic) end
	for i = 0, 7 do ground("Pedestre", v3(10, 0.07, 1.7), O * CFrame.new(-22, 0.035, -75.6 + i * 3.35), C.faixa, MAT.SmoothPlastic) end
	-- beco em diagonal (calçadão)
	local A = math.rad(22)
	local mouth = v3(-29, 0, -42)
	local dir = v3(math.sin(A), 0, math.cos(A))
	local alley = CFrame.lookAt(mouth, mouth + dir) -- -Z do beco = para dentro
	ground("Beco", v3(13, 0.12, 158), O * alley * CFrame.new(0, 0.53, -72), rgb(168, 120, 96), MAT.Brick)
	for i = 0, 18 do ground("BecoFaixa", v3(13, 0.14, 0.5), O * alley * CFrame.new(0, 0.54, -i * 8), rgb(214, 196, 166), MAT.SmoothPlastic) end

	-- ESTILOS
	local function zak(name, w, d, n, base, accent, vert, extra)
		local s = { Name = name, Sign = name, W = w, D = d, H = rep(14, 12, n), Base = base, Accent = accent, Trim = C.escuro, Mat = MAT.Concrete, Ground = "shop",
			Front = "windows", Win = { Sill = 2.4, Win = 6.6, Bay = 9, Pier = 1.4 }, Vertical = vert, Tank = true, Band = true, Escape = false }
		for k, v in extra or {} do s[k] = v end
		return s
	end
	local function apt(name, w, d, n, base, accent, extra)
		local s = { Name = name, W = w, D = d, H = rep(13, 11, n), Base = base, Base2 = C.branco, Accent = accent, Trim = C.escuro, Mat = MAT.SmoothPlastic, Ground = "windows",
			GroundWin = { Sill = 3, Win = 6, Bay = 12, Pier = 3 }, Front = "balcony", Back = "windows", Win = { Bay = 10, Pier = 3, AC = 0.4 }, Tank = true }
		for k, v in extra or {} do s[k] = v end
		return s
	end
	local function izakaya(name, w, accent, base, extra)
		local s = { Name = name, Sign = name, W = w, D = 20, H = { 12, 10 }, Base = base or C.madeira, Base2 = C.creme, Accent = accent, Trim = rgb(74, 48, 34), Mat = MAT.WoodPlanks, Ground = "shop",
			Front = "windows", Win = { Sill = 2, Win = 4.6, Bay = 6, Pier = 1.2 }, Tiled = true, Lanterns = 4 }
		for k, v in extra or {} do s[k] = v end
		return s
	end

	-- lado norte da avenida (frente para +Z): prédios colados, alturas e recuos diferentes
	local x = -152
	local function north(s, gap, set)
		x += (gap or 0)
		building(root, s, at(x + s.W / 2, -87 - s.D / 2 - (set or 0), 180))
		x += s.W
	end
	north(apt("Residencial", 36, 30, 6, C.terracota, C.creme, { Mat = MAT.Brick, Antenna = true }), 0, 4.5)
	north(zak("PixelArcade", 24, 32, 8, C.lilas, rgb(120, 70, 190), { { "ARCADE", C.escuro, C.rosa }, { "GAMES", C.rosa }, { "KARAOKE", C.azul }, { "CAFE", C.mostarda }, { "SPA", C.petroleo } }, { Billboard = "PIXEL ARCADE" }), 3.5)
	north(zak("BurgerBoom", 30, 28, 3, C.creme, C.vermelho, { { "BURGER", C.vermelho }, { "24H", C.laranja } }, { Billboard = "BURGER BOOM", Tank = false }), 1.5)
	north({ Name = "TechZone", Sign = "TECHZONE", W = 42, D = 34, H = rep(16, 12, 10), Base = rgb(92, 104, 122), Accent = C.azul, Trim = rgb(206, 214, 222), Mat = MAT.Metal, Ground = "shop", Front = "curtain", Back = "curtain", Left = "curtain", Right = "curtain", Glass = rgb(110, 170, 205), Antenna = true }, 9, 3)
	north(zak("EstiloModa", 26, 30, 5, C.branco, C.rosa, { { "MODA", C.rosa }, { "SALAO", C.petroleo }, { "FOTO", C.mostarda } }, { Escape = true, Win = { Sill = 1.6, Win = 7.4, Bay = 12, Pier = 1.6 } }), 5.5)
	north(apt("Residencial Norte", 40, 30, 8, C.petroleo, C.branco, { Rail = C.vidro, RailMat = MAT.Glass, RailT = 0.4, TankColor = C.vermelho }), 4, 4.5)
	north({ Name = "Estacionamento", Sign = "P", W = 62, D = 34, H = rep(13, 11, 4), Base = C.concreto, Accent = C.mostarda, Trim = C.escuro, Mat = MAT.Concrete, Ground = "open", Front = "open", Back = "open", Left = "open", Right = "open", Vertical = { { "PARK", C.azul } } }, 7)

	-- lado sul (frente para -Z)
	x = -152
	local function south(s, gap, set)
		x += (gap or 0)
		building(root, s, at(x + s.W / 2, -41 + s.D / 2 + (set or 0), 0))
		x += s.W
	end
	south(zak("Mercadinho", 40, 32, 3, C.branco, C.verde, { { "MERCADO", C.verde }, { "24H", C.laranja } }, { Left = "windows", Billboard = "MERCADINHO", Tank = false }), 0)
	south(zak("SkateShop", 24, 28, 6, C.mostarda, C.escuro, { { "SKATE", C.escuro, C.mostarda }, { "SURF", C.azul }, { "TATTOO", C.vermelho }, { "GYM", C.petroleo } }), 3)
	south(zak("Karaoke", 24, 26, 4, C.creme, C.lilas, { { "KARAOKE", C.lilas }, { "DARTS", C.vermelho }, { "BAR", C.escuro, C.mostarda } }, { Right = "windows", Billboard = "KARAOKE", Tank = false }), 3)
	x = -20
	building(root, zak("CafeNuvem", 24, 24, 7, C.rosa, C.petroleo, { { "CAFE", C.petroleo }, { "NUVEM", C.branco, C.petroleo }, { "BOLOS", C.rosa }, { "LIVROS", C.mostarda }, { "CHA", C.verde } }, { Escape = false, Right = "windows" }), at(-6, -29, 0))
	x = 9
	south({ Name = "Torre Central", Sign = "TORRE CENTRAL", W = 46, D = 38, H = rep(18, 12, 9), Base = rgb(214, 208, 196), Accent = rgb(60, 72, 96), Trim = C.laranja, Mat = MAT.Concrete, Ground = "shop", Front = "curtain", Back = "windows", Left = "curtain", Right = "windows", Win = { Bay = 9, Pier = 2 }, Glass = rgb(140, 200, 210), Billboard = "TORRE CENTRAL" }, 0, 9)
	south(zak("LanHouse", 26, 30, 5, C.petroleo, C.laranja, { { "INTERNET", C.escuro, C.laranja }, { "MANGA", C.vermelho }, { "HOTEL", C.lilas } }), 8)
	south(apt("Residencial Sul", 44, 28, 5, C.mostarda, C.petroleo, { Mat = MAT.SmoothPlastic }), 4, 4.5)

	-- beco: casinhas de madeira dos dois lados
	local function alleyB(s, t, side)
		local p = alley * CFrame.new(side * (6.5 + 1.5 + s.D / 2), 0, -t)
		building(root, s, O * CFrame.new(0, 0.5, 0) * p * CFrame.Angles(0, side * math.pi / 2, 0))
	end
	alleyB(izakaya("Ramen", 22, C.vermelho), 47, 1)
	alleyB(izakaya("Yakitori", 20, C.laranja, rgb(92, 62, 46)), 73, 1)
	alleyB(izakaya("Sushi", 24, C.azul, C.madeiraClara), 100, 1)
	alleyB(izakaya("Doces", 20, C.rosa, C.madeiraClara), 77, -1)
	alleyB(izakaya("Livraria", 22, C.verde), 103, -1)
	alleyB(izakaya("Banho", 26, C.petroleo, rgb(92, 62, 46), { H = { 13, 11 } }), 132, -1)

	-- fundos: prédio virado para o lado, conjunto baixo e pracinha
	building(root, apt("Vila Oeste", 34, 26, 4, C.verde, C.creme, { Mat = MAT.Brick }), at(-134, 22, 96))
	building(root, apt("Vila Leste", 40, 28, 6, C.rosa, C.azul), at(120, 40, -8))
	building(root, izakaya("Oficina", 30, C.mostarda, C.metal, { Mat = MAT.CorrodedMetal, Lanterns = false }), at(-134, 72, 168))

	building(root, zak("Lavanderia", 26, 22, 3, C.azul, C.branco, { { "LAVA", C.branco, C.azul }, { "24H", C.laranja } }, { SignText = C.azul, Left = "windows", Tank = false, Win = { Sill = 3, Win = 5, Bay = 8, Pier = 2 } }), at(-100, 106, 180 + 12))
	building(root, apt("Vila do Parque", 36, 24, 5, C.creme, C.verde, { Mat = MAT.Brick }), at(-52, 106, 176))

	-- passarela sobre a avenida
	do
		local b = Instance.new("Model")
		b.Name = "Passarela"
		local cf = at(76, -64, 0, 0)
		b.WorldPivot = cf
		b.Parent = root
		part(b, "Tabuleiro", v3(8, 1.2, 46), cf * CFrame.new(0, 17.4, 0), C.concreto, MAT.Concrete, EST)
		for _, sx in { -1, 1 } do
			part(b, "Guarda", v3(0.4, 3.4, 46), cf * CFrame.new(sx * 3.8, 19.7, 0), C.petroleo, MAT.Metal, { T = 0 })
			for k = -2, 2 do part(b, "Mastro", v3(0.6, 4, 0.6), cf * CFrame.new(sx * 3.8, 20, k * 11), C.branco, MAT.Metal) end
		end
		sign(b, v3(24, 3.4, 0.5), cf * CFrame.new(-4.3, 19.7, 0) * CFrame.Angles(0, math.pi / 2, 0), "CENTRO", C.verde, C.branco)
		for _, sz in { -1, 1 } do
			for _, sx in { -1, 1 } do part(b, "Pilar", v3(1.8, 16.8, 1.8), cf * CFrame.new(sx * 2.6, 8.4, sz * 18.5), C.concreto, MAT.Concrete, EST) end
			local L, H = 24, 17.4
			part(b, "Rampa", v3(math.sqrt(L * L + H * H), 0.8, 5), cf * CFrame.new(-4 - L / 2, H / 2, sz * 15.4) * CFrame.Angles(0, 0, math.atan2(H, L)), C.concreto, MAT.Concrete, EST)
		end
		b:SetAttribute("Andares", "0,17")
		CollectionService:AddTag(b, "Destructible")
	end

	-- parque atrás das lojas (oeste) e pátio do conjunto (leste): grama, caminho, mureta com cerca viva
	ground("Grama", v3(58, 0.16, 74), O * CFrame.new(-84, 0.55, 42), rgb(112, 168, 92), MAT.Grass)
	ground("Caminho", v3(7, 0.2, 74), O * CFrame.new(-84, 0.57, 42), rgb(214, 196, 166), MAT.Pebble)
	ground("Caminho", v3(58, 0.2, 7), O * CFrame.new(-84, 0.57, 36), rgb(214, 196, 166), MAT.Pebble)
	ground("Grama", v3(34, 0.16, 74), O * CFrame.new(78, 0.55, 48), rgb(112, 168, 92), MAT.Grass)
	do
		local function wall(cf, L)
			local b = Instance.new("Model")
			b.Name = "MuretaParque"
			b.WorldPivot = cf
			b.Parent = root
			part(b, "Mureta", v3(L, 2.4, 1.4), cf * CFrame.new(0, 1.2, 0), C.concreto, MAT.Concrete, EST)
			part(b, "Topo", v3(L + 0.4, 0.4, 1.8), cf * CFrame.new(0, 2.6, 0), C.meio, MAT.Concrete, EST)
			part(b, "CercaViva", v3(L - 1, 2.6, 2.4), cf * CFrame.new(0, 1.3, 2.2), rgb(78, 132, 72), MAT.Grass, EST)
			CollectionService:AddTag(b, "Destructible")
		end
		wall(at(-101, 5.6, 0), 24) wall(at(-67, 5.6, 0), 24)
		wall(at(-55.6, 20, 90), 24) wall(at(-55.6, 58, 90), 32)
		wall(at(-112.4, 56, -90), 30)
		wall(at(61.6, 30, -90), 30) wall(at(61.6, 66, -90), 30) wall(at(78, 85, 180), 30)
		-- coreto no centro do parque
		local g = Instance.new("Model")
		g.Name = "Coreto"
		local cf = at(-84, 36, 45)
		g.WorldPivot = cf
		g.Parent = root
		part(g, "Base", v3(14, 1, 14), cf * CFrame.new(0, 0.5, 0), C.concreto, MAT.Concrete, EST)
		for _, a in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
			part(g, "Coluna", v3(1, 9, 1), cf * CFrame.new(a[1] * 6, 5.5, a[2] * 6), C.vermelho, MAT.Wood, EST)
		end
		for k = 0, 3 do part(g, "Teto", v3(17 - k * 4.2, 1, 17 - k * 4.2), cf * CFrame.new(0, 10.5 + k, 0), k % 2 == 0 and C.telha or rgb(48, 58, 74), MAT.Slate, EST) end
		g:SetAttribute("Andares", "1,10")
		CollectionService:AddTag(g, "Destructible")
	end

	-- fiação, carros, máquinas e objetos soltos
	local objs = Instance.new("Folder")
	objs.Name = "Rua"
	objs.Parent = root
	local px = { -146, -108, -70, -36, 4, 42, 98, 140 }
	for i, X in px do pole(root, at(X, -48, 180), px[i + 1] and at(px[i + 1], -48, 180)) end
	for i, X in { -128, -88, -52, 17, 86, 124 } do pole(root, at(X, -80, 0), ({ -88, -52, 17, 86, 124 })[i] and at(({ -88, -52, 17, 86, 124 })[i], -80, 0)) end
	for i, c in { { -120, -70.5, 90, C.vermelho }, { -84, -57, -90, C.branco }, { -50, -70.5, 90, C.mostarda, "van" }, { 14, -57, -90, C.azul }, { 40, -70.5, 90, C.branco }, { 104, -57, -90, C.petroleo, "van" }, { 128, -70.5, 90, C.escuro } } do
		car(root, at(c[1], c[2], c[3], 0), c[4], c[5])
	end
	for i, c in { { 100, -98, 0, C.rosa }, { 118, -110, 90, C.azul } } do car(root, at(c[1], c[2], c[3]), c[4]) end
	vending(root, at(-85.5, -43.5, 0), C.vermelho)
	vending(root, at(-81, -43.5, 0), C.azul)
	vending(root, at(57.5, -36, 0), C.branco)
	vending(root, at(-37, -39.5, -90), C.verde)
	for _, c in { { "Lixeira", -98, -45 }, { "Lixeira", 34, -83 }, { "Lixeira", 86, -46 }, { "Hidrante", -60, -83 }, { "Hidrante", 62, -46 }, { "Banco", 18, -37, 0 }, { "Banco", 44, -37, 0 }, { "Vaso", 12, -35 }, { "Vaso", 52, -35 },
		{ "ArvoreRedonda", 24, -42 }, { "Arbusto", 38, -37 },
		{ "Caixa", -56, -30 }, { "Caixa", -53.5, -28 }, { "Caixa", 6.2, -90 }, { "Banco", -92, 50, 90 }, { "Banco", -64, 62, 0 }, { "ArvoreRedonda", -76, 60 }, { "ArvoreRedonda", -92, 26 }, { "ArvoreRedonda", -70, 22 }, { "ArvoreRedonda", -96, 52 }, { "Arbusto", -84, 22 }, { "Arbusto", -62, 48 },
		{ "Mesa", -70, 52 }, { "Cadeira", -70, 56 }, { "Cadeira", -70, 48, 180 }, { "Canteiro", -100, 24 }, { "Canteiro", -68, 24 }, { "ArvoreRedonda", -102, 66 }, { "ArvoreRedonda", -66, 70 }, { "Arbusto", -98, 60 }, { "Arbusto", 72, 66 }, { "ArvoreRedonda", 84, 74 }, { "Hidrante", -100, 14 }, { "ArvoreRedonda", 74, 30 }, { "ArvoreRedonda", 78, 58 }, { "Banco", 80, 44, 90 } } do
		prop(objs, c[1], at(c[2], c[3], c[4]))
	end
	-- limite invisível para ninguém cair
	for _, w in { { 0, -130, 320, 1 }, { 0, 130, 320, 1 }, { -160, 0, 1, 260 }, { 160, 0, 1, 260 } } do
		local p = part(chao, "ParedeInvisivel", v3(w[3], 200, w[4]), O * CFrame.new(w[1], 100, w[2]), C.branco, MAT.SmoothPlastic, { T = 1, NoShadow = true })
		p.CanQuery = false
		CollectionService:AddTag(p, "NoDestroy")
	end
	root:SetAttribute("Entrada", at(-22, -64, 180, 4))
	root.Parent = Workspace
	return root
end

return M
