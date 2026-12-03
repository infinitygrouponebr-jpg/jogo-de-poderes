--[[
AirDash: a dash in the air on a Rift Pack charge (spec section 5: 12 studs over 0.2 s).

	local a = AirDash.new(ctx)
	a:try() -> boolean   a:step(dt)   a:stop()
	a:handOff() -> Vector3?   -- a grapple fired mid-dash takes the dash over (RiftLines): the dash's velocity

In a jump or fall, with no other move running and a charge to spend. Along the move input, else where the camera
looks (level). The body is driven level (no gravity) at airDash.distance / airDash.time; it ends after that time, or
early when blocked (under 30% of the commanded travel over 0.05 s). It leaves at max(speed, airDash.exitSpeed) along
the dash, level, and the Motor's speed is at least the exit speed, so the momentum carries on. State is Dodging
without i-frames (the dodge is the defensive move; the air dash is movement), then Airborne.
Effects: a dash clip for the direction (the body turns to face a forward dash), the pods kicking against the push, the
boost (thruster VFX and a ring whose normal is the dash, at the start), an FOV punch and the thruster sound.
]]
local VFX = require(script.Parent.Parent:WaitForChild("VFX"))
local Sfx = require(script.Parent.Parent:WaitForChild("Sfx"))

local BLOCK_WINDOW = 0.05
local BLOCK_SHARE = 0.3
local CLIP_RATE = 1.2

local AirDash = {}
AirDash.__index = AirDash

function AirDash.new(ctx)
	return setmetatable({ ctx = ctx }, AirDash)
end

local function level(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- in a jump or a fall; or off the ground by the floor sensor (MoveSet's own test): a body driven off the ground (a Rift
-- Lines pull) keeps the Humanoid's Running state for ~0.3 s, and a dodge that cut its line then did nothing
local function inAir(humanoid: Humanoid): boolean
	local s = humanoid:GetState()
	return s == Enum.HumanoidStateType.Freefall or s == Enum.HumanoidStateType.Jumping
		or humanoid.FloorMaterial == Enum.Material.Air
end

function AirDash:try(): boolean
	local ctx = self.ctx
	local cfg = ctx.config.airDash
	local root, hum = ctx.root, ctx.humanoid
	if ctx.moveSet.active or not inAir(hum) then
		return false
	end
	local input = level(hum.MoveDirection)
	local look = level(workspace.CurrentCamera.CFrame.LookVector)
	local dir = if input.Magnitude > 0.1 then input.Unit elseif look.Magnitude > 1e-3 then look.Unit
		else level(root.CFrame.LookVector).Unit
	if os.clock() - (self.lastAt or 0) < 0.7 then -- tempo de recarga: evita dash em sequência
		return false
	end
	if not ctx.stamina:can("AirDash") then -- stamina: evita spam de dash
		return false
	end
	if not ctx.pack:spend() then
		return false
	end
	if not ctx.moveSet:begin("AirDash") then
		ctx.pack:refill()
		return false
	end
	ctx.stamina:spend(nil, "AirDash")
	self.lastAt = os.clock()
	self.dir, self.elapsed, self.active = dir, 0, true
	self.speed = cfg.distance / cfg.time
	self.trail = { { t = 0, p = root.Position } }
	local start = root.Position

	ctx.state:enter("Dodging")
	ctx.motor:hold(true)
	ctx.mover:drive(dir * self.speed)
	root:SetAttribute("SuppressBaseAnim", true)

	local facing = level(root.CFrame.LookVector).Unit
	local ahead = dir:Dot(facing)
	local right = dir:Dot(level(root.CFrame.RightVector).Unit)
	if ahead >= 0.7 then
		self.clip = "Rift/DashForward"
		ctx.mover:face(dir)
	elseif ahead <= -0.7 then
		self.clip = "Rift/DashBack"
	else
		self.clip = if right > 0 then "Rift/DashRight" else "Rift/DashLeft"
	end
	local track = ctx.anim:play(self.clip, 0.05, CLIP_RATE)
	self.clipEnds = os.clock() + (if track.Length > 0 then track.Length / CLIP_RATE else 0.5)

	ctx.pack:aim(dir, cfg.time + 0.1)
	local ring = CFrame.fromMatrix(start, dir:Cross(Vector3.yAxis).Unit, dir) -- the ring's normal (its Y) along the dash
	VFX.play("Boost", ring, { nozzles = ctx.pack.nozzles, ring = true })
	ctx.feel:punch(ctx.config.fov.punchBoost)
	Sfx.play(ctx.config.sounds.boost, 0.6, { cut = 0.7 })
	return true
end

function AirDash:_blocked(): boolean
	local trail = self.trail
	local now = trail[#trail]
	for i = #trail - 1, 1, -1 do
		local past = trail[i]
		if now.t - past.t >= BLOCK_WINDOW then
			return (now.p - past.p).Magnitude < BLOCK_SHARE * self.speed * (now.t - past.t)
		end
	end
	return false
end

function AirDash:step(dt: number)
	if not self.active then
		return
	end
	self.elapsed += dt
	table.insert(self.trail, { t = self.elapsed, p = self.ctx.root.Position })
	local blocked = self:_blocked()
	if self.elapsed >= self.ctx.config.airDash.time or blocked then
		self:_finish(blocked)
	end
end

function AirDash:_finish(blocked: boolean)
	local ctx = self.ctx
	local root = ctx.root
	local exit = ctx.config.airDash.exitSpeed
	self.active = false
	ctx.mover:release()
	if root.Parent then
		-- leave level along the dash, at the exit speed or better (into a wall: no speed into it)
		local speed = if blocked then 0 else math.max(ctx.motor.speed, exit)
		root.AssemblyLinearVelocity = self.dir * speed
		ctx.motor.speed = if blocked then ctx.motor.speed else speed
	end
	ctx.motor:hold(false)
	local clipEnds = self.clipEnds
	task.delay(math.max(0, clipEnds - os.clock()), function()
		if root.Parent and not self.active then
			root:SetAttribute("SuppressBaseAnim", nil)
		end
	end)
	ctx.state:enter(ctx.motor:locomotionState())
	ctx.moveSet:finish("AirDash")
end

-- a grapple takes the dash over: it ends as if it ran its time (the body leaves along it at the exit speed or better);
-- the dash's own velocity
function AirDash:handOff(): Vector3?
	if not self.active then
		return nil
	end
	local v = self.dir * self.speed
	self:_finish(false)
	return v
end

function AirDash:stop()
	if self.active then
		self:_finish(true)
	end
	if self.ctx.root.Parent then
		self.ctx.root:SetAttribute("SuppressBaseAnim", nil)
	end
end

return AirDash
