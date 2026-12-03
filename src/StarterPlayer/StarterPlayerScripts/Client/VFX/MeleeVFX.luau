-- VFX do corpo a corpo no estilo do pack (skill roblox-vfx-style, receitas 4 e 9): impacto de soco, defesa,
-- quebra de defesa, dash básico e o escudo de quem está bloqueando. Só apresentação.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local K = require(script.Parent.VFXKit)

local MeleeVFX = {}

local HIT = {
	Texture = K.tex(16937107174), Flipbook = Enum.ParticleFlipbookLayout.Grid4x4,
	Color = K.rgb(255, 255, 255), LightEmission = 1, Brightness = 5,
	Size = K.pop(2, 5, 4), Lifetime = NumberRange.new(0.3), Speed = NumberRange.new(0),
	Rotation = NumberRange.new(-360, 360), ZOffset = 2,
}
local GUST = {
	Texture = K.tex(10176632695), Color = K.rgb(63, 63, 63), LightEmission = 0, Brightness = 1,
	Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
	Size = K.ns(0, 0, 0.4, 7, 1, 11), Transparency = K.ns(0, 0.3, 0.6, 0.5, 1, 1),
	Lifetime = NumberRange.new(0.2, 0.3), Speed = NumberRange.new(0.01), Rotation = NumberRange.new(-360, 360),
	EmissionDirection = Enum.NormalId.Back,
}
local LINES = {
	Texture = K.tex(9986395843), Color = K.rgb(230, 240, 255), LightEmission = 0.3, Brightness = 7,
	Orientation = Enum.ParticleOrientation.VelocityParallel,
	Size = K.ns(0, 0.4, 1, 0.4), Squash = K.ns(0, 0.13, 1, 4), Transparency = K.window(0.1, 0.5),
	Lifetime = NumberRange.new(0.07, 0.25), Speed = NumberRange.new(8, 160), Drag = 2,
	SpreadAngle = Vector2.new(18, 18), EmissionDirection = Enum.NormalId.Back,
}
local SHIELD = {
	Texture = K.tex(17086063752), Color = K.rgb(120, 180, 255), LightEmission = 1, Brightness = 4,
	Size = K.ns(0, 4.2, 0.5, 4.6, 1, 4.2), Transparency = K.ns(0, 1, 0.2, 0.45, 0.8, 0.45, 1, 1),
	Lifetime = NumberRange.new(0.6), Speed = NumberRange.new(0), LockedToPart = true, ZOffset = 1,
}

local function facing(position: Vector3, dir: Vector3): CFrame
	return CFrame.lookAt(position, position + dir, math.abs(dir.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis)
end

function MeleeVFX.Hit(d: any, folder: Instance, quality: string)
	local pos = d.Position
	if typeof(pos) ~= "Vector3" then return end
	local low = quality ~= "High"
	local holder, att = K.anchor(pos + Vector3.new(0, 0.6, 0), folder)
	local counts = {}
	if d.Blocked then
		counts[K.emitter(att, HIT, { Color = K.rgb(140, 190, 255), Size = K.pop(1.5, 3.5, 2.5) })] = 1
		counts[K.emitter(att, K.preset.Streaks, { Color = K.rgb(150, 200, 255), Speed = NumberRange.new(30, 60) })] = low and 3 or 6
	else
		local big = d.Final or d.GuardBreak
		counts[K.emitter(att, HIT, big and { Size = K.pop(3, 7.5, 6) } or nil)] = 1
		-- cópia escura do impacto (contraste do estilo do pack)
		counts[K.emitter(att, HIT, { Color = K.rgb(0, 0, 0), LightEmission = 0, Brightness = 1, ZOffset = 1.95,
			Size = big and K.pop(3, 7.5, 6) or K.pop(2, 5, 4) })] = 1
		counts[K.emitter(att, K.preset.Streaks)] = big and (low and 7 or 14) or (low and 4 or 8)
		if big then
			counts[K.emitter(att, K.preset.Flare, { Size = K.scaleSize(K.preset.Flare.Size, 0.3), Lifetime = NumberRange.new(0.4) })] = 1
			counts[K.emitter(att, K.preset.InkWind, { Size = K.easeOut(1, 9, 1) })] = 1
		end
	end
	K.burst(holder, counts, 1.2, 1)
end

function MeleeVFX.Dash(d: any, folder: Instance, quality: string)
	local model = d.Model
	local root = model and model:FindFirstChild("HumanoidRootPart")
	local dir = d.Direction
	if not root or typeof(dir) ~= "Vector3" or dir.Magnitude < 0.01 then return end
	local holder, att = K.anchor(root.Position, folder)
	holder.CFrame = facing(root.Position, dir.Unit)
	local low = quality ~= "High"
	K.burst(holder, {
		[K.emitter(att, GUST)] = 2,
		[K.emitter(att, LINES)] = low and 7 or 15,
	}, 0.8, 1)
end

-- Escudo de quem está bloqueando (atributo "Blocking" posto pelo servidor) -------------------------------------
local function watchCharacter(c: Model)
	local root = c:WaitForChild("HumanoidRootPart", 5)
	if not root then return end
	local att: Attachment? = nil
	local function refresh()
		if c:GetAttribute("Blocking") then
			if att then return end
			att = Instance.new("Attachment")
			att.Name = "BlockFX"
			att.Position = Vector3.new(0, 0.3, -1.6)
			att.Parent = root
			local e = K.emitter(att, SHIELD, { Rate = 4 })
			e.Enabled = true
			local l = Instance.new("PointLight")
			l.Color, l.Brightness, l.Range = Color3.fromRGB(120, 180, 255), 1.5, 8
			l.Parent = att
		elseif att then
			att:Destroy()
			att = nil
		end
	end
	c:GetAttributeChangedSignal("Blocking"):Connect(refresh)
	refresh()
end

local function watchPlayer(p: Player)
	p.CharacterAdded:Connect(watchCharacter)
	if p.Character then task.spawn(watchCharacter, p.Character) end
end
Players.PlayerAdded:Connect(watchPlayer)
for _, p in Players:GetPlayers() do watchPlayer(p) end

return MeleeVFX
