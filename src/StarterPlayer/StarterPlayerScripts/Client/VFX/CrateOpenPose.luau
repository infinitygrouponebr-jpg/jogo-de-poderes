-- Jogador abrindo a caixa: pose do corpo (R6) enquanto segura F, no MESMO tempo da abertura.
-- O servidor manda CrateChannel (Active, Seconds) quando a segurada começa e CrateOpened/Active=false quando termina; a pose é uma
-- FUNÇÃO do progresso p = tempo decorrido / Seconds, então ela acaba exatamente quando a caixa abre (a tampa, a barra e o brilho
-- usam o mesmo evento), qualquer que seja CollectSeconds. Vale para todos os jogadores e bots (todos veem).
--   0 -> 0.20  alcança: tronco inclina para a caixa, braços vão à frente e se juntam, cabeça olha para baixo
--   0.20 -> 0.70  força o trinco: as mãos tremem de leve
--   0.70 -> 1.00  levanta a tampa: braços sobem para a frente/cima e o tronco endireita (a tampa abre no 1.00)
--   fim: solta em 0.28 s (aberta) ou 0.14 s (cancelada por dano/saída), sem a levantada.
-- O jogador local também vira o corpo para a caixa (como a coleta de orbe). Só aparência: nada aqui decide coleta.
-- As juntas do R6 recebem Transform a cada PreSimulation (o Animator escreve antes), como o visual de queda (DropVisuals).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local localPlayer = Players.LocalPlayer

local BLEND_IN, BLEND_DONE, BLEND_CANCEL = 0.16, 0.28, 0.14
local TURN_RATE = 12
local REACH_FWD, LIFT_FWD = 62, 125 -- graus do braço à frente (alcançar / levantar)
local LEAN = 14                      -- graus de inclinação do tronco ao alcançar

local CrateOpenPose = {}
local poses = {} :: { [Model]: any }

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- uma rotação dada nos eixos da peça-mãe, como Transform da junta (R6: C0 e C1 têm a mesma rotação)
local function about(joint: Motor6D, rotation: CFrame): CFrame
	local r = joint.C0.Rotation
	return r:Inverse() * rotation * r
end

local function shiftLocked(): boolean
	return localPlayer:GetAttribute("ShiftLocked") == true
end

local function release(st)
	local t = st.turn
	if t then
		st.turn = nil
		if t.hum.Parent then t.hum.AutoRotate = true end
	end
end

local function finish(char: Model, st)
	if poses[char] ~= st then return end
	poses[char] = nil
	release(st)
	if st.isLocal and st.root.Parent then st.root:SetAttribute("SuppressLean", nil) end
end

-- alvos das juntas para o progresso p (0..1)
local function targets(st, p: number, t: number)
	local j = st.joints
	local reach = smooth(p / 0.2)
	local lift = smooth((p - 0.7) / 0.3)
	local fwd = lerp(lerp(0, REACH_FWD, reach), LIFT_FWD, lift)
	local lean = LEAN * reach * (1 - 1.25 * lift)
	local tug = smooth((p - 0.2) / 0.1) * (1 - smooth((p - 0.62) / 0.1))
	local shake = math.sin(t * 15) * 4 * tug
	local abd = math.rad(lerp(2, -6, reach))
	return {
		root = about(j.root, CFrame.Angles(math.rad(-lean), 0, 0)),
		neck = about(j.neck, CFrame.Angles(math.rad(lean * 0.55 - 6 * reach * (1 - lift)), 0, 0)),
		rs = about(j.rs, CFrame.Angles(0, 0, abd) * CFrame.Angles(math.rad(fwd + shake), 0, 0)),
		ls = about(j.ls, CFrame.Angles(0, 0, -abd) * CFrame.Angles(math.rad(fwd - shake), 0, 0)),
		rh = about(j.rh, CFrame.Angles(math.rad(lean), 0, 0)),
		lh = about(j.lh, CFrame.Angles(math.rad(lean), 0, 0)),
	}
end
CrateOpenPose._targets = targets

local function step(char: Model, st, dt: number)
	local hum = st.hum
	if not char.Parent or not st.torso.Parent or not st.root.Parent or hum.Health <= 0 then finish(char, st) return end
	local now = os.clock()
	local p
	if st.active then
		p = math.clamp((now - st.t0) / st.seconds, 0, 1)
		st.p = p
		st.w = math.min(1, st.w + dt / BLEND_IN)
	else
		p = st.done and 1 or st.p
		st.w = st.w - dt / (st.done and BLEND_DONE or BLEND_CANCEL)
		if st.w <= 0 then finish(char, st) return end
	end

	-- o jogador local vira para a caixa enquanto segura (cede se o Shift Lock assumir ou se a segurada termina)
	if st.turn then
		local root = st.root
		if not st.active or shiftLocked() then
			release(st)
		else
			local crate = st.crate
			if crate and crate.Parent then
				local pos = crate:GetPivot().Position
				local flat = Vector3.new(pos.X - root.Position.X, 0, pos.Z - root.Position.Z)
				if flat.Magnitude > 0.5 then
					root.CFrame = CFrame.new(root.Position) * root.CFrame.Rotation:Lerp(CFrame.lookAt(Vector3.zero, flat), math.clamp(dt * TURN_RATE, 0, 1))
				end
			end
		end
	end

	local w = smooth(st.w)
	st.lastP, st.lastW = p, w
	for name, target in targets(st, p, now - st.t0) do
		local joint = st.joints[name] :: Motor6D
		joint.Transform = joint.Transform:Lerp(target, w)
	end
end

local function start(d)
	local char, crate = d.Model, d.Crate
	if typeof(char) ~= "Instance" or not char:IsA("Model") or typeof(crate) ~= "Instance" then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local torso = char:FindFirstChild("Torso") :: BasePart?
	if not (hum and root and torso) or hum.RigType ~= Enum.HumanoidRigType.R6 or hum.Health <= 0 then return end
	local joints = {
		root = root:FindFirstChild("RootJoint"), neck = torso:FindFirstChild("Neck"),
		rs = torso:FindFirstChild("Right Shoulder"), ls = torso:FindFirstChild("Left Shoulder"),
		rh = torso:FindFirstChild("Right Hip"), lh = torso:FindFirstChild("Left Hip"),
	}
	for _, jt in joints do
		if not (jt and jt:IsA("Motor6D")) then return end
	end
	local old = poses[char]
	local st = old or { char = char, hum = hum, root = root, torso = torso, joints = joints, w = 0, p = 0,
		isLocal = Players:GetPlayerFromCharacter(char) == localPlayer }
	st.crate, st.t0, st.seconds, st.active, st.done = crate, os.clock(), math.max(tonumber(d.Seconds) or 1.2, 0.1), true, false
	poses[char] = st
	if st.isLocal then
		root:SetAttribute("SuppressLean", true)
		if not st.turn and hum.AutoRotate and not shiftLocked() then
			hum.AutoRotate = false
			st.turn = { hum = hum }
		end
	end
end

local function stop(d)
	local st = typeof(d.Model) == "Instance" and poses[d.Model]
	if not st or not st.active then return end
	st.active = false
	st.done = d.Reason == "Done"
	if st.done then st.p = 1 end
end

local function onFeedback(kind: string, d)
	if type(d) ~= "table" then return end
	if kind == "CrateChannel" then
		if d.Active then start(d) else stop(d) end
	elseif kind == "CrateOpened" then
		stop({ Model = d.Model, Reason = "Done" })
	end
end

RunService.PreSimulation:Connect(function(dt)
	for char, st in poses do step(char, st, dt) end
end)

task.spawn(function()
	local remote = RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback")
	remote.OnClientEvent:Connect(function(kind, data)
		if kind == "CrateChannel" or kind == "CrateOpened" then
			local ok, err = pcall(onFeedback, kind, data)
			if not ok then warn("[CrateOpenPose] " .. kind .. ": " .. tostring(err)) end
		end
	end)
end)

CrateOpenPose._poses = poses
return CrateOpenPose
