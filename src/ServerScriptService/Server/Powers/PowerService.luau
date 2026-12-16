-- Inventário de 3 slots, validação e execução de poderes. Autoridade total do servidor.
local RS = game:GetService("ReplicatedStorage")

local Balance = require(RS.Shared.Config.Balance)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local PowerStats = require(RS.Shared.Utilities.PowerStats)
local EvoConfig = require(RS.Shared.Config.Evolution)
local CardConfig = require(RS.Shared.Config.Cards)
local LootConfig = require(RS.Shared.Config.Loot)
local Clock = require(RS.Shared.Utilities.Clock)
local Validate = require(RS.Shared.Utilities.Validate)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local StatusService = require(script.Parent.Parent.Combat.StatusService)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local MatchLog = require(script.Parent.Parent.Core.MatchLog)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)

local Behaviors = {}
for _, m in script.Parent.Behaviors:GetChildren() do
	Behaviors[m.Name] = require(m)
end

local PowerService = {}

-- A partida define quando o combate é permitido (MatchService altera isto).
PowerService.CombatGate = function(): boolean
	return true
end

local function resolve(slot)
	local def = PowerRegistry.Get(slot.Id)
	slot.Stats, slot.Flags = PowerStats.Resolve(def, slot.Level, slot.Choices)
end

function PowerService.Sync(entity)
	local player = entity.Player
	if not player then return end
	local pickupPayload = nil
	local pp = entity.PendingPickup
	if pp then
		local pdef = PowerRegistry.Get(pp.PowerId)
		pickupPayload = { PowerId = pp.PowerId, PowerName = pdef.Name, Category = pdef.Category, ExpiresAt = pp.ExpiresAt }
	end
	local cardList = {}
	for _, c in entity.Cards do table.insert(cardList, { Uid = c.Uid, Id = c.Id, Rarity = c.Rarity }) end
	local consumables = {}
	for i = 1, LootConfig.Consumables.Slots do
		local c = entity.Consumables[i]
		consumables[i] = c and { Kind = c.Kind, Count = c.Count } or false
	end
	local pendingUpgrade = nil
	local pu = entity.PendingUpgrade
	local puSlot = pu and entity.Slots[pu.Slot]
	if pu and puSlot then
		local def = PowerRegistry.Get(puSlot.Id)
		local options = {}
		for _, o in (def.Choices and def.Choices[pu.Level]) or {} do
			table.insert(options, { Id = o.Id, Name = o.Name })
		end
		pendingUpgrade = { Slot = pu.Slot, Level = pu.Level, PowerId = puSlot.Id, PowerName = def.Name, Options = options }
	end
	local slots = {}
	for i = 1, Balance.Slots do
		local s = entity.Slots[i]
		slots[i] = s and {
			Id = s.Id, Level = s.Level, ReadyAt = s.ReadyAt,
			Cooldown = s.CooldownLen or s.Stats.Cooldown, EnergyCost = s.Stats.EnergyCost,
			Category = PowerRegistry.Get(s.Id).Category,
			XP = s.XP, XPNext = EvoConfig.Thresholds[s.Level + 1] or false, Choice2 = s.Choices[2],
		} or false
	end
	Remotes.StateSync:FireClient(player, {
		Slots = slots,
		Energy = EntityService.GetEnergy(entity),
		EnergyStamp = Clock.Now(),
		EnergyBlockedUntil = entity.EnergyBlockedUntil,
		EnergyMax = entity.EnergyMax,
		Regen = Balance.Energy.RegenPerSecond,
		PendingPickup = pickupPayload,
		Cards = cardList,
		CardAgg = entity.CardAgg,
		CardTotals = entity.CardTotals,
		Consumables = consumables,
		UsingConsumable = entity.UsingConsumable and { Slot = entity.UsingConsumable.Slot, Kind = entity.UsingConsumable.Kind } or nil,
		PendingUpgrade = pendingUpgrade,
	})
end

-- Equipa um poder. slotIndex opcional (substituição). Retorna ok, motivo.
function PowerService.Equip(entity, powerId: string, slotIndex: number?)
	local def = PowerRegistry.Get(powerId)
	if not def then return false, "UnknownPower" end
	for i = 1, Balance.Slots do
		local s = entity.Slots[i]
		if s and s.Id == powerId then return false, "Duplicate" end
	end
	local idx = slotIndex
	if not idx then
		for i = 1, Balance.Slots do
			if not entity.Slots[i] then idx = i break end
		end
	end
	if not idx then return false, "Full" end
	if not Validate.IsInt(idx, 1, Balance.Slots) then return false, "BadSlot" end
	local slot = { Id = powerId, Level = 1, Choices = {}, ReadyAt = 0, XP = 0 }
	resolve(slot)
	-- substituir um poder descarta o progresso do anterior
	if entity.PendingUpgrade and entity.PendingUpgrade.Slot == idx then entity.PendingUpgrade = nil end
	entity.Slots[idx] = slot
	PowerService.Sync(entity)
	return true, idx
end

function PowerService.Unequip(entity, slotIndex: number)
	entity.Slots[slotIndex] = nil
	if entity.PendingUpgrade and entity.PendingUpgrade.Slot == slotIndex then entity.PendingUpgrade = nil end
	PowerService.Sync(entity)
end

-- Troca dois poderes de slot (cada slot tem a sua tecla: Q, E, R). O nível, o XP, a escolha e a recarga viajam com o poder.
-- Não troca durante uma conjuração. Retorna ok, motivo.
function PowerService.SwapSlots(entity, a: number, b: number)
	if not Validate.IsInt(a, 1, Balance.Slots) or not Validate.IsInt(b, 1, Balance.Slots) or a == b then return false, "BadSlot" end
	if not entity.Alive then return false, "Dead" end
	if entity.Casting then return false, "Busy" end
	entity.Slots[a], entity.Slots[b] = entity.Slots[b], entity.Slots[a]
	-- a evolução pendente aponta para um slot: acompanha o poder
	local pu = entity.PendingUpgrade
	if pu then
		if pu.Slot == a then pu.Slot = b elseif pu.Slot == b then pu.Slot = a end
	end
	PowerService.Sync(entity)
	return true
end

-- Evolui um slot em +1 nível, com escolha opcional (validada contra a definição).
function PowerService.SetLevel(entity, slotIndex: number, level: number, choiceId: string?)
	local slot = entity.Slots[slotIndex]
	if not slot then return false, "NoPower" end
	if level ~= slot.Level + 1 or level > 3 then return false, "BadLevel" end
	local def = PowerRegistry.Get(slot.Id)
	local options = def.Choices and def.Choices[level]
	if options then
		local valid = false
		for _, o in options do
			if o.Id == choiceId then valid = true end
		end
		if not valid then return false, "BadChoice" end
		slot.Choices[level] = choiceId
	end
	slot.Level = level
	resolve(slot)
	PowerService.Sync(entity)
	return true
end

local function pruneMobility(entity, now: number)
	local keep = {}
	for _, r in entity.MobilityLog do
		if now - r.t <= Balance.Mobility.WindowSeconds then table.insert(keep, r) end
	end
	entity.MobilityLog = keep
end

local function run(ctx, prep)
	local behavior = Behaviors[ctx.Def.Archetype]
	local ok, err = pcall(behavior.Execute, ctx, prep)
	if not ok then warn(("[PowerService] erro executando %s: %s"):format(ctx.Def.Id, tostring(err))) end
end

-- Cancela a PREPARAÇÃO em andamento (nada foi disparado ainda). refund = devolve energia e recarga: só nas
-- interrupções válidas (golpe/atordoamento) ou quando o poder deixou de poder ser usado; o cliente nunca cancela.
local function cancelCast(entity, token, refund: boolean)
	if entity.Casting ~= token then return end
	entity.Casting = nil
	MatchLog.CastCancelled(entity, token.PowerId)
	if refund and token.Refund then token.Refund() end
	Feedback.Broadcast("CastInterrupted", { Model = entity.Model, PowerId = token.PowerId })
	PowerService.Sync(entity)
end

-- Valida e executa. Retorna ok, motivo. Toda a decisão é do servidor.
local function tryCast(entity, slotIndex: number, aimDir: Vector3, declaredOrigin: Vector3?)
	local now = Clock.Now()
	if not entity.Alive then return false, "Dead" end
	if entity.Dropping then return false, "Dropping" end
	if not PowerService.CombatGate() then return false, "CombatDisabled" end

	local slot = entity.Slots[slotIndex]
	if not slot then return false, "NoPower" end
	if entity.Casting then return false, "Busy" end
	if not StatusService.CanCast(entity) then return false, "Stunned" end
	if now < slot.ReadyAt then return false, "Cooldown" end
	if now < entity.LastCastAt + Balance.Cast.GlobalCooldown then return false, "GlobalCooldown" end

	if declaredOrigin and (declaredOrigin - entity.Root.Position).Magnitude > Balance.Cast.MaxOriginError then
		return false, "BadOrigin"
	end

	local def = PowerRegistry.Get(slot.Id)
	local s = slot.Stats
	-- Carta de Precisão: melhora velocidade de projétil e área dos poderes de Ataque/Controle (sem tocar em alcance/mobilidade).
	if entity.Precision > 0 and (def.Category == "Attack" or def.Category == "Control") then
		s = table.clone(s)
		if s.ProjectileSpeed then s.ProjectileSpeed *= 1 + entity.Precision end
		if s.AreaRadius and s.AreaRadius > 0 then s.AreaRadius *= 1 + entity.Precision end
	end

	if def.Category == "Defense" and now < entity.DefenseLockedUntil then return false, "DefenseLocked" end
	if def.Category == "Mobility" then
		pruneMobility(entity, now)
		local used = 0
		for _, r in entity.MobilityLog do used += r.d end
		if used + (s.Range or 0) > Balance.Mobility.MaxDistancePerWindow then return false, "MobilityBudget" end
	end

	-- Poderes com custo variável (ex.: Troca): o comportamento decide energia/recarga/conjuração deste uso num "plano".
	local behavior = Behaviors[def.Archetype]
	local plan = nil
	if behavior.Plan then
		local why
		plan, why = behavior.Plan(entity, s, slot.Flags, aimDir.Unit, def, slot)
		if not plan then return false, why or "NoTarget" end
	end
	local energyCost = plan and plan.EnergyCost or s.EnergyCost or 0
	local cooldown = plan and plan.Cooldown or s.Cooldown or 0

	-- estado anterior, para devolver os custos se a preparação for cancelada por uma interrupção válida
	local prevReadyAt, prevBlocked, prevDefenseLock = slot.ReadyAt, entity.EnergyBlockedUntil, entity.DefenseLockedUntil
	if not EntityService.SpendEnergy(entity, energyCost) then return false, "Energy" end

	-- Confirmado: aplica custos e recarga.
	slot.ReadyAt = now + cooldown
	slot.CooldownLen = cooldown
	entity.LastCastAt = now
	entity.MatchStats.PowersUsed[def.Id] = true
	MatchLog.Cast(entity, def.Id, slotIndex, slot.Level, energyCost)
	local mobilityRecord = nil
	if def.Category == "Mobility" then
		mobilityRecord = { t = now, d = s.Range or 0 }
		table.insert(entity.MobilityLog, mobilityRecord)
	elseif def.Category == "Defense" then
		entity.DefenseLockedUntil = now + (s.Duration or 0) + math.max(Balance.Defense.FatigueSeconds, (s.Duration or 0) * Balance.Defense.FatigueFactor)
	end

	local ctx = { Caster = entity, Def = def, Stats = s, Flags = slot.Flags, Dir = aimDir.Unit, SlotIndex = slotIndex, Plan = plan, Slot = slot }
	local prep = behavior.Prepare and behavior.Prepare(ctx) or nil

	local castTime = if plan and plan.CastTime then plan.CastTime else (s.CastTime or 0)
	if castTime > 0 then
		local token = { Interruptible = s.Interruptible == true, PowerId = def.Id }
		-- devolve o que a preparação custou (energia, recarga do slot, orçamento de mobilidade, trava de defesa)
		token.Refund = function()
			local cur = EntityService.GetEnergy(entity)
			entity.Energy = math.min(entity.EnergyMax, cur + energyCost)
			entity.EnergyStamp = Clock.Now()
			entity.EnergyBlockedUntil = prevBlocked
			if entity.Slots[slotIndex] == slot then slot.ReadyAt = prevReadyAt end
			if mobilityRecord then
				local i = table.find(entity.MobilityLog, mobilityRecord)
				if i then table.remove(entity.MobilityLog, i) end
			end
			entity.DefenseLockedUntil = prevDefenseLock
		end
		entity.Casting = token
		-- Dir/Start: os clientes orientam a animação e os VFX da mão pela mesma direção que o servidor vai usar
		Feedback.Broadcast("CastStart", {
			Model = entity.Model, PowerId = def.Id, CastTime = castTime, Dir = ctx.Dir, Slot = slotIndex,
			Center = prep and prep.Center or nil, Radius = s.AreaRadius,
		})
		task.delay(castTime, function()
			if entity.Casting ~= token then return end -- interrompido, morreu ou já resolvido
			if entity.Alive and StatusService.CanCast(entity) and PowerService.CombatGate() then
				entity.Casting = nil
				run(ctx, prep)
			else
				-- perdeu a condição de uso durante a preparação (atordoado no último instante, fim da partida...)
				cancelCast(entity, token, entity.Alive)
			end
		end)
	else
		run(ctx, prep)
	end
	PowerService.Sync(entity)
	return true
end

-- Valida e executa. Retorna ok, motivo. Toda a decisão é do servidor. (O MatchLog conta as tentativas recusadas por motivo.)
function PowerService.TryCast(entity, slotIndex: number, aimDir: Vector3, declaredOrigin: Vector3?)
	local ok, why = tryCast(entity, slotIndex, aimDir, declaredOrigin)
	if not ok then MatchLog.CastRejected(entity, tostring(why)) end
	return ok, why
end

function PowerService.ResetEntity(entity)
	-- preparação em andamento ao resetar (nova partida): cancela e avisa os clientes, senão o VFX tocaria a liberação sem projétil
	local casting = entity.Casting
	if casting then cancelCast(entity, casting, false) end
	EntityService.ResetMatchState(entity)
	StatusService.ClearAll(entity)
	PowerService.Sync(entity)
end

EntityService.Interrupted:Connect(function(e)
	local token = e.Casting
	if token then cancelCast(e, token, true) end
end)

-- Morte: o EntityService já limpou e.Casting; só avisa os clientes para apagarem a animação/VFX de preparação.
EntityService.Died:Connect(function(e)
	Feedback.Broadcast("CastInterrupted", { Model = e.Model })
end)

EntityService.Changed:Connect(PowerService.Sync)
EntityService.Registered:Connect(function(e)
	task.defer(PowerService.Sync, e)
end)

-- Remotes -------------------------------------------------------------------

Remotes.CastPower.OnServerEvent:Connect(function(player: Player, slot, origin, dir)
	if not RateLimiter.Check(player, "CastPower") then return end
	if not Validate.IsInt(slot, 1, Balance.Slots) then return end
	if not Validate.IsFiniteVector3(dir) or dir.Magnitude < Balance.Cast.MinAimMagnitude then return end
	if origin ~= nil and not Validate.IsFiniteVector3(origin) then return end
	local entity = EntityService.GetFromPlayer(player)
	if not entity then return end
	PowerService.TryCast(entity, slot, dir, origin)
end)

-- Tira o poder de um slot (o slot fica vazio); quem chama decide o que acontece com ele (ex.: virar orbe no chão). powerId confere que o cliente viu o mesmo poder que o servidor tem ali
-- (evita descartar o errado se os slots mudaram no meio do caminho).
function PowerService.RemoveSlot(entity, slot: number, powerId: string?)
	if not Validate.IsInt(slot, 1, Balance.Slots) then return false, "BadSlot" end
	if not entity.Alive then return false, "Dead" end
	if entity.Casting then return false, "Busy" end
	local s = entity.Slots[slot]
	if not s then return false, "NoPower" end
	if powerId ~= nil and s.Id ~= powerId then return false, "Mismatch" end
	entity.Slots[slot] = nil
	local pu = entity.PendingUpgrade
	if pu and pu.Slot == slot then entity.PendingUpgrade = nil end
	PowerService.Sync(entity)
	return true
end

Remotes.SwapSlots.OnServerEvent:Connect(function(player: Player, a, b)
	if not RateLimiter.Check(player, "SwapSlots") then return end
	local entity = EntityService.GetFromPlayer(player)
	if not entity then return end
	PowerService.SwapSlots(entity, a, b)
end)

-- Troca de poder: só funciona se o servidor tiver um pickup pendente para este jogador.
-- slot 1..3 = substituir esse slot; 0 = cancelar. A resolução fica com o LootService.
PowerService.PickupResolver = nil

Remotes.EquipSwap.OnServerEvent:Connect(function(player: Player, slot)
	if not RateLimiter.Check(player, "EquipSwap") then return end
	if not Validate.IsInt(slot, 0, Balance.Slots) then return end
	local entity = EntityService.GetFromPlayer(player)
	if not entity or not entity.Alive or not entity.PendingPickup then return end
	if PowerService.PickupResolver then PowerService.PickupResolver(entity, slot) end
end)

return PowerService
