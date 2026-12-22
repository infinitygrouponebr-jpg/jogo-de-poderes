-- Esfera Voxel de Fogo: todos os efeitos do poder em cubos (motor em VoxelKit). Só apresentação; dano e alcance são do servidor.
--   CastBuilder   carga na mão + disparo (CastVFX)          Spawn    projétil: chama viva, brasas orbitando, rastro (VFXManager)
--   Impact        explosão no chão, na parede ou no ar      Hit      quem levou dano pega fogo por 1 s
--   OrbStyle      a esfera no chão, a coleta e o brilho ao receber o poder (LootOrbVFX)
local Workspace = game:GetService("Workspace")
local V = require(script.Parent.VoxelKit)

local Fire = {}
local rng = Random.new()
local N = function(a, b) return rng:NextNumber(a, b) end
local TAU = math.pi * 2
local outQuad, outCubic = V.OutQuad, V.OutCubic

-- do mais quente ao mais frio
local HOT, YEL, ORG, RED = V.Tone(255, 250, 214, true), V.Tone(255, 206, 62, true), V.Tone(255, 118, 20, true), V.Tone(228, 40, 14, true)
local EMBER, SMOKE, SMOKE2, ROCK = V.Tone(112, 16, 12), V.Tone(34, 28, 32), V.Tone(70, 60, 64), V.Tone(52, 44, 46)
local LIGHT = Color3.fromRGB(255, 140, 50)

local function heat(h: number)
	return h > 0.84 and HOT or h > 0.62 and YEL or h > 0.38 and ORG or h > 0.18 and RED or h > 0.04 and EMBER or SMOKE
end

-- Chama em pixels: cabeça redonda em -Z e cauda afinando até +Z. Só a casca é desenhada. R e L em pixels.
local function flame(out, R: number, L: number, t: number, seed: number, wild: number)
	local m = math.ceil(R) + 1
	local function profile(z: number): number
		if z < 0 then return R * R > z * z and math.sqrt(R * R - z * z) or -1 end
		return z < L and R * (1 - z / L) ^ 0.75 or -1
	end
	for z = -m, math.ceil(L) do
		local base = profile(z)
		if base < 0 then continue end
		local thin = math.min(profile(z - 1), profile(z + 1), base - 1.15)
		local back = math.max(z, 0) / L
		for x = -m, m do
			for y = -m, m do
				local r = math.sqrt(x * x + y * y)
				if r > base + 1.4 or r < thin - 1.4 then continue end
				local n = math.noise(x * 0.34 + seed, y * 0.34, z * 0.27 - t * 7)
				local grow = n * (1.1 + back * 2.2) * wild
				if r <= base + grow and r > thin + grow then
					table.insert(out, { Vector3.new(x, y, z), 1, heat(0.74 - back * 0.62 + n * 0.7) })
				end
			end
		end
	end
	return out
end

-- brasas girando em volta do eixo Z, cada uma com cauda
local function satellites(out, count: number, radius: number, t: number, tail: number)
	for s = 0, count - 1 do
		for j = 0, tail - 1 do
			local a = t * 13 + s / count * TAU - j * 0.26
			local z = math.sin(t * 5 + s * 2.1) * 2 + j * 0.55
			table.insert(out, { Vector3.new(math.round(math.cos(a) * radius), math.round(math.sin(a) * radius), math.round(z)), j == 0 and 1.5 or 1 - j * 0.12, heat(0.95 - j / tail) })
		end
	end
end

local function basis(pos: Vector3, dir: Vector3): CFrame
	return CFrame.lookAt(pos, pos + dir, math.abs(dir.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis)
end

-- anel perpendicular ao eixo Z da base
local function ring(base: CFrame, count: number, from: number, to: number, life: number, delay: number, push: number, size: number)
	local off = N(0, TAU)
	for i = 0, count - 1 do
		local a = off + i / count * TAU
		V.Voxel(base, HOT, delay, life, function(k)
			local r = from + (to - from) * outCubic(k)
			return Vector3.new(math.cos(a) * r, math.sin(a) * r, -push * outQuad(k)), size * (1 - k * k), heat(0.95 - k * 0.85)
		end)
	end
end

-- faíscas em cone (-Z), com cauda
local function sparks(base: CFrame, count: number, spread: number, dist: number, drop: Vector3)
	for _ = 1, count do
		local a, s = N(0, TAU), N(0, spread)
		local dir = Vector3.new(math.cos(a) * math.sin(s), math.sin(a) * math.sin(s), -math.cos(s))
		local far, life = dist * N(0.5, 1.1), N(0.3, 0.55)
		for j = 0, 2 do
			V.Voxel(base, YEL, j * 0.035, life, function(k)
				return dir * far * outCubic(k) + drop * (k * k), (1.7 - j * 0.45) * (1 - k * k), heat(1 - k * 0.8 - j * 0.2)
			end)
		end
	end
end

-- Carga na mão ------------------------------------------------------------------------------------------------------------
function Fire.CastBuilder(rig, d, _folder)
	local hand = rig.Model:FindFirstChild("Right Arm") or rig.Model:FindFirstChild("RightHand")
	local root = rig.Model:FindFirstChild("HumanoidRootPart")
	if not hand or not root then return nil end
	local low = rig.Lod ~= "Full"
	local G = low and 0.4 or 0.3
	-- a chama fica de pé: +Z do desenho aponta para cima
	local anchor = { Part = hand, Flat = true, Off = CFrame.new() }
	local core = V.Body(anchor, G)
	local circle = V.Body({ Part = root, Flat = true, Off = CFrame.new(0, -2.85, 0) }, 0.3)
	local alpha, t0, seed = 0, os.clock(), N(0, 50)

	V.Tick(function(now)
		if rig.Dead or rig.Released then
			core.Destroy()
			circle.Destroy()
			return false
		end
		local t = now - t0
		local R = 1 + alpha ^ 0.7 * (low and 2.4 or 3.4)
		-- a mão está inclinada pela animação: a bola fica um raio à frente dela
		local tip = hand.CFrame:VectorToWorldSpace(Vector3.new(0, -hand.Size.Y / 2 - 0.2 - R * G, 0))
		anchor.Off = CFrame.new(tip) * CFrame.Angles(-math.pi / 2, 0, 0)
		local list = flame({}, R, R * (1.5 + alpha * 0.6), t, seed, 0.8)
		satellites(list, 3, R + 2, t * (0.7 + alpha), 4)
		core.Set(list)
		-- círculo de pixels no chão, fechando enquanto carrega
		local marks, rad = {}, 11 - alpha * 3
		local count = low and 16 or 32
		for i = 0, count - 1 do
			local a = i / count * TAU + t * 2.2
			if i % 8 == 7 then continue end
			table.insert(marks, { Vector3.new(math.round(math.cos(a) * rad), i % 8 == 3 and 1 or 0, math.round(math.sin(a) * rad)), i % 8 == 3 and 1.5 or 1, heat(alpha * 0.6 + (i % 4) * 0.12) })
		end
		circle.Set(marks)
		if rig.RateK > 0 then
			for _ = 1, low and 1 or 4 do -- energia sugada em espiral para a bola
				local a, y, r0 = N(0, TAU), N(-0.8, 0.9), N(2.6, 4)
				V.Voxel({ Part = hand, Flat = true, Off = CFrame.new(tip) }, RED, 0, 0.32, function(k)
					local r = r0 * (1 - outQuad(k))
					return Vector3.new(math.cos(a + k * 2.6) * r, y * r, math.sin(a + k * 2.6) * r), 0.7 + k * 0.9, heat(0.2 + k * 0.8)
				end)
			end
			if not low then -- brasas subindo do círculo
				local a = N(0, TAU)
				local r = rad * 0.3
				V.Voxel({ Part = root, Flat = true, Off = CFrame.new(0, -2.8, 0) }, ORG, 0, 0.5, function(k)
					return Vector3.new(math.cos(a) * r, k * 3.2, math.sin(a) * r), 1.2 * (1 - k), heat(0.8 - k * 0.6)
				end)
			end
		end
		return true
	end)

	local B = {}
	function B.update(a: number) alpha = a end
	function B.release()
		local dir = typeof(d.Dir) == "Vector3" and d.Dir.Magnitude > 0.01 and d.Dir.Unit or root.CFrame.LookVector
		local pos = hand.Position + anchor.Off.Position
		local base = basis(pos, dir)
		ring(base, low and 12 or 24, 0.6, 4.2, 0.32, 0, 1.2, 1.8)
		ring(base, low and 8 or 16, 0.4, 2.4, 0.3, 0.05, 4, 1.5)
		sparks(base, low and 6 or 14, 0.6, 7, Vector3.new(0, -1.5, 0))
		-- estrela de pixels no disparo
		for i = -6, 6 do
			for axis = 0, 1 do
				local v = axis == 0 and Vector3.new(i, 0, 0) or Vector3.new(0, i, 0)
				V.Voxel(base, HOT, math.abs(i) * 0.008, 0.16, function(k)
					return v * 0.36 * (1 + k * 0.5), 1.8 * (1 - math.abs(i) / 9) * (1 - k * k), heat(1.05 - math.abs(i) * 0.08 - k * 0.5)
				end)
			end
		end
		Fire.Gusts(CFrame.new(root.Position - Vector3.new(0, 2.9, 0)), low and 3 or 5, 9, 5, true)
		V.Light(pos, LIGHT, 7, 16, 0.25)
	end
	return B
end

-- Riscos rente à superfície (plano XZ da base), abrindo em curva. wind = vento claro em vez de fogo
local WIND, WIND2 = V.Tone(255, 236, 214, true), V.Tone(196, 158, 140)
function Fire.Gusts(base: CFrame, gusts: number, trail: number, radius: number, wind: boolean?)
	local off, spin = N(0, TAU), rng:NextInteger(0, 1) * 2 - 1
	for g = 0, gusts - 1 do
		local ang = off + (g + N(-0.2, 0.2)) / gusts * TAU
		local reach, life, lift = radius * N(0.8, 1.1), N(0.42, 0.6), N(0.3, 1.1)
		local gap = V.GRID * 1.15 / (reach * 1.2)
		for j = 0, trail - 1 do
			local f = j / trail
			V.Voxel(base, wind and WIND or HOT, 0, life, function(k)
				local e = outCubic(k) - j * gap * (1 - k ^ 4)
				if e < 0 then return Vector3.zero, 0 end
				local a = ang + e * 0.9 * spin
				local r = 0.8 + (reach - 0.8) * e
				return Vector3.new(math.cos(a) * r, 0.25 + math.sin(math.min(e, 1) * math.pi) * lift, math.sin(a) * r), (2.3 - f * 1.5) * (1 - k ^ 3),
					wind and (f < 0.5 and WIND or WIND2) or heat(1.05 - f * 0.55 - k * 0.6)
			end)
		end
	end
end

-- Projétil ----------------------------------------------------------------------------------------------------------------
-- part é o corpo invisível que o VFXManager move; tudo aqui só o acompanha
function Fire.Spawn(part: BasePart, size: number, quality: string, dir: Vector3)
	local low = quality ~= "High"
	local G = low and 0.55 or 0.38
	part.Transparency = 1
	local token = Instance.new("Attachment") -- some quando o VFXManager devolve a peça: é o sinal de fim
	token.Name = "VoxelToken"
	token.Parent = part
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range = LIGHT, 4, 18
	l.Parent = part
	dir = dir.Unit
	local rot = basis(Vector3.zero, dir)
	local body = V.Body({ Part = part, Flat = true, Off = rot }, G)
	local R = size / 2 / G
	local t0, seed, lastPos, count = os.clock(), N(0, 50), part.Position, 0

	V.Tick(function(now)
		if token.Parent ~= part or not part.Parent then
			body.Destroy()
			return false
		end
		local t = now - t0
		local grow = math.min(1, 0.6 + t * 4)
		local list = flame({}, R * grow, R * 2.9 * grow, t, seed, 1)
		satellites(list, low and 2 or 3, R + 2, t, low and 3 or 5)
		body.Set(list)

		local pos = part.Position
		local seg = pos - lastPos
		count += 1
		for i = 1, low and 3 or 8 do -- rastro: chamas que esfriam e viram fumaça
			local p = lastPos + seg * N(0, 1) - dir * size * 0.6
			local out = (rot * CFrame.Angles(0, 0, N(0, TAU))).RightVector
			local r0, drift, life = N(0, size * 0.34), N(0.3, 1.3), N(0.35, 0.65)
			local big = i % 3 == 0 and 3 or 2
			V.Voxel(CFrame.new(p), ORG, 0, life, function(k)
				return out * (r0 + drift * outQuad(k)) + Vector3.new(0, k * k * 1.6, 0), big * (1 - k ^ 1.6), heat(0.82 - k * 0.95)
			end)
		end
		if not low then
			local side = (rot * CFrame.Angles(0, 0, N(0, TAU))).RightVector
			local p, v0 = lastPos + seg * N(0, 1), N(1.5, 3.5)
			V.Voxel(CFrame.new(p), YEL, 0, 0.8, function(k, s) -- fagulha que cai
				return side * v0 * outQuad(k) - Vector3.new(0, 9 * s * s, 0), 1.3 * (1 - k * k), heat(0.95 - k * 0.7)
			end)
			V.Voxel(CFrame.new(p - dir * size), SMOKE2, 0.12, 0.8, function(k) -- fumaça
				return side * k * 0.8 + Vector3.new(0, k * 2.4, 0), 2.6 * math.sin(math.min(1, k + 0.2) * math.pi), k < 0.4 and SMOKE or SMOKE2
			end)
			if count % 3 == 0 then ring(basis(pos - dir * size * 0.5, dir), 14, size * 0.4, size * 1.05, 0.26, 0, -0.5, 1.2) end
		end
		lastPos = pos
		return true
	end)
end

-- Explosão ----------------------------------------------------------------------------------------------------------------
local blasts = 0
function Fire.Impact(position: Vector3, radius: number, _folder: Instance, quality: string, dir: Vector3?): boolean
	if blasts >= 5 then return true end
	blasts += 1
	task.delay(1.2, function() blasts -= 1 end)
	local low = quality ~= "High" or blasts > 2
	local function n(c: number): number return math.ceil(low and c * 0.45 or c) end
	local d = dir and dir.Magnitude > 0.01 and dir.Unit or -Vector3.yAxis

	-- superfície atingida: a da frente (parede/chão) ou, se acertou alguém, o chão logo abaixo. Nada perto = explosão no ar
	local ignore = {}
	for _, m in Workspace:GetPartBoundsInRadius(position, radius) do
		local c = m:FindFirstAncestorOfClass("Model")
		if c and c:FindFirstChildOfClass("Humanoid") then ignore[c] = true end
	end
	local list = {}
	for c in ignore do table.insert(list, c) end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = list
	local ray = Workspace:Raycast(position - d * 1.5, d * 3.2, params) or Workspace:Raycast(position + Vector3.new(0, 0.5, 0), Vector3.new(0, -5.5, 0), params)
	local normal = ray and ray.Normal or Vector3.yAxis
	local floor = normal.Y > 0.7
	local base: CFrame
	if floor then
		base = CFrame.new(position)
	else
		base = CFrame.fromMatrix(position, normal:Cross(Vector3.yAxis).Unit, normal)
	end
	local ground = ray and base.Rotation + ray.Position or nil
	local gravity = base:VectorToObjectSpace(-Vector3.yAxis)
	local rise = -gravity
	local function outward(): Vector3
		local v = rng:NextUnitVector()
		return ray and Vector3.new(v.X, math.abs(v.Y) * 0.9 + 0.1, v.Z).Unit or v
	end

	-- 1) clarão: bola branca de cubos grandes, dois ou três quadros
	for _ = 1, n(46) do
		local v = rng:NextUnitVector() * N(0.4, 1)
		V.Voxel(base, HOT, 0, 0.13, function(k) return v * (1.2 + k * radius * 0.45), 4.5 * (1 - k * 0.6), k < 0.6 and HOT or YEL end)
	end
	-- 2) corpo da explosão: tufos de cubos que abrem, sobem, esfriam e viram fumaça
	for i = 1, n(16) do
		local v = outward()
		local far, life, up = radius * N(0.35, 0.72), N(0.55, 0.95), N(0.6, 2.6)
		for _ = 1, 8 do
			local o = rng:NextUnitVector() * N(0.3, 1.25)
			local cool, s0 = N(-0.12, 0.12) + o.Y * 0.1, N(2.8, 4.6)
			V.Voxel(base, HOT, i % 3 * 0.02, life, function(k)
				local e = outCubic(k)
				return v * far * e + o * (0.5 + e * 0.8) + rise * up * k * k, s0 * math.min(1, 0.5 + k * 5) * (1 - k ^ 2.4), heat(1.06 - k * 1.25 + cool)
			end)
		end
	end
	-- 3) onda e línguas de fogo na superfície
	if ground then
		local count, off = n(44), N(0, TAU)
		for i = 0, count - 1 do
			local a = off + i / count * TAU
			V.Voxel(ground, YEL, 0.02, 0.42, function(k)
				local r = 0.8 + (radius - 0.8) * outCubic(k)
				return Vector3.new(math.cos(a) * r, 0.3 + math.sin(k * math.pi) * 0.5, math.sin(a) * r), 2.6 * (1 - k * k), heat(1 - k * 0.85)
			end)
		end
		Fire.Gusts(ground, n(8), low and 7 or 11, radius * 1.35)
	else
		for tilt = 0, 1 do ring(base * CFrame.Angles(math.pi / 2 * tilt, 0.5, 0), n(30), 0.8, radius, 0.4, 0.02, 0, 2.2) end
	end
	-- 4) pedaços em brasa, com queda, quique e cauda de fogo
	for _ = 1, n(14) do
		local v = outward()
		local speed, life = N(9, 19), N(0.7, 1.15)
		for j = 0, 2 do
			V.Voxel(base, ROCK, j * 0.045, life, function(k, t)
				local p = v * speed * t * (1 - k * 0.3) + gravity * 24 * t * t
				if ground and p.Y < -0.4 then p = Vector3.new(p.X, -0.4 + math.abs(math.sin(k * 9)) * 0.5 * (1 - k), p.Z) end
				return p, (j == 0 and 2.2 or 1.6 - j * 0.3) * (1 - k ^ 4), j == 0 and (k < 0.25 and ORG or ROCK) or heat(0.8 - k * 0.7 - j * 0.1)
			end)
		end
	end
	-- 5) brasas que sobem devagar
	for _ = 1, n(26) do
		local v, life, sway = outward() * radius * N(0.2, 0.8), N(0.9, 1.7), N(0, TAU)
		V.Voxel(base, YEL, N(0, 0.15), life, function(k)
			return v * outCubic(k) + rise * k * 4.5 + Vector3.new(math.sin(k * 7 + sway) * 0.5, 0, math.cos(k * 6 + sway) * 0.5), 1.3 * (1 - k * k), heat(0.95 - k * 0.8)
		end)
	end
	-- 6) fumaça escura em blocos
	for _ = 1, n(9) do
		local v, life = outward() * radius * N(0.2, 0.5), N(0.9, 1.4)
		for _ = 1, 4 do
			local o = rng:NextUnitVector() * N(0.4, 1.1)
			V.Voxel(base, SMOKE, 0.22, life, function(k)
				return v + o * (1 + k * 0.6) + rise * (1 + k * 5), 4 * math.sin(math.min(1, k * 0.9 + 0.14) * math.pi) ^ 0.7, k < 0.5 and SMOKE or SMOKE2
			end)
		end
	end
	-- 7) marca queimada na superfície e, no chão, foguinhos que ficam acesos
	if ground then
		for _ = 1, n(46) do
			local a, r = N(0, TAU), radius * 0.62 * math.sqrt(N(0, 1))
			local edge, life = r / (radius * 0.62), N(1.7, 2.6)
			V.Voxel(ground, YEL, 0.06, life, function(k)
				return Vector3.new(math.cos(a) * r, -0.12, math.sin(a) * r), 2 * (1 - k ^ 5), heat(0.75 - k * 2.4 * (0.6 + edge))
			end, 0.4)
		end
		if floor then
			for f = 1, n(7) do
				local a, r = f / n(7) * TAU + N(-0.3, 0.3), radius * N(0.25, 0.7)
				local c, life, seed = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), N(1.1, 1.9), N(0, 9)
				for y = 0, 4 do
					V.Voxel(ground, ORG, 0.15 + y * 0.03, life, function(k, t)
						local lick = math.noise(t * 6, y * 0.7, seed)
						return c + Vector3.new(lick * y * 0.28, 0.25 + y * 0.45, math.noise(seed, t * 6, y) * y * 0.28), (2.6 - y * 0.45 + lick) * (1 - k ^ 3), heat(0.98 - y * 0.17 - k * 0.4 + lick * 0.3)
					end)
				end
			end
		end
	end
	V.Light(position + normal, LIGHT, 9, math.clamp(radius * 4, 16, 34), 0.5)
	return true
end

-- Quem levou dano ---------------------------------------------------------------------------------------------------------
local burning: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
function Fire.Hit(d: any, _folder: Instance, quality: string)
	local model = d.Model
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local low = quality ~= "High"
	ring(CFrame.new(root.Position) * CFrame.Angles(math.pi / 2, 0, 0), low and 10 or 20, 0.8, 3.4, 0.3, 0, 0, 1.8)
	local already = burning[model]
	burning[model] = os.clock() + 1
	if already then return end
	local parts = {}
	for _, p in model:GetChildren() do if p:IsA("BasePart") and p ~= root then table.insert(parts, p) end end
	if #parts == 0 then burning[model] = nil return end
	V.Tick(function(now)
		if not model.Parent or now > burning[model] then burning[model] = nil return false end
		for i = 1, low and 2 or 6 do
			local p = parts[rng:NextInteger(1, #parts)]
			local s = p.Size
			-- nasce na superfície da peça, não dentro dela
			local o = Vector3.new(N(-0.5, 0.5) * s.X, N(-0.5, 0.5) * s.Y, (rng:NextInteger(0, 1) - 0.5) * s.Z)
			if i % 2 == 0 then o = Vector3.new((rng:NextInteger(0, 1) - 0.5) * s.X, o.Y, N(-0.5, 0.5) * s.Z) end
			local up, big = N(1, 2.4), N(1.4, 2.8)
			V.Voxel({ Part = p, Flat = true }, YEL, 0, N(0.28, 0.5), function(k)
				return o + Vector3.new(0, up * k, 0), big * (1 - k ^ 1.5), heat(0.92 - k * 0.95)
			end)
		end
		return true
	end)
end

-- Esfera no chão ----------------------------------------------------------------------------------------------------------
Fire.OrbStyle = { Color = Color3.fromRGB(255, 120, 40), Voxel = true }
function Fire.OrbStyle.Build(v, low: boolean)
	local G = low and 0.36 or 0.26
	local body = V.Body({ Part = v.root, Flat = true, Off = CFrame.Angles(-math.pi / 2, 0, 0) }, G)
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range = LIGHT, 1.6, 12
	l.Parent = v.root
	table.insert(v.lights, l)
	local t0, seed, count = os.clock(), N(0, 50), 0
	V.Tick(function(now)
		if not v.base.Parent then body.Destroy() return false end
		if not v.awake then body.Set({}) return true end
		local t = (now - t0) * 0.55 -- queima mais calma que no voo
		local R = 1 / G
		local list = flame({}, R, R * 2, t, seed, 0.9)
		satellites(list, 3, R + 2, t * 0.6, 4)
		body.Set(list)
		count += 1
		if count % (low and 8 or 3) == 0 then
			local a, r, life = N(0, TAU), N(0.3, 1.1), N(0.8, 1.4)
			V.Voxel({ Part = v.root, Flat = true }, YEL, 0, life, function(k)
				return Vector3.new(math.cos(a + k * 2) * r, 0.4 + k * 2.8, math.sin(a + k * 2) * r), 1.3 * (1 - k * k), heat(0.95 - k * 0.8)
			end, G)
		end
		return true
	end)
end

-- segurando F: cubos saem da esfera, passam pela mão e entram no peito
function Fire.OrbStyle.Stream(v, r)
	V.Tick(function()
		if not r.active or not r.hand or not r.hand.Parent or not v.base.Parent then return false end
		for _ = 1, 3 do
			local o, from = rng:NextUnitVector() * N(0.2, 0.7), v.root.Position
			V.Voxel(CFrame.new(), RED, 0, 0.45, function(k)
				local hand, chest = r.hand.WorldPosition, r.chest.WorldPosition
				local p = k < 0.65 and from:Lerp(hand, k / 0.65) or hand:Lerp(chest, (k - 0.65) / 0.35)
				return p + o * math.sin(k * math.pi) + Vector3.new(0, math.sin(k * math.pi) * 0.6, 0), 1.8 - k * 0.8, heat(0.35 + k * 0.6)
			end)
		end
		return true
	end)
end

-- a esfera sumiu (coletada): estoura em cubos
function Fire.OrbStyle.Pickup(position: Vector3)
	for _ = 1, 34 do
		local v, life = rng:NextUnitVector() * N(1.5, 3.6), N(0.3, 0.6)
		V.Voxel(CFrame.new(position), HOT, 0, life, function(k) return v * outCubic(k), 2.4 * (1 - k * k), heat(1.05 - k) end)
	end
end

-- recebeu o poder: espirais de fogo sobem em volta do jogador
function Fire.OrbStyle.Collected(part: BasePart)
	local base = { Part = part, Flat = true, Off = CFrame.new(0, -2.8, 0) }
	for arm = 0, 2 do
		for i = 0, 15 do
			local f = i / 15
			V.Voxel(base, HOT, f * 0.3, 0.45, function(k)
				local a = arm / 3 * TAU + f * 4.5 + k * 2.2
				return Vector3.new(math.cos(a) * (2.3 - f * 0.7), f * 5.4 + k * 0.6, math.sin(a) * (2.3 - f * 0.7)), 2.2 * math.sin(math.min(1, k + 0.25) * math.pi), heat(1.05 - k * 0.8)
			end)
		end
	end
	V.Light(part.Position, LIGHT, 4, 14, 0.7)
end

return Fire
