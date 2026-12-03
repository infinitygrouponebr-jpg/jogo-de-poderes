--[[
MoveSet: routes the input actions to the Rift moves (src/Client/Moves) and runs the one that's active.

	local set = MoveSet.new(ctx)  -- ctx: { character, humanoid, root, config, state, input, motor, pack, mover,
	                              --        anim, feel, stamina }
	set.active                    -- the running move's name, or nil
	set:begin(name) -> boolean    -- false while another move runs
	set:finish(name)              -- the move ended (only the active one counts)
	set:stun(seconds, away)       -- a knock: the active move stops and the body is pushed along `away`
	set.stunned                   -- true while stunned
	MoveSet.STUN_KICK             -- the stun's camera kick
	set:destroy()                 -- stops the active move first

Routing (spec sections 5 and 9):
- Jumped: off a wall run, else a slide-hop, else a wall kick when a wall is face-on (step 9: WallKick:try), else a double jump; every press also arms the thrust
  (Hover:arm; 14 Oct: held, it fires once the jump's or the double jump's rise is spent);
- Dodged: a dodge on the ground, else an air dash;
- Crouched: dropping off a wall run, else a slide on the ground, else a ground pound in the air (under the pound's
  minHeight the press waits slide.buffer s for a landing);
- Landed (Motor.Landed): crouch held, or pressed within slide.buffer s before, slides on from the landing's level
  velocity (Slide:try(from): the landing slide; spec 2026-10-15-momentum-design s5), not off a grapple mount;
- Hooked (Rift Lines, the right mouse button / R / L1 / the touch Hook button): RiftLines:press (it fires from no
  move, a slide, a wall run, an air dash or a running line: the chain); HookReleased: RiftLines:release (held it
  pulls, let go it lets go). While a line runs, a jump is Rift Lines' (pulled: the booster), and a dodge cuts the line
  first (RiftLines:cut), then dodges as usual (in the air: an air dash).
The stun: the active move stops; State Stunned, Player/Stun
at 0.7x, the body pushed stun.push studs along `away` over PUSH_TIME s, then held still; the camera kicks
{ 0.8, 10, 0.3 }. Every press is ignored (and the Humanoid's own jump held off) until it ends: State Idle, then
locomotion.
A move that isn't built yet is skipped. The active move steps, and the wall run looks for walls, right after the
Motor's step each frame (Motor.Stepped), so a move always sees this frame's momentum.
The thrust (Moves/Hover: step 9's hover, BO3's thrust since 14 Oct) runs beside the moves, not as one: it steps while
none runs (its fuel every step), and any move beginning (begin) or a stun ends it, so every move still starts out of
a thrust. The mantle (step 9) is tried every step while no move runs:
moving into a ledge at chest height (or a low one at a run) climbs it.
]]
local MoveSet = {}
MoveSet.__index = MoveSet

local RunService = game:GetService("RunService")

local MOVES = { "DoubleJump", "Dodge", "AirDash", "Slide", "WallRun", "GroundPound", "RiftLines",
	"WallKick", "Mantle" }
local PUSH_TIME = 0.15
local STUN_PUSH = 2 -- studs the stun's push carries the body
local STUN_KICK = { 0.8, 10, 0.3 }
MoveSet.STUN_KICK = STUN_KICK

function MoveSet.new(ctx)
	local self = setmetatable({}, MoveSet)
	self.ctx = ctx
	self.active = nil :: string?
	self.stunned = false
	ctx.moveSet = self
	self.moves = {}
	local folder = script.Parent:WaitForChild("Moves")
	for _, name in MOVES do
		local module = folder:FindFirstChild(name)
		if module then
			self.moves[name] = require(module).new(ctx)
		end
	end
	local input = ctx.input
	self.connections = {
		input.Jumped:Connect(function()
			self:_jumped()
		end),
		input.Dodged:Connect(function()
			self:_dodged()
		end),
		input.Crouched:Connect(function()
			self:_crouched()
		end),
		input.HookPressed:Connect(function()
			self:_hooked()
		end),
		input.HookReleased:Connect(function()
			self:_hookReleased()
		end),
		ctx.motor.Landed:Connect(function()
			self:_landed()
		end),
		ctx.motor.Stepped:Connect(function(dt)
			self:_step(dt)
		end),
		-- no jump out of a stun (the controls set Humanoid.Jump in their render step; it's taken up after this)
		RunService.PreAnimation:Connect(function()
			if self.stunned then
				ctx.humanoid.Jump = false
			end
		end),
	}
	return self
end

local function call(move, method: string, ...): any
	if move and move[method] then
		return move[method](move, ...)
	end
	return nil
end

function MoveSet:_locked(): boolean
	return self.ctx.root:GetAttribute("MovementLocked") == true
end

function MoveSet:_jumped()
	local m = self.moves
	if self.stunned or self:_locked() then
		return
	end
	-- held, it thrusts once the rise is spent: a jump from the ground held (14 Oct evening, Flynn: "it should be jump
	-- and hold space puts u into the flight mode or tap sapce again double jump"), or an air press's double jump
	call(m.Hover, "arm")
	if self.active == "WallRun" then
		call(m.WallRun, "jumpOff")
	elseif self.active == "Slide" then
		call(m.Slide, "hop")
	elseif self.active == "RiftLines" then
		call(m.RiftLines, "jump") -- pulled: the booster
	elseif not self.active and not call(m.WallKick, "try") then
		call(m.DoubleJump, "try")
	end
end

-- a floor under the body, and not on a grapple mount (mounted, or hopping off: the floor sensor can read its face)
function MoveSet:_grounded(): boolean
	return self.ctx.humanoid.FloorMaterial ~= Enum.Material.Air and not call(self.moves.RiftLines, "offGround")
end

function MoveSet:_dodged()
	if self.stunned or self:_locked() then
		return
	end
	if self.active == "RiftLines" then
		call(self.moves.RiftLines, "cut") -- a dodge cuts the line
	end
	if self.active then
		return
	end
	if self:_grounded() then
		call(self.moves.Dodge, "try")
	elseif not call(self.moves.AirDash, "try") then
		call(self.moves.GroundPound, "try") -- jogo: sem dash no ar, a esquiva vira ground pound (um botão só no celular)
	end
end

function MoveSet:_crouched()
	local m = self.moves
	if self.stunned or self:_locked() then
		return
	elseif self.active == "WallRun" then
		call(m.WallRun, "drop")
	elseif self.active then
		return
	elseif self:_grounded() then
		call(m.Slide, "try")
	elseif not call(m.GroundPound, "try") then
		self.crouchAt = os.clock() -- too low to pound: the landing slides (slide.buffer)
	end
end

-- the landing slide: crouch held as the body lands, or pressed within slide.buffer s before
function MoveSet:_landed()
	local ctx = self.ctx
	local pressed = self.crouchAt ~= nil and os.clock() - self.crouchAt <= ctx.config.slide.buffer
	self.crouchAt = nil
	if self.stunned or self:_locked() or self.active or not (pressed or ctx.input:crouchHeld()) or not self:_grounded() then
		return
	end
	local v = ctx.root.AssemblyLinearVelocity
	call(self.moves.Slide, "try", Vector3.new(v.X, 0, v.Z))
end

-- Rift Lines: the hook fires (RiftLines decides whether it can); let go, the line lets go (RiftLines decides when: a
-- line pulling at least its minHold, a mount never; spec 2026-10-14-odm-line-design s5)
function MoveSet:_hooked()
	if not self.stunned and not self:_locked() then
		call(self.moves.RiftLines, "press", self.ctx.input.hookTouch)
	end
end

function MoveSet:_hookReleased()
	call(self.moves.RiftLines, "release")
end

function MoveSet:begin(name: string): boolean
	if self.active then
		return false
	end
	if name ~= "WallRun" then
		call(self.moves.WallRun, "cancelLaunch") -- a wall jump's launch gives way to the new move
	end
	call(self.moves.RiftLines, "cancelHop") -- and a hop off a grapple mount
	if self.ctx.momentum then
		self.ctx.momentum:yield(name) -- and the carry over the cap (a new line keeps it to its bite)
	end
	call(self.moves.Hover, "stop") -- and so does a hover
	self.active = name
	-- jogo: Punho Elétrico ativo + esquiva/dash no ar = descarga elétrica (o servidor valida e causa o dano)
	if name == "Dodge" or name == "AirDash" then
		local model = self.ctx.character
		local untilT = model:GetAttribute("ElectricFistUntil")
		if type(untilT) == "number" and untilT > workspace:GetServerTimeNow() and (model:GetAttribute("ElectricFistCharges") or 0) > 0 then
			task.defer(function()
				local root = self.ctx.root
				local v = root.AssemblyLinearVelocity
				local dir = Vector3.new(v.X, 0, v.Z)
				if dir.Magnitude < 2 then dir = self.ctx.humanoid.MoveDirection end
				if dir.Magnitude < 0.1 then dir = root.CFrame.LookVector end
				local remote = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
				remote = remote and remote:FindFirstChild("FistDash")
				if remote then remote:FireServer(dir) end
			end)
		end
	end
	return true
end

function MoveSet:finish(name: string)
	if self.active == name then
		self.active = nil
	end
end

function MoveSet:stun(seconds: number, away: Vector3)
	local ctx = self.ctx
	if self.active and self.active ~= "Stun" then
		call(self.moves[self.active], "stop")
	end
	call(self.moves.Hover, "stop")
	if ctx.momentum then
		ctx.momentum:stop() -- the stun's push owns the body (a stopped slide handed its speed to the carry)
	end
	self.active, self.stunned = "Stun", true
	local now = os.clock()
	self.stunUntil, self.pushUntil = now + seconds, now + PUSH_TIME
	local root = ctx.root
	ctx.state:enter("Stunned")
	ctx.motor:hold(true)
	ctx.motor.speed = 0
	root:SetAttribute("SuppressLean", true)
	ctx.mover:face(Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z))
	ctx.mover:drivePlane(away * (STUN_PUSH / PUSH_TIME))
	ctx.anim:play("Player/Stun", 0.05, 0.7)
	ctx.feel:impact(STUN_KICK, 0)
end

function MoveSet:_stunStep()
	local now = os.clock()
	if now >= self.stunUntil then
		self:_endStun()
	elseif now >= self.pushUntil then
		self.ctx.mover:drivePlane(Vector3.zero)
	end
end

function MoveSet:_endStun()
	local ctx = self.ctx
	self.stunned = false
	if self.active == "Stun" then
		self.active = nil
	end
	ctx.mover:release()
	ctx.motor:hold(false)
	if ctx.root.Parent then
		ctx.root:SetAttribute("SuppressLean", nil)
	end
	ctx.anim:stop("Player/Stun", 0.15)
	ctx.state:enter("Idle") -- only Idle ends a stun
	ctx.state:enter(ctx.motor:locomotionState())
end

function MoveSet:_step(dt: number)
	if self:_locked() then
		if self.active and self.active ~= "Stun" then
			call(self.moves[self.active], "stop")
			self.active = nil
		end
		call(self.moves.Hover, "stop")
		return
	end
	if self.active == "Stun" then
		self:_stunStep()
	elseif self.active then
		call(self.moves[self.active], "step", dt)
	end
	call(self.moves.Hover, "fuelStep", dt) -- the thrust's fuel refills on the ground whatever runs
	if not self.active then
		call(self.moves.Hover, "step", dt)
	end
	if not self.active and not self.stunned then
		call(self.moves.Mantle, "try") -- step 9: a ledge at chest height climbs itself
	end
	if not self.active then
		call(self.moves.WallRun, "detect", dt)
	end
end

function MoveSet:destroy()
	for _, c in self.connections do
		c:Disconnect()
	end
	if self.active == "Stun" then
		self:_endStun()
	elseif self.active then
		call(self.moves[self.active], "stop")
	end
	self.active = nil
	for _, move in self.moves do
		call(move, "destroy")
	end
end

return MoveSet
