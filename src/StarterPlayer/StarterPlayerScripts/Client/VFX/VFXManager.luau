-- Camada de apresentação. Reage a eventos do servidor; nunca altera lógica.
-- Para trocar efeitos temporários por definitivos:
--   VFXManager.Register("Fireball", { ProjectileSpawn = function(data) ... end, Hit = ..., Area = ... })
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RS = game:GetService("ReplicatedStorage")

local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Remotes = RS:WaitForChild("Remotes")
local Settings = require(script.Parent.Parent.Settings)
local PowerStyles = require(script.Parent.PowerStyles)
local MeleeVFX = require(script.Parent.MeleeVFX)
local CastVFX = require(script.Parent.CastVFX)

local VFXManager = {}

local MAX_EFFECTS = Settings.EffectBudget()
Settings.Changed:Connect(function() MAX_EFFECTS = Settings.EffectBudget() end)
local CATEGORY_COLOR = {
	Mobility = Color3.fromRGB(80, 220, 255),
	Control = Color3.fromRGB(150, 130, 255),
	Attack = Color3.fromRGB(255, 130, 50),
	Defense = Color3.fromRGB(90, 230, 130),
}

local folder = Instance.new("Folder")
folder.Name = "VFX_Client"
folder.Parent = workspace

local overrides = {}
local pool = {}
local activeEffects = 0

local function colorFor(powerId: string?): Color3
	local def = powerId and PowerRegistry.Get(powerId)
	return def and CATEGORY_COLOR[def.Category] or Color3.new(1, 1, 1)
end

local function styleFor(powerId: string?)
	local style = powerId and PowerStyles[powerId]
	if style then return style end
	return { Color = colorFor(powerId), Shape = "Ball", Scale = 1, Trail = false, ImpactSize = 6, CastSize = 4 }
end

local function getPart(): Part
	local p = table.remove(pool)
	if not p then
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
	end
	p.Shape = Enum.PartType.Ball
	p.Material = Enum.Material.Neon
	p.Transparency = 0
	p.Anchored = true
	p.Massless = true
	return p
end

local function release(p: Part)
	for _, c in p:GetChildren() do c:Destroy() end
	p.Parent = nil
	table.insert(pool, p)
end

-- Aloca um efeito temporário respeitando o limite global.
local function spawnTimed(life: number, setup: (Part) -> ())
	if activeEffects >= MAX_EFFECTS then return end
	activeEffects += 1
	local p = getPart()
	setup(p)
	p.Parent = folder
	task.delay(life, function()
		activeEffects -= 1
		release(p)
	end)
	return p
end

local function pulse(position: Vector3, color: Color3, fromSize: number, toSize: number, life: number)
	spawnTimed(life, function(p)
		p.Color = color
		p.Size = Vector3.one * fromSize
		p.Position = position
		p.Transparency = 0.2
		TweenService:Create(p, TweenInfo.new(life), { Size = Vector3.one * toSize, Transparency = 1 }):Play()
	end)
end

local function attachedSphere(model: Model, color: Color3, size: number, life: number, transparency: number)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not root then return end
	spawnTimed(life, function(p)
		p.Color = color
		p.Size = Vector3.one * size
		p.Transparency = transparency
		p.Material = Enum.Material.ForceField
		p.Anchored = false
		p.CFrame = root.CFrame
		local w = Instance.new("WeldConstraint")
		w.Part0 = p
		w.Part1 = root
		w.Parent = p
	end)
end

-- Projéteis visuais (movidos em um único Heartbeat) -----------------------------------
local projectiles = {}

local function endProjectile(id: number, position: Vector3?)
	local pr = projectiles[id]
	if not pr then return end
	projectiles[id] = nil
	activeEffects -= 1
	release(pr.part)
	if position then
		-- estilo com impacto próprio (ex.: Bola de Fogo); se o limite estourar, cai no pulso simples
		local done = pr.style.Impact and pr.style.Impact(position, pr.style.ImpactSize or 8, folder, Settings.EffectsQuality)
		if not done then pulse(position, pr.color, 1, pr.style.ImpactSize or 5, 0.3) end
	end
end

RunService.Heartbeat:Connect(function(dt)
	for id, pr in projectiles do
		local step = pr.speed * dt
		pr.travelled += step
		pr.position += pr.dir * step
		if pr.oriented then
			pr.part.CFrame = CFrame.lookAt(pr.position, pr.position + pr.dir)
		else
			pr.part.Position = pr.position
		end
		if pr.travelled > pr.range + 5 then endProjectile(id, nil) end
	end
end)

-- Eventos padrão ---------------------------------------------------------------------
local defaults = {}

function defaults.ProjectileSpawn(d)
	if projectiles[d.Id] then endProjectile(d.Id, nil) end
	if activeEffects >= MAX_EFFECTS then return end
	activeEffects += 1
	local style = styleFor(d.PowerId)
	local p = getPart()
	local size = math.max(1, d.Radius * 2) * (style.Scale or 1)
	p.Color = style.Color
	if style.Shape == "Block" then
		p.Shape = Enum.PartType.Block
		p.Size = Vector3.new(size * 0.6, size * 0.6, size * 4)
		p.CFrame = CFrame.lookAt(d.Origin, d.Origin + d.Direction)
	else
		p.Size = Vector3.one * size
		p.Position = d.Origin
	end
	if style.Build then
		style.Build(p, size, Settings.EffectsQuality, d.Direction)
	elseif style.Trail and Settings.EffectsQuality == "High" then
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(style.Color)
		e.Size = NumberSequence.new(size * 0.6, 0)
		e.Lifetime = NumberRange.new(0.25, 0.4)
		e.Rate = 30
		e.Speed = NumberRange.new(0, 1)
		e.LightEmission = 1
		e.Transparency = NumberSequence.new(0.2, 1)
		e.Parent = p
	end
	p.Parent = folder
	projectiles[d.Id] = {
		part = p, color = style.Color, style = style, oriented = style.Shape == "Block",
		dir = d.Direction, speed = d.Speed, range = d.Range, travelled = 0, position = d.Origin,
	}
end

function defaults.ProjectileEnd(d)
	endProjectile(d.Id, d.Position)
end

function defaults.Hit(d)
	local root = d.Model and d.Model:FindFirstChild("HumanoidRootPart")
	if not root or activeEffects >= MAX_EFFECTS then return end
	activeEffects += 1 -- o número flutuante também conta no orçamento
	task.delay(0.7, function() activeEffects -= 1 end)
	pulse(root.Position, Color3.new(1, 1, 1), 1, 4, 0.2)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(80, 30)
	bb.StudsOffset = Vector3.new(0, 4, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = root
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = tostring(math.round(d.Amount))
	t.TextColor3 = Color3.fromRGB(255, 90, 90)
	t.TextStrokeTransparency = 0.4
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.Parent = bb
	bb.Parent = folder
	TweenService:Create(bb, TweenInfo.new(0.7), { StudsOffset = Vector3.new(0, 7, 0) }):Play()
	Debris:AddItem(bb, 0.7)
end

function defaults.Area(d)
	pulse(d.Position, colorFor(d.PowerId), 2, d.Radius * 2, 0.35)
end

function defaults.Dash(d)
	local style = styleFor(d.PowerId)
	if style.Dash then
		style.Dash(d, folder, Settings.EffectsQuality)
		return
	end
	local root = d.Model and d.Model:FindFirstChild("HumanoidRootPart")
	if root then pulse(root.Position, colorFor(d.PowerId), 3, 6, 0.3) end
end

function defaults.Blink(d)
	local c = colorFor(d.PowerId)
	pulse(d.From, c, 5, 1, 0.3)
	pulse(d.To, c, 1, 6, 0.3)
end

function defaults.Shield(d)
	local style = styleFor(d.PowerId)
	if style.Shield then
		style.Shield(d, folder, Settings.EffectsQuality)
		return
	end
	attachedSphere(d.Model, colorFor(d.PowerId), 8, d.Duration, 0.5)
end

function defaults.ReflectStart(d)
	attachedSphere(d.Model, Color3.fromRGB(255, 220, 90), 8.5, d.Duration, 0.4)
end

function defaults.ShieldBreak(d)
	-- o servidor não envia PowerId aqui; só a Barreira Energética cria escudo, então usa o estilo dela
	local brk = PowerStyles.EnergyBarrier and PowerStyles.EnergyBarrier.Break
	if brk then
		brk(d, folder, Settings.EffectsQuality)
		return
	end
	local root = d.Model and d.Model:FindFirstChild("HumanoidRootPart")
	if root then pulse(root.Position, Color3.fromRGB(120, 200, 255), 4, 10, 0.3) end
end

function defaults.Reflect(d)
	pulse(d.Position, Color3.fromRGB(255, 220, 90), 1, 6, 0.25)
end

function defaults.Control(d)
	if d.Kind == "Root" or d.Kind == "Stun" then
		attachedSphere(d.Model, Color3.fromRGB(170, 230, 255), 5, d.Duration, 0.35)
	elseif d.Kind == "Stagger" then
		local root = d.Model and d.Model:FindFirstChild("HumanoidRootPart")
		if root then pulse(root.Position, Color3.new(1, 1, 1), 2, 5, 0.2) end
	end
end

function defaults.CastStart(d)
	-- Fireball / Singularity / ElectricFist: preparação nas mãos (CastVFX); os demais poderes seguem o pulso padrão abaixo
	if CastVFX.Handles(d.PowerId) then
		CastVFX.Start(d, folder, Settings.EffectsQuality)
		return
	end
	local castRoot = d.Model and d.Model:FindFirstChild("HumanoidRootPart")
	if castRoot then
		local st = styleFor(d.PowerId)
		pulse(castRoot.Position, st.Color, 1, st.CastSize or 4, math.min(d.CastTime or 0.3, 0.6))
	end
	if d.Center and d.Radius and d.Radius > 0 then
		spawnTimed(d.CastTime, function(p)
			p.Shape = Enum.PartType.Cylinder
			p.Color = Color3.fromRGB(255, 80, 60)
			p.Size = Vector3.new(0.3, d.Radius * 2, d.Radius * 2)
			p.CFrame = CFrame.new(d.Center + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
			p.Transparency = 0.6
		end)
	end
end

function defaults.Chain(d)
	spawnTimed(0.15, function(p)
		p.Shape = Enum.PartType.Block
		local len = (d.To - d.From).Magnitude
		p.Color = Color3.fromRGB(255, 240, 120)
		p.Size = Vector3.new(0.3, 0.3, len)
		p.CFrame = CFrame.lookAt((d.From + d.To) / 2, d.To)
	end)
end

function defaults.Evolve(d)
	local root = d.Model and d.Model:FindFirstChild("HumanoidRootPart")
	if root then pulse(root.Position, Color3.fromRGB(255, 220, 90), 2, 12, 0.5) end
end

function defaults.UpgradeReady() end

-- corpo a corpo (MeleeService)
function defaults.MeleeHit(d) MeleeVFX.Hit(d, folder, Settings.EffectsQuality) end
function defaults.BasicDash(d) MeleeVFX.Dash(d, folder, Settings.EffectsQuality) end

function defaults.MeteorWarn(d)
	spawnTimed(d.Delay, function(p)
		p.Shape = Enum.PartType.Cylinder
		p.Color = Color3.fromRGB(255, 70, 40)
		p.Size = Vector3.new(0.3, d.Radius * 2, d.Radius * 2)
		p.CFrame = CFrame.new(d.Position + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		p.Transparency = 0.55
	end)
end

function defaults.LootOpened(d)
	pulse(d.Position + Vector3.new(0, 2, 0), Color3.fromRGB(255, 230, 120), 1, 8, 0.4)
end

function defaults.CastInterrupted(d) CastVFX.Stop(d.Model) end
function defaults.Elimination(d)
	if d.Position then
		pulse(d.Position, Color3.fromRGB(255, 255, 255), 2, 16, 0.5)
		pulse(d.Position + Vector3.new(0, 2, 0), Color3.fromRGB(255, 80, 80), 1, 9, 0.7)
	end
end

function VFXManager.Register(powerId: string, handlers: { [string]: (any) -> () })
	overrides[powerId] = handlers
end

local ElectricFistVFX = require(script.Parent.ElectricFistVFX)
function defaults.ElectricFist(d) ElectricFistVFX.Aura(d, folder, Settings.EffectsQuality) end
function defaults.FistHit(d) ElectricFistVFX.Hit(d, folder, Settings.EffectsQuality) end
function defaults.FistChain(d) ElectricFistVFX.Chain(d, folder, Settings.EffectsQuality) end
local SingularityVFX = require(script.Parent.SingularityVFX)
function defaults.SingularityThrow(d) SingularityVFX.Throw(d, folder, Settings.EffectsQuality) end
-- Teto de buracos negros desenhados ao mesmo tempo (cada um tem várias camadas de partículas e uma luz de até 60 studs):
-- além dele o servidor continua puxando e explodindo, só o visual extra não é criado (auditoria de performance).
local vortexVisuals = 0
function defaults.SingularityOpen(d)
	local cap = Settings.EffectsQuality == "Low" and 2 or 4
	if vortexVisuals >= cap then return end
	vortexVisuals += 1
	task.delay((tonumber(d.Duration) or 3) + 1, function() vortexVisuals = math.max(vortexVisuals - 1, 0) end)
	SingularityVFX.Open(d, folder, Settings.EffectsQuality)
end
function defaults.SingularityCollapse(d) SingularityVFX.Collapse(d, folder, Settings.EffectsQuality) end
local SwapVFX = require(script.Parent.SwapVFX)
function defaults.SwapMark(d) SwapVFX.Mark(d, folder) end
function defaults.SwapMarkEnd(d) SwapVFX.MarkEnd(d) end
function defaults.SwapDone(d) SwapVFX.Done(d, folder, Settings.EffectsQuality) end
function defaults.SwapCharge(d) SwapVFX.Charge(d, folder, Settings.EffectsQuality) end
function defaults.SwapFail(d) SwapVFX.Fail(d) end

local ChainVFX = require(script.Parent.ChainVFX)
function defaults.ChainFire(d) ChainVFX.Fire(d, folder, Settings.EffectsQuality) end
function defaults.ChainAttach(d) ChainVFX.Attach(d, folder, Settings.EffectsQuality) end
function defaults.ChainPull(d) ChainVFX.Pull(d, folder, Settings.EffectsQuality) end
function defaults.ChainStun(d) ChainVFX.Stun(d, folder, Settings.EffectsQuality) end
function defaults.ChainEnd(d) ChainVFX.End(d) end

local PropVFX = require(script.Parent.PropVFX)
local CarryPose = require(script.Parent.CarryPose)
function defaults.PropBreak(d) PropVFX.Break(d, folder, Settings.EffectsQuality) end
function defaults.PropHit(d) PropVFX.Hit(d, folder, Settings.EffectsQuality) end
function defaults.PropImpact(d) PropVFX.Impact(d, folder, Settings.EffectsQuality) end
function defaults.PropThrow(d) CarryPose.Throw(d) end
function defaults.PropFly(d) PropVFX.Fly(d, folder, Settings.EffectsQuality) end
function defaults.PropShatter(d) PropVFX.Shatter(d, folder, Settings.EffectsQuality) end

local DestructionVFX = require(script.Parent.DestructionVFX)
function defaults.Crumble(d) DestructionVFX.Crumble(d, folder, Settings.EffectsQuality) end
function defaults.BuildingShake(d) DestructionVFX.BuildingShake(d, folder, Settings.EffectsQuality) end
function defaults.BuildingFall(d) DestructionVFX.BuildingFall(d, folder, Settings.EffectsQuality) end

Remotes:WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if type(kind) ~= "string" or type(data) ~= "table" then return end
	local o = data.PowerId and overrides[data.PowerId]
	local handler = (o and o[kind]) or defaults[kind]
	if handler then
		local ok, err = pcall(handler, data)
		if not ok then warn("[VFX] " .. kind .. ": " .. tostring(err)) end
	end
end)

-- Diagnóstico (testes): efeitos ativos, instâncias reutilizáveis e orçamento atual.
function VFXManager.GetStats()
	return { Active = activeEffects, Pooled = #pool, Budget = MAX_EFFECTS, Projectiles = (function() local n = 0 for _ in projectiles do n += 1 end return n end)() }
end

return VFXManager
