local Figure = script.Parent
local AnimIds = require(game:GetService("ReplicatedStorage"):WaitForChild("LXSTRZG_Movement"):WaitForChild("AnimIds")) -- LXSTRZG_Movement: clips registered for Studio, uploads later
local MovementConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("LXSTRZG_Movement"):WaitForChild("MovementConfig")) -- LXSTRZG_Movement
local Torso = Figure:WaitForChild("Torso")
local Humanoid = Figure:WaitForChild("Humanoid")
local HumanoidRootPart = Figure:WaitForChild("HumanoidRootPart")
local FOOT_OFFSET = Vector3.new(0, -2.9, 0)

local sprintImpactTemplate = script:FindFirstChild("SprintImpact")
local sprintEmitter

if sprintImpactTemplate then
	local impactAttachment = sprintImpactTemplate:Clone()
	impactAttachment.Position = FOOT_OFFSET
	impactAttachment.Orientation = Vector3.new(-90, 0, 0)
	impactAttachment.Parent = HumanoidRootPart

	sprintEmitter = impactAttachment:FindFirstChildWhichIsA("ParticleEmitter")
	sprintEmitter2 = impactAttachment:FindFirstChildWhichIsA("ParticleEmitter2")
	sprintEmitter3 = impactAttachment:FindFirstChildWhichIsA("ParticleEmitter3")
	sprintEmitter4 = impactAttachment:FindFirstChildWhichIsA("ParticleEmitter4")

	if not sprintEmitter then
		warn("[Sprint] No ParticleEmitter found inside SprintImpact.")
	end
else
	warn("[Sprint] No 'SprintImpact' Attachment found under this script.")
end

local sprintDustPlayed = false
local pose = "Standing"

local ContentProvider = game:GetService("ContentProvider")

local currentAnim = ""
local currentAnimInstance = nil
local currentAnimTrack = nil
local currentAnimKeyframeHandler = nil
local currentAnimSpeed = 1.0
local isAirborne = false

local TRANSITIONS = {
	idle_to_walk = 0.25,
	walk_to_idle = 0.30,
	walk_to_run  = 0.18,
	run_to_walk  = 0.22,
	run_to_idle  = 0.30,
	default      = 0.28,
}

local animTable = {}

-- All animation IDs are defined here in the script only.
-- (No longer reads Animation objects parented under this script.)
local animNames = {
	idle = {
		{ id = AnimIds.get("Base/idle v2"), weight = 10 },
	},
	walk = {
		{ id = AnimIds.get("Base/walk v3"), weight = 10 },
	},
	run = {
		{ id = AnimIds.get("Base/run v4"), weight = 10 },
	},
	climb = {
		{ id = AnimIds.get("Base/Climbing"), weight = 10 },
	},
	sit = {
		{ id = "http://www.roblox.com/asset/?id=178130996", weight = 10 },
	},
	fall = {
		{ id = AnimIds.get("Base/fall"), weight = 10 },
	},
	-- Custom jump animation
	jump = {
		{ id = AnimIds.get("Base/jump"), weight = 10 },
	},
}

-- Builds animTable[name] purely from the fileList defined above.
local function configureAnimationSet(name, fileList)
	animTable[name] = { count = 0, totalWeight = 0 }

	for i, anim in ipairs(fileList) do
		local inst = Instance.new("Animation")
		inst.Name = name
		inst.AnimationId = anim.id
		animTable[name][i] = { anim = inst, weight = anim.weight }
		animTable[name].count += 1
		animTable[name].totalWeight += anim.weight
	end
end

for name, list in pairs(animNames) do
	configureAnimationSet(name, list)
end

pcall(function()
	local assets = {}
	for _, set in pairs(animTable) do
		for i = 1, set.count do
			table.insert(assets, set[i].anim)
		end
	end
	ContentProvider:PreloadAsync(assets)
end)

local function pickAnim(name)
	local set = animTable[name]
	if not set or set.count == 0 then return nil end
	local roll = math.random(1, set.totalWeight)
	local idx = 1
	while roll > set[idx].weight do
		roll -= set[idx].weight
		idx  += 1
	end
	return set[idx].anim
end

local function getTransition(from, to)
	return TRANSITIONS[from .. "_to_" .. to] or TRANSITIONS.default
end

local function stopAllAnimations()
	local old = currentAnim
	currentAnim = ""
	currentAnimInstance = nil
	if currentAnimKeyframeHandler then
		currentAnimKeyframeHandler:Disconnect()
		currentAnimKeyframeHandler = nil
	end
	if currentAnimTrack then
		currentAnimTrack:Stop(TRANSITIONS.default)
		currentAnimTrack:Destroy()
		currentAnimTrack = nil
	end
	return old
end

local function setAnimationSpeed(speed)
	if speed == currentAnimSpeed then return end
	currentAnimSpeed = speed
	if currentAnimTrack then
		currentAnimTrack:AdjustSpeed(speed)
	end
end

local function playAnimation(animName, forcedTransition)
	local hrp = Figure:FindFirstChild("HumanoidRootPart")

	-- While a landing-effects script is playing its own animation, don't let
	-- ANYTHING from this script play over it (fall/jump included) — not just
	-- idle/walk. Without this, a physics micro-bounce right after touching
	-- ground can re-trigger onFreeFall/onJumping and restart the fall
	-- animation, bypassing the stop that already happened on landing.
	if hrp and hrp:GetAttribute("IsLanding") then
		return
	end

	-- LXSTRZG_Movement: a Rift move (wall run, slide, dash, mantle) owns the body while SuppressBaseAnim is set
	if hrp and hrp:GetAttribute("SuppressBaseAnim") then
		return
	end

	-- While crouching, only allow sit and climb (blocks jump too)
	if hrp and hrp:GetAttribute("IsCrouching") then
		if animName ~= "sit" and animName ~= "climb" then
			return
		end
	end

	local anim = pickAnim(animName)
	if not anim then return end
	if anim == currentAnimInstance then return end

	local transition = forcedTransition or getTransition(currentAnim, animName)

	if currentAnimTrack then
		currentAnimTrack:Stop(transition)
		currentAnimTrack:Destroy()
	end
	if currentAnimKeyframeHandler then
		currentAnimKeyframeHandler:Disconnect()
	end

	currentAnimSpeed    = 1.0
	currentAnimTrack    = Humanoid:LoadAnimation(anim)
	currentAnimTrack.Priority = Enum.AnimationPriority.Core
	currentAnimTrack:Play(transition)
	currentAnim         = animName
	currentAnimInstance = anim

	currentAnimKeyframeHandler = currentAnimTrack.KeyframeReached:Connect(
		function(frame)
			if frame == "End" then
				local rName  = currentAnim
				local rSpeed = currentAnimSpeed
				playAnimation(rName)
				setAnimationSpeed(rSpeed)
			end
		end
	)
end

local function isMovingBackwards()
	local hrp = Figure:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end
	local v = hrp.Velocity
	if v.Magnitude < 0.5 then return false end
	return v.Unit:Dot(hrp.CFrame.LookVector) < -0.2
end

-- Use WalkSpeed threshold to detect sprint for animation only
-- This matches CONFIG.SprintSpeed in the crouch script
local SPRINT_SPEED_THRESHOLD = 20

function onRunning(speed)
	local hrp = Figure:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:GetAttribute("IsCrouching") then return end
	if hrp and hrp:GetAttribute("IsLanding") then return end
	if isAirborne then return end

	-- LXSTRZG_Movement: the clip follows the real ground speed (walk below walkRunSwitch, run from it), and the run's rate
	-- follows it too (its measured natural speed), so the feet don't skate at 30-48; the walk keeps the kit's rate
	local walkRate = math.clamp(speed / MovementConfig.walkRateSpeed, 0.5, 1.6)
	if speed > 0.5 then
		if isMovingBackwards() then
			playAnimation("walk")
			setAnimationSpeed(-walkRate)
		elseif speed >= MovementConfig.walkRunSwitch then
			playAnimation("run")
			setAnimationSpeed(math.clamp(speed / MovementConfig.runNatural, 0.7, 2))

			-- Play sprint start dust once
			if not sprintDustPlayed then
				sprintDustPlayed = true
				if sprintEmitter then
					sprintEmitter:Emit(20)
				end
				if sprintEmitter2 then
					sprintEmitter2:Emit(20)
				end
				if sprintEmitter3 then
					sprintEmitter3:Emit(20)
				end
				if sprintEmitter4 then
					sprintEmitter4:Emit(20)
				end
			end
		else
			playAnimation("walk")
			setAnimationSpeed(walkRate)
		end
		pose = "Running"
	else
		playAnimation("idle")
		pose = "Standing"
	end
	if Humanoid.WalkSpeed < SPRINT_SPEED_THRESHOLD then
		sprintDustPlayed = false
	end
end

function onDied()             pose = "Dead"               end
function onGettingUp()        pose = "GettingUp"          end
function onFallingDown()      pose = "FallingDown"        end
function onSeated()           pose = "Seated"             end
function onPlatformStanding() pose = "PlatformStanding"   end

function onSwimming(speed)
	pose = speed > 0 and "Running" or "Standing"
end

function onClimbing(speed)
	playAnimation("climb", 0.1)
	setAnimationSpeed(speed / 12.0)
	pose = "Climbing"
end

function onFreeFall()
	isAirborne = true
	playAnimation("fall", 0.3)
	pose = "FreeFall"
end

function onJumping(active)
	local hrp = Figure:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:GetAttribute("IsCrouching") then return end

	if active then
		isAirborne = true
		playAnimation("jump", 0.1)
		pose = "Jumping"
	end
end

-- Move loop: ONLY handles animation state, zero WalkSpeed changes
local lastTick = 0
function move(time)
	local dt = time - lastTick
	lastTick = time

	if pose == "Seated" then
		playAnimation("sit", 0.5)
	elseif pose == "Dead"
		or pose == "GettingUp"
		or pose == "FallingDown"
		or pose == "PlatformStanding" then
		stopAllAnimations()
	end
end

-- Jumping and Freefall must be enabled together. Leaving Freefall disabled
-- while Jumping is enabled breaks the humanoid's state machine mid-jump,
-- which is what was causing the character to lose its colliders (except
-- the head) after jumping.
Humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
Humanoid:SetStateEnabled(Enum.HumanoidStateType.Freefall, true)

Humanoid.Died:Connect(onDied)
Humanoid.Running:Connect(onRunning)
Humanoid.Climbing:Connect(onClimbing)
Humanoid.GettingUp:Connect(onGettingUp)
Humanoid.FreeFalling:Connect(onFreeFall)
Humanoid.FallingDown:Connect(onFallingDown)
Humanoid.Seated:Connect(onSeated)
Humanoid.PlatformStanding:Connect(onPlatformStanding)
Humanoid.Swimming:Connect(onSwimming)
Humanoid.Jumping:Connect(onJumping)

Humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
	if Humanoid.WalkSpeed >= SPRINT_SPEED_THRESHOLD then
		if not sprintDustPlayed then
			sprintDustPlayed = true

			if sprintEmitter then
				sprintEmitter:Emit(60)
			end
			if sprintEmitter2 then
				sprintEmitter2:Emit(60)
			end
			if sprintEmitter3 then
				sprintEmitter3:Emit(60)
			end
			if sprintEmitter4 then
				sprintEmitter4:Emit(60)
			end
		end
	else
		sprintDustPlayed = false
	end
end)

Humanoid.StateChanged:Connect(function(_, newState)
	if newState == Enum.HumanoidStateType.Landed
		or newState == Enum.HumanoidStateType.Running
		or newState == Enum.HumanoidStateType.RunningNoPhysics then
		isAirborne = false

		-- Don't wait for the next Running event (it only fires when speed
		-- CHANGES). Force an immediate re-check so standing still after a
		-- jump doesn't leave the fall/jump animation stuck playing.
		-- Deferred so it runs AFTER any other script (e.g. a landing effects
		-- script) has a chance to set the IsLanding attribute this frame.
		task.defer(function()
			local hrp = Figure:FindFirstChild("HumanoidRootPart")
			local horizSpeed = 0
			if hrp then
				local v = hrp.Velocity
				horizSpeed = Vector3.new(v.X, 0, v.Z).Magnitude
			end
			onRunning(horizSpeed)
		end)
	end
end)

-- If a landing-effects script (or anything else) sets IsLanding true to
-- temporarily take over animation, stop our own track immediately so it
-- doesn't blend with the landing animation (both are Core priority, so
-- without this they'd play on top of each other). When IsLanding goes
-- back to false, re-check the animation so idle/walk resumes correctly
-- instead of staying stuck (Running only fires on a speed CHANGE).
HumanoidRootPart:GetAttributeChangedSignal("IsLanding"):Connect(function()
	if HumanoidRootPart:GetAttribute("IsLanding") then
		stopAllAnimations()
		return
	end
	task.defer(function()
		local v = HumanoidRootPart.Velocity
		local horizSpeed = Vector3.new(v.X, 0, v.Z).Magnitude
		onRunning(horizSpeed)
	end)
end)

-- LXSTRZG_Movement: the same when a Rift move lets the body go (SuppressBaseAnim cleared). A landing while the move held it
-- asked for idle/walk while playAnimation was held back, and Running only fires on a speed change, so the fall loop
-- ran on standing on the ground (Flynn, 14 Oct: "u just start running on the spot"; Step2 R4j). Still in the air, the
-- fall plays.
HumanoidRootPart:GetAttributeChangedSignal("SuppressBaseAnim"):Connect(function()
	if HumanoidRootPart:GetAttribute("SuppressBaseAnim") then
		return
	end
	task.defer(function()
		if HumanoidRootPart:GetAttribute("SuppressBaseAnim") then
			return
		end
		local state = Humanoid:GetState()
		if state == Enum.HumanoidStateType.Freefall then
			onFreeFall()
		elseif state == Enum.HumanoidStateType.Running
			or state == Enum.HumanoidStateType.RunningNoPhysics
			or state == Enum.HumanoidStateType.Landed then
			isAirborne = false
			local v = HumanoidRootPart.Velocity
			onRunning(Vector3.new(v.X, 0, v.Z).Magnitude)
		end
	end)
end)

playAnimation("idle", 0.3)
pose = "Standing"

while Figure.Parent ~= nil do
	task.wait(0.1) -- LXSTRZG_Movement: task.wait returns one value (the old `local _, time` was nil)
	move(os.clock())
end