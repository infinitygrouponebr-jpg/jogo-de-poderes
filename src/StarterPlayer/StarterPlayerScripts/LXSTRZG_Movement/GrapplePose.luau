--[[
GrapplePose: the body on the grapple's line, the anime ODM gear's way (14 Oct night, Flynn's notes: "also need like
like an animations for when being pulled by the grapple"; spec docs/superpowers/specs/2026-10-14-odm-grapple-design.md
s2, the study docs/reference/odm-study-2026-10-14.md).
No clip in the sets holds a body on a wire (the Parkour set's 54 clips, the Action and base sets), so the pose is set on
the joints over the animations, as ThrustPose's flight is.

	local p = GrapplePose.new(ctx)   -- ctx: { root, character }; Moves/RiftLines owns one
	p:set("zip" | nil)               -- the ride, or the body back to its animations
	p:feed({ dir, left, speed?, boosting?, face? }) -- pulled, every step: the travel's unit direction, the seconds to
	                                 -- the pull's end, the line's speed, the booster on, the body's level facing
	p:kick()                         -- the bite's yank (and the booster's start): the legs tuck and spring back
	p:step(dt)                       -- its owner's PreSimulation, before the owner's own joints (the mount's arm to the
	                                 -- spike is written over it: two connections have no promised order)
	p.mode                           -- "zip" or nil
	p.weight, p.whole                -- the most any posed joint shows (0-1), and the least (the pose all in: 1)
	p:destroy()

The poses are Flynn's own (15 Oct: "make sure u make these animations nice and fluid and smooth and feel like they
belong in the game"): R6 rigs he posed by hand, baked into RidePoses, each joint's Transform on R6's own C0/C1:
- ride: the ride (his Boost pose);
- bankLeft, bankRight: the ride rolled into a turn, his legs under it: blended in by the heading's turn rate (whole at
  BANK_FULL rad/s) times how far the body faces along its travel (the feed's face), on a spring, so the body swings
  into a turn and out of it; as far as the body faces the turn's inside it tips forward into it instead (BANK_TIP, on
  the lean): on the line it faces mostly toward the anchor (15 Oct: steering spun it), so a swing round the anchor
  tips the body in, barely rolling (L18c, L35);
- land: feet first as the pull ends: blended in over the last LAND_AT s to LAND_FULL s left, on a spring.
On top, the ride's life, small against his pose: the lean grows a little with the line's speed (LEAN.fast deg at its
top) and less climbing (LEAN.climb per degree), the head lifting against it; the legs flutter in the wind with the
speed (FLUTTER) and drift (DRIFT), the arms drift (ARMS); a kick (the bite's yank, the booster's start) tucks the legs
and pitches the torso on an impulse spring, which swings back through and settles.
Every step each posed joint's Transform moves from the animated one toward the pose by its own weight, eased up over
IN s while a mode is set and down over OUT s after (holding the last pose), or slower for a joint whose clip sits far
from the pose, so no blend turns a joint faster than MAX_TURN: the body flows into the ride and back out to its clips
without a snap, whatever played before (p.weight: the most any joint shows). While a mode is set the pose owns the root,
neck and hips: their C0s sit at R6's rest (REST), the kit's lean off (RiftLines sets SuppressLean): its velocity-driven
tilt and hip shift bent the legs in under the pose (15 Oct, Flynn: "the legs are bending inwards").
Angles in the life layers are degrees about the joint in its parent part's space (R6: -Z ahead; a positive pitch swings
a limb forward).
]]
local RidePoses = require(script.Parent:WaitForChild("RidePoses"))

local IN, OUT = 0.2, 0.25
local MAX_TURN = math.rad(720) -- rad/s: the fastest a joint's blend in or out turns it (L18f: no snaps)
local BANK_FULL = 3.3 -- rad/s the heading turns for the whole bank (the bank pose's 30 deg roll; v2: 9 deg per rad/s)
local BANK_TIP = 16 -- deg the body tips forward into a whole turn's inside, facing it (the lean's spring carries it)
local LAND_AT, LAND_FULL = 0.25, 0.08 -- s left in the pull: the land pose starts to blend in, and is whole
local TOP = 125 -- studs/s: MovementConfig riftLines.lineCap, the speed the life reaches full
-- the lean's life: deg more at the top speed, less per deg climbed, its range, the head's share against it
local LEAN = { fast = 6, climb = 0.2, lo = -8, hi = 10, head = 0.5 }
local FLUTTER = { 3, 2.4 } -- the legs in the wind: deg at the top speed, Hz
local DRIFT = { 2.5, 0.6, 0.8 } -- the legs' slow drift: deg, the right leg's Hz, the left's
local ARMS = { 2, 0.5 } -- the arms' drift: deg, Hz
-- the kick: deg at its height; push: the impulse's speed (its spring peaks near 1 and swings back through)
local KICK = { legs = 20, torso = 7, push = 34 }
local SPRINGS = { -- Hz, damping ratio
	bank = { 2.6, 0.75 },
	land = { 4, 0.85 },
	lean = { 2.2, 0.6 },
	kick = { 3, 0.5 },
}
local TURN_SMOOTH = 8 -- /s: how fast the heading's turn rate follows the travel
local STEP = 1 / 120 -- the springs' longest step
-- R6's rest C0s, the pose's own while a mode is set (see the header)
local REST = {
	root = CFrame.new(0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
	neck = CFrame.new(0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0),
	rightHip = CFrame.new(1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0),
	leftHip = CFrame.new(-1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0),
}
local KEYS = { -- the joint's name here -> its RidePoses key
	root = "RootJoint",
	neck = "Neck",
	rightShoulder = "RightShoulder",
	leftShoulder = "LeftShoulder",
	rightHip = "RightHip",
	leftHip = "LeftHip",
}

-- RidePoses' components as CFrames
local POSES = {}
for name, pose in RidePoses :: any do
	POSES[name] = {}
	for key, c in pose do
		POSES[name][key] = CFrame.new(table.unpack(c))
	end
end

local GrapplePose = {}
GrapplePose.__index = GrapplePose

-- a turn about the joint's pivot, given in its parent part's space, as a Transform to put before the pose
local function about(joint: Motor6D, rotation: CFrame): CFrame
	local r = joint.C0.Rotation
	return r:Inverse() * rotation * r
end

-- one spring { x, v } toward `target` over dt
local function follow(s: { x: number, v: number }, target: number, dt: number, spring: { number })
	local w = 2 * math.pi * spring[1]
	local zeta = spring[2]
	local steps = math.max(1, math.ceil(dt / STEP))
	local h = dt / steps
	for _ = 1, steps do
		s.v += (w * w * (target - s.x) - 2 * zeta * w * s.v) * h
		s.x += s.v * h
	end
end

function GrapplePose.new(ctx)
	local self = setmetatable({ ctx = ctx, mode = nil, info = nil, lin = {}, out = {}, weight = 0, whole = 0, arms = 0,
		fresh = true, turn = 0, heading = nil, headingAt = nil }, GrapplePose)
	self.springs = { bank = { x = 0, v = 0 }, land = { x = 0, v = 0 }, lean = { x = 0, v = 0 }, kick = { x = 0, v = 0 } }
	local torso = ctx.character:FindFirstChild("Torso")
	self.joints = {
		root = ctx.root:FindFirstChild("RootJoint") :: Motor6D?,
		rightHip = torso and torso:FindFirstChild("Right Hip") :: Motor6D?,
		leftHip = torso and torso:FindFirstChild("Left Hip") :: Motor6D?,
		rightShoulder = torso and torso:FindFirstChild("Right Shoulder") :: Motor6D?,
		leftShoulder = torso and torso:FindFirstChild("Left Shoulder") :: Motor6D?,
		neck = torso and torso:FindFirstChild("Neck") :: Motor6D?,
	}
	return self
end

function GrapplePose:set(mode: string?)
	if mode and self.weight <= 0 then
		self.fresh = true -- from the animations: the springs start where the feed puts them, the weight brings it in
		self.turn, self.heading, self.headingAt = 0, nil, nil
	end
	self.mode = mode
end

-- the feed, and the heading's turn rate from it (rad/s, + to the left seen from above), smoothed
function GrapplePose:feed(info: { [string]: any })
	self.info = info
	local dir = info.dir
	local flat = if dir then Vector3.new(dir.X, 0, dir.Z) else Vector3.zero
	if flat.Magnitude < 0.2 then
		return -- straight up or down: no heading to turn
	end
	flat = flat.Unit
	local now = os.clock()
	if self.heading and self.headingAt and now > self.headingAt then
		local dt = now - self.headingAt
		local rate = math.atan2(self.heading:Cross(flat).Y, self.heading:Dot(flat)) / dt
		self.turn += (rate - self.turn) * math.min(1, dt * TURN_SMOOTH)
	end
	self.heading, self.headingAt = flat, now
end

function GrapplePose:kick()
	local k = self.springs.kick
	k.v = math.max(k.v, 0) + KICK.push
end

-- the springs' targets from the last mode's feed (nil before one): the bank (-1 right to 1 left), the land (0-1), the
-- lean's extra (deg)
function GrapplePose:_targets(): { [string]: number }?
	local info = self.info
	if not (info and info.dir) then
		return nil
	end
	local land = math.clamp((LAND_AT - info.left) / (LAND_AT - LAND_FULL), 0, 1)
	local climb = math.deg(math.asin(math.clamp(info.dir.Y, -1, 1)))
	local fast = math.clamp((info.speed or 0) / TOP, 0, 1)
	local lean = math.clamp(LEAN.fast * fast - LEAN.climb * climb, LEAN.lo, LEAN.hi)
	-- the lean into the turn, toward its inside: a roll as far as the body faces along its travel, a tip forward as far
	-- as it faces the inside (on the line, facing the anchor, a swing round it tips the body in)
	local into = math.clamp(self.turn / BANK_FULL, -1, 1) * (1 - land)
	local roll, tip = into, 0
	local flat = Vector3.new(info.dir.X, 0, info.dir.Z)
	if info.face and flat.Magnitude > 0.2 then
		local travel = flat.Unit
		roll = into * info.face:Dot(travel)
		tip = into * info.face:Dot(Vector3.new(travel.Z, 0, -travel.X)) -- the travel's left
	end
	return {
		bank = roll,
		land = land,
		lean = lean * (1 - land) + BANK_TIP * tip,
	}
end

-- each joint's target Transform: his poses blended by the springs, the life on top
function GrapplePose:_pose(t: number): { [string]: CFrame }
	local s = self.springs
	local bank, land = s.bank.x, math.clamp(s.land.x, 0, 1)
	local side = if bank >= 0 then POSES.bankLeft else POSES.bankRight
	local b = math.min(math.abs(bank), 1)
	local fast = math.clamp((self.info and self.info.speed or 0) / TOP, 0, 1)
	local tau = 2 * math.pi * t
	local kick = s.kick.x
	local lean = s.lean.x + KICK.torso * kick
	local life = {
		root = CFrame.Angles(math.rad(-lean), 0, 0),
		neck = CFrame.Angles(math.rad(LEAN.head * lean), 0, 0),
		rightHip = CFrame.Angles(math.rad(FLUTTER[1] * fast * math.sin(tau * FLUTTER[2])
			+ DRIFT[1] * math.sin(tau * DRIFT[2]) + KICK.legs * kick), 0, 0),
		leftHip = CFrame.Angles(math.rad(FLUTTER[1] * fast * math.sin(tau * FLUTTER[2] * 1.13 + 1.7)
			+ DRIFT[1] * math.sin(tau * DRIFT[3] + 2) + KICK.legs * kick), 0, 0),
		rightShoulder = CFrame.Angles(math.rad(ARMS[1] * math.sin(tau * ARMS[2] + 0.5)), 0, 0),
		leftShoulder = CFrame.Angles(math.rad(ARMS[1] * math.sin(tau * ARMS[2] * 0.85 + 2.1)), 0, 0),
	}
	local out = {}
	for name, key in KEYS do
		local joint = self.joints[name]
		if joint then
			local pose = POSES.ride[key]:Lerp(side[key], b):Lerp(POSES.land[key], land)
			out[name] = about(joint, life[name]) * pose
		end
	end
	return out
end

function GrapplePose:step(dt: number)
	if not self.mode and self.weight <= 0 then
		return
	end
	local springs = self.springs
	local targets = self:_targets()
	if targets then
		for name, target in targets do
			if self.fresh then
				springs[name].x, springs[name].v = target, 0
			else
				follow(springs[name], target, dt, SPRINGS[name])
			end
		end
		if self.fresh then
			table.clear(self.out) -- the pose starts where it is now, not where it last was
		end
		self.fresh = false
	elseif self.fresh then
		return -- nothing fed yet
	end
	follow(springs.kick, 0, dt, SPRINGS.kick)
	self.arms = math.min(1, self.arms + dt / IN)
	local j = self.joints
	if self.mode then
		for name, c0 in REST do
			local joint = j[name]
			if joint then
				joint.C0 = c0
			end
		end
	end
	-- each joint blends in (out) over IN (OUT) s, or slower when its clip's pose is far from the ride's: its blend never
	-- turns it faster than MAX_TURN (the eased blend's steepest is 1.5 x its rate), so a limb crossing a long way eases
	-- across and nothing snaps; the clips under it keep their own speed
	-- the pose itself turns no faster than MAX_TURN either (a land blending in swings an arm a long way)
	local most, least = 0, 1
	for name, want in self:_pose(os.clock()) do
		local joint = j[name] :: Motor6D
		local target = want
		local prev = self.out[name]
		if prev then
			local _, turn = (prev:Inverse() * want):ToAxisAngle()
			local step = MAX_TURN * dt
			if math.abs(turn) > step then
				target = prev:Lerp(want, step / math.abs(turn))
			end
		end
		self.out[name] = target
		local clip = joint.Transform -- this frame's animated pose (the Animator writes before PreSimulation)
		local _, gap = (clip:Inverse() * target):ToAxisAngle()
		local cap = MAX_TURN / (1.5 * math.max(math.abs(gap), 0.05))
		local on = self.mode == "zip"
		local l = self.lin[name] or 0
		l = if on then math.min(1, l + math.min(1 / IN, cap) * dt) else math.max(0, l - math.min(1 / OUT, cap) * dt)
		self.lin[name] = l
		local w = l * l * (3 - 2 * l) -- eased in and out
		most = math.max(most, w)
		least = math.min(least, w)
		local shown = if name == "rightShoulder" or name == "leftShoulder" then w * self.arms else w
		if shown > 0 then
			joint.Transform = clip:Lerp(target, shown)
		end
	end
	self.weight, self.whole = most, least
end

function GrapplePose:destroy()
	self.mode, self.weight, self.whole = nil, 0, 0
	table.clear(self.lin)
	table.clear(self.out)
end

return GrapplePose
