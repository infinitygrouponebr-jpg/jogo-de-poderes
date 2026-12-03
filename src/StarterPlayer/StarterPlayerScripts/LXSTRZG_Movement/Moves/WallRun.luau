--[[
WallRun: running along a wall in the air, and chaining wall to wall (spec section 5: 1.5 s, chainable; camera tilt 7).

	local w = WallRun.new(ctx)
	w:detect(dt)   -- every frame while no move runs (MoveSet)
	w:step(dt)   w:jumpOff()   w:drop()   w:stop()
	w.side         -- "Left" | "Right" while running: the wall's side

Detect: in a jump or fall, not rising faster than RISE_LIMIT (so a wall catches a jump near its top, not at knee
height), moving with the input (MoveDirection . velocity > 0.5) at wallRun.minSpeed or more, with nothing straight
below within 3 + wallRun.clearance. A ray each way across the motion (wallRun.reach long; WorldRay.wall: only
what the body would collide with, never a body) finds a wall: a face within 0.3 of vertical that the motion runs
along (|dir . normal| < 0.7). The same wall (normals within 0.9) can't be taken again within wallRun.regrabTime.
Attach: the charges refill, State WallRunning, the wall-run clip for the side, the camera leans away from the wall
(Feel:setTilt), sparks at the wall foot, SuppressBaseAnim / SuppressLean, and the Motor held.
Run: the wall is felt for each frame (lost: the run ends); the body goes along it at max(Motor speed, sprint), held
HOLD from it (pressing into it would rub speed off), level until wallRun.sinkAfter, then sinking at
wallRun.sinkSpeed, facing along it; the clip's rate follows the speed. It ends after wallRun.time or when the feet come down to the ground.
jumpOff(): off the wall at the run's speed along it, wallRun.jumpOut away from it and wallRun.jumpUp up, the pods
kicking against the push; the launch holds its level velocity until it lands, meets another wall, another move
starts or LAUNCH_TIME runs out (so the next wall in a chain is reached), then lets go of the body: in the air it keeps
the speed it has, and on the ground nothing drives it on. drop(): just lets go.
Every end: the Motor keeps at least sprint speed, the tilt goes back to 0, the sparks stop, the flags clear.
]]
local VFX = require(script.Parent.Parent:WaitForChild("VFX"))
local Sfx = require(script.Parent.Parent:WaitForChild("Sfx"))
local WorldRay = require(script.Parent.Parent:WaitForChild("WorldRay"))

local HOLD = 2.05 -- the root's distance from the wall: the arm just clear of it (rubbing it would cost speed)
local HOLD_GAIN, HOLD_MAX = 10, 8 -- steering toward that distance: studs/s per stud off, capped
local GROUND_GAP = 0.25
local RISE_LIMIT = 15 -- no catch while rising faster than this (studs/s)
local LAUNCH_TIME = 0.6 -- the most a jump-off holds its level velocity

local WallRun = {}
WallRun.__index = WallRun

function WallRun.new(ctx)
	return setmetatable({ ctx = ctx, active = false, lastLeft = -math.huge, launchUntil = 0 }, WallRun)
end

local function level(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function inAir(humanoid: Humanoid): boolean
	local s = humanoid:GetState()
	return s == Enum.HumanoidStateType.Freefall or s == Enum.HumanoidStateType.Jumping
end

function WallRun:detect(_dt: number)
	local ctx = self.ctx
	local cfg = ctx.config.wallRun
	local hum, root = ctx.humanoid, ctx.root
	if self.launchUntil > 0 then
		if os.clock() >= self.launchUntil or hum.FloorMaterial ~= Enum.Material.Air then
			self:cancelLaunch() -- its time is up (the body keeps its speed in the air) or it landed
		else
			ctx.mover:drivePlane(self.launch)
		end
	end
	if not inAir(hum) then
		return
	end
	if root.AssemblyLinearVelocity.Y > RISE_LIMIT then
		return -- still rising fast off a jump: the wall catches you nearer the top
	end
	local v = level(root.AssemblyLinearVelocity)
	local move = level(hum.MoveDirection)
	if v.Magnitude < cfg.minSpeed or move.Magnitude < 0.1 or move.Unit:Dot(v.Unit) <= 0.5 then
		return
	end
	local character = ctx.character
	if WorldRay.cast(character, root.Position, Vector3.new(0, -(3 + cfg.clearance), 0)) then
		return
	end
	local dir = v.Unit
	local right = dir:Cross(Vector3.yAxis).Unit
	for _, try in { { "Right", right }, { "Left", -right } } do
		local hit = WorldRay.wall(character, root.Position, try[2] * cfg.reach)
		if hit and math.abs(hit.Normal.Y) < 0.3 and math.abs(dir:Dot(hit.Normal)) < 0.7 then
			local normal = level(hit.Normal).Unit
			local again = self.lastNormal and normal:Dot(self.lastNormal) > 0.9 and os.clock() - self.lastLeft < cfg.regrabTime
			if not again then
				self:_attach(normal, try[1], dir)
				return
			end
		end
	end
end

-- the launch ends: another move took over (MoveSet:begin), it landed, or its LAUNCH_TIME ran out
function WallRun:cancelLaunch()
	if self.launchUntil > 0 then
		self.launchUntil = 0
		if not self.ctx.moveSet.active then
			self.ctx.mover:release()
		end
	end
end

function WallRun:_attach(normal: Vector3, side: string, dir: Vector3)
	local ctx = self.ctx
	local cfg = ctx.config.wallRun
	local root = ctx.root
	if not ctx.moveSet:begin("WallRun") then
		return
	end
	self.launchUntil = 0
	self.active, self.side, self.normal, self.elapsed = true, side, normal, 0
	self.tangent = level(dir - normal * dir:Dot(normal)).Unit
	self.speed = math.max(ctx.motor.speed, ctx.config.sprint)
	ctx.pack:refill()
	ctx.state:enter("WallRunning")
	ctx.motor:hold(true)
	ctx.motor.speed = self.speed
	root:SetAttribute("SuppressBaseAnim", true)
	root:SetAttribute("SuppressLean", true)
	self.clip = "Rift/WallRun" .. side
	self.track = ctx.anim:play(self.clip, 0.1)
	local foot = Instance.new("Attachment")
	foot.Name = "MovementWallFoot"
	foot.Parent = root
	self.foot = foot
	self.sparks = VFX.loop("WallSparks", foot)
	ctx.pack:aim(-normal + Vector3.yAxis * 0.5, cfg.time) -- the pods hold you to the wall and up
	self:step(0)
end

function WallRun:step(dt: number)
	if not self.active then
		return
	end
	local ctx = self.ctx
	local cfg = ctx.config.wallRun
	local root = ctx.root
	self.elapsed += dt
	-- ground contact: the feet within GROUND_GAP of something below (the Humanoid's own floor check reaches further
	-- down than the feet, so a run low on a wall would read as grounded)
	if WorldRay.cast(ctx.character, root.Position, Vector3.new(0, -(3 + GROUND_GAP), 0)) then
		self:_finish("ground")
		return
	end
	if self.elapsed >= cfg.time then
		self:_finish("time")
		return
	end
	local hit = WorldRay.wall(ctx.character, root.Position, -self.normal * (cfg.reach + 0.5))
	if not hit or math.abs(hit.Normal.Y) >= 0.3 then
		self:_finish("lost")
		return
	end
	self.normal = level(hit.Normal).Unit
	local along = level(self.tangent - self.normal * self.tangent:Dot(self.normal))
	if along.Magnitude > 1e-3 then
		self.tangent = along.Unit
	end
	self.speed = math.max(ctx.motor.speed, ctx.config.sprint)
	ctx.motor.speed = self.speed
	local vy = if self.elapsed < cfg.sinkAfter then 0 else -cfg.sinkSpeed
	local toward = math.clamp((hit.Distance - HOLD) * HOLD_GAIN, -HOLD_MAX, HOLD_MAX)
	ctx.mover:drive(self.tangent * self.speed - self.normal * toward + Vector3.yAxis * vy)
	ctx.mover:face(self.tangent)
	if self.track then
		self.track:AdjustSpeed(math.clamp(self.speed / 30, 0.8, 1.6))
	end
	-- lean the view away from the wall: the camera's up tips toward the wall's normal
	local right = workspace.CurrentCamera.CFrame.RightVector
	ctx.feel:setTilt(if right:Dot(self.normal) >= 0 then cfg.tilt else -cfg.tilt)
	self.foot.WorldCFrame = CFrame.lookAt(hit.Position + Vector3.new(0, -2.4, 0) + self.normal * 0.1,
		hit.Position + Vector3.new(0, -2.4, 0) + self.normal * 0.1 + self.tangent)
end

function WallRun:jumpOff()
	if not self.active then
		return
	end
	local ctx = self.ctx
	local cfg = ctx.config.wallRun
	local normal, tangent, speed = self.normal, self.tangent, self.speed
	self:_finish("jump")
	local v = tangent * speed + normal * cfg.jumpOut
	ctx.root.AssemblyLinearVelocity = v + Vector3.yAxis * cfg.jumpUp
	-- hold the level velocity while the launch flies (the Humanoid's air steering would eat the push off the wall)
	self.launch = v
	self.launchUntil = os.clock() + LAUNCH_TIME
	ctx.mover:drivePlane(v)
	ctx.pack:aim(normal * cfg.jumpOut + Vector3.yAxis * cfg.jumpUp, 0.3)
	VFX.play("Boost", nil, { nozzles = ctx.pack.nozzles, small = true })
	Sfx.play(ctx.config.sounds.dodge, 0.5)
end

function WallRun:drop()
	if self.active then
		self:_finish("drop")
	end
end

function WallRun:_finish(how: string)
	local ctx = self.ctx
	local root = ctx.root
	self.active = false
	ctx.mover:release()
	if how ~= "jump" and root.Parent then
		-- carry on along the wall, not into it
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = self.tangent * self.speed + Vector3.yAxis * v.Y
	end
	ctx.motor.speed = math.max(self.speed, ctx.config.sprint)
	ctx.motor:hold(false)
	ctx.feel:setTilt(0)
	if self.sparks then
		self.sparks.stop()
		self.sparks = nil
	end
	if self.foot then
		local foot = self.foot
		self.foot = nil
		task.delay(0.7, function()
			foot:Destroy()
		end)
	end
	if root.Parent then
		root:SetAttribute("SuppressBaseAnim", nil)
		root:SetAttribute("SuppressLean", nil)
	end
	ctx.anim:stop(self.clip, 0.15)
	ctx.pack:rest()
	self.lastNormal, self.lastLeft, self.side = self.normal, os.clock(), nil
	ctx.state:enter(if how == "ground" then ctx.motor:locomotionState() else "Airborne")
	ctx.moveSet:finish("WallRun")
end

function WallRun:stop()
	self:cancelLaunch()
	if self.active then
		self:_finish("drop")
	end
end

function WallRun:destroy()
	self:stop()
end

return WallRun
