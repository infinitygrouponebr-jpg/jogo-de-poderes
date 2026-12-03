--[[
State: the one movement/combat state machine for a character (spec section 4). It mirrors the current state into
the HumanoidRootPart attribute "RiftState", which the kit's scripts read.

	local s = State.new(character)
	s:enter("Dodging") -> boolean        -- refused while Stunned (only "Idle" ends a stun)
	s:setLocomotion("Walking")           -- applies only while in a locomotion state
	s.Changed:Connect(function(new, old) end)
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage:WaitForChild("LXSTRZG_Movement"):WaitForChild("Signal"))

local LOCOMOTION = { Idle = true, Walking = true, Running = true, Sprinting = true, Airborne = true }
local KNOWN = {
	Idle = true,
	Walking = true,
	Running = true,
	Sprinting = true,
	Airborne = true,
	WallRunning = true,
	Sliding = true,
	Hovering = true,
	Slamming = true,
	Dodging = true,
	Stunned = true,
	Mantling = true, -- step 9: a mantle or a vault
	Hooking = true, -- Rift Lines: the cable out
	Zipping = true,
	Mounted = true, -- the grapple held on a GrappleMount part
}

local State = {}
State.__index = State

function State.new(character: Model)
	local self = setmetatable({}, State)
	self.root = character:WaitForChild("HumanoidRootPart")
	self.current = "Idle"
	self.Changed = Signal.new()
	self.root:SetAttribute("RiftState", self.current)
	return self
end

function State:_set(name: string)
	if name == self.current then
		return
	end
	local old = self.current
	self.current = name
	self.root:SetAttribute("RiftState", name)
	self.Changed:Fire(name, old)
end

function State:enter(name: string): boolean
	assert(KNOWN[name], "State: unknown state " .. tostring(name))
	if self.current == "Stunned" and name ~= "Idle" then
		return false
	end
	self:_set(name)
	return true
end

function State:setLocomotion(name: string)
	assert(LOCOMOTION[name], "State: not a locomotion state " .. tostring(name))
	if LOCOMOTION[self.current] then
		self:_set(name)
	end
end

function State:isLocomotion(): boolean
	return LOCOMOTION[self.current] == true
end

function State:destroy()
	self.Changed:DisconnectAll()
end

return State
