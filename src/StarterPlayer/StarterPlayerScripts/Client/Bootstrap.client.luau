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
-- a barra de vida padrão do Roblox também aparece ali, colada na engrenagem: o HUD do jogo já tem a própria (Vitals), então some
-- com ela. SetCoreGuiEnabled falha enquanto o núcleo do Roblox não registrou o item: tenta de novo até pegar.
task.spawn(function()
	local sg = game:GetService("StarterGui")
	for _ = 1, 30 do
		local ok1 = pcall(sg.SetCoreGuiEnabled, sg, Enum.CoreGuiType.PlayerList, false)
		local ok2 = pcall(sg.SetCoreGuiEnabled, sg, Enum.CoreGuiType.Health, false)
		local off = ok1 and ok2 and sg:GetCoreGuiEnabled(Enum.CoreGuiType.Health) == false
			and sg:GetCoreGuiEnabled(Enum.CoreGuiType.PlayerList) == false
		if off then
			-- (o Roblox pode religar quando o menu abre/fecha: confere de novo algumas vezes)
			task.wait(2)
			if sg:GetCoreGuiEnabled(Enum.CoreGuiType.Health) == false then break end
		else
			task.wait(0.5)
		end
	end
end)
local Controllers = script.Parent.Controllers
require(Controllers.StateController)
require(Controllers.MotionController)
require(Controllers.CastController)
require(Controllers.ConsumableController)
require(Controllers.LootKey)
require(Controllers.CombatController)
require(Controllers.HitReactions)
require(Controllers.LaunchAnimation)
require(Controllers.CastFacing)
require(Controllers.ChainController)
require(Controllers.PropController)
require(script.Parent.VFX.VFXManager)
require(script.Parent.VFX.LootOrbVFX)
require(script.Parent.VFX.CrateVFX)
require(script.Parent.VFX.CrateOpenPose)
require(script.Parent.VFX.CardDropVFX)
require(script.Parent.VFX.CapsuleDropVFX)
require(script.Parent.VFX.CapsuleUseVFX)
require(script.Parent.VFX.DropVisuals)
require(script.Parent.UI.HUD)
require(script.Parent.UI.EvolutionPanel)
require(script.Parent.UI.CardsPanel)
require(script.Parent.UI.LootUI)
require(script.Parent.Controllers.ZoneController)
require(script.Parent.UI.ZoneUI)
require(script.Parent.UI.MapUI)
require(script.Parent.Controllers.DropController)
require(script.Parent.Controllers.SpectateController)
require(script.Parent.UI.ResultUI)
require(script.Parent.Audio.AudioManager)
require(script.Parent.UI.CombatFeedbackUI)
require(script.Parent.UI.InventoryPanel)
require(script.Parent.UI.SettingsPanel)
