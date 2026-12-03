-- Durante a PREPARAÇÃO de um poder com animação própria, o personagem do jogador local vira para a direção que o
-- servidor vai usar no lançamento (a mesma enviada em CastStart). Assim o braço aponta para onde o projétil realmente
-- sai e a animação não "mente" sobre a direção. Só roda se o personagem gira sozinho (AutoRotate): quem está com a mira
-- travada (Ctrl / botão MIRA) já olha para a câmera e não é tocado. Termina com a preparação, interrupção ou morte.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local CastAnimations = require(RS.Shared.Config.CastAnimations)

local player = Players.LocalPlayer
local TURN_RATE = 18 -- quanto mais alto, mais rápido vira
local active: { conn: RBXScriptConnection, hum: Humanoid }? = nil

local function stop()
	if not active then return end
	active.conn:Disconnect()
	if active.hum.Parent then active.hum.AutoRotate = true end
	active = nil
end

local function start(d: any)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root or hum.Health <= 0 or not hum.AutoRotate then return end
	local flat = Vector3.new(d.Dir.X, 0, d.Dir.Z)
	if flat.Magnitude < 0.1 then return end
	local target = CFrame.lookAt(Vector3.zero, flat)
	stop()
	hum.AutoRotate = false
	local untilT = os.clock() + math.max(tonumber(d.CastTime) or 0.4, 0.1) + 0.12
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		if os.clock() >= untilT or hum.Health <= 0 or not root.Parent then
			stop()
			return
		end
		-- o Shift Lock (Ctrl / botão MIRA) foi ligado no meio do preparo: ele passa a girar o corpo, então cedemos a rotação
		-- sem mexer no AutoRotate (o SmoothShiftLock cuida dele). Assim os dois nunca giram o personagem ao mesmo tempo.
		if player:GetAttribute("ShiftLocked") == true and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			conn:Disconnect()
			active = nil
			return
		end
		local cur = root.CFrame.Rotation
		root.CFrame = CFrame.new(root.Position) * cur:Lerp(target, math.clamp(dt * TURN_RATE, 0, 1))
	end)
	active = { conn = conn, hum = hum }
end

RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if type(kind) ~= "string" or type(data) ~= "table" or data.Model ~= player.Character then return end
	if kind == "CastStart" then
		if CastAnimations[data.PowerId] and typeof(data.Dir) == "Vector3" then start(data) end
	elseif kind == "CastInterrupted" then
		stop()
	end
end)

player.CharacterRemoving:Connect(stop)

return {}
