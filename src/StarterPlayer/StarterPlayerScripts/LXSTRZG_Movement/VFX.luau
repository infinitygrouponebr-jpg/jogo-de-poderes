--[[
VFX: the movement's one-shot effects, layered the way the best Roblox games build theirs (VFXPack's anime study):
one bright peak frame, crisp painted 2D meshes, needle streaks, flipbook dust and thrown chips. The assets come from
tools/vfx_assets.py, installed into ReplicatedStorage.LXSTRZG_MovementVFX (an attribute per asset holds its content id;
meshes also get a MeshPart template).

	VFX.play("HeavyLanding", cframe, { ground = Color3, scale = number? })  -- cframe: the ground point, Y the normal
	VFX.play("Boost", cframe?, { nozzles = { Attachment }, ring = boolean?, small = boolean? }) -- a thruster kick at
	                                    -- each nozzle; ring: two rings racing out in cframe's plane; small: tongues and
	                                    -- sparks only (a dodge)
	VFX.play("Afterimage", nil, { character = Model })                      -- a fading Neon copy of the R6 body
	VFX.play("GroundPound", cframe, { ground = Color3? })                   -- a heavy landing x1.6 and a rift ring
	VFX.loop("SlideTrail" | "WallSparks", attachment) -> { stop = () -> () } -- running emitters until stop()
	VFX.asset("needle") -> content id or nil
	VFX.folder() -> workspace.LXSTRZG_MovementFX (made when missing)
	VFX.photo() -> boolean  -- photo mode (captures): workspace attribute MovementPhoto; while it's on, effects hold
	                        -- still and none of them cleans itself up for VFX.PHOTO_HOLD seconds
	VFX.register(name, fn)  -- another module's effect (VFXLine's puffs, RiftFX's hook bite) played by VFX.play

Effects go into workspace.LXSTRZG_MovementFX (client-side) and clean themselves up; a boost's emitters ride on an attachment
beside each nozzle ("BoostBurst", gone after 1.2 s), so the burst leaves the pod as it moves. Missing assets leave
their layer out. The colours are the jump pack's palette: white, ice and blue.
]]
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VFX = {}

local function library(): Instance?
	return ReplicatedStorage:FindFirstChild("LXSTRZG_MovementVFX")
end

function VFX.asset(name: string): string?
	local lib = library()
	return lib and lib:GetAttribute(name)
end

local function fxFolder(): Folder
	local folder = workspace:FindFirstChild("LXSTRZG_MovementFX")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "LXSTRZG_MovementFX"
		folder.Parent = workspace
	end
	return folder
end

VFX.folder = fxFolder

VFX.PHOTO_HOLD = 300

function VFX.photo(): boolean
	return workspace:GetAttribute("MovementPhoto") == true
end

-- NumberSequence from time/value pairs
local function ns(...: number): NumberSequence
	local args, keys = { ... }, {}
	for i = 1, #args, 2 do
		table.insert(keys, NumberSequenceKeypoint.new(args[i], args[i + 1]))
	end
	return NumberSequence.new(keys)
end

local function emitter(parent: Instance, asset: string, props: { [string]: any }): ParticleEmitter?
	local texture = VFX.asset(asset)
	if not texture then
		return nil
	end
	local e = Instance.new("ParticleEmitter")
	e.Name = asset
	e.Texture = texture
	e.Enabled = false
	e.Rate = 0
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

-- an emitter's burst; in photo mode it also leaves its last count and time on the emitter (Burst, BurstAt), for a
-- capture tool that can't see particles
local function emit(e: ParticleEmitter, n: number)
	if VFX.photo() then
		e:SetAttribute("Burst", n)
		e:SetAttribute("BurstAt", os.clock())
	end
	e:Emit(n)
end

-- Radial sprays flat across the ground come from a Cylinder emitter (ShapeStyle Surface, ShapeInOut Outward) on a
-- part whose X axis - a cylinder emitter's axis - points along the ground normal (seen in Play, 13 Oct). Emit()
-- particles all leave with the emitter's end-of-frame transform, so turning an attachment between Emit calls
-- can't spread them.
local RADIAL = { Shape = Enum.ParticleEmitterShape.Cylinder, ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
	ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward }
local X_UP = CFrame.Angles(0, 0, math.pi / 2)

local function with(base: { [string]: any }, extra: { [string]: any }): { [string]: any }
	local out = table.clone(base)
	for k, v in extra do
		out[k] = v
	end
	return out
end

local WHITE = Color3.new(1, 1, 1)
local ICE = Color3.fromRGB(175, 235, 255)

local function scaled(seq: NumberSequence, k: number): NumberSequence
	local keys = {}
	for _, kp in seq.Keypoints do
		table.insert(keys, NumberSequenceKeypoint.new(kp.Time, kp.Value * k, kp.Envelope * k))
	end
	return NumberSequence.new(keys)
end

-- spark colours: near white into the edge colour into the body colour
local function burstTint(colors): ColorSequence
	return ColorSequence.new({ ColorSequenceKeypoint.new(0, colors.edge:Lerp(WHITE, 0.55)),
		ColorSequenceKeypoint.new(0.4, colors.edge), ColorSequenceKeypoint.new(1, colors.body) })
end

-- a flat ring wearing `band` that races out in cframe's plane from `from` to `to` studs across over `time`, fading
-- after `hold`; `delay` holds it back (invisible) first; `tint` colours it (white by default); in photo mode it stands
-- still half way out
local function ring(model: Instance, cframe: CFrame, band: string?, from: number, to: number, time: number,
	hold: number, delay: number?, tint: Color3?): MeshPart?
	local lib = library()
	local template = lib and lib:FindFirstChild("ShockRing")
	if not (template and band) then
		return nil
	end
	local r = template:Clone() :: MeshPart
	r.TextureID = band :: string
	r.Material = Enum.Material.SmoothPlastic
	r.Color = tint or WHITE
	local thin = r.Size.Y
	r.Size = Vector3.new(from, thin, from)
	r.CFrame = cframe + cframe.UpVector * 0.06
	r.Transparency = if delay then 1 else 0.02 -- a MeshPart only shows its texture's alpha below full opacity
	r.Parent = model
	if VFX.photo() then -- photo mode: held half way out
		r.Size = Vector3.new((from + to) / 2, thin, (from + to) / 2)
		r.Transparency = 0.02
		return r
	end
	local function go()
		if not r.Parent then
			return
		end
		r.Transparency = 0.02
		TweenService:Create(r, TweenInfo.new(time, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Size = Vector3.new(to, thin, to),
		}):Play()
		TweenService:Create(r, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, hold), {
			Transparency = 1,
		}):Play()
	end
	if delay then
		task.delay(delay, go)
	else
		go()
	end
	return r
end

local EFFECTS = {}

-- a hard landing: one bright frame at the feet, needles raking out across the floor, a thin shock ring racing out,
-- low dust rolling out and chips of the ground thrown up
EFFECTS.HeavyLanding = function(cframe: CFrame, opts: { [string]: any }): Model
	local ground = opts.ground or Color3.fromRGB(120, 108, 92)
	local k = opts.scale or 1 -- sizes, speeds and the ring's reach
	local model = Instance.new("Model")
	model.Name = "HeavyLanding"
	-- the radial emitters' cylinder: 1 stud across, its axis (the part's X) along the ground normal
	local holder = Instance.new("Part")
	holder.Name = "Holder"
	holder.Anchored = true
	holder.CanCollide, holder.CanQuery, holder.CanTouch = false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 1, 1)
	holder.CFrame = cframe * CFrame.new(0, 0.35, 0) * X_UP
	holder.Parent = model
	model.PrimaryPart = holder
	local flat = Instance.new("Attachment") -- upright again, for the flash and the chips
	flat.CFrame = X_UP:Inverse()
	flat.Parent = holder

	local flash = emitter(flat, "flash", {
		Color = ColorSequence.new(Color3.fromRGB(255, 250, 238)),
		LightEmission = 0.7,
		Brightness = 2,
		Size = scaled(ns(0, 3.2, 1, 5.5), k),
		Transparency = ns(0, 0.1, 1, 1),
		Lifetime = NumberRange.new(0.09, 0.11),
		Speed = NumberRange.new(0),
		ZOffset = 1,
	})
	local needles = emitter(holder, "needle", with(RADIAL, {
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = ns(0, -0.6, 1, -0.6),
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 236, 200)),
		LightEmission = 0.6,
		Brightness = 1.5,
		Size = scaled(ns(0, 1.7, 1, 0.4), k),
		Transparency = ns(0, 0.05, 0.7, 0.35, 1, 1),
		Lifetime = NumberRange.new(0.14, 0.22),
		Speed = NumberRange.new(46 * k, 70 * k),
		SpreadAngle = Vector2.new(4, 4),
		Drag = 2,
	}))
	local dust = emitter(holder, "land_dust", with(RADIAL, {
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		Color = ColorSequence.new(Color3.fromRGB(240, 232, 218):Lerp(ground, 0.2)),
		LightEmission = 0,
		LightInfluence = 1,
		Size = scaled(ns(0, 1.6, 0.35, 3.8, 1, 5.4), k),
		Transparency = ns(0, 0.2, 0.6, 0.45, 1, 1),
		Lifetime = NumberRange.new(0.8, 1.15),
		Speed = NumberRange.new(16 * k, 24 * k),
		SpreadAngle = Vector2.new(8, 8),
		Drag = 4.5,
		Acceleration = Vector3.new(0, 1.2, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-50, 50),
	}))
	local chips = emitter(flat, "chip", {
		EmissionDirection = Enum.NormalId.Top,
		Color = ColorSequence.new(ground:Lerp(Color3.fromRGB(92, 82, 70), 0.45)),
		LightEmission = 0,
		Size = scaled(ns(0, 0.42, 1, 0.3), k),
		Transparency = ns(0, 0, 0.85, 0, 1, 1),
		Lifetime = NumberRange.new(0.6, 1),
		Speed = NumberRange.new(16 * k, 30 * k),
		SpreadAngle = Vector2.new(40, 40),
		Acceleration = Vector3.new(0, -90, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-480, 480),
	})

	ring(model, cframe, VFX.asset("shock_band"), 2, 19 * k, 0.34, 0.12)

	model.Parent = opts.parent or fxFolder()
	if flash then
		emit(flash, 1)
	end
	if needles then
		emit(needles, 16)
	end
	if dust then
		emit(dust, 20)
	end
	if chips then
		emit(chips, 9)
	end
	Debris:AddItem(model, 1.5)
	return model
end

-- a thruster kick: at each nozzle a flash, crisp flame-petal bursts opening out along the exhaust, flame tongues and
-- needle sparks streaking down it; with `ring`, a rift ring racing out in cframe's plane and a smaller one just behind it
local function burst(nozzle: Attachment, small: boolean?): Attachment?
	if not nozzle.Parent then
		return nil
	end
	local a = Instance.new("Attachment")
	a.Name = "BoostBurst"
	a.CFrame = nozzle.CFrame
	a.Parent = nozzle.Parent
	local front = Enum.NormalId.Front -- the nozzle's LookVector is its exhaust
	local layers = {
		{ 1, emitter(a, "flash", {
			Color = ColorSequence.new(WHITE, ICE),
			LightEmission = 1,
			Brightness = 2,
			Size = ns(0, 1.2, 1, 2),
			Transparency = ns(0, 0.1, 1, 1),
			Lifetime = NumberRange.new(0.07, 0.09),
			Speed = NumberRange.new(0),
			ZOffset = 0.5,
		}) },
		{ 3, emitter(a, "thrust_burst", {
			EmissionDirection = front,
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			Color = ColorSequence.new(WHITE),
			LightEmission = 1,
			Size = ns(0, 0.9, 1, 2.2),
			Transparency = ns(0, 0, 0.75, 0.15, 1, 1),
			Lifetime = NumberRange.new(0.25, 0.35),
			Speed = NumberRange.new(18, 26),
			SpreadAngle = Vector2.new(8, 8),
			Drag = 6,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-120, 120),
		}) },
		{ 5, emitter(a, "flame_tongue", {
			EmissionDirection = front,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = ns(0, -0.5, 1, -0.5),
			Color = ColorSequence.new(WHITE, ICE),
			LightEmission = 1,
			Size = ns(0, 1.1, 1, 0.2),
			Transparency = ns(0, 0, 0.6, 0.15, 1, 1),
			Lifetime = NumberRange.new(0.12, 0.2),
			Speed = NumberRange.new(30, 45),
			SpreadAngle = Vector2.new(6, 6),
		}) },
		{ 8, emitter(a, "needle", {
			EmissionDirection = front,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = ns(0, -0.6, 1, -0.6),
			Color = ColorSequence.new(WHITE, ICE),
			LightEmission = 1,
			Brightness = 1.5,
			Size = ns(0, 0.9, 1, 0.25),
			Transparency = ns(0, 0, 0.7, 0.3, 1, 1),
			Lifetime = NumberRange.new(0.15, 0.25),
			Speed = NumberRange.new(40, 60),
			SpreadAngle = Vector2.new(25, 25),
			Drag = 3,
		}) },
	}
	for i, layer in layers do
		local count, e = layer[1], layer[2]
		if e and small and i <= 2 then
			e:Destroy() -- a small kick: no flash, no bursts
		elseif e then
			emit(e, if small then math.ceil(count * 0.6) else count)
		end
	end
	Debris:AddItem(a, 1.2)
	return a
end

EFFECTS.Boost = function(cframe: CFrame?, opts: { [string]: any }): Model
	local model = Instance.new("Model")
	model.Name = "Boost"
	for _, nozzle in opts.nozzles or {} do
		burst(nozzle, opts.small)
	end
	if opts.ring and cframe then
		local band = VFX.asset("rift_band")
		local reach = opts.ringSize or 12
		ring(model, cframe, band, 1.5, reach, 0.25, 0.1)
		ring(model, cframe, band, 1, reach * 2 / 3, 0.25, 0.1, 0.05)
	end
	model.Parent = opts.parent or fxFolder()
	Debris:AddItem(model, 1.2)
	return model
end

-- a dash's afterimage: plain anchored Neon copies of the six R6 parts where they are now (the kit's IK legs when they
-- stand in for the real ones), fading out
local BODY = { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }

EFFECTS.Afterimage = function(_: CFrame?, opts: { [string]: any }): Model?
	local character = opts.character
	if not character then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Afterimage"
	local vm = character:FindFirstChild("ViewModel")
	for _, name in BODY do
		local real = character:FindFirstChild(name)
		local fake = vm and vm:FindFirstChild(name)
		if fake and fake:IsA("BasePart") and fake.Transparency < 0.5 then
			real = fake
		end
		if not (real and real:IsA("BasePart")) then
			continue
		end
		local copy = Instance.new("Part")
		copy.Name = name
		copy.Size = real.Size
		copy.CFrame = real.CFrame
		copy.Anchored = true
		copy.CanCollide, copy.CanQuery, copy.CanTouch = false, false, false
		copy.CastShadow = false
		copy.Material = Enum.Material.Neon
		copy.Color = ICE
		copy.Transparency = 0.55
		local mesh = real:FindFirstChildOfClass("SpecialMesh")
		if mesh then
			local m = Instance.new("SpecialMesh")
			m.MeshType = mesh.MeshType
			m.MeshId = mesh.MeshId
			m.Scale = mesh.Scale
			m.Parent = copy
		end
		copy.Parent = model
		TweenService:Create(copy, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Transparency = 1,
		}):Play()
	end
	model.Parent = fxFolder()
	Debris:AddItem(model, 0.3)
	return model
end

-- a ground pound's impact: the heavy landing at 1.6x and a wide rift ring flat on the ground
EFFECTS.GroundPound = function(cframe: CFrame, opts: { [string]: any }): Model
	local model = Instance.new("Model")
	model.Name = "GroundPound"
	EFFECTS.HeavyLanding(cframe, with(opts, { scale = 1.6, parent = model }))
	ring(model, cframe + cframe.UpVector * 0.04, VFX.asset("rift_band"), 2, 24, 0.3, 0.12)
	model.Parent = fxFolder()
	Debris:AddItem(model, 1.5)
	return model
end

-- voxel chips thrown out along cframe's look and up (VFXLine's hit puffs) - most in `target`'s colour, some in
-- `tint` - falling, spinning and shrinking out (one Heartbeat steps them all)
local CHIP_GRAVITY = Vector3.new(0, -70, 0)

local function chips(model: Model, cframe: CFrame, target: Color3, tint: Color3, count: number)
	local dir = cframe.LookVector
	local list = {}
	for i = 1, count do
		local c = Instance.new("Part")
		c.Name = "Chip"
		c.Anchored = true
		c.CanCollide, c.CanQuery, c.CanTouch = false, false, false
		c.CastShadow = false
		local own = i <= math.ceil(count * 0.7)
		c.Material = if own then Enum.Material.SmoothPlastic else Enum.Material.Neon
		c.Color = if own then target else tint
		local size = 0.25 + math.random() * 0.2
		c.Size = Vector3.one * size
		c.CFrame = cframe * CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
		c.Parent = model
		-- along the swing, spread 40 deg, and up
		local spread = CFrame.fromAxisAngle(Vector3.yAxis, math.rad(math.random(-40, 40)))
			* CFrame.fromAxisAngle(cframe.RightVector, math.rad(math.random(-25, 25)))
		local v = spread:VectorToWorldSpace(dir) * (14 + math.random() * 14) + Vector3.new(0, 8 + math.random() * 10, 0)
		local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5).Unit * math.rad(math.random(360, 900))
		table.insert(list, { part = c, v = v, spin = spin, size = size, life = 0.5 + math.random() * 0.3 })
	end
	local age = 0
	local conn
	conn = RunService.Heartbeat:Connect(function(dt)
		if VFX.photo() and age > 0.03 then
			return -- held still for a capture
		end
		age += dt
		local alive = false
		for _, chip in list do
			local part = chip.part
			if not part.Parent then
				continue
			end
			local u = age / chip.life
			if u >= 1 then
				part:Destroy()
				continue
			end
			alive = true
			chip.v += CHIP_GRAVITY * dt
			local turn = CFrame.fromAxisAngle(chip.spin.Unit, chip.spin.Magnitude * dt)
			part.CFrame = CFrame.new(part.Position + chip.v * dt) * turn * part.CFrame.Rotation
			part.Size = Vector3.one * chip.size * (1 - u * u) -- shrinking out, quicker at the end
		end
		if not alive then
			conn:Disconnect()
		end
	end)
	model.Destroying:Once(function()
		conn:Disconnect()
	end)
end

-- the library meshes' bounds centres from their origins, for seated (RiftFX's hook bite: the scar's cut)
VFX.CENTRES = {
	Scar = Vector3.new(-0.0092, 0.03, -0.5),
}

-- particle layers in `colors` from one point (VFXLine's puffs): a star flash, needles raking out across the floor, sparks thrown up and falling, slivers, dust rolling out
-- (the floor's colour), chips of the floor and a shock ring (shock_band, tinted the edge colour). spec: { star (its
-- size, studs), needles, sparks, slivers, dust, chips (counts), ring = { from, to, time } (studs across, s), scale }
-- (nil: none of it). cframe: on the floor, its Y the floor's normal. The emitters live on a clear holder in `model`.
-- The polish run's upgrade (Flynn: "allmost over the top") makes every burst LAYERS_MORE as many and LAYERS_BIGGER bigger.
local LAYERS_MORE, LAYERS_BIGGER = 1.35, 1.15
local function layers(model: Instance, cframe: CFrame, colors, ground: Color3?, spec: { [string]: any })
	local k = (spec.scale or 1) * LAYERS_BIGGER
	local soil = ground or Color3.fromRGB(120, 116, 108)
	local holder = Instance.new("Part")
	holder.Name = "Layers"
	holder.Anchored = true
	holder.CanCollide, holder.CanQuery, holder.CanTouch = false, false, false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 1.2 * k, 1.2 * k)
	holder.CFrame = cframe * CFrame.new(0, 0.35, 0) * X_UP
	holder.Parent = model
	local flat = Instance.new("Attachment")
	flat.CFrame = X_UP:Inverse()
	flat.Parent = holder
	local tint = burstTint(colors)
	local out = {}
	if spec.star then
		table.insert(out, { 1, emitter(flat, "hit_star", {
			Color = ColorSequence.new(colors.edge:Lerp(WHITE, 0.6), colors.edge),
			LightEmission = 1,
			Brightness = 2,
			Size = scaled(ns(0, spec.star * 0.2, 0.35, spec.star * 0.5, 1, spec.star * 0.12), LAYERS_BIGGER),
			Transparency = ns(0, 0, 0.7, 0.1, 1, 1),
			Lifetime = NumberRange.new(0.2),
			Speed = NumberRange.new(0),
			Rotation = NumberRange.new(0, 360),
			ZOffset = 2,
		}) })
	end
	if spec.needles then
		table.insert(out, { spec.needles, emitter(holder, "needle", with(RADIAL, {
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = ns(0, -0.6, 1, -0.6),
			Color = tint,
			LightEmission = 1,
			Brightness = 1.6,
			Size = scaled(ns(0, 2.2, 1, 0.5), k),
			Transparency = ns(0, 0.05, 0.7, 0.35, 1, 1),
			Lifetime = NumberRange.new(0.16, 0.26),
			Speed = NumberRange.new(55 * k, 85 * k),
			SpreadAngle = Vector2.new(5, 5),
			Drag = 2,
		})) })
	end
	if spec.sparks then
		table.insert(out, { spec.sparks, emitter(flat, "needle", {
			EmissionDirection = Enum.NormalId.Top,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = ns(0, -0.6, 1, -0.6),
			Color = tint,
			LightEmission = 1,
			Brightness = 1.6,
			Size = scaled(ns(0, 1.1, 1, 0.2), k),
			Transparency = ns(0, 0, 0.75, 0.3, 1, 1),
			Lifetime = NumberRange.new(0.35, 0.65),
			Speed = NumberRange.new(30 * k, 62 * k),
			SpreadAngle = Vector2.new(38, 38),
			Acceleration = Vector3.new(0, -75, 0),
			Drag = 1,
		}) })
	end
	if spec.slivers then
		table.insert(out, { spec.slivers, emitter(flat, "sliver", {
			EmissionDirection = Enum.NormalId.Top,
			Color = ColorSequence.new(colors.edge, colors.body),
			LightEmission = 1,
			Brightness = 1.5,
			Size = scaled(ns(0, 0.55, 1, 0), k),
			Transparency = ns(0, 0, 0.7, 0.2, 1, 1),
			Lifetime = NumberRange.new(0.35, 0.6),
			Speed = NumberRange.new(18 * k, 34 * k),
			SpreadAngle = Vector2.new(55, 55),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-600, 600),
			Acceleration = Vector3.new(0, -45, 0),
			Drag = 2,
		}) })
	end
	if spec.dust then
		table.insert(out, { spec.dust, emitter(holder, "land_dust", with(RADIAL, {
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			Color = ColorSequence.new(Color3.fromRGB(240, 232, 218):Lerp(soil, 0.25)),
			LightEmission = 0,
			LightInfluence = 1,
			Size = scaled(ns(0, 1.8, 0.35, 4.2, 1, 6), k),
			Transparency = ns(0, 0.2, 0.6, 0.45, 1, 1),
			Lifetime = NumberRange.new(0.8, 1.2),
			Speed = NumberRange.new(18 * k, 28 * k),
			SpreadAngle = Vector2.new(10, 10),
			Drag = 4.5,
			Acceleration = Vector3.new(0, 1.5, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-50, 50),
		})) })
	end
	if spec.chips then
		table.insert(out, { spec.chips, emitter(flat, "chip", {
			EmissionDirection = Enum.NormalId.Top,
			Color = ColorSequence.new(soil:Lerp(Color3.fromRGB(92, 82, 70), 0.45)),
			LightEmission = 0,
			Size = scaled(ns(0, 0.5, 1, 0.35), k),
			Transparency = ns(0, 0, 0.85, 0, 1, 1),
			Lifetime = NumberRange.new(0.6, 1),
			Speed = NumberRange.new(18 * k, 34 * k),
			SpreadAngle = Vector2.new(40, 40),
			Acceleration = Vector3.new(0, -90, 0),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-480, 480),
		}) })
	end
	if spec.ring then
		ring(model, cframe, VFX.asset("shock_band"), spec.ring[1] * k, spec.ring[2] * k, spec.ring[3], 0.1, nil, colors.edge)
	end
	for _, layer in out do
		if layer[2] then
			emit(layer[2], math.round(layer[1] * (if layer[1] > 1 then LAYERS_MORE else 1)))
		end
	end
	return holder
end

-- a model of its own in the FX folder for a burst of layers that outlives the effect that made it, gone after `life`
local function burstModel(name: string, life: number): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = fxFolder()
	Debris:AddItem(m, if VFX.photo() then VFX.PHOTO_HOLD else life)
	return m
end

-- an anchored clear holder in `model` (its emitters' parent) at cframe
local function holderAt(model: Instance, name: string, cframe: CFrame, size: Vector3?): Part
	local h = Instance.new("Part")
	h.Name = name
	h.Anchored = true
	h.CanCollide, h.CanQuery, h.CanTouch = false, false, false
	h.Transparency = 1
	h.Size = size or Vector3.new(0.2, 0.2, 0.2)
	h.CFrame = cframe
	h.Parent = model
	return h
end

local SCAR_BUILT = 0.1 -- the scar mesh's built width (RiftFX's hook bite)

-- a copy of the library's mesh `name` at k times its built size, `tone` Neon (SmoothPlastic when `solid`), hidden until
-- its first frame; nil when the library lacks it
local function own(lib: Instance, name: string, tone: Color3, k: Vector3, solid: boolean?): MeshPart?
	local t = lib:FindFirstChild(name) :: MeshPart?
	if not t then
		return nil
	end
	local p = t:Clone()
	p.Material = if solid then Enum.Material.SmoothPlastic else Enum.Material.Neon
	p.Color = tone
	p.TextureID = ""
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = t.Size * k
	return p
end

-- where a mesh made by `own` sits for its origin at `at` (its bounds centre from its origin, scaled by k)
local function seated(at: CFrame, name: string, k: Vector3): CFrame
	return at * CFrame.new(VFX.CENTRES[name] * k)
end

-- runs pose(t) every Heartbeat until it says done (photo mode: held at `still`), then cleans up after `life`
local function animate(model: Model, pose: (number) -> boolean, still: number, life: number)
	local born = os.clock()
	pose(0)
	local conn
	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - born
		if VFX.photo() then
			t = math.min(t, still)
		end
		if not model.Parent or pose(t) then
			conn:Disconnect()
			if not VFX.photo() and model.Parent then
				model:Destroy()
			end
		end
	end)
	model.Destroying:Once(function()
		conn:Disconnect()
	end)
	Debris:AddItem(model, if VFX.photo() then VFX.PHOTO_HOLD else life)
end

-- looping emitters on an attachment the caller moves: a slide's grit and sparks, a wall run's sparks
local LOOPS = {}

LOOPS.SlideTrail = function(att: Attachment): { ParticleEmitter? }
	return {
		emitter(att, "land_dust", {
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			Color = ColorSequence.new(Color3.fromRGB(226, 218, 204)),
			LightInfluence = 1,
			Size = ns(0, 0.8, 1, 2.4),
			Transparency = ns(0, 0.3, 0.6, 0.55, 1, 1),
			Lifetime = NumberRange.new(0.4, 0.6),
			Speed = NumberRange.new(2, 4),
			SpreadAngle = Vector2.new(30, 30),
			EmissionDirection = Enum.NormalId.Top,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-40, 40),
			Rate = 30,
		}),
		emitter(att, "needle", {
			EmissionDirection = Enum.NormalId.Back,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = ns(0, -0.6, 1, -0.6),
			Color = ColorSequence.new(WHITE, ICE),
			LightEmission = 1,
			Size = ns(0, 0.6, 1, 0.15),
			Transparency = ns(0, 0, 0.7, 0.3, 1, 1),
			Lifetime = NumberRange.new(0.12, 0.2),
			Speed = NumberRange.new(18, 30),
			SpreadAngle = Vector2.new(20, 35),
			Acceleration = Vector3.new(0, 30, 0),
			Rate = 40,
		}),
	}
end

LOOPS.WallSparks = function(att: Attachment): { ParticleEmitter? }
	return {
		emitter(att, "needle", {
			EmissionDirection = Enum.NormalId.Back,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Squash = ns(0, -0.6, 1, -0.6),
			Color = ColorSequence.new(WHITE, ICE),
			LightEmission = 1,
			Size = ns(0, 0.7, 1, 0.15),
			Transparency = ns(0, 0, 0.7, 0.3, 1, 1),
			Lifetime = NumberRange.new(0.12, 0.22),
			Speed = NumberRange.new(20, 34),
			SpreadAngle = Vector2.new(25, 15),
			Acceleration = Vector3.new(0, -40, 0),
			Rate = 50,
		}),
		emitter(att, "flash", {
			Color = ColorSequence.new(WHITE, ICE),
			LightEmission = 1,
			Size = ns(0, 0.5, 1, 0.9),
			Transparency = ns(0, 0.2, 1, 1),
			Lifetime = NumberRange.new(0.05, 0.08),
			Speed = NumberRange.new(0),
			Rate = 12,
		}),
	}
end

VFX.kit = { EFFECTS = EFFECTS, WHITE = WHITE, RADIAL = RADIAL, X_UP = X_UP, SCAR_BUILT = SCAR_BUILT, library = library,
	fxFolder = fxFolder, own = own, seated = seated, animate = animate, ns = ns, emitter = emitter, emit = emit,
	scaled = scaled, with = with, burst = burst, burstTint = burstTint, burstModel = burstModel, holderAt = holderAt,
	ring = ring, chips = chips, layers = layers }
function VFX.register(name: string, fn: (CFrame?, { [string]: any }) -> Instance?)
	EFFECTS[name] = fn
end

function VFX.play(name: string, cframe: CFrame?, opts: { [string]: any }?): Instance?
	if not library() then
		return nil
	end
	return EFFECTS[name](cframe, opts or {})
end

function VFX.loop(name: string, attachment: Attachment): { stop: () -> () }
	local emitters = {}
	if library() then
		for _, e in LOOPS[name](attachment) do
			if e then
				e.Enabled = true
				table.insert(emitters, e)
			end
		end
	end
	return {
		stop = function()
			for _, e in emitters do
				e.Enabled = false
				Debris:AddItem(e, e.Lifetime.Max + 0.05) -- the last particles live out their lives
			end
			table.clear(emitters)
		end,
	}
end

return VFX
