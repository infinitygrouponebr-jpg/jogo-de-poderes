-- Guarda o estado replicado pelo servidor (inventário, energia) e prevê a regeneração de energia.
local RS = game:GetService("ReplicatedStorage")
local Clock = require(RS.Shared.Utilities.Clock)
local Signal = require(RS.Shared.Utilities.Signal)
local Remotes = RS:WaitForChild("Remotes")

local StateController = {
	Slots = { false, false, false },
	Energy = 100, EnergyMax = 100, EnergyStamp = 0, EnergyBlockedUntil = 0, Regen = 6,
	PendingPickup = nil, PendingUpgrade = nil,
	Cards = {}, CardAgg = {}, CardTotals = {},
	Consumables = {}, UsingConsumable = nil, -- consumíveis: [slot] = { Kind, Count } | false; UsingConsumable = { Slot, Kind } enquanto bebe
	Changed = Signal.new(),
	CastDenied = Signal.new(), -- (slot, motivo) o cliente já sabe que o servidor recusaria
}

function StateController.GetEnergy(): number
	local now = Clock.Now()
	local start = math.max(StateController.EnergyStamp, StateController.EnergyBlockedUntil)
	local regen = now > start and (now - start) * StateController.Regen or 0
	return math.min(StateController.EnergyMax, StateController.Energy + regen)
end

Remotes:WaitForChild("StateSync").OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then return end
	StateController.Slots = payload.Slots
	StateController.Energy = payload.Energy
	StateController.EnergyStamp = payload.EnergyStamp
	StateController.EnergyBlockedUntil = payload.EnergyBlockedUntil
	StateController.EnergyMax = payload.EnergyMax
	StateController.Regen = payload.Regen
	StateController.PendingPickup = payload.PendingPickup
	StateController.Cards = payload.Cards or {}
	StateController.CardAgg = payload.CardAgg or {}
	StateController.CardTotals = payload.CardTotals or {}
	StateController.PendingUpgrade = payload.PendingUpgrade
	StateController.Consumables = payload.Consumables or {}
	StateController.UsingConsumable = payload.UsingConsumable
	StateController.Changed:Fire()
end)

return StateController
