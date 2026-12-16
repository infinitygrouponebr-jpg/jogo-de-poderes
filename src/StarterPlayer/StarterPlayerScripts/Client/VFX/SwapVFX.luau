-- Visual do poder Troca (só apresentação; o servidor decide tudo).
--   Mark(d)    : marca girando sobre o alvo (jogador ou objeto), vista por todos, por d.Duration s
--   MarkEnd(d) : tira a marca daquele conjurador
--   Done(d)    : clarão turquesa nos dois pontos + faixa ligando os dois (com camada escura de contraste, estilo do pack)
-- SwapVFX.LocalMark() devolve o alvo marcado pelo jogador local (para o ícone do botão).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RS = game:GetService("ReplicatedStorage")
local Icons = require(RS.Shared.Config.Icons)
local K = require(script.Parent.VFXKit)

local SwapVFX = {}

local TEAL = Color3.fromRGB(32, 224, 208)
local marks: { [Instance]: { Gui: BillboardGui, Target: Instance, Conn: RBXScriptConnection? } } = {} -- [modelo do conjurador]

local function adorneeOf(target: Instance): BasePart?
	if target:IsA("BasePart") then return target end
	if target:IsA("Model") then
		return (target:FindFirstChild("Head") or target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart) :: BasePart?
	end
	return nil
end

local function removeMark(caster: Instance)
	local m = marks[caster]
	if not m then return end
	marks[caster] = nil
	if m.Conn then m.Conn:Disconnect() end
	if m.Gui.Parent then
		local img = m.Gui:FindFirstChildOfClass("ImageLabel")
		if img then TweenService:Create(img, TweenInfo.new(0.15), { ImageTransparency = 1, Size = UDim2.fromScale(1.6, 1.6) }):Play() end
		Debris:AddItem(m.Gui, 0.2)
	end
end

function SwapVFX.Mark(d, folder: Instance)
	local caster, target = d.Caster, d.Target
	if typeof(caster) ~= "Instance" or typeof(target) ~= "Instance" then return end
	removeMark(caster)
	local adornee = adorneeOf(target)
	if not adornee then return end
	local isObject = target:IsA("BasePart")
	local size = isObject and math.clamp(math.max(target.Size.X, target.Size.Z) * 0.9, 3, 9) or 3.2
	local gui = Instance.new("BillboardGui")
	gui.Name = "SwapMark"
	gui.Adornee = adornee
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromScale(size, size)
	gui.StudsOffsetWorldSpace = isObject and Vector3.new(0, target.Size.Y * 0.5 + 1.5, 0) or Vector3.new(0, 2.4, 0)
	gui.MaxDistance = 220
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(0.2, 0.2)
	img.Image = Icons.Get("SwapMark")
	img.ImageTransparency = 0.1
	img.Parent = gui
	gui.Parent = folder
	TweenService:Create(img, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(1, 1) }):Play()

	local duration = tonumber(d.Duration) or 4
	local t0 = os.clock()
	local rec = { Gui = gui, Target = target, Conn = nil }
	rec.Conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		img.Rotation = (t * 120) % 360
		-- pisca no último segundo (a marca vai vencer)
		local left = duration - t
		img.ImageTransparency = if left < 1 then 0.1 + 0.5 * (0.5 + 0.5 * math.sin(t * 25)) else 0.1
		if left <= 0 or not adornee.Parent then removeMark(caster) end
	end)
	marks[caster] = rec
end

function SwapVFX.MarkEnd(d)
	if typeof(d.Caster) == "Instance" then removeMark(d.Caster) end
end

-- alvo marcado pelo jogador local (ou nil)
function SwapVFX.LocalMark(): Instance?
	local char = Players.LocalPlayer.Character
	local m = char and marks[char]
	return m and m.Target or nil
end

-- ícone do botão do poder: marcar / confirmar a troca / trocar os dois (mirando outro personagem com a marca num personagem)
local UserInputService = game:GetService("UserInputService")
function SwapVFX.ButtonIconKey(): string
	local target = SwapVFX.LocalMark()
	if not target then return "PowerSwap" end
	if target:IsA("Model") then
		local cam = workspace.CurrentCamera
		local char = Players.LocalPlayer.Character
		if cam and char then
			local vp = cam.ViewportSize
			local loc = (UserInputService.TouchEnabled and not UserInputService.MouseEnabled) and Vector2.new(vp.X / 2, vp.Y / 2)
				or UserInputService:GetMouseLocation()
			local ray = cam:ViewportPointToRay(loc.X, loc.Y)
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { char }
			local hit = workspace:Spherecast(ray.Origin, 1.2, ray.Direction * 200, params)
			local m = hit and hit.Instance:FindFirstAncestorOfClass("Model")
			if m and m ~= target and m:FindFirstChildOfClass("Humanoid") then return "PowerSwapPair" end
		end
	end
	return "PowerSwapConfirm"
end

local function flash(position: Vector3, folder: Instance, quality: string)
	local holder, att = K.anchor(position, folder)
	local dens = quality == "Low" and 0.5 or 1
	local ink = K.emitter(att, K.preset.InkWind, { Size = K.easeOut(1, 9, 1), ZOffset = 0.4 })
	local ring = K.emitter(att, K.preset.Ring, { Color = K.rgb(32, 224, 208), Size = K.easeOut(0, 9, 0.5), Lifetime = NumberRange.new(0.45) })
	local ring2 = K.emitter(att, K.preset.Ring, { Color = K.rgb(0, 0, 0), LightEmission = 0, Size = K.easeOut(0, 8, 0.5), Lifetime = NumberRange.new(0.45), ZOffset = 0.95 })
	local core = K.emitter(att, K.preset.Charge, { Color = K.rgb(150, 255, 245), Size = K.ns(0, 6, 1, 1), Lifetime = NumberRange.new(0.25) })
	local streaks = K.emitter(att, K.preset.Streaks, { Color = K.rgb(32, 224, 208), Brightness = 4, Speed = NumberRange.new(30, 60) })
	ring.EmissionDirection = Enum.NormalId.Top
	ring2.EmissionDirection = Enum.NormalId.Top
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = TEAL, 16, 4
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(0.4), { Brightness = 0 }):Play()
	K.burst(holder, { [ink] = 3, [ring] = 1, [ring2] = 1, [core] = 2, [streaks] = 10 }, 1.6, dens)
end

function SwapVFX.Done(d, folder: Instance, quality: string)
	local from, to = d.From, d.To
	if typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then return end
	flash(from, folder, quality)
	flash(to, folder, quality)
	-- faixa entre os dois pontos (brilho turquesa por cima de uma linha escura)
	local len = (to - from).Magnitude
	if len < 0.5 then return end
	local mid = (from + to) / 2
	for i, spec in { { Color3.new(0, 0, 0), 0.9, 0.35 }, { TEAL, 0.45, 0 } } do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = i == 2 and Enum.Material.Neon or Enum.Material.SmoothPlastic
		p.Color = spec[1]
		p.Size = Vector3.new(spec[2], spec[2], len)
		p.CFrame = CFrame.lookAt(mid, to)
		p.Transparency = spec[3]
		p.Parent = folder
		TweenService:Create(p, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1, Size = Vector3.new(0.05, 0.05, len) }):Play()
		Debris:AddItem(p, 0.35)
	end
end

return SwapVFX
