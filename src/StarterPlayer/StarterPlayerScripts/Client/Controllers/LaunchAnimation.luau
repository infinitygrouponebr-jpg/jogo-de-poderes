-- Animações de PREPARAÇÃO + LANÇAMENTO dos poderes. Tocam em qualquer personagem (todos os clientes veem) a partir dos
-- eventos do servidor e acertam o quadro "Release" no instante em que o servidor solta o poder:
--   CastStart: velocidade = Release / CastTime, então o disparo da animação coincide com o do servidor.
--   Poderes com animação própria (Config/CastAnimations: Fireball, Singularity, ElectricFist) usam a deles; os demais
--   poderes de arremesso (Projétil, Singularidade) caem na animação genérica de lançamento.
--   ProjectileSpawn / SingularityThrow sem preparação: começa já no disparo.
--   CastInterrupted (golpe, atordoamento, morte, fim de partida): para a animação.
local RS = game:GetService("ReplicatedStorage")
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local CastAnimations = require(RS.Shared.Config.CastAnimations)

local GENERIC_ID = "rbxassetid://121691258249197"
local GENERIC_RELEASE = 0.30 -- segundo do disparo dentro da animação genérica (marcador "Release")
local LAUNCHERS = { Projectile = true, Singularity = true }

type Entry = { Track: AnimationTrack, Release: number }
local tracks: { [Animator]: { [string]: Entry } } = setmetatable({}, { __mode = "k" }) :: any
local current: { [Animator]: AnimationTrack } = setmetatable({}, { __mode = "k" }) :: any
local castAt: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function isLauncher(powerId: any): boolean
	local def = type(powerId) == "string" and PowerRegistry.Get(powerId)
	return def ~= nil and def ~= false and LAUNCHERS[def.Archetype] == true
end

local function animatorOf(model: any): (Animator?, Humanoid?)
	if typeof(model) ~= "Instance" or not model:IsA("Model") then return nil, nil end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	if not animator or hum.RigType ~= Enum.HumanoidRigType.R6 then return nil, nil end
	return animator, hum
end

-- key = id do poder (animação própria) ou "Generic"
local function entryFor(animator: Animator, key: string): Entry
	local byKey = tracks[animator]
	if not byKey then
		byKey = {}
		tracks[animator] = byKey
	end
	local e = byKey[key]
	if not e then
		local spec = CastAnimations[key]
		local a = Instance.new("Animation")
		a.AnimationId = spec and ("rbxassetid://" .. spec.AnimId) or GENERIC_ID
		local t = animator:LoadAnimation(a)
		t.Priority = Enum.AnimationPriority.Action2
		t.Looped = false
		e = { Track = t, Release = spec and spec.Release or GENERIC_RELEASE }
		byKey[key] = e
	end
	return e
end

local function stopCurrent(animator: Animator, fade: number)
	local c = current[animator]
	if c and c.IsPlaying then c:Stop(fade) end
	current[animator] = nil
end

local LaunchAnimation = {}

function LaunchAnimation.OnEvent(kind: string, d: any)
	if kind == "CastStart" then
		local powerId = d.PowerId
		local spec = type(powerId) == "string" and CastAnimations[powerId] or nil
		if not spec and not isLauncher(powerId) then return end
		local animator = animatorOf(d.Model)
		if not animator then return end
		local entry = entryFor(animator, spec and powerId or "Generic")
		local castTime = math.max(tonumber(d.CastTime) or 0.25, 0.05)
		castAt[d.Model] = os.clock()
		stopCurrent(animator, 0.05)
		current[animator] = entry.Track
		entry.Track:Play(0.08, 1, math.clamp(entry.Release / castTime, 0.5, 3))
	elseif kind == "ProjectileSpawn" or kind == "SingularityThrow" then
		local powerId = d.PowerId
		local spec = type(powerId) == "string" and CastAnimations[powerId] or nil
		if not spec and not isLauncher(powerId) then return end
		local model = d.Model
		if castAt[model] and os.clock() - castAt[model] < 1.5 then
			castAt[model] = nil -- já está tocando, sincronizado pela preparação
			return
		end
		local animator = animatorOf(model)
		if not animator then return end
		local entry = entryFor(animator, spec and powerId or "Generic")
		stopCurrent(animator, 0.05)
		current[animator] = entry.Track
		entry.Track:Play(0.05, 1, 1.2)
		entry.Track.TimePosition = entry.Release - 0.04
	elseif kind == "CastInterrupted" then
		local animator = animatorOf(d.Model)
		if animator then stopCurrent(animator, 0.15) end
		if typeof(d.Model) == "Instance" then castAt[d.Model] = nil end
	end
end

RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if type(kind) ~= "string" or type(data) ~= "table" then return end
	local ok, err = pcall(LaunchAnimation.OnEvent, kind, data)
	if not ok then warn("[LaunchAnimation] " .. tostring(err)) end
end)

return LaunchAnimation
