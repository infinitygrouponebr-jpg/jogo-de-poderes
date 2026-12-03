-- Utilidades compartilhadas pelos módulos de interface novos (criação de instâncias e escala responsiva).
local UIKit = {}

UIKit.Colors = {
	Panel = Color3.fromRGB(22, 22, 30),
	PanelDark = Color3.fromRGB(18, 18, 26),
	Row = Color3.fromRGB(32, 32, 44),
	Accent = Color3.fromRGB(255, 220, 90),
	Text = Color3.new(1, 1, 1),
	Muted = Color3.fromRGB(170, 170, 190),
	Danger = Color3.fromRGB(255, 90, 90),
	Category = {
		Mobility = Color3.fromRGB(80, 220, 255), Control = Color3.fromRGB(150, 130, 255),
		Attack = Color3.fromRGB(255, 130, 50), Defense = Color3.fromRGB(90, 230, 130),
	},
}

function UIKit.make(class: string, props: { [string]: any }, parent: Instance?)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end

-- ScreenGui com UIScale que acompanha o tamanho da tela. refW/refH = tamanho de referência do layout.
function UIKit.screenGui(player: Player, name: string, order: number, refW: number, refH: number, minScale: number?, maxScale: number?)
	local gui = UIKit.make("ScreenGui", { Name = name, ResetOnSpawn = false, DisplayOrder = order }, player:WaitForChild("PlayerGui"))
	local scale = UIKit.make("UIScale", {}, gui)
	local function update()
		local v = gui.AbsoluteSize
		scale.Scale = math.clamp(math.min(v.X / refW, v.Y / refH), minScale or 0.6, maxScale or 1.3)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	update()
	return gui, scale
end

return UIKit
