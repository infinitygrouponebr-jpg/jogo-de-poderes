--[[
Motor: momentum, gaits, speed ownership and fall gravity for one character (spec section 5).

	local m = Motor.new(character, config, state, input)
	m.speed / m.grounded / m.gait ("walk" | "run" | "sprint")
	m:boost(10)  m:setFloor(30, 1.5)  m:scale(0.9)  m:resetToBase()
	m:hold(true)                     -- a move owns the speed (see below); m:hold(false) hands it back
	m:limit(8)                       -- step 7's guard: the speed at most 8 while set; m:limit(nil) lifts it
	m:locomotionState() -> "Idle" | "Walking" | "Running" | "Sprinting" | "Airborne"
	m.Landed:Connect(function(fallHeight, downSpeed, horizSpeed) end)
	m.Stepped:Connect(function(dt) end) -- after each step (the move set runs here, so it always follows the Motor)

It owns Humanoid.WalkSpeed except while the kit's Crouching has the character crouched or crawling (HRP attributes
IsCrouching / IsCrawling), when it follows Crouching's speed instead. Gaits: moving walks; holding run while moving
forward runs, and after sprintAfter of running it sprints. Every simulation step:
- on the ground the speed climbs to the gait's speed (0 to run in accelTime, run to sprint in sprintRampTime). Above
  it, a boost bleeds off at boostFriction while above sprint, then a dropped gait falls fast (sprint to walk in
  gaitDropTime). No move input for stopResetTime drops it to 0 and restarts the sprint build; pushing into a wall for
  blockedResetTime drops it to the gait's speed;
- in a jump or fall it holds, but steering never drops it under walk (a jump from standing still moves);
- climbing goes at walk, whatever the momentum;
- falling, an extra (fallGravity - 1) x gravity pulls down (a world-space VectorForce on the root).
Landings (Landed) measure jumps and falls only (Humanoid Jumping / Freefall): a climb isn't one, though
FloorMaterial reads Air on a ladder too.
While held (a Rift move runs), the speed is the move's: the Motor leaves it alone but still writes WalkSpeed, measures
landings and pulls with fall gravity.
]]
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage:WaitForChild("LXSTRZG_Movement"):WaitForChild("Signal"))

local GAIT_STATE = { walk = "Walking", run = "Running", sprint = "Sprinting" }
local TILT_SETTLE = 0.1 -- seconds the speed must hold before the stick's tilt is read from the body

local Motor = {}
Motor.__index = Motor

function Motor.new(character: Model, config, state, input)
	local self = setmetatable({}, Motor)
	self.config, self.state, self.input = config, state, input
	self.humanoid = character:WaitForChild("Humanoid") :: Humanoid
	self.root = character:WaitForChild("HumanoidRootPart") :: BasePart
	self.speed = 0
	self.gait, self.runTime = "walk", 0
	self.tilt, self.steadyTime, self.lastSpeed = nil, 0, 0
	self.grounded = true
	self.floorSpeed, self.floorUntil = 0, 0
	self.idleTime, self.blockedTime = 0, 0
	self.airPeakY, self.airMinVy = nil, 0
	self.held = false
	self.limitSpeed = nil :: number?
	self.Landed = Signal.new()
	self.Stepped = Signal.new()

	local attachment = Instance.new("Attachment")
	attachment.Name = "MovementGravity"
	attachment.Parent = self.root
	local force = Instance.new("VectorForce")
	force.Name = "MovementGravity"
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.ApplyAtCenterOfMass = true
	force.Force = Vector3.zero
	force.Parent = self.root
	self.attachment, self.gravity = attachment, force

	self.connection = RunService.PreSimulation:Connect(function(dt)
		self:step(dt)
	end)
	return self
end

function Motor:boost(amount: number)
	self.speed = math.clamp(self.speed + amount, 0, self.config.cap)
end

-- keep the speed at least `speed` for `seconds` (wall runs)
function Motor:setFloor(speed: number, seconds: number)
	self.floorSpeed, self.floorUntil = speed, os.clock() + seconds
end

function Motor:scale(f: number)
	self.speed = math.clamp(self.speed * f, 0, self.config.cap)
end

function Motor:resetToBase()
	self.speed = math.min(self.speed, self.config[self.gait])
end

function Motor:hold(on: boolean)
	self.held = on
end

function Motor:limit(speed: number?)
	self.limitSpeed = speed
end

-- the locomotion state step would set now (a move hands State back with state:enter(motor:locomotionState()))
function Motor:locomotionState(): string
	local hum = self.humanoid
	if hum.FloorMaterial == Enum.Material.Air then
		return "Airborne"
	elseif hum.MoveDirection.Magnitude <= 0.1 then
		return "Idle"
	end
	return GAIT_STATE[self.gait]
end

-- This step's gait. Run held while moving forward runs, and sprints once it has run for sprintAfter. Moving
-- off-forward walks but only pauses the sprint build (a sharp turn keeps it); letting go of run or crouching
-- restarts it. With no move input the gait holds (the stop reset restarts the build).
function Motor:_gait(dt: number, moving: boolean, crouched: boolean): string
	if crouched then
		self.runTime = 0
		return "walk"
	end
	if not moving then
		return self.gait
	end
	if not self.input:wantsRun(self.tilt) then
		self.runTime = 0
		return "walk"
	end
	if self.humanoid.MoveDirection.Unit:Dot(self.root.CFrame.LookVector) < self.config.sprintCone then
		return "walk"
	end
	self.runTime += dt
	return if self.runTime >= self.config.sprintAfter then "sprint" else "run"
end

-- The move stick's tilt. Humanoid.MoveDirection is always a unit vector, but the body moves at WalkSpeed x tilt, so
-- it's read from the body's speed once the speed has held for TILT_SETTLE. nil until read; a full stop forgets it.
function Motor:_readTilt(dt: number, steady: boolean, velocity: Vector3)
	if steady and math.abs(self.speed - self.lastSpeed) <= 0.01 then
		self.steadyTime += dt
		local walkSpeed = self.humanoid.WalkSpeed
		if self.steadyTime >= TILT_SETTLE and walkSpeed > 1 then
			self.tilt = math.clamp(Vector3.new(velocity.X, 0, velocity.Z).Magnitude / walkSpeed, 0, 1)
		end
	else
		self.steadyTime = 0
	end
	self.lastSpeed = self.speed
end

function Motor:step(dt: number)
	local cfg = self.config
	local hum, root = self.humanoid, self.root
	if not root.Parent or hum.Health <= 0 then
		return
	end
	dt = math.min(dt, 0.1)
	local velocity = root.AssemblyLinearVelocity
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	local humanoidState = hum:GetState()
	local airborne = humanoidState == Enum.HumanoidStateType.Freefall or humanoidState == Enum.HumanoidStateType.Jumping
	local climbing = humanoidState == Enum.HumanoidStateType.Climbing
	local moving = hum.MoveDirection.Magnitude > 0.1
	local crouched = root:GetAttribute("IsCrouching") == true or root:GetAttribute("IsCrawling") == true
	self.gait = self:_gait(dt, moving, crouched)

	-- landings: a jump or fall, measured from its top
	if airborne then
		local y = root.Position.Y
		self.airPeakY = math.max(self.airPeakY or y, y)
		self.airMinVy = math.min(self.airMinVy, velocity.Y)
	elseif grounded and self.airPeakY then
		local fallHeight = self.airPeakY - root.Position.Y
		self.Landed:Fire(fallHeight, -self.airMinVy, Vector3.new(velocity.X, 0, velocity.Z).Magnitude)
		self.airPeakY, self.airMinVy = nil, 0
	elseif not grounded then
		-- climbing (or swimming): no fall to land from; a drop off it measures from where it starts
		self.airPeakY, self.airMinVy = nil, 0
	end
	self.grounded = grounded

	-- fall gravity
	if airborne and velocity.Y < 0 then
		self.gravity.Force = Vector3.new(0, -root.AssemblyMass * workspace.Gravity * (cfg.fallGravity - 1), 0)
	else
		self.gravity.Force = Vector3.zero
	end

	-- momentum
	if self.held then
		-- a move owns the speed
	elseif crouched then
		self.speed = hum.WalkSpeed
	elseif climbing then
		self.speed = cfg.walk
	elseif grounded then
		local base = cfg[self.gait]
		if not moving then
			self.idleTime += dt
			if self.idleTime >= cfg.stopResetTime then
				self.speed = 0
				self.runTime = 0
				self.tilt = nil
			end
		else
			self.idleTime = 0
			if self.speed < base then
				local rate = if self.speed < cfg.run then cfg.run / cfg.accelTime else (cfg.sprint - cfg.run) / cfg.sprintRampTime
				self.speed = math.min(base, self.speed + rate * dt)
			elseif self.speed > cfg.sprint then
				-- a boost bleeds off slowly...
				self.speed = math.max(cfg.sprint, self.speed - cfg.boostFriction * dt)
			elseif self.speed > base then
				-- ...and a dropped gait fast
				self.speed = math.max(base, self.speed - (cfg.sprint - cfg.walk) / cfg.gaitDropTime * dt)
			end
			-- pushing into a wall above the gait's speed: momentum is lost
			local actual = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			if self.speed > base and actual < self.speed * 0.35 then
				self.blockedTime += dt
				if self.blockedTime >= cfg.blockedResetTime then
					self.speed = base
				end
			else
				self.blockedTime = 0
			end
		end
	elseif moving then
		-- in the air the speed holds, but steering never drops under a walk (a jump from standing still moves)
		self.speed = math.max(self.speed, cfg.walk)
	end
	if os.clock() < self.floorUntil and not self.held then
		self.speed = math.max(self.speed, self.floorSpeed)
	end
	self.speed = math.clamp(self.speed, 0, self.limitSpeed or cfg.cap)
	self:_readTilt(dt, grounded and moving and not crouched, velocity)

	if not crouched then
		-- standing still keeps WalkSpeed at walk: nothing moves without input, the kit's Turning divides by it, and
		-- the kit's sprint dust and run bob (WalkSpeed >= 20) stay off
		local walkSpeed = if moving or not grounded then math.max(self.speed, 0.5) else cfg.walk
		-- (your game can slow the body: the root's MovementSlowUntil attribute, server time, scales it by its
		-- MovementSlow attribute while it lasts)
		local slowUntil = root:GetAttribute("MovementSlowUntil")
		if type(slowUntil) == "number" and slowUntil > workspace:GetServerTimeNow() then
			walkSpeed *= math.clamp(root:GetAttribute("MovementSlow") or 1, 0, 3)
		end
		hum.WalkSpeed = walkSpeed
	end

	self.state:setLocomotion(if not grounded then "Airborne" elseif not moving then "Idle" else GAIT_STATE[self.gait])
	self.Stepped:Fire(dt)
end

function Motor:destroy()
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
	self.gravity:Destroy()
	self.attachment:Destroy()
	self.Landed:DisconnectAll()
	self.Stepped:DisconnectAll()
end

return Motor
