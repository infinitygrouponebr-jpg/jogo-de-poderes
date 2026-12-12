-- Modelo 3D do consumível consumível (só aparência; quem decide tudo é o servidor): tubo de vidro com tampas de metal escuro, um
-- anel na cor do tipo e o LÍQUIDO (Neon) na cor do tipo: vermelho = vida, azul = energia (Config/Loot.Consumables.Kinds[kind].Color).
-- Mede ~1,6 x 0,6 studs (escala 1): cabe na mão do R6 (o braço tem 1 stud de largura) e fica legível no chão.
-- Todas as peças são ancoradas e sem colisão: quem usa chama obj:Place(cframe, fill) a cada quadro (no chão, na mão, na mochila
-- dentro de um ViewportFrame), então não há solda nem física. A luz (PointLight) sai do líquido, na mesma cor.
--   local cap = CapsuleModel.Build("Health", parent, { Scale = 1, Light = { Brightness = 1.6, Range = 11 } })
--   cap:Place(CFrame.new(...), 1)   -- fill 1 = cheia, 0 = vazia (bebendo)
--   cap:Destroy()
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Loot)

local CapsuleModel = {}
CapsuleModel.__index = CapsuleModel

-- medidas em studs (escala 1), eixo do consumível = Y local
local LENGTH = 1.0   -- parte reta do tubo (as pontas redondas somam 2 x RADIUS)
local RADIUS = 0.3   -- raio do vidro
local LIQ_R = 0.245  -- raio do líquido

local GLASS = Color3.fromRGB(200, 225, 240)
local METAL = Color3.fromRGB(38, 42, 54)

local function newPart(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, color: Color3, material: Enum.Material, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.Color, p.Material, p.Transparency = color, material, transparency
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- cilindro do Roblox tem o eixo em X: gira para o eixo ficar em Y
local ALONG_Y = CFrame.Angles(0, 0, math.pi / 2)

function CapsuleModel.Kinds(): { string }
	return Config.Consumables.Order
end

function CapsuleModel.ColorOf(kind: string): Color3
	local def = Config.Consumables.Kinds[kind]
	return def and def.Color or Color3.new(1, 1, 1)
end

-- opts: Scale (padrão 1), Light = { Brightness, Range } (sem isso: sem luz), Name
function CapsuleModel.Build(kind: string, parent: Instance?, opts: { [string]: any }?)
	opts = opts or {}
	local color = CapsuleModel.ColorOf(kind)
	local model = Instance.new("Model")
	model.Name = opts.Name or ("Capsule_" .. kind)

	local self = setmetatable({ Model = model, Scale = opts.Scale or 1, Kind = kind, Color = color }, CapsuleModel)
	local statics = {} -- { Part, offset (escala 1), tamanho (escala 1) }
	local function add(part: Part, offset: CFrame) table.insert(statics, { part, offset, part.Size }) end

	local d = RADIUS * 2
	-- vidro: tubo + duas pontas redondas
	local shell = newPart(model, "Shell", Enum.PartType.Cylinder, Vector3.new(LENGTH, d, d), GLASS, Enum.Material.Glass, 0.65)
	shell.Reflectance = 0.08
	add(shell, ALONG_Y)
	for _, sign in { 1, -1 } do
		local cap = newPart(model, sign > 0 and "TipTop" or "TipBottom", Enum.PartType.Ball, Vector3.one * d, GLASS, Enum.Material.Glass, 0.65)
		add(cap, CFrame.new(0, sign * LENGTH / 2, 0))
	end
	-- tampas de metal escuro nas duas emendas e o anel na cor do tipo no meio
	for _, sign in { 1, -1 } do
		local band = newPart(model, sign > 0 and "BandTop" or "BandBottom", Enum.PartType.Cylinder, Vector3.new(0.13, d + 0.06, d + 0.06), METAL, Enum.Material.Metal, 0)
		add(band, CFrame.new(0, sign * (LENGTH / 2 - 0.03), 0) * ALONG_Y)
	end
	local ring = newPart(model, "Ring", Enum.PartType.Cylinder, Vector3.new(0.09, d + 0.04, d + 0.04), color, Enum.Material.Neon, 0.1)
	add(ring, ALONG_Y)

	-- líquido: coluna + duas bolinhas (fundo e menisco) que acompanham o nível
	local lr = LIQ_R * 2
	local liquid = newPart(model, "Liquid", Enum.PartType.Cylinder, Vector3.new(LENGTH, lr, lr), color, Enum.Material.Neon, 0.05)
	local liqBottom = newPart(model, "LiquidBottom", Enum.PartType.Ball, Vector3.one * lr, color, Enum.Material.Neon, 0.05)
	local liqTop = newPart(model, "LiquidTop", Enum.PartType.Ball, Vector3.one * lr, color, Enum.Material.Neon, 0.05)
	self._liquid, self._liqBottom, self._liqTop = liquid, liqBottom, liqTop
	self._statics = statics
	self._applied = nil

	if opts.Light then
		local light = Instance.new("PointLight")
		light.Name = "Glow"
		light.Color = color
		light.Brightness = opts.Light.Brightness or 1.5
		light.Range = opts.Light.Range or 10
		light.Shadows = false
		light.Parent = liquid
		self.Light = light
	end

	model.PrimaryPart = shell
	model.Parent = parent
	self:Place(CFrame.new(), 1)
	return self
end

-- Coloca o consumível no mundo (cf = centro do consumível, eixo Y). fill: 1 cheia ... 0 vazia (o líquido desce). scale: opcional (muda o tamanho).
function CapsuleModel:Place(cf: CFrame, fill: number?, scale: number?)
	local f = math.clamp(fill or 1, 0, 1)
	local s = scale or self.Scale
	self.Scale = s
	local resize = s ~= self._applied
	self._applied = s
	for _, st in self._statics do
		local offset = st[2]
		if resize then st[1].Size = st[3] * s end
		st[1].CFrame = cf * (CFrame.new(offset.Position * s) * offset.Rotation)
	end
	local bottom = -LENGTH / 2 * s
	local h = LENGTH * f * s
	local visible = f > 0.005
	-- coluna do líquido do fundo até o nível
	self._liquid.Size = Vector3.new(math.max(h, 0.001), LIQ_R * 2 * s, LIQ_R * 2 * s)
	self._liquid.CFrame = cf * CFrame.new(0, bottom + h / 2, 0) * ALONG_Y
	if resize then
		self._liqBottom.Size = Vector3.one * LIQ_R * 2 * s
		self._liqTop.Size = Vector3.one * LIQ_R * 2 * s
	end
	self._liqBottom.CFrame = cf * CFrame.new(0, bottom, 0)
	self._liqTop.CFrame = cf * CFrame.new(0, bottom + h, 0)
	local t = visible and 0.05 or 1
	self._liquid.Transparency, self._liqBottom.Transparency, self._liqTop.Transparency = t, t, t
	if self.Light then self.Light.Enabled = visible end
end

function CapsuleModel:Destroy()
	self.Model:Destroy()
end

return CapsuleModel
