local RS = game:GetService("ReplicatedStorage")
local Clock = require(RS.Shared.Utilities.Clock)
local Feedback = require(script.Parent.Parent.Parent.Core.Feedback)

return {
	Execute = function(ctx)
		local caster, s = ctx.Caster, ctx.Stats
		local shield = { Amount = s.Absorb, Until = Clock.Now() + s.Duration }
		caster.Shield = shield
		Feedback.Broadcast("Shield", { Model = caster.Model, Duration = s.Duration, PowerId = ctx.Def.Id })
		task.delay(s.Duration, function()
			if caster.Shield == shield then caster.Shield = nil end
		end)
	end,
}
