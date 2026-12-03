local PowerUtil = require(script.Parent.Parent.PowerUtil)
local Feedback = require(script.Parent.Parent.Parent.Core.Feedback)
local MovementValidator = require(script.Parent.Parent.Parent.AntiExploit.MovementValidator)

return {
	Execute = function(ctx)
		local caster, s = ctx.Caster, ctx.Stats
		local root = caster.Root
		local dir = PowerUtil.Flatten(ctx.Dir, root)
		local hit = workspace:Raycast(root.Position, dir * s.Range, PowerUtil.ParamsExcluding(caster.Model))
		local dist = hit and math.max(0, hit.Distance - 3) or s.Range
		if dist < 2 then return end

		local from = root.Position
		MovementValidator.Grant(caster, 1.5)
		caster.Model:PivotTo(root.CFrame + dir * dist)
		root.AssemblyLinearVelocity = Vector3.zero
		Feedback.Broadcast("Blink", { Model = caster.Model, From = from, To = root.Position, PowerId = ctx.Def.Id })
	end,
}
