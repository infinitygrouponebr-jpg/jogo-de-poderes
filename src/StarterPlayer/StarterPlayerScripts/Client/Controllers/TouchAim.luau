-- Mira no TOQUE = o MESMO sistema do Ctrl do PC (SmoothShiftLock do combate/parkour):
--   botão MIRA (TouchControls, acima do AGACHAR) liga/desliga a trava de câmera no ombro;
--   travado: o personagem olha para onde a câmera olha e o poder vai para o CENTRO da tela (retícula no meio);
--   destravado: tocar no poder mira sozinho no inimigo mais provável (perto e à frente da câmera).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local StateController = require(script.Parent.StateController)
local CastController = require(script.Parent.CastController)
local Settings = require(script.Parent.Parent:WaitForChild("Settings"))

local player = Players.LocalPlayer
local TouchAim = {}

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return f.Magnitude > 1e-3 and f.Unit or Vector3.zero
end

local function locked(): boolean
	return player:GetAttribute("ShiftLocked") == true
end

local function autoAim(range: number): Vector3?
	local c = player.Character
	local root = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then return nil end
	local camF = flat(workspace.CurrentCamera.CFrame.LookVector)
	local best, bestScore = nil, math.huge
	local function consider(model: Instance?)
		if not model or model == c then return end
		local hum = model:FindFirstChildOfClass("Humanoid")
		local r = model:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hum or not r or hum.Health <= 0 then return end
		local to = r.Position - root.Position
		local dist = to.Magnitude
		if dist > range or dist < 0.5 then return end
		local score = dist * (1 + (1 - camF:Dot(flat(to))) * 0.9)
		if score < bestScore then best, bestScore = r, score end
	end
	for _, p in Players:GetPlayers() do if p ~= player then consider(p.Character) end end
	for _, m in CollectionService:GetTagged("CombatDummy") do consider(m) end
	if not best then return nil end
	local d = best.Position - (root.Position + Vector3.new(0, 1.5, 0))
	return d.Magnitude > 0.1 and d.Unit or nil
end

function TouchAim.Attach(btn: GuiButton, slot: number)
	btn.InputBegan:Connect(function(io)
		if io.UserInputType ~= Enum.UserInputType.Touch then return end
		if locked() then
			CastController.Cast(slot) -- centro da tela, igual ao PC com Ctrl
			return
		end
		local s = StateController.Slots[slot]
		local def = s and PowerRegistry.Get(s.Id)
		local range = def and def.Stats and def.Stats.Range or 60
		CastController.Cast(slot, autoAim(range))
	end)
end

-- retícula no centro da tela enquanto a mira está travada (no PC o cursor travado já faz isso)
do
	local gui = Instance.new("ScreenGui")
	gui.Name = "AimReticle"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.Enabled = false
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BackgroundColor3 = Color3.new(1, 1, 1)
	local dc = Instance.new("UICorner"); dc.CornerRadius = UDim.new(0.5, 0); dc.Parent = dot
	local ds = Instance.new("UIStroke"); ds.Thickness = 1.5; ds.Color = Color3.new(0, 0, 0); ds.Transparency = 0.3; ds.Parent = dot
	dot.Parent = gui
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(26, 26)
	ring.BackgroundTransparency = 1
	local rc = Instance.new("UICorner"); rc.CornerRadius = UDim.new(0.5, 0); rc.Parent = ring
	local rs = Instance.new("UIStroke"); rs.Thickness = 2; rs.Color = Color3.new(1, 1, 1); rs.Transparency = 0.25; rs.Parent = ring
	ring.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	local function refresh()
		gui.Enabled = locked() and Settings.IsTouch == true
	end
	player:GetAttributeChangedSignal("ShiftLocked"):Connect(refresh)
	refresh()
end

return TouchAim
