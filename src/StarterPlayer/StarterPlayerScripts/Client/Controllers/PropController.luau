-- Objetos nas mãos (PropService): o cliente só PEDE ao servidor.
--   pegar: ProximityPrompt do objeto (segurar F, ou tocar o botão na tela do celular)
--   arremessar: SEGURAR o botão de golpe carrega a força (barra na tela), SOLTAR arremessa com a mira da câmera. O servidor mede o tempo
--   (PropCharge -> PropThrow) e decide alcance, velocidade e dano; o cliente não manda número de força.
--   soltar: botão de defesa
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Props = require(RS.Shared.Config.Props)
local Remotes = RS:WaitForChild("Remotes")
local player = Players.LocalPlayer

local PropController = {}
local lastThrow = 0
local charging = false
local chargeStart = 0

-- barra de força (só para quem carrega)
local gui = Instance.new("ScreenGui")
gui.Name = "PropCharge"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Enabled = false
local back = Instance.new("Frame")
back.AnchorPoint = Vector2.new(0.5, 0.5)
back.Position = UDim2.fromScale(0.5, 0.74)
back.Size = UDim2.fromOffset(240, 14)
back.BackgroundColor3 = Color3.fromRGB(12, 16, 28)
back.BackgroundTransparency = 0.25
back.BorderSizePixel = 0
back.Parent = gui
local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0.5, 0); bc.Parent = back
local bs = Instance.new("UIStroke"); bs.Color = Color3.fromRGB(255, 255, 255); bs.Transparency = 0.6; bs.Thickness = 1.5; bs.Parent = back
local fill = Instance.new("Frame")
fill.Size = UDim2.fromScale(0, 1)
fill.BackgroundColor3 = Color3.fromRGB(255, 220, 120)
fill.BorderSizePixel = 0
fill.Parent = back
local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0.5, 0); fc.Parent = fill
local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 1)
label.Position = UDim2.fromScale(0.5, 0)
label.Size = UDim2.fromOffset(240, 18)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBold
label.TextSize = 13
label.TextColor3 = Color3.fromRGB(255, 255, 255)
label.TextStrokeTransparency = 0.5
label.Text = "FORÇA"
label.Parent = back
gui.Parent = player:WaitForChild("PlayerGui")

function PropController.IsCarrying(): boolean
	local c = player.Character
	return c ~= nil and c:GetAttribute("Carry") ~= nil
end

function PropController.IsCharging(): boolean
	return charging
end

-- apertou o botão de golpe com um objeto na mão: começa a carregar
function PropController.Begin()
	if charging or not PropController.IsCarrying() then return end
	if os.clock() - lastThrow < 0.35 then return end
	charging, chargeStart = true, os.clock()
	Remotes.PropCharge:FireServer()
	gui.Enabled = true
end

-- direção do arremesso. Alguém no centro da tela = reto nele. Senão, para onde a câmera olha, mas ERGUIDO (LOB): a câmera em terceira
-- pessoa olha sempre um pouco para baixo e, sem isso, o objeto bateria no chão ali perto e a força não faria diferença.
local LOB = math.rad(18)
local function aim(char: Model, root: BasePart, cam: Camera): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	params.RespectCanCollide = true
	local from, look = cam.CFrame.Position, cam.CFrame.LookVector
	for _, hit in { workspace:Raycast(from, look * 150, params) or false, workspace:Spherecast(from, 1.5, look * 150, params) or false } do
		local m = hit and hit.Instance:FindFirstAncestorOfClass("Model")
		local body = m and m:FindFirstChildOfClass("Humanoid") and m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if body then
			local d = body.Position - root.Position
			if d.Magnitude > 2 then return d.Unit end
		end
	end
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = flat.Magnitude > 0.05 and flat.Unit or root.CFrame.LookVector
	local pitch = math.clamp(math.asin(math.clamp(look.Y, -1, 1)) + LOB, math.rad(-30), math.rad(45))
	if pitch > 0 and look.Y < 0 then pitch = 0 end -- olhando para baixo normal: sai reto
	return flat * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)
end

function PropController.Throw()
	local now = os.clock()
	if now - lastThrow < 0.35 then return end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = workspace.CurrentCamera
	if not char or not root or not cam then return end
	lastThrow = now
	local d = aim(char, root, cam)
	-- vira o corpo para o lado do arremesso
	local flat = Vector3.new(d.X, 0, d.Z)
	if flat.Magnitude > 0.05 then root.CFrame = CFrame.lookAt(root.Position, root.Position + flat) end
	Remotes.PropThrow:FireServer(d.Unit)
end

-- soltou o botão: arremessa com a força acumulada
function PropController.Release()
	if not charging then return end
	charging = false
	gui.Enabled = false
	PropController.Throw()
end

function PropController.Drop()
	charging = false
	gui.Enabled = false
	Remotes.PropDrop:FireServer()
end

RunService.RenderStepped:Connect(function()
	if not charging then return end
	if not PropController.IsCarrying() then -- soltou/foi atordoado/o objeto acabou
		charging = false
		gui.Enabled = false
		return
	end
	local f = math.clamp((os.clock() - chargeStart) / Props.ChargeTime, 0, 1)
	fill.Size = UDim2.fromScale(f, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 235, 150):Lerp(Color3.fromRGB(255, 90, 40), f)
	if f >= 1 then
		label.Text = "FORÇA MÁXIMA"
		bs.Transparency = 0.2 + 0.3 * math.abs(math.sin(os.clock() * 14))
	else
		label.Text = "FORÇA"
		bs.Transparency = 0.6
	end
end)

return PropController
