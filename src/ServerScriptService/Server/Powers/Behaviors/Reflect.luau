local RS = game:GetService("ReplicatedStorage")
local Clock = require(RS.Shared.Utilities.Clock)
local Feedback = require(script.Parent.Parent.Parent.Core.Feedback)

return {
	Execute = function(ctx)
		local caster, s = ctx.Caster, ctx.Stats
		caster.ReflectUntil = Clock.Now() + s.Duration
		caster.ReflectMult = s.ReflectDamageMult or 1
		Feedback.Broadcast("ReflectStart", { Model = caster.Model, Duration = s.Duration, PowerId = ctx.Def.Id })
	end,
}
