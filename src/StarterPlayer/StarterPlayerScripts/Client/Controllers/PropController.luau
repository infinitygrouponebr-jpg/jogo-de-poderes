-- Objetos nas mãos (PropService): o cliente só PEDE ao servidor. Arremessar = botão de golpe (clique / botão GOLPE do celular) com a
-- mira da câmera; soltar = botão de defesa. Pegar é o ProximityPrompt do objeto (segurar F, ou tocar o botão na tela do celular).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")

local Remotes = RS:WaitForChild("Remotes")
local player = Players.LocalPlayer

local PropController = {}
local lastThrow = 0

function PropController.IsCarrying(): boolean
	local c = player.Character
	return c ~= nil and c:GetAttribute("Carry") ~= nil
end

-- direção do arremesso: do peito do jogador até o ponto que a câmera mira (como os poderes)
function PropController.Throw()
	local now = os.clock()
	if now - lastThrow < 0.35 then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = workspace.CurrentCamera
	if not root or not cam then return end
	lastThrow = now
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	params.RespectCanCollide = true
	local look = cam.CFrame.LookVector
	local hit = workspace:Raycast(cam.CFrame.Position, look * 300, params)
	local target = hit and hit.Position or (cam.CFrame.Position + look * 300)
	local d = target - (root.Position + Vector3.new(0, 1.5, 0))
	if d.Magnitude < 2 then d = look end
	Remotes.PropThrow:FireServer(d.Unit)
end

function PropController.Drop()
	Remotes.PropDrop:FireServer()
end

return PropController
