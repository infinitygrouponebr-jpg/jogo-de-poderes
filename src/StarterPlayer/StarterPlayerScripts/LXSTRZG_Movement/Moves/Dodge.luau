--[[
Dodge: the ground dodge (spec section 5: 14 studs over 0.22 s, i-frames 0.18 s, cooldown 0.35 s, 20 stamina).

	local d = Dodge.new(ctx)
	d:try() -> boolean   d:step(dt)   d:stop()
	d.lastStart, d.lastFrom      -- the last dodge's start (os.clock()) and where the root stood then (step 5)

On the ground, not crouched, off cooldown, with stamina to spend. It goes along the move input, or straight back with
none, and the body keeps facing the way it faced. A burst of dodge.distance / dodge.time on the level, then
dodge.recovery before State hands back; it ends early when blocked (under 30% of the commanded travel over 0.05 s).
The root attribute IFrames is set for dodge.iframes from the press. Effects: the Action dash clip for the
direction (front / back / left / right, at dodge.clipRate), three afterimages (0, 0.06, 0.12 s), the pods kicking
against the push with a small burst, an FOV punch and the dodge whoosh. SuppressLean and SuppressBaseAnim hold for
the move. The Motor's speed is the same after as before.
Ruling: the i-frames are client-side here; the server's stamp arrives with damage (step 4).
]]
local VFX = require(script.Parent.Parent:WaitForChild("VFX"))
local Sfx = require(script.Parent.Parent:WaitForChild("Sfx"))

local BLOCK_WINDOW = 0.05
local BLOCK_SHARE = 0.3
local AFTERIMAGES = { 0, 0.06, 0.12 }

local Dodge = {}
Dodge.__index = Dodge

function Dodge.new(ctx)
	return setmetatable({ ctx = ctx, last = -math.huge, token = 0 }, Dodge)
end

local function level(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Dodge:try(): boolean
	local ctx = self.ctx
	local cfg = ctx.config.dodge
	local root, hum = ctx.root, ctx.humanoid
	if ctx.moveSet.active or hum.FloorMaterial == Enum.Material.Air then
		return false
	end
	if root:GetAttribute("IsCrouching") or root:GetAttribute("IsCrawling") then
		return false
	end
	if os.clock() - self.last < cfg.cooldown or not ctx.stamina:spend(nil, "Dodge") then
		return false
	end
	if not ctx.moveSet:begin("Dodge") then
		return false
	end
	self.last = os.clock()
	self.lastStart, self.lastFrom = self.last, root.Position -- a perfect dodge reads these (Combat/Threats)
	self.token += 1
	local token = self.token

	local facing = level(root.CFrame.LookVector).Unit
	local input = level(hum.MoveDirection)
	local dir = if input.Magnitude > 0.1 then input.Unit else -facing
	self.dir, self.elapsed, self.phase = dir, 0, "burst"
	self.speed = cfg.distance / cfg.time
	self.motorSpeed = ctx.motor.speed
	self.trail = { { t = 0, p = root.Position } }

	ctx.state:enter("Dodging")
	ctx.motor:hold(true)
	ctx.mover:face(facing)
	ctx.mover:drivePlane(dir * self.speed)
	root:SetAttribute("SuppressLean", true)
	root:SetAttribute("SuppressBaseAnim", true)
	root:SetAttribute("IFrames", true)
	task.delay(cfg.iframes, function()
		if self.token == token and root.Parent then
			root:SetAttribute("IFrames", nil)
		end
	end)

	local ahead = dir:Dot(facing)
	local right = dir:Dot(level(root.CFrame.RightVector).Unit)
	self.clip = if ahead >= 0.7 then "Rift/DodgeFront" elseif ahead <= -0.7 then "Rift/DodgeBack"
		elseif right > 0 then "Rift/DodgeRight" else "Rift/DodgeLeft"
	ctx.anim:play(self.clip, 0.05, cfg.clipRate)

	local character = ctx.character
	for _, t in AFTERIMAGES do
		task.delay(t, function()
			if self.token == token and character.Parent then
				VFX.play("Afterimage", nil, { character = character })
			end
		end)
	end
	ctx.pack:aim(dir, cfg.time)
	VFX.play("Boost", nil, { nozzles = ctx.pack.nozzles, small = true })
	ctx.feel:punch(ctx.config.fov.punchDodge)
	Sfx.play(ctx.config.sounds.dodge, 0.7)
	return true
end

-- blocked: the body covered under BLOCK_SHARE of the commanded travel over the last BLOCK_WINDOW
function Dodge:_blocked(): boolean
	local trail = self.trail
	local now = trail[#trail]
	for i = #trail - 1, 1, -1 do
		local past = trail[i]
		if now.t - past.t >= BLOCK_WINDOW then
			local moved = level(now.p - past.p).Magnitude
			return moved < BLOCK_SHARE * self.speed * (now.t - past.t)
		end
	end
	return false
end

function Dodge:step(dt: number)
	local ctx = self.ctx
	local cfg = ctx.config.dodge
	self.elapsed += dt
	if self.phase == "burst" then
		table.insert(self.trail, { t = self.elapsed, p = ctx.root.Position })
		if self.elapsed >= cfg.time or self:_blocked() then
			self:_endBurst()
		end
	elseif self.elapsed >= self.burstEnd + cfg.recovery then
		self:_finish()
	end
end

-- the burst is over: stop dead (or carry on at the walking pace the input asks for) and recover
function Dodge:_endBurst()
	local ctx = self.ctx
	self.phase, self.burstEnd = "recovery", self.elapsed
	ctx.mover:release()
	ctx.mover:face(level(ctx.root.CFrame.LookVector))
	local input = level(ctx.humanoid.MoveDirection)
	local v = ctx.root.AssemblyLinearVelocity
	local carry = if input.Magnitude > 0.1 then input.Unit * math.min(self.motorSpeed, ctx.config.walk) else Vector3.zero
	ctx.root.AssemblyLinearVelocity = Vector3.new(carry.X, math.min(v.Y, 0), carry.Z)
end

function Dodge:_finish()
	local ctx = self.ctx
	local root = ctx.root
	self.token += 1
	ctx.mover:release()
	ctx.motor.speed = self.motorSpeed
	ctx.motor:hold(false)
	if root.Parent then
		root:SetAttribute("SuppressLean", nil)
		root:SetAttribute("SuppressBaseAnim", nil)
		root:SetAttribute("IFrames", nil)
	end
	ctx.anim:stop(self.clip, 0.15)
	ctx.state:enter(ctx.motor:locomotionState())
	self.phase = nil
	ctx.moveSet:finish("Dodge")
end

function Dodge:stop()
	if self.phase then
		self:_finish()
	end
end

return Dodge
