-- Apresentação dos objetos do mapa (PropService), no estilo do pack (skill roblox-vfx-style: camadas claras + camada ESCURA de contraste,
-- LightInfluence 0, HDR). Só visual: o servidor decide tudo; as cores/tamanhos vêm do próprio objeto.
--   Break    objeto quebrou com golpe (poeira, lascas, cacos, onda)
--   Hit      golpe que ainda não quebrou (poeira leve)
--   Fly      objeto arremessado no ar (rastro, vento, farpas; mais brilho com carga cheia)
--   Impact   o objeto acertou alguém
--   Shatter  o objeto se DESMONTA ao bater (cacos reais com a cor/material do objeto, nuvem, onda, faíscas, clarão)
--   Charge   (automático) energia sendo puxada para o objeto enquanto se segura o botão de arremesso
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local RS = game:GetService("ReplicatedStorage")

local K = require(script.Parent.VFXKit)
local Settings = require(script.Parent.Parent.Settings)
local Props = require(RS.Shared.Config.Props)
local P = K.preset

local PropVFX = {}

local MAX_SHARDS = 140
local liveShards = 0
local rng = Random.new()

local function density(quality: string): number
	return quality == "High" and 1 or 0.45
end

local function rgb255(c: Color3, mul: number, add: number): ColorSequence
	return K.rgb(math.clamp(c.R * 255 * mul + add, 0, 255), math.clamp(c.G * 255 * mul + add, 0, 255), math.clamp(c.B * 255 * mul + add, 0, 255))
end

local METAL = { Metal = true, DiamondPlate = true, CorrugatedMetal = true, Foil = true }

local function materialOf(name: any): Enum.Material
	local ok, m = pcall(function() return (Enum.Material :: any)[name] end)
	return ok and m or Enum.Material.SmoothPlastic
end

-- camada clara de poeira (cor puxada do objeto) ----------------------------------------------------------------------------------
local function dust(att: Attachment, size: number, color: Color3)
	return K.emitter(att, P.DarkSmoke, {
		Color = rgb255(color, 0.7, 60), LightEmission = 0, Brightness = 1.6,
		Size = K.ns(0, size * 0.35, 0.3, size, 1, size * 1.2), Transparency = K.ns(0, 0.35, 1, 1),
		Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new(2, 5), Drag = 3,
	})
end

-- camada ESCURA (contraste: dá volume à nuvem)
local function dustDark(att: Attachment, size: number)
	return K.emitter(att, P.DarkSmoke, {
		Color = K.rgb(24, 20, 18), LightEmission = 0, Brightness = 1,
		Size = K.ns(0, size * 0.3, 0.3, size * 0.85, 1, size), Transparency = K.ns(0, 0.5, 1, 1),
		Lifetime = NumberRange.new(0.7, 1.2), Speed = NumberRange.new(2, 6), Drag = 3, ZOffset = -0.5,
	})
end

local function chips(att: Attachment, color: Color3, size: number)
	local e = K.emitter(att, {
		Texture = K.tex(11187840108), Color = rgb255(color, 1, 0), LightEmission = 0, Brightness = 1.5,
		Size = K.ns(0, size, 1, size * 0.4), Transparency = K.ns(0, 0, 0.7, 0, 1, 1), Lifetime = NumberRange.new(0.5, 1.0),
		Speed = NumberRange.new(10, 22), Acceleration = Vector3.new(0, -45, 0), Drag = 0.5, Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-400, 400), SpreadAngle = Vector2.new(70, 70), EmissionDirection = Enum.NormalId.Front,
	})
	return e
end

-- onda de choque achatada (par: clara + escura) na direção `Front` do anexo
local function ring(att: Attachment, from: number, to: number, dark: boolean)
	return K.emitter(att, P.Ring, {
		Color = dark and K.rgb(0, 0, 0) or K.rgb(236, 228, 214), LightEmission = dark and 0 or 0.2, Brightness = dark and 1 or 2.5,
		EmissionDirection = Enum.NormalId.Front, Size = K.easeOut(from, to, 0), Lifetime = NumberRange.new(0.45),
		ZOffset = dark and 0.9 or 1,
	})
end

local function flash(holder: Part, k: number, tint: Color3, range: number)
	local l = Instance.new("PointLight")
	l.Color = tint
	l.Brightness = 3
	l.Range = range
	l.Parent = holder
	TweenService:Create(l, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
end

-- cacos de verdade (Parts pequenas, com a cor/material de cada peça do objeto): voam, caem no mapa e somem
local function shards(pos: Vector3, normal: Vector3, parts: { any }, k: number, folder: Instance, quality: string, power: number)
	local n = math.floor(math.clamp(k * 3.2, 8, 30) * density(quality) * power)
	n = math.min(n, MAX_SHARDS - liveShards)
	for i = 1, n do
		local src = parts[(i % #parts) + 1]
		local sz = math.clamp(k * 0.07, 0.25, 0.9) * (0.5 + rng:NextNumber())
		local p = Instance.new("Part")
		p.Size = Vector3.new(sz * (0.6 + rng:NextNumber()), sz * (0.4 + rng:NextNumber() * 0.6), sz * (0.6 + rng:NextNumber()))
		p.Color = typeof(src.C) == "Color3" and src.C or Color3.fromRGB(150, 130, 110)
		p.Material = materialOf(src.M)
		p.CanQuery, p.CanTouch, p.CastShadow = false, false, false
		pcall(function() p.CollisionGroup = "Debris" end) -- colide com o mapa, não com os jogadores
		p.CFrame = CFrame.new(pos + Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * k * 0.15)
			* CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28))
		local dir = (normal + Vector3.new(rng:NextNumber(-1, 1) * 0.9, rng:NextNumber(0.2, 1), rng:NextNumber(-1, 1) * 0.9)).Unit
		p.AssemblyLinearVelocity = dir * (12 + rng:NextNumber() * 22 * power)
		p.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-20, 20), rng:NextNumber(-20, 20), rng:NextNumber(-20, 20))
		p.Parent = folder
		liveShards += 1
		p.Destroying:Connect(function() liveShards -= 1 end)
		Debris:AddItem(p, 1.9)
		task.delay(1.2 + rng:NextNumber() * 0.4, function()
			if p.Parent then TweenService:Create(p, TweenInfo.new(0.5), { Transparency = 1 }):Play() end
		end)
	end
end

-- explosão de poeira/lascas/onda no ponto; `big` = quebra, não só um golpe
local function burst(position: Vector3, size: Vector3, color: Color3, normal: Vector3, big: boolean, folder: Instance, quality: string, metal: boolean?)
	local k = math.max(size.X, size.Y, size.Z)
	local holder, att = K.anchor(position + (big and Vector3.zero or Vector3.new(0, size.Y * 0.3, 0)), folder)
	att.CFrame = CFrame.lookAt(Vector3.zero, normal, math.abs(normal.Y) > 0.99 and Vector3.xAxis or Vector3.yAxis)
	local s = math.clamp(k * 0.5, 1.5, 7)
	local counts = {
		[dust(att, s, color)] = big and 8 or 3,
		[dustDark(att, s)] = big and 5 or 2,
		[chips(att, color, math.clamp(k * 0.06, 0.15, 0.5))] = big and 18 or 5,
	}
	if big then
		counts[ring(att, k * 0.4, k * 1.8, false)] = 1
		counts[ring(att, k * 0.4, k * 1.8, true)] = 1
		counts[K.emitter(att, P.Flare, {
			Color = K.rgb(255, 235, 190), Size = K.scaleSize(P.Flare.Size, math.clamp(k / 10 * 0.6, 0.2, 1.2)), Lifetime = NumberRange.new(0.25),
		})] = 1
		if metal then
			counts[K.emitter(att, P.HotSpecks, {
				Color = K.rgb(255, 190, 100), Brightness = 40, Speed = NumberRange.new(20, 45), Lifetime = NumberRange.new(0.3, 0.7),
				Acceleration = Vector3.new(0, -60, 0), EmissionDirection = Enum.NormalId.Front, SpreadAngle = Vector2.new(60, 60),
			})] = 14
		end
		flash(holder, k, Color3.fromRGB(255, 220, 170), math.clamp(k * 2.5, 10, 24))
	end
	K.burst(holder, counts, 2.5, density(quality))
end

function PropVFX.Break(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" then return end
	local size = typeof(d.Size) == "Vector3" and d.Size or Vector3.new(3, 3, 3)
	local color = typeof(d.Color) == "Color3" and d.Color or Color3.fromRGB(150, 130, 110)
	burst(d.Position, size, color, Vector3.yAxis, true, folder, quality, METAL[tostring(d.Material)])
	shards(d.Position, Vector3.yAxis, { { C = color, M = d.Material } }, math.max(size.X, size.Y, size.Z) * 0.6, folder, quality, 0.6)
end

function PropVFX.Hit(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" then return end
	burst(d.Position, typeof(d.Size) == "Vector3" and d.Size or Vector3.new(3, 3, 3), Color3.fromRGB(150, 135, 120), Vector3.yAxis, false, folder, quality)
end

-- o objeto acertou alguém: clarão de impacto no corpo (o desmonte vem em Shatter)
function PropVFX.Impact(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" then return end
	local heavy = d.Class == "Heavy"
	local holder, att = K.anchor(d.Position, folder)
	local s = heavy and 1.6 or 1
	K.burst(holder, {
		[K.emitter(att, P.Impact, { Color = K.rgb(255, 240, 215), LightEmission = 0.5, Brightness = 3, Size = K.easeOut(0, 9 * s, 1.4), EmissionDirection = Enum.NormalId.Top })] = 1,
		[K.emitter(att, P.Flare, { Color = K.rgb(255, 245, 225), Size = K.scaleSize(P.Flare.Size, 0.5 * s), Lifetime = NumberRange.new(0.22) })] = 1,
		[dust(att, 3 * s, Color3.fromRGB(160, 145, 130))] = 5,
		[dustDark(att, 3 * s)] = 3,
	}, 1.5, density(quality))
	flash(holder, 6, Color3.fromRGB(255, 235, 200), 12 * s)
end

-- o objeto se desmonta
function PropVFX.Shatter(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" then return end
	local size = typeof(d.Size) == "Vector3" and d.Size or Vector3.new(3, 3, 3)
	local normal = (typeof(d.Normal) == "Vector3" and d.Normal.Magnitude > 0.1) and d.Normal.Unit or Vector3.yAxis
	local power = d.Class == "Heavy" and 1.5 or (d.Class == "Medium" and 1.15 or 1)
	local parts = (type(d.Parts) == "table" and #d.Parts > 0) and d.Parts or { { C = Color3.fromRGB(150, 130, 110), M = "Plastic" } }
	local color = typeof(parts[1].C) == "Color3" and parts[1].C or Color3.fromRGB(150, 130, 110)
	local k = math.max(size.X, size.Y, size.Z)
	local pos = d.Position
	burst(pos, size * power, color, normal, true, folder, quality, METAL[tostring(parts[1].M)])
	shards(pos, normal, parts, k, folder, quality, power)
end

-- objeto no ar: rastro + vento + farpas, mais brilho quanto maior a carga ------------------------------------------------------------
function PropVFX.Fly(d, folder: Instance, quality: string)
	local model = d.Model
	if typeof(model) ~= "Instance" or not model:IsA("Model") then return end
	if model:GetAttribute("PropState") ~= "Flying" then return end
	local root = model.PrimaryPart
	if not root then
		local best = -1
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") and p.Size.Magnitude > best then best, root = p.Size.Magnitude, p end
		end
	end
	if not root then return end
	local charge = math.clamp(tonumber(d.Charge) or 0, 0, 1)
	local k = math.max(model:GetExtentsSize().X, model:GetExtentsSize().Y, model:GetExtentsSize().Z)
	local dens = density(quality)
	local warm = charge > 0.6

	local mid = Instance.new("Attachment")
	mid.Name = "PropFlyFX"
	mid.Parent = root
	local half = math.clamp(k * 0.3, 0.6, 3)
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, half, 0), Vector3.new(0, -half, 0)
	a0.Name, a1.Name = "PropFlyA", "PropFlyB"
	a0.Parent, a1.Parent = root, root

	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Color = warm and ColorSequence.new(Color3.fromRGB(255, 240, 200), Color3.fromRGB(255, 140, 60)) or ColorSequence.new(Color3.fromRGB(245, 245, 245), Color3.fromRGB(170, 175, 185))
	trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	trail.LightEmission = warm and 1 or 0.45
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Lifetime = 0.28 + 0.22 * charge
	trail.MinLength = 0.05
	trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.05) })
	trail.Parent = root
	-- trilha escura mais curta por baixo (contraste)
	local trailDark = trail:Clone()
	trailDark.Color = ColorSequence.new(Color3.fromRGB(20, 20, 24))
	trailDark.LightEmission = 0
	trailDark.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
	trailDark.Lifetime = trail.Lifetime * 0.7
	trailDark.Parent = root

	local puffs = K.emitter(mid, P.DarkSmoke, {
		Color = K.rgb(205, 205, 210), LightEmission = 0.3, Brightness = 1.2,
		Size = K.ns(0, k * 0.2, 1, k * 0.5), Transparency = K.ns(0, 0.55, 1, 1),
		Lifetime = NumberRange.new(0.3, 0.5), Speed = NumberRange.new(0.5, 2), Drag = 2, LockedToPart = false,
	})
	puffs.Rate = 30 * dens
	puffs.Enabled = true
	local specks = chips(mid, root.Color, math.clamp(k * 0.05, 0.15, 0.4))
	specks.SpreadAngle = Vector2.new(180, 180)
	specks.Speed = NumberRange.new(1, 5)
	specks.Acceleration = Vector3.new(0, -20, 0)
	specks.Lifetime = NumberRange.new(0.35, 0.7)
	specks.Rate = 18 * dens
	specks.Enabled = true

	local stopped = false
	local function stop()
		if stopped then return end
		stopped = true
		trail.Enabled, trailDark.Enabled, puffs.Enabled, specks.Enabled = false, false, false, false
		for _, i in { trail, trailDark, a0, a1, mid } do Debris:AddItem(i, 1.2) end
	end
	model:GetAttributeChangedSignal("PropState"):Connect(function()
		if model:GetAttribute("PropState") ~= "Flying" then stop() end
	end)
	task.delay((tonumber(d.Duration) or 4) + 1, stop)
end

-- Carga: energia puxada para o objeto na mão de quem segura o botão de arremesso ---------------------------------------------------------
local chargeFx: { [Model]: { att: Attachment, em: ParticleEmitter, full: boolean } } = {}

local function carriedRoot(char: Model): BasePart?
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then return nil end
	for _, p in hrp:GetConnectedParts(true) do
		if p:IsA("BasePart") and not p:IsDescendantOf(char) then return p end
	end
	return nil
end

RunService.Heartbeat:Connect(function()
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local at = char and char:GetAttribute("CarryChargeAt")
		local fx = char and chargeFx[char]
		if at and char then
			local c = math.clamp((workspace:GetServerTimeNow() - (at :: number)) / Props.ChargeTime, 0, 1)
			if not fx then
				local root = carriedRoot(char)
				if root then
					local att = Instance.new("Attachment")
					att.Name = "PropChargeFX"
					att.Parent = root
					local em = K.emitter(att, {
						Texture = K.tex(11187840108), Color = K.rgb(255, 235, 170), LightEmission = 1, Brightness = 6,
						Size = K.ns(0, 0.45, 1, 0), Transparency = K.ns(0, 1, 0.3, 0, 1, 0.3), Lifetime = NumberRange.new(0.3, 0.45),
						Speed = NumberRange.new(-8, -4), Shape = Enum.ParticleEmitterShape.Sphere,
						ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface, ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
					})
					em.Enabled = true
					fx = { att = att, em = em, full = false }
					chargeFx[char] = fx
				end
			end
			if fx then
				local dens = density(Settings.EffectsQuality)
				fx.em.Rate = (8 + 70 * c) * dens
				fx.em.Color = ColorSequence.new(Color3.fromRGB(255, 240, 190):Lerp(Color3.fromRGB(255, 110, 50), c))
				if c >= 1 and not fx.full and fx.att.Parent then
					fx.full = true -- força máxima: estalo de energia
					local holder, a = K.anchor(fx.att.WorldPosition, workspace)
					K.burst(holder, {
						[K.emitter(a, P.Ring, { Color = K.rgb(255, 200, 120), Brightness = 8, Size = K.easeOut(1, 7, 0), Lifetime = NumberRange.new(0.35) })] = 1,
						[K.emitter(a, P.Flare, { Color = K.rgb(255, 220, 160), Size = K.scaleSize(P.Flare.Size, 0.25), Lifetime = NumberRange.new(0.2) })] = 1,
					}, 1, dens)
				end
			end
		elseif fx and char then
			fx.em.Enabled = false
			Debris:AddItem(fx.att, 0.6)
			chargeFx[char] = nil
		end
	end
	for char, fx in chargeFx do
		if not char.Parent then
			Debris:AddItem(fx.att, 0)
			chargeFx[char] = nil
		end
	end
end)

return PropVFX
