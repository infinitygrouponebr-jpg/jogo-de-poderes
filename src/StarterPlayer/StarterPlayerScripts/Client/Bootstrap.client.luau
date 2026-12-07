-- Inicialização do cliente: carrega controladores e interface.
task.spawn(function()
	local ids = {}
	for _, id in require(game:GetService("ReplicatedStorage").Shared.Config.Icons).All() do
		local img = Instance.new("ImageLabel")
		img.Image = id
		table.insert(ids, img)
	end
	pcall(function() game:GetService("ContentProvider"):PreloadAsync(ids) end)
	for _, i in ids do i:Destroy() end
end)
-- a lista de jogadores do Roblox ocupa o canto superior direito (onde fica a engrenagem); o HUD já mostra os vivos
pcall(function() game:GetService("StarterGui"):SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false) end)
local Controllers = script.Parent.Controllers
require(Controllers.StateController)
require(Controllers.MotionController)
require(Controllers.CastController)
require(Controllers.CombatController)
require(Controllers.HitReactions)
require(Controllers.LaunchAnimation)
require(Controllers.CastFacing)
require(script.Parent.VFX.VFXManager)
require(script.Parent.VFX.LootOrbVFX)
require(script.Parent.VFX.DropVisuals)
require(script.Parent.UI.HUD)
require(script.Parent.UI.EvolutionPanel)
require(script.Parent.UI.CardsPanel)
require(script.Parent.UI.LootUI)
require(script.Parent.Controllers.ZoneController)
require(script.Parent.UI.ZoneUI)
require(script.Parent.Controllers.DropController)
require(script.Parent.Controllers.SpectateController)
require(script.Parent.UI.ResultUI)
require(script.Parent.Audio.AudioManager)
require(script.Parent.UI.CombatFeedbackUI)
require(script.Parent.UI.InventoryPanel)
require(script.Parent.UI.SettingsPanel)
