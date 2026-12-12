-- Celular: segurar o botão de GOLPE e ARRASTAR o dedo gira a câmera (o mesmo dedo bate e mira, sem soltar o botão).
--
--   • O toque nasce no botão, então o Roblox não o entrega à câmera padrão. Aqui o movimento do dedo (a posição do mesmo
--     InputObject, comparada a cada mudança) vira giro da câmera: antes da câmera padrão de cada quadro (RenderPriority.Camera - 1)
--     o CFrame da câmera é girado em torno do ponto focal (Camera.Focus), e a câmera padrão continua dali (ela parte do CFrame
--     atual). Dedo para a direita = vira para a direita; dedo para baixo = olha para baixo (igual ao mouse), inclinação limitada.
--     (Tentei antes empurrar o giro pela ação CameraRotationAction:Fire do PlayerModule, mas o giro resultante não é
--     proporcional ao valor — 50 durante 10 quadros girou 141°, durante 30 quadros 57° — então não dá para calibrar.)
--   • Só vira "mira" depois de arrastar DEAD_ZONE px (um toque normal, com a tremida natural do dedo, não mexe em nada).
--   • Enquanto mira (e FACE_AFTER s depois de soltar), o corpo vira para onde a câmera olha: o servidor acerta o golpe na direção
--     do corpo (MeleeService usa o LookVector do personagem). Quem está com a mira travada (Shift Lock/botão MIRA) já olha para
--     a câmera e não é tocado; o AutoRotate é devolvido ao terminar.
-- Só apresentação/entrada: nada aqui decide dano; o servidor continua validando o golpe como antes.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

local AttackAim = {}

local DEAD_ZONE = 10        -- px de arrasto até começar a mirar
local DEG_PER_PX = 0.35     -- graus de câmera por pixel arrastado
local MAX_PITCH = 75        -- inclinação máxima da câmera (graus, para cima e para baixo)
local MAX_STEP = 60         -- teto de giro num quadro (graus): um quadro longo não pode virar a câmera de uma vez
local FACE_AFTER = 0.5      -- s virado para a câmera depois de soltar (o golpe sai um pouco depois do toque)
local TURN_RATE = 20        -- quanto mais alto, mais rápido o corpo vira

local tracked: InputObject? = nil
local moved = 0             -- total arrastado (px)
local pending = Vector2.zero -- arrasto ainda não aplicado
local lastPos = Vector2.zero -- última posição do dedo (o arrasto sai da diferença de posição: o Delta do evento nem sempre vem preenchido)
local dragging = false

local faceUntil = 0
local faceHum: Humanoid? = nil

-- gira a câmera: yaw em torno do eixo Y do mundo e pitch em torno do eixo direito da câmera, ambos em torno do ponto focal
local function rotateCamera(yawDeg: number, pitchDeg: number)
	local cam = workspace.CurrentCamera
	if not cam then return end
	local cf = cam.CFrame
	local look = cf.LookVector
	local curPitch = math.deg(math.asin(math.clamp(look.Y, -1, 1)))
	pitchDeg = math.clamp(curPitch + pitchDeg, -MAX_PITCH, MAX_PITCH) - curPitch
	local focus = cam.Focus.Position
	local dist = (cf.Position - focus).Magnitude
	if dist < 0.5 or dist > 200 then focus = cf.Position + look * 12 end
	local rot = CFrame.Angles(0, math.rad(yawDeg), 0) * CFrame.fromAxisAngle(cf.RightVector, math.rad(pitchDeg))
	cam.CFrame = CFrame.new(focus) * rot * CFrame.new(-focus) * cf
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
	tracked, moved, pending, dragging = input, 0, Vector2.zero, false
	lastPos = Vector2.new(input.Position.X, input.Position.Y)
end

function AttackAim.End(input: InputObject?)
	if not tracked then return end
	if input and input ~= tracked
		and not (input.UserInputType == Enum.UserInputType.MouseButton1 and tracked.UserInputType == Enum.UserInputType.MouseButton1) then
		return
	end
	tracked = nil
	pending = Vector2.zero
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
	local mine = tracked ~= nil and (io == tracked
		or (tracked.UserInputType == Enum.UserInputType.MouseButton1 and io.UserInputType == Enum.UserInputType.MouseMovement))
	if mine then
		local pos = Vector2.new(io.Position.X, io.Position.Y)
		local d = pos - lastPos
		lastPos = pos
		pending += d
		moved += d.Magnitude
		if not dragging and moved >= DEAD_ZONE then
			dragging = true
			pending = Vector2.zero -- começa a girar daqui (a zona morta não vira rotação)
		end
	end
end)

RunService:BindToRenderStep("AttackAim", Enum.RenderPriority.Camera.Value - 1, function(dt: number)
	if tracked and dragging then
		if pending.X ~= 0 or pending.Y ~= 0 then
			rotateCamera(
				math.clamp(-pending.X * DEG_PER_PX, -MAX_STEP, MAX_STEP),
				math.clamp(-pending.Y * DEG_PER_PX, -MAX_STEP, MAX_STEP)
			)
			pending = Vector2.zero
		end
	end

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
	tracked, dragging, pending = nil, false, Vector2.zero
	faceHum = nil
	faceUntil = 0
end)

return AttackAim
