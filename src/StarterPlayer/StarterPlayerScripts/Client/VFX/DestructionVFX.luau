-- Apresentação da destruição (Server/Destruction). Só visual: o buraco já existe no servidor quando estes eventos chegam.
--   Crumble        blocos arrancados: cacos com física (batem no mapa, não nos jogadores), poeira clara + escura, onda, lascas
--   BuildingShake  o prédio perdeu a sustentação: poeira escorrendo e tremor antes de cair
--   BuildingFall   o topo chegou ao chão: nuvem grande espalhando em volta da base
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local RS = game:GetService("ReplicatedStorage")

local K = require(script.Parent.VFXKit)
local Config = require(RS.Shared.Config.Destruction)
local P = K.preset

local DestructionVFX = {}
local rng = Random.new()
local live = 0

local function density(q: string): number
	return q == "High" and 1 or 0.45
end

local function tint(c: Color3, mul: number, add: number): ColorSequence
	return K.rgb(math.clamp(c.R * 255 * mul + add, 0, 255), math.clamp(c.G * 255 * mul + add, 0, 255), math.clamp(c.B * 255 * mul + add, 0, 255))
end

local shaking = 0
local function shake(pos: Vector3, range: number, power: number, seconds: number)
	local lp = Players.LocalPlayer
	local char = lp and lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or shaking > 0 then return end
	local dist = (root.Position - pos).Magnitude
	if dist > range then return end
	local amp = power * (1 - dist / range)
	local t0 = os.clock()
	shaking += 1
	local last = Vector3.zero
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		if not hum.Parent then conn:Disconnect() shaking -= 1 return end
		local k = t < seconds and amp * (1 - t / seconds) or 0
		local off = Vector3.new(math.noise(t * 22, 0), math.noise(0, t * 22), 0) * k
		hum.CameraOffset += off - last -- soma só a diferença: não briga com quem também usa CameraOffset
		last = off
		if t >= seconds then conn:Disconnect() shaking -= 1 end
	end)
end

local function dust(att: Attachment, size: number, color: Color3, life: number, speed: number)
	return K.emitter(att, P.DarkSmoke, {
		Color = tint(color, 0.55, 95), LightEmission = 0, Brightness = 1.5, Size = K.ns(0, size * 0.35, 0.3, size, 1, size * 1.3),
		Transparency = K.ns(0, 0.3, 0.5, 0.6, 1, 1), Lifetime = NumberRange.new(life * 0.6, life), Speed = NumberRange.new(speed * 0.4, speed), Drag = 3,
	})
end
local function dustDark(att: Attachment, size: number, life: number, speed: number)
	return K.emitter(att, P.DarkSmoke, {
		Color = K.rgb(30, 27, 26), LightEmission = 0, Brightness = 1, Size = K.ns(0, size * 0.3, 0.3, size * 0.85, 1, size),
		Transparency = K.ns(0, 0.5, 1, 1), Lifetime = NumberRange.new(life * 0.7, life), Speed = NumberRange.new(speed * 0.4, speed), Drag = 3, ZOffset = -0.5,
	})
end
local function chips(att: Attachment, color: Color3, size: number, speed: number)
	return K.emitter(att, {
		Texture = K.tex(11187840108), Color = tint(color, 1, 0), LightEmission = 0, Brightness = 1.5, Size = K.ns(0, size, 1, size * 0.4),
		Transparency = K.ns(0, 0, 0.7, 0, 1, 1), Lifetime = NumberRange.new(0.5, 1.1), Speed = NumberRange.new(speed * 0.4, speed),
		Acceleration = Vector3.new(0, -50, 0), Drag = 0.5, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-400, 400),
		SpreadAngle = Vector2.new(60, 60), EmissionDirection = Enum.NormalId.Front,
	})
end
local function ring(att: Attachment, to: number, dark: boolean)
	return K.emitter(att, P.Ring, {
		Color = dark and K.rgb(0, 0, 0) or K.rgb(236, 228, 214), LightEmission = dark and 0 or 0.2, Brightness = dark and 1 or 2.5,
		EmissionDirection = Enum.NormalId.Front, Size = K.easeOut(to * 0.2, to, 0), Lifetime = NumberRange.new(0.4), ZOffset = dark and 0.9 or 1,
	})
end

local function materialOf(name: any): Enum.Material
	local ok, m = pcall(function() return (Enum.Material :: any)[name] end)
	return ok and m or Enum.Material.Concrete
end

-- bloco de verdade no cliente: voa, bate no mapa, para e some encolhendo
local function block(bit: any, center: Vector3, dir: Vector3?, power: number, folder: Instance)
	local s = bit.S :: Vector3
	local p = Instance.new("Part")
	p.Size = Vector3.new(math.clamp(s.X, 0.25, 5), math.clamp(s.Y, 0.25, 5), math.clamp(s.Z, 0.25, 5)) * rng:NextNumber(0.7, 0.95)
	p.Color, p.Material, p.Transparency = bit.C, materialOf(bit.M), bit.T or 0
	p.CanQuery, p.CanTouch, p.CastShadow = false, false, false
	pcall(function() p.CollisionGroup = "Debris" end)
	p.CFrame = CFrame.new(bit.P) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.4, 0.4), rng:NextNumber(-0.4, 0.4))
	local out = bit.P - center
	out = out.Magnitude > 0.1 and out.Unit or Vector3.yAxis
	local v = (dir and dir * 1.3 or Vector3.zero) + out * 0.7 + Vector3.new(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0.25, 0.9), rng:NextNumber(-0.5, 0.5))
	p.AssemblyLinearVelocity = v * power * rng:NextNumber(0.6, 1.1)
	p.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(-12, 12), rng:NextNumber(-12, 12))
	p.Parent = folder
	live += 1
	p.Destroying:Connect(function() live -= 1 end)
	local life = Config.BlockLife * rng:NextNumber(0.7, 1.1)
	Debris:AddItem(p, life + 0.5)
	task.delay(life, function()
		if p.Parent then TweenService:Create(p, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = p.Size * 0.05 }):Play() end
	end)
end

function DestructionVFX.Crumble(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" or type(d.Bits) ~= "table" or #d.Bits == 0 then return end
	local r = math.clamp(tonumber(d.Radius) or 3, 0.5, 30)
	local dir = typeof(d.Direction) == "Vector3" and d.Direction.Magnitude > 0.1 and d.Direction.Unit or nil
	local color = d.Bits[1].C
	local dens = density(quality)
	local holder, att = K.anchor(d.Position, folder)
	if dir then att.CFrame = CFrame.lookAt(Vector3.zero, dir, math.abs(dir.Y) > 0.99 and Vector3.xAxis or Vector3.yAxis) end
	if d.Kind == "Chip" then -- soco leve em parede: só poeira e lascas
		K.burst(holder, { [dust(att, 1.4, color, 0.5, 3)] = 3, [dustDark(att, 1.2, 0.5, 3)] = 1, [chips(att, color, 0.16, 14)] = 6 }, 1.2, dens)
		return
	end
	local budget = Config.LiveBlocks[quality] or Config.LiveBlocks.Low
	local n = math.min(math.ceil(#d.Bits * dens), budget - live)
	local power = math.clamp(14 + r * 3.2, 16, 44) * (d.Kind == "Fall" and 0.5 or 1)
	for i = 1, n do block(d.Bits[i], d.Position, dir, power, folder) end
	local s = math.clamp(r * 0.9, 1.6, 9)
	local counts = {
		[dust(att, s, color, 1.1, 4 + r)] = 9,
		[dustDark(att, s, 1.3, 4 + r)] = 5,
		[chips(att, color, math.clamp(r * 0.06, 0.16, 0.5), 20 + r * 2)] = 18,
	}
	if d.Kind ~= "Fall" then
		counts[ring(att, r * 2.4, false)] = 1
		counts[ring(att, r * 2.4, true)] = 1
		shake(d.Position, 20 + r * 6, math.clamp(r * 0.12, 0.2, 1), 0.3)
	end
	-- vidro: brilho de estilhaço
	for _, b in d.Bits do
		if b.M == "Glass" then
			counts[K.emitter(att, P.HotSpecks, { Color = K.rgb(200, 240, 255), Brightness = 8, Speed = NumberRange.new(10, 28),
				Lifetime = NumberRange.new(0.3, 0.8), Acceleration = Vector3.new(0, -50, 0) })] = 14
			break
		end
	end
	K.burst(holder, counts, 2.6, dens)
end

-- pontos na borda de uma caixa (base do prédio), no espaço do mundo
local function rim(pos: Vector3, rot: CFrame, size: Vector3, i: number, n: number): Vector3
	local a = i / n * math.pi * 2
	local x = math.clamp(math.cos(a) * 1.4, -1, 1) * size.X / 2
	local z = math.clamp(math.sin(a) * 1.4, -1, 1) * size.Z / 2
	return pos + rot:VectorToWorldSpace(Vector3.new(x, 0, z))
end

local DUST = Color3.fromRGB(150, 140, 130)

function DestructionVFX.BuildingShake(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" or typeof(d.Size) ~= "Vector3" then return end
	local rot = typeof(d.Rotation) == "CFrame" and d.Rotation or CFrame.identity
	local n = quality == "High" and 8 or 4
	for i = 1, n do
		local holder, att = K.anchor(rim(d.Position, rot, d.Size, i, n), folder)
		K.burst(holder, { [dust(att, 3, DUST, 1, 5)] = 4, [dustDark(att, 3, 1, 5)] = 2, [chips(att, DUST, 0.3, 8)] = 6 }, 2, density(quality))
	end
	shake(d.Position, 110, 0.7, tonumber(d.Duration) or 0.5)
end

function DestructionVFX.BuildingFall(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" or typeof(d.Size) ~= "Vector3" then return end
	local rot = typeof(d.Rotation) == "CFrame" and d.Rotation or CFrame.identity
	local n = quality == "High" and 12 or 6
	local s = math.clamp(math.max(d.Size.X, d.Size.Z) * 0.35, 6, 18)
	for i = 1, n do
		local pos = rim(d.Position, rot, d.Size, i, n)
		local holder, att = K.anchor(pos + Vector3.new(0, 2, 0), folder)
		local out = pos - d.Position
		out = Vector3.new(out.X, 0, out.Z)
		if out.Magnitude > 0.1 then att.CFrame = CFrame.lookAt(Vector3.zero, out.Unit) end
		local light = dust(att, s, DUST, 2.6, 26)
		light.EmissionDirection, light.SpreadAngle = Enum.NormalId.Front, Vector2.new(30, 30)
		K.burst(holder, { [light] = 6, [dustDark(att, s, 3, 20)] = 4, [chips(att, DUST, 0.6, 40)] = 10 }, 4, density(quality))
	end
	local holder, att = K.anchor(d.Position + Vector3.new(0, 1, 0), folder)
	att.CFrame = CFrame.lookAt(Vector3.zero, Vector3.yAxis, Vector3.xAxis)
	K.burst(holder, { [ring(att, s * 5, false)] = 1, [ring(att, s * 5, true)] = 1 }, 2, 1)
	shake(d.Position, 170, 1.8, 0.8)
end

return DestructionVFX
