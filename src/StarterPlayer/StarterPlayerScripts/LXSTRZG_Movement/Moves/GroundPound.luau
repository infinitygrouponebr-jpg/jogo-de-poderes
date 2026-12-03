--[[
GroundPound: C in the air (spec section 5): a beat of hang, then a straight dive into the ground.

	local g = GroundPound.new(ctx)
	g:try() -> boolean   g:step(dt)   g:stop()

In a jump or fall, with no other move running and at least groundPound.minHeight of air under the feet. State
Slamming; the root attribute RiftSlam is set from the start until 0.2 s after the landing (Landing calls it a slam:
the hero landing, the slam's dip, shake, sound and VFX; the kit's FallSystem steps aside, so no fall damage).
- Hang: still for groundPound.hang, posed in Rift/DashForward's dive frame (its most pitched Torso keyframe, held), the
  pods swinging up to fire.
- Dive: straight down at groundPound.speed, the Torso pitched 40 deg nose-down (RootJoint.C0), until the feet reach
  the ground (WorldRay: something the body would land on, not a leaf card) or groundPound.maxTime has passed since the press (then it lets go, Airborne).
- Landing: the speed is 0, the C0 and the base animation are restored, State back to locomotion.
]]
local VFX = require(script.Parent.Parent:WaitForChild("VFX"))
local Sfx = require(script.Parent.Parent:WaitForChild("Sfx"))
local WorldRay = require(script.Parent.Parent:WaitForChild("WorldRay"))

local PITCH = math.rad(40)
local SLAM_HOLD = 0.2 -- RiftSlam stays this long after the landing
local GROUND_GAP = 0.25

local GroundPound = {}
GroundPound.__index = GroundPound

function GroundPound.new(ctx)
	return setmetatable({ ctx = ctx, active = false, token = 0 }, GroundPound)
end

local function inAir(humanoid: Humanoid): boolean
	local s = humanoid:GetState()
	return s == Enum.HumanoidStateType.Freefall or s == Enum.HumanoidStateType.Jumping
end

-- the time of the clip's keyframe whose Torso pose pitches furthest from upright (the dive)
local function diveTime(): number
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local kfs = ReplicatedStorage:FindFirstChild("LXSTRZG_MovementAnims")
	kfs = kfs and kfs:FindFirstChild("Parkour")
	kfs = kfs and kfs:FindFirstChild("[#2] Dash Front")
	local best, at = -1, 0
	for _, kf in (if kfs then kfs:GetKeyframes() else {}) do
		local torso = kf:FindFirstChild("Torso", true)
		if torso and torso:IsA("Pose") then
			local tilt = 1 - math.abs(torso.CFrame.UpVector.Y)
			if tilt > best then
				best, at = tilt, kf.Time
			end
		end
	end
	return at
end

function GroundPound:try(): boolean
	local ctx = self.ctx
	local cfg = ctx.config.groundPound
	local root = ctx.root
	if ctx.moveSet.active or not inAir(ctx.humanoid) then
		return false
	end
	if WorldRay.cast(ctx.character, root.Position, Vector3.new(0, -(3 + cfg.minHeight), 0)) then
		return false -- too low
	end
	if not ctx.moveSet:begin("GroundPound") then
		return false
	end
	self.token += 1
	self.active, self.phase, self.elapsed, self.total = true, "hang", 0, 0
	ctx.state:enter("Slamming")
	ctx.motor:hold(true)
	ctx.motor.speed = 0
	root:SetAttribute("RiftSlam", true)
	ctx.stamina:announce("Slam") -- o servidor decide o dano de queda: o pouso da pancada é isento (FallDamageService)
	root:SetAttribute("SuppressBaseAnim", true)
	root:SetAttribute("SuppressLean", true)
	ctx.mover:drive(Vector3.zero)
	ctx.mover:face(root.CFrame.LookVector)
	self.diveAt = self.diveAt or diveTime()
	local track = ctx.anim:play("Rift/DashForward", 0.05)
	track.TimePosition = self.diveAt
	track:AdjustSpeed(0)
	self.track = track
	local joint = root:FindFirstChild("RootJoint") :: Motor6D?
	self.joint, self.c0 = joint, joint and joint.C0
	ctx.pack:aim(Vector3.new(0, -1, 0), cfg.hang + cfg.maxTime)
	return true
end

function GroundPound:step(dt: number)
	if not self.active then
		return
	end
	local ctx = self.ctx
	local cfg = ctx.config.groundPound
	local root = ctx.root
	self.elapsed += dt
	self.total += dt
	if self.phase == "hang" then
		if self.elapsed >= cfg.hang then
			self.phase, self.elapsed = "dive", 0
			ctx.mover:drive(Vector3.new(0, -cfg.speed, 0))
			if self.joint and self.c0 then
				self.joint.C0 = CFrame.Angles(-PITCH, 0, 0) * self.c0
			end
			VFX.play("Boost", nil, { nozzles = ctx.pack.nozzles })
			ctx.feel:punch(ctx.config.fov.punchBoost)
			Sfx.play(ctx.config.sounds.boost, 0.6, { cut = 0.5 })
		end
		return
	end
	-- the dive: down until the feet reach something, or the cap
	local reach = 3 + GROUND_GAP + cfg.speed * dt
	local ground = WorldRay.cast(ctx.character, root.Position, Vector3.new(0, -reach, 0))
	if ground or ctx.humanoid.FloorMaterial ~= Enum.Material.Air then
		self:_finish(true)
	elseif self.total >= cfg.maxTime then
		self:_finish(false)
	end
end

function GroundPound:_finish(landed: boolean)
	local ctx = self.ctx
	local root = ctx.root
	self.active = false
	ctx.mover:release()
	if landed and root.Parent then
		-- arrive at full speed: the landing measures the dive
		root.AssemblyLinearVelocity = Vector3.new(0, -ctx.config.groundPound.speed, 0)
	end
	if self.joint and self.c0 and self.joint.Parent then
		self.joint.C0 = self.c0
	end
	if self.track then
		self.track:AdjustSpeed(1)
		ctx.anim:stop("Rift/DashForward", 0.1)
	end
	ctx.pack:rest()
	ctx.motor.speed = 0
	ctx.motor:hold(false)
	if root.Parent then
		root:SetAttribute("SuppressBaseAnim", nil)
		root:SetAttribute("SuppressLean", nil)
	end
	local token = self.token
	if landed then
		task.delay(SLAM_HOLD, function()
			if self.token == token and root.Parent then
				root:SetAttribute("RiftSlam", nil)
			end
		end)
		ctx.state:enter(ctx.motor:locomotionState())
	else
		root:SetAttribute("RiftSlam", nil)
		ctx.state:enter("Airborne")
	end
	ctx.moveSet:finish("GroundPound")
end

function GroundPound:stop()
	if self.active then
		self:_finish(false)
	end
end

function GroundPound:destroy()
	self:stop()
	self.token += 1
end

return GroundPound
