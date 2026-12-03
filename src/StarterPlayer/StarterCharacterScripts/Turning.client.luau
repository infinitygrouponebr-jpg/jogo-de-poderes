local RunService = game:GetService('RunService')
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("LXSTRZG_Movement"):WaitForChild("MovementConfig")) -- LXSTRZG_Movement

local Player = game.Players.LocalPlayer
local Character = Player.Character
local Humanoid = Character:WaitForChild('Humanoid')
local HumanoidRootPart = Character:WaitForChild('HumanoidRootPart')
local Torso = Character:WaitForChild('Torso')

-- Original C0 Reference
local RootJointOriginalC0 = HumanoidRootPart.RootJoint.C0
local NeckOriginalC0 = Torso.Neck.C0
local RightHipOriginalC0 = Torso['Right Hip'].C0
local LeftHipOriginalC0 = Torso['Left Hip'].C0

local PlayersTable = {}

--[[
	TURNING SETTINGS
]]
local RangeOfMotion = 40
local RangeOfMotionTorso = 80 - RangeOfMotion
local RangeOfMotionXZ = RangeOfMotion / 140
local LerpSpeed = 0.005

--[[
	TILT SETTINGS
]]
local MIN_MOMENTUM = 0
-- LXSTRZG_Movement (15 Oct): at most the sprint's own peak and a little (48 x 0.007 = 0.34 rad). Unbounded, a line's or a
-- fling's 100+ studs/s tilted the body 60+ deg under the moves' own poses
local MAX_MOMENTUM = 0.4
local SMOOTH_SPEED = 5

--[[
	TILT AMOUNTS PER STATE
]]
local TILT_CONFIG = {
	-- LXSTRZG_Movement: we walk at 14 (the kit walked at 12 with 0.020): this keeps its walking lean
	Walk = {
		MOMENTUM_FACTOR = 0.017,
	},
	Sprint = {
		MOMENTUM_FACTOR = 0.007,
	},
	-- LXSTRZG_Movement: running is 22 here (the kit walked at 12): this keeps its walking lean at our run speed
	Run = {
		MOMENTUM_FACTOR = 0.011,
	},
	Crouch = {
		MOMENTUM_FACTOR = 0.025,
	},
}

--[[
	SPRINT PUNCH SETTINGS
	PunchStrength : peak forward tilt in radians added at sprint start
	DecaySpeed    : how fast it fades back (higher = faster recovery)
]]
local SPRINT_PUNCH_CONFIG = {
	PunchStrength = 0.6,  -- how far forward the body slams (radians)
	DecaySpeed    = 4.0,   -- recovery speed back to normal lean
}

local SPRINT_SPEED_THRESHOLD = 20
local MOMENTUM_BLEND_SPEED   = 4

-- Per-player tilt state
local PlayerTiltState = {}

-- Main Code
RangeOfMotion      = math.rad(RangeOfMotion)
RangeOfMotionTorso = math.rad(RangeOfMotionTorso)

-- ============================================================
-- SPRINT START DETECTION
-- Use GetPropertyChangedSignal on WalkSpeed for local player.
-- This fires the exact frame the sprint script sets WalkSpeed.
-- ============================================================
local localTiltState = nil -- will be set once player is registered

-- LXSTRZG_Movement: the punch fires when a sprint starts on the ground (RiftState Walking/Running/Idle -> Sprinting), not
-- on every WalkSpeed change (momentum changes WalkSpeed all the time) or on landing back into a sprint
local lastRiftState = HumanoidRootPart:GetAttribute("RiftState")
HumanoidRootPart:GetAttributeChangedSignal("RiftState"):Connect(function()
	local now = HumanoidRootPart:GetAttribute("RiftState")
	if now == "Sprinting" and (lastRiftState == "Walking" or lastRiftState == "Running" or lastRiftState == "Idle") then
		-- Sprint just started: slam punchAmount to full immediately
		-- so the decay gives the smooth "lunge then recover" feel
		if localTiltState then
			localTiltState.punchAmount = SPRINT_PUNCH_CONFIG.PunchStrength
			localTiltState.punchActive = true
		end
		HumanoidRootPart:SetAttribute("PunchCount", (HumanoidRootPart:GetAttribute("PunchCount") or 0) + 1)
	elseif now ~= "Sprinting" and localTiltState then
		-- Sprint ended: cancel any remaining punch
		localTiltState.punchActive = false
		localTiltState.punchAmount = 0
	end
	lastRiftState = now
end)

local function getTargetMomentumFactor(Humanoid, HumanoidRootPart)
	local isCrouching = HumanoidRootPart:GetAttribute("IsCrouching")
	local walkSpeed   = Humanoid.WalkSpeed

	if isCrouching then
		return TILT_CONFIG.Crouch.MOMENTUM_FACTOR
	elseif HumanoidRootPart:GetAttribute("RiftState") == "Sprinting" then -- LXSTRZG_Movement: state, not WalkSpeed
		return TILT_CONFIG.Sprint.MOMENTUM_FACTOR
	elseif HumanoidRootPart.AssemblyLinearVelocity.Magnitude >= Config.walkRunSwitch then -- LXSTRZG_Movement: walk/run
		return TILT_CONFIG.Run.MOMENTUM_FACTOR
	else
		return TILT_CONFIG.Walk.MOMENTUM_FACTOR
	end
end

local function Calculate(dt, HumanoidRootPart, Humanoid, Torso, tiltState, isLocalPlayer)
	
	-- ==========================================
	-- CRAWL LOCK
	-- Skip ALL tilt/turn joint manipulation while
	-- crawling or transitioning in/out of crawl,
	-- so CrawlIdle/CrawlWalk animations fully own
	-- the Hip/RootJoint/Neck Motor6Ds without
	-- being fought over every frame.
	-- ==========================================
	if HumanoidRootPart:GetAttribute("CrawlLock") or HumanoidRootPart:GetAttribute("SuppressLean") then
		return -- LXSTRZG_Movement: SuppressLean is set by moves that own the body (wall run, slide, attacks)
	end
	
	

	-- ==========================================
	-- SPRINT PUNCH DECAY
	-- Runs every frame when punch is active,
	-- smoothly brings punchAmount back to zero
	-- ==========================================
	if isLocalPlayer and tiltState.punchActive then
		tiltState.punchAmount = tiltState.punchAmount
			+ (0 - tiltState.punchAmount)
			* math.min(dt * SPRINT_PUNCH_CONFIG.DecaySpeed, 1)

		-- Clean up when basically zero
		if math.abs(tiltState.punchAmount) < 0.0005 then
			tiltState.punchAmount = 0
			tiltState.punchActive = false
		end
	end

	-- ==========================================
	-- TURNING LOGIC
	-- ==========================================
	local DirectionOfMovement = HumanoidRootPart.CFrame:VectorToObjectSpace(HumanoidRootPart.AssemblyLinearVelocity)
	-- LXSTRZG_Movement (15 Oct, Flynn: "the legs are bending inwards"): within its range (the body at most at its WalkSpeed).
	-- Past it the hip formulas run away: a fling's 100+ studs/s shifted the hips' C0 5 studs
	DirectionOfMovement = Vector3.new(
		math.clamp(DirectionOfMovement.X / Humanoid.WalkSpeed, -1, 1),
		0,
		math.clamp(DirectionOfMovement.Z / Humanoid.WalkSpeed, -1, 1)
	)

	local XResult = (DirectionOfMovement.X * (RangeOfMotion - (math.abs(DirectionOfMovement.Z) * (RangeOfMotion / 2))))
	local XResultTorso = (DirectionOfMovement.X * (RangeOfMotionTorso - (math.abs(DirectionOfMovement.Z) * (RangeOfMotionTorso / 2))))
	local XResultXZ = (DirectionOfMovement.X * (RangeOfMotionXZ - (math.abs(DirectionOfMovement.Z) * (RangeOfMotionXZ / 2))))

	if DirectionOfMovement.Z > 0.1 then
		XResult      *= -1
		XResultTorso *= -1
		XResultXZ    *= -1
	end

	-- ==========================================
	-- MOMENTUM FACTOR BLEND
	-- ==========================================
	local targetMomentumFactor = getTargetMomentumFactor(Humanoid, HumanoidRootPart)
	local blendFactor = math.min(dt * MOMENTUM_BLEND_SPEED, 1)
	tiltState.currentMomentumFactor = tiltState.currentMomentumFactor
		+ (targetMomentumFactor - tiltState.currentMomentumFactor) * blendFactor

	-- ==========================================
	-- TILT LOGIC
	-- ==========================================
	local momentum = HumanoidRootPart.CFrame:VectorToObjectSpace(HumanoidRootPart.Velocity) * tiltState.currentMomentumFactor
	momentum = Vector3.new(
		math.clamp(math.abs(momentum.X), MIN_MOMENTUM, MAX_MOMENTUM),
		0,
		math.clamp(math.abs(momentum.Z), MIN_MOMENTUM, MAX_MOMENTUM)
	)

	local moveDirection = HumanoidRootPart.CFrame:VectorToObjectSpace(Humanoid.MoveDirection)

	local x = moveDirection.X * momentum.X
	local z = moveDirection.Z * momentum.Z

	local targetAngles = {-z, -x, 0}

	local smoothFactor = math.min(dt * SMOOTH_SPEED, 1)
	for i = 1, 3 do
		tiltState.currentAngles[i] = tiltState.currentAngles[i]
			+ (targetAngles[i] - tiltState.currentAngles[i]) * smoothFactor
	end

	-- ==========================================
	-- SPRINT PUNCH OFFSET
	-- Applied directly to the RootJoint X axis
	-- (forward lean in R6) regardless of move direction
	-- Negative = lean forward in R6 joint space
	-- ==========================================
	local punchOffset = isLocalPlayer and (tiltState.punchAmount) or 0

	local tiltCFrame = CFrame.Angles(
		tiltState.currentAngles[1] + punchOffset,
		tiltState.currentAngles[2],
		tiltState.currentAngles[3]
	)

	-- ==========================================
	-- BUILD FINAL C0s
	-- ==========================================
	local RootJointResult = RootJointOriginalC0 * CFrame.Angles(0, 0, -XResultTorso) * tiltCFrame

	-- Neck partially follows punch so head dips naturally
	-- Change 0.35 toward 0 to keep head more upright during punch
	local NeckResult = NeckOriginalC0 * CFrame.Angles(0, 0, XResultTorso) * CFrame.Angles(
		(-tiltState.currentAngles[1]) - (punchOffset * 0.35),
		0,
		-tiltState.currentAngles[3]
	)

	local RightHipResult = RightHipOriginalC0
		* CFrame.new(-XResultXZ, 0, -math.abs(XResultXZ) + math.abs(-XResultXZ))
		* CFrame.Angles(0, -XResult, 0)

	local LeftHipResult = LeftHipOriginalC0
		* CFrame.new(-XResultXZ, 0, -math.abs(-XResultXZ) + math.abs(-XResultXZ))
		* CFrame.Angles(0, -XResult, 0)

	-- ==========================================
	-- LERP & APPLY
	-- ==========================================
	local LerpTime = 1 - LerpSpeed ^ dt

	Torso['Right Hip'].C0          = Torso['Right Hip'].C0:Lerp(RightHipResult, LerpTime)
	Torso['Left Hip'].C0           = Torso['Left Hip'].C0:Lerp(LeftHipResult, LerpTime)
	HumanoidRootPart.RootJoint.C0  = HumanoidRootPart.RootJoint.C0:Lerp(RootJointResult, LerpTime)
	Torso.Neck.C0                  = Torso.Neck.C0:Lerp(NeckResult, LerpTime)
end

RunService.RenderStepped:Connect(function(dt)

	for _, p in game.Players:GetPlayers() do
		if p.Character == nil then continue end
		if table.find(PlayersTable, p) then continue end
		table.insert(PlayersTable, p)

		if not PlayerTiltState[p] then
			PlayerTiltState[p] = {
				currentAngles         = {0, 0, 0},
				currentMomentumFactor = TILT_CONFIG.Walk.MOMENTUM_FACTOR,
				punchAmount           = 0,
				punchActive           = false,
			}
		end

		-- Store reference to local player state so the
		-- WalkSpeed signal can access it immediately
		if p == Player then
			localTiltState = PlayerTiltState[p]
		end
	end

	for i, p in pairs(PlayersTable) do

		if p == nil then
			table.remove(PlayersTable, i)
			continue
		end

		if game.Players:FindFirstChild(p.Name) == nil then
			PlayerTiltState[p] = nil
			table.remove(PlayersTable, i)
			continue
		end

		if p.Character == nil then
			table.remove(PlayersTable, i)
			continue
		end

		local hrp   = p.Character:FindFirstChild('HumanoidRootPart')
		local hum   = p.Character:FindFirstChild('Humanoid')
		local torso = p.Character:FindFirstChild('Torso')

		if hrp == nil or hum == nil or torso == nil then continue end

		if not PlayerTiltState[p] then
			PlayerTiltState[p] = {
				currentAngles         = {0, 0, 0},
				currentMomentumFactor = TILT_CONFIG.Walk.MOMENTUM_FACTOR,
				punchAmount           = 0,
				punchActive           = false,
			}
		end

		Calculate(dt, hrp, hum, torso, PlayerTiltState[p], p == Player)
	end
end)