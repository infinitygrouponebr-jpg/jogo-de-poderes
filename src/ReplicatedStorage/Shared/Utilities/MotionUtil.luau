-- Aplica uma velocidade constante a um root por um tempo (usado em dash/knockback).
-- Roda no dono da física: cliente para jogadores, servidor para NPCs.
local MotionUtil = {}

function MotionUtil.Apply(root: BasePart, velocity: Vector3, duration: number)
	local old = root:FindFirstChild("MotionLV")
	if old then old:Destroy() end
	local oldAtt = root:FindFirstChild("MotionAtt")
	if oldAtt then oldAtt:Destroy() end

	local att = Instance.new("Attachment")
	att.Name = "MotionAtt"
	att.Parent = root

	local lv = Instance.new("LinearVelocity")
	lv.Name = "MotionLV"
	lv.Attachment0 = att
	lv.MaxForce = 1e7
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = velocity
	lv.Parent = root

	task.delay(duration, function()
		lv:Destroy()
		att:Destroy()
		-- zera o momento horizontal para o deslocamento terminar onde o servidor calculou
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(0, v.Y, 0)
	end)
end

return MotionUtil
