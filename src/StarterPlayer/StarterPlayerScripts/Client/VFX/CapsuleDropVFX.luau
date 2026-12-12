-- Consumíveis no chão (só apresentação; o servidor decide tudo em Loot/LootService). Quando uma caixa abre, cada consumível sorteada vira um
-- item físico no Workspace.LootItems (Kind = "Capsule", atributos CapsuleKind, From, Born); aqui o cliente desenha, para cada uma, a MESMA
-- animação das cartas (VFX/CardDropVFX):
--   * o consumível 3D (Shared/Utilities/CapsuleModel: vidro, líquido vermelho = vida / azul = energia) SALTA da caixa até o chão em arco;
--   * parada: gira devagar e sobe e desce de leve (flutuando), levemente inclinada;
--   * LUZ na cor do líquido (suave, mas bem visível de longe), brilho que pulsa, fagulhas e um anel no chão;
--   * o nome quando o jogador chega perto, e um clarão na cor do líquido ao ser pega (evento CapsuleCollected).
-- Nada aqui decide coleta.
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local K = require(script.Parent.VFXKit)
local P = K.preset
local Settings = require(script.Parent.Parent.Settings)
local CapsuleModel = require(RS.Shared.Utilities.CapsuleModel)
local LootConfig = require(RS.Shared.Config.Loot)

local CapsuleDropVFX = {}

local CFG = LootConfig.Consumables
local SCALE = 1.5                              -- tamanho do consumível no chão (a da mão usa 0.85)
local SLEEP_DIST = 130                         -- além disto a aura dorme (sem partículas nem luz)
local NAME_DIST = 24                           -- o nome aparece daqui para perto
local SPIN = 1.7                               -- giro parado (rad/s), igual ao das cartas
local BOB_HEIGHT, BOB_SPEED = 0.3, 1.8         -- sobe e desce, igual ao das cartas
local ARC = 3.6                                -- altura do arco do salto
local TILT = math.rad(24)                      -- inclinação do consumível (deitada um pouco, para ver o líquido)
local LIGHT = { Brightness = 1.9, Range = 14 } -- luz suave, mas visível de longe

local visuals = Instance.new("Folder")
visuals.Name = "CapsuleVisuals"
visuals.Parent = Workspace

local capsules = {} :: { [Instance]: any }

local function track(model: Instance)
	if capsules[model] or model:GetAttribute("Kind") ~= "Capsule" then return end
	local base = model:FindFirstChild("Base")
	local kind = model:GetAttribute("CapsuleKind")
	local def = kind and CFG.Kinds[kind]
	if not (base and base:IsA("BasePart") and def) then return end
	local low = Settings.EffectsQuality ~= "High"
	local color = def.Color
	local rgb = K.rgb(color.R * 255, color.G * 255, color.B * 255)

	local cap = CapsuleModel.Build(kind, visuals, { Scale = SCALE, Light = LIGHT })
	local from = model:GetAttribute("From") or base.Position

	-- peça âncora (invisível) que carrega as partículas
	local anchor = Instance.new("Part")
	anchor.Name = "CapsuleAnchor"
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow = true, false, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.4
	anchor.CFrame = CFrame.new(from)
	anchor.Parent = visuals
	local att = Instance.new("Attachment")
	att.Parent = anchor
	local list = {}
	-- brilho suave que pulsa em volta
	table.insert(list, K.emitter(att, { Texture = K.tex(4509687978), Color = rgb, LightEmission = 1, Brightness = 2.6,
		Size = K.ns(0, 3.2, 0.5, 4.6, 1, 3.2), Transparency = K.ns(0, 1, 0.4, 0.66, 1, 1),
		Lifetime = NumberRange.new(1.5), Speed = NumberRange.new(0), Rate = 1.5, LockedToPart = true, ZOffset = 0.2 }))
	-- fagulhas subindo
	table.insert(list, K.emitter(att, { Texture = K.tex(8068783649), Color = rgb, LightEmission = 1, Brightness = 40,
		Size = K.ns(0, 0.28, 1, 0), Transparency = K.window(0.1, 0.6), Lifetime = NumberRange.new(0.9, 1.6),
		Speed = NumberRange.new(0.8, 2.2), Acceleration = Vector3.new(0, 1.5, 0), Drag = 1, SpreadAngle = Vector2.new(180, 180),
		Rate = 5 * (low and 0.5 or 1), ZOffset = 1 }))
	for _, e in list do e.Enabled = true end

	-- anel de aura no chão, na cor do líquido
	local ring = Instance.new("Part")
	ring.Name = "CapsuleRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = true, false, false, false, false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Size = Vector3.new(0.12, 3.0, 3.0)
	ring.Transparency = 0.5
	ring.Parent = visuals

	-- nome (só de perto)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(170, 24)
	bb.StudsOffset = Vector3.new(0, 2.4, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = NAME_DIST
	bb.Adornee = anchor
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.Text = def.Name
	t.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.2)
	t.TextStrokeTransparency = 0.35
	t.Parent = bb
	bb.Parent = anchor

	capsules[model] = {
		Model = model, Base = base, Cap = cap, Anchor = anchor, Ring = ring, Emitters = list, Light = cap.Light,
		Born = model:GetAttribute("Born") or Workspace:GetServerTimeNow(), From = from,
		Phase = math.random() * math.pi * 2, Awake = true,
	}
end

local function untrack(model: Instance)
	local c = capsules[model]
	if not c then return end
	capsules[model] = nil
	c.Cap:Destroy()
	c.Anchor:Destroy()
	c.Ring:Destroy()
end

local function update(_dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local camPos = cam.CFrame.Position
	local now = Workspace:GetServerTimeNow()
	local t = os.clock()
	local pop = LootConfig.Crate.CardDrop.PopSeconds
	for model, c in capsules do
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
		local awake = (camPos - rest).Magnitude < SLEEP_DIST
		if awake ~= c.Awake then
			c.Awake = awake
			for _, e in c.Emitters do e.Enabled = awake end
		end
		if awake or age < pop then
			c.Cap:Place(CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, TILT), 1, SCALE * scale)
			c.Anchor.CFrame = CFrame.new(pos)
			c.Ring.CFrame = CFrame.new(rest - Vector3.new(0, CFG.Hover - 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			c.Ring.Transparency = 0.45 + 0.18 * (0.5 + 0.5 * math.sin(t * 2.4 + c.Phase))
			-- luz pulsa de leve (suave): ±12% em volta do valor base
			c.Light.Brightness = LIGHT.Brightness * (1 + 0.12 * math.sin(t * 2.1 + c.Phase))
		end
		c.Light.Enabled = awake
	end
end

-- clarão ao pegar o consumível, na cor do líquido
local function collectedBurst(position: Vector3, kind: string)
	local def = CFG.Kinds[kind]
	if not def then return end
	local color = def.Color
	local rgb = K.rgb(color.R * 255, color.G * 255, color.B * 255)
	local q = Settings.EffectsQuality == "High" and 1 or 0.5
	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow = true, false, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position + Vector3.new(0, CFG.Hover, 0)
	anchor.Parent = Workspace
	local att = Instance.new("Attachment")
	att.Parent = anchor
	local flare = K.emitter(att, P.Flare, { Color = rgb, Size = K.pop(1.5, 5, 0, 0.25), Lifetime = NumberRange.new(0.5), Brightness = 3 })
	local specks = K.emitter(att, P.HotSpecks, { Color = rgb, Size = K.scaleSize(P.HotSpecks.Size, 0.7), Brightness = 70,
		Speed = NumberRange.new(3, 9), Lifetime = NumberRange.new(0.5, 1), Drag = 3 })
	flare:Emit(1)
	specks:Emit(math.max(1, math.round(12 * q)))
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range, light.Shadows = color, 3, 14, false
	light.Parent = anchor
	TweenService:Create(light, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	Debris:AddItem(anchor, 2)
end

task.spawn(function()
	local remote = RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback")
	remote.OnClientEvent:Connect(function(kind, d)
		if kind == "CapsuleCollected" and type(d) == "table" and typeof(d.Position) == "Vector3" then
			local ok, err = pcall(collectedBurst, d.Position, d.CapsuleKind)
			if not ok then warn("[CapsuleDropVFX] " .. tostring(err)) end
		end
	end)
end)

function CapsuleDropVFX.Count(): number
	local n = 0
	for _ in capsules do n += 1 end
	return n
end

-- (Heartbeat e não RenderStepped: só posições e luzes, e assim também roda nos testes do Studio)
RunService.Heartbeat:Connect(update)
task.spawn(function()
	local items = Workspace:WaitForChild("LootItems")
	items.ChildAdded:Connect(function(m)
		local ok, err = pcall(track, m)
		if not ok then warn("[CapsuleDropVFX] " .. tostring(err)) end
	end)
	items.ChildRemoved:Connect(untrack)
	for _, m in items:GetChildren() do pcall(track, m) end
end)

return CapsuleDropVFX
