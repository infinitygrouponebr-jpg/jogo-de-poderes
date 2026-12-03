--[[
WallKick: a jump in the air face-on to a wall kicks off it upward (step 9's spec s2; Flynn: "Wall kick: jump into
a wall face-on for a short upward boost", 6 studs).

	local k = WallKick.new(ctx)
	k:try() -> boolean   -- MoveSet._jumped with no move running: kicks when a wall is face-on (before the double jump)

Face-on: a wall ray (WorldRay.wall: solid world, never a body) from the root along the body's level facing hits within
wallKick.reach, its normal within wallKick.faceDeg of pointing straight back at the body. The kick: the vertical
speed for a wallKick.height rise (sqrt(2 g h)), the level part into the wall dropped and wallKick.push studs/s out
along the wall's normal, so the body climbs the face (a kick then a mantle climbs about 12 studs). Once per airtime:
landing (Motor.Landed) re-arms it. It touches the wall, so the pack refills (and the hover with it, Hover:refill).
Looks: Rift/WallKick (PK Wall Jump Flip) over the base fall clip, the pods firing into the wall, a Boost ring flat on
the wall at the feet, the hit layers (ArrowHit: dust and chips off it), the boost's FOV punch and sound.
]]
local Client = script.Parent.Parent
local VFX = require(Client:WaitForChild("VFX"))
local Sfx = require(Client:WaitForChild("Sfx"))
local WorldRay = require(Client:WaitForChild("WorldRay"))
local RiftFX = require(Client:WaitForChild("RiftFX")) -- puts ArrowHit (the hit layers) into VFX.play

local CLIP_TIME = 0.75 -- Rift/WallKick's length: the base fall clip waits this long

local WallKick = {}
WallKick.__index = WallKick

function WallKick.new(ctx)
	local self = setmetatable({ ctx = ctx, used = false }, WallKick)
	self.landing = ctx.motor.Landed:Connect(function()
		self.used = false
	end)
	return self
end

-- the wall face-on ahead: (point, normal) or nil
function WallKick:_wall(): (Vector3?, Vector3?)
	local ctx, cfg = self.ctx, self.ctx.config.wallKick
	local root = ctx.root
	local look = root.CFrame.LookVector
	local facing = Vector3.new(look.X, 0, look.Z)
	if facing.Magnitude < 1e-3 then
		return nil, nil
	end
	facing = facing.Unit
	local hit = WorldRay.wall(ctx.character, root.Position, facing * cfg.reach)
	if not hit then
		return nil, nil
	end
	local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
	if n.Magnitude < 0.5 then
		return nil, nil -- a floor or a ceiling, not a wall
	end
	n = n.Unit
	if math.deg(math.acos(math.clamp(-n:Dot(facing), -1, 1))) > cfg.faceDeg then
		return nil, nil -- not face-on
	end
	return hit.Position, n
end

function WallKick:try(): boolean
	local ctx, cfg = self.ctx, self.ctx.config.wallKick
	if self.used or ctx.moveSet.active or ctx.humanoid.FloorMaterial ~= Enum.Material.Air then
		return false
	end
	local point, normal = self:_wall()
	if not (point and normal) then
		return false
	end
	self.used = true
	local root = ctx.root
	local v = root.AssemblyLinearVelocity
	local level = Vector3.new(v.X, 0, v.Z)
	local into = level:Dot(-normal)
	if into > 0 then
		level += normal * into -- nothing into the wall
	end
	level += normal * cfg.push
	root.AssemblyLinearVelocity = level + Vector3.new(0, math.sqrt(2 * workspace.Gravity * cfg.height), 0)
	ctx.pack:refill() -- a wall touched: the charges, and the hover with them
	ctx.pack:aim((normal + Vector3.yAxis).Unit, 0.3)
	root:SetAttribute("SuppressBaseAnim", true)
	ctx.anim:play("Rift/WallKick", 0.05)
	self.token = (self.token or 0) + 1
	local token = self.token
	task.delay(CLIP_TIME, function()
		if self.token == token and root.Parent then
			root:SetAttribute("SuppressBaseAnim", nil)
		end
	end)
	local feet = point - Vector3.new(0, 2.5, 0)
	local side = normal:Cross(Vector3.yAxis).Unit
	local colors = RiftFX.colorsOf(ctx)
	VFX.play("Boost", CFrame.fromMatrix(feet + normal * 0.15, side, normal), { nozzles = ctx.pack.nozzles, ring = true,
		ringSize = 8 })
	VFX.play("ArrowHit", CFrame.lookAt(feet, feet + normal), { colors = colors, size = 0.8, world = true })
	ctx.feel:punch(ctx.config.fov.punchBoost)
	Sfx.play(ctx.config.sounds.boost, 0.6, { cut = 0.7 })
	return true
end

function WallKick:destroy()
	self.landing:Disconnect()
end

return WallKick
