-- Celular: o botão de GOLPE vira também um ANALÓGICO de mira. Segurando o botão, o lugar do dedo em relação a onde ele tocou
-- é a direção: dedo para a direita = câmera, corpo e mira viram para a direita e CONTINUAM girando enquanto o dedo ficar ali;
-- quanto mais longe do ponto de toque, mais rápido; de volta ao ponto de toque, para. Soltar bate como antes.
--
--   • O toque nasce no botão, então o Roblox não o entrega à câmera padrão. O giro entra na PRÓPRIA câmera padrão: o
--     CameraInput.getRotation(dt) do PlayerModule (o que a ClassicCamera lê todo quadro, em radianos: x vira para a direita, y olha
--     para baixo) é embrulhado uma vez e soma o giro do analógico. Assim a câmera usa os mesmos limites de inclinação, zoom e
--     colisão de sempre. (Não dá para girar mexendo no CFrame da câmera: a câmera padrão desfaz o giro no mesmo quadro; nem pela ação
--     CameraRotationAction:Fire, cujo giro não é proporcional ao valor.)
--   • Só vira "mira" depois que o dedo sai DEAD_ZONE px do ponto de toque (um toque normal, com a tremida do dedo, não mexe em nada).
--   • Enquanto mira (e FACE_AFTER s depois de soltar), o corpo vira para onde a câmera olha: o servidor acerta o golpe na direção
--     do corpo (MeleeService usa o LookVector do personagem) e os poderes usam o centro da câmera. Quem está com a mira travada
--     (Shift Lock/botão MIRA) já olha para a câmera e não é tocado; o AutoRotate é devolvido ao terminar.
-- Só apresentação/entrada: nada aqui decide dano; o servidor continua validando o golpe como antes.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local StarterPlayer = game:GetService("StarterPlayer")

local player = Players.LocalPlayer

local AttackAim = {}

local DEAD_ZONE = 12        -- px do ponto de toque até começar a mirar
local FULL_RADIUS = 80      -- px do ponto de toque em que o giro chega à velocidade máxima
local YAW_RATE = 210        -- graus por segundo na velocidade máxima (giro de lado)
local PITCH_RATE = 110      -- graus por segundo na velocidade máxima (para cima e para baixo)
local CURVE = 1.6           -- >1: perto do centro gira devagar (mira fina), na borda gira rápido
local FACE_AFTER = 0.5      -- s virado para a câmera depois de soltar (o golpe sai um pouco depois do toque)
local TURN_RATE = 20        -- quanto mais alto, mais rápido o corpo vira

local tracked: InputObject? = nil
local origin = Vector2.zero  -- onde o dedo tocou (o "centro" do analógico)
local fingerPos = Vector2.zero -- onde o dedo está agora
local rebase = false        -- mouse: o 1º movimento redefine o ponto de toque (o emulador do Studio entrega o arrasto num espaço de coordenadas diferente do clique)
local dragging = false

local faceUntil = 0
local faceHum: Humanoid? = nil

-- giro do analógico neste quadro, em radianos, no formato do CameraInput.getRotation (x: direita, y: baixo)
local function analogRotation(dt: number): Vector2
	if not (tracked and dragging) then return Vector2.zero end
	local off = fingerPos - origin
	local mag = off.Magnitude
	if mag <= DEAD_ZONE then return Vector2.zero end
	local k = math.clamp((mag - DEAD_ZONE) / (FULL_RADIUS - DEAD_ZONE), 0, 1) ^ CURVE
	local dir = off / mag
	return Vector2.new(dir.X * k * math.rad(YAW_RATE) * dt, dir.Y * k * math.rad(PITCH_RATE) * dt)
end

local patched = false
local warned = false
local function patchCamera()
	if patched then return end
	local ps = player:FindFirstChild("PlayerScripts")
	local pm = (ps and ps:FindFirstChild("PlayerModule")) or StarterPlayer:FindFirstChild("PlayerModule")
	local cm = pm and pm:FindFirstChild("CameraModule")
	local ci = cm and cm:FindFirstChild("CameraInput")
	local ok, mod = false, nil
	if ci and ci:IsA("ModuleScript") then ok, mod = pcall(require, ci) end
	if ok and type(mod) == "table" and type(mod.getRotation) == "function" then
		local orig = mod.getRotation
		local wrapped = pcall(function()
			mod.getRotation = function(dt, ...)
				return orig(dt, ...) + analogRotation(dt)
			end
		end)
		patched = wrapped
	end
	if not patched and not warned then
		warned = true
		warn("[AttackAim] CameraInput.getRotation não encontrado: arrastar o botão de golpe não gira a câmera")
	end
end

local function stopFacing()
	if faceHum then
		if faceHum.Parent then faceHum.AutoRotate = true end
		faceHum = nil
	end
	faceUntil = 0
end

function AttackAim.Begin(input: InputObject)
	if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
	if tracked then return end
	patchCamera()
	tracked, dragging = input, false
	origin = Vector2.new(input.Position.X, input.Position.Y)
	fingerPos = origin
	rebase = input.UserInputType == Enum.UserInputType.MouseButton1
end

function AttackAim.End(input: InputObject?)
	if not tracked then return end
	if input and input ~= tracked
		and not (input.UserInputType == Enum.UserInputType.MouseButton1 and tracked.UserInputType == Enum.UserInputType.MouseButton1) then
		return
	end
	tracked = nil
	if dragging then
		faceUntil = os.clock() + FACE_AFTER
	end
	dragging = false
end

-- true depois que o dedo passou da zona morta (o botão usa isso para não disparar o golpe pesado no meio da mira)
function AttackAim.IsDragging(): boolean
	return dragging
end

UserInputService.InputChanged:Connect(function(io: InputObject)
	-- toque: o próprio InputObject do dedo muda; mouse (emulador/tela de toque com mouse): o botão fica apertado e o movimento vem como MouseMovement
	-- (o emulador do Studio às vezes entrega o arrasto como Touch)
	local mine = tracked ~= nil and (io == tracked
		or (tracked.UserInputType == Enum.UserInputType.MouseButton1
			and (io.UserInputType == Enum.UserInputType.MouseMovement or io.UserInputType == Enum.UserInputType.Touch)))
	if mine then
		fingerPos = Vector2.new(io.Position.X, io.Position.Y)
		if rebase then
			rebase = false
			origin = fingerPos
		end
		if not dragging and (fingerPos - origin).Magnitude >= DEAD_ZONE then dragging = true end
	end
end)

RunService:BindToRenderStep("AttackAim", Enum.RenderPriority.Camera.Value - 1, function(dt: number)
	-- corpo para onde a câmera olha: durante a mira e um instante depois de soltar
	local now = os.clock()
	local wantFace = dragging or now < faceUntil
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if wantFace and hum and root and hum.Health > 0 then
		local locked = player:GetAttribute("ShiftLocked") == true and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		if not locked then
			local cam = workspace.CurrentCamera
			local look = cam and cam.CFrame.LookVector
			if look and (look.X * look.X + look.Z * look.Z) > 0.01 then
				if not faceHum and hum.AutoRotate then
					faceHum = hum
					hum.AutoRotate = false
				end
				if faceHum == hum then
					local target = CFrame.lookAt(Vector3.zero, Vector3.new(look.X, 0, look.Z))
					root.CFrame = CFrame.new(root.Position) * root.CFrame.Rotation:Lerp(target, math.clamp(dt * TURN_RATE, 0, 1))
				end
			end
		end
	elseif faceHum then
		stopFacing()
	end
end)

-- o jogador morreu/trocou de personagem no meio da mira: solta tudo
player.CharacterRemoving:Connect(function()
	tracked, dragging = nil, false
	faceHum = nil
	faceUntil = 0
end)

return AttackAim
