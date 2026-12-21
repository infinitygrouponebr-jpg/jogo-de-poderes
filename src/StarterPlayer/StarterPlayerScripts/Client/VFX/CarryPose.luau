-- Poses dos braços (R6) de quem carrega e arremessa objetos (PropService), SEM animações publicadas: cada braço é apontado por
-- geometria (IK simples) para o ponto onde a mão segura o objeto. Os atributos do personagem (Carry, CarryThrow, CarrySize,
-- CarryOffset) vêm do servidor e valem para TODOS os jogadores (cada cliente desenha o braço dos outros).
--   segurar: de acordo com o tipo (OneHand / TwoHands / TwoHandsLow / Overhead); o peso entra e sai suave
--   arremessar (evento PropThrow): sequência de poses por estilo (Overhand, Push, Underhand, Heave) com preparo, soltura e seguimento
-- Técnica: motor.C0 = C0orig * (pose mesclada) * Transform^-1; assim a pose vale mesmo com as animações de andar mexendo no braço.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local CarryPose = {}

local ARM = 1.9        -- alcance do braço R6 (studs, do ombro à mão)
local THROW_TAIL = 0.3 -- tempo depois da soltura (seguimento)

type ArmState = { motor: Motor6D, c0: CFrame, c1: CFrame }
type State = { w: number, arms: { [string]: ArmState }, size: Vector3, off: Vector3, style: string, throwStyle: string?, throw: { start: number, windup: number, style: string }? }
local states: { [Model]: State } = {}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function rotFromTo(a: Vector3, b: Vector3): CFrame
	local dot = math.clamp(a:Dot(b), -1, 1)
	if dot > 0.99999 then return CFrame.identity end
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-4 then
		axis = a:Cross(Vector3.xAxis)
		if axis.Magnitude < 1e-4 then axis = a:Cross(Vector3.zAxis) end
	end
	return CFrame.fromAxisAngle(axis.Unit, math.acos(dot))
end

-- onde cada mão segura (espaço do tronco). nil = braço livre
local function holdTargets(style: string, size: Vector3, off: Vector3): (Vector3?, Vector3?)
	local wide = math.max(size.X, size.Z)
	local hx = math.clamp(wide / 2, 0.8, 1.5)
	local z = math.clamp(off.Z + wide / 2, -2.0, -0.7)
	if style == "OneHand" then
		return Vector3.new(1.3, off.Y - 0.1, z), nil
	elseif style == "TwoHandsLow" then
		local y = off.Y - size.Y / 2 + 0.3
		return Vector3.new(hx, y, z), Vector3.new(-hx, y, z)
	elseif style == "Overhead" then
		return Vector3.new(1.0, 2.5, off.Z), Vector3.new(-1.0, 2.5, off.Z)
	end
	return Vector3.new(hx, off.Y, z), Vector3.new(-hx, off.Y, z) -- TwoHands
end

-- sequências do arremesso: { tempo relativo ao fim do preparo (s), alvo da mão direita, alvo da esquerda }
-- (tempo negativo = durante o preparo; os valores são absolutos, no espaço do tronco; nil = usa a posição de segurar)
local function throwKeys(style: string, windup: number, holdR: Vector3?, holdL: Vector3?)
	local W = -windup
	if style == "Overhand" then
		return {
			{ W, holdR, nil }, { 0, Vector3.new(1.3, 2.4, 1.0), nil },
			{ 0.12, Vector3.new(0.8, 1.7, -2.0), nil }, { 0.3, Vector3.new(0.6, 0.8, -1.5), nil },
		}
	elseif style == "Push" then
		return {
			{ W, holdR, holdL }, { 0, Vector3.new(0.6, 0.6, -0.5), Vector3.new(-0.6, 0.6, -0.5) },
			{ 0.12, Vector3.new(0.7, 0.9, -2.0), Vector3.new(-0.7, 0.9, -2.0) }, { 0.3, Vector3.new(0.9, 0.2, -1.2), Vector3.new(-0.9, 0.2, -1.2) },
		}
	elseif style == "Underhand" then
		return {
			{ W, holdR, holdL }, { 0, Vector3.new(0.9, -0.8, 0.6), Vector3.new(-0.9, -0.8, 0.6) },
			{ 0.14, Vector3.new(0.8, -0.2, -2.0), Vector3.new(-0.8, -0.2, -2.0) }, { 0.3, Vector3.new(0.9, -0.4, -1.2), Vector3.new(-0.9, -0.4, -1.2) },
		}
	end
	-- Heave: por cima da cabeça, para trás e para a frente e para baixo
	return {
		{ W, holdR, holdL }, { 0, Vector3.new(0.9, 3.0, 1.0), Vector3.new(-0.9, 3.0, 1.0) },
		{ 0.14, Vector3.new(0.9, 1.3, -2.0), Vector3.new(-0.9, 1.3, -2.0) }, { 0.3, Vector3.new(0.9, 0.5, -1.4), Vector3.new(-0.9, 0.5, -1.4) },
	}
end

local function sample(keys, t: number, slot: number, fallback: Vector3?): Vector3?
	local prev = keys[1]
	if t <= prev[1] then return prev[slot + 1] or fallback end
	for i = 2, #keys do
		local k = keys[i]
		if t <= k[1] then
			local a, b = prev[slot + 1] or fallback, k[slot + 1] or fallback
			if not a or not b then return b or a end
			return a:Lerp(b, smooth((t - prev[1]) / (k[1] - prev[1])))
		end
		prev = k
	end
	return prev[slot + 1] or fallback
end

local function getState(char: Model): State?
	local st = states[char]
	if st then return st end
	local torso = char:FindFirstChild("Torso")
	local r = torso and torso:FindFirstChild("Right Shoulder") :: Motor6D?
	local l = torso and torso:FindFirstChild("Left Shoulder") :: Motor6D?
	if not r or not l then return nil end -- só R6
	st = {
		w = 0, size = Vector3.one, off = Vector3.new(0, 0, -2), style = "TwoHands",
		arms = { R = { motor = r, c0 = r.C0, c1 = r.C1 }, L = { motor = l, c0 = l.C0, c1 = l.C1 } },
	}
	states[char] = st
	char.AncestryChanged:Connect(function() if not char:IsDescendantOf(game) then states[char] = nil end end)
	return st
end

local function apply(arm: ArmState, target: Vector3?, w: number)
	local x = arm.motor.Transform
	local want = x
	if target and w > 0.001 then
		local shoulder = arm.c0.Position
		local v = target - shoulder
		if v.Magnitude > 0.05 then
			local u = arm.c0.Rotation:Inverse() * v.Unit
			local down = arm.c1.Rotation:Inverse() * Vector3.new(0, -1, 0)
			want = x:Lerp(rotFromTo(down, u), w)
		end
	end
	arm.motor.C0 = arm.c0 * want * x:Inverse()
end

local function step(dt: number)
	local now = os.clock()
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		if char then
			local style = char:GetAttribute("Carry")
			local st = states[char]
			if style or st then
				st = st or getState(char)
				if st then
					if style then
						st.style = style :: string
						st.throwStyle = char:GetAttribute("CarryThrow") :: string?
						st.size = (char:GetAttribute("CarrySize") :: Vector3?) or st.size
						st.off = (char:GetAttribute("CarryOffset") :: Vector3?) or st.off
					end
					local th = st.throw
					if th and now - th.start > th.windup + THROW_TAIL then th = nil st.throw = nil end
					local want = (style ~= nil or th ~= nil) and 1 or 0
					st.w += (want - st.w) * math.min(dt * 12, 1)
					local hr, hl = holdTargets(st.style, st.size, st.off)
					-- leve balanço de respiração/passo
					local sway = math.sin(now * 6) * 0.04
					local tr, tl = hr, hl
					if tr then tr += Vector3.new(0, sway, 0) end
					if tl then tl += Vector3.new(0, sway, 0) end
					if th then
						local keys = throwKeys(th.style, th.windup, hr, hl)
						local t = (now - th.start) - th.windup -- 0 = soltura
						tr, tl = sample(keys, t, 1, hr), sample(keys, t, 2, hl)
					end
					apply(st.arms.R, tr, st.w)
					apply(st.arms.L, tl, st.w)
					if st.w < 0.002 and not style and not th then
						st.arms.R.motor.C0, st.arms.L.motor.C0 = st.arms.R.c0, st.arms.L.c0
						states[char] = nil
					end
				end
			end
		end
	end
end

-- o servidor começou um arremesso (PropThrow: Model = personagem, Style, Duration = preparo)
function CarryPose.Throw(d)
	local char = d.Model
	if typeof(char) ~= "Instance" or not char:IsA("Model") then return end
	local st = getState(char)
	if not st then return end
	st.throw = { start = os.clock(), windup = tonumber(d.Duration) or 0.3, style = tostring(d.Style or "Push") }
end

RunService:BindToRenderStep("PropCarryPose", Enum.RenderPriority.Last.Value, step)

return CarryPose
