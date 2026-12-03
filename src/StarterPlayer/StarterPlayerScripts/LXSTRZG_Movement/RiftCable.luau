--[[
RiftCable: Rift Lines' cable (spec docs/superpowers/specs/2026-10-14-rift-lines-movement-design.md s5): a crisp Neon line
in the line's colours (a deep sheath round a thin edge-coloured core) to the hook, drawn as SEGMENTS short parts along a
curve, so it can trail behind its head while it flies and shiver when it goes taut. (14 Oct night, Flynn's ODM notes;
spec 2026-10-14-odm-grapple-design s1) Its strands leave from the Rift Pack's pods at the hips, one each (RiftPack:
podPoints), converging on the hook, as the ODM gear's wires from its hip launchers; with no pack yet, one from the right
hand. Each strand's Sheath and Core parts carry attributes Strand (1..n) and Segment (1 at its pod). The
hook's head (a Spark diamond, Neon in the edge colour) leads them from their middle and on the bite drives in as
a spike, SPIKE.OUT of it left out of the surface for the cable to hang from. While hooked it hums: its cores thicken and
its sheaths clear with the line's speed (hum), and PULSE.BEADS beads of light run up each strand to the hook, faster
with the hum. Letting go, each strand snaps back from its pod to the hook over SNAP s and a puff of needles leaves each
pod along it. One per shot, in the FX folder; it draws itself every Heartbeat.

	local c = RiftCable.new(ctx, colors)   -- colors { edge, body, deep }
	c:fire(point, travel)  -- the head flies from the strands' middle to `point` over `travel` s
	c:bite(normal)         -- it arrived: the head drives into the point along -normal (the surface's, out of it)
	c:moveTo(point, normal) -- the hook's point moved (a grapple mount): the flying head aims at it, the spike rides it
	c:taut()               -- the yank: it twangs (TWANG: a plucked string's wobble, decaying)
	c:hum(u)               -- the line's speed, 0..1 (the zip's and the swing's steps)
	c:release(why)         -- it snaps back from the pods to the hook over SNAP s and is gone ("lost": no puff)
]]
local RunService = game:GetService("RunService")

local VFX = require(script.Parent:WaitForChild("VFX"))
local RiftFX = require(script.Parent:WaitForChild("RiftFX")) -- the head's piece; puts RiftBite into VFX.play

local SEGMENTS = 10
local WIDE, CORE = 0.18, 0.07
local SHEATH_CLEAR = 0.2 -- the sheath's transparency: the core reads through it
local HEAD = Vector3.new(1.9, 1.2, 1.9) -- the flying head: Spark (0.32 x 1 x 0.32) scaled, 0.61 x 1.2
local SPIKE = { k = Vector3.new(1.4, 1.5, 1.4), OUT = 0.45 } -- on the bite: 0.45 x 1.5, OUT of it out of the surface
local HUM = { core = 0.8, clear = 0.15 } -- at full hum the core is (1 + core) x CORE wide, the sheath `clear` clearer
-- the beads: wider than the sheath so they show; runs/s RATE still, FAST at full hum
local PULSE = { BEADS = 2, LONG = 1.6, WIDE = 0.28, RATE = 0.8, FAST = 3 }
local TRAIL = 0.9 -- studs the flying cable sags behind its head at most (a whip, not a rod)
local TWANG = { amp = 0.7, time = 0.28, rate = 42 }
local SNAP = 0.12
local PUFF = 0.7 -- the release puff's size (ArrowRelease's needles, along the cable)
local HAND = CFrame.new(0, -1, 0)
local UPRIGHT = CFrame.Angles(-math.pi / 2, 0, 0) -- a lookAt frame turned so its +Y runs along its look

local RiftCable = {}
RiftCable.__index = RiftCable

local function neon(parent: Instance, name: string, colour: Color3, clear: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Material = Enum.Material.Neon
	p.Color = colour
	p.Transparency = clear or 0
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
	p.Size = Vector3.new(0.1, 0.1, 0.1)
	p.Parent = parent
	return p
end

function RiftCable.new(ctx, colors)
	local self = setmetatable({}, RiftCable)
	self.ctx = ctx
	self.colors = colors
	local model = Instance.new("Model")
	model.Name = "RiftCable"
	self.strands = {}
	for k = 1, #self:_origins() do
		local strand = { sheath = {}, core = {}, beads = {} }
		for i = 1, SEGMENTS do
			strand.sheath[i] = neon(model, "Sheath", colors.deep, SHEATH_CLEAR)
			strand.core[i] = neon(model, "Core", colors.edge)
			for _, p in { strand.sheath[i], strand.core[i] } do
				p:SetAttribute("Strand", k)
				p:SetAttribute("Segment", i)
			end
		end
		for i = 1, PULSE.BEADS do
			strand.beads[i] = neon(model, "Pulse", colors.edge, 1)
		end
		self.strands[k] = strand
	end
	local head = RiftFX.piece("Spark", colors.edge, HEAD) :: BasePart?
	if not head then -- no library: a plain diamond
		head = neon(model, "Head", colors.edge)
		head.Size = Vector3.new(0.4, 0.8, 0.4)
	end
	head.Name = "Head"
	head.CastShadow = false
	head.Parent = model
	self.head = head
	self.headSize = head.Size
	model.Parent = VFX.folder()
	self.model = model
	self.state = "idle"
	self.humming = 0
	self.pulse = 0
	self.connection = RunService.Heartbeat:Connect(function(dt)
		self:_draw(dt)
	end)
	return self
end

function RiftCable:_hand(): Vector3
	local arm = self.ctx.character:FindFirstChild("Right Arm") :: BasePart?
	return if arm then (arm.CFrame * HAND).Position else self.ctx.root.Position
end

-- where the strands leave: the pack's pods (the hips), else the right hand
function RiftCable:_origins(): { Vector3 }
	local pack = self.ctx.pack
	local pods = if pack and pack.podPoints then pack:podPoints() else {}
	return if #pods > 0 then pods else { self:_hand() }
end

-- each strand's origin now (a pack gone mid-line: they share the last one) and their middle
function RiftCable:_from(): ({ Vector3 }, Vector3)
	local from = self:_origins()
	while #from < #self.strands do
		table.insert(from, from[#from])
	end
	local mid = Vector3.zero
	for i = 1, #self.strands do
		mid += from[i]
	end
	return from, mid / #self.strands
end

function RiftCable:fire(point: Vector3, travel: number)
	local _, mid = self:_from()
	self.point, self.from = point, mid
	self.firedAt, self.travel = os.clock(), math.max(travel, 1e-3)
	self.state = "flying"
end

function RiftCable:bite(normal: Vector3?)
	self.state = "hooked"
	self:_spike(normal)
end

function RiftCable:moveTo(point: Vector3, normal: Vector3?)
	if self.state == "gone" or self.state == "snapping" then
		return
	end
	self.point = point
	if self.state == "hooked" then
		self:_spike(normal)
	end
end

-- the head as a spike driven into the point along -normal, SPIKE.OUT of it out
function RiftCable:_spike(normal: Vector3?)
	local _, mid = self:_from()
	local n = if normal and normal.Magnitude > 1e-3 then normal.Unit else (mid - self.point).Unit
	self.normal = n
	local long = self.headSize.Y / HEAD.Y * SPIKE.k.Y -- the spike's length (the head's mesh scaled by SPIKE.k)
	self.head.Size = self.headSize / HEAD * SPIKE.k
	-- its +Y into the surface, OUT of it left out
	local centre = self.point - n * (long / 2 - SPIKE.OUT)
	self.head.CFrame = CFrame.lookAt(centre, centre - n) * UPRIGHT
	self.tip = self.point + n * SPIKE.OUT
end

function RiftCable:taut()
	self.tautAt = os.clock()
end

function RiftCable:hum(u: number)
	self.humming = math.clamp(u, 0, 1)
end

function RiftCable:release(why: string?)
	if self.state == "gone" or self.state == "snapping" then
		return
	end
	local from = self:_from()
	if self.state == "hooked" and why ~= "lost" and why ~= "stop" then
		for i = 1, #self.strands do
			local to = (self.tip or self.point) - from[i]
			if to.Magnitude > 1e-3 then
				VFX.play("ArrowRelease", CFrame.lookAt(from[i], from[i] + to.Unit), { colors = self.colors, size = PUFF })
			end
		end
	end
	self.state = "snapping"
	self.snapAt = os.clock()
	self.snapFrom = from
	task.delay(SNAP + 0.05, function()
		self:destroy()
	end)
end

-- the cable's points from `a` to `b`, sagging `sag` studs at its middle and shaking `shake` across
local function curve(a: Vector3, b: Vector3, sag: number, shake: number): { Vector3 }
	local along = b - a
	local side = along:Cross(Vector3.yAxis)
	side = if side.Magnitude > 1e-3 then side.Unit else Vector3.xAxis
	local pts = {}
	for i = 0, SEGMENTS do
		local s = i / SEGMENTS
		local bow = math.sin(math.pi * s)
		table.insert(pts, a + along * s + Vector3.new(0, -sag * bow, 0) + side * (shake * bow))
	end
	return pts
end

-- one segment from `a` to `b`; `overlap` (x width) covers the joint at a bend (the clear sheath's would show doubled)
local function lay(part: Part, a: Vector3, b: Vector3, width: number, overlap: number)
	local len = (b - a).Magnitude
	if len < 1e-3 then
		part.Transparency = 1
		return
	end
	part.Size = Vector3.new(width, width, len + width * overlap)
	part.CFrame = CFrame.lookAt((a + b) / 2, b)
end

-- the point `s` (0..1) of the way along the cable's polyline
local function along(pts: { Vector3 }, s: number): (Vector3, Vector3)
	local f = math.clamp(s, 0, 1) * (#pts - 1)
	local i = math.min(math.floor(f) + 1, #pts - 1)
	local a, b = pts[i], pts[i + 1]
	return a:Lerp(b, f - (i - 1)), b - a
end

function RiftCable:_draw(dt: number)
	if self.state == "idle" or self.state == "gone" or not self.point then
		return
	end
	local now = os.clock()
	local from = self:_from()
	local b, sag, shake, fade, snap = self.tip or self.point, 0, 0, 0, 0
	if self.state == "flying" then
		local u = math.clamp((now - self.firedAt) / self.travel, 0, 1)
		b = self.from:Lerp(self.point, u)
		sag = TRAIL * (1 - u) * math.min(1, (b - from[1]).Magnitude / 6)
	elseif self.state == "snapping" then
		snap = math.clamp((now - self.snapAt) / SNAP, 0, 1)
		fade = snap
	end
	if self.tautAt and self.state == "hooked" then
		local t = now - self.tautAt
		if t < TWANG.time then
			shake = TWANG.amp * (1 - t / TWANG.time) ^ 2 * math.sin(t * TWANG.rate)
		end
	end
	local hum = if self.state == "hooked" then self.humming else 0
	local core = CORE * (1 + HUM.core * hum)
	local clear = SHEATH_CLEAR - HUM.clear * hum
	-- the beads run up each hooked strand, pod to hook
	self.pulse = (self.pulse + dt * (PULSE.RATE + (PULSE.FAST - PULSE.RATE) * hum)) % 1
	local pts
	for k, strand in self.strands do
		local a = if self.state == "snapping" then self.snapFrom[k]:Lerp(b, snap * snap) else from[k]
		pts = curve(a, b, sag, if k % 2 == 0 then -shake else shake) -- the strands twang apart
		for i = 1, SEGMENTS do
			local p, q = pts[i], pts[i + 1]
			lay(strand.sheath[i], p, q, WIDE, 0)
			lay(strand.core[i], p, q, core, 0.5)
			strand.sheath[i].Transparency = clear + (1 - clear) * fade
			strand.core[i].Transparency = fade
		end
		for i, bead in strand.beads do
			if self.state == "hooked" then
				local at, dir = along(pts, (self.pulse + (i - 1) / PULSE.BEADS) % 1)
				bead.Size = Vector3.new(PULSE.WIDE, PULSE.WIDE, PULSE.LONG)
				bead.CFrame = CFrame.lookAt(at, at + (if dir.Magnitude > 1e-3 then dir else Vector3.zAxis))
				bead.Transparency = 0
			else
				bead.Transparency = 1
			end
		end
	end
	if self.state == "flying" then
		local dir = pts[#pts] - pts[#pts - 1]
		self.head.CFrame = CFrame.lookAt(b, b + (if dir.Magnitude > 1e-3 then dir.Unit else Vector3.zAxis)) * UPRIGHT
	end
	self.head.Transparency = if self.state == "snapping" then 1 else 0
end

function RiftCable:destroy()
	if self.state == "gone" then
		return
	end
	self.state = "gone"
	self.connection:Disconnect()
	self.model:Destroy()
end

return RiftCable
