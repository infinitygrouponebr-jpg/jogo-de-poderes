-- Consumíveis consumíveis (vida = líquido vermelho, energia = líquido azul). Saem das caixas como itens físicos (LootService, Kind "Capsule"),
-- ficam na mochila do jogador (e.Consumables: [slot] = { Kind, Count }, Config/Loot.Consumables.Slots slots de MaxStack cada) e se
-- usam nas teclas numéricas (remote UseConsumable). O servidor decide tudo: valida o slot, o estado do jogador e o efeito; o cliente
-- só desenha o consumível na mão (Client/VFX/CapsuleUseVFX) a partir do evento ConsumableUse.
--   Usar: leva UseSeconds (bebendo); o efeito e a saída do slot vêm no FIM. Morrer, reiniciar a partida ou esvaziar o slot cancela.
--   Um consumível de cada vez (e.UsingConsumable). Vida cheia / energia cheia: recusa (o consumível não se gasta à toa).
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Loot)
local Clock = require(RS.Shared.Utilities.Clock)
local Validate = require(RS.Shared.Utilities.Validate)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local PowerService = require(script.Parent.Parent.Powers.PowerService)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)

local CFG = Config.Consumables

local ConsumableService = {}

local function resolveEntity(who)
	if who == nil then return nil end
	if typeof(who) == "Instance" then return EntityService.GetFromPlayer(who :: Player) end
	return who
end

function ConsumableService.IsKind(kind: any): boolean
	return type(kind) == "string" and CFG.Kinds[kind] ~= nil
end

-- cabe mais um consumível deste tipo? (empilha num slot do mesmo tipo com espaço, ou usa um slot livre)
function ConsumableService.CanHold(e, kind: string): boolean
	if not ConsumableService.IsKind(kind) then return false end
	local free = false
	for i = 1, CFG.Slots do
		local s = e.Consumables[i]
		if not s then
			free = true
		elseif s.Kind == kind and s.Count < CFG.MaxStack then
			return true
		end
	end
	return free
end

-- guarda um consumível: completa primeiro um slot do mesmo tipo, senão ocupa o primeiro slot livre. Retorna ok, slot | motivo.
function ConsumableService.Grant(e, kind: string)
	if not ConsumableService.IsKind(kind) then return false, "UnknownKind" end
	if not e or not e.Alive then return false, "Dead" end
	local target
	for i = 1, CFG.Slots do
		local s = e.Consumables[i]
		if s and s.Kind == kind and s.Count < CFG.MaxStack then target = i break end
	end
	if not target then
		for i = 1, CFG.Slots do
			if not e.Consumables[i] then target = i break end
		end
	end
	if not target then return false, "Full" end
	local s = e.Consumables[target]
	if s then s.Count += 1 else e.Consumables[target] = { Kind = kind, Count = 1 } end
	PowerService.Sync(e)
	return true, target
end

-- quantas consumíveis deste tipo a entidade tem (todos os slots)
function ConsumableService.Count(e, kind: string): number
	local n = 0
	for i = 1, CFG.Slots do
		local s = e.Consumables[i]
		if s and s.Kind == kind then n += s.Count end
	end
	return n
end

-- troca duas consumíveis de lugar (muda a tecla de cada uma). Slot vazio também vale (move o consumível).
function ConsumableService.Swap(e, a: number, b: number): boolean
	if not (Validate.IsInt(a, 1, CFG.Slots) and Validate.IsInt(b, 1, CFG.Slots)) or a == b then return false end
	if not e or not e.Alive then return false end
	if e.UsingConsumable then return false end
	e.Consumables[a], e.Consumables[b] = e.Consumables[b], e.Consumables[a]
	PowerService.Sync(e)
	return true
end

-- o que o consumível faria agora? false se não adiantaria nada (vida/energia cheias)
local function useful(e, kind: string): boolean
	if kind == "Health" then
		return e.Humanoid.Health < e.Humanoid.MaxHealth - 0.5
	end
	return EntityService.GetEnergy(e) < e.EnergyMax - 0.5
end

local function apply(e, kind: string)
	local amount = CFG.Kinds[kind].Amount
	if kind == "Health" then
		CombatService.Heal(e, amount)
	else
		e.Energy = math.min(e.EnergyMax, EntityService.GetEnergy(e) + amount)
		e.EnergyStamp = Clock.Now()
	end
end

local function finish(e, use, reason: string)
	if e.UsingConsumable ~= use then return end
	e.UsingConsumable = nil
	Feedback.Broadcast("ConsumableUse", { Model = e.Model, Kind = use.Kind, Active = false, Reason = reason })
	PowerService.Sync(e)
end

-- Começa a usar o consumível do slot. Retorna ok, motivo.
function ConsumableService.Use(player: any, slot: number)
	local e = resolveEntity(player)
	if not e or not e.Alive then return false, "Dead" end
	if not Validate.IsInt(slot, 1, CFG.Slots) then return false, "BadSlot" end
	local s = e.Consumables[slot]
	if not s then return false, "Empty" end
	if e.UsingConsumable then return false, "Busy" end
	if e.Dropping then return false, "Dropping" end
	if not useful(e, s.Kind) then return false, "Full" end

	local use = { Slot = slot, Kind = s.Kind, Start = Clock.Now() }
	e.UsingConsumable = use
	Feedback.Broadcast("ConsumableUse", { Model = e.Model, Kind = s.Kind, Active = true, Seconds = CFG.UseSeconds })
	PowerService.Sync(e)
	task.delay(CFG.UseSeconds, function()
		if e.UsingConsumable ~= use then return end -- cancelada (morreu, reiniciou a partida...)
		if not e.Alive then return finish(e, use, "Died") end
		-- consome do slot original se ainda for do mesmo tipo; senão de qualquer slot que tenha o tipo
		local at = (e.Consumables[use.Slot] and e.Consumables[use.Slot].Kind == use.Kind) and use.Slot or nil
		if not at then
			for i = 1, CFG.Slots do
				local c = e.Consumables[i]
				if c and c.Kind == use.Kind then at = i break end
			end
		end
		if not at then return finish(e, use, "Empty") end
		local c = e.Consumables[at]
		c.Count -= 1
		if c.Count <= 0 then e.Consumables[at] = nil end
		apply(e, use.Kind)
		e.MatchStats.CapsulesUsed = (e.MatchStats.CapsulesUsed or 0) + 1
		finish(e, use, "Done")
	end)
	return true
end

-- morrer cancela o que estava bebendo; o estado de partida zerado limpa tudo (EntityService.Reset)
EntityService.Reset:Connect(function(e)
	local use = e.UsingConsumable
	if use then finish(e, use, "Reset") end
end)

Remotes.UseConsumable.OnServerEvent:Connect(function(player: Player, slot)
	if not RateLimiter.Check(player, "UseConsumable") then return end
	if not Validate.IsInt(slot, 1, CFG.Slots) then return end
	ConsumableService.Use(player, slot)
end)

Remotes.SwapConsumable.OnServerEvent:Connect(function(player: Player, a, b)
	if not RateLimiter.Check(player, "SwapConsumable") then return end
	local e = EntityService.GetFromPlayer(player)
	if e then ConsumableService.Swap(e, a, b) end
end)

return ConsumableService
