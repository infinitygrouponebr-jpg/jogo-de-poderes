--[[
Momentum: one carry for speed over the Motor's cap (spec docs/superpowers/specs/2026-10-15-momentum-design.md s3; Flynn,
15 Oct: "grapple slide into the ground going super fast then grapple again gain more monetum"). The Motor clamps its
own speed to the cap, so speed over it lives only while something drives the body: this does, between the moves.

	local m = Momentum.new(ctx)
	m:carry(v, leaving?)      -- the level part of v flies on, when it's over the cap (else nothing); leaving: the body
	                          -- is leaving the floor (a slide's hop), which doesn't end it (the floor sensor reads the
	                          -- floor a few frames into the jump) until the body is off it, LEAVE s at most
	m:yield(by)               -- a move begins (MoveSet:begin(by)): a line ("RiftLines") keeps it flying to its bite
	                          -- (on the ground too: a hook from a slide); a slide ("Slide") takes it (it reads m.v
	                          -- first); anything else ends it (stop)
	m:take() -> Vector3?      -- it ends quietly, its level velocity returned: the taker drives the body on from it (a
	                          -- line's bite)
	m:stop()                  -- it ends: the Mover lets go (unless a move has it), the Motor taking the level speed up
	                          -- to its cap
	m.v                       -- its level velocity while it carries, else nil
	m:destroy()

While it carries, the level speed eases at momentum.carryDrag studs/s^2 toward the cap, turning momentum.carryTurn deg/s
toward the move input, and the Mover drives the plane (gravity acts on the vertical). It ends at the cap, on the ground
(not on a grapple mount: RiftLines:offGround; not while a line's cable flies on it; not the floor a hop leaves), at a wall (one
ahead within the step's travel and AHEAD studs; or the body moved
under half its speed over BLOCK s: driven into a wall the body bounces, up to 100 studs/s, so its velocity can't tell),
or when a move begins (yield) or the thrust starts (Hover:_start: stop).
]]
local RunService = game:GetService("RunService")

local WorldRay = require(script.Parent:WaitForChild("WorldRay"))

local BLOCK = 0.1 -- s the body moved under half its speed over: a wall (the carry ends)
local AHEAD = 1 -- studs past the step's travel a wall ahead ends it (the body's half depth and a margin)
local LEAVE = 0.25 -- s a carry leaving the floor holds on it at most (M7: the sensor read it 0.045 s into a hop)

local Momentum = {}
Momentum.__index = Momentum

local function level(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Momentum.new(ctx)
	local self = setmetatable({ ctx = ctx }, Momentum)
	self.v = nil :: Vector3?
	self.t = 0
	self.trail = {} :: { { t: number, p: Vector3 } }
	self.ticking = RunService.Heartbeat:Connect(function(dt)
		self:_step(dt)
	end)
	return self
end

function Momentum:carry(v: Vector3, leaving: boolean?)
	local flat = level(v)
	if flat.Magnitude <= self.ctx.config.cap then
		return
	end
	self.v, self.t, self.trail, self.forLine, self.leaving = flat, 0, {}, false, leaving == true
	self.ctx.mover:drivePlane(flat)
end

function Momentum:yield(by: string)
	if by == "RiftLines" then
		self.forLine = true -- its cable flies on the carry, the floor or not; the bite takes it
	elseif by == "Slide" then
		self:take() -- the slide read our speed and drives the body on from it
	else
		self:stop()
	end
end

function Momentum:take(): Vector3?
	local v = self.v
	self.v = nil
	return v
end

function Momentum:stop()
	if not self.v then
		return
	end
	self.v = nil
	local ctx = self.ctx
	if not ctx.moveSet.active then
		ctx.mover:release()
	end
	local real = ctx.root.AssemblyLinearVelocity
	ctx.motor.speed = math.min(level(real).Magnitude, ctx.config.cap)
end

-- on a grapple mount, though the floor sensor may read its part (mounted, or a hop off's first moment)
function Momentum:_grounded(): boolean
	local ctx = self.ctx
	local lines = ctx.moveSet and ctx.moveSet.moves.RiftLines
	return ctx.humanoid.FloorMaterial ~= Enum.Material.Air and not (lines and lines:offGround())
end

function Momentum:_step(dt: number)
	local v = self.v
	if not v then
		return
	end
	local ctx = self.ctx
	local cfg = ctx.config.momentum
	local speed = v.Magnitude - cfg.carryDrag * dt
	local p = ctx.root.Position
	self.t += dt
	local trail = self.trail
	table.insert(trail, { t = self.t, p = level(p) })
	while #trail > 2 and self.t - trail[2].t >= BLOCK do
		table.remove(trail, 1)
	end
	local first = trail[1]
	local span = self.t - first.t
	local stuck = span >= BLOCK and (trail[#trail].p - first.p).Magnitude < 0.5 * v.Magnitude * span
	local wall = WorldRay.wall(ctx.character, p, v.Unit * (speed * dt + AHEAD))
	local grounded = self:_grounded()
	if self.leaving and (not grounded or self.t >= LEAVE) then
		self.leaving = false -- off the floor it left (or on it LEAVE s on): the next floor ends it
	end
	if speed <= ctx.config.cap or (grounded and not (self.leaving or self.forLine)) or stuck
		or (wall and wall.Normal.Y < 0.7) then
		self:stop()
		return
	end
	local dir = v.Unit
	local move = level(ctx.humanoid.MoveDirection)
	if move.Magnitude > 0.1 then
		local off = math.acos(math.clamp(dir:Dot(move.Unit), -1, 1))
		if off > 1e-3 then
			local side = if dir:Cross(move.Unit).Y < 0 then -1 else 1
			local turned = CFrame.Angles(0, side * math.min(off, math.rad(cfg.carryTurn) * dt), 0):VectorToWorldSpace(dir)
			dir = level(turned).Unit
		end
	end
	self.v = dir * speed
	ctx.mover:drivePlane(self.v)
end

function Momentum:destroy()
	self.v = nil
	self.ticking:Disconnect()
end

return Momentum
