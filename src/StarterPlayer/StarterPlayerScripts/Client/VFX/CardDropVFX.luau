-- Cartas no chão (só apresentação; o servidor decide tudo em Loot/LootService). Quando uma caixa de suprimentos abre, cada carta sorteada
-- vira um item físico no Workspace.LootItems (Kind = "Card", atributos CardId, Rarity, From, Born); aqui o cliente desenha, para cada uma:
--   * a carta de verdade (placa fina com a arte da carta na frente, verso liso), que SALTA da caixa até o chão em arco;
--   * a animação parada: gira devagar e sobe e desce de leve (flutuando);
--   * a AURA da raridade: brilho que pulsa, luz, fagulhas subindo e um anel no chão. Cor: Comum branca, Rara azul, Épica roxa
--     (Config/Cards.RarityColors); quanto mais rara, maior e mais forte (ver LOOK);
--   * o nome da carta quando o jogador chega perto, e um brilho na cor da raridade ao ser pega (evento CardCollected).
-- A arte vem de Config/Icons.CardArt(cardId); carta sem arte ainda é desenhada com o ícone do atributo e o nome. Nada aqui decide coleta.
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local K = require(script.Parent.VFXKit)
local P = K.preset
local Settings = require(script.Parent.Parent.Settings)
local Icons = require(RS.Shared.Config.Icons)
local CardsConfig = require(RS.Shared.Config.Cards)
local LootConfig = require(RS.Shared.Config.Loot)

local CardDropVFX = {}

local FACE = Vector3.new(2.7, 3.7, 0.1)   -- tamanho da carta (studs)
local SLEEP_DIST = 130                    -- além disto a aura dorme (sem partículas nem luz)
local NAME_DIST = 24                      -- o nome aparece daqui para perto
local SPIN = 1.7                          -- giro parado (rad/s)
local BOB_HEIGHT, BOB_SPEED = 0.3, 1.8    -- sobe e desce
local ARC = 3.6                           -- altura do arco do salto

-- aura por raridade: glow = tamanho do brilho, bright = força, light/range = PointLight, sparks = fagulhas/s, ring = diâmetro do anel no chão
local LOOK = {
	Common = { glow = 5.0, bright = 2.0, light = 0.8, range = 9, sparks = 2, ring = 3.0, ringT = 0.62 },
	Rare = { glow = 6.6, bright = 3.2, light = 1.5, range = 12, sparks = 7, ring = 3.5, ringT = 0.45 },
	Epic = { glow = 8.8, bright = 4.8, light = 2.6, range = 16, sparks = 15, ring = 4.1, ringT = 0.3 },
}

local visuals = Instance.new("Folder")
visuals.Name = "CardVisuals"
visuals.Parent = Workspace

local cards = {} :: { [Instance]: any }

local function colorOf(rarity: string): Color3
	return CardsConfig.RarityColors[rarity] or CardsConfig.RarityColors.Common
end

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function label(parent: Instance, text: string, size: UDim2, pos: UDim2, anchor: Vector2): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size, t.Position, t.AnchorPoint = size, pos, anchor
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.Text = text
	t.TextColor3 = Color3.new(1, 1, 1)
	t.Parent = parent
	return t
end

-- uma face da carta (SurfaceGui 260 x 360). Frente: a arte (ou o provisório com ícone + nome); verso: moldura lisa com o ícone do atributo.
local function buildFace(part: Part, face: Enum.NormalId, front: boolean, cardId: string, rarity: string)
	local def = CardsConfig.Cards[cardId]
	local color = colorOf(rarity)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = Vector2.new(260, 360)
	sg.LightInfluence = 0
	sg.Brightness = 1.3
	sg.Parent = part
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(24, 26, 38)
	bg.BorderSizePixel = 0
	bg.Parent = sg
	corner(bg, 22)
	local stroke = Instance.new("UIStroke")
	stroke.Color, stroke.Thickness = color, 9
	stroke.Parent = bg
	local art = front and Icons.CardArt(cardId) or ""
	if art ~= "" then
		-- arte quadrada inteira no topo; nome e raridade embaixo
		local img = Instance.new("ImageLabel")
		img.AnchorPoint = Vector2.new(0.5, 0)
		img.Position = UDim2.new(0.5, 0, 0, 16)
		img.Size = UDim2.fromOffset(228, 228)
		img.BackgroundTransparency = 1
		img.Image = art
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = bg
		corner(img, 14)
		if def then
			label(bg, def.Name, UDim2.fromOffset(220, 44), UDim2.fromScale(0.5, 0.78), Vector2.new(0.5, 0.5))
			local r = label(bg, CardsConfig.RarityNames[rarity] or rarity, UDim2.fromOffset(150, 28), UDim2.fromScale(0.5, 0.91), Vector2.new(0.5, 0.5))
			r.TextColor3 = color
		end
		return
	end
	local icon = Instance.new("ImageLabel")
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, front and 0.38 or 0.5)
	icon.Size = UDim2.fromOffset(front and 130 or 150, front and 130 or 150)
	icon.BackgroundTransparency = 1
	icon.Image = Icons.ForStat(def and def.Stat or "")
	icon.ImageColor3 = front and color or color:Lerp(Color3.new(0, 0, 0), 0.45)
	icon.Parent = bg
	if front and def then
		label(bg, def.Name, UDim2.fromOffset(220, 46), UDim2.fromScale(0.5, 0.72), Vector2.new(0.5, 0.5))
		local r = label(bg, CardsConfig.RarityNames[rarity] or rarity, UDim2.fromOffset(150, 28), UDim2.fromScale(0.5, 0.88), Vector2.new(0.5, 0.5))
		r.TextColor3 = color
	end
end

local function track(model: Instance)
	if cards[model] or model:GetAttribute("Kind") ~= "Card" then return end
	local base = model:FindFirstChild("Base")
	local cardId, rarity = model:GetAttribute("CardId"), model:GetAttribute("Rarity")
	if not (base and base:IsA("BasePart") and cardId and CardsConfig.Cards[cardId]) then return end
	rarity = LOOK[rarity] and rarity or "Common"
	local look, color = LOOK[rarity], colorOf(rarity)
	local low = Settings.EffectsQuality ~= "High"
	local rgb = K.rgb(color.R * 255, color.G * 255, color.B * 255)

	local face = Instance.new("Part")
	face.Name = "Card"
	face.Anchored, face.CanCollide, face.CanQuery, face.CanTouch, face.CastShadow = true, false, false, false, false
	face.Material = Enum.Material.SmoothPlastic
	face.Color = Color3.fromRGB(24, 26, 38)
	face.Size = FACE
	face.CFrame = CFrame.new(model:GetAttribute("From") or base.Position)
	buildFace(face, Enum.NormalId.Front, true, cardId, rarity)
	buildFace(face, Enum.NormalId.Back, false, cardId, rarity)
	face.Parent = visuals

	local att = Instance.new("Attachment")
	att.Parent = face
	local list = {}
	-- brilho suave que pulsa em volta da carta
	table.insert(list, K.emitter(att, { Texture = K.tex(4509687978), Color = rgb, LightEmission = 1, Brightness = look.bright,
		Size = K.ns(0, look.glow * 0.7, 0.5, look.glow, 1, look.glow * 0.7), Transparency = K.ns(0, 1, 0.4, 0.62, 1, 1),
		Lifetime = NumberRange.new(1.5), Speed = NumberRange.new(0), Rate = 1.5, LockedToPart = true, ZOffset = 0.2 }))
	-- fagulhas subindo
	if look.sparks > 0 then
		table.insert(list, K.emitter(att, { Texture = K.tex(8068783649), Color = rgb, LightEmission = 1, Brightness = 40,
			Size = K.ns(0, 0.32, 1, 0), Transparency = K.window(0.1, 0.6), Lifetime = NumberRange.new(0.9, 1.6),
			Speed = NumberRange.new(0.8, 2.2), Acceleration = Vector3.new(0, 1.5, 0), Drag = 1, SpreadAngle = Vector2.new(180, 180),
			Rate = look.sparks * (low and 0.5 or 1), ZOffset = 1 }))
	end
	for _, e in list do e.Enabled = true end

	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range, light.Shadows = color, look.light, look.range, false
	light.Parent = face

	-- anel de aura no chão, na cor da raridade
	local ring = Instance.new("Part")
	ring.Name = "CardRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Size = Vector3.new(0.12, look.ring, look.ring)
	ring.Transparency = look.ringT
	ring.Parent = visuals

	-- nome da carta (só de perto)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(150, 24)
	bb.StudsOffset = Vector3.new(0, 3.1, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = NAME_DIST
	bb.Adornee = face
	local t = label(bb, CardsConfig.Cards[cardId].Name, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
	t.TextColor3 = color
	t.TextStrokeTransparency = 0.35
	bb.Parent = face

	cards[model] = {
		Model = model, Base = base, Face = face, Ring = ring, Light = light, Emitters = list, Look = look,
		Born = model:GetAttribute("Born") or Workspace:GetServerTimeNow(), From = model:GetAttribute("From") or base.Position,
		Phase = math.random() * math.pi * 2, Awake = true,
	}
end

local function untrack(model: Instance)
	local c = cards[model]
	if not c then return end
	cards[model] = nil
	c.Face:Destroy()
	c.Ring:Destroy()
end

local function update(_dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local camPos = cam.CFrame.Position
	local now = Workspace:GetServerTimeNow()
	local t = os.clock()
	local pop = LootConfig.Crate.CardDrop.PopSeconds
	local hover = LootConfig.Crate.CardDrop.Hover
	for model, c in cards do
		if not model.Parent or not c.Base.Parent then
			untrack(model)
			continue
		end
		local rest = c.Base.Position
		local age = now - c.Born
		local pos, yaw, scale
		if age < pop then
			-- salto da caixa até o chão: arco, girando rápido e crescendo
			local p = math.clamp(age / pop, 0, 1)
			local e = 1 - (1 - p) ^ 3
			pos = c.From:Lerp(rest, e) + Vector3.new(0, math.sin(p * math.pi) * ARC, 0)
			yaw = t * SPIN + (1 - p) * 9
			scale = 0.3 + 0.7 * (1 - (1 - p) ^ 2)
		else
			-- parada: flutua e gira devagar
			pos = rest + Vector3.new(0, math.sin(t * BOB_SPEED + c.Phase) * BOB_HEIGHT, 0)
			yaw = t * SPIN + c.Phase
			scale = 1
		end
		c.Face.Size = FACE * scale
		c.Face.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
		local ground = rest - Vector3.new(0, hover - 0.12, 0)
		c.Ring.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.pi / 2)
		c.Ring.Transparency = c.Look.ringT + 0.18 * (0.5 + 0.5 * math.sin(t * 2.4 + c.Phase))
		-- longe: aura dorme
		local awake = (camPos - rest).Magnitude < SLEEP_DIST
		if awake ~= c.Awake then
			c.Awake = awake
			for _, e in c.Emitters do e.Enabled = awake end
			c.Light.Enabled = awake
		end
	end
end

-- brilho ao pegar a carta, na cor da raridade
local function collectedBurst(position: Vector3, rarity: string)
	local look = LOOK[rarity] or LOOK.Common
	local color = colorOf(rarity)
	local rgb = K.rgb(color.R * 255, color.G * 255, color.B * 255)
	local q = Settings.EffectsQuality == "High" and 1 or 0.5
	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow = true, false, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position + Vector3.new(0, LootConfig.Crate.CardDrop.Hover, 0)
	anchor.Parent = Workspace
	local att = Instance.new("Attachment")
	att.Parent = anchor
	local flare = K.emitter(att, P.Flare, { Color = rgb, Size = K.pop(1.5, 3 + look.glow * 0.5, 0, 0.25), Lifetime = NumberRange.new(0.5), Brightness = 3 })
	local specks = K.emitter(att, P.HotSpecks, { Color = rgb, Size = K.scaleSize(P.HotSpecks.Size, 0.7), Brightness = 70,
		Speed = NumberRange.new(3, 9), Lifetime = NumberRange.new(0.5, 1), Drag = 3 })
	flare:Emit(1)
	specks:Emit(math.max(1, math.round((8 + look.sparks) * q)))
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range, light.Shadows = color, 2 + look.light, 12, false
	light.Parent = anchor
	TweenService:Create(light, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	Debris:AddItem(anchor, 2)
end

task.spawn(function()
	local remote = RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback")
	remote.OnClientEvent:Connect(function(kind, d)
		if kind == "CardCollected" and type(d) == "table" and typeof(d.Position) == "Vector3" then
			local ok, err = pcall(collectedBurst, d.Position, d.Rarity)
			if not ok then warn("[CardDropVFX] " .. tostring(err)) end
		end
	end)
end)

function CardDropVFX.Count(): number
	local n = 0
	for _ in cards do n += 1 end
	return n
end

-- (Heartbeat e não RenderStepped: só posições e luzes, e assim também roda nos testes do Studio)
RunService.Heartbeat:Connect(update)
task.spawn(function()
	local items = Workspace:WaitForChild("LootItems")
	items.ChildAdded:Connect(function(m)
		local ok, err = pcall(track, m)
		if not ok then warn("[CardDropVFX] " .. tostring(err)) end
	end)
	items.ChildRemoved:Connect(untrack)
	for _, m in items:GetChildren() do pcall(track, m) end
end)

return CardDropVFX
