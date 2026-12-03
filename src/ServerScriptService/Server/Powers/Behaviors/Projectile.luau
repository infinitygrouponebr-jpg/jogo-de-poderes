local ProjectileService = require(script.Parent.Parent.Parent.Combat.ProjectileService)

return {
	Execute = function(ctx)
		local s = ctx.Stats
		local caster = ctx.Caster
		local origin = caster.Root.Position + Vector3.new(0, 1.5, 0) + ctx.Dir * 2
		ProjectileService.Spawn({
			Owner = caster, PowerId = ctx.Def.Id, Origin = origin, Direction = ctx.Dir,
			Speed = s.ProjectileSpeed, Radius = s.ProjectileRadius or 1, Range = s.Range,
			Damage = s.Damage or 0, ControlKind = s.ControlKind, ControlDuration = s.ControlDuration,
			AreaRadius = s.AreaRadius or 0,
			-- AlwaysExplode: explode na área marcada desde o nível 1 (acertando alguém, o chão/parede ou no fim do alcance)
			Flags = (s.AlwaysExplode and (s.AreaRadius or 0) > 0) and (function()
				local f = table.clone(ctx.Flags or {}); f.Explode = true; return f
			end)() or ctx.Flags,
		})
	end,
}
