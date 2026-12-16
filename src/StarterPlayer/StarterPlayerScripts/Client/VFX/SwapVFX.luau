-- Visual do poder Troca (só apresentação; o servidor decide tudo). O disparo de marca usa o projétil padrão (PowerStyles.Swap).
--   Mark(d)    : marca girando sobre o alvo (jogador ou objeto), vista por todos. d.Second = 2ª marca (a troca já vai acontecer)
--   MarkEnd(d) : tira as marcas daquele conjurador
--   Charge(d)  : aviso de ativação nos dois alvos (d.A, d.B) por d.Delay s: marcas girando rápido e piscando + partículas
--   Done(d)    : clarão turquesa nos dois pontos + faixa ligando os dois (com camada escura de contraste, estilo do pack)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RS = game:GetService("ReplicatedStorage")
local Icons = require(RS.Shared.Config.Icons)
local K = require(script.Parent.VFXKit)

local SwapVFX = {}

local TEAL = Color3.fromRGB(32, 224, 208)
type Mark = { Gui: BillboardGui, Img: ImageLabel, Target: Instance, Conn: RBXScriptConnection?, Fast: boolean, Extra: Instance? }
local marks: { [Instance]: { Mark } } = {} -- [modelo do conjurador] = marcas dele

local function adorneeOf(target: Instance): BasePart?
	if target:IsA("BasePart") then return target end
	if target:IsA("Model") then
		return (target:FindFirstChild("Head") or target:FindFirstChild("HumanoidRootPart") or target.PrimaryPart) :: BasePart?
	end
	return nil
end

local function dropMark(m: Mark)
	if m.Conn then m.Conn:Disconnect() end
	if m.Extra then m.Extra:Destroy() end
	if m.Gui.Parent then
		TweenService:Create(m.Img, TweenInfo.new(0.15), { ImageTransparency = 1, Size = UDim2.fromScale(1.6, 1.6) }):Play()
		Debris:AddItem(m.Gui, 0.2)
	end
end

local function clearCaster(caster: Instance)
	local list = marks[caster]
	if not list then return end
	marks[caster] = nil
	for _, m in list do dropMark(m) end
end

local function findMark(caster: Instance, target: Instance): Mark?
	for _, m in marks[caster] or {} do
		if m.Target == target then return m end
	end
	return nil
end

-- cria a marca girando sobre `target`; dura `duration` s (pisca no último segundo)
local function addMark(caster: Instance, target: Instance, duration: number, folder: Instance): Mark?
	local adornee = adorneeOf(target)
	if not adornee then return nil end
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

	local m: Mark = { Gui = gui, Img = img, Target = target, Conn = nil, Fast = false, Extra = nil }
	local t0 = os.clock()
	local rot = 0
	local last = os.clock()
	m.Conn = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local t = now - t0
		rot = (rot + (now - last) * (m.Fast and 540 or 120)) % 360
		last = now
		img.Rotation = rot
		local left = duration - t
		local blink = m.Fast or left < 1
		img.ImageTransparency = if blink then 0.1 + 0.5 * (0.5 + 0.5 * math.sin(t * (m.Fast and 40 or 25))) else 0.1
		if left <= 0 or not adornee.Parent then
			local list = marks[caster]
			if list then
				local i = table.find(list, m)
				if i then table.remove(list, i) end
			end
			dropMark(m)
		end
	end)
	marks[caster] = marks[caster] or {}
	table.insert(marks[caster], m)
	return m
end

function SwapVFX.Mark(d, folder: Instance)
	local caster, target = d.Caster, d.Target
	if typeof(caster) ~= "Instance" or typeof(target) ~= "Instance" then return end
	if not d.Second then clearCaster(caster) end
	addMark(caster, target, tonumber(d.Duration) or 6, folder)
end

function SwapVFX.MarkEnd(d)
	if typeof(d.Caster) == "Instance" then clearCaster(d.Caster) end
end

-- aviso de ativação: as duas marcas giram rápido e piscam; partículas sobem em volta de cada alvo
function SwapVFX.Charge(d, folder: Instance, quality: string)
	local caster = d.Caster
	if typeof(caster) ~= "Instance" then return end
	local delay = tonumber(d.Delay) or 1
	for _, target in { d.A, d.B } do
		if typeof(target) == "Instance" then
			local m = findMark(caster, target) or addMark(caster, target, delay + 0.2, folder)
			if m then
				m.Fast = true
				local adornee = adorneeOf(target)
				if adornee and quality ~= "Low" then
					local att = Instance.new("Attachment")
					att.Parent = adornee
					local e = K.emitter(att, K.preset.Charge, { Color = K.rgb(32, 224, 208), Brightness = 8, Size = K.ns(0, 2.5, 1, 0.5),
						Lifetime = NumberRange.new(0.35), Rate = 14, LockedToPart = true })
					e.Enabled = true
					m.Extra = att
					Debris:AddItem(att, delay + 0.3)
				end
			end
		end
	end
end

-- alvo da 1ª marca do jogador local (ou nil)
function SwapVFX.LocalMark(): Instance?
	local char = Players.LocalPlayer.Character
	local list = char and marks[char]
	return list and list[1] and list[1].Target or nil
end

-- ícone do botão do poder: sem marca = disparar; com marca = o próximo disparo troca os dois (e agachar troca você)
function SwapVFX.ButtonIconKey(): string
	local char = Players.LocalPlayer.Character
	if char and char:GetAttribute("SwapMarks") == 1 then return "PowerSwapPair" end
	return "PowerSwap"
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
