--[[
RiftLines: Rift Lines, the movement half (spec docs/superpowers/specs/2026-10-14-rift-lines-movement-design.md; Flynn's
brief docs/reference/flynn-rift-lines-2026-10-13.md): a grappling line out of the Rift Pack, with the anime ODM
gear's feel (14 Oct night; spec docs/superpowers/specs/2026-10-14-odm-line-design.md, the study
docs/reference/odm-feel-study-2026-10-14.md).

	local rl = RiftLines.new(ctx)
	RiftLines.aim(ctx, touch?, through?) -> { point, normal, part, anchor? }?   -- where the hook would bite now (the
	                              -- hand's line passing through `through`: the model a mount holds)
	rl:aimNow(touch?)             -- the same for this line's body now (mounted: through its model)
	rl:press(touch?) -> boolean   -- the hook pressed: fire at the aim (one charge), when it can; a line running, the
	                              -- chain (it lets go first)
	rl:release()                  -- the hook let go: the line lets go (once it has held minHold since its bite; a
	                              -- tap tugs); mounted, nothing
	rl:jump() -> boolean          -- a jump while the line runs: pulled, the booster (Space held: the thrust's fuel);
	                              -- mounted, the hop off
	rl:cancelHop()                -- a hop's launch gives way (MoveSet:begin: another move starts; the hover's start)
	rl:offGround() -> boolean     -- on a mount, though the floor sensor may read its part: mounted, or a hop's first
	                              -- HOP_GRACE s (MoveSet's ground and the hover's air ask this)
	rl:cut()                      -- a dodge while the line runs: the line goes, the body keeps its velocity
	rl:step(dt)  rl:stop()  rl:destroy()
	rl.phase                      -- "cable" | "zip" (the line pulling) | "mount" | nil
	rl:charges()  rl:setCharges(n)  rl.target  rl.v (the line's velocity)  rl.rope (the rope's length now)
	rl.reel (the winch's speed)  rl.biteAt (os.clock() at the bite)  rl.boosting
	rl:lineColors() -> { edge, body, deep }   -- the line's colours: the Jump Pack's ice blue
	rl:pointNow() -> Vector3?     -- the hook's point where its part is this moment (a moving mount)
	rl.ended                      -- why the last line ended ("zip", "release", "sight", "cut", "hop", "chain", "time",
	                              -- "lost", "stop")

Aim: the camera's ray through the screen centre (WorldRay.wall: solid world only) bites within `range` of the root; the
line flies from the right hand, so it bites whatever solid thing it meets on the way there first. Assist: a part
tagged RiftAnchor in range and in the hand's sight, within assistDeg (touch: assistTouchDeg) of the aim, wins when the
ray found nothing in range, or when it's within assistNear of the centre.
Charges: `charges`, each back `recharge` s after it was spent (the player attribute RiftLineCharges mirrors them). A
hook that finds nothing costs none.
Fire: from no move, a slide, a wall run or an air dash (those end first, an air dash keeping its exit speed); never
during a dodge, a ground pound or a stun. A line running (its cable flying, pulling or mounted), a hook chains (spec
2026-10-14-rift-lines-pull-design s2): with a target and a charge, the old line lets go first (ended "chain": its snap
back and puff, no release sound; the body keeps the pull's or the part's velocity), so a big moving model is hopped
round part to part. The cable flies at cableSpeed
and the body moves on as it was (State Hooking). A target the hand can no longer see at its arrival gives the charge
back.
The line (Zipping; phase "zip"), the ODM gear's (14 Oct night, Flynn: "its like how we had the swining grapple but also
it pulls u in aswell ... you only gain height and stuff if u activate the booster"; spec 2026-10-14-odm-line-design s3):
held, a winch reels a rope in while the body keeps its momentum. The bite yanks the body biteYank toward the anchor
(off the floor at least `lift` up, to an anchor above the body). Every step, on the body's own velocity: the winch's
speed (`reel`) goes from reelStart toward reelMax at reelAccel (reelSteer while the move input steers round the anchor:
the camera's axes, its right part along the camera's right and its forward part along the camera's look, pitch
included, pushing the body across the line at `steer`, and the speed coming in faster than the winch turned round the
anchor at orbitTurn deg/s, kept; AOTR's tight orbit: held, round the anchor; let go, reeled in); gravity x lineGravity
pulls; the rope
(never slack, shortened by the reel) holds the body on it like a rod, relative to the anchor (which may
be moving): what it has across the line it keeps, at most `spin` rad/s round the anchor, and away from the anchor no
more than ends the step on the rope. So a hook from the side swings the body under and round on the way in, and every
pull arrives. Within `skim` of the floor (feet) the rise is at least skimUp; at most lineCap. The Mover drives it, the
body hanging into the line (15 Oct, Flynn: steering spun it "way to much ... allmost to snappy"): it faces toward the
anchor, FACE_TRAVEL of it along its level travel, turning on a spring (FACE_SPRING, at most FACE_MAX), so A and D swing
it round the anchor without spinning it to face each way (L35). The anchor hidden from the hand by the world (its own
target passing) for sightRelease s lets it go, ended "sight": never a line through a wall. It ends zipStop short of the
point (or blocked from BLOCK_FROM s in, or after lineMaxTime; both on the steps' simulated time, so a frame stall, the
physics behind the clock, never reads as a wall): it leaves at zipKeep of the line's velocity plus zipPop up,
the part into a wall taken off, so a pull up a wall carries on up it. The hook let go lets
it go (ended "release"), the body flying on at the line's velocity, once minHold s have passed since the bite (a tap
tugs: a release before then, or while the cable flies, lets go then). The fling (spec s5): let go (or a sight let-go)
over the Motor's cap, the level velocity flies on in the carry (ctx.momentum, Client/Momentum: easing to the cap,
steerable; a wall, the ground, a move or the thrust ends it). A new line keeps it flying while its cable flies, and
the bite takes its speed on (Momentum:take; 15 Oct, Flynn: "grapple again gain more monetum"). The pack's jets burn
through it at reelPower
(RiftFX.thrustJets; Flynn's note 4: the ODM gear's gas), the pods turned against the pull every step (the pack rides the
torso, which the dive pitches forward); they stop as it ends.
Dragged along the ground (15 Oct, Flynn: "when grappling hook is in use and the charcter touches the ground it should
put them into the slide animation nicley right now u just like ugly slide across it"): on the floor SLIDE_ON s while
pulled along it (the line lifting the body under LIFT_OFF studs/s: the bite's yank off the floor is no slide), the body
slides as a slide does (Rift/SlideStart, then Rift/Sliding from SLIDE_LOOP s; the SlideTrail at the
feet and the slide's sound; the base clips held off), the ride fading out under it; off the floor SLIDE_OFF s, the
slide's clips fade and the ride comes back (rl.groundSlide). A grapple from the floor opens sliding (START_SLIDE s at
least), then pulls up. And it moves as a slide does (15 Oct, Flynn: "make that actually act like a slide ... make
slides gain speed when going down hill stuff like that like apex legends"; spec 2026-10-15-momentum-design s5): the
line's pull along the floor (never into it) plus the slope's (Moves/Slide:slopeAt), the plane driven, gravity holding
the body down; the line over on the floor (let go, arrived, hidden), a real slide carries on from its level velocity
(Slide:try(from, on): its clips play on), no pop (M8, M8b).
The booster (14 Oct night, Flynn: "you only gain height and stuff if u activate the booster"; spec s4): a jump while
pulled, with the thrust's fuel left (Moves/Hover's, the gauge the flight shows), burns it at boostBurn a second while
Space stays held: the winch spins up toward boostReelMax at boostReelAccel, the body's speed across the line is pushed
on at boostSpin (the swing whipping round), and the jets burn full, the pods turned against the body's travel. Its
start puffs the Boost at the nozzles, punches the FOV and kicks the pose. No Rift Pack charge: a mount refills the pack
(its charges, and the fuel as a wall does). The lines leave from the pack's pods at the hips
(RiftCable; 14 Oct night, Flynn's ODM notes), the hands free.
The body on the line (14 Oct night, Flynn's notes 5 and 4; spec 2026-10-14-odm-grapple-design s2): GrapplePose
(self.odm) holds the ODM gear's dive while pulled, along its travel (feet first at its end), set and fed every step;
the mount lets it go (the catch clip and the arm to the spike).
Leaving: the body's velocity is the line's, the Motor's speed its level part (capped at the cap).
Moving anchors: the target keeps its point and the surface's normal in its
part's own space (target.at, target.facing), and every step they're where the part is now, so the cable and the pull
follow a moving part; the part gone from the world lets the line go. The anchor's own velocity over
the last TRACK s (anchorV) carries the mount along. The line passes through its own target's other parts
(target.mount: the model a GrappleMount part belongs to, Shared/Mounts): only the world hides the anchor.
The mount: a pull that reels in on a GrappleMount part (ending within zipStop + MOUNT_SLACK of the point, or stopped
against that model's own body anywhere on the way: within AGAINST of one of its parts) holds on there (Mounted), the hook held or
not: the Mover drives the root onto the point + its normal x mount.out every step (the anchor's velocity and
MOUNT_GAIN x what's left, at most MOUNT_CAP relative), facing the surface, the pose Rift/Mantle's catch held
(MOUNT_POSE s in), the right arm up to the spike; the pack refills (its charges, and the thrust's fuel). A jump hops
off (out along the surface's level normal at hop.out and up at hop.up, plus the part's own velocity), the launch holding its level velocity HOP_TIME s (until it
lands or another move starts: the Motor's air braking with no stick held would eat it, as the wall jump's launch); a
dodge lets go and dodges; it lets go by itself after mount.max s or when the part leaves the world. A limb's face
turned up under the body (~15+ deg) is in the Humanoid's floor sensor's reach, so FloorMaterial can read it while
mounted: the body is still off the ground (offGround), and the limb a hop
leaves doesn't land it for HOP_GRACE s.
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Client = script.Parent.Parent
local VFX = require(Client:WaitForChild("VFX"))
local Sfx = require(Client:WaitForChild("Sfx"))
local WorldRay = require(Client:WaitForChild("WorldRay"))
local RiftCable = require(Client:WaitForChild("RiftCable"))
local RiftFX = require(Client:WaitForChild("RiftFX"))
local GrapplePose = require(Client:WaitForChild("GrapplePose"))
local Mounts = require(ReplicatedStorage:WaitForChild("LXSTRZG_Movement"):WaitForChild("Mounts"))

local ANCHOR_TAG = "RiftAnchor"
local HAND = CFrame.new(0, -1, 0) -- the right hand: the Right Arm's lower end
local BLOCK_WINDOW, BLOCK_SHARE = 0.05, 0.3 -- a pull is blocked under this share of its travel over this window
local BLOCK_FROM = 0.15 -- s into a pull before it can read as blocked (the bite's yank still taking the body)
local ROOT_HEIGHT = 3 -- studs from an R6 root down to its feet: the skim's ray reaches `skim` past them
local STEER_SLOW = 0.6 -- the steering's part across the line, of the input, from which it slows the winch (spec s3.3)
local ENDS = { Slide = true, WallRun = true, AirDash = true } -- moves a hook ends first
local DOWN = Vector3.new(0, -1, 0)
local HUM_FULL = 70 -- studs/s: the cable hums fullest at this speed
local TRACK = 0.12 -- s: the anchor's velocity is measured over this long (a replicated part moves in steps)
local MOUNT_SLACK = 2 -- studs past zipStop a zip on a mount may end (blocked by its surface) and still mount
local AGAINST = 2.5 -- studs from a mount's part a pull stopped on the way has run into its body (and grabs on)
local MOUNT_GAIN, MOUNT_CAP = 20, 90 -- /s and studs/s: the mount's pull onto its spot, relative to the anchor
local MOUNT_POSE = 0.1 -- s into Rift/Mantle (PK Ledge Vault): the hands' catch on the edge, held while mounted
local HOP_TIME = 0.45 -- s a hop off holds its level velocity
local HOP_GRACE = 0.1 -- s a hop off isn't landed by the limb it leaves (the floor sensor can read the limb's face)
local ZIP_AIM = 0.1 -- s each pull step's aim of the pods holds (renewed every step; the pull's end rests them)
local SLIDE_ON, SLIDE_OFF = 0.05, 0.12 -- s on the floor before the line slide starts, off it before it ends
local LIFT_OFF = 4 -- studs/s: the line lifting the body this fast takes it off the floor (no line slide)
local SLIDE_LOOP = 0.4 -- s into Rift/SlideStart the Sliding loop takes over (as Moves/Slide's)
local START_SLIDE = 0.2 -- s a grapple from the floor slides at least before the line pulls it up
local FACE_TRAVEL = 0.3 -- the travel's share of the body's facing on the line (the rest: toward the anchor)
local FACE_SPRING = { 2, 1 } -- Hz, damping ratio: the body's turn on the line, past the orbit's own
local FACE_MAX = math.rad(240) -- rad/s: the fastest that turn (past the orbit's own)
local FACE_NEAR = 4 -- studs: the anchor nearer (level) than this, the orbit's turn reads as at this
local FACE_STEP = 1 / 120 -- the turn's spring's longest step

local RiftLines = {}
RiftLines.__index = RiftLines
RiftLines.ANCHOR_TAG = ANCHOR_TAG

local function handOf(ctx): Vector3
	local arm = ctx.character:FindFirstChild("Right Arm") :: BasePart?
	return if arm then (arm.CFrame * HAND).Position else ctx.root.Position + Vector3.new(0, 1, 0)
end

-- the first solid thing the hand's line meets on its way to `point` (a little past it), passing through `through`
local function lineTo(ctx, from: Vector3, point: Vector3, through: Instance?): RaycastResult?
	local to = point - from
	if to.Magnitude < 1e-3 then
		return nil
	end
	return WorldRay.wall(ctx.character, from, to.Unit * (to.Magnitude + 0.5), if through then { through } else nil)
end

function RiftLines.aim(ctx, touch: boolean?, through: Instance?): { [string]: any }?
	local cfg = ctx.config.riftLines
	local root = ctx.root
	local camera = workspace.CurrentCamera
	local origin, look = camera.CFrame.Position, camera.CFrame.LookVector
	local hand = handOf(ctx)
	local hit = WorldRay.wall(ctx.character, origin, look * ((origin - root.Position).Magnitude + cfg.range))
	local surface = if hit and (hit.Position - root.Position).Magnitude <= cfg.range then hit else nil
	local best, bestAngle = nil, math.huge
	local limit = if touch then cfg.assistTouchDeg else cfg.assistDeg
	for _, a in CollectionService:GetTagged(ANCHOR_TAG) do
		if a:IsA("BasePart") and a:IsDescendantOf(workspace) and (a.Position - root.Position).Magnitude <= cfg.range then
			local angle = math.deg(math.acos(math.clamp((a.Position - origin).Unit:Dot(look), -1, 1)))
			if angle <= limit and angle < bestAngle then
				local block = lineTo(ctx, hand, a.Position, through)
				if not block or block.Instance == a then
					best, bestAngle = a, angle
				end
			end
		end
	end
	if best and (not surface or bestAngle <= cfg.assistNear) then
		local out = hand - best.Position
		return { point = best.Position, normal = if out.Magnitude > 1e-3 then out.Unit else Vector3.yAxis, part = best,
			anchor = best }
	end
	if surface then
		local bite = lineTo(ctx, hand, surface.Position, through) or surface
		if (bite.Position - root.Position).Magnitude <= cfg.range then
			return { point = bite.Position, normal = bite.Normal, part = bite.Instance }
		end
	end
	return nil
end

-- the aim for this line's body now: mounted, the hand is on the mount's surface (the arm to the spike), so a chain's
-- line passes through that model, as a running line does (only the world hides the point; the camera's ray still picks
-- the part)
function RiftLines:aimNow(touch: boolean?): { [string]: any }?
	local t = self.target
	local through = if self.phase == "mount" and t then t.mount or t.part else nil
	return RiftLines.aim(self.ctx, touch, through)
end

function RiftLines.new(ctx)
	local self = setmetatable({}, RiftLines)
	self.ctx = ctx
	self.cfg = ctx.config.riftLines
	self.pending = {} :: { number } -- when each spent charge comes back (os.clock())
	self.phase = nil :: string?
	self.v = Vector3.zero
	self.reel, self.rope = 0, 0
	self.biteAt = nil :: number?
	self.letGo, self.boosting = false, false
	self.player = Players:GetPlayerFromCharacter(ctx.character) or Players.LocalPlayer
	self:_mirror()
	self.hopUntil, self.hopAt = 0, 0
	self.ticking = RunService.Heartbeat:Connect(function()
		self:_recharge()
		self:_launch()
	end)
	-- the body on the line, then the mount's arm to the spike over it: both after the animations, as the pack's pods
	self.odm = GrapplePose.new(ctx)
	self.arming = RunService.PreSimulation:Connect(function(dt)
		self.odm:step(dt)
		self:_armStep()
	end)
	return self
end

-- charges ------------------------------------------------------------------------------------------------------------

function RiftLines:charges(): number
	return self.cfg.charges - #self.pending
end

function RiftLines:_mirror()
	self.player:SetAttribute("RiftLineCharges", self:charges())
end

function RiftLines:_recharge()
	local now, changed = os.clock(), false
	for i = #self.pending, 1, -1 do
		if self.pending[i] <= now then
			table.remove(self.pending, i)
			changed = true
		end
	end
	if changed then
		self:_mirror()
	end
end

function RiftLines:setCharges(n: number)
	local cfg = self.cfg
	self.pending = {}
	for _ = 1, cfg.charges - math.clamp(n, 0, cfg.charges) do
		table.insert(self.pending, os.clock() + cfg.recharge)
	end
	self:_mirror()
end

function RiftLines:lineColors(): { [string]: Color3 }
	return RiftFX.colorsOf(self.ctx)
end

-- fire -----------------------------------------------------------------------------------------------------------------

function RiftLines:press(touch: boolean?): boolean
	local ctx = self.ctx
	local ms = ctx.moveSet
	if ms.stunned or (ms.active and ms.active ~= "RiftLines" and not ENDS[ms.active]) then
		return false
	end
	local target = self:aimNow(touch)
	if not target or self:charges() <= 0 then
		return false
	end
	if self.phase then -- the chain: the running line lets go first
		self:_finish(if self.phase == "cable" then nil else self.v, "chain")
	end
	local running = ms.active and ms.moves[ms.active]
	if running then
		if ms.active == "AirDash" and running.handOff then
			running:handOff() -- the dash ends as if it ran its time: the body keeps its exit speed
		elseif running.stop then
			running:stop()
		end
	end
	if not ms:begin("RiftLines") then
		return false
	end
	table.insert(self.pending, os.clock() + self.cfg.recharge)
	self:_mirror()
	ctx.stamina:announce("Rope")
	local hand = handOf(ctx)
	local part = target.part
	target.at = part.CFrame:PointToObjectSpace(target.point)
	target.facing = part.CFrame:VectorToObjectSpace(target.normal)
	target.mount = Mounts.of(part) -- a GrappleMount part: the pull mounts it (Shared/Mounts)
	self.target = target
	self.anchorTrail, self.anchorV = {}, Vector3.zero
	self.phase = "cable"
	self.firedAt = os.clock()
	self.arrive = self.firedAt + (target.point - hand).Magnitude / self.cfg.cableSpeed
	self.v = ctx.root.AssemblyLinearVelocity
	self.rope = (target.point - ctx.root.Position).Magnitude
	self.letGo = false
	self.colors = self:lineColors()
	ctx.state:enter("Hooking")
	self.cable = RiftCable.new(ctx, self.colors)
	self.cable:fire(target.point, self.arrive - self.firedAt)
	Sfx.play(self.cfg.sounds.fire, 0.7)
	return true
end

function RiftLines:_arrive()
	local ctx = self.ctx
	local t = self.target
	local block = lineTo(ctx, handOf(ctx), t.point)
	if block and not self:_ours(block.Instance) and (block.Position - t.point).Magnitude > 1.5 then
		table.remove(self.pending) -- lost from sight on the way: the charge comes back
		self:_mirror()
		self:_finish(nil, "lost")
		return
	end
	self.cable:bite(t.normal)
	-- (on a mount's part the cracks ride it as it moves)
	VFX.play("RiftBite", CFrame.lookAt(t.point, t.point + t.normal), { colors = self.colors, size = 0.7,
		world = t.anchor == nil, ride = if t.mount then t.part else nil })
	local kick = self.cfg.kick
	ctx.feel:impact({ kick.magnitude, kick.roughness, kick.fadeOut }, ctx.config.fov.punchHook)
	Sfx.play(self.cfg.sounds.taut, 0.55, { cut = 0.5 })
	self:_startZip()
end

-- zip -------------------------------------------------------------------------------------------------------------------

function RiftLines:_startZip()
	local ctx, cfg = self.ctx, self.cfg
	local root = ctx.root
	local toward = self.target.point - root.Position
	-- the bite's yank toward the anchor, off the floor at least `lift` up when the anchor is above the body (a point on
	-- the floor ahead keeps the body on it, the line slide dragging it: M8c)
	local v = root.AssemblyLinearVelocity
	if toward.Magnitude > 1e-3 then
		v += toward.Unit * cfg.biteYank
	end
	if ctx.humanoid.FloorMaterial ~= Enum.Material.Air and toward.Y > 0 and v.Y < cfg.lift then
		v = Vector3.new(v.X, cfg.lift, v.Z)
	end
	self.phase = "zip"
	self.zipAt = os.clock()
	self.biteAt = self.zipAt
	self.v = v
	ctx.momentum:take() -- a fling this line's cable flew on: its speed is in v now, the line drives
	self.rope = toward.Magnitude
	self.flat = false
	self.reel = cfg.reelStart
	self.hidden = 0
	self.simT = 0 -- the pull's own clock: the steps' simulated time (a frame stall leaves the physics behind os.clock)
	self.groundFor, self.airFor = 0, 0
	self.trail = { { t = 0, p = root.Position } }
	local look = root.CFrame.LookVector
	self.faceYaw, self.faceRate = math.atan2(-look.X, -look.Z), 0 -- the turn starts where the body faces
	ctx.state:enter("Zipping")
	ctx.motor:hold(true)
	ctx.root:SetAttribute("SuppressLean", true) -- the ride owns the body's joints (the kit's lean off: L18d)
	self.cable:taut()
	if ctx.humanoid.FloorMaterial ~= Enum.Material.Air then
		self:_slideOn() -- a grapple from the floor opens sliding, then pulls up (L34b)
		self.slideHold = os.clock() + START_SLIDE
	else
		self.odm:set("zip")
	end
	self.odm:kick()
	self.jets = RiftFX.thrustJets(ctx, cfg.reelPower)
	self:_zipStep(0)
end

function RiftLines:_blocked(): boolean
	local trail = self.trail
	local now = trail[#trail]
	for i = #trail - 1, 1, -1 do
		local past = trail[i]
		if now.t - past.t >= BLOCK_WINDOW then
			return (now.p - past.p).Magnitude < BLOCK_SHARE * self.v.Magnitude * (now.t - past.t)
		end
	end
	return false
end

-- the zip's jets out and the pods back to rest (its end, the mount, or the line let go)
function RiftLines:_stopJets()
	if self.jets then
		self.jets.stop()
		self.jets = nil
		self.ctx.pack:rest()
	end
end

-- the body stopped against `model`'s own body: within AGAINST of one of its parts' boxes
function RiftLines:_against(model: Instance): boolean
	local p = self.ctx.root.Position
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local q = part.CFrame:PointToObjectSpace(p)
			local h = part.Size / 2
			local c = Vector3.new(math.clamp(q.X, -h.X, h.X), math.clamp(q.Y, -h.Y, h.Y), math.clamp(q.Z, -h.Z, h.Z))
			if (q - c).Magnitude <= AGAINST then
				return true
			end
		end
	end
	return false
end

-- the pull's end: a mount's part mounts (reeled in on it, or stopped against its body on the way); the world pops the
-- body off, at zipKeep of the line's velocity plus zipPop up, the part into a wall taken off (so a pull up a wall
-- carries on up it)
function RiftLines:_endPull(d: number)
	local cfg = self.cfg
	local mount = self.target.mount
	if mount and (d <= cfg.zipStop + MOUNT_SLACK or self:_against(mount)) then
		self:_startMount()
		return
	end
	if self.groundSlide and self.ctx.humanoid.FloorMaterial ~= Enum.Material.Air then
		self:_finish(Vector3.new(self.v.X, 0, self.v.Z), "zip") -- on the floor: the slide carries on (no pop, M8b)
		return
	end
	local out = self.v * cfg.zipKeep
	local n = self.target.normal
	local wall = Vector3.new(n.X, 0, n.Z)
	if math.abs(n.Y) < 0.5 and wall.Magnitude > 1e-3 then -- a wall: nothing into it, so the pop runs up its face
		wall = wall.Unit
		local into = out:Dot(wall)
		if into < 0 then
			out -= wall * into
		end
	end
	self:_finish(Vector3.new(out.X, 0, out.Z) + Vector3.new(0, math.max(out.Y, 0) + cfg.zipPop, 0), "zip")
end

-- the winch's speed this step: toward reelMax at reelAccel (down four times as fast); steering round the anchor,
-- reelSteer; boosting, toward boostReelMax at boostReelAccel
function RiftLines:_reelStep(dt: number, steering: boolean?)
	local cfg = self.cfg
	local target = if self.boosting then cfg.boostReelMax elseif steering then cfg.reelSteer else cfg.reelMax
	if self.reel < target then
		self.reel = math.min(target, self.reel + (if self.boosting then cfg.boostReelAccel else cfg.reelAccel) * dt)
	else
		self.reel = math.max(target, self.reel - 4 * cfg.reelAccel * dt)
	end
end

-- the move input on the camera's axes (spec s3.3): its right part along the camera's right, its forward part along the
-- camera's look (pitch included: looking above the anchor, W swings the body up), across the line (`rhat`, the anchor
-- to the body). Returns its unit direction (nil under 0.05) and whether it steers round the anchor (its part across the
-- line STEER_SLOW of the input or more: W held looking at the anchor, an input along the line, doesn't)
function RiftLines:_steer(rhat: Vector3): (Vector3?, boolean)
	local move = self.ctx.humanoid.MoveDirection
	if move.Magnitude < 0.1 then
		return nil, false
	end
	local cam = workspace.CurrentCamera.CFrame
	local right, look = cam.RightVector, cam.LookVector
	local flatRight, flatLook = Vector3.new(right.X, 0, right.Z), Vector3.new(look.X, 0, look.Z)
	flatRight = if flatRight.Magnitude > 1e-3 then flatRight.Unit else Vector3.xAxis
	flatLook = if flatLook.Magnitude > 1e-3 then flatLook.Unit else Vector3.zAxis
	local unit = move.Unit
	local want = right * unit:Dot(flatRight) + look * unit:Dot(flatLook)
	local across = want - rhat * want:Dot(rhat)
	if across.Magnitude < 0.05 then
		return nil, false
	end
	return across.Unit, across.Magnitude >= STEER_SLOW * want.Magnitude
end

-- steering round the anchor (spec s3.3): the speed coming in faster than the winch turns toward the orbit on the
-- input's side (`steer`), its size kept, at most orbitTurn deg/s, relative to the anchor. A pull's speed becomes the
-- orbit's, so a held input circles even off a fast pull, closing at the winch's speed
function RiftLines:_orbit(v: Vector3, rhat: Vector3, steer: Vector3, step: number): Vector3
	local va = self.anchorV
	local rel = v - va
	local s = rel.Magnitude
	if s < 1e-3 or rel:Dot(rhat) >= -self.reel then
		return v
	end
	local inward = math.min(self.reel, s)
	local want = (steer * math.sqrt(s * s - inward * inward) - rhat * inward).Unit
	local from = rel / s
	local angle = math.acos(math.clamp(from:Dot(want), -1, 1))
	local most = math.rad(self.cfg.orbitTurn) * step
	if angle <= most then
		return va + want * s
	end
	local axis = from:Cross(want)
	if axis.Magnitude < 1e-4 then
		axis = rhat:Cross(steer) -- head-on: turned through the orbit's plane
	end
	return va + CFrame.fromAxisAngle(axis.Unit, most):VectorToWorldSpace(from) * s
end

-- the line (spec 2026-10-14-odm-line-design s3): the winch, gravity, steering, the rope (a rod, relative to the
-- anchor), the skim, the cap; the Mover drives it
function RiftLines:_zipStep(dt: number)
	local ctx, cfg = self.ctx, self.cfg
	local root = ctx.root
	local now = os.clock()
	if self.letGo and now - self.biteAt >= cfg.minHold then
		self:_finish(self.v, "release") -- the hook let go (a tap: once the line has held minHold)
		return
	end
	local t = self.target
	local anchor = t.point
	local p = root.Position
	-- dragged along the floor to a point on it (below the body): the line pulls along the floor and ends there, the body
	-- arriving at speed (not yanked down into the floor as it nears the point: M8b)
	local flat = self.groundSlide and anchor.Y < p.Y and ctx.humanoid.FloorMaterial ~= Enum.Material.Air
	if flat then
		anchor = Vector3.new(anchor.X, p.Y, anchor.Z)
	end
	local r = p - anchor
	local d = r.Magnitude
	if flat ~= self.flat then
		self.flat = flat
		self.rope = d -- measured the other way now (along the floor, or to the point): no slack, no yank
	end
	-- the body's position is the last physics step's (this step runs before the physics): its time, so after a frame
	-- stall the clock doesn't run ahead of the body (blocked, mid-air)
	local elapsed = self.simT
	table.insert(self.trail, { t = elapsed, p = p })
	self.simT += dt
	if d <= cfg.zipStop or (elapsed >= BLOCK_FROM and self:_blocked()) or elapsed >= cfg.lineMaxTime then
		self:_endPull(d)
		return
	end
	local step = math.max(dt, 1e-3)
	-- the anchor hidden from the hand by the world (its own target passes) sightRelease s in a row lets go
	local block = lineTo(ctx, handOf(ctx), anchor)
	if block and not self:_ours(block.Instance) and (block.Position - anchor).Magnitude > 1.5 then
		self.hidden += step
		if self.hidden >= cfg.sightRelease then
			self:_finish(self.v, "sight")
			return
		end
	else
		self.hidden = 0
	end
	local rhat = r / d -- the anchor to the body
	local hover = ctx.moveSet.moves.Hover
	if self.boosting and not (ctx.input:jumpHeld() and hover and hover:burn(step * cfg.boostBurn)) then
		self.boosting = false -- Space let go, or the fuel spent
		if self.jets then
			self.jets.setPower(cfg.reelPower)
		end
	end
	local steer, steering = self:_steer(rhat)
	self:_reelStep(step, steering)
	local v = self.v + Vector3.new(0, -workspace.Gravity * cfg.lineGravity * step, 0)
	if steer then -- the move input pushes the body round the anchor
		v += steer * (cfg.steer * step * math.min(1, ctx.humanoid.MoveDirection.Magnitude))
		if steering then -- coming in faster than the winch: that speed turned round the anchor, kept
			v = self:_orbit(v, rhat, steer, step)
		end
	end
	if self.boosting then -- the swing whipped round: its speed across the line pushed on
		local rel = v - self.anchorV
		local across = rel - rhat * rel:Dot(rhat)
		if across.Magnitude > 4 then
			v += across.Unit * cfg.boostSpin * step
		end
	end
	-- the rope: never slack, shortened by the winch; the body held on it, keeping what it has across it (at most `spin`
	-- round the anchor), and away from the anchor no more than ends the step on it
	self.rope = math.max(0, math.min(self.rope, d) - self.reel * step)
	local va = self.anchorV
	local rel = v - va
	local away = rel:Dot(rhat)
	local across = rel - rhat * away
	local most = cfg.spin * d
	if across.Magnitude > most then
		across = across.Unit * most
	end
	v = va + across + rhat * math.min(away, (self.rope - d) / step)
	-- the skim: near the floor the line holds the body off it
	if v.Y < cfg.skimUp and WorldRay.cast(ctx.character, p, DOWN * (ROOT_HEIGHT + cfg.skim), { t.mount or t.part }) then
		v = Vector3.new(v.X, cfg.skimUp, v.Z)
	end
	if v.Magnitude > cfg.lineCap then
		v = v.Unit * cfg.lineCap
	end
	local slide = ctx.moveSet.moves.Slide
	if self.groundSlide and v.Y < LIFT_OFF and slide then
		-- dragged along the floor, the line slide moves as a slide does (spec 2026-10-15-momentum-design s5): the line's
		-- pull along the floor (never into it) and the slope's (Moves/Slide's: downhill it gains), the plane driven,
		-- gravity holding the body down
		local pull, n = slide:slopeAt(p)
		if n and v:Dot(n) < 0 then
			v -= n * v:Dot(n)
		end
		v += pull * step
		self.v = v
		ctx.mover:drivePlane(v)
	else
		self.v = v
		ctx.mover:drive(v)
	end
	local facing = self:_faceStep(step, v, r)
	-- the push toward the anchor (boosting: along the travel), the nozzles firing against it, wherever the torso is
	ctx.pack:aim(if self.boosting and v.Magnitude > 2 then v.Unit else -rhat, ZIP_AIM)
	self.odm:feed({ dir = if v.Magnitude > 2 then v.Unit else -rhat, left = (d - cfg.zipStop) / math.max(self.reel, 1),
		speed = v.Magnitude, boosting = self.boosting, face = facing })
	self.cable:hum(v.Magnitude / HUM_FULL)
	self:_groundStep(dt)
end

-- the body on the line hangs into it (15 Oct, Flynn: steering "spins the chacrter way to much in those directions ...
-- allmost to snappy not like ur on a grapple line"): it faces toward the anchor, the travel's share FACE_TRAVEL. Its
-- yaw turns with the orbit (the anchor's bearing from the body, from the velocity relative to it: a swing round the
-- anchor keeps the body facing in, never lagging out) and on a spring (FACE_SPRING, at most FACE_MAX past the orbit's
-- turn) toward the facing: the travel's flip as A and D swap swings it smoothly. Returns the facing (level, unit)
function RiftLines:_faceStep(dt: number, v: Vector3, r: Vector3): Vector3
	local out = Vector3.new(r.X, 0, r.Z) -- the anchor to the body
	local rel = v - self.anchorV
	local travel = Vector3.new(v.X, 0, v.Z)
	local want = Vector3.zero
	if out.Magnitude > 0.5 then
		want -= out.Unit * (1 - FACE_TRAVEL)
	end
	if travel.Magnitude > 2 then
		want += travel.Unit * FACE_TRAVEL
	end
	-- the bearing's turn (rad/s, + to the left seen from above): (u x du/dt).Y, u the bearing
	local orbit = math.clamp(out:Cross(Vector3.new(rel.X, 0, rel.Z)).Y / math.max(out.Magnitude, FACE_NEAR) ^ 2,
		-2 * math.pi, 2 * math.pi)
	local err = if want.Magnitude > 1e-3
		then (math.atan2(-want.X, -want.Z) - self.faceYaw + math.pi) % (2 * math.pi) - math.pi
		else 0
	local w = 2 * math.pi * FACE_SPRING[1]
	local steps = math.max(1, math.ceil(dt / FACE_STEP))
	local h = dt / steps
	for _ = 1, steps do -- the spring on the turn past the orbit's (the facing wanted turns with the orbit meanwhile)
		self.faceRate = math.clamp(self.faceRate + (w * w * err - 2 * FACE_SPRING[2] * w * self.faceRate) * h,
			-FACE_MAX, FACE_MAX)
		self.faceYaw += (orbit + self.faceRate) * h
		err -= self.faceRate * h
	end
	local facing = Vector3.new(-math.sin(self.faceYaw), 0, -math.cos(self.faceYaw))
	self.ctx.mover:face(facing)
	return facing
end

-- dragged along the floor: the slide's clips, trail and sound, the ride faded out under them (see the header)
function RiftLines:_groundStep(dt: number)
	-- dragged: on the floor, not rising off it, past the bite's lift (a hook from the ground leaves it)
	local floor = self.ctx.humanoid.FloorMaterial ~= Enum.Material.Air and self.v.Y < LIFT_OFF
	self.groundFor = if floor then self.groundFor + dt else 0
	self.airFor = if floor then 0 else self.airFor + dt
	if not self.groundSlide and self.groundFor >= SLIDE_ON then
		self:_slideOn()
	elseif self.groundSlide and self.airFor >= SLIDE_OFF and os.clock() >= self.slideHold then
		self:_slideOff()
	end
	if self.groundSlide and not self.slideLoop and os.clock() - self.slideAt >= SLIDE_LOOP then
		self.slideLoop = true
		self.ctx.anim:play("Rift/Sliding", 0.15)
	end
end

function RiftLines:_slideOn()
	local ctx = self.ctx
	self.groundSlide, self.slideAt, self.slideLoop, self.slideHold = true, os.clock(), false, 0
	self.odm:set(nil)
	ctx.root:SetAttribute("SuppressBaseAnim", true)
	ctx.anim:play("Rift/SlideStart", 0.25, 1.2)
	local feet = Instance.new("Attachment")
	feet.Name = "MovementLineSlideFeet"
	feet.CFrame = CFrame.new(0, -2.8, 0.4)
	feet.Parent = ctx.root
	self.slideFeet = feet
	self.slideTrail = VFX.loop("SlideTrail", feet)
	self.slideSound = Sfx.loop(ctx.config.sounds.slide, 0.5, ctx.root)
end

-- the line slide over: its clips fade, the ride comes back while the line still pulls
-- keep: a real slide takes over (the line over on the floor): its clips play on under it
function RiftLines:_slideOff(keep: boolean?)
	local ctx = self.ctx
	self.groundSlide = false
	if not keep then
		ctx.anim:stop("Rift/SlideStart", 0.2)
		ctx.anim:stop("Rift/Sliding", 0.2)
	end
	if ctx.root.Parent then
		ctx.root:SetAttribute("SuppressBaseAnim", nil)
	end
	if self.slideTrail then
		self.slideTrail.stop()
		self.slideTrail = nil
	end
	if self.slideFeet then
		local feet = self.slideFeet
		self.slideFeet = nil
		task.delay(0.7, function()
			feet:Destroy()
		end)
	end
	if self.slideSound then
		Sfx.stop(self.slideSound, 0.2)
		self.slideSound = nil
	end
	if self.phase == "zip" then
		self.odm:set("zip")
	end
end

-- a jump while the line runs: pulled, the booster (on the thrust's fuel, while Space stays held); mounted, the hop off
function RiftLines:jump(): boolean
	if self.phase == "mount" then
		return self:_hop()
	end
	local ctx = self.ctx
	local hover = ctx.moveSet.moves.Hover
	if self.phase ~= "zip" or self.boosting or not (hover and hover.fuel > 0) then
		return false
	end
	self.boosting = true
	local dir = if self.v.Magnitude > 1e-3 then self.v.Unit else ctx.root.CFrame.LookVector
	local x = dir:Cross(Vector3.yAxis)
	x = if x.Magnitude > 1e-3 then x.Unit else Vector3.xAxis
	VFX.play("Boost", CFrame.fromMatrix(ctx.root.Position, x, dir), { nozzles = ctx.pack.nozzles, ring = true })
	ctx.feel:punch(ctx.config.fov.punchBoost)
	Sfx.play(ctx.config.sounds.boost, 0.6, { cut = 0.7 })
	self.odm:kick()
	if self.jets then
		self.jets.setPower(1)
	end
	return true
end

-- the mount (a GrappleMount part) --------------------------------------------------------------------------------------

function RiftLines:_startMount()
	local ctx = self.ctx
	self.phase = "mount"
	self.odm:set(nil)
	self:_stopJets()
	self.mountAt = os.clock()
	ctx.pack:refill() -- braced on a mount: the pack's charges and the thrust's fuel back, as off a wall (spec s4)
	ctx.state:enter("Mounted")
	ctx.motor:hold(true)
	ctx.root:SetAttribute("SuppressBaseAnim", true)
	local pose = ctx.anim:play("Rift/Mantle", 0.08)
	pose.TimePosition = MOUNT_POSE
	pose:AdjustSpeed(0) -- the catch, held
	self.pose = pose
	self:_mountStep(0)
end

function RiftLines:_mountStep(_dt: number)
	local ctx, m = self.ctx, self.cfg.mount
	if os.clock() - self.mountAt >= m.max then
		self:_finish(self.anchorV, "time")
		return
	end
	local t = self.target
	local root = ctx.root
	local spot = t.point + t.normal * m.out
	local pull = (spot - root.Position) * MOUNT_GAIN
	if pull.Magnitude > MOUNT_CAP then
		pull = pull.Unit * MOUNT_CAP
	end
	self.v = self.anchorV
	ctx.mover:drive(self.anchorV + pull)
	ctx.mover:face(-t.normal)
	self.cable:hum(0.15)
end

function RiftLines:_hop(): boolean
	local m = self.cfg.mount
	local n = self.target.normal
	local out = Vector3.new(n.X, 0, n.Z)
	out = if out.Magnitude > 1e-3 then out.Unit else -self.ctx.root.CFrame.LookVector
	local v = self.anchorV + out * m.hop.out + Vector3.new(0, m.hop.up, 0)
	self:_finish(v, "hop")
	self.hopV, self.hopAt, self.hopUntil = Vector3.new(v.X, 0, v.Z), os.clock(), os.clock() + HOP_TIME
	self.ctx.mover:drivePlane(self.hopV)
	return true
end

-- a hop's launch: its level velocity held until HOP_TIME runs out or the body lands (then let go)
function RiftLines:_launch()
	if self.hopUntil <= 0 then
		return
	end
	local ctx = self.ctx
	if os.clock() >= self.hopUntil or (ctx.humanoid.FloorMaterial ~= Enum.Material.Air and not self:offGround()) then
		self:cancelHop()
	else
		ctx.mover:drivePlane(self.hopV)
	end
end

-- on a mount, not the ground, though the Humanoid's floor sensor may read the part under the body: mounted, or a
-- hop off's first HOP_GRACE s
function RiftLines:offGround(): boolean
	return self.phase == "mount" or (self.hopUntil > 0 and os.clock() - self.hopAt < HOP_GRACE)
end

function RiftLines:cancelHop()
	if self.hopUntil > 0 then
		self.hopUntil = 0
		if not self.ctx.moveSet.active then
			self.ctx.mover:release()
		end
	end
end

-- leaving -----------------------------------------------------------------------------------------------------------------

-- the hook let go (spec 2026-10-14-odm-line-design s5): pulling, the line lets go once it has held minHold since its
-- bite, else then (a tap tugs); the cable flying, the bite keeps the let-go; a mount holds on
function RiftLines:release()
	if self.phase == "cable" then
		self.letGo = true
	elseif self.phase == "zip" then
		if os.clock() - self.biteAt >= self.cfg.minHold then
			self:_finish(self.v, "release")
		else
			self.letGo = true
		end
	end
end

function RiftLines:cut()
	if self.phase then
		self:_finish(if self.phase == "cable" then nil else self.v, "cut")
	end
end

function RiftLines:_finish(v: Vector3?, why: string)
	local ctx = self.ctx
	local root = ctx.root
	local was = self.phase
	-- the line over while it drags the body along the floor (let go, arrived, hidden), at the run speed or faster: a real
	-- slide carries on from its level velocity, no pop (spec 2026-10-15-momentum-design s5; M8)
	local handOver = v ~= nil and was == "zip" and self.groundSlide and (why == "release" or why == "sight"
		or why == "zip") and ctx.humanoid.FloorMaterial ~= Enum.Material.Air
		and Vector3.new(v.X, 0, v.Z).Magnitude >= ctx.config.run
	self.phase = nil
	self.ended = why
	self.letGo, self.boosting, self.biteAt, self.reel = false, false, nil, 0
	if self.groundSlide then
		self:_slideOff(handOver)
	end
	self.odm:set(nil)
	self:_stopJets()
	if self.pose then -- the mount's held catch
		ctx.root:SetAttribute("SuppressBaseAnim", nil)
		ctx.anim:stop("Rift/Mantle", 0.12)
		self.pose = nil
	end
	ctx.mover:release()
	ctx.motor:hold(false)
	if was == "zip" or was == "mount" then
		root:SetAttribute("SuppressLean", nil)
	end
	if v and root.Parent then
		if handOver then
			v = Vector3.new(v.X, math.min(v.Y, 0), v.Z)
		end
		root.AssemblyLinearVelocity = v
		local flat = Vector3.new(v.X, 0, v.Z)
		ctx.motor.speed = math.min(flat.Magnitude, ctx.config.cap)
		if (why == "release" or why == "sight") and not handOver then
			ctx.momentum:carry(flat) -- the fling (spec s5): over the cap, flown on, easing to it
		end
	end
	if self.cable then
		self.cable:release(why)
		self.cable = nil
	end
	if was == "zip" and why ~= "chain" then
		Sfx.play(self.cfg.sounds.release, 0.45)
	end
	ctx.state:enter(ctx.motor:locomotionState())
	ctx.moveSet:finish("RiftLines")
	if handOver then
		local slide = ctx.moveSet.moves.Slide
		if not (slide and slide:try(Vector3.new(v.X, 0, v.Z), true)) then
			ctx.anim:stop("Rift/SlideStart", 0.2)
			ctx.anim:stop("Rift/Sliding", 0.2)
		end
	end
end

-- `inst` is the hooked part, or another part of the target it's a hitbox of: the line passes through its own target
function RiftLines:_ours(inst: Instance): boolean
	local t = self.target
	return inst == t.part or (t.mount ~= nil and inst:IsDescendantOf(t.mount))
end

function RiftLines:pointNow(): Vector3?
	local t = self.target
	if not t then
		return nil
	end
	return if t.part:IsDescendantOf(workspace) then t.part.CFrame * t.at else t.point
end

-- the hook's point and the surface's normal where the part is now, and the anchor's velocity over the last TRACK s;
-- false when the part has left the world
function RiftLines:_follow(): boolean
	local t = self.target
	if not t.part:IsDescendantOf(workspace) then
		return false
	end
	local cf = t.part.CFrame
	t.point, t.normal = cf * t.at, cf:VectorToWorldSpace(t.facing)
	local now = os.clock()
	local trail = self.anchorTrail
	table.insert(trail, { t = now, p = t.point })
	while #trail > 2 and now - trail[2].t >= TRACK do
		table.remove(trail, 1)
	end
	local first = trail[1]
	self.anchorV = if now - first.t > 1e-3 then (t.point - first.p) / (now - first.t) else Vector3.zero
	if self.cable then
		self.cable:moveTo(t.point, t.normal)
	end
	return true
end

function RiftLines:step(dt: number)
	local phase = self.phase
	if phase and not self:_follow() then
		self:_finish(if phase == "cable" then nil else self.v, "lost") -- its part is gone (the target died)
		return
	end
	if phase == "cable" then
		if os.clock() >= self.arrive then
			self:_arrive()
		end
	elseif phase == "zip" then
		self:_zipStep(dt)
	elseif phase == "mount" then
		self:_mountStep(dt)
	end
end

-- mounted, the right arm reaches to the spike (the shoulder's Transform over the animated pose); pulled, the hands are
-- free, the lines leaving from the pack's pods (14 Oct night, Flynn's ODM notes)
function RiftLines:_armStep()
	if not (self.phase == "mount" and self.target) then
		return
	end
	local ctx = self.ctx
	local torso = ctx.character:FindFirstChild("Torso") :: BasePart?
	local shoulder = torso and torso:FindFirstChild("Right Shoulder") :: Motor6D?
	local rootJoint = ctx.root:FindFirstChild("RootJoint") :: Motor6D?
	if not (torso and shoulder) then
		return
	end
	local torsoAt = if rootJoint then ctx.root.CFrame * rootJoint.C0 * rootJoint.Transform * rootJoint.C1:Inverse()
		else torso.CFrame
	local joint = torsoAt * shoulder.C0
	local to = self.target.point - joint.Position
	if to.Magnitude < 1e-3 then
		return
	end
	shoulder.Transform = CFrame.fromRotationBetweenVectors(DOWN, joint:VectorToObjectSpace(to.Unit))
end

function RiftLines:stop()
	if self.phase then
		self:_finish(nil, "stop")
	end
end

function RiftLines:destroy()
	self:stop()
	self.ticking:Disconnect()
	self.arming:Disconnect()
	self.odm:destroy()
end

return RiftLines
