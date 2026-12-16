-- Animações dos bots. Os jogadores tocam as próprias animações no cliente (Animate, CombatController); o bot não tem cliente,
-- então o servidor toca no Animator do bot (o que o servidor toca replica para todo mundo). Mesmos clipes e mesmas regras:
-- parado/andar/correr/cair, golpes do MMA Pack ajustados ao HitTime do servidor, guarda e dash.
-- (Poderes: CastStart/ProjectileSpawn etc. já chegam aos clientes e o LaunchAnimation toca em qualquer personagem.)
local RS = game:GetService("ReplicatedStorage")

local Melee = require(RS.Shared.Config.Melee)
local MovementConfig = require(RS.LXSTRZG_Movement.MovementConfig)
local Published = require(RS.LXSTRZG_Movement.PublishedAnims)
local Feedback = require(script.Parent.Parent.Core.Feedback)

local BotAnim = {}

local bots: { [Model]: any } = setmetatable({}, { __mode = "k" }) :: any

local function load(animator: Animator, id: string?, priority: Enum.AnimationPriority, looped: boolean): AnimationTrack?
	if not id or id == "" then return nil end
	local a = Instance.new("Animation")
	a.AnimationId = id
	local ok, t = pcall(animator.LoadAnimation, animator, a)
	if not ok or not t then return nil end
	t.Priority = priority
	t.Looped = looped
	return t
end

local function pub(name: string): string?
	local id = Published[name]
	return id and ("rbxassetid://" .. id) or nil
end

function BotAnim.Attach(bot)
	local hum: Humanoid = bot.Humanoid
	local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator", hum)
	local A = {
		Idle = load(animator, pub("Base/idle v2"), Enum.AnimationPriority.Idle, true),
		Walk = load(animator, pub("Base/walk v3"), Enum.AnimationPriority.Movement, true),
		Run = load(animator, pub("Base/run v4"), Enum.AnimationPriority.Movement, true),
		Fall = load(animator, pub("Base/fall"), Enum.AnimationPriority.Movement, true),
		-- parkour (BotParkour): os mesmos clipes que o LXSTRZG_Movement toca no jogador
		WallKick = load(animator, pub("Rift/WallKick"), Enum.AnimationPriority.Action, false),
		DoubleJump = load(animator, pub("Rift/DoubleJump"), Enum.AnimationPriority.Action, false),
		Mantle = load(animator, pub("Rift/Mantle"), Enum.AnimationPriority.Action, false),
		Jump = load(animator, pub("Base/jump"), Enum.AnimationPriority.Movement, false),
		Lights = {}, Heavies = {},
		Current = nil, AirSince = nil,
	}
	local set = Melee.AnimationsFor(hum)
	local mma = Melee.MMA
	for slot = 1, #Melee.Hits do
		local def = mma.Lights[slot]
		local entry = {}
		for _, v in { "A", "B" } do
			local a = def and def[v]
			local id = Melee.AnimId(a)
			if id then entry[v] = { Track = load(animator, id, Enum.AnimationPriority.Action, false), Hit = a.Hit } end
		end
		if not entry.A and set.Hits[slot] then
			entry.A = { Track = load(animator, "rbxassetid://" .. set.Hits[slot], Enum.AnimationPriority.Action, false) }
		end
		A.Lights[slot] = entry
	end
	for i = 1, #Melee.Heavies do
		local a = mma.Heavies[i]
		local id = Melee.AnimId(a)
		if id then A.Heavies[i] = { Track = load(animator, id, Enum.AnimationPriority.Action, false), Hit = a.Hit } end
	end
	local blockId = Melee.AnimId(mma.Block)
	A.Block = blockId and load(animator, blockId, Enum.AnimationPriority.Action, true) or nil
	A.Dash = load(animator, "rbxassetid://" .. set.Dash, Enum.AnimationPriority.Action2, false)
	A.Variant = "A"
	bot.Anim = A
	bots[bot.Model] = bot
end

local function switch(A, name: string, fade: number, speed: number?)
	local track = A[name]
	if A.Current ~= name then
		local prev = A.Current and A[A.Current]
		if prev and prev.IsPlaying then prev:Stop(fade) end
		A.Current = name
		if track then track:Play(fade, 1, speed or 1) end
	elseif track and speed then
		track:AdjustSpeed(speed)
	end
end

-- Locomoção: chamado a cada Tick com a velocidade plana e se está no ar.
function BotAnim.Update(bot, flatSpeed: number, airborne: boolean)
	local A = bot.Anim
	if not A or bot.Climb then return end
	local now = os.clock()
	if airborne then
		A.AirSince = A.AirSince or now
		if now - A.AirSince > 0.18 then switch(A, "Fall", 0.15) end
		return
	end
	A.AirSince = nil
	if flatSpeed < 0.6 then
		switch(A, "Idle", 0.25)
	elseif flatSpeed < MovementConfig.walkRunSwitch then
		switch(A, "Walk", 0.2, math.clamp(flatSpeed / MovementConfig.walkRateSpeed, 0.5, 1.6))
	else
		switch(A, "Run", 0.18, math.clamp(flatSpeed / MovementConfig.runNatural, 0.7, 2))
	end
end

-- Subida (BotParkour): durante a sequência a locomoção para e cada impulso toca o seu clipe.
local PARKOUR = { "Jump", "WallKick", "DoubleJump", "Mantle" }

function BotAnim.SetClimb(bot, on: boolean)
	local A = bot.Anim
	if not A then return end
	if on then
		local prev = A.Current and A[A.Current]
		if prev and prev.IsPlaying then prev:Stop(0.1) end
		A.Current = nil
	else
		for _, n in PARKOUR do
			local t = A[n]
			if t and t.IsPlaying and n ~= "Mantle" then t:Stop(0.2) end
		end
		A.Current = nil
		A.AirSince = nil
	end
end

-- Toca um clipe do parkour; `fit` (s): acelera o clipe para caber nesse tempo (como o Mantle do jogador faz).
function BotAnim.PlayParkour(bot, name: string, fit: number?)
	local A = bot.Anim
	if not A then return end
	for _, n in PARKOUR do
		local t = A[n]
		if t and t.IsPlaying and n ~= name then t:Stop(0.08) end
	end
	local track = A[name]
	if not track then return end
	local speed = 1
	if fit and track.Length > 0 then speed = track.Length / fit end
	track:Play(0.05, 1, speed)
end

local function playMove(bot, entry, hitTime: number, recovery: number)
	local A = bot.Anim
	if not entry or not entry.Track then return end
	local track: AnimationTrack = entry.Track
	if A.Action and A.Action ~= track and A.Action.IsPlaying then A.Action:Stop(0.05) end
	A.Action = track
	local speed
	if entry.Hit then
		speed = math.clamp(entry.Hit / hitTime, 0.8, 1.6)
	else
		speed = track.Length > 0 and math.max(1, track.Length / (recovery + 0.08)) or 1
	end
	track:Play(0.05, 1, speed)
end

function BotAnim.Block(bot, on: boolean)
	local A = bot.Anim
	if not A or not A.Block then return end
	if on then
		if A.Action and A.Action.IsPlaying then A.Action:Stop(0.05) end
		A.Block:Play(0.1)
	else
		A.Block:Stop(0.15)
	end
end

-- Golpes: o MeleeService avisa com MeleeSwing (Model, Index, Heavy).
Feedback.Observe("MeleeSwing", function(d)
	local bot = bots[d.Model]
	if not bot or not bot.Anim then return end
	local A = bot.Anim
	if d.Heavy then
		local hit = Melee.Heavies[d.Index]
		playMove(bot, A.Heavies[d.Index] or (A.Lights[#Melee.Hits] and A.Lights[#Melee.Hits].A), hit.HitTimes[1], hit.Recovery)
	else
		local hit = Melee.Hits[d.Index]
		if d.Index == 1 then A.Variant = A.Variant == "A" and "B" or "A" end
		local set = A.Lights[d.Index]
		playMove(bot, set and (set[A.Variant] or set.A), hit.HitTime, hit.Recovery)
	end
end)

Feedback.Observe("BasicDash", function(d)
	local bot = bots[d.Model]
	local A = bot and bot.Anim
	if A and A.Dash then A.Dash:Play(0.05, 1, A.Dash.Length > 0 and math.max(1, A.Dash.Length / 0.45) or 1) end
end)

Feedback.Observe("GuardDrop", function(d)
	local bot = bots[d.Model]
	if bot then BotAnim.Block(bot, false) end
end)

function BotAnim.Detach(bot)
	bots[bot.Model] = nil
end

return BotAnim
