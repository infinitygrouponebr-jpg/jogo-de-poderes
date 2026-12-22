-- Dano/controle/knockback em área, compartilhado por poderes, explosões e efeitos de nível.
local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local StatusService = require(script.Parent.Parent.Combat.StatusService)
local MotionService = require(script.Parent.Parent.Combat.MotionService)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local Destruction = require(script.Parent.Parent.Destruction.DestructionService)
local DestructionConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Destruction)

local AreaUtil = {}

-- opts: { Exclude = entity?, ControlKind?, ControlDuration?, KnockbackSpeed? }
function AreaUtil.Burst(caster, center: Vector3, radius: number, damage: number, powerId: string, opts)
	opts = opts or {}
	local affected = {}
	for _, e in EntityService.InRadius(center, radius) do
		if e ~= caster and e ~= opts.Exclude and not EntityService.AreAllies(caster, e) then
			if damage > 0 then
				CombatService.ApplyDamage(e, damage, { Source = caster, PowerId = powerId })
			end
			if e.Alive then
				if opts.ControlKind then
					StatusService.ApplyControl(e, opts.ControlKind, opts.ControlDuration or 0)
				end
				local kb = opts.KnockbackSpeed or 0
				if kb > 0 then
					local away = Vector3.new(e.Root.Position.X - center.X, 0, e.Root.Position.Z - center.Z)
					away = away.Magnitude > 0.1 and away.Unit or Vector3.new(0, 0, 1)
					MotionService.Move(e, away * kb + Vector3.new(0, 12, 0), 0.3)
				end
			end
			table.insert(affected, e)
		end
	end
	Feedback.Broadcast("Area", { PowerId = powerId, Position = center, Radius = radius })
	Destruction.Carve(center, radius * DestructionConfig.AreaFactor, { Source = caster })
	return affected
end

return AreaUtil
