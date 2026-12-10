-- Entrada (teclado / toque) → pede o cast ao servidor. O servidor decide tudo.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local Remotes = RS:WaitForChild("Remotes")
local CastRemote = Remotes:WaitForChild("CastPower")
local Clock = require(RS.Shared.Utilities.Clock)
local StateController = require(script.Parent.StateController)

local player = Players.LocalPlayer

local Keybinds = require(script.Parent.Parent.Keybinds)

local CastController = {}
local Balance = require(RS.Shared.Config.Balance)
local lastCastAt = 0 -- intervalo mínimo entre poderes (o servidor confere o mesmo)
CastController.KeyLabels = { "Q", "E", "R" } -- (o HUD lê a tecla atual por Keybinds.Label; isto acompanha a troca)
local function refreshLabels()
	for i = 1, 3 do CastController.KeyLabels[i] = Keybinds.Label("Cast" .. i) end
end
Keybinds.Changed:Connect(refreshLabels)
refreshLabels()

local function getAim()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local cam = workspace.CurrentCamera
	if not root or not cam then return nil end

	local viewport = cam.ViewportSize
	local loc = (UserInputService.TouchEnabled and not UserInputService.MouseEnabled) and Vector2.new(viewport.X / 2, viewport.Y / 2)
		or UserInputService:GetMouseLocation()
	local ray = cam:ViewportPointToRay(loc.X, loc.Y)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local res = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	local point = res and res.Position or (ray.Origin + ray.Direction * 500)

	local dir = point - (root.Position + Vector3.new(0, 1.5, 0))
	if dir.Magnitude < 1 then dir = cam.CFrame.LookVector end
	return root.Position, dir.Unit
end

-- dir opcional: mira já decidida (mira de toque: arrastar ou mira automática)
function CastController.Cast(slot: number, dir: Vector3?)
	local s = StateController.Slots[slot]
	if not s then
		StateController.CastDenied:Fire(slot, "Empty")
		return
	end
	if s.ReadyAt > Clock.Now() + 0.05 then
		StateController.CastDenied:Fire(slot, "Cooldown")
		return
	end
	if StateController.GetEnergy() < s.EnergyCost then
		StateController.CastDenied:Fire(slot, "Energy")
		return
	end
	if os.clock() - lastCastAt < Balance.Cast.GlobalCooldown then
		StateController.CastDenied:Fire(slot, "Cooldown")
		return
	end
	lastCastAt = os.clock()
	if dir and dir.Magnitude > 0.01 then
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then CastRemote:FireServer(slot, root.Position, dir.Unit) end
		return
	end
	local origin, aim = getAim()
	if origin then CastRemote:FireServer(slot, origin, aim) end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	for slot = 1, 3 do
		if input.KeyCode == Keybinds.Get("Cast" .. slot) then
			CastController.Cast(slot)
			return
		end
	end
end)

return CastController
