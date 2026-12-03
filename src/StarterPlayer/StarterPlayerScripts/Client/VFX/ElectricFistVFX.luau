-- Punho Elétrico (estilo do pack, skill roblox-vfx-style): aura de raios presa nas mãos enquanto ativo, faíscas no
-- impacto e arco elétrico em cadeia. Apenas apresentação (o servidor decide dano e alvos).
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local K = require(script.Parent.VFXKit)

local ElectricFistVFX = {}
local BLUE = Color3.fromRGB(80, 170, 255)

local HAND_BOLT = {
	Texture = K.tex(16664675233), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(70, 160, 255), LightEmission = 1, Brightness = 10,
	Size = K.pop(1.2, 3.6, 2, 0.3), Transparency = K.window(0.05, 0.2),
	Lifetime = NumberRange.new(0.16, 0.26), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360),
	Rate = 30, LockedToPart = true, ZOffset = 1,
}
local HAND_CORE = { -- núcleo branco quente
	Texture = K.tex(16664675233), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(225, 240, 255), LightEmission = 1, Brightness = 14,
	Size = K.pop(0.6, 2, 1.1, 0.3), Transparency = K.window(0.05, 0.25),
	Lifetime = NumberRange.new(0.12, 0.2), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360),
	Rate = 16, LockedToPart = true, ZOffset = 1.2,
}
local HAND_SPARK = {
	Texture = K.tex(16676262776), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(170, 220, 255), LightEmission = 1, Brightness = 12,
	Size = K.ns(0, 0.9, 1, 0.4), Transparency = K.window(0.2, 0.7),
	Lifetime = NumberRange.new(0.15, 0.3), Speed = NumberRange.new(3, 9), Drag = 5,
	Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(360, 360), Rate = 22, ZOffset = 2,
}
local HAND_GLOW = {
	Texture = K.tex(8068783649), Color = K.rgb(90, 170, 255), LightEmission = 1, Brightness = 8,
	Size = K.ns(0, 3.4, 1, 2.6), Transparency = K.ns(0, 0.35, 1, 1),
	Lifetime = NumberRange.new(0.12), Speed = NumberRange.new(0), Rate = 20, LockedToPart = true, ZOffset = 0.5,
}
local HIT_BOLT = {
	Texture = K.tex(16664675233), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(60, 150, 255), LightEmission = 1, Brightness = 6,
	Size = K.pop(2, 6, 3, 0.3), Transparency = K.window(0.1, 0.3),
	Lifetime = NumberRange.new(0.25, 0.35), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), ZOffset = 2,
}
local HIT_SPARK = {
	Texture = K.tex(16676262776), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(170, 220, 255), LightEmission = 1, Brightness = 10,
	Size = K.ns(0, 1.6, 1, 0.8), Transparency = K.window(0.2, 0.7),
	Lifetime = NumberRange.new(0.2, 0.4), Speed = NumberRange.new(12, 30), Drag = 5,
	Rotation = NumberRange.new(-360, 360), SpreadAngle = Vector2.new(360, 360), ZOffset = 3,
}
local HIT_INK = {
	Texture = K.tex(16664675233), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(0, 0, 0), LightEmission = -2, Brightness = 2,
	Size = K.pop(2, 5, 3, 0.3), Transparency = K.window(0.1, 0.4, 0.3),
	Lifetime = NumberRange.new(0.25), Speed = NumberRange.new(0), Rotation = NumberRange.new(-360, 360), ZOffset = 1.95,
}

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local okS, Settings = pcall(require, script.Parent.Parent:FindFirstChild("Settings"))
local function currentQuality(): string
	return okS and Settings and Settings.EffectsQuality or "High"
end

local DashP = require(script.Parent.ElectricDashVFX).Presets
local HAND_SCALE = 0.5
local HANDS = { { "RightHand", "Right Arm" }, { "LeftHand", "Left Arm" } }
local active: { [Model]: boolean } = {}
local activeCount = 0 -- auras ligadas ao mesmo tempo (teto: o jogador local sempre entra; os outros respeitam o limite)
local MAX_AURAS = { High = 6, Low = 3 }

local function handPart(model: Model, names): BasePart?
	for _, n in names do
		local p = model:FindFirstChild(n)
		if p and p:IsA("BasePart") then return p end
	end
	return nil
end

local function handAttachment(part: BasePart): Attachment
	local a = Instance.new("Attachment")
	a.Name = "ElectricFistAura"
	-- ponta do braço (R6) ou centro da mão (R15)
	a.Position = if part.Name:find("Arm") then Vector3.new(0, -part.Size.Y / 2 + 0.25, 0) else Vector3.zero
	a.Parent = part
	return a
end

-- mini arco em zigue-zague perto da mão (neon, some em 0.1 s)
local function crackle(part: BasePart, at: Attachment, folder: Instance)
	local p0 = at.WorldPosition
	local dir = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
	if dir.Magnitude < 0.05 then return end
	local p3 = p0 + dir.Unit * (1.2 + math.random() * 1.3)
	local pts = { p0 }
	for i = 1, 2 do
		local t = i / 3
		table.insert(pts, p0:Lerp(p3, t) + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.7)
	end
	table.insert(pts, p3)
	for i = 1, #pts - 1 do
		local q0, q1 = pts[i], pts[i + 1]
		local seg = Instance.new("Part")
		seg.Anchored, seg.CanCollide, seg.CanQuery, seg.CanTouch, seg.CastShadow = true, false, false, false, false
		seg.Material = Enum.Material.Neon
		seg.Color = math.random() < 0.5 and Color3.fromRGB(120, 195, 255) or Color3.fromRGB(230, 245, 255)
		local w = math.random() < 0.5 and 0.16 or 0.1
		seg.Size = Vector3.new(w, w, (q1 - q0).Magnitude)
		seg.CFrame = CFrame.lookAt((q0 + q1) / 2, q1)
		seg.Parent = folder
		Debris:AddItem(seg, 0.1)
	end
end

local function attrActive(model: Model): boolean
	local u = model:GetAttribute("ElectricFistUntil")
	return type(u) == "number" and u > Workspace:GetServerTimeNow()
end

-- liga o efeito nas DUAS mãos enquanto o poder estiver ativo (atributo ElectricFistUntil, hora do servidor) ou até
-- `fallbackUntil` (os.clock) se o atributo não chegou. Uma instância por personagem.
local function ensure(model: Model, fallbackUntil: number?)
	if active[model] then return end
	local quality = currentQuality()
	local low = quality ~= "High"
	local mine = model == game:GetService("Players").LocalPlayer.Character
	if not mine and activeCount >= (low and MAX_AURAS.Low or MAX_AURAS.High) then return end
	local made = {}
	for _, names in HANDS do
		local part = handPart(model, names)
		if part then
			local a = handAttachment(part)
			-- EXATAMENTE as camadas do rastro do punho + dash (ElectricDashVFX.Dash): mesmas texturas, cores, brilho e
			-- curvas; só o tamanho é proporcional à mão. Não ficam presas à mão, então deixam RASTRO quando ela se mexe.
			local P = DashP
			local s = HAND_SCALE
			local k = low and 0.5 or 1
			K.emitter(a, P.BOLT, { Rate = 50 * k, Size = K.pop(2 * s, 6.5 * s, 3 * s, 0.3) })
			K.emitter(a, P.BOLT, { Rate = 25 * k, Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1,
				ZOffset = 0.95, Size = K.pop(2 * s, 6.5 * s, 3 * s, 0.3) })
			K.emitter(a, P.SPARKS, { Rate = 60 * k, Size = K.ns(0, 2.2 * s, 1, 1.4 * s), Speed = NumberRange.new(6 * s, 18 * s) })
			K.emitter(a, P.SPEED_LINES, { Rate = 80 * k, Size = K.ns(0, 0.5 * s, 1, 0.5 * s), Speed = NumberRange.new(30 * s, 90 * s),
				SpreadAngle = Vector2.new(360, 360) })
			K.emitter(a, P.TRAIL_SPECKS, { Rate = 60 * k, Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.4, 0.6 * s, 0.4 * s), NumberSequenceKeypoint.new(1, 0) }), Speed = NumberRange.new(10 * s, 30 * s),
				SpreadAngle = Vector2.new(360, 360) })
			local l = Instance.new("PointLight")
			l.Color, l.Brightness, l.Range = BLUE, 4, 10
			l.Parent = a
			for _, em in a:GetChildren() do
				if em:IsA("ParticleEmitter") then em.Enabled = true end -- os presets do dash vêm desligados
			end
			table.insert(made, { part = part, att = a })
		end
	end
	if #made == 0 then return end
	active[model] = true
	activeCount += 1
	local folder = Workspace:FindFirstChild("VFX") or Workspace
	local nextArc, t0 = 0, os.clock()
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local alive = model.Parent ~= nil
		local on = attrActive(model) or (model:GetAttribute("ElectricFistUntil") == nil and fallbackUntil ~= nil
			and os.clock() < fallbackUntil and os.clock() - t0 < 0.6) -- só cobre o atraso da replicação do atributo
		if not alive or not on then
			conn:Disconnect()
			active[model] = nil
			activeCount = math.max(activeCount - 1, 0)
			for _, h in made do
				for _, e in h.att:GetChildren() do
					if e:IsA("ParticleEmitter") then e.Enabled = false elseif e:IsA("PointLight") then e.Enabled = false end
				end
				Debris:AddItem(h.att, 0.4)
			end
			return
		end

	end)
end

-- evento de ativação (servidor): liga nas duas mãos + pulso
function ElectricFistVFX.Aura(data: any, folder: Instance, quality: string)
	local model = data.Model
	if not model or not model.Parent then return end
	ensure(model, os.clock() + (data.Duration or 6))
	local Dash = require(script.Parent.ElectricDashVFX)
	local root = model:FindFirstChild("HumanoidRootPart")
	local look = root and root.CFrame.LookVector or Vector3.zAxis
	for _, names in HANDS do
		local hand = handPart(model, names)
		if hand then Dash.Burst(hand.Position - hand.CFrame.UpVector * hand.Size.Y * 0.4, look, 3, folder, quality, false) end
	end
end

-- também liga pelo atributo (quem entrou depois / perdeu o evento vê o efeito)
local function watch(model: Model)
	model:GetAttributeChangedSignal("ElectricFistUntil"):Connect(function()
		if attrActive(model) then ensure(model) end
	end)
	if attrActive(model) then ensure(model) end
end
local function watchPlayer(p: Player)
	p.CharacterAdded:Connect(watch)
	if p.Character then watch(p.Character) end
end
Players.PlayerAdded:Connect(watchPlayer)
for _, p in Players:GetPlayers() do watchPlayer(p) end

function ElectricFistVFX.Hit(data: any, folder: Instance, quality: string)
	local pos = data.Position
	if typeof(pos) ~= "Vector3" then return end
	local density = quality ~= "High" and 0.5 or 1
	local s = data.Strong and 1.4 or 1
	local holder, att = K.anchor(pos, folder)
	local counts = {}
	counts[K.emitter(att, HIT_INK, { Size = K.scaleSize(HIT_INK.Size, s) })] = 1
	counts[K.emitter(att, HIT_BOLT, { Size = K.scaleSize(HIT_BOLT.Size, s) })] = data.Strong and 3 or 2
	counts[K.emitter(att, HIT_SPARK)] = math.floor((data.Strong and 22 or 12) * density)
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range = BLUE, 6 * s, 12 * s
	l.Parent = att
	TweenService:Create(l, TweenInfo.new(0.35), { Brightness = 0 }):Play()
	K.burst(holder, counts, 0.8, 1)
end

-- arco elétrico em zigue-zague entre dois pontos
function ElectricFistVFX.Chain(data: any, folder: Instance, quality: string)
	local a, b = data.From, data.To
	if typeof(a) ~= "Vector3" or typeof(b) ~= "Vector3" then return end
	local segs = 7
	local points = { a }
	local dir = b - a
	local side = dir:Cross(Vector3.yAxis)
	side = if side.Magnitude > 0.01 then side.Unit else Vector3.xAxis
	for i = 1, segs - 1 do
		local t = i / segs
		local off = side * (math.random() - 0.5) * 2.2 + Vector3.new(0, (math.random() - 0.5) * 2.2, 0)
		table.insert(points, a + dir * t + off)
	end
	table.insert(points, b)
	for pass = 1, 2 do
		for i = 1, #points - 1 do
			local p0, p1 = points[i], points[i + 1]
			local p = Instance.new("Part")
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
			p.Material = Enum.Material.Neon
			p.Color = pass == 1 and Color3.fromRGB(70, 160, 255) or Color3.fromRGB(225, 240, 255)
			local w = pass == 1 and 0.45 or 0.18
			p.Size = Vector3.new(w, w, (p1 - p0).Magnitude)
			p.CFrame = CFrame.lookAt((p0 + p1) / 2, p1)
			p.Transparency = pass == 1 and 0.25 or 0
			p.Parent = folder
			TweenService:Create(p, TweenInfo.new(0.28), { Transparency = 1, Size = p.Size * Vector3.new(0.3, 0.3, 1) }):Play()
			Debris:AddItem(p, 0.3)
		end
	end
end

return ElectricFistVFX
