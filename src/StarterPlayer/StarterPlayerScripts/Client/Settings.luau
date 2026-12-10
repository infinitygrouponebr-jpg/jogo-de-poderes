-- Preferências locais do jogador (qualidade dos efeitos e som). Padrão "Low" em dispositivos só de toque.
local UserInputService = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local Signal = require(RS.Shared.Utilities.Signal)

local IS_TOUCH = UserInputService.TouchEnabled and not UserInputService.MouseEnabled

local Settings = {
	IsTouch = IS_TOUCH,
	EffectsQuality = IS_TOUCH and "Low" or "High",
	SoundOn = true, -- efeitos sonoros
	SfxVolume = 1,
	MusicOn = true,
	MusicVolume = 0.5,
	MusicTrackId = "", -- coloque aqui o id da música de fundo (rbxassetid://...)
	Layout = {}, -- posições personalizadas do HUD: id -> Vector2 (fração da tela, centro do elemento)
	LayoutScale = {}, -- tamanhos personalizados do HUD: id -> multiplicador (0,5 a 2; ausente = 1)
	Changed = Signal.new(),
	LayoutChanged = Signal.new(),
}

function Settings.EffectBudget(): number
	return Settings.EffectsQuality == "Low" and 25 or 60
end

function Settings.ToggleQuality()
	Settings.EffectsQuality = Settings.EffectsQuality == "High" and "Low" or "High"
	Settings.Changed:Fire()
end

function Settings.ToggleSound()
	Settings.SoundOn = not Settings.SoundOn
	Settings.Changed:Fire()
end

function Settings.ToggleMusic()
	Settings.MusicOn = not Settings.MusicOn
	Settings.Changed:Fire()
end

function Settings.SetVolume(kind: string, v: number)
	v = math.clamp(v, 0, 1)
	if kind == "Music" then Settings.MusicVolume = v else Settings.SfxVolume = v end
	Settings.Changed:Fire()
end

return Settings
