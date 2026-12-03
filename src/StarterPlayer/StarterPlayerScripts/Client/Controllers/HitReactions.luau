-- Reações de quem apanha (MMA Animation Pack, R6): golpe recebido (3 variações), quebra de guarda e arremesso.
-- Só apresentação. Quem anima: o próprio cliente anima o SEU personagem (replica para todos); NPCs (bonecos) são
-- animados localmente por cada cliente; personagens de outros jogadores são animados pelo dono deles.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Melee = require(RS.Shared.Config.Melee)

local player = Players.LocalPlayer
local R = Melee.MMA.React
local cache = setmetatable({}, { __mode = "k" }) -- [Animator] = { [name] = AnimationTrack }
local lastHit = setmetatable({}, { __mode = "k" })

local function track(animator: Animator, name: string, entry): AnimationTrack?
	local id = Melee.AnimId(entry)
	if not id then return nil end
	local c = cache[animator]
	if not c then c = {}; cache[animator] = c end
	if not c[name] then
		local a = Instance.new("Animation")
		a.AnimationId = id
		local t = animator:LoadAnimation(a)
		t.Priority = Enum.AnimationPriority.Action2 -- acima dos golpes: apanhar interrompe o próprio golpe
		t.Looped = false
		c[name] = t
	end
	return c[name]
end

local function stopOthers(animator: Animator, except: AnimationTrack)
	for _, t in cache[animator] or {} do
		if t ~= except and t.IsPlaying then t:Stop(0.05) end
	end
end

local function react(model: Model, data)
	if data.Blocked then return end
	if model ~= player.Character and Players:GetPlayerFromCharacter(model) then return end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 or hum.RigType ~= Enum.HumanoidRigType.R6 then return end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then return end

	local t: AnimationTrack?, speed = nil, 1
	if data.GuardBreak then
		t = track(animator, "GuardBreak", R.GuardBreak)
		-- cabe no atordoamento da quebra de guarda
		if t and t.Length > 0 then speed = math.max(1, t.Length / (Melee.Block.GuardBreakStun + 0.3)) end
	elseif data.Knock then
		t = track(animator, "Knockback", R.Knockback)
	else
		-- variação diferente da anterior
		local n = #R.Hits
		local i = math.random(1, n)
		if i == lastHit[animator] then i = i % n + 1 end
		lastHit[animator] = i
		t = track(animator, "Hit" .. i, R.Hits[i])
		speed = 1.15
	end
	if not t then return end
	stopOthers(animator, t)
	t:Play(0.05, 1, speed)
end

RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if kind ~= "MeleeHit" or type(data) ~= "table" then return end
	local model = data.Model
	if typeof(model) == "Instance" and model:IsA("Model") then react(model, data) end
end)

return {}
