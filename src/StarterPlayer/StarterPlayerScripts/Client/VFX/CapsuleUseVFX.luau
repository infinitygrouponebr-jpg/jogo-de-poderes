-- Jogador usando um consumível: o consumível 3D aparece na MÃO DIREITA (R6), o braço sobe até o rosto, o líquido desce (acompanha o
-- tempo de uso), o consumível brilha na cor do líquido e, no fim, um clarão sobe pelo corpo. Vale para todos os jogadores e bots.
-- O servidor manda ConsumableUse { Model, Kind, Active, Seconds | Reason } (Loot/ConsumableService): a pose e o nível do líquido são
-- uma FUNÇÃO do progresso p = tempo decorrido / Seconds, então tudo acaba junto com o efeito (que o servidor aplica no mesmo instante).
--   0 -> 0.25   levanta o braço até o rosto, cabeça sobe um pouco
--   0.25 -> 0.80   bebe: o consumível inclina e o líquido desce de cheio a vazio; luz e brilho pulsam
--   0.80 -> 1.00   abaixa o braço; no 1.00 o clarão sobe pelo corpo (se terminou: Reason "Done")
-- Só aparência: o efeito (vida / energia) é do servidor. As juntas do R6 recebem Transform a cada PreSimulation (como CrateOpenPose).
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local K = require(script.Parent.VFXKit)
local P = K.preset
local Settings = require(script.Parent.Parent.Settings)
local CapsuleModel = require(RS.Shared.Utilities.CapsuleModel)
local LootConfig = require(RS.Shared.Config.Loot)

local CFG = LootConfig.Consumables

local BLEND_IN, BLEND_DONE, BLEND_CANCEL = 0.14, 0.22, 0.12
local ARM_UP = 118          -- graus do braço à frente ao beber
local ARM_IN = -26          -- graus do braço para dentro (o punho vai para perto do rosto)
local HAND_SCALE = 0.85     -- tamanho do consumível na mão
local LIGHT = { Brightness = 1.8, Range = 10 }

local CapsuleUseVFX = {}
local uses = {} :: { [Model]: any }

local visuals = Instance.new("Folder")
visuals.Name = "CapsuleUseVisuals"
visuals.Parent = Workspace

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

-- progresso p → nível do líquido (1 cheia ... 0 vazia) e quanto bebeu
local function drainOf(p: number): number
	return smooth((p - 0.25) / 0.55)
end

-- alvos das juntas para o progresso p
local function targets(st, p: number, t: number)
	local j = st.joints
	local raise = smooth(p / 0.25) * (1 - smooth((p - 0.8) / 0.2))
	local drain = drainOf(p)
	local shake = math.sin(t * 9) * 1.2 * drain * (1 - drain)
	return {
		rs = about(j.rs, CFrame.Angles(0, 0, math.rad(ARM_IN * raise)) * CFrame.Angles(math.rad(ARM_UP * raise + shake), 0, 0)),
		neck = about(j.neck, CFrame.Angles(math.rad(-14 * drain * raise), 0, 0)),
		root = about(j.root, CFrame.Angles(math.rad(5 * raise), 0, 0)),
		rh = about(j.rh, CFrame.Angles(math.rad(-5 * raise), 0, 0)),
		lh = about(j.lh, CFrame.Angles(math.rad(-5 * raise), 0, 0)),
	}
end
CapsuleUseVFX._targets = targets

-- clarão que sobe pelo corpo ao terminar (na cor do líquido)
local function finishBurst(st)
	local root = st.root
	if not root.Parent then return end
	local color = st.cap.Color
	local rgb = K.rgb(color.R * 255, color.G * 255, color.B * 255)
	local q = Settings.EffectsQuality == "High" and 1 or 0.5
	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow = true, false, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = root.Position + Vector3.new(0, 0.5, 0)
	anchor.Parent = Workspace
	local att = Instance.new("Attachment")
	att.Parent = anchor
	local flare = K.emitter(att, P.Flare, { Color = rgb, Size = K.pop(2, 6, 0, 0.25), Lifetime = NumberRange.new(0.6), Brightness = 3 })
	local specks = K.emitter(att, P.HotSpecks, { Color = rgb, Size = K.scaleSize(P.HotSpecks.Size, 0.7), Brightness = 70,
		Speed = NumberRange.new(4, 10), Lifetime = NumberRange.new(0.6, 1.2), Drag = 3, Acceleration = Vector3.new(0, 6, 0) })
	flare:Emit(1)
	specks:Emit(math.max(1, math.round(16 * q)))
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range, light.Shadows = color, 3.2, 16, false
	light.Parent = anchor
	TweenService:Create(light, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	Debris:AddItem(anchor, 2)
end

local function finish(char: Model, st)
	if uses[char] ~= st then return end
	uses[char] = nil
	st.cap:Destroy()
	if st.done then pcall(finishBurst, st) end
end

local function step(char: Model, st, dt: number)
	local hum = st.hum
	if not char.Parent or not st.torso.Parent or not st.root.Parent or hum.Health <= 0 then
		st.done = false
		finish(char, st)
		return
	end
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
	local w = smooth(st.w)
	for name, target in targets(st, p, now - st.t0) do
		local joint = st.joints[name] :: Motor6D
		joint.Transform = joint.Transform:Lerp(target, w)
	end
	st.lastP = p
end

-- o consumível acompanha a mão a cada quadro (depois da física: lê a posição final do braço)
local function updateHands()
	for char, st in uses do
		local arm = st.arm
		if arm.Parent and st.cap.Model.Parent then
			local p = st.lastP or 0
			local drain = drainOf(p)
			local tilt = 35 * drain
			local grow = smooth(math.min(1, (os.clock() - st.t0) / 0.18)) -- brota na mão
			local hold = arm.CFrame * CFrame.new(0, -0.95, -0.1) * CFrame.Angles(math.rad(90 + tilt), 0, 0)
			st.cap:Place(hold, 1 - drain, HAND_SCALE * math.max(grow, 0.05))
			if st.cap.Light then
				st.cap.Light.Brightness = LIGHT.Brightness * (0.75 + 0.35 * (1 - drain)) * (0.9 + 0.1 * math.sin(os.clock() * 6))
			end
		end
	end
end

local function start(d)
	local char = d.Model
	if typeof(char) ~= "Instance" or not char:IsA("Model") or not CFG.Kinds[d.Kind] then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local torso = char:FindFirstChild("Torso") :: BasePart?
	local arm = char:FindFirstChild("Right Arm") :: BasePart?
	if not (hum and root and torso and arm) or hum.RigType ~= Enum.HumanoidRigType.R6 or hum.Health <= 0 then return end
	local joints = {
		root = root:FindFirstChild("RootJoint"), neck = torso:FindFirstChild("Neck"),
		rs = torso:FindFirstChild("Right Shoulder"),
		rh = torso:FindFirstChild("Right Hip"), lh = torso:FindFirstChild("Left Hip"),
	}
	for _, jt in joints do
		if not (jt and jt:IsA("Motor6D")) then return end
	end
	local old = uses[char]
	if old then
		old.done = false
		finish(char, old)
	end
	local st = { char = char, hum = hum, root = root, torso = torso, arm = arm, joints = joints, w = 0, p = 0,
		cap = CapsuleModel.Build(d.Kind, visuals, { Scale = HAND_SCALE, Light = LIGHT, Name = "HandCapsule" }),
		t0 = os.clock(), seconds = math.max(tonumber(d.Seconds) or CFG.UseSeconds, 0.1), active = true, done = false }
	uses[char] = st
end

local function stop(d)
	local st = typeof(d.Model) == "Instance" and uses[d.Model]
	if not st or not st.active then return end
	st.active = false
	st.done = d.Reason == "Done"
	if st.done then st.p = 1 end
end

RunService.PreSimulation:Connect(function(dt)
	for char, st in uses do step(char, st, dt) end
end)
RunService.RenderStepped:Connect(updateHands)

task.spawn(function()
	local remote = RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback")
	remote.OnClientEvent:Connect(function(kind, data)
		if kind ~= "ConsumableUse" or type(data) ~= "table" then return end
		local ok, err = pcall(function()
			if data.Active then start(data) else stop(data) end
		end)
		if not ok then warn("[CapsuleUseVFX] " .. tostring(err)) end
	end)
end)

CapsuleUseVFX._uses = uses
return CapsuleUseVFX
