-- Planeio da queda: o servidor posiciona e libera; o cliente move o próprio personagem (WASD) com velocidades fixas.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")
local Remotes = RS:WaitForChild("Remotes")

local player = Players.LocalPlayer

local active = false
local conn: RBXScriptConnection? = nil
local lv: LinearVelocity? = nil
local att: Attachment? = nil

local gui = Instance.new("ScreenGui")
gui.Name = "DropUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 6
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")
local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 1)
label.Position = UDim2.new(0.5, 0, 0.78, 0)
label.Size = UDim2.fromOffset(340, 34)
label.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
label.BackgroundTransparency = 0.3
label.Font = Enum.Font.GothamBold
label.TextSize = 16
label.TextColor3 = Color3.new(1, 1, 1)
label.Parent = gui
Instance.new("UICorner", label).CornerRadius = UDim.new(0, 6)

local function stop()
	active = false
	gui.Enabled = false
	if conn then conn:Disconnect() conn = nil end
	if lv then lv:Destroy() lv = nil end
	if att then att:Destroy() att = nil end
end

local function start(cfg)
	stop()
	if type(cfg) ~= "table" then return end
	local h, v = tonumber(cfg.HSpeed), tonumber(cfg.VSpeed)
	if not h or not v or h < 0 or h > 80 or v < 0 or v > 60 then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then return end

	active = true
	gui.Enabled = true
	att = Instance.new("Attachment")
	att.Name = "DropAtt"
	att.Parent = root
	lv = Instance.new("LinearVelocity")
	lv.Name = "DropLV"
	lv.Attachment0 = att
	lv.MaxForce = 1e7
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = Vector3.new(0, -v, 0)
	lv.Parent = root

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }

	conn = RunService.RenderStepped:Connect(function()
		if not root.Parent or hum.Health <= 0 then stop() return end
		local move = hum.MoveDirection
		local vel = Vector3.new(move.X * h, -v, move.Z * h)
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -5, 0), params)
		if hit then
			-- pousou: devolve o controle ao Humanoid
			stop()
			return
		end
		lv.VectorVelocity = vel
		label.Text = ("Planando — WASD move • altura %dm"):format(math.max(0, math.floor(root.Position.Y)))
	end)
end

Remotes:WaitForChild("DropControl").OnClientEvent:Connect(function(isActive, cfg)
	if isActive then start(cfg) else stop() end
end)

return {}
