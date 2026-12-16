-- Bots: jogadores falsos. Para a partida e para os outros jogadores são participantes comuns (mesmo corpo R6, nome de jogador,
-- mesmas regras e APIs de combate), sem nenhuma marca de bot visível para os clientes. A marca (e.IsBot) existe só no servidor.
-- Ciclo: o MatchService pede Fill(reais) ao montar a partida e Clear() ao terminar. Cada bot tem um corpo, uma entidade
-- registrada no EntityService e um "cérebro" (BotBrain) rodando num único laço central (nada de um script por bot).
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Bots)
local Clock = require(RS.Shared.Utilities.Clock)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local SprintService = require(script.Parent.Parent.Combat.SprintService)
local StatusService = require(script.Parent.Parent.Combat.StatusService)
local MeleeService = require(script.Parent.Parent.Combat.MeleeService)
local MatchService = require(script.Parent.Parent.Match.MatchService)
local DropService = require(script.Parent.Parent.Match.DropService)
local LootService = require(script.Parent.Parent.Loot.LootService)
local BlockyAvatar = require(script.Parent.Parent.Core.BlockyAvatar)
local BotNav = require(script.Parent.BotNav)
local BotAnim = require(script.Parent.BotAnim)
local BotDrop = require(script.Parent.BotDrop)
local BotCombat = require(script.Parent.BotCombat)
local BotBrain = require(script.Parent.BotBrain)
local PlayerData = require(script.Parent.Parent.PlayerData.PlayerData)

local BotService = {}

local bots: { any } = {}            -- lista de bots da partida atual
local botByEntity: { [any]: any } = {}
local usedNames: { [string]: boolean } = {}
local running = false
local stats = { Ticks = 0, TotalMs = 0, MaxMs = 0 }
BotService.Stats = stats
local accumulator = 0
local lastTick = os.clock()

-- Atributos Dev* só valem no Studio (nada de teste vaza para o jogo publicado).
local function devAttr(name: string)
	if not RunService:IsStudio() then return nil end
	return Workspace:GetAttribute(name)
end

-- Sorteio -------------------------------------------------------------------------------------------------------------------

local function weighted(rng: Random, tbl: { [string]: { Weight: number } }): (string, any)
	local total = 0
	for _, v in tbl do total += v.Weight end
	local roll = rng:NextNumber(0, total)
	local acc = 0
	local lastK, lastV
	for k, v in tbl do
		acc += v.Weight
		lastK, lastV = k, v
		if roll <= acc then return k, v end
	end
	return lastK, lastV
end

local function makeName(rng: Random): string
	local N = Config.Names
	for _ = 1, 40 do
		local a = N.First[rng:NextInteger(1, #N.First)]
		local b = N.Second[rng:NextInteger(1, #N.Second)]
		local style = rng:NextInteger(1, 6)
		local name
		if style == 1 then name = a .. b
		elseif style == 2 then name = a .. b .. rng:NextInteger(1, 99)
		elseif style == 3 then name = a .. "_" .. b
		elseif style == 4 then name = a .. rng:NextInteger(2, 2012)
		elseif style == 5 then name = b .. a .. rng:NextInteger(1, 999)
		else name = a:lower() .. b:lower() .. rng:NextInteger(10, 99) end
		if #name >= 3 and #name <= 20 and not usedNames[name:lower()] and not Players:FindFirstChild(name) then
			usedNames[name:lower()] = true
			return name
		end
	end
	local fallback = "Player" .. rng:NextInteger(1000, 99999)
	usedNames[fallback:lower()] = true
	return fallback
end

-- Corpo ----------------------------------------------------------------------------------------------------------------------

local SKIN = {
	Color3.fromRGB(255, 204, 153), Color3.fromRGB(234, 184, 146), Color3.fromRGB(204, 142, 105), Color3.fromRGB(165, 112, 76),
	Color3.fromRGB(125, 85, 58), Color3.fromRGB(245, 205, 165), Color3.fromRGB(255, 220, 190),
}

local descCache: { [number]: HumanoidDescription? } = {}
local fetching: { [number]: boolean } = {}

local function fetchDescription(userId: number)
	if descCache[userId] ~= nil or fetching[userId] then return end
	fetching[userId] = true
	task.spawn(function()
		local ok, desc = pcall(Players.GetHumanoidDescriptionFromUserId, Players, math.max(userId, 1))
		descCache[userId] = ok and desc or false
		fetching[userId] = nil
	end)
end

-- guarda o look dos jogadores que entram (para vestir os bots sem esperar rede na hora da partida)
Players.PlayerAdded:Connect(function(p) fetchDescription(p.UserId) end)
for _, p in Players:GetPlayers() do fetchDescription(p.UserId) end
for _, id in Config.Looks do fetchDescription(id) end

local ACCESSORY_PROPS = { "HatAccessory", "HairAccessory", "FaceAccessory", "NeckAccessory", "ShouldersAccessory",
	"FrontAccessory", "BackAccessory", "WaistAccessory" }

-- Look de um bot: mistura (cores e acessórios) do que há no servidor, para parecer um jogador comum.
local function buildDescription(rng: Random): HumanoidDescription
	local donors = {}
	if #Config.Looks > 0 then
		for _, id in Config.Looks do
			local d = descCache[id]
			if d then table.insert(donors, d) end
		end
	else
		for _, p in Players:GetPlayers() do
			local d = descCache[p.UserId]
			if d then table.insert(donors, d) end
		end
	end
	local desc
	if #donors > 0 then
		desc = donors[rng:NextInteger(1, #donors)]:Clone()
		if #Config.Looks == 0 then
			-- não copia o jogador inteiro (com um jogador só no servidor, todos os bots vestiriam as roupas dele): acessórios e
			-- roupas entram por sorteio, mais raro quanto menos looks diferentes existem para misturar
			local variety = math.clamp((#donors - 1) / 4, 0, 1)
			for _, prop in ACCESSORY_PROPS do
				if rng:NextNumber() > 0.25 + 0.3 * variety then (desc :: any)[prop] = "" end
			end
			local other = donors[rng:NextInteger(1, #donors)]
			if rng:NextNumber() < 0.2 + 0.5 * variety then
				desc.Shirt, desc.Pants, desc.GraphicTShirt = other.Shirt, other.Pants, other.GraphicTShirt
			else
				desc.Shirt, desc.Pants, desc.GraphicTShirt = 0, 0, 0
			end
		end
	else
		desc = Instance.new("HumanoidDescription")
	end
	if #Config.Looks == 0 then
		local skin = SKIN[rng:NextInteger(1, #SKIN)]
		desc.HeadColor, desc.LeftArmColor, desc.RightArmColor = skin, skin, skin
		local function shade() return Color3.fromHSV(rng:NextNumber(), rng:NextNumber(0.1, 0.8), rng:NextNumber(0.25, 0.9)) end
		desc.TorsoColor = shade()
		local legs = shade()
		desc.LeftLegColor, desc.RightLegColor = legs, legs
	end
	return desc
end

local function dress(bot, rng: Random)
	task.spawn(function()
		local hum = bot.Humanoid
		local ok, desc = pcall(buildDescription, rng)
		if ok and desc and hum.Parent then
			local applied, err = pcall(hum.ApplyDescription, hum, desc)
			if not applied then warn("[Bots] aparência: " .. tostring(err)) end
		end
		if bot.Model.Parent then
			BlockyAvatar.Apply(bot.Model)
			task.delay(0.4, function() if bot.Model.Parent then BlockyAvatar.Apply(bot.Model) end end)
			task.delay(1.5, function() if bot.Model.Parent then BlockyAvatar.Apply(bot.Model) end end)
		end
	end)
end

local function createBody(name: string): Model?
	local template = StarterPlayer:FindFirstChild("StarterCharacter")
	if not template then return nil end
	local model = template:Clone()
	model.Name = name
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then model:Destroy() return nil end
	hum.DisplayName = name
	hum.AutoRotate = false
	root.Anchored = true -- parado no ar até a queda começar
	model:PivotTo(CFrame.new(0, 900, 0))
	model.Parent = Workspace
	return model
end

-- Perfil de experiência de um jogador real: "Novice", "Struggling" ou "Normal" (Config.Adaptive).
function BotService.SkillProfile(player: Player): string
	local A = Config.Adaptive
	local data = PlayerData.Get(player)
	if not data or not data.Stats then return "Novice" end -- dados ainda não carregados: trata como novo (mais seguro)
	if (data.Stats.Matches or 0) < A.NoviceMatches then return "Novice" end
	local S = A.Struggling
	local history = data.History or {}
	local n, kills = 0, 0
	for i = 1, math.min(S.Recent, #history) do
		local h = history[i]
		n += 1
		kills += tonumber(h.Kills) or 0
		if (tonumber(h.Placement) or math.huge) <= S.GoodPlacement or h.Winner then return "Normal" end
	end
	if n >= S.Recent and kills < S.MaxKills then return "Struggling" end
	return "Normal"
end

-- Pesos de dificuldade dos bots desta partida + o perfil usado (o do jogador real mais iniciante).
function BotService.TierWeights(): ({ [string]: { Weight: number } }, string)
	local A = Config.Adaptive
	local profile = "Normal"
	if A and A.Enabled then
		local rank = { Novice = 3, Struggling = 2, Normal = 1 }
		for _, p in Players:GetPlayers() do
			local pr = BotService.SkillProfile(p)
			if rank[pr] > rank[profile] then profile = pr end
		end
	end
	local src = if profile == "Novice" then A.Novice elseif profile == "Struggling" then A.Struggling.Weights else nil
	local out = {}
	for name, t in Config.Tiers do
		out[name] = { Weight = if src then (src[name] or 0) else t.Weight }
	end
	return out, profile
end

local function makeBot(rng: Random, tierWeights): any?
	local name = makeName(rng)
	local model = createBody(name)
	if not model then return nil end
	local e = EntityService.Register(model, nil)
	if not e then model:Destroy() return nil end
	e.IsBot = true

	local tierName = weighted(rng, tierWeights or Config.Tiers)
	local tier = Config.Tiers[tierName]
	local persName, pers = weighted(rng, Config.Personalities)
	e.BotInfo = { Tier = tierName, Personality = persName } -- só para o MatchLog (servidor)
	local bot = {
		Entity = e, Model = model, Humanoid = e.Humanoid, Root = e.Root, Name = name,
		TierName = tierName, Tier = tier, PersonalityName = persName, Personality = pers,
		Rng = Random.new(rng:NextInteger(1, 2 ^ 30)),
		Goal = "Idle", GoalSince = 0, GoalUntil = 0,
		Memory = {}, Visible = {}, Target = nil,
		ReactUntil = 0, NextBrain = 0, NextPowerAt = 0, BlockUntil = 0, BlockCooldown = 0, DodgeCooldown = 0,
		MoveDir = Vector3.zero, FaceDir = nil, Sprint = false,
		Born = os.clock(),
	}
	BotNav.Init(bot)
	BotAnim.Attach(bot)

	-- giro suave limitado pela dificuldade (humano não vira instantaneamente)
	local att = Instance.new("Attachment")
	att.Name = "BotAlignAtt"
	att.Parent = bot.Root
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = att
	align.RigidityEnabled = false
	align.MaxTorque = 1e7
	align.Responsiveness = 35
	align.MaxAngularVelocity = math.rad(tier.Turn)
	align.CFrame = bot.Root.CFrame
	align.Parent = bot.Root
	bot.Align = align

	table.insert(bots, bot)
	botByEntity[e] = bot
	dress(bot, rng)
	return bot
end

-- Quantos bots entram com `real` jogadores de verdade.
function BotService.CountFor(real: number): number
	if not Config.Enabled then return 0 end
	local override = devAttr("DevBotCount")
	if type(override) == "number" then return math.max(0, math.floor(override)) end
	local f = Config.Fill
	return math.clamp(f.Target - real, f.MinBots, f.MaxBots)
end

function BotService.Fill(real: number)
	BotService.Clear()
	local rng = Random.new()
	local list = {}
	local tierWeights, profile = BotService.TierWeights()
	BotService.LastProfile = profile
	for _ = 1, BotService.CountFor(real) do
		local bot = makeBot(rng, tierWeights)
		if bot then table.insert(list, bot.Entity) end
	end
	running = #bots > 0
	lastTick = os.clock()
	return list
end

function BotService.Clear()
	running = false
	for _, bot in bots do
		BotDrop.Stop(bot)
		BotAnim.Detach(bot)
		BotNav.Stop(bot)
		if bot.Model.Parent then bot.Model:Destroy() end
	end
	table.clear(bots)
	table.clear(botByEntity)
	table.clear(usedNames)
end

function BotService.GetBots()
	return bots
end

-- Queda ----------------------------------------------------------------------------------------------------------------------

DropService.BotDrive = function(e, payload, on: boolean)
	local bot = botByEntity[e]
	if not bot then return end
	if not on then
		BotDrop.Stop(bot)
		bot.Root.Anchored = false
		pcall(function() bot.Root:SetNetworkOwner(nil) end)
		return
	end
	bot.Root.Anchored = false
	pcall(function() bot.Root:SetNetworkOwner(nil) end)
	-- ponto de pouso: um orbe de poder (Looters escolhem os mais perto) ou um ponto qualquer da área
	local pos = bot.Root.Position
	local reachLimit = payload.Modes.Glide.H * ((payload.Altitude - payload.Land.Height) / payload.Modes.Glide.V) + payload.Land.H * (payload.Land.Height / payload.Land.V)
	local candidates = {}
	for _, item in LootService.Items do
		if item.Kind == "Orb" and not item.Taken then
			local d = Vector3.new(item.Position.X - pos.X, 0, item.Position.Z - pos.Z).Magnitude
			if d <= reachLimit * 0.9 then table.insert(candidates, { Pos = item.Position, D = d }) end
		end
	end
	local target
	if #candidates > 0 then
		table.sort(candidates, function(a, b) return a.D < b.D end)
		-- Looter pega entre os mais perto; os outros espalham mais (menos gente caindo no mesmo orbe)
		local span = bot.PersonalityName == "Looter" and math.min(#candidates, 4) or math.min(#candidates, 12)
		target = candidates[bot.Rng:NextInteger(1, span)].Pos
	else
		local a = bot.Rng:NextNumber(0, math.pi * 2)
		local r = bot.Rng:NextNumber(0, payload.Radius * 0.6)
		target = payload.Center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	end
	BotDrop.Start(bot, payload, target)
end

-- Laço central ---------------------------------------------------------------------------------------------------------------

local function nearestRealDistance(pos: Vector3): number
	local best = math.huge
	for _, p in Players:GetPlayers() do
		local char = p.Character
		local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local d = (root.Position - pos).Magnitude
			if d < best then best = d end
		end
	end
	return best
end

local function applyMovement(bot, now: number, dt: number)
	local e = bot.Entity
	local hum: Humanoid = bot.Humanoid
	local moveDir = bot.MoveDir
	local jump = false

	if moveDir == nil then
		-- segue a rota
		local dest = bot.WantsNavTo
		if dest then
			local tol = bot.Goal == "Fight" and 22 or 5
			BotNav.SetDestination(bot, dest, tol)
			local dir, j = BotNav.Update(bot, dt)
			moveDir, jump = dir, j
			if BotNav.Status(bot) == "Failed" then
				-- sem rota: vai reto na direção do destino (melhor que ficar parado)
				local d = dest - bot.Root.Position
				d = Vector3.new(d.X, 0, d.Z)
				moveDir = d.Magnitude > 3 and d.Unit or Vector3.zero
			end
		else
			moveDir = Vector3.zero
			if BotNav.HasDestination(bot) then BotNav.Stop(bot) end
		end
	end

	if not StatusService.CanMove(e) then moveDir = Vector3.zero end
	hum:Move(moveDir, false)
	if (jump or bot.ForceJump) and hum.FloorMaterial ~= Enum.Material.Air then hum.Jump = true end
	bot.ForceJump = false

	local moving = moveDir.Magnitude > 0.1
	if (e.Sprinting == true) ~= (bot.Sprint and moving) then SprintService.Set(e, bot.Sprint and moving) end

	-- olhar: alvo do combate, senão a direção do movimento
	local face = bot.FaceDir
	if (face == nil or face.Magnitude < 0.01) and moving then face = moveDir end
	if face and face.Magnitude > 0.01 then
		local f = Vector3.new(face.X, 0, face.Z)
		if f.Magnitude > 0.01 then bot.Align.CFrame = CFrame.lookAt(Vector3.zero, f.Unit) end
	end
end

local function tickBot(bot, now: number, dt: number)
	local e = bot.Entity
	if not e.Alive or not bot.Model.Parent then return end
	local root = bot.Root

	if e.Dropping then
		local fwd = BotDrop.Step(bot, dt)
		if fwd then bot.Align.CFrame = CFrame.lookAt(Vector3.zero, fwd) end
		BotAnim.Update(bot, 0, true)
		return
	end

	-- pensar (escalonado; mais devagar se está longe de qualquer jogador de verdade)
	if now >= bot.NextBrain then
		local far = nearestRealDistance(root.Position) > Config.FarDistance
		bot.NextBrain = now + (far and Config.FarBrainInterval or Config.BrainInterval) * bot.Rng:NextNumber(0.85, 1.15)
		local ok, err = pcall(BotBrain.Think, bot, now)
		if not ok then warn("[Bots] Think: " .. tostring(err)) end
	end

	bot.FaceDir = nil
	local ok, err = pcall(BotBrain.Tick, bot, now, dt)
	if not ok then warn("[Bots] Tick: " .. tostring(err)) end
	applyMovement(bot, now, dt)

	local v = root.AssemblyLinearVelocity
	BotAnim.Update(bot, Vector3.new(v.X, 0, v.Z).Magnitude, bot.Humanoid.FloorMaterial == Enum.Material.Air)

	-- depuração (só no Studio, com Workspace.DevBotDebug = true): objetivo e navegação de cada bot nos atributos do modelo
	if devAttr("DevBotDebug") == true then
		local nav = bot.Nav
		local m = bot.Model
		m:SetAttribute("BotGoal", bot.Goal)
		m:SetAttribute("BotTier", bot.TierName .. "/" .. bot.PersonalityName)
		m:SetAttribute("BotNav", nav.Mode .. "/" .. nav.Status .. (nav.Waypoints and ("#" .. #nav.Waypoints .. "@" .. nav.Index) or ""))
		m:SetAttribute("BotDest", nav.Dest and ("%d,%d"):format(nav.Dest.X, nav.Dest.Z) or "-")
		m:SetAttribute("BotTarget", bot.Target and bot.Target.Model.Name or "-")
	end
end

RunService.Heartbeat:Connect(function()
	if not running then return end
	local t = os.clock()
	accumulator += t - lastTick
	lastTick = t
	if accumulator < Config.Tick then return end
	local dt = accumulator
	accumulator = 0
	local now = Clock.Now()
	local c0 = os.clock()
	for _, bot in bots do
		tickBot(bot, now, dt)
	end
	-- custo do laço de IA (ms) para ajustar o orçamento: média e pior caso (atributos só com DevBotDebug, no Studio)
	local cost = (os.clock() - c0) * 1000
	stats.Ticks += 1
	stats.TotalMs += cost
	if cost > stats.MaxMs then stats.MaxMs = cost end
	if devAttr("DevBotDebug") == true and stats.Ticks % 20 == 0 then
		Workspace:SetAttribute("BotCostMs", ("avg=%.2f max=%.2f bots=%d"):format(stats.TotalMs / stats.Ticks, stats.MaxMs, #bots))
	end
end)

-- Morte: o corpo fica um tempo e some.
EntityService.Died:Connect(function(e)
	local bot = botByEntity[e]
	if not bot then return end
	BotDrop.Stop(bot)
	BotCombat.ReleaseGuard(bot)
	BotAnim.Detach(bot)
	BotNav.Stop(bot)
	bot.Humanoid:Move(Vector3.zero)
	task.delay(Config.CorpseSeconds, function()
		if bot.Model.Parent then bot.Model:Destroy() end
	end)
end)

-- Ligação com a partida
MatchService.BotHook = {
	Count = function(real: number): number
		return BotService.CountFor(real)
	end,
	Fill = function(real: number)
		return BotService.Fill(real)
	end,
	Clear = function()
		BotService.Clear()
	end,
}

return BotService
