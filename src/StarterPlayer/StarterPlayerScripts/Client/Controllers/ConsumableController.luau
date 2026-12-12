-- Entrada (teclas numéricas 1 a 4, ou toque/clique no slot do HUD e da mochila) → pede ao servidor para usar o consumível do slot.
-- O servidor decide tudo (slot, vida/energia cheias, um consumível por vez); aqui só se evita mandar pedido que ele recusaria.
local UserInputService = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")

local LootConfig = require(RS.Shared.Config.Loot)
local Signal = require(RS.Shared.Utilities.Signal)
local StateController = require(script.Parent.StateController)
local Keybinds = require(script.Parent.Parent.Keybinds)
local Remotes = RS:WaitForChild("Remotes")

local ConsumableController = {
	Denied = Signal.new(), -- (slot, motivo): "Empty" | "Busy" | "Full" (vida/energia já cheias)
}

local lastUseAt = 0

function ConsumableController.Use(slot: number)
	local c = StateController.Consumables[slot]
	if not c then
		ConsumableController.Denied:Fire(slot, "Empty")
		return
	end
	if StateController.UsingConsumable then
		ConsumableController.Denied:Fire(slot, "Busy")
		return
	end
	local hum = game:GetService("Players").LocalPlayer.Character and game:GetService("Players").LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
	if c.Kind == "Health" and hum and hum.Health >= hum.MaxHealth - 0.5 then
		ConsumableController.Denied:Fire(slot, "Full")
		return
	end
	if c.Kind == "Energy" and StateController.GetEnergy() >= StateController.EnergyMax - 0.5 then
		ConsumableController.Denied:Fire(slot, "Full")
		return
	end
	if os.clock() - lastUseAt < 0.15 then return end
	lastUseAt = os.clock()
	Remotes.UseConsumable:FireServer(slot)
end

function ConsumableController.Swap(a: number, b: number)
	Remotes.SwapConsumable:FireServer(a, b)
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
	for slot = 1, LootConfig.Consumables.Slots do
		if input.KeyCode == Keybinds.Get("Use" .. slot) then
			ConsumableController.Use(slot)
			return
		end
	end
end)

return ConsumableController
