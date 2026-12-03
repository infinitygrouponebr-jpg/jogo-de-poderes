local PowerUtil = require(script.Parent.Parent.PowerUtil)
local AreaUtil = require(script.Parent.Parent.AreaUtil)
local MotionService = require(script.Parent.Parent.Parent.Combat.MotionService)
local Feedback = require(script.Parent.Parent.Parent.Core.Feedback)

return {
	Execute = function(ctx)
		local caster, s = ctx.Caster, ctx.Stats
		local dir = PowerUtil.Flatten(ctx.Dir, caster.Root)
		local hit = workspace:Raycast(caster.Root.Position, dir * s.Range, PowerUtil.ParamsExcluding(caster.Model))
		local dist = hit and math.max(0, hit.Distance - 2.5) or s.Range
		if dist < 1 then return end

		MotionService.Move(caster, dir * (dist / s.Duration), s.Duration)
		Feedback.Broadcast("Dash", { Model = caster.Model, Direction = dir, Duration = s.Duration, PowerId = ctx.Def.Id })

		if ctx.Flags.EndBurst then
			task.delay(s.Duration, function()
				if caster.Alive then
					AreaUtil.Burst(caster, caster.Root.Position, s.AreaRadius, s.Damage, ctx.Def.Id)
				end
			end)
		end
	end,
}
