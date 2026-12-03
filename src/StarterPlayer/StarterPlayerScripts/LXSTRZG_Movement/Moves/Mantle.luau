--[[
Mantle: auto-climb ledges hit at chest height, and vault low obstacles at a run (step 9's spec s3; Flynn: "Mantle:
auto-climb ledges hit at chest height").

	Mantle.probe(ctx, dir) -> { top: Vector3, normal: Vector3, height: number }?  -- a climbable ledge along `dir`
	local m = Mantle.new(ctx)
	m:try() -> boolean    -- every MoveSet step while no move runs: climbs when the move input pushes into a ledge
	m:step(dt)  m:stop()

Probe (dir: the level move direction): a low ray (vault.low + 0.1 over the feet, the root's 3 under it) along dir hits a
wall (|normal.Y| < 0.35) within mantle.reach; a head ray (mantle.clear over the root) the same way finds nothing within
reach + 1 (open over the ledge); a top ray down from over the ledge (0.9 past the wall's face, from mantle.high + 0.5
over the feet) finds a floor (normal.Y > 0.7) at the ledge's top; a ray up from there (5.2) finds nothing (the body
fits). The ledge's height over the feet: on the ground vault.low to mantle.high, in the air mantle.air to mantle.high.
Climb (MoveSet's move "Mantle", State Mantling, the Motor holding its speed): a vault (on the ground, under mantle.low,
moving at vault.minSpeed or more: Rift/Vault over vault.time) or a mantle (Rift/Mantle, PK Ledge Vault, over
mantle.time), each clip sped to fit. The Mover drives the body up to the top's height + 3 (the root over the feet) in
the first RISE of the time, then in onto the ledge (IN past the face), facing the wall. At the end it stands there
moving on along dir at keep of its level speed going in (at least walk; vault.keep or mantle.keep).
]]
local Client = script.Parent.Parent
local WorldRay = require(Client:WaitForChild("WorldRay"))

local RISE = 0.6 -- the share of the climb spent going up (then in)
local IN = 1.3 -- studs past the face the body ends on the ledge
local FIT = 5.2 -- studs of room the body needs over the ledge

local Mantle = {}
Mantle.__index = Mantle

function Mantle.new(ctx)
	return setmetatable({ ctx = ctx, on = false }, Mantle)
end

local function inAir(ctx): boolean
	return ctx.humanoid.FloorMaterial == Enum.Material.Air
end

function Mantle.probe(ctx, dir: Vector3): { [string]: any }?
	local cfg, vault = ctx.config.mantle, ctx.config.vault
	local root = ctx.root
	local feet = root.Position - Vector3.new(0, 3, 0)
	local airborne = inAir(ctx)
	local low = if airborne then cfg.air else vault.low
	local wall = WorldRay.wall(ctx.character, feet + Vector3.new(0, low + 0.1, 0), dir * cfg.reach)
	if not wall or math.abs(wall.Normal.Y) >= 0.35 then
		return nil
	end
	if WorldRay.wall(ctx.character, root.Position + Vector3.new(0, cfg.clear, 0), dir * (cfg.reach + 1)) then
		return nil -- nothing open over it: a wall, not a ledge
	end
	local over = Vector3.new(wall.Position.X, feet.Y + cfg.high + 0.5, wall.Position.Z) + dir * 0.9
	local top = WorldRay.cast(ctx.character, over, Vector3.new(0, -(cfg.high + 0.6 - low), 0))
	if not top or top.Normal.Y <= 0.7 then
		return nil
	end
	local height = top.Position.Y - feet.Y
	if height < low or height > cfg.high then
		return nil
	end
	if WorldRay.cast(ctx.character, top.Position + Vector3.new(0, 0.1, 0), Vector3.new(0, FIT, 0)) then
		return nil -- no room on it
	end
	local n = Vector3.new(wall.Normal.X, 0, wall.Normal.Z)
	return { top = top.Position, normal = if n.Magnitude > 1e-3 then n.Unit else -dir, height = height }
end

function Mantle:try(): boolean
	local ctx = self.ctx
	local ms = ctx.moveSet
	if self.on or ms.active or ms.stunned then
		return false
	end
	local move = ctx.humanoid.MoveDirection
	local dir = Vector3.new(move.X, 0, move.Z)
	if dir.Magnitude < 0.5 or ctx.root.AssemblyLinearVelocity.Y > ctx.config.mantle.rise then
		return false
	end
	dir = dir.Unit
	local ledge = Mantle.probe(ctx, dir)
	if not ledge or not ms:begin("Mantle") then
		return false
	end
	self:_start(ledge, dir)
	return true
end

function Mantle:_start(ledge, dir: Vector3)
	local ctx = self.ctx
	local cfg, vault = ctx.config.mantle, ctx.config.vault
	local root = ctx.root
	local v = root.AssemblyLinearVelocity
	local speedIn = Vector3.new(v.X, 0, v.Z).Magnitude
	local vaulting = not inAir(ctx) and ledge.height < cfg.low and speedIn >= vault.minSpeed
	self.on = true
	self.dir = dir
	self.from = root.Position
	self.peak = ledge.top.Y + 3.15
	self.target = Vector3.new(ledge.top.X, self.peak, ledge.top.Z) - ledge.normal * (IN - 0.9)
	self.time = if vaulting then vault.time else cfg.time
	self.keep = math.max(speedIn * (if vaulting then vault.keep else cfg.keep), ctx.config.walk)
	self.startedAt = os.clock()
	self.clip = if vaulting then "Rift/Vault" else "Rift/Mantle"
	ctx.state:enter("Mantling")
	ctx.motor:hold(true)
	root:SetAttribute("SuppressBaseAnim", true)
	local length = ctx.anim:length(self.clip)
	ctx.anim:play(self.clip, 0.05, if length > 0 then length / self.time else 1)
	ctx.mover:face(-ledge.normal)
	self:step(0)
end

function Mantle:step(_dt: number)
	if not self.on then
		return
	end
	local ctx = self.ctx
	local root = ctx.root
	local t = os.clock() - self.startedAt
	if t >= self.time then
		self:_finish()
		return
	end
	local riseEnd = self.time * RISE
	local waypoint, left
	if t < riseEnd then
		-- up first, drifting in a little, so the body clears the edge
		waypoint = Vector3.new(self.from.X, self.peak, self.from.Z):Lerp(self.target, 0.2)
		left = riseEnd - t
	else
		waypoint, left = self.target, self.time - t
	end
	ctx.mover:drive((waypoint - root.Position) / math.max(left, 1 / 60))
end

function Mantle:_finish()
	local ctx = self.ctx
	self.on = false
	ctx.mover:release()
	ctx.root.AssemblyLinearVelocity = self.dir * self.keep
	ctx.motor:hold(false)
	ctx.motor.speed = math.min(self.keep, ctx.config.cap)
	ctx.root:SetAttribute("SuppressBaseAnim", nil)
	ctx.state:enter(ctx.motor:locomotionState())
	ctx.moveSet:finish("Mantle")
end

function Mantle:stop()
	if self.on then
		self.on = false
		local ctx = self.ctx
		ctx.mover:release()
		ctx.motor:hold(false)
		ctx.anim:stop(self.clip, 0.1)
		ctx.root:SetAttribute("SuppressBaseAnim", nil)
		ctx.moveSet:finish("Mantle")
	end
end

return Mantle
