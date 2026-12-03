-- Animação de LANÇAMENTO para poderes que arremessam algo (Projétil, Singularidade). Toca em qualquer personagem
-- (todos os clientes veem) a partir dos eventos do servidor e acerta o quadro do disparo (marcador "Release")
-- no instante em que o servidor solta o poder:
--   CastStart (conjuração > 0): velocidade = RELEASE / CastTime, então o braço estica junto com o disparo;
--   ProjectileSpawn / SingularityThrow sem conjuração: começa já no disparo.
local RS = game:GetService("ReplicatedStorage")
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)

local ANIM_ID = "rbxassetid://121691258249197"
local RELEASE = 0.30 -- segundo do disparo dentro da animação (marcador "Release")
local LAUNCHERS = { Projectile = true, Singularity = true }

local tracks: { [Animator]: AnimationTrack } = setmetatable({}, { __mode = "k" }) :: any
local castAt: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function isLauncher(powerId: any): boolean
	local def = type(powerId) == "string" and PowerRegistry.Get(powerId)
	return def ~= nil and def ~= false and LAUNCHERS[def.Archetype] == true
end

local function trackFor(model: any): AnimationTrack?
	if typeof(model) ~= "Instance" or not model:IsA("Model") then return nil end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not animator or hum.RigType ~= Enum.HumanoidRigType.R6 then return nil end
	local t = tracks[animator]
	if not t then
		local a = Instance.new("Animation")
		a.AnimationId = ANIM_ID
		t = animator:LoadAnimation(a)
		t.Priority = Enum.AnimationPriority.Action2
		t.Looped = false
		tracks[animator] = t
	end
	return t
end

local LaunchAnimation = {}

function LaunchAnimation.OnEvent(kind: string, d: any)
	if kind == "CastStart" then
		if not isLauncher(d.PowerId) then return end
		local t = trackFor(d.Model)
		if not t then return end
		local castTime = math.max(tonumber(d.CastTime) or 0.25, 0.05)
		castAt[d.Model] = os.clock()
		t:Play(0.08, 1, math.clamp(RELEASE / castTime, 0.5, 3))
	elseif kind == "ProjectileSpawn" or kind == "SingularityThrow" then
		if not isLauncher(d.PowerId) then return end
		local model = d.Model
		if castAt[model] and os.clock() - castAt[model] < 1.5 then
			castAt[model] = nil -- já está tocando, sincronizado pela conjuração
			return
		end
		local t = trackFor(model)
		if not t then return end
		t:Play(0.05, 1, 1.2)
		t.TimePosition = RELEASE - 0.04
	elseif kind == "CastInterrupted" then
		local t = trackFor(d.Model)
		if t and t.IsPlaying then t:Stop(0.15) end
		if typeof(d.Model) == "Instance" then castAt[d.Model] = nil end
	end
end

RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if type(kind) ~= "string" or type(data) ~= "table" then return end
	local ok, err = pcall(LaunchAnimation.OnEvent, kind, data)
	if not ok then warn("[LaunchAnimation] " .. tostring(err)) end
end)

return LaunchAnimation
