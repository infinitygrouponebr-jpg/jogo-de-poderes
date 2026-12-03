--[[
HookButton: Rift Lines' one touch button (spec docs/superpowers/specs/2026-10-14-rift-lines-movement-design.md s2): a round
HOOK button up and left of the jump button (ScreenGui "MovementHook"), shown only while the device plays by touch
(Input:isTouch: touch-only, or the Debug hook's touch override). Pressing it presses the hook with the touch aim assist
(input:hook(true, true)); letting go releases it, wherever the finger is by then (it can slide off the button: the
press is followed through UserInputService). Per player; it survives respawns.

	local b = HookButton.new(input)
	b:place(position, size)   -- step 9: TouchControls lays it out among its buttons (its centre, px across)
	b:destroy()
]]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local SIZE = 84
local AT = UDim2.new(1, -120, 1, -205) -- its centre: up and left of the touch jump button
local FILL, EDGE = Color3.fromRGB(18, 24, 34), Color3.fromRGB(205, 240, 255)

local HookButton = {}
HookButton.__index = HookButton

function HookButton.new(input)
	local self = setmetatable({}, HookButton)
	local gui = Instance.new("ScreenGui")
	gui.Name = "MovementHook"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 6
	gui.Enabled = false
	local button = Instance.new("TextButton")
	button.Name = "Hook"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = AT
	button.Size = UDim2.fromOffset(SIZE, SIZE)
	button.BackgroundColor3 = FILL
	button.BackgroundTransparency = 0.25
	button.AutoButtonColor = false
	button.Text = "HOOK"
	button.Font = Enum.Font.GothamBold
	button.TextSize = 18
	button.TextColor3 = Color3.new(1, 1, 1)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Color = EDGE
	stroke.Thickness = 2.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button
	button.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	self.gui, self.button = gui, button
	local pressing: InputObject? = nil -- the press that began on the button
	local function let()
		pressing = nil
		button.BackgroundTransparency = 0.25
		input:hook(false)
	end
	self.links = {
		button.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch or io.UserInputType == Enum.UserInputType.MouseButton1 then
				pressing = io
				button.BackgroundTransparency = 0.05
				input:hook(true, true)
			end
		end),
		button.InputEnded:Connect(function(io)
			if io == pressing then
				let()
			end
		end),
		UserInputService.InputEnded:Connect(function(io)
			if pressing and (io == pressing or (io.UserInputType == Enum.UserInputType.MouseButton1
				and pressing.UserInputType == Enum.UserInputType.MouseButton1)) then
				let() -- ended off the button
			end
		end),
		RunService.Heartbeat:Connect(function()
			local touch = input:isTouch()
			if gui.Enabled ~= touch then
				gui.Enabled = touch
				if not touch then
					input:hook(false)
				end
			end
		end),
	}
	return self
end

function HookButton:place(position: UDim2, size: number)
	self.button.Position = position
	self.button.Size = UDim2.fromOffset(size, size)
end

function HookButton:destroy()
	for _, link in self.links do
		link:Disconnect()
	end
	self.gui:Destroy()
end

return HookButton
