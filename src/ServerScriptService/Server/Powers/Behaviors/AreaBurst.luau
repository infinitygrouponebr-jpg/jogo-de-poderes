local PowerUtil = require(script.Parent.Parent.PowerUtil)
local AreaUtil = require(script.Parent.Parent.AreaUtil)

local function computeCenter(ctx): Vector3
	local s, root = ctx.Stats, ctx.Caster.Root
	if s.CenteredOn ~= "Aim" then return root.Position end
	local params = PowerUtil.ParamsExcluding(ctx.Caster.Model)
	local dir = PowerUtil.Flatten(ctx.Dir, root)
	local dist = s.Range
	local wall = workspace:Raycast(root.Position, dir * dist, params)
	if wall then dist = math.max(2, wall.Distance - 1) end
	local p = root.Position + dir * dist
	local ground = workspace:Raycast(p + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), params)
	return ground and ground.Position or p
end

return {
	-- Centro definido no início da conjuração (telegrafado); o alvo pode sair da área.
	Prepare = function(ctx)
		return { Center = computeCenter(ctx) }
	end,
	Execute = function(ctx, prep)
		local s = ctx.Stats
		AreaUtil.Burst(ctx.Caster, prep.Center, s.AreaRadius, s.Damage or 0, ctx.Def.Id, {
			ControlKind = s.ControlKind, ControlDuration = s.ControlDuration, KnockbackSpeed = s.KnockbackSpeed,
		})
	end,
}
