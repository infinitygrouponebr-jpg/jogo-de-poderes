--[[
Mover: how a Rift move drives the body. One per character, on the HumanoidRootPart: a LinearVelocity (World,
MaxForce 1e6) and an AlignOrientation (OneAttachment, Responsiveness 200), both off until a move turns them on.

	local m = Mover.new(root)
	m:drive(v)        -- the body moves at v (all three axes; gravity and the ground don't act)
	m:drivePlane(v)   -- level only (v's X and Z): gravity and the ground still act on Y
	m:driveVertical(vy) -- the vertical only (step 9's hover): the Humanoid still steers level
	m:face(dir)       -- hold a level facing along dir; the Humanoid stops turning the body (AutoRotate off), and the
	                  -- root's "RiftFacing" attribute tells the kit's shift lock to leave the body alone
	m:release()       -- both off, AutoRotate back on, RiftFacing cleared
	m:destroy()
]]
local Mover = {}
Mover.__index = Mover

function Mover.new(root: BasePart)
	local self = setmetatable({}, Mover)
	self.root = root
	self.humanoid = (root.Parent :: Instance):FindFirstChildOfClass("Humanoid")
	local att = Instance.new("Attachment")
	att.Name = "MovementMover"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "MovementMover"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.ForceLimitMode = Enum.ForceLimitMode.Magnitude
	lv.MaxForce = 1e6
	lv.Enabled = false
	lv.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Name = "MovementFacing"
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.Responsiveness = 200
	ao.MaxTorque = 1e7
	ao.Enabled = false
	ao.Parent = root
	self.attachment, self.velocity, self.align = att, lv, ao
	return self
end

function Mover:drive(v: Vector3)
	local lv = self.velocity
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.VectorVelocity = v
	lv.Enabled = true
end

function Mover:drivePlane(v: Vector3)
	local lv = self.velocity
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	lv.PrimaryTangentAxis = Vector3.xAxis
	lv.SecondaryTangentAxis = Vector3.zAxis
	lv.PlaneVelocity = Vector2.new(v.X, v.Z)
	lv.Enabled = true
end

function Mover:driveVertical(vy: number)
	local lv = self.velocity
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	lv.LineDirection = Vector3.yAxis
	lv.LineVelocity = vy
	lv.Enabled = true
end

function Mover:face(dir: Vector3)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 1e-3 then
		return
	end
	self.align.CFrame = CFrame.lookAt(Vector3.zero, flat.Unit)
	self.align.Enabled = true
	self.root:SetAttribute("RiftFacing", true)
	if self.humanoid then
		self.humanoid.AutoRotate = false
	end
end

function Mover:release()
	self.velocity.Enabled = false
	self.align.Enabled = false
	self.root:SetAttribute("RiftFacing", nil)
	if self.humanoid and self.humanoid.Parent then
		self.humanoid.AutoRotate = true
	end
end

function Mover:destroy()
	self:release()
	self.velocity:Destroy()
	self.align:Destroy()
	self.attachment:Destroy()
end

return Mover
