--[[
Reticle: the system's own over-the-shoulder aim mark (Flynn, 13 Oct: "i want the ots system to be a custom one so its
own unique like ui instead of that default ugly roblox chrosshair thingy"; of three drafts he picked A, the brackets).
One per player, on PlayerGui (ScreenGui "MovementReticle": frame Reticle and the AnchorMark), surviving respawns.

	local r = Reticle.new()
	r:bind(ctx)       -- a new body: its grapple (Rift Lines) marks the aim
	r:destroy()

While the mouse is locked to the centre (the kit's Ctrl shift lock), Roblox's own mouse icon is hidden and the Reticle
shows at the screen's centre: a dot and four corner brackets GAP px out, white with a dark outline (it reads on sky and
floor alike). It pops in (the brackets close in from POP x GAP over IN s) and fades out over OUT s when the lock lets
go, the mouse icon back. Sizes are pixels at a 1080-high viewport, scaled with it. One Heartbeat drives it.
The grapple (spec 2026-10-14-rift-lines-movement-design s1, s4): while a hook point is in range under the aim
(RiftLines.aim, the move's own) its dot and brackets wear the line's colour (white otherwise); three diamond pips (PIP
px, PIP_GAP apart, PIP_Y under the centre) show the line's charges (lit: the line's colour; spent: dark, clear); both
kept up to date while it's hidden. It still shows only while the mouse is locked (Flynn's 13 Oct design): the assist's
anchor gets a hollow diamond (AnchorMark, MARK px) where it is on screen either way.
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GAP, ARM, THICK, DOT = 15, 7, 2, 4
local POP, IN, OUT = 2, 0.12, 0.1
local SIZE = 64 -- the frame's box, centred on the screen
local WHITE, DARK = Color3.new(1, 1, 1), Color3.fromRGB(16, 18, 22)
local PIP, PIP_GAP, PIP_Y, SPENT, MARK = 6, 10, 31, 0.65, 15

local Reticle = {}
Reticle.__index = Reticle

-- one white bar with a dark outline, centred at `at` (px from its frame's centre)
local function bar(parent: Instance, name: string): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.BackgroundColor3 = WHITE
	f.BorderSizePixel = 0
	local stroke = Instance.new("UIStroke")
	stroke.Color = DARK
	stroke.Thickness = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = f
	f.Parent = parent
	return f
end

local function place(f: Frame, at: Vector2, size: Vector2, transparency: number)
	f.Position = UDim2.fromOffset(SIZE / 2 + at.X, SIZE / 2 + at.Y)
	f.Size = UDim2.fromOffset(size.X, size.Y)
	f.BackgroundTransparency = transparency
	local stroke = f:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = transparency
	end
end

function Reticle.new()
	local self = setmetatable({}, Reticle)
	local gui = Instance.new("ScreenGui")
	gui.Name = "MovementReticle"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	self.scale = Instance.new("UIScale")
	self.scale.Parent = gui
	local frame = Instance.new("Frame")
	frame.Name = "Reticle"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(SIZE, SIZE)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	frame.Parent = gui
	self.frame = frame
	self.dot = bar(frame, "Dot")
	self.brackets = {}
	for _, corner in { Vector2.new(-1, -1), Vector2.new(1, -1), Vector2.new(-1, 1), Vector2.new(1, 1) } do
		table.insert(self.brackets, { corner = corner, across = bar(frame, "Across"), down = bar(frame, "Down") })
	end
	self.pips = {}
	for _ = 1, 3 do
		local pip = bar(frame, "Pip")
		pip.Rotation = 45
		table.insert(self.pips, pip)
	end
	local mark = Instance.new("Frame")
	mark.Name = "AnchorMark"
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Size = UDim2.fromOffset(MARK, MARK)
	mark.Rotation = 45
	mark.BackgroundTransparency = 1
	mark.Visible = false
	local edge = Instance.new("UIStroke")
	edge.Thickness = 2.5
	edge.Parent = mark
	mark.Parent = gui
	self.mark, self.markEdge = mark, edge
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.gui = gui
	self.locked, self.shown = false, false
	self.since = -math.huge
	self.stepping = RunService.Heartbeat:Connect(function()
		self:_step()
	end)
	return self
end

function Reticle:bind(ctx)
	self.ctx = ctx
end

function Reticle:_layout(gap: number, transparency: number, colour: Color3, line: Color3?, charges: number?)
	place(self.dot, Vector2.zero, Vector2.new(DOT, DOT), transparency)
	self.dot.BackgroundColor3 = colour
	for _, b in self.brackets do
		local c = b.corner * gap
		-- each corner's two arms run in toward the centre from the corner
		place(b.across, c - Vector2.new(b.corner.X * ARM / 2, 0), Vector2.new(ARM + THICK, THICK), transparency)
		place(b.down, c - Vector2.new(0, b.corner.Y * ARM / 2), Vector2.new(THICK, ARM + THICK), transparency)
		b.across.BackgroundColor3, b.down.BackgroundColor3 = colour, colour
	end
	for i, pip in self.pips do
		local lit = charges ~= nil and i <= charges
		place(pip, Vector2.new((i - 2) * PIP_GAP, PIP_Y), Vector2.new(PIP, PIP),
			if charges == nil then 1 elseif lit then transparency else 1 - (1 - transparency) * (1 - SPENT))
		pip.BackgroundColor3 = if lit then line or WHITE else DARK
	end
end

-- the body's grapple aim now: the hook point under the aim (or nil), the line's colours and charges
function Reticle:_hook(): ({ [string]: any }?, { [string]: Color3 }?, number?)
	local ctx = self.ctx
	local rl = ctx and ctx.moveSet and ctx.moveSet.moves.RiftLines
	if not (rl and ctx.root and ctx.root.Parent) then
		return nil, nil, nil
	end
	return rl:aimNow(), rl:lineColors(), rl:charges()
end

function Reticle:_step()
	local now = os.clock()
	local camera = workspace.CurrentCamera
	if camera then
		self.scale.Scale = math.clamp(camera.ViewportSize.Y / 1080, 0.75, 1.6)
	end
	local locked = UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
	if locked ~= self.locked then
		self.locked = locked
		UserInputService.MouseIconEnabled = not locked
	end
	local target, colors, charges = self:_hook()
	local shown = locked
	if shown ~= self.shown then
		self.shown, self.since = shown, now
		if shown then
			self.frame.Visible = true
		end
	end
	local t = now - self.since
	local gap, transparency = GAP, 0
	if self.shown then
		local e = 1 - (1 - math.clamp(t / IN, 0, 1)) ^ 3 -- pops in: closes and shows
		gap, transparency = GAP * (POP + (1 - POP) * e), 1 - e
	else
		transparency = math.clamp(t / OUT, 0, 1)
		if transparency >= 1 then
			self.frame.Visible = false
		end
	end
	self:_layout(gap, transparency, if target and colors then colors.body else WHITE, colors and colors.body, charges)
	local anchor = target and target.anchor and colors and camera
	if anchor then
		local at, onScreen = camera:WorldToViewportPoint(target.point)
		local view = camera.ViewportSize
		anchor = onScreen and view.X > 0 and view.Y > 0
		if anchor then
			self.mark.Position = UDim2.fromScale(at.X / view.X, at.Y / view.Y)
			self.markEdge.Color = colors.body
			self.markEdge.Transparency = transparency
		end
	end
	self.mark.Visible = anchor == true
end

function Reticle:destroy()
	self.stepping:Disconnect()
	if self.locked then
		UserInputService.MouseIconEnabled = true
	end
	self.gui:Destroy()
end

return Reticle
