--[[
DoubleJump: a jump in the air on a Rift Pack charge (spec section 5: 7 studs high).

	DoubleJump.new(ctx):try() -> boolean

Only in a jump or fall (Humanoid Jumping / Freefall), with no other move running and a charge to spend. The vertical
velocity is set for a 7-stud rise (sqrt(2 g h); the Motor's extra fall gravity only pulls once falling); the
horizontal momentum is kept. The pods fire straight down, Flip Spin's first 0.5 s plays over the base fall clip, and
the boost kicks: thruster VFX with rings under the feet, an FOV punch and the boost sound.
]]
local VFX = require(script.Parent.Parent:WaitForChild("VFX"))
local Sfx = require(script.Parent.Parent:WaitForChild("Sfx"))

local CLIP_TIME = 0.5 -- Rift/DoubleJump's stop

local DoubleJump = {}
DoubleJump.__index = DoubleJump

function DoubleJump.new(ctx)
	return setmetatable({ ctx = ctx }, DoubleJump)
end

local function inAir(humanoid: Humanoid): boolean
	local s = humanoid:GetState()
	return s == Enum.HumanoidStateType.Freefall or s == Enum.HumanoidStateType.Jumping
end

function DoubleJump:try(): boolean
	local ctx = self.ctx
	if ctx.moveSet.active or not inAir(ctx.humanoid) or not ctx.stamina:can("DoubleJump") or not ctx.pack:spend() then
		return false
	end
	ctx.stamina:spend(nil, "DoubleJump") -- stamina: evita spam de pulo duplo
	local root = ctx.root
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, math.sqrt(2 * workspace.Gravity * ctx.config.doubleJump.height), v.Z)
	ctx.pack:aim(Vector3.yAxis, 0.3)

	root:SetAttribute("SuppressBaseAnim", true)
	ctx.anim:play("Rift/DoubleJump", 0.05)
	self.token = (self.token or 0) + 1
	local token = self.token
	task.delay(CLIP_TIME, function()
		if self.token == token and root.Parent then
			root:SetAttribute("SuppressBaseAnim", nil)
		end
	end)

	ctx.feel:punch(ctx.config.fov.punchBoost)
	local feet = CFrame.new(root.Position - Vector3.new(0, 3, 0))
	VFX.play("Boost", feet, { nozzles = ctx.pack.nozzles, ring = true })
	Sfx.play(ctx.config.sounds.boost, 0.6, { cut = 0.7 })
	return true
end

function DoubleJump:destroy()
	self.token = (self.token or 0) + 1
	if self.ctx.root.Parent then
		self.ctx.root:SetAttribute("SuppressBaseAnim", nil)
	end
end

return DoubleJump
