-- Quem foi eliminado escolhe: ASSISTIR quem o eliminou (e trocar de alvo com ◀ ▶) ou SAIR DA PARTIDA.
-- O servidor (Server.Match.EliminationService) decide o alvo e carrega o mundo em volta dele (ReplicationFocus, por causa do
-- StreamingEnabled); aqui só se mostra a escolha e se aponta a câmera. Fases: Eliminated (escolha), Spectating, Left, None.
-- Bots entram como qualquer jogador (são jogadores falsos, sem marca).
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local UIKit = require(script.Parent.Parent.UI.UIKit)
local Settings = require(script.Parent.Parent.Settings)
local make, Colors = UIKit.make, UIKit.Colors

local player = Players.LocalPlayer
local Remotes = RS:WaitForChild("Remotes")
local SpectateRemote = Remotes:WaitForChild("Spectate")
local LeaveRemote = Remotes:WaitForChild("LeaveMatch")
local StateRemote = Remotes:WaitForChild("SpectateState")

local SpectateController = {}

local gui = UIKit.screenGui(player, "SpectateUI", 6, 900, 600, 0.7, 1.25)
gui.IgnoreGuiInset = true
gui.Enabled = false

local TOUCH = Settings.IsTouch
local BTN_H = TOUCH and 48 or 40

local function button(parent: Instance, text: string, color: Color3, size: UDim2, pos: UDim2?, anchor: Vector2?): TextButton
	local b = make("TextButton", { Size = size, Position = pos or UDim2.new(), AnchorPoint = anchor or Vector2.zero, BackgroundColor3 = color, Font = Enum.Font.GothamBold,
		TextSize = 15, TextColor3 = Colors.Text, Text = text, AutoButtonColor = true, BorderSizePixel = 0 }, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
	return b
end

local function label(parent: Instance, text: string, size: number, color: Color3, props: { [string]: any }?): TextLabel
	local l = make("TextLabel", { BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = size, TextColor3 = color, Text = text, TextWrapped = true }, parent)
	if props then for k, v in props do (l :: any)[k] = v end end
	return l
end

-- 1) escolha logo depois de morrer -------------------------------------------------------------------------------------
local card = make("Frame", { Name = "EliminatedCard", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.7), Size = UDim2.fromOffset(440, 200),
	BackgroundColor3 = Colors.PanelDark, BackgroundTransparency = 0.12, BorderSizePixel = 0, Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 14) }, card)
make("UIStroke", { Color = Color3.fromRGB(255, 90, 90), Thickness = 2 }, card)
label(card, "VOCÊ FOI ELIMINADO", 24, Color3.fromRGB(255, 110, 110), { Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 30), Font = Enum.Font.GothamBlack })
local byLabel = label(card, "", 16, Colors.Text, { Position = UDim2.fromOffset(16, 48), Size = UDim2.new(1, -32, 0, 44) })
local watchKiller = button(card, "Assistir", Color3.fromRGB(40, 100, 160), UDim2.new(1, -32, 0, BTN_H), UDim2.fromOffset(16, 100))
local leaveA = button(card, "Sair da partida", Color3.fromRGB(110, 50, 50), UDim2.new(1, -32, 0, BTN_H), UDim2.fromOffset(16, 100 + BTN_H + 8))
card.Size = UDim2.fromOffset(440, 100 + BTN_H * 2 + 8 + 16)

-- 2) assistindo ---------------------------------------------------------------------------------------------------------
local bar = make("Frame", { Name = "SpectateBar", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(560, 96),
	BackgroundColor3 = Colors.PanelDark, BackgroundTransparency = 0.15, BorderSizePixel = 0, Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 12) }, bar)
make("UIStroke", { Color = Colors.Accent, Thickness = 2, Transparency = 0.2 }, bar)
local watching = label(bar, "", 18, Colors.Text, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 26) })
local prevB = button(bar, "◀", Color3.fromRGB(50, 50, 70), UDim2.fromOffset(52, BTN_H), UDim2.fromOffset(12, 40))
local nextB = button(bar, "▶", Color3.fromRGB(50, 50, 70), UDim2.fromOffset(52, BTN_H), UDim2.fromOffset(70, 40))
local killerB = button(bar, "Quem me eliminou", Color3.fromRGB(40, 100, 160), UDim2.fromOffset(190, BTN_H), UDim2.fromOffset(134, 40))
local leaveB = button(bar, "Sair da partida", Color3.fromRGB(110, 50, 50), UDim2.fromOffset(150, BTN_H), UDim2.new(1, -162, 0, 40))
bar.Size = UDim2.fromOffset(560, 40 + BTN_H + 12)

-- 3) saiu (sem lobby ainda: espera o fim da partida) -----------------------------------------------------------------------
local banner = make("Frame", { Name = "LeftBanner", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.fromOffset(460, 84),
	BackgroundColor3 = Colors.PanelDark, BackgroundTransparency = 0.12, BorderSizePixel = 0, Visible = false }, gui)
make("UICorner", { CornerRadius = UDim.new(0, 12) }, banner)
make("UIStroke", { Color = Colors.Accent, Thickness = 2, Transparency = 0.3 }, banner)
local bannerText = label(banner, "Você saiu da partida. Aguarde a próxima.", 16, Colors.Text, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 34) })
local watchAgain = button(banner, "Assistir de novo", Color3.fromRGB(40, 100, 160), UDim2.fromOffset(180, 36), UDim2.fromOffset(12, 42))

-- estado ---------------------------------------------------------------------------------------------------------------------
local state: any = { Phase = "None" }
local cardToken = 0
local subject: Humanoid? = nil -- humanoide que a câmera está seguindo (para devolver a câmera ao sair)

local function powerName(id: string?): string?
	if not id then return nil end
	local def = PowerRegistry.Get(id)
	return def and def.Name or nil
end

local function apply()
	local phase = state.Phase
	bar.Visible = phase == "Spectating"
	banner.Visible = phase == "Left"
	if phase ~= "Eliminated" then
		cardToken += 1
		card.Visible = false
	end
	gui.Enabled = phase == "Eliminated" or phase == "Spectating" or phase == "Left"

	if phase == "Eliminated" then
		local who = state.KillerName
		if who then
			local pw = powerName(state.PowerId)
			byLabel.Text = ("Eliminado por %s%s"):format(who, pw and (" com " .. pw) or "")
			watchKiller.Text = "Assistir " .. who
		else
			byLabel.Text = ("Eliminado %s"):format(state.Cause or "pelo ambiente")
			watchKiller.Text = "Assistir outro jogador"
		end
		-- deixa ver o próprio tombo (o corpo cai) antes de abrir a escolha
		cardToken += 1
		local token = cardToken
		task.delay(1.4, function()
			if token == cardToken and state.Phase == "Eliminated" then card.Visible = true end
		end)
	elseif phase == "Spectating" then
		watching.Text = ("Assistindo: %s   •   Vivos: %d"):format(state.TargetName or "…", state.Alive or 0)
		local showKiller = state.KillerName ~= nil and state.KillerAlive == true and state.KillerName ~= state.TargetName
		killerB.Visible = showKiller
		killerB.Text = "Voltar a " .. tostring(state.KillerName)
	elseif phase == "Left" then
		bannerText.Text = state.CanTeleport and "Saindo da partida…" or "Você saiu da partida. Aguarde a próxima começar."
	end
end

StateRemote.OnClientEvent:Connect(function(s)
	if type(s) ~= "table" then return end
	state = s
	apply()
end)

watchKiller.Activated:Connect(function() SpectateRemote:FireServer("Killer") end)
watchAgain.Activated:Connect(function() SpectateRemote:FireServer("Next") end)
prevB.Activated:Connect(function() SpectateRemote:FireServer("Prev") end)
nextB.Activated:Connect(function() SpectateRemote:FireServer("Next") end)
killerB.Activated:Connect(function() SpectateRemote:FireServer("Killer") end)
leaveA.Activated:Connect(function() LeaveRemote:FireServer() end)
leaveB.Activated:Connect(function() LeaveRemote:FireServer() end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or state.Phase ~= "Spectating" then return end
	local k = input.KeyCode
	if k == Enum.KeyCode.Right or k == Enum.KeyCode.DPadRight then
		SpectateRemote:FireServer("Next")
	elseif k == Enum.KeyCode.Left or k == Enum.KeyCode.DPadLeft then
		SpectateRemote:FireServer("Prev")
	end
end)

-- câmera: segue o humanoide do alvo (o servidor já pôs o foco de replicação nele; pode levar um instante para o modelo chegar)
local lastCheck = 0
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now - lastCheck < 0.1 then return end
	lastCheck = now
	local cam = Workspace.CurrentCamera
	if not cam then return end
	if state.Phase == "Spectating" and state.TargetName then
		local model = Workspace:FindFirstChild(state.TargetName)
		local hum = model and model:FindFirstChildOfClass("Humanoid")
		if hum then
			if cam.CameraSubject ~= hum then cam.CameraSubject = hum end
			subject = hum
		end
	elseif subject then
		subject = nil
		local own = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if own then cam.CameraSubject = own end
	end
end)

return SpectateController
