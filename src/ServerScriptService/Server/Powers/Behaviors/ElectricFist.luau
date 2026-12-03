local ElectricFistService = require(script.Parent.Parent.Parent.Combat.ElectricFistService)

return {
	Execute = function(ctx)
		ElectricFistService.Activate(ctx.Caster, ctx.Stats, ctx.Flags)
	end,
}
