--[[
VFXLine: the grapple's small puffs, registered on VFX (VFX.play plays them).

	VFX.play("ArrowRelease", frame, { colors, size? }) -- the cable's puff where it leaves the pack (frame looking along it)
	VFX.play("ArrowHit", frame, { colors, size?, world? }) -- a crisp burst where a hook or a wall kick lands
]]
local VFX = require(script.Parent:WaitForChild("VFX"))
local K = VFX.kit
local EFFECTS, WHITE, RADIAL, X_UP = K.EFFECTS, K.WHITE, K.RADIAL, K.X_UP
local library, fxFolder, ns, emitter, emit, scaled, with = K.library, K.fxFolder, K.ns, K.emitter, K.emit, K.scaled,
	K.with
local burstTint, burstModel, holderAt, ring, chips, layers = K.burstTint, K.burstModel, K.holderAt, K.ring, K.chips,
	K.layers


EFFECTS.ArrowRelease = function(frame: CFrame, opts: { [string]: any }): Model
	local colors, k = opts.colors, opts.size or 1
	local model = burstModel("ArrowRelease", 1)
	local holder = holderAt(model, "Release", frame)
	local tint = burstTint(colors)
	local ahead = emitter(holder, "needle", {
		EmissionDirection = Enum.NormalId.Front,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = ns(0, -0.6, 1, -0.6),
		Color = tint,
		LightEmission = 1,
		Brightness = 1.8,
		Size = scaled(ns(0, 1.6, 1, 0.3), k),
		Transparency = ns(0, 0, 0.7, 0.3, 1, 1),
		Lifetime = NumberRange.new(0.1, 0.2),
		Speed = NumberRange.new(40 * k, 75 * k),
		SpreadAngle = Vector2.new(14, 14),
		Drag = 3,
	})
	local slivers = emitter(holder, "sliver", {
		EmissionDirection = Enum.NormalId.Front,
		Color = ColorSequence.new(colors.edge, colors.body),
		LightEmission = 1,
		Brightness = 1.5,
		Size = scaled(ns(0, 0.4, 1, 0), k),
		Transparency = ns(0, 0, 0.7, 0.2, 1, 1),
		Lifetime = NumberRange.new(0.2, 0.35),
		Speed = NumberRange.new(10, 22),
		SpreadAngle = Vector2.new(50, 50),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-500, 500),
		Drag = 3,
	})
	if ahead then
		emit(ahead, math.round((opts.lance and 30 or 12) * k))
	end
	if slivers then
		emit(slivers, math.round(8 * k))
	end
	local band = VFX.asset("shock_band")
	local square = frame * CFrame.Angles(math.pi / 2, 0, 0) -- the ring's plane square to the shot
	ring(model, square, band, 0.4 * k, 3.2 * k, 0.16, 0.04, nil, colors.edge)
	if opts.lance then
		for i = 1, 3 do -- the cone: each ring further ahead and wider
			ring(model, square * CFrame.new(0, -1.6 * i * k, 0), band, 0.6 * k, (3 + 1.6 * i) * k, 0.18, 0.05, 0.03 * i,
				if i == 2 then colors.body else colors.edge)
		end
		local star = emitter(holder, "hit_star", {
			Color = ColorSequence.new(colors.edge:Lerp(WHITE, 0.6), colors.edge),
			LightEmission = 1,
			Brightness = 2,
			Size = ns(0, 1, 0.35, 3.2, 1, 0.4),
			Transparency = ns(0, 0, 0.7, 0.1, 1, 1),
			Lifetime = NumberRange.new(0.18),
			Speed = NumberRange.new(0),
			Rotation = NumberRange.new(0, 360),
			ZOffset = 2,
		})
		if star then
			emit(star, 1)
		end
	end
	return model
end

-- an arrow's hit (frame: at the point, looking along the arrow, or out of a wall for opts.world): a wind burst (the
-- particle layers in the bow's colours: a star, needles, sparks, slivers, a ring), dust and chips off the world;
-- bigger by opts.size, the Gale Lance's bigger still. opts { colors, size, world, lance }
EFFECTS.ArrowHit = function(frame: CFrame, opts: { [string]: any }): Model
	local k = (opts.size or 1) * (if opts.lance then 1.6 else 1)
	local model = burstModel("ArrowHit", 1.4)
	local look = frame.LookVector
	local side = look:Cross(if math.abs(look.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis).Unit
	local on = CFrame.fromMatrix(frame.Position, side, -look) -- its Y back along the arrow (the layers' "up")
	layers(model, on, opts.colors, nil, { star = 2.2 * k, needles = math.round(9 * k), sparks = math.round(8 * k),
		slivers = math.round(6 * k), dust = if opts.world then math.round(5 * k) else nil,
		chips = if opts.world then math.round(4 * k) else nil, ring = { 0.8, 5 * k, 0.18 }, scale = 0.55 * k })
	return model
end


return {}
