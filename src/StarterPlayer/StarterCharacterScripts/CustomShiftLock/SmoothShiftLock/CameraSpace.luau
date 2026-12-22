-- Câmera em lugar apertado (corredor, beco, interior, escada), mantendo o estilo do jogo: por cima do ombro direito, com o deslocamento do
-- SmoothShiftLock. A cada quadro:
--   1. OMBRO     o deslocamento lateral só vai até onde há espaço. Encostado numa parede à direita, encolhe; se a esquerda estiver livre
--                (só com a mira travada), passa para o ombro esquerdo e volta quando o direito liberar.
--   2. DISTÂNCIA a câmera nunca atravessa parede/teto: aproxima na hora e, quando o espaço abre, recua suave (sem pulo).
--   3. CORPO     muito perto, a câmera sobe um pouco (se houver teto livre) e o personagem some aos poucos para não tapar a visão.
-- Só cliente e só visual. Não mexe em câmera Scriptable (queda, cenas).
local Workspace = game:GetService("Workspace")

local RADIUS = 0.45        -- folga entre a câmera e a parede
local MARGIN = 0.15
local RECOVER = 5          -- velocidade com que recua quando abre espaço
local SIDE_IN, SIDE_OUT = 18, 7 -- encolher o ombro é rápido; voltar é suave
local SWAP_NEED = 0.55     -- fração do ombro livre abaixo da qual procura o outro lado
local SWAP_HOLD = 0.35     -- s que a situação tem de durar para trocar (sem ficar piscando em porta)
local FADE_START, FADE_END = 4, 2.2 -- distância câmera-cabeça em que o corpo começa a sumir / some
local MAX_FADE = 0.97
local LIFT, LIFT_FROM, LIFT_FULL = 0.9, 4.5, 2 -- colada no corpo, a câmera sobe até LIFT studs para olhar por cima do ombro

local CameraSpace = {}
CameraSpace.__index = CameraSpace

function CameraSpace.new(character: Model)
	local self = setmetatable({}, CameraSpace)
	self.Character = character
	self.Dist = nil      -- distância mostrada (nil = ainda não mediu)
	self.Side = 0        -- deslocamento lateral mostrado
	self.Lift = 0
	self.Shoulder = 1    -- 1 = direito, -1 = esquerdo
	self.SwapT = 0
	self.Faded = false
	self.Params = RaycastParams.new()
	self.Params.FilterType = Enum.RaycastFilterType.Exclude
	self.Params.RespectCanCollide = true
	return self
end

-- distância livre de `from` na direção `dir` (até `max`), ignorando corpos, entulho/objetos na mão e coisas transparentes
function CameraSpace:_free(from: Vector3, dir: Vector3, max: number): number
	if max <= 0.01 then return 0 end
	local ignore = { self.Character, Workspace.CurrentCamera }
	for _ = 1, 6 do
		self.Params.FilterDescendantsInstances = ignore
		local hit = Workspace:Spherecast(from, RADIUS, dir * max, self.Params)
		if not hit then return max end
		local p = hit.Instance
		local model = p:FindFirstAncestorOfClass("Model")
		if model and (model:FindFirstChildOfClass("Humanoid") or model:GetAttribute("PropState") == "Held") then
			table.insert(ignore, model)
		elseif p ~= Workspace.Terrain and p.Transparency >= 0.25 then
			table.insert(ignore, p)
		else
			return math.max(hit.Distance - MARGIN, 0)
		end
	end
	return max
end

local function ease(a: number, b: number, speed: number, dt: number): number
	return a + (b - a) * (1 - math.exp(-speed * dt))
end

function CameraSpace:_fade(d: number)
	local k = math.clamp((FADE_START - d) / (FADE_START - FADE_END), 0, 1) * MAX_FADE
	if k <= 0.01 and not self.Faded then return end
	self.Faded = k > 0.01
	for _, p in self.Character:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
			p.LocalTransparencyModifier = k
		end
	end
end

-- `offset` = deslocamento do ombro pedido agora (já com a mola do SmoothShiftLock); `locked` = mira travada
function CameraSpace:Apply(camera: Camera, offset: Vector3, head: BasePart, locked: boolean, dt: number)
	local cf = camera.CFrame
	if camera.CameraType ~= Enum.CameraType.Custom then
		self.Dist, self.Side, self.Lift = nil, 0, 0
		if self.Faded then self:_fade(math.huge) end
		camera.CFrame = cf * CFrame.new(offset)
		return
	end
	dt = math.min(dt, 0.1)
	local focus = camera.Focus.Position
	local base = (cf.Position - focus).Magnitude
	local right, up, back = cf.RightVector, cf.UpVector, -cf.LookVector

	-- 1. ombro
	local want = math.abs(offset.X)
	local side = 0
	if want > 0.02 then
		local r = self:_free(focus, right, want)
		local mine = if self.Shoulder == 1 then r else self:_free(focus, -right, want)
		local swap = false
		if locked and want > 1 then
			if self.Shoulder == 1 then
				swap = r < want * SWAP_NEED and self:_free(focus, -right, want) > want * 0.9
			else
				swap = r > want * 0.9
			end
		elseif self.Shoulder == -1 then
			self.Shoulder, mine = 1, r
		end
		self.SwapT = if swap then self.SwapT + dt else 0
		if self.SwapT > SWAP_HOLD then
			self.SwapT = 0
			self.Shoulder = -self.Shoulder
			mine = self:_free(focus, right * self.Shoulder, want)
		end
		side = math.min(mine, want) * self.Shoulder
	else
		self.Shoulder, self.SwapT = 1, 0
	end
	local shrinking = math.abs(side) < math.abs(self.Side) and side * self.Side >= 0
	self.Side = ease(self.Side, side, if shrinking then SIDE_IN else SIDE_OUT, dt)
	local pivot = focus + right * self.Side + up * offset.Y
	local lift = math.clamp((LIFT_FROM - math.min(self.Dist or base, base)) / (LIFT_FROM - LIFT_FULL), 0, 1) * LIFT
	if base < 1.5 then lift = 0 end -- zoom de primeira pessoa
	self.Lift = ease(self.Lift, lift, RECOVER, dt)
	if self.Lift > 0.01 then
		self.Lift = self:_free(pivot, Vector3.yAxis, self.Lift)
		pivot += Vector3.yAxis * self.Lift
	end

	-- 2. distância: `base` já vem do zoom do jogador (e do corte do Roblox); aqui conta o caminho real, com o ombro
	local room = self:_free(pivot, back, base)
	if not self.Dist or room < self.Dist then
		self.Dist = room
	else
		self.Dist = ease(self.Dist, room, RECOVER, dt)
		if room - self.Dist < 0.02 then self.Dist = room end
	end
	local pos = pivot + back * self.Dist
	camera.CFrame = CFrame.new(pos) * cf.Rotation

	-- 3. corpo
	self:_fade((pos - head.Position).Magnitude)
end

function CameraSpace:Destroy()
	if self.Faded and self.Character.Parent then self:_fade(math.huge) end
end

return CameraSpace
