-- Registro de "entidades de combate": personagens de jogadores e NPCs de teste (tag CombatDummy).
-- Todo estado de combate vive aqui, no servidor.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local Balance = require(RS.Shared.Config.Balance)
local Signal = require(RS.Shared.Utilities.Signal)
local Clock = require(RS.Shared.Utilities.Clock)

local EntityService = {}
EntityService.Registered = Signal.new()   -- (entity)
EntityService.Died = Signal.new()         -- (entity)
EntityService.Changed = Signal.new()      -- (entity) estado visível ao dono mudou
EntityService.Reset = Signal.new()        -- (entity) estado de partida foi zerado
EntityService.Interrupted = Signal.new()  -- (entity) conjuração deve ser cancelada

-- Hook de times (Duplas/Esquadrões). Padrão: todos inimigos (Solo).
EntityService.AllyCheck = function(a, b): boolean
	return false
end

local byModel = {}
local byPlayer = {}

local SCALE_NAMES = { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale", "BodyProportionScale", "BodyTypeScale" }

local function newEntity(model, humanoid, root, player)
	return {
		Model = model, Humanoid = humanoid, Root = root, Player = player, Alive = true,
		Energy = Balance.Energy.Max, EnergyStamp = Clock.Now(), EnergyBlockedUntil = 0, EnergyMax = Balance.Energy.Max,
		Slots = {}, Casting = nil, LastCastAt = 0,
		Status = {}, ControlImmuneUntil = 0, DR = { Count = 0, WindowEnd = 0 }, StaggerImmuneUntil = 0,
		Shield = nil, ReflectUntil = 0, ReflectMult = 1, DefenseLockedUntil = 0,
		MobilityLog = {},
		Resist = 0, SpeedBonus = 0,
		LastDamager = nil,
		PendingPickup = nil, Dropping = false, TeamId = nil,
		PendingUpgrade = nil, NextLevelUpAt = 0, EvoDamageXP = {},
		Cards = {}, CardAgg = {}, CardTotals = {}, NextCardUid = 0,
		Consumables = {}, UsingConsumable = nil, -- consumíveis (vida/energia): [slot] = { Kind, Count }; ConsumableService
		Precision = 0, Lifesteal = 0, RegenRate = 0, LastDamagedAt = 0, LifestealWin = { t0 = 0, healed = 0 },
		MatchStats = { Damage = 0, Kills = 0, PowersUsed = {}, CardsCollected = 0 },
	}
end

function EntityService.Register(model: Model, player: Player?)
	if byModel[model] then return byModel[model] end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then return nil end

	-- O jogo usa R6 (Game Settings > Avatar). Hitbox por Spherecast/caixa no servidor: R6 e R15 têm tamanho parecido.
	-- Escalas travadas: todo mundo tem o mesmo tamanho de alvo (justiça competitiva).
	for _, n in SCALE_NAMES do
		local v = humanoid:FindFirstChild(n)
		if v and v:IsA("NumberValue") then v.Value = 1 end
	end

	local e = newEntity(model, humanoid, root, player)
	humanoid.UseJumpPower = false
	humanoid.MaxHealth = Balance.Health.Max
	humanoid.Health = Balance.Health.Max
	humanoid.WalkSpeed = Balance.Movement.WalkSpeed
	humanoid.JumpHeight = Balance.Movement.JumpHeight

	byModel[model] = e
	if player then byPlayer[player] = e end

	humanoid.Died:Once(function()
		if not e.Alive then return end
		e.Alive = false
		e.Casting = nil
		EntityService.Died:Fire(e)
	end)
	model.AncestryChanged:Connect(function(_, parent)
		if parent == nil then EntityService.Unregister(e) end
	end)

	EntityService.Registered:Fire(e)
	return e
end

function EntityService.Unregister(e)
	e.Alive = false
	byModel[e.Model] = nil
	if e.Player and byPlayer[e.Player] == e then byPlayer[e.Player] = nil end
end

function EntityService.Get(model: Instance)
	return byModel[model]
end

function EntityService.GetFromPlayer(player: Player)
	return byPlayer[player]
end

-- Sobe na hierarquia (ex.: de um MeshPart de acessório) até achar a entidade.
function EntityService.GetFromInstance(inst: Instance?)
	local cur = inst
	while cur and cur ~= workspace do
		local e = byModel[cur]
		if e then return e end
		cur = cur.Parent
	end
	return nil
end

function EntityService.All()
	local out = {}
	for _, e in byModel do table.insert(out, e) end
	return out
end

-- Entidades vivas dentro de um raio (tolerância de 1.5 studs para o tamanho do corpo).
function EntityService.InRadius(position: Vector3, radius: number)
	local out = {}
	for _, e in byModel do
		if e.Alive then
			local d = e.Root.Position - position
			local flat = Vector3.new(d.X, 0, d.Z).Magnitude
			if flat <= radius + 1.5 and math.abs(d.Y) <= math.max(radius, 8) then
				table.insert(out, e)
			end
		end
	end
	return out
end

-- Boneco de treino do mapa (tag CombatDummy + Respawn): serve para testar poderes, mas não rende XP, abates nem estatísticas
-- (ele renasce como entidade nova, então não há teto por vítima que o segure). Os bonecos de teste automatizado
-- (DevTools.SpawnDummy, sem Respawn) continuam contando normalmente.
function EntityService.IsTraining(e): boolean
	return e ~= nil and e.Player == nil and e.Model ~= nil and e.Model:GetAttribute("Respawn") == true
end

function EntityService.AreAllies(a, b): boolean
	return a ~= b and EntityService.AllyCheck(a, b)
end

-- Energia: regeneração calculada sob demanda (sem loop por frame).
function EntityService.GetEnergy(e): number
	local now = Clock.Now()
	local start = math.max(e.EnergyStamp, e.EnergyBlockedUntil)
	local regen = now > start and (now - start) * Balance.Energy.RegenPerSecond or 0
	return math.min(e.EnergyMax, e.Energy + regen)
end

function EntityService.SpendEnergy(e, cost: number): boolean
	local cur = EntityService.GetEnergy(e)
	if cur < cost then return false end
	local now = Clock.Now()
	e.Energy = cur - cost
	e.EnergyStamp = now
	e.EnergyBlockedUntil = now + Balance.Energy.RegenDelayAfterCast
	return true
end

-- Limpa tudo que é temporário de partida (poderes, cartas, escudos...).
function EntityService.ResetMatchState(e)
	e.Slots = {}
	e.Casting = nil
	e.Shield = nil
	e.ReflectUntil = 0
	e.DefenseLockedUntil = 0
	e.MobilityLog = {}
	e.Status = {}
	e.ControlImmuneUntil = 0
	e.DR = { Count = 0, WindowEnd = 0 }
	e.Resist = 0
	e.SpeedBonus = 0
	e.PendingPickup = nil
	e.Dropping = false
	e.PendingUpgrade = nil
	e.NextLevelUpAt = 0
	e.EvoDamageXP = {}
	e.Energy = e.EnergyMax
	e.EnergyStamp = Clock.Now()
	e.EnergyBlockedUntil = 0
	e.MatchStats = { Damage = 0, Kills = 0, PowersUsed = {}, CardsCollected = 0 }
	e.Cards, e.CardAgg, e.CardTotals = {}, {}, {}
	e.Consumables, e.UsingConsumable = {}, nil
	e.Precision, e.Lifesteal, e.RegenRate = 0, 0, 0
	e.EnergyMax = Balance.Energy.Max
	EntityService.Reset:Fire(e)
	EntityService.Changed:Fire(e)
end

-- Jogadores
local function onCharacter(player: Player, character: Model)
	local hum = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not hum or not root or not character.Parent then return end
	EntityService.Register(character, player)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(char) onCharacter(player, char) end)
	if player.Character then task.spawn(onCharacter, player, player.Character) end
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do onPlayer(p) end

-- NPCs de teste
local function onDummy(model: Instance)
	if model:IsA("Model") then
		task.spawn(function()
			model:WaitForChild("Humanoid", 5)
			model:WaitForChild("HumanoidRootPart", 5)
			EntityService.Register(model, nil)
		end)
	end
end
CollectionService:GetInstanceAddedSignal("CombatDummy"):Connect(onDummy)
for _, m in CollectionService:GetTagged("CombatDummy") do onDummy(m) end

return EntityService
