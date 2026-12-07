-- Visual e indicadores da zona segura. Lê só os parâmetros da fase (atributos) e interpola localmente.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Clock = require(RS.Shared.Utilities.Clock)
local ZoneMath = require(RS.Shared.Utilities.ZoneMath)
local zoneFolder = RS:WaitForChild("ZoneState")

local player = Players.LocalPlayer

local ZoneController = { Outside = false, Stage = "Idle", Phase = 0, NextChange = 0, DistanceToEdge = 0 }

local anchor = Instance.new("Part")
anchor.Name = "ZoneAnchor"
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanQuery = false
anchor.CanTouch = false
anchor.Transparency = 1
anchor.Size = Vector3.one
anchor.CFrame = CFrame.new(0, 0, 0)
anchor.Parent = workspace

local function ring(color: Color3, transparency: number, height: number)
	local a = Instance.new("CylinderHandleAdornment")
	a.Adornee = anchor
	a.Height = height
	a.Color3 = color
	a.Transparency = transparency
	a.ZIndex = 1
	a.Visible = false
	a.Parent = anchor
	return a
end

-- a parede de gás e o chão que se desfaz fora dela são do ZoneVisuals; aqui fica só o contorno da PRÓXIMA área segura
local ZoneVisuals = require(script.Parent.Parent.VFX.ZoneVisuals)
local target = ring(Color3.fromRGB(246, 232, 205), 0.8, 140)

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

local function setRing(a: CylinderHandleAdornment, center: Vector3, radius: number, thickness: number)
	a.CFrame = CFrame.new(center) * CFrame.Angles(math.pi / 2, 0, 0)
	a.Radius = radius + thickness
	a.InnerRadius = math.max(0, radius - thickness)
	a.Visible = true
end

RunService.RenderStepped:Connect(function(dt)
	local s = readState()
	if not s then
		ZoneVisuals.Hide()
		target.Visible = false
		ZoneController.Outside = false
		ZoneController.Stage = "Idle"
		return
	end
	local now = Clock.Now()
	local center, radius = ZoneMath.Current(s, now)
	ZoneVisuals.Update(center, radius, dt)

	local hasNext = s.Stage == "Hold" or s.Stage == "Shrink"
	if hasNext then
		setRing(target, s.TargetCenter, s.TargetRadius, 0.35)
	else
		target.Visible = false
	end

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
