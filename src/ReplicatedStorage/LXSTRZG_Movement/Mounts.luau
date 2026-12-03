--[[
Mounts: what the grapple can hold on to. Tag any part "GrappleMount" (CollectionService) and a pull that reels in on
it holds on there (Moves/RiftLines' mount: the body braced on the part, carried along with it, the pack refilled;
jump to hop off, dodge to let go). A moving part carries the body with it: a boss's limb, a lift, a ship.

	Mounts.TAG                    -- "GrappleMount"
	Mounts.of(part) -> Instance?  -- what a tagged part belongs to: its nearest ancestor Model (the line passes through
	                              -- that model's other parts), else the part itself; nil for an untagged part
]]
local CollectionService = game:GetService("CollectionService")

local Mounts = {}

Mounts.TAG = "GrappleMount"

function Mounts.of(part: Instance?): Instance?
	if not (part and CollectionService:HasTag(part, Mounts.TAG)) then
		return nil
	end
	local at = part.Parent
	while at and at ~= workspace do
		if at:IsA("Model") then
			return at
		end
		at = at.Parent
	end
	return part
end

return Mounts
