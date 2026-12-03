-- Aplica dash/knockback decididos pelo servidor ao próprio personagem.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local MotionUtil = require(RS.Shared.Utilities.MotionUtil)
local Remotes = RS:WaitForChild("Remotes")

local MAX_SPEED, MAX_DURATION = 200, 1

Remotes:WaitForChild("ApplyMotion").OnClientEvent:Connect(function(velocity, duration)
	if typeof(velocity) ~= "Vector3" or type(duration) ~= "number" then return end
	if velocity.Magnitude > MAX_SPEED or duration <= 0 or duration > MAX_DURATION then return end
	local char = Players.LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then MotionUtil.Apply(root, velocity, duration) end
end)

return {}
