--[[
Slide: crouch (X / the touch AGACHAR button) while running or sprinting (jogo: from run speed up; spec section 5: +16
speed since 14 Oct; a slide-hop keeps 90%), lasting while the speed
does (15 Oct, Flynn: "make it so sliding slides as long as u have the momentum for it so people can do insane like
grapple slide into the ground going super fast then grapple again gain more monetum"; "make slides gain speed when
going down hill stuff like that like apex legends"; spec 2026-10-15-momentum-design s5).

	local s = Slide.new(ctx)
	s:try(from?, on?) -> boolean   s:step(dt)   s:hop()   s:stop()
	s:slopeAt(at) -> (pull, normal?)   -- gravity's pull along the floor under `at` x slide.slope (RiftLines' too)

On the ground, not crouched, with no other move running, at run speed or faster by the body's real level speed (the
largest of the Motor's, the body's and a carry's: ctx.momentum, which hands its speed over); `from` (a landing's level
velocity: MoveSet's landing slide; the line's, as Rift Lines' line slide hands over, `on`: its clips already playing,
no new start, no boost: it carries on) waives the sprint floor. It starts at that speed, no cap, plus slide.boost if
slide.boostCooldown has passed since the last boost (with an FOV punch and the pods kicking back); a landing's roll
gives way to it. The direction starts as the level velocity; the body slides along it (level only, so the ground and
gravity still act) while the speed falls by slide.friction + slide.drag x the speed a second, plus slide.slope x
gravity's pull along the floor on the slide's way (down a slope it gains, up one it loses faster), and the Motor holds
that speed. (14 Oct night, Flynn: "make it so u can turn when in slides ... not very sharp abrupt turns but if u move ur
camera around beacuse its an ots system the slide should go with it") it turns toward the move input at slide.steer
deg/s, the body facing it: the input is camera-relative, so W held follows the view. An input more than
slide.steerCone deg off the slide (backward) doesn't steer, and with none it keeps its line.
It ends under run speed, when blocked (under 30% of the commanded travel over 0.05 s), after slide.maxTime (a safety)
or off a ledge (no floor for 0.05 s: Airborne, the speed carried on in the carry). hop() ends it with a jump that keeps
slide.hopKeep of the speed (the carry flies it on over the cap); stop() (a hook pressed: its cable flies on the carry)
hands the speed to the carry too.
Clips: Rift/SlideStart (1.2x) then Rift/Sliding from 0.4 s; both fade out at the end. SuppressBaseAnim and
SuppressLean hold while sliding. Effects: the SlideTrail loop at the feet and the slide sound loop.
The jet slide (14 Oct evening, Flynn: "if c is pressed to start a slide make the thruster activate a little giving more
of a boost allways and if its held it dose the boosted slide until run out of booster"; "if u jump from that boosted
slide u go even higher"; MovementConfig slide.jet): a boosted start also puffs the pack's jets (RiftFX.thrustJets at
jet.puffPower for jet.puff s). While crouch stays held (Input:crouchHeld) and the thrust has fuel (Hover:burn: the
ThrustBar shows it), the jets fire at full power, the speed climbs toward the larger of jet.speed and its speed as the
burn began at jet.accel, losing nothing; let go or out of fuel, it coasts out as a slide does. A hop within jet.window s
of a burn rises jet.hop studs (the Humanoid's own jump is about 7).
]]
local RunService = game:GetService("RunService")

local VFX = require(script.Parent.Parent:WaitForChild("VFX"))
local WorldRay = require(script.Parent.Parent:WaitForChild("WorldRay"))
local Sfx = require(script.Parent.Parent:WaitForChild("Sfx"))
local RiftFX = require(script.Parent.Parent:WaitForChild("RiftFX"))

local BLOCK_WINDOW = 0.05
local BLOCK_SHARE = 0.3
local LEDGE_GRACE = 0.05
local START_RATE = 1.2
local LOOP_AT = 0.4
local FLOOR_RAY = 4 -- studs down from the root a slope's floor is looked for (the feet are 3 below it)
local DOWN = Vector3.new(0, -1, 0)

local Slide = {}
Slide.__index = Slide

function Slide.new(ctx)
	return setmetatable({ ctx = ctx, lastBoost = -math.huge }, Slide)
end

local function level(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Slide:try(from: Vector3?, on: boolean?): boolean
	local ctx = self.ctx
	local cfg, slide = ctx.config, ctx.config.slide
	local root, hum = ctx.root, ctx.humanoid
	if ctx.moveSet.active or hum.FloorMaterial == Enum.Material.Air then
		return false
	end
	if root:GetAttribute("IsCrouching") or root:GetAttribute("IsCrawling") then
		return false
	end
	-- the body's real speed: a landing's (from), a carry's, the body's, at least the Motor's
	local carried = ctx.momentum and ctx.momentum.v
	local v = level(from or carried or root.AssemblyLinearVelocity)
	local speed = if from then v.Magnitude else math.max(v.Magnitude, ctx.motor.speed)
	if not from and speed < cfg.run - 1 then -- correndo (run ou sprint) + agachar: desliza (antes só no sprint)
		return false
	end
	-- o Motor guarda a velocidade um tempo depois de parar: o corpo tem de estar mesmo se movendo (parado + agachar agacha)
	if not from and v.Magnitude < cfg.run * 0.5 then
		return false
	end
	local dir = if v.Magnitude > 1 then v.Unit else level(root.CFrame.LookVector).Unit
	if not ctx.moveSet:begin("Slide") then -- the carry gives its speed up to us (Momentum:yield("Slide"))
		return false
	end
	if ctx.landing and ctx.landing.roll.IsPlaying then
		ctx.landing.roll:Stop(0.1) -- a landing slide, not the landing's roll
	end
	local boosted = not on and os.clock() - self.lastBoost >= slide.boostCooldown -- a hand-over carries on, unboosted
	self.speed = speed + (if boosted then slide.boost else 0) -- no cap: the slide carries what the body has
	if boosted then
		self.lastBoost = os.clock()
	end
	self.dir, self.elapsed, self.airTime, self.active = dir, 0, 0, true
	self.burning, self.burnFrom, self.burntAt = false, 0, -math.huge
	self.trail = { { t = 0, p = root.Position } }

	ctx.state:enter("Sliding")
	ctx.motor:hold(true)
	ctx.motor.speed = self.speed
	ctx.mover:face(dir)
	ctx.mover:drivePlane(dir * self.speed)
	root:SetAttribute("SuppressBaseAnim", true)
	root:SetAttribute("SuppressLean", true)
	if on then -- the line slide hands over: its clips play on (no new start), the loop from now
		if not ctx.anim:track("Rift/Sliding").IsPlaying then
			ctx.anim:play("Rift/Sliding", 0.2)
		end
		ctx.anim:stop("Rift/SlideStart", 0.2)
		self.looping = true
	else
		ctx.anim:play("Rift/SlideStart", 0.05, START_RATE)
		self.looping = false
	end

	local feet = Instance.new("Attachment")
	feet.Name = "MovementSlideFeet"
	feet.CFrame = CFrame.new(0, -2.8, 0.4)
	feet.Parent = root
	self.feet = feet
	self.trailFx = VFX.loop("SlideTrail", feet)
	self.sound = Sfx.loop(cfg.sounds.slide, 0.5, root)
	if boosted then
		ctx.feel:punch(cfg.fov.punchBoost)
		ctx.pack:aim(dir, 0.25)
		VFX.play("Boost", nil, { nozzles = ctx.pack.nozzles, small = true })
		self.jets = RiftFX.thrustJets(ctx, slide.jet.puffPower) -- the jets' puff
		self.puffUntil = os.clock() + slide.jet.puff
	end
	return true
end

-- the jets: full while burning, else the start's puff until it's over, then off
function Slide:_jets(burning: boolean)
	if burning then
		if self.jets then
			self.jets.setPower(1)
		else
			self.jets = RiftFX.thrustJets(self.ctx, 1)
		end
		self.puffUntil = 0
	elseif self.jets and os.clock() >= (self.puffUntil or 0) then
		self.jets.stop()
		self.jets = nil
	end
end

-- turns the slide toward the move input, at most slide.steer deg/s, unless it's past slide.steerCone
function Slide:_steer(dt: number)
	local ctx = self.ctx
	local slide = ctx.config.slide
	local move = level(ctx.humanoid.MoveDirection)
	if move.Magnitude < 0.1 then
		return
	end
	local want = move.Unit
	local off = math.acos(math.clamp(self.dir:Dot(want), -1, 1))
	if off < 1e-3 or off > math.rad(slide.steerCone) then
		return
	end
	local turn = math.min(off, math.rad(slide.steer) * dt)
	local side = if self.dir:Cross(want).Y < 0 then -1 else 1
	self.dir = level(CFrame.Angles(0, side * turn, 0):VectorToWorldSpace(self.dir)).Unit
	ctx.mover:face(self.dir)
end

-- gravity's pull along the floor under `at` (downhill), x slide.slope (studs/s^2), and the floor's normal (nil and no
-- pull with no floor within FLOOR_RAY): the slide's slope, and the line slide's (RiftLines)
function Slide:slopeAt(at: Vector3): (Vector3, Vector3?)
	local ctx = self.ctx
	local hit = WorldRay.cast(ctx.character, at, DOWN * FLOOR_RAY)
	if not hit then
		return Vector3.zero, nil
	end
	local n = hit.Normal
	local g = Vector3.new(0, -workspace.Gravity, 0)
	return (g - n * g:Dot(n)) * ctx.config.slide.slope, n
end

-- the slope's pull on the slide's way (+ downhill)
function Slide:_slope(): number
	return (self:slopeAt(self.ctx.root.Position)):Dot(self.dir)
end

function Slide:_blocked(): boolean
	local trail = self.trail
	local now = trail[#trail]
	for i = #trail - 1, 1, -1 do
		local past = trail[i]
		if now.t - past.t >= BLOCK_WINDOW then
			return level(now.p - past.p).Magnitude < BLOCK_SHARE * self.speed * (now.t - past.t)
		end
	end
	return false
end

function Slide:step(dt: number)
	if not self.active then
		return
	end
	local ctx = self.ctx
	local slide = ctx.config.slide
	local jet = slide.jet
	local hover = ctx.moveSet.moves.Hover
	local burning = ctx.input:crouchHeld() and hover ~= nil and hover:burn(dt)
	self.elapsed += dt
	if burning then
		if not self.burning then
			self.burnFrom = self.speed -- the burn climbs toward the larger of jet.speed and this
		end
		self.burntAt = os.clock()
		local top = math.max(jet.speed, self.burnFrom)
		self.speed += math.min(jet.accel * dt, math.max(0, top - self.speed))
		ctx.pack:aim(self.dir, 0.2)
	else
		self.speed = math.max(0, self.speed + (self:_slope() - slide.friction - slide.drag * self.speed) * dt)
	end
	self.burning = burning
	self:_jets(burning)
	self:_steer(dt)
	ctx.motor.speed = self.speed
	ctx.mover:drivePlane(self.dir * self.speed)
	table.insert(self.trail, { t = self.elapsed, p = ctx.root.Position })
	if not self.looping and self.elapsed >= LOOP_AT then
		self.looping = true
		ctx.anim:play("Rift/Sliding", 0.15)
	end
	if ctx.humanoid.FloorMaterial == Enum.Material.Air then
		self.airTime += dt
	else
		self.airTime = 0
	end
	if self.airTime >= LEDGE_GRACE then
		self:_finish("ledge")
	elseif self.elapsed >= slide.maxTime or self.speed < ctx.config.run or self:_blocked() then
		self:_finish("end")
	end
end

function Slide:hop()
	if not self.active then
		return
	end
	local ctx = self.ctx
	local keep = self.speed * ctx.config.slide.hopKeep
	local jet = ctx.config.slide.jet
	local jetHop = os.clock() - self.burntAt <= jet.window
	self:_finish("hop")
	ctx.motor.speed = keep
	local root = ctx.root
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(self.dir.X * keep, v.Y, self.dir.Z * keep)
	if ctx.momentum then
		ctx.momentum:carry(self.dir * keep, true) -- over the cap, the hop flies on (off the floor it leaves)
	end
	ctx.humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	ctx.anim:play("Rift/SlideHop", 0.05)
	ctx.state:enter("Airborne")
	if jetHop then -- out of the jet slide: higher, over the Humanoid's own jump impulse
		local up = math.sqrt(2 * workspace.Gravity * jet.hop)
		local function lift()
			if root.Parent then
				local now = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = Vector3.new(now.X, math.max(now.Y, up), now.Z)
			end
		end
		lift()
		RunService.PostSimulation:Once(lift)
		ctx.pack:aim(Vector3.yAxis, 0.3)
		VFX.play("Boost", nil, { nozzles = ctx.pack.nozzles, ring = true })
	end
end

-- how: "end" (speed, blocked or maxTime), "ledge" (slid off: the speed carries on in the air), "hop", "stop" (ended
-- from outside: a hook's cable flies on its speed); a ledge's and a stop's speed go to the carry (over the cap)
function Slide:_finish(how: string)
	local ctx = self.ctx
	local root = ctx.root
	self.active = false
	ctx.mover:release()
	if how == "ledge" and root.Parent then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(self.dir.X * self.speed, v.Y, self.dir.Z * self.speed)
	end
	ctx.motor.speed = self.speed
	ctx.motor:hold(false)
	if root.Parent then
		root:SetAttribute("SuppressBaseAnim", nil)
		root:SetAttribute("SuppressLean", nil)
	end
	ctx.anim:stop("Rift/SlideStart", 0.15)
	ctx.anim:stop("Rift/Sliding", 0.15)
	if self.jets then
		self.jets.stop()
		self.jets = nil
	end
	if self.trailFx then
		self.trailFx.stop()
		self.trailFx = nil
	end
	if self.feet then
		local feet = self.feet
		self.feet = nil
		task.delay(0.7, function()
			feet:Destroy()
		end)
	end
	if self.sound then
		Sfx.stop(self.sound, 0.2)
		self.sound = nil
	end
	if how ~= "hop" then
		ctx.state:enter(ctx.motor:locomotionState())
	end
	ctx.moveSet:finish("Slide")
	if (how == "ledge" or how == "stop") and ctx.momentum then
		ctx.momentum:carry(self.dir * self.speed)
	end
end

function Slide:stop()
	if self.active then
		self:_finish("stop")
	end
end

return Slide
