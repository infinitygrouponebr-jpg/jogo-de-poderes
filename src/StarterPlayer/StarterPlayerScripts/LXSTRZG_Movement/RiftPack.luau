--[[
RiftPack (client): the owning player's side of the jump kit the server straps on (src/Server/RiftPackRig.luau).

	local p = RiftPack.new(character, config, motor)
	p.charges                        -- 0..config.riftPack.charges; the player attribute "RiftCharges" mirrors it
	p:spend() -> boolean             -- a double jump or an air dash takes one
	p:refill()                       -- touching ground (checked every Heartbeat) or a wall refills them
	p.Refilled                       -- fires on every refill call, full or not (step 9: the hover refills with it)
	p.nozzles                        -- { NozzleL, NozzleR } once the server's model has arrived (else empty)
	p:aim(push: Vector3, hold: number?) -- swing the pods so the nozzles fire against `push`, hold, then swing back
	p:rest()                         -- end the hold now
	p:podPoints() -> { Vector3 }     -- the pods' centres now, PodL then PodR (empty with no model): Rift Lines' lines
	                                 -- leave from them, as the ODM gear's from its hip launchers (14 Oct night)
	p:destroy()

Vents: each module's light slit is a charge (Neon = the first, Neon2 = the second). A vent is lit (Neon, its built
colour) while charges >= its number and dark (SmoothPlastic) when spent; one that relights flashes white back to its
colour over 0.2 s.

Aim (Flynn, 13 Oct: the thrusters "position to where like the player gets pushed"): each pod turns on its Motor6D
(Motor6D.Transform, written every frame) until its nozzle's exhaust points against the push. The swing is capped at
MAX_SWING from rest, and the exhaust never points more than FORWARD_LIMIT toward the front, so a pod never fires into
the body or the arms. It snaps in fast and eases back once the hold ends. Like the boost VFX, the vents and the aim
show on this player's screen only for now.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Signal = require(ReplicatedStorage:WaitForChild("LXSTRZG_Movement"):WaitForChild("Signal"))

local DARK = Color3.fromRGB(38, 52, 70)
local RELIGHT = 0.2
local MAX_SWING = math.rad(110)
local FORWARD_LIMIT = 0.25 -- the most an exhaust may point toward the front (Handle -Z), as a unit-vector component
local AIM_IN, AIM_OUT = 0.04, 0.12 -- time constants: snapping to an aim, easing back to rest
local PODS = { "PodL", "PodR" }

local RiftPack = {}
RiftPack.__index = RiftPack

function RiftPack.new(character: Model, config, motor)
	local self = setmetatable({}, RiftPack)
	self.max = config.riftPack.charges
	self.charges = self.max
	self.motor = motor
	self.player = Players:GetPlayerFromCharacter(character) or Players.LocalPlayer
	self.nozzles = {} :: { Attachment }
	self.Refilled = Signal.new()
	self.vents = {} :: { { part: BasePart, colour: Color3 } }
	self.pods = {} :: { [string]: { joint: Motor6D, rest: Vector3, current: CFrame, target: CFrame } }
	self.holdUntil = 0
	self.player:SetAttribute("RiftCharges", self.charges)

	local model = character:FindFirstChild("RiftPack")
	if model then
		self:_bind(model :: Model)
	else
		self.waiting = character.ChildAdded:Connect(function(child)
			if child.Name == "RiftPack" and child:IsA("Model") then
				self.waiting:Disconnect()
				self.waiting = nil
				child:WaitForChild("Handle", 5)
				self:_bind(child)
			end
		end)
	end

	self.connection = RunService.PreSimulation:Connect(function(dt)
		if self.motor.grounded and self.charges < self.max then
			self:refill()
		end
		self:_stepAim(dt)
	end)
	return self
end

function RiftPack:_bind(model: Model)
	self.model = model
	for _, side in { "L", "R" } do
		local att = model:FindFirstChild("Nozzle" .. side, true)
		if att then
			table.insert(self.nozzles, att :: Attachment)
		end
	end
	for _, name in { "Neon", "Neon2" } do
		local part = model:WaitForChild(name, 5) :: BasePart?
		if part then
			table.insert(self.vents, { part = part, colour = part.Color })
		end
	end
	local handle = model:FindFirstChild("Handle")
	for _, name in PODS do
		local joint = handle and handle:FindFirstChild(name)
		local rest = model:GetAttribute("Exhaust_" .. name)
		if joint and joint:IsA("Motor6D") and typeof(rest) == "Vector3" then
			self.pods[name] = { joint = joint, rest = rest.Unit, current = CFrame.identity, target = CFrame.identity }
		end
	end
	self:_paint(false)
end

function RiftPack:podPoints(): { Vector3 }
	local out = {}
	for _, name in PODS do
		local pod = self.pods[name]
		local part = pod and pod.joint.Part1
		if part and part.Parent then
			table.insert(out, part.Position)
		end
	end
	return out
end

-- light the vents for the current charges; `flash` relights newly lit ones from white
function RiftPack:_paint(flash: boolean)
	for i, vent in self.vents do
		local on = self.charges >= i
		local was = vent.part.Material == Enum.Material.Neon
		if on then
			vent.part.Material = Enum.Material.Neon
			if flash and not was then
				vent.part.Color = Color3.new(1, 1, 1)
				TweenService:Create(vent.part, TweenInfo.new(RELIGHT, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Color = vent.colour,
				}):Play()
			elseif not flash then
				vent.part.Color = vent.colour
			end
		else
			vent.part.Material = Enum.Material.SmoothPlastic
			vent.part.Color = DARK
		end
	end
end

function RiftPack:spend(): boolean
	if self.charges <= 0 then
		return false
	end
	self.charges -= 1
	self.player:SetAttribute("RiftCharges", self.charges)
	self:_paint(false)
	return true
end

-- set the charges outright (Play specs; a refill still happens on the ground)
function RiftPack:setCharges(n: number)
	self.charges = math.clamp(n, 0, self.max)
	self.player:SetAttribute("RiftCharges", self.charges)
	self:_paint(false)
end

function RiftPack:refill()
	self.Refilled:Fire()
	if self.charges >= self.max then
		return
	end
	self.charges = self.max
	self.player:SetAttribute("RiftCharges", self.charges)
	self:_paint(true)
end

-- the exhaust direction (Handle space) a pod should fire along against `push`, kept out of the body
local function exhaustFor(push: Vector3, rest: Vector3, handle: BasePart): Vector3
	local e = handle.CFrame:VectorToObjectSpace(-push.Unit)
	if e.Z < -FORWARD_LIMIT then
		local flat = Vector2.new(e.X, e.Y)
		if flat.Magnitude < 1e-3 then
			flat = Vector2.new(rest.X, rest.Y)
		end
		flat = flat.Unit * math.sqrt(1 - FORWARD_LIMIT * FORWARD_LIMIT)
		e = Vector3.new(flat.X, flat.Y, -FORWARD_LIMIT)
	end
	return e
end

function RiftPack:aim(push: Vector3, hold: number?)
	local handle = self.model and self.model:FindFirstChild("Handle") :: BasePart?
	if not handle or push.Magnitude < 1e-3 then
		return
	end
	for _, pod in self.pods do
		local e = exhaustFor(push, pod.rest, handle)
		local axis = pod.rest:Cross(e)
		local angle = math.acos(math.clamp(pod.rest:Dot(e), -1, 1))
		if axis.Magnitude < 1e-4 then
			-- already there, or straight opposite: turn about the pod's own out-axis
			axis = if angle < 0.01 then Vector3.xAxis else pod.rest:Cross(Vector3.zAxis)
		end
		pod.target = CFrame.fromAxisAngle(axis.Unit, math.min(angle, MAX_SWING))
	end
	self.holdUntil = os.clock() + (hold or 0.25)
end

-- end any hold now: the pods swing back to rest
function RiftPack:rest()
	self.holdUntil = 0
end

function RiftPack:_stepAim(dt: number)
	local holding = os.clock() < self.holdUntil
	local k = 1 - math.exp(-dt / (if holding then AIM_IN else AIM_OUT))
	for _, pod in self.pods do
		if not holding then
			pod.target = CFrame.identity
		end
		pod.current = pod.current:Lerp(pod.target, k)
		pod.joint.Transform = pod.current
	end
end

function RiftPack:destroy()
	self.Refilled:DisconnectAll()
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
	if self.waiting then
		self.waiting:Disconnect()
		self.waiting = nil
	end
	for _, pod in self.pods do
		if pod.joint.Parent then
			pod.joint.Transform = CFrame.identity
		end
	end
end

return RiftPack
