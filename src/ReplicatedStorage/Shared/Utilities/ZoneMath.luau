-- Matemática da zona, compartilhada entre servidor (dano) e cliente (visual).
-- s = { StartCenter, StartRadius, TargetCenter, TargetRadius, ShrinkStart, ShrinkEnd }
local ZoneMath = {}

function ZoneMath.Current(s, now: number): (Vector3, number)
	if now <= s.ShrinkStart then return s.StartCenter, s.StartRadius end
	if now >= s.ShrinkEnd then return s.TargetCenter, s.TargetRadius end
	local a = (now - s.ShrinkStart) / (s.ShrinkEnd - s.ShrinkStart)
	return s.StartCenter:Lerp(s.TargetCenter, a), s.StartRadius + (s.TargetRadius - s.StartRadius) * a
end

function ZoneMath.FlatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

function ZoneMath.IsInside(s, position: Vector3, now: number): boolean
	local c, r = ZoneMath.Current(s, now)
	return ZoneMath.FlatDistance(position, c) <= r
end

-- Plano determinístico de zonas a partir de um Random: cada centro mantém o novo círculo dentro do anterior.
function ZoneMath.BuildPlan(initialCenter: Vector3, initialRadius: number, phases, rng: Random)
	local plan = {}
	local center, radius = initialCenter, initialRadius
	for _, ph in phases do
		local newRadius = math.min(ph.Radius, radius)
		local maxOffset = radius - newRadius
		local angle = rng:NextNumber(0, math.pi * 2)
		local dist = math.sqrt(rng:NextNumber()) * maxOffset
		local newCenter = center + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
		table.insert(plan, { Center = newCenter, Radius = newRadius })
		center, radius = newCenter, newRadius
	end
	return plan
end

return ZoneMath
