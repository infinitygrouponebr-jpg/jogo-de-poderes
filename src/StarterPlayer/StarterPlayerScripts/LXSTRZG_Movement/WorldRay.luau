--[[
WorldRay: the rays the Rift moves cast at the world. They hit what the body itself would collide with, and nothing
else: CanCollide parts and Terrain (RespectCanCollide) in a collision group the root's own group collides with, never
the body or the Rift effects (workspace.LXSTRZG_MovementFX). So a leaf card, a grass tuft or a trigger volume is no floor
and no wall, and teammates are passed by too (the kit's NoCollision puts players in a group that skips itself).

	WorldRay.cast(character, origin, direction, extra?) -> RaycastResult?  -- floors: anything solid, a body included;
	                                                                -- extra: more to pass by (a cut's line of sight
	                                                                -- skips its target)
	WorldRay.wall(character, origin, direction, extra?) -> RaycastResult? -- walls: as cast, but never a body (a part
	                                                                -- inside a Model with a Humanoid: another player);
	                                                                -- extra: more to pass by (a grapple mount's model)
]]
local WorldRay = {}

local MAX_BODIES = 4 -- bodies a wall ray looks past before it gives up

local function params(character: Model, skip: { Instance }?): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	local list: { Instance } = { character }
	local fx = workspace:FindFirstChild("LXSTRZG_MovementFX")
	if fx then
		table.insert(list, fx)
	end
	for _, inst in skip or {} do
		table.insert(list, inst)
	end
	p.FilterDescendantsInstances = list
	p.RespectCanCollide = true
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		p.CollisionGroup = root.CollisionGroup
	end
	return p
end

function WorldRay.cast(character: Model, origin: Vector3, direction: Vector3, extra: { Instance }?): RaycastResult?
	return workspace:Raycast(origin, direction, params(character, extra))
end

-- the Model with a Humanoid that holds `part`, if any
local function bodyOf(part: Instance): Model?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then
			return model
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

function WorldRay.wall(character: Model, origin: Vector3, direction: Vector3, extra: { Instance }?): RaycastResult?
	local bodies: { Instance } = table.clone(extra or {})
	for _ = 1, MAX_BODIES do
		local hit = workspace:Raycast(origin, direction, params(character, bodies))
		local body = hit and bodyOf(hit.Instance)
		if not body then
			return hit
		end
		table.insert(bodies, body)
	end
	return nil
end

return WorldRay
