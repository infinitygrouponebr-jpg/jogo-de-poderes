--[[
Feel: the camera and sound side of movement (spec section 8). One per character, and the only writer of
Camera.FieldOfView.

	local f = Feel.new(character, config, landing)
	f:punch(6)          -- an FOV kick on top, decaying to 0 over config.fov.punchDecay
	f:dip(0.6, 0.25)    -- the camera drops and comes back up
	f.dipOffset         -- the current dip, in studs
	f:setTilt(7)        -- roll the view (degrees; + tips the camera's up toward its right), eased over
	                    -- config.wallRun.tiltTime; 0 levels it again
	f:impact(shake, fov) -- a landed hit's kick: shake = { magnitude, roughness, fadeOut } through the kit's
	                    -- CameraShaker, and an FOV punch of `fov`
	f:slowMo(seconds)   -- step 5, a perfect dodge's slow-mo (below); again extends it, 0 ends it now
	f.slowLeft          -- seconds of slow-mo left (0 when none)

Every frame, in a render step after the camera's:
- FOV = fov.base + (fov.max - fov.base) * clamp((speed - run) / (cap - run), 0, 1) + the root's FovOffset (the kit's
  crouch and crawl offsets), smoothed with a fov.smoothing time constant; the punch goes on top, unsmoothed;
- the dip moves the camera down, then the tilt rolls it;
- wind: one looped Sound whose volume (0 to wind.volume) and pitch (wind.pitchLow to pitchHigh) follow speed from
  wind.from to wind.full.
Slow-mo (on this client only: the world doesn't slow, the moment reads as slowed): a ColorCorrectionEffect
"MovementSlowMo" in Lighting (TintColor (205, 220, 255), Saturation -0.3, Contrast 0.05), an FOV squeeze of -6 and
the wind's pitch at 0.6x, all in over 0.08 s and out over its last 0.25 s; then the effect is gone. It runs on the
clock and Heartbeat (the render step only draws the FOV), so it ends even while the view isn't drawing; destroy ends
it too.
A heavy landing (Landing.Heavy) dips by heavyDip, shakes through the kit's CameraShaker (heavyShake), on top of
FallSystem's own landing shake, and plays VFX "HeavyLanding" on the ground under the feet. A slam (a ground pound)
dips and shakes harder (groundPound.dip / .shake), plays VFX "GroundPound" and the slam sound. Speed is the body's
horizontal speed.
]]
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CameraShaker = require(ReplicatedStorage:WaitForChild("CameraShaker"))
local VFX = require(script.Parent:WaitForChild("VFX"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local WorldRay = require(script.Parent:WaitForChild("WorldRay"))

local RENDER_NAME = "MovementFeel"
local SLOW = { tint = Color3.fromRGB(205, 220, 255), saturation = -0.3, contrast = 0.05, fadeIn = 0.08, fadeOut = 0.25,
	squeeze = -6, wind = 0.6 }
local WHITE = Color3.new(1, 1, 1)

local Feel = {}
Feel.__index = Feel

local function ramp(x: number, from: number, to: number): number
	return math.clamp((x - from) / (to - from), 0, 1)
end

-- the ground under the root: a CFrame there with Y along the normal, and the ground's colour
local function groundUnder(root: BasePart): (CFrame?, Color3?)
	local hit = WorldRay.cast(root.Parent :: Model, root.Position, Vector3.new(0, -8, 0))
	if not hit then
		return nil, nil
	end
	local up = hit.Normal
	local side = up:Cross(if math.abs(up.Z) < 0.9 then Vector3.zAxis else Vector3.xAxis).Unit
	local colour = if hit.Instance:IsA("Terrain") then (hit.Instance :: Terrain):GetMaterialColor(hit.Material)
		else (hit.Instance :: BasePart).Color
	return CFrame.fromMatrix(hit.Position, side, up), colour
end

function Feel.new(character: Model, config, landing)
	local self = setmetatable({}, Feel)
	self.config = config
	self.root = character:WaitForChild("HumanoidRootPart") :: BasePart
	self.camera = workspace.CurrentCamera
	self.fov = self.camera.FieldOfView
	self.punchValue, self.punchRate = 0, 0
	self.dipOffset, self.dipStuds, self.dipTime, self.dipAge = 0, 0, 1, math.huge
	self.tilt, self.tiltTarget = 0, 0
	self.slowLeft, self.slowK = 0, 0

	local wind = Instance.new("Sound")
	wind.Name = "MovementWind"
	wind.SoundId = config.wind.sound
	wind.Looped = true
	wind.Volume = 0
	wind.Parent = SoundService
	wind:Play()
	self.wind = wind

	self.shaker = CameraShaker.new(Enum.RenderPriority.Camera.Value + 2, function(shake)
		self.camera.CFrame *= shake
	end)
	self.shaker._renderName = "MovementCameraShaker" -- every CameraShaker binds as "CameraShaker" by default
	self.shaker:Start()

	self.heavy = landing.Heavy:Connect(function(_, _, _, kind)
		local slam = kind == "slam"
		local d = if slam then config.groundPound.dip else config.heavyDip
		local s = if slam then config.groundPound.shake else config.heavyShake
		self:dip(d.studs, d.time)
		self.shaker:ShakeOnce(s.magnitude, s.roughness, 0, s.fadeOut)
		local at, colour = groundUnder(self.root)
		if at then
			VFX.play(if slam then "GroundPound" else "HeavyLanding", at, { ground = colour })
		end
		if slam then
			Sfx.play(config.sounds.slam, 0.8)
		end
	end)

	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		self:_step(dt)
	end)
	return self
end

function Feel:punch(amount: number)
	self.punchValue = math.max(self.punchValue, amount)
	self.punchRate = self.punchValue / self.config.fov.punchDecay
end

function Feel:impact(shake: { number }, fov: number)
	self.shaker:ShakeOnce(shake[1], shake[2], 0, shake[3])
	self:punch(fov)
end

function Feel:slowMo(seconds: number)
	local now = os.clock()
	if seconds <= 0 then
		self:_endSlow()
		return
	end
	if self.slowUntil then
		self.slowUntil = math.max(self.slowUntil, now + seconds)
		return
	end
	self.slowFrom, self.slowUntil = now, now + seconds
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "MovementSlowMo"
	cc.TintColor = WHITE
	cc.Parent = Lighting
	self.slowCC = cc
	self.slowStep = RunService.Heartbeat:Connect(function()
		self:_slowStep()
	end)
	self:_slowStep()
end

-- the slow-mo's weight now (0 -> 1 over its fade-in, 1 -> 0 over its last fadeOut), or its end
function Feel:_slowStep()
	local now = os.clock()
	if not self.slowUntil or now >= self.slowUntil then
		self:_endSlow()
		return
	end
	local k = math.clamp(math.min((now - self.slowFrom) / SLOW.fadeIn, (self.slowUntil - now) / SLOW.fadeOut), 0, 1)
	self.slowK, self.slowLeft = k, self.slowUntil - now
	local cc = self.slowCC
	cc.TintColor = WHITE:Lerp(SLOW.tint, k)
	cc.Saturation = SLOW.saturation * k
	cc.Contrast = SLOW.contrast * k
end

function Feel:_endSlow()
	if self.slowStep then
		self.slowStep:Disconnect()
		self.slowStep = nil
	end
	if self.slowCC then
		self.slowCC:Destroy()
		self.slowCC = nil
	end
	self.slowUntil, self.slowK, self.slowLeft = nil, 0, 0
end

function Feel:dip(studs: number, seconds: number)
	self.dipStuds, self.dipTime, self.dipAge = studs, seconds, 0
end

function Feel:setTilt(degrees: number)
	self.tiltTarget = degrees
end

function Feel:_step(dt: number)
	local cfg = self.config
	local v = self.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude

	local f = cfg.fov
	local target = f.base + (f.max - f.base) * ramp(speed, cfg.run, cfg.cap) + (self.root:GetAttribute("FovOffset") or 0)
	self.fov += (target - self.fov) * (1 - math.exp(-dt / f.smoothing))
	self.punchValue = math.max(0, self.punchValue - self.punchRate * dt)
	self.camera.FieldOfView = self.fov + self.punchValue + SLOW.squeeze * self.slowK

	-- the dip: down in its first fifth, then eased back up
	self.dipAge += dt
	local u = self.dipAge / self.dipTime
	self.dipOffset = if u >= 1 then 0 elseif u < 0.2 then self.dipStuds * u / 0.2 else self.dipStuds * (1 - (u - 0.2) / 0.8) ^ 2
	if self.dipOffset > 0 then
		self.camera.CFrame += Vector3.new(0, -self.dipOffset, 0)
	end

	self.tilt += (self.tiltTarget - self.tilt) * (1 - math.exp(-dt / cfg.wallRun.tiltTime))
	if self.tiltTarget == 0 and math.abs(self.tilt) < 0.01 then
		self.tilt = 0
	end
	if self.tilt ~= 0 then
		self.camera.CFrame *= CFrame.Angles(0, 0, -math.rad(self.tilt))
	end

	local w = cfg.wind
	local k = ramp(speed, w.from, w.full)
	self.wind.Volume = w.volume * k
	self.wind.PlaybackSpeed = (w.pitchLow + (w.pitchHigh - w.pitchLow) * k) * (1 - (1 - SLOW.wind) * self.slowK)
end

function Feel:destroy()
	RunService:UnbindFromRenderStep(RENDER_NAME)
	self:_endSlow()
	self.heavy:Disconnect()
	self.shaker:Stop()
	self.wind:Destroy()
end

return Feel
