-- Espectador mínimo: quem foi eliminado acompanha outro jogador vivo. ◀ ▶ (ou toque no botão) troca o alvo.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "SpectateUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 6
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")
local button = Instance.new("TextButton")
button.AnchorPoint = Vector2.new(0.5, 1)
button.Position = UDim2.new(0.5, 0, 1, -20)
button.Size = UDim2.fromOffset(300, 40)
button.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
button.BackgroundTransparency = 0.25
button.Font = Enum.Font.GothamBold
button.TextSize = 16
button.TextColor3 = Color3.new(1, 1, 1)
button.Parent = gui
Instance.new("UICorner", button).CornerRadius = UDim.new(0, 8)

local index = 1
local spectating = false

local function aliveTargets()
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= player then
			local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
			if hum and hum.Health > 0 then table.insert(list, { Player = p, Humanoid = hum }) end
		end
	end
	return list
end

local function localAlive(): boolean
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

local function cycle(delta: number)
	index += delta
end

button.Activated:Connect(function() cycle(1) end)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not spectating then return end
	if input.KeyCode == Enum.KeyCode.Right then cycle(1) elseif input.KeyCode == Enum.KeyCode.Left then cycle(-1) end
end)

local lastCheck = 0
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	if now - lastCheck < 0.2 then return end
	lastCheck = now

	local matchState = workspace:GetAttribute("MatchState")
	local inMatch = matchState == "InMatch" or matchState == "Drop"
	if inMatch and not localAlive() then
		local targets = aliveTargets()
		if #targets > 0 then
			index = ((index - 1) % #targets) + 1
			local t = targets[index]
			workspace.CurrentCamera.CameraSubject = t.Humanoid
			button.Text = ("Espectando: %s  (toque / ◀ ▶)"):format(t.Player.Name)
			gui.Enabled = true
			spectating = true
			return
		end
	end
	if spectating then
		spectating = false
		gui.Enabled = false
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then workspace.CurrentCamera.CameraSubject = hum end
	end
end)

return {}
