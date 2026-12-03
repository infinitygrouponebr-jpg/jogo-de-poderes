local PowerUtil = {}

-- Direção horizontal normalizada (cai para o LookVector se a mira for quase vertical).
function PowerUtil.Flatten(dir: Vector3, root: BasePart): Vector3
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.1 then
		local look = root.CFrame.LookVector
		flat = Vector3.new(look.X, 0, look.Z)
	end
	return flat.Unit
end

function PowerUtil.ParamsExcluding(...: Instance): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = { ... }
	return p
end

return PowerUtil
