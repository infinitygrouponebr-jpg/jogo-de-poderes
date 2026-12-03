--[[
SpeedLines: needle streaks rushing past the camera at speed (spec section 8; the anime games' needle streaks). A pool
of camera-facing Beams wearing the painted needle texture (tools/vfx_assets.py), laid along the direction of motion
on a cylinder round the camera - 5 to 9 studs out, so the middle of the view stays clear - sliding back past it and
respawning ahead. How many show, how long they are and how bright scale with
k = clamp((speed - speedLines.from) / (full - from), 0, 1); none in first person (the kit's camera hides the head,
LocalTransparencyModifier > 0.6). Speed is the body's horizontal speed.

	local s = SpeedLines.new(character, config)
	s:destroy()
]]
local RunService = game:GetService("RunService")
local VFX = require(script.Parent:WaitForChild("VFX"))

local RENDER_NAME = "MovementSpeedLines"
local POOL = 28
local RADIUS = { 5, 9 }
local AHEAD = { 18, 34 }       -- respawn this far ahead (studs, along the motion)
local LENGTH = { 6, 16 }       -- at k 0 and 1
local RUSH = 1.7               -- they pass at this many times the speed, plus a floor
local OPACITY = { 0.5, 0.95 }  -- at k 0 and 1
local WIDTH = { 0.12, 0.22 }   -- at k 0 and 1 (the needle's soft edge needs a few pixels to read)

local SpeedLines = {}
SpeedLines.__index = SpeedLines

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function SpeedLines.new(character: Model, config)
	local self = setmetatable({}, SpeedLines)
	self.config = config.speedLines
	self.character = character
	self.root = character:WaitForChild("HumanoidRootPart") :: BasePart
	self.head = character:WaitForChild("Head") :: BasePart
	self.folder = Instance.new("Folder")
	self.folder.Name = "MovementSpeedLines"
	self.folder.Parent = workspace.CurrentCamera
	self.lines = {}
	local texture = VFX.asset("needle") or ""
	for i = 1, POOL do
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Name, a1.Name = "MovementSpeedLine", "MovementSpeedLine"
		a0.Parent, a1.Parent = workspace.Terrain, workspace.Terrain
		local beam = Instance.new("Beam")
		beam.Name = "SpeedLine"
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Texture = texture
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.TextureLength = 1
		beam.FaceCamera = true
		beam.Segments = 1
		beam.LightEmission = 0.8
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(Color3.new(1, 1, 1))
		beam.Enabled = false
		beam.Parent = self.folder
		self.lines[i] = { a0 = a0, a1 = a1, beam = beam, d = -1e9, angle = 0, radius = 0, length = 0 }
	end
	RunService:BindToRenderStep(RENDER_NAME, Enum.RenderPriority.Camera.Value + 3, function(dt)
		self:_step(dt)
	end)
	return self
end

function SpeedLines:_respawn(line, k: number)
	line.d = lerp(AHEAD[1], AHEAD[2], math.random())
	line.angle = math.random() * 2 * math.pi
	line.radius = lerp(RADIUS[1], RADIUS[2], math.random())
	line.length = lerp(LENGTH[1], LENGTH[2], k) * lerp(0.7, 1.3, math.random())
end

function SpeedLines:_step(dt: number)
	local v = self.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local k = math.clamp((speed - self.config.from) / (self.config.full - self.config.from), 0, 1)
	local shown = if k > 0 and self.head.LocalTransparencyModifier <= 0.6 then math.floor(POOL * k + 0.5) else 0
	if shown == 0 then
		for _, line in self.lines do
			line.beam.Enabled = false
			line.d = -1e9
		end
		return
	end
	local axis = v.Unit
	local right = axis:Cross(Vector3.yAxis)
	right = if right.Magnitude > 0.01 then right.Unit else Vector3.xAxis
	local up = right:Cross(axis).Unit
	local origin = workspace.CurrentCamera.CFrame.Position
	local rush = speed * RUSH + 20
	local width = lerp(WIDTH[1], WIDTH[2], k)
	for i, line in self.lines do
		if i > shown then
			line.beam.Enabled = false
			line.d = -1e9
			continue
		end
		if line.d < -1e8 then
			-- just switched on: anywhere along the run, so they don't all arrive in one wave
			self:_respawn(line, k)
			line.d = lerp(-line.length, AHEAD[2], math.random())
		end
		line.d -= rush * dt
		if line.d < -line.length - 2 then
			self:_respawn(line, k)
		end
		local p = origin + axis * line.d + (right * math.cos(line.angle) + up * math.sin(line.angle)) * line.radius
		line.a0.WorldPosition = p
		line.a1.WorldPosition = p - axis * line.length
		-- fade in far ahead and out as they pass, so nothing pops
		local fade = math.clamp((AHEAD[2] - line.d) / 6, 0, 1) * math.clamp((line.d + line.length + 2) / 4, 0, 1)
		line.beam.Width0, line.beam.Width1 = width, width
		line.beam.Transparency = NumberSequence.new(1 - lerp(OPACITY[1], OPACITY[2], k) * fade)
		line.beam.Enabled = true
	end
end

function SpeedLines:destroy()
	RunService:UnbindFromRenderStep(RENDER_NAME)
	for _, line in self.lines do
		line.a0:Destroy()
		line.a1:Destroy()
	end
	self.folder:Destroy()
end

return SpeedLines
