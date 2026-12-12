-- Feedback de combate para o jogador local: marcador de acerto, direção do dano, efeitos de status,
-- barra de conjuração, aviso de vida baixa e confirmação de eliminação. Só apresentação.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Clock = require(RS.Shared.Utilities.Clock)
local UIKit = require(script.Parent.UIKit)
local Remotes = RS:WaitForChild("Remotes")
local make = UIKit.make

local player = Players.LocalPlayer

local gui = make("ScreenGui", { Name = "CombatFeedbackUI", ResetOnSpawn = false, DisplayOrder = 9, IgnoreGuiInset = true,
	ScreenInsets = Enum.ScreenInsets.None }, player:WaitForChild("PlayerGui")) -- (sem margem de área segura: a vinheta cobre a tela inteira, no celular com entalhe também)

local CombatFeedbackUI = {}

-- Vinheta de vida baixa (4 bordas com degradê) -----------------------------------------------------
local vignette = make("Folder", { Name = "Vignette" }, gui)
local edges = {}
local function edge(pos, size, rotation)
	local f = make("Frame", { Position = pos, Size = size, BackgroundColor3 = Color3.fromRGB(200, 0, 0), BorderSizePixel = 0, BackgroundTransparency = 1, Active = false }, vignette)
	make("UIGradient", { Rotation = rotation, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }, f)
	table.insert(edges, f)
end
edge(UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.18), 90)
edge(UDim2.fromScale(0, 0.82), UDim2.fromScale(1, 0.18), 270)
edge(UDim2.fromScale(0, 0), UDim2.fromScale(0.12, 1), 0)
edge(UDim2.fromScale(0.88, 0), UDim2.fromScale(0.12, 1), 180)

-- Marcador de acerto ------------------------------------------------------------------------------------
local marker = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(34, 34),
	BackgroundTransparency = 1, Visible = false }, gui)
local markerLines = {}
for i = 1, 4 do
	local f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(12, 3), BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0, Rotation = i % 2 == 0 and 45 or -45 }, marker)
	f.Position = UDim2.new(0.5, (i <= 2 and -9 or 9), 0.5, (i % 2 == 0 and -9 or 9))
	if i == 3 or i == 4 then f.Rotation = (i == 3) and 45 or -45 end
	table.insert(markerLines, f)
end
local markerId = 0
function CombatFeedbackUI.HitMarker(kill: boolean)
	markerId += 1
	local mine = markerId
	marker.Visible = true
	for _, l in markerLines do l.BackgroundColor3 = kill and Color3.fromRGB(255, 70, 70) or Color3.new(1, 1, 1) end
	task.delay(kill and 0.35 or 0.14, function()
		if markerId == mine then marker.Visible = false end
	end)
end

-- Indicadores de direção do dano (reaproveitados) ---------------------------------------------------------
local indicators = {}
for i = 1, 4 do
	local f = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(8, 36), BackgroundColor3 = Color3.fromRGB(255, 50, 50),
		BorderSizePixel = 0, Visible = false }, gui)
	indicators[i] = { frame = f, untilT = 0 }
end

function CombatFeedbackUI.DamageFrom(fromPos: Vector3?)
	if not fromPos then return end
	local cam = workspace.CurrentCamera
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not cam or not root then return end
	local rel = cam.CFrame:VectorToObjectSpace(fromPos - root.Position)
	local angle = math.atan2(rel.X, -rel.Z)
	local slot = indicators[1]
	for _, ind in indicators do
		if ind.untilT < slot.untilT then slot = ind end
	end
	slot.untilT = os.clock() + 1.0
	slot.angle = angle
	slot.frame.Visible = true
end

-- Status do jogador (badges) ---------------------------------------------------------------------------------
local hudGui = UIKit.screenGui(player, "CombatStatusUI", 9, 900, 600, 0.6, 1.3)
local statusRow = make("Frame", { Name = "StatusRow", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -158), Size = UDim2.fromOffset(330, 24),
	BackgroundTransparency = 1 }, hudGui)
make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6) }, statusRow)
local badges = {}
local STATUS_STYLE = {
	Root = { "PRESO", Color3.fromRGB(150, 220, 255) }, Stun = { "ATORDOADO", Color3.fromRGB(255, 220, 90) },
	Slow = { "LENTO", Color3.fromRGB(180, 160, 255) }, Shield = { "ESCUDO", Color3.fromRGB(90, 230, 130) },
	Reflect = { "REFLEXÃO", Color3.fromRGB(255, 220, 90) },
}

local function addBadge(kind: string, duration: number)
	local style = STATUS_STYLE[kind]
	if not style then return end
	local b = badges[kind]
	if not b then
		local label = make("TextLabel", { Size = UDim2.fromOffset(86, 22), BackgroundColor3 = style[2], BackgroundTransparency = 0.25,
			Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = Color3.new(0, 0, 0), Text = "" }, statusRow)
		make("UICorner", { CornerRadius = UDim.new(0, 5) }, label)
		b = { label = label }
		badges[kind] = b
	end
	b.untilT = Clock.Now() + duration
	b.name = style[1]
end

local function removeBadge(kind: string)
	local b = badges[kind]
	if b then b.untilT = 0 end
end

-- Barra de conjuração ------------------------------------------------------------------------------------------
local castBack = make("Frame", { Name = "CastBar", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -188), Size = UDim2.fromOffset(200, 10),
	BackgroundColor3 = Color3.fromRGB(20, 20, 25), BorderSizePixel = 0, Visible = false }, hudGui)
make("UICorner", { CornerRadius = UDim.new(0, 4) }, castBack)
local castFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.fromRGB(255, 200, 80), BorderSizePixel = 0 }, castBack)
make("UICorner", { CornerRadius = UDim.new(0, 4) }, castFill)
local casting = nil -- { start, duration }

-- Confirmação de eliminação ---------------------------------------------------------------------------------------
local killLabel = make("TextLabel", { Name = "KillConfirm", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.22), Size = UDim2.fromOffset(360, 36),
	BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextSize = 26, TextColor3 = Color3.fromRGB(255, 90, 90), TextStrokeTransparency = 0.3,
	Text = "", Visible = false }, gui)
local killId = 0

-- Eventos -----------------------------------------------------------------------------------------------------------
local function ownModel(model: Instance?): boolean
	return model ~= nil and model == player.Character
end

Remotes:WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if type(kind) ~= "string" or type(data) ~= "table" then return end
	if kind == "HitConfirm" then
		CombatFeedbackUI.HitMarker(data.Kill == true)
	elseif kind == "DamageTaken" then
		CombatFeedbackUI.DamageFrom(data.From)
	elseif kind == "Control" and ownModel(data.Model) then
		addBadge(data.Kind, tonumber(data.Duration) or 1)
	elseif kind == "Shield" and ownModel(data.Model) then
		addBadge("Shield", tonumber(data.Duration) or 3)
	elseif kind == "ShieldBreak" and ownModel(data.Model) then
		removeBadge("Shield")
	elseif kind == "ReflectStart" and ownModel(data.Model) then
		addBadge("Reflect", tonumber(data.Duration) or 1.5)
	elseif kind == "CastStart" and ownModel(data.Model) then
		casting = { start = Clock.Now(), duration = math.max(0.05, tonumber(data.CastTime) or 0.3) }
		castFill.BackgroundColor3 = Color3.fromRGB(255, 200, 80)
		castBack.Visible = true
	elseif kind == "CastInterrupted" and ownModel(data.Model) then
		casting = nil
		castFill.BackgroundColor3 = Color3.fromRGB(255, 70, 70)
		castFill.Size = UDim2.fromScale(1, 1)
		task.delay(0.25, function() if not casting then castBack.Visible = false end end)
	elseif kind == "Elimination" and data.Killer == player.Name and data.Victim then
		killId += 1
		local mine = killId
		killLabel.Text = "ELIMINOU " .. tostring(data.Victim)
		killLabel.Visible = true
		task.delay(2.5, function() if killId == mine then killLabel.Visible = false end end)
	end
end)

-- Atualização leve por frame (só quando há algo ativo) ---------------------------------------------------------
RunService.RenderStepped:Connect(function()
	local nowC = os.clock()
	local now = Clock.Now()

	-- vida baixa
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local frac = hum and hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 1
	local alpha = 1
	if hum and hum.Health > 0 and frac < 0.3 then
		alpha = 1 - (0.5 + 0.25 * math.sin(nowC * 6)) * (1 - frac / 0.3)
	end
	for _, e in edges do e.BackgroundTransparency = alpha end

	-- indicadores de dano
	local cam = workspace.CurrentCamera
	for _, ind in indicators do
		if ind.frame.Visible then
			if nowC >= ind.untilT then
				ind.frame.Visible = false
			else
				local v = cam.ViewportSize
				local r = math.min(v.X, v.Y) * 0.22
				ind.frame.Position = UDim2.fromOffset(v.X / 2 + math.sin(ind.angle) * r, v.Y / 2 - math.cos(ind.angle) * r)
				ind.frame.Rotation = math.deg(ind.angle)
				ind.frame.BackgroundTransparency = math.clamp(1 - (ind.untilT - nowC), 0, 1) * 0.8
			end
		end
	end

	-- badges
	for kind, b in badges do
		local remaining = b.untilT - now
		if remaining > 0 then
			b.label.Visible = true
			b.label.Text = ("%s %.1f"):format(b.name, remaining)
		else
			b.label.Visible = false
		end
	end

	-- conjuração
	if casting then
		local t = (now - casting.start) / casting.duration
		castFill.Size = UDim2.fromScale(math.clamp(t, 0, 1), 1)
		if t >= 1.05 then
			casting = nil
			castBack.Visible = false
		end
	end
end)


-- toque: status e barra de conjuração centralizados, mas nunca por baixo dos botões (arco à direita, maior nos tablets)
do
	local okS, Settings = pcall(require, script.Parent.Parent:FindFirstChild("Settings"))
	local okT, TouchStyle = pcall(require, script.Parent:FindFirstChild("TouchStyle"))
	if okS and Settings and Settings.IsTouch and okT and TouchStyle then
		local function place()
			local W = hudGui.AbsoluteSize.X
			if W <= 0 then return end
			local left = math.huge
			for _, spot in TouchStyle.Layout() do left = math.min(left, spot.c.X - spot.r) end
			for _, f in { statusRow, castBack } do
				local cx = math.min(W / 2, left - 10 - f.AbsoluteSize.X / 2)
				f.Position = UDim2.new(cx / W, 0, f.Position.Y.Scale, f.Position.Y.Offset)
			end
		end
		hudGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() task.defer(place) end)
		task.delay(1, place)
		task.delay(4, place) -- depois que o botão de pulo do Roblox existe
		local pg = player:WaitForChild("PlayerGui")
		pg.DescendantAdded:Connect(function(d) if d.Name == "JumpButton" then task.delay(0.5, place) end end)
	end
end
return CombatFeedbackUI
