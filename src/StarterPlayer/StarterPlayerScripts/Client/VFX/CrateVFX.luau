-- Caixas de suprimentos (só apresentação; o servidor decide tudo em Loot/LootService). A caixa é um modelo real no Workspace.LootItems
-- (Kind = "Crate"); aqui o cliente desenha:
--   * uma barra de progresso acima da caixa enquanto alguém segura F (evento CrateChannel: Active, Seconds, Reason); vira vermelha
--     se a abertura é cancelada por dano;
--   * ao abrir (evento CrateOpened): brilho dourado, fagulhas e o som de baú (a tampa é animada pelo servidor).
-- Nada aqui decide coleta nem conteúdo.
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local K = require(script.Parent.VFXKit)
local P = K.preset
local Settings = require(script.Parent.Parent.Settings)
local AudioManager = require(script.Parent.Parent.Audio.AudioManager)

local CrateVFX = {}

local GOLD = Color3.fromRGB(255, 205, 90)
local RED = Color3.fromRGB(235, 70, 70)
local BAR_OFFSET = 5.4 -- altura da barra acima do centro da caixa (o ícone fica em 3,4)

local bars = {} :: { [Instance]: { Gui: BillboardGui, Fill: Frame, Tween: Tween? } } -- por caixa

local function removeBar(crate: Instance, delay: number?)
	local b = bars[crate]
	if not b then return end
	bars[crate] = nil
	if b.Tween then b.Tween:Cancel() end
	Debris:AddItem(b.Gui, delay or 0)
end

local function startBar(crate: Instance, seconds: number)
	removeBar(crate)
	local base = crate:FindFirstChild("Body")
	if not (base and base:IsA("BasePart")) then return end
	local gui = Instance.new("BillboardGui")
	gui.Name = "CrateBar"
	gui.Size = UDim2.fromOffset(96, 12)
	gui.StudsOffset = Vector3.new(0, BAR_OFFSET, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 90
	gui.Adornee = base
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
	back.BackgroundTransparency = 0.2
	back.BorderSizePixel = 0
	back.Parent = gui
	local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0.5, 0); bc.Parent = back
	local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(255, 255, 255); st.Transparency = 0.6; st.Thickness = 1; st.Parent = back
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = GOLD
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0.5, 0); fc.Parent = fill
	gui.Parent = base
	local tween = TweenService:Create(fill, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
	tween:Play()
	bars[crate] = { Gui = gui, Fill = fill, Tween = tween }
end

local function burst(position: Vector3)
	local high = Settings.EffectsQuality == "High"
	local q = high and 1 or 0.5
	local anchor = Instance.new("Part")
	anchor.Anchored, anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow = true, false, false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position + Vector3.new(0, 1.8, 0)
	anchor.Parent = Workspace
	local att = Instance.new("Attachment")
	att.Parent = anchor
	local rgb = K.rgb(GOLD.R * 255, GOLD.G * 255, GOLD.B * 255)
	local flare = K.emitter(att, P.Flare, { Color = rgb, Size = K.pop(2, 9, 0, 0.25), Lifetime = NumberRange.new(0.55), Brightness = 3 })
	local specks = K.emitter(att, P.HotSpecks, { Color = rgb, Size = K.scaleSize(P.HotSpecks.Size, 0.9), Brightness = 70,
		Speed = NumberRange.new(5, 13), Lifetime = NumberRange.new(0.6, 1.3), Acceleration = Vector3.new(0, 4, 0), Drag = 2.5 })
	flare:Emit(1)
	specks:Emit(math.max(1, math.round(22 * q)))
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range, light.Shadows = GOLD, 3, 16, false
	light.Parent = anchor
	TweenService:Create(light, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	Debris:AddItem(anchor, 2.5)
end

local function onFeedback(kind: string, d)
	if type(d) ~= "table" then return end
	if kind == "CrateChannel" then
		local crate = d.Crate
		if typeof(crate) ~= "Instance" then return end
		if d.Active then
			startBar(crate, tonumber(d.Seconds) or 1.2)
		else
			local b = bars[crate]
			if b and d.Reason == "Damaged" then
				if b.Tween then b.Tween:Cancel() end
				b.Fill.BackgroundColor3 = RED
				b.Fill.Size = UDim2.fromScale(1, 1)
				removeBar(crate, 0.45)
			else
				removeBar(crate, d.Reason == "Done" and 0.15 or 0)
			end
		end
	elseif kind == "CrateOpened" then
		if typeof(d.Crate) == "Instance" then removeBar(d.Crate, 0.1) end
		if typeof(d.Position) == "Vector3" then
			burst(d.Position)
			pcall(AudioManager.Play, "LootOpened", d.Position)
		end
	end
end

task.spawn(function()
	local remote = RS:WaitForChild("Remotes"):WaitForChild("CombatFeedback")
	remote.OnClientEvent:Connect(function(kind, data)
		if kind == "CrateChannel" or kind == "CrateOpened" then
			local ok, err = pcall(onFeedback, kind, data)
			if not ok then warn("[CrateVFX] " .. kind .. ": " .. tostring(err)) end
		end
	end)
end)

return CrateVFX
