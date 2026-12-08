-- Estado do gás para a interface (fora/dentro, fase, tempo). Lê só os parâmetros da fase (atributos) e interpola localmente.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Clock = require(RS.Shared.Utilities.Clock)
local ZoneMath = require(RS.Shared.Utilities.ZoneMath)
local zoneFolder = RS:WaitForChild("ZoneState")

local player = Players.LocalPlayer

local ZoneController = { Outside = false, Stage = "Idle", Phase = 0, NextChange = 0, DistanceToEdge = 0 }

-- A parede de gás e o chão que se desfaz fora dela são do ZoneVisuals. De propósito NÃO há indicador de zona segura nem da próxima
-- área segura (nem no mundo, nem no mapa): só o gás; os jogadores têm de descobrir para onde fugir.
local ZoneVisuals = require(script.Parent.Parent.VFX.ZoneVisuals)

local function readState()
	if not zoneFolder:GetAttribute("Active") then return nil end
	local s = {
		StartCenter = zoneFolder:GetAttribute("StartCenter"), StartRadius = zoneFolder:GetAttribute("StartRadius"),
		TargetCenter = zoneFolder:GetAttribute("TargetCenter"), TargetRadius = zoneFolder:GetAttribute("TargetRadius"),
		ShrinkStart = zoneFolder:GetAttribute("ShrinkStart"), ShrinkEnd = zoneFolder:GetAttribute("ShrinkEnd"),
		Phase = zoneFolder:GetAttribute("Phase"), Stage = zoneFolder:GetAttribute("Stage"),
	}
	if not (s.StartCenter and s.TargetCenter and s.StartRadius and s.TargetRadius) then return nil end
	return s
end

RunService.RenderStepped:Connect(function(dt)
	local s = readState()
	if not s then
		ZoneVisuals.Hide()
		ZoneController.Outside = false
		ZoneController.Stage = "Idle"
		return
	end
	local now = Clock.Now()
	local center, radius = ZoneMath.Current(s, now)
	ZoneVisuals.Update(center, radius, dt)

	ZoneController.Stage = s.Stage
	ZoneController.Phase = s.Phase
	ZoneController.NextChange = (s.Stage == "Hold") and s.ShrinkStart or ((s.Stage == "Shrink") and s.ShrinkEnd or 0)

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		local d = ZoneMath.FlatDistance(root.Position, center)
		ZoneController.DistanceToEdge = radius - d
		ZoneController.Outside = d > radius
	else
		ZoneController.Outside = false
	end
end)

return ZoneController
