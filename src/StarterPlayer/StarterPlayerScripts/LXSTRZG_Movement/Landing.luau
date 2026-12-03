--[[
Landing: what a landing adds on top of the kit's FallSystem (spec sections 5-6). On Motor.Landed, a heavy landing
(a fall over config.heavyLanding.fallHeight, or a downward speed over .downSpeed):
- fires Heavy, for Feel and VFX, with its kind: "slam" while the root has RiftSlam (a ground pound), else "fall";
- a ground pound's slam plays Rift/HeroLanding. A fall moving faster than config.landRollMinSpeed
  plays Rift/LandRoll while the speed carries on (FallSystem leaves out its own landing animation at speed).
  Standing, the kit's tier-3 landing plays as it is.

	local l = Landing.new(character, motor, config)
	l.Heavy:Connect(function(fallHeight, downSpeed, horizSpeed, kind) end)
	l.heavyCount, l.lastKind, l.lastClip
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LXSTRZG_Movement")
local Signal = require(Shared:WaitForChild("Signal"))
local AnimIds = require(Shared:WaitForChild("AnimIds"))

local Landing = {}
Landing.__index = Landing

function Landing.new(character: Model, motor, config)
	local self = setmetatable({}, Landing)
	self.Heavy = Signal.new()
	self.heavyCount = 0
	local animator = character:WaitForChild("Humanoid"):WaitForChild("Animator") :: Animator
	self.roll = animator:LoadAnimation(AnimIds.animation("Rift/LandRoll"))
	self.hero = animator:LoadAnimation(AnimIds.animation("Rift/HeroLanding"))
	local root = character:WaitForChild("HumanoidRootPart")
	self.connection = motor.Landed:Connect(function(fallHeight: number, downSpeed: number, horizSpeed: number)
		local heavy = config.heavyLanding
		if fallHeight <= heavy.fallHeight and downSpeed <= heavy.downSpeed then
			return
		end
		self.heavyCount += 1
		local slam = root:GetAttribute("RiftSlam")
		local kind = if slam then "slam" else "fall"
		self.lastKind = kind
		if kind == "slam" then
			self.hero:Play(0.05)
			self.lastClip = "Rift/HeroLanding"
		elseif horizSpeed > config.landRollMinSpeed then
			self.roll:Play(0.05)
			self.lastClip = "Rift/LandRoll"
		else
			self.lastClip = nil
		end
		self.Heavy:Fire(fallHeight, downSpeed, horizSpeed, kind)
	end)
	return self
end

function Landing:destroy()
	self.connection:Disconnect()
	self.Heavy:DisconnectAll()
	self.roll:Stop(0)
	self.roll:Destroy()
	self.hero:Stop(0)
	self.hero:Destroy()
end

return Landing
