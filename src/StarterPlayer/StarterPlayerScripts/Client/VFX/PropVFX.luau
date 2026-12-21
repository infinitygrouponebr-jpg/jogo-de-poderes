-- Apresentação dos objetos do mapa (PropService): poeira e lascas ao quebrar, poeira leve a cada golpe e impacto do arremesso.
-- Só visual: o servidor decide tudo. Cores vêm do próprio objeto.
local Debris = game:GetService("Debris")

local K = require(script.Parent.VFXKit)
local P = K.preset

local PropVFX = {}

local function density(quality: string): number
	return quality == "High" and 1 or 0.45
end

local function dust(att: Attachment, size: number, color: Color3, rate: boolean?)
	return K.emitter(att, P.DarkSmoke, {
		Color = K.rgb(color.R * 255 * 0.7 + 60, color.G * 255 * 0.7 + 55, color.B * 255 * 0.7 + 50), LightEmission = 0, Brightness = 1.6,
		Size = K.ns(0, size * 0.35, 0.3, size, 1, size * 1.2), Transparency = K.ns(0, 0.35, 1, 1),
		Lifetime = NumberRange.new(0.5, 0.9), Speed = NumberRange.new(2, 5), Drag = 3,
	})
end

local function chips(att: Attachment, color: Color3, size: number)
	return K.emitter(att, {
		Texture = K.tex(11187840108), Color = K.rgb(color.R * 255, color.G * 255, color.B * 255), LightEmission = 0, Brightness = 1.5,
		Size = K.ns(0, size, 1, size * 0.4), Transparency = K.ns(0, 0, 0.7, 0, 1, 1), Lifetime = NumberRange.new(0.5, 1.0),
		Speed = NumberRange.new(10, 22), Acceleration = Vector3.new(0, -45, 0), Drag = 0.5, Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-400, 400), SpreadAngle = Vector2.new(70, 70), EmissionDirection = Enum.NormalId.Top,
	})
end

local function burst(position: Vector3, size: Vector3, color: Color3, big: boolean, folder: Instance, quality: string)
	local k = math.max(size.X, size.Y, size.Z)
	local holder, att = K.anchor(position + Vector3.new(0, size.Y * 0.3, 0), folder)
	local d, c = dust(att, math.clamp(k * 0.5, 1.5, 7), color), chips(att, color, math.clamp(k * 0.06, 0.15, 0.5))
	K.burst(holder, { [d] = big and 8 or 3, [c] = big and 18 or 5 }, 2, density(quality))
end

function PropVFX.Break(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" then return end
	burst(d.Position, typeof(d.Size) == "Vector3" and d.Size or Vector3.new(3, 3, 3), typeof(d.Color) == "Color3" and d.Color or Color3.fromRGB(150, 130, 110), true, folder, quality)
end

function PropVFX.Hit(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" then return end
	burst(d.Position, typeof(d.Size) == "Vector3" and d.Size or Vector3.new(3, 3, 3), Color3.fromRGB(150, 135, 120), false, folder, quality)
end

function PropVFX.Impact(d, folder: Instance, quality: string)
	if typeof(d.Position) ~= "Vector3" then return end
	local heavy = d.Class == "Heavy"
	burst(d.Position, Vector3.new(3, 3, 3) * (heavy and 1.8 or 1), Color3.fromRGB(160, 145, 130), true, folder, quality)
end

return PropVFX
