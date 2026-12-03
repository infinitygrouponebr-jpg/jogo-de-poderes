--[[
RiftFX: Rift Lines' own effects (spec docs/superpowers/specs/2026-10-14-rift-lines-movement-design.md s5), out of VFX.luau
(it sits at Roblox's 200k-character Source cap) and put into its VFX.play through VFX.kit. Require it before playing
them (RiftCable does).

	VFX.play("RiftBite", frame, { colors, world, size, ride?, cracks?, long?, wide?, hold? }) -> Model -- the hook
	                                                           -- biting (frame: at the point, out of it)
	RiftFX.piece(name, tone, k) -> MeshPart?   -- a VFX library piece, Neon in `tone`, `k` its size's scale, showing
	RiftFX.colorsOf(ctx) -> { edge, body, deep } -- the pack's and the line's colours: ice blue
	RiftFX.thrustJets(ctx, power) -> { stop, setPower } -- the jump pack firing (the jets' thrust): jets off the
	                                          -- pack's nozzles

RiftBite: the arrow hit's layers in the line's colours and, biting the world (opts.world), BITE.CRACKS Neon cracks
("Crack": the Scar mesh in the deep colour, BITE.WIDE across) racing out over the surface from the point, each
BITE.LONG studs over BITE.OPEN s, cooling after BITE.HOLD s over BITE.COOL s: the hook splits what it bites. On a
moving part (`ride`: a grapple mount) the cracks ride it, placed from it every frame (gone with it); cracks, long, wide
and hold override BITE's.
ThrustJets (14 Oct, Flynn: "make the jumppack vfxs cooler in these hover modes"; spec 2026-10-14-bo3-thrust-design s4),
power 0..1 (the thrust 1, the grapple's reel lower; setPower changes it): from each pack nozzle along its exhaust a JetFlame
(a faceted cone in the body colour, a little clear) JETS.FLAME long x power, its length flickering; inside it a JetCore,
the same cone white-hot, JETS.CORE of its length; three JetDiamonds (shock diamonds) in the edge colour at JETS.DIAMONDS
of the flame, pulsing; a NozzleRing (ThinRing) round the mouth; a JetSpark (Spark) shot down the exhaust every
JETS.SPARK_EVERY s at JETS.SPARK_SPEED, gone in JETS.SPARK_LIFE s; from power JETS.RINGS_FROM a thin ring (ThinRing)
dropping off the feet every JETS.RING s, growing to JETS.RING_TO across and falling JETS.DROP as it fades. It follows
the nozzles every Heartbeat; stop() shrinks and fades it over JETS.FADE s, then it goes.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local VFX = require(script.Parent:WaitForChild("VFX"))
require(script.Parent:WaitForChild("VFXLine")) -- ArrowHit, the bite's layers
local K = VFX.kit

local BITE = { CRACKS = 5, WIDE = 0.42, LONG = { 2, 3.4 }, OPEN = 0.07, HOLD = 0.3, COOL = 0.45, JITTER = 0.7 }
local JETS = { FLAME = { 2.2, 3.2 }, WIDE = 0.5, CLEAR = 0.35, CORE = 0.45, CORE_WIDE = 0.24, FLICKER = 23,
	DIAMONDS = { 0.25, 0.5, 0.75 }, DIAMOND = { 0.45, 0.28 }, PULSE = 31, NOZZLE = 0.7, SPARKS = 6, SPARK_EVERY = 0.05,
	SPARK_SPEED = 40, SPARK_LIFE = 0.15, SPARK = 0.16, FADE = 0.12, RINGS_FROM = 0.8, RING = 0.16, RING_TO = 5,
	RING_TIME = 0.34, DROP = 1.6 }
local WHITE_HOT = Color3.fromRGB(255, 250, 236)
local RIFT_BLUE = { edge = Color3.fromRGB(205, 240, 255), body = Color3.fromRGB(110, 200, 255),
	deep = Color3.fromRGB(30, 110, 210) }
local UPRIGHT = CFrame.Angles(-math.pi / 2, 0, 0) -- a lookAt frame turned so its +Y runs along its look

local RiftFX = {}

function RiftFX.piece(name: string, tone: Color3, k: Vector3): MeshPart?
	local lib = K.library()
	local p = lib and K.own(lib, name, tone, k)
	if p then
		p.Transparency = 0
	end
	return p
end

function RiftFX.colorsOf(_ctx): { [string]: Color3 }
	return RIFT_BLUE
end

function RiftFX.thrustJets(ctx, power: number): { stop: () -> (), setPower: (number) -> () }
	local colors = RiftFX.colorsOf(ctx)
	local model = Instance.new("Model")
	model.Name = "ThrustJets"
	local jets = {}
	for _, nozzle in ctx.pack.nozzles do
		local j = { nozzle = nozzle, diamonds = {}, sparks = {}, nextSpark = 0 }
		j.flame = RiftFX.piece("JetFlame", colors.body, Vector3.one)
		j.core = RiftFX.piece("JetFlame", WHITE_HOT, Vector3.one)
		j.ring = RiftFX.piece("ThinRing", colors.edge, Vector3.one)
		if not (j.flame and j.core and j.ring) then
			continue
		end
		j.flame.Name, j.core.Name, j.ring.Name = "JetFlame", "JetCore", "NozzleRing"
		j.flame.Parent, j.core.Parent, j.ring.Parent = model, model, model
		for _ = 1, #JETS.DIAMONDS do
			local d = RiftFX.piece("JetDiamond", colors.edge, Vector3.one)
			if d then
				d.Name, d.Parent = "JetDiamond", model
				table.insert(j.diamonds, d)
			end
		end
		for _ = 1, JETS.SPARKS do
			local spark = RiftFX.piece("Spark", colors.edge, Vector3.one)
			if spark then
				spark.Name, spark.Transparency, spark.Parent = "JetSpark", 1, model
				table.insert(j.sparks, { part = spark, born = -math.huge, from = Vector3.zero, vel = Vector3.zero })
			end
		end
		table.insert(jets, j)
	end
	local lib = K.library()
	local ringT = lib and lib:FindFirstChild("ThinRing") :: MeshPart?
	local sparkT = lib and lib:FindFirstChild("Spark") :: MeshPart?
	local rings = {}
	model.Parent = VFX.folder()
	local born, lastRing, stopAt = os.clock(), -math.huge, nil
	local function lay(part: BasePart, from: Vector3, dir: Vector3, long: number, wide: number)
		part.Size = Vector3.new(wide, long, wide)
		part.CFrame = CFrame.lookAt(from + dir * (long / 2), from + dir * long) * UPRIGHT
	end
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local t = now - born
		local fade = if stopAt then math.clamp((now - stopAt) / JETS.FADE, 0, 1) else 0
		if fade >= 1 then
			conn:Disconnect()
			model:Destroy()
			return
		end
		local p = power * (1 - fade)
		for i, j in jets do
			if not j.nozzle.Parent then
				continue
			end
			local at = j.nozzle.WorldCFrame
			local from, dir = at.Position, at.LookVector
			local flick = 0.5 + 0.5 * math.sin(t * JETS.FLICKER + i * 2.1)
			local long = (JETS.FLAME[1] + (JETS.FLAME[2] - JETS.FLAME[1]) * flick) * (0.45 + 0.55 * p)
			lay(j.flame, from, dir, long, JETS.WIDE * (0.7 + 0.3 * p))
			lay(j.core, from, dir, long * JETS.CORE, JETS.CORE_WIDE * (0.7 + 0.3 * p))
			j.flame.Transparency = math.max(JETS.CLEAR, fade)
			j.core.Transparency = fade
			for k, d in j.diamonds do
				local f = JETS.DIAMONDS[k]
				local pulse = 0.85 + 0.3 * (0.5 + 0.5 * math.sin(t * JETS.PULSE + k * 1.7 + i))
				local size = (JETS.DIAMOND[1] + (JETS.DIAMOND[2] - JETS.DIAMOND[1]) * f) * pulse * (0.6 + 0.4 * p)
				local c = from + dir * (long * f)
				d.Size = Vector3.new(size, size * 1.5, size * 0.866)
				d.CFrame = CFrame.lookAt(c, c + dir) * UPRIGHT
				d.Transparency = fade
			end
			if ringT then
				local mouth = JETS.NOZZLE * (0.9 + 0.1 * flick)
				j.ring.Size = Vector3.new(mouth, ringT.Size.Y, mouth)
				j.ring.CFrame = CFrame.lookAt(from, from + dir) * UPRIGHT
				j.ring.Transparency = fade
			end
			if not stopAt and now >= j.nextSpark and #j.sparks > 0 then -- the oldest spark goes again
				j.nextSpark = now + JETS.SPARK_EVERY
				local s = j.sparks[1]
				for _, other in j.sparks do
					if other.born < s.born then
						s = other
					end
				end
				local spread = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.5
				s.born, s.from = now, from + dir * 0.3
				s.vel = (dir + spread).Unit * JETS.SPARK_SPEED * (0.8 + 0.4 * math.random())
			end
			for _, s in j.sparks do
				local u = (now - s.born) / JETS.SPARK_LIFE
				if u >= 1 or not sparkT then
					s.part.Transparency = 1
				else
					local where = s.from + s.vel * (now - s.born)
					local size = JETS.SPARK * (1 - u)
					s.part.Size = Vector3.new(size, size * 3, size)
					s.part.CFrame = CFrame.lookAt(where, where + s.vel) * UPRIGHT
					s.part.Transparency = math.max(fade, u * 0.6)
				end
			end
		end
		if not stopAt and power >= JETS.RINGS_FROM and ringT and now - lastRing >= JETS.RING and ctx.root.Parent then
			lastRing = now
			local r = ringT:Clone()
			r.Name = "ThrustRing"
			r.Material, r.Color, r.TextureID = Enum.Material.Neon, colors.edge, ""
			r.Anchored, r.CastShadow = true, false
			r.CanCollide, r.CanQuery, r.CanTouch = false, false, false
			r.Parent = model
			table.insert(rings, { part = r, born = now, at = ctx.root.Position - Vector3.new(0, 3.2, 0) })
		end
		for i = #rings, 1, -1 do
			local r = rings[i]
			local u = (now - r.born) / JETS.RING_TIME
			if u >= 1 then
				r.part:Destroy()
				table.remove(rings, i)
			elseif ringT then
				local d = 1 + (JETS.RING_TO - 1) * (1 - (1 - u) ^ 2)
				r.part.Size = Vector3.new(d, ringT.Size.Y, d)
				r.part.CFrame = CFrame.new(r.at - Vector3.new(0, JETS.DROP * u, 0))
				r.part.Transparency = math.max(u, fade)
			end
		end
	end)
	return {
		stop = function()
			stopAt = stopAt or os.clock()
		end,
		setPower = function(p: number)
			power = math.clamp(p, 0, 1)
		end,
	}
end

VFX.register("RiftBite", function(frame: CFrame?, opts: { [string]: any }): Instance?
	local at = frame :: CFrame
	local hit = VFX.play("ArrowHit", at, opts)
	local lib = K.library()
	local scarT = lib and lib:FindFirstChild("Scar") :: MeshPart?
	if not (opts.world and lib and scarT) then
		return hit
	end
	local ride = opts.ride :: BasePart? -- the cracks' frames are kept in its space and placed from it every frame
	local count, long, hold = opts.cracks or BITE.CRACKS, opts.long or BITE.LONG, opts.hold or BITE.HOLD
	local n = at.LookVector
	local side = n:Cross(if math.abs(n.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis).Unit
	local model = Instance.new("Model")
	model.Name = "RiftBite"
	local cracks = {}
	local turn = math.random() * math.pi * 2
	local kx = (opts.wide or BITE.WIDE) / K.SCAR_BUILT
	local base = if ride then ride.CFrame else CFrame.identity
	for i = 1, count do
		local a = turn + (i - 1) / count * math.pi * 2 + (math.random() - 0.5) * BITE.JITTER
		local d = CFrame.fromAxisAngle(n, a):VectorToWorldSpace(side)
		local part = K.own(lib, "Scar", opts.colors.deep, Vector3.new(kx, 1, 0.2)) :: MeshPart
		part.Name = "Crack"
		part.Parent = model
		table.insert(cracks, { part = part, at = base:ToObjectSpace(CFrame.lookAt(at.Position, at.Position + d, n)),
			long = long[1] + math.random() * (long[2] - long[1]) })
	end
	model.Parent = VFX.folder()
	local finish = BITE.OPEN + hold + BITE.COOL
	K.animate(model, function(t: number): boolean
		local open = math.clamp(t / BITE.OPEN, 0, 1)
		local cool = math.clamp((t - BITE.OPEN - hold) / BITE.COOL, 0, 1)
		local now = if not ride then CFrame.identity elseif ride.Parent then ride.CFrame else nil
		for _, c in cracks do
			local k = Vector3.new(kx, 1, math.max(0.05, c.long * (1 - (1 - open) ^ 2)))
			c.part.Size = scarT.Size * k
			if now then
				c.part.CFrame = K.seated(now * c.at, "Scar", k)
			end
			c.part.Transparency = if now then cool else 1
		end
		return t >= finish
	end, BITE.OPEN, finish + 0.5)
	return model
end)

return RiftFX
