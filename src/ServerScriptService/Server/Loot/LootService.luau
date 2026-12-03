-- Loot do mapa: orbes (poderes), baús, altares e cristais, mais eventos temporários.
-- O servidor decide tudo: o ProximityPrompt só avisa que alguém tentou coletar; distância, estado e
-- disponibilidade são revalidados em Collect().
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Loot)
local CardConfig = require(RS.Shared.Config.Cards)
local Balance = require(RS.Shared.Config.Balance)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Clock = require(RS.Shared.Utilities.Clock)
local Icons = require(RS.Shared.Config.Icons)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local PowerService = require(script.Parent.Parent.Powers.PowerService)
local CardService = require(script.Parent.Parent.Cards.CardService)
local EvolutionService = require(script.Parent.Parent.Evolution.EvolutionService)
local MatchService = require(script.Parent.Parent.Match.MatchService)
local Feedback = require(script.Parent.Parent.Core.Feedback)

local LootService = {}

local CATEGORY_COLOR = {
	Mobility = Color3.fromRGB(80, 220, 255), Control = Color3.fromRGB(150, 130, 255),
	Attack = Color3.fromRGB(255, 130, 50), Defense = Color3.fromRGB(90, 230, 130),
}

local itemsFolder = Workspace:FindFirstChild("LootItems") or Instance.new("Folder")
itemsFolder.Name = "LootItems"
itemsFolder.Parent = Workspace

local items = {}          -- [Model] = item
local active = { Orb = 0, Chest = 0, Altar = 0 }
local nextId = 0
local token = 0
local running = false
local rng = Random.new()

LootService.Items = items

-- Utilidades ---------------------------------------------------------------------------

local function pickWeighted(weights: { [string]: number }, allowed: { [string]: boolean }?): string?
	local total = 0
	for k, w in weights do
		if not allowed or allowed[k] then total += w end
	end
	if total <= 0 then return nil end
	local r = rng:NextNumber(0, total)
	local last
	for k, w in weights do
		if not allowed or allowed[k] then
			last = k
			r -= w
			if r <= 0 then return k end
		end
	end
	return last
end

local function groundAt(pos: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { itemsFolder }
	local hit = Workspace:Raycast(pos + Vector3.new(0, 60, 0), Vector3.new(0, -150, 0), params)
	return hit and hit.Position or pos
end

-- Eventos caem dentro da zona segura atual (quando existe), nunca fora dela.
local function randomPoint(): Vector3
	local center, radius = Config.Area.Center, Config.Area.Radius
	local zone = RS:FindFirstChild("ZoneState")
	if zone and zone:GetAttribute("Active") then
		local ZoneMath = require(RS.Shared.Utilities.ZoneMath)
		local s = {
			StartCenter = zone:GetAttribute("StartCenter"), StartRadius = zone:GetAttribute("StartRadius"),
			TargetCenter = zone:GetAttribute("TargetCenter"), TargetRadius = zone:GetAttribute("TargetRadius"),
			ShrinkStart = zone:GetAttribute("ShrinkStart"), ShrinkEnd = zone:GetAttribute("ShrinkEnd"),
		}
		center, radius = ZoneMath.Current(s, Clock.Now())
		radius *= 0.9
	end
	local a = rng:NextNumber(0, math.pi * 2)
	local r = radius * math.sqrt(rng:NextNumber())
	return groundAt(center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
end

local function ownedPowers(e): { [string]: boolean }
	local o = {}
	for i = 1, Balance.Slots do
		if e.Slots[i] then o[e.Slots[i].Id] = true end
	end
	return o
end

local function lines(player: Player?, list: { string })
	if player and #list > 0 then Feedback.To(player, "LootGained", { Lines = list }) end
end

local function notice(player: Player?, text: string)
	if player then Feedback.To(player, "Notice", { Text = text }) end
end

-- Criação de itens ------------------------------------------------------------------------

local function part(parent: Instance, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false   -- projéteis ignoram o loot
	p.CanTouch = false
	p.CastShadow = false
	for k, v in props do p[k] = v end
	p.Parent = parent
	return p
end

local function label(adornee: Part, text: string, color: Color3)
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(150, 24)
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.MaxDistance = 60
	bb.Adornee = adornee
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBold
	t.TextSize = 14
	t.TextColor3 = color
	t.TextStrokeTransparency = 0.5
	t.Text = text
	t.Parent = bb
	bb.Parent = adornee
end

local function worldIcon(adornee: Part, assetId: string, tint: Color3?)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Icon"
	bb.Size = UDim2.fromOffset(46, 46)
	bb.StudsOffset = Vector3.new(0, 5.6, 0)
	bb.MaxDistance = 90
	bb.Adornee = adornee
	local img = Instance.new("ImageLabel")
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.Image = assetId
	if tint then img.ImageColor3 = tint end
	img.Parent = bb
	bb.Parent = adornee
end

local function createItem(kind: string, position: Vector3, data, counted: boolean?)
	nextId += 1
	local model = Instance.new("Model")
	model.Name = kind .. nextId
	local base
	local hold, action, object = 0, "Coletar", kind

	if kind == "Orb" then
		local def = PowerRegistry.Get(data.PowerId)
		local color = CATEGORY_COLOR[def.Category]
		base = part(model, { Name = "Base", Shape = Enum.PartType.Ball, Size = Vector3.one * 2.2, Material = Enum.Material.Neon,
			Color = color, Position = position + Vector3.new(0, 2, 0) })
		label(base, def.Name, color)
		object = def.Name
	elseif kind == "Chest" then
		local gold = data.Tier >= 2
		base = part(model, { Name = "Base", Size = Vector3.new(3.5, 2.2, 2.4), Material = Enum.Material.Wood,
			Color = gold and Color3.fromRGB(190, 150, 40) or Color3.fromRGB(110, 70, 35), Position = position + Vector3.new(0, 1.1, 0) })
		part(model, { Name = "Trim", Size = Vector3.new(3.7, 0.5, 2.6), Material = Enum.Material.Metal,
			Color = Color3.fromRGB(230, 200, 90), Position = position + Vector3.new(0, 2.3, 0) })
		if data.Beacon then
			part(model, { Name = "Beacon", Size = Vector3.new(1, 60, 1), Material = Enum.Material.Neon, Transparency = 0.5,
				Color = Color3.fromRGB(255, 220, 90), Position = position + Vector3.new(0, 30, 0) })
		end
		object = gold and "Baú raro" or "Baú"
		action = "Abrir"
	elseif kind == "Altar" then
		part(model, { Name = "Pedestal", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 7, 7), Material = Enum.Material.Slate,
			Color = Color3.fromRGB(70, 70, 90), CFrame = CFrame.new(position + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, 0, math.pi / 2) })
		base = part(model, { Name = "Base", Shape = Enum.PartType.Ball, Size = Vector3.one * 2.6, Material = Enum.Material.Neon,
			Color = Color3.fromRGB(255, 90, 200), Position = position + Vector3.new(0, 3, 0) })
		object = "Altar"
		action = "Canalizar"
		hold = Config.Altar.HoldSeconds
	elseif kind == "Crystal" then
		base = part(model, { Name = "Base", Size = Vector3.new(1.4, 3, 1.4), Material = Enum.Material.Neon,
			Color = Color3.fromRGB(90, 220, 255), CFrame = CFrame.new(position + Vector3.new(0, 2, 0)) * CFrame.Angles(0.3, 0, 0.3) })
		object = "Cristal de energia"
	end

	if kind == "Orb" then
		worldIcon(base, Icons.ForPower(data.PowerId), CATEGORY_COLOR[PowerRegistry.Get(data.PowerId).Category])
	elseif kind == "Chest" then
		worldIcon(base, Icons.Get("Chest"), nil)
	elseif kind == "Altar" then
		worldIcon(base, Icons.Get("Crown"), Color3.fromRGB(255, 120, 215))
	elseif kind == "Crystal" then
		worldIcon(base, Icons.Get("Crystal"), Color3.fromRGB(110, 225, 255))
	end
	model.PrimaryPart = base
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F   -- E/Q/R são dos poderes
	prompt.Parent = base

	local item = { Kind = kind, Model = model, Base = base, Prompt = prompt, Position = position, Data = data,
		Taken = false, Claimed = false, Counted = counted == true, Token = token }
	items[model] = item
	if item.Counted then active[kind] += 1 end
	model.Parent = itemsFolder
	prompt.Triggered:Connect(function(player) LootService.Collect(item, player) end)
	return item
end

local function consume(item)
	if item.Taken then return end
	item.Taken = true
	if item.Counted then active[item.Kind] -= 1 end
	items[item.Model] = nil
	item.Model:Destroy()
end

LootService.CreateItem = createItem

local function pickPower(rarityWeights, exclude: { [string]: boolean }?): string?
	local rarity = pickWeighted(rarityWeights)
	local pool = {}
	for _, def in PowerRegistry.All() do
		if def.Rarity == rarity and not (exclude and exclude[def.Id]) then table.insert(pool, def.Id) end
	end
	if #pool == 0 then
		for _, def in PowerRegistry.All() do
			if not (exclude and exclude[def.Id]) then table.insert(pool, def.Id) end
		end
	end
	if #pool == 0 then return nil end
	return pool[rng:NextInteger(1, #pool)]
end

local function spillOrb(position: Vector3, powerId: string)
	local a = rng:NextNumber(0, math.pi * 2)
	return createItem("Orb", groundAt(position + Vector3.new(math.cos(a) * 4, 0, math.sin(a) * 4)), { PowerId = powerId }, false)
end

-- Pickup pendente (inventário cheio) ---------------------------------------------------------------

local function release(e)
	local p = e.PendingPickup
	if not p then return end
	e.PendingPickup = nil
	local item = p.Item
	if item and not item.Taken and item.Model.Parent then
		item.Claimed = false
		item.Prompt.Enabled = true
	end
	PowerService.Sync(e)
end

local function setPending(e, powerId: string, item)
	local pending = { PowerId = powerId, Item = item, ExpiresAt = Clock.Now() + Config.Pending.Seconds }
	e.PendingPickup = pending
	item.Claimed = true
	item.Prompt.Enabled = false
	PowerService.Sync(e)
	task.delay(Config.Pending.Seconds, function()
		if e.PendingPickup == pending then release(e) end
	end)
end

PowerService.PickupResolver = function(e, slot: number)
	local p = e.PendingPickup
	if not p then return end
	if slot == 0 then
		release(e)
		return
	end
	local ok = PowerService.Equip(e, p.PowerId, slot)
	if ok then
		e.PendingPickup = nil
		if p.Item then consume(p.Item) end
		PowerService.Sync(e)
		lines(e.Player, { "Poder: " .. PowerRegistry.Get(p.PowerId).Name })
	else
		release(e)
	end
end

-- "Equipped" | "Pending" | "Duplicate" | "Rejected"
local function grantPower(e, powerId: string, item): string
	local ok, why = PowerService.Equip(e, powerId)
	if ok then return "Equipped" end
	if why == "Duplicate" then return "Duplicate" end
	if why == "Full" and item and not e.PendingPickup then
		setPending(e, powerId, item)
		return "Pending"
	end
	return "Rejected"
end

-- Coletores por tipo ------------------------------------------------------------------------------

local handlers = {}

function handlers.Orb(item, e)
	local powerId = item.Data.PowerId
	local result = grantPower(e, powerId, item)
	if result == "Equipped" then
		consume(item)
		lines(e.Player, { "Poder: " .. PowerRegistry.Get(powerId).Name })
		return true
	elseif result == "Pending" then
		return true
	elseif result == "Duplicate" then
		notice(e.Player, "Você já possui este poder")
	end
	return false, result
end

local function giveFragment(e, out: { string })
	EvolutionService.GrantFragment(e)
	table.insert(out, "Fragmento de evolução")
end

local function giveCard(e, out: { string }, rarityOverride: string?)
	local id, rarity = CardService.Roll(rng)
	rarity = rarityOverride or rarity
	local ok = CardService.Grant(e, id, rarity)
	if ok then
		table.insert(out, ("Carta %s: %s"):format(CardConfig.RarityNames[rarity]:lower(), CardConfig.Cards[id].Name))
	else
		giveFragment(e, out) -- inventário de cartas cheio: vira fragmento
	end
end

local function givePowerFromChest(e, tier: number, position: Vector3, out: { string })
	local owned = ownedPowers(e)
	local powerId = pickPower(Config.Orb.TierRarityWeights[tier] or Config.Orb.TierRarityWeights[1], owned)
	if not powerId or owned[powerId] then
		giveFragment(e, out)
		return
	end
	local ok = PowerService.Equip(e, powerId)
	if ok then
		table.insert(out, "Poder: " .. PowerRegistry.Get(powerId).Name)
	else
		spillOrb(position, powerId) -- sem espaço: o poder cai no chão como orbe
		table.insert(out, "Orbe de " .. PowerRegistry.Get(powerId).Name .. " caiu no chão")
	end
end

local function giveResource(e, out: { string })
	if rng:NextNumber() < 0.5 then
		CombatService.Heal(e, Config.Chest.Resource.Heal)
		table.insert(out, ("+%d de vida"):format(Config.Chest.Resource.Heal))
	else
		local cur = EntityService.GetEnergy(e)
		e.Energy = math.min(e.EnergyMax, cur + Config.Chest.Resource.Energy)
		e.EnergyStamp = Clock.Now()
		PowerService.Sync(e)
		table.insert(out, ("+%d de energia"):format(Config.Chest.Resource.Energy))
	end
end

function handlers.Chest(item, e)
	local tier = item.Data.Tier
	local range = Config.Chest.Rolls[tier] or Config.Chest.Rolls[1]
	local n = rng:NextInteger(range[1], range[2])
	local out = {}
	for _ = 1, n do
		local kind = pickWeighted(Config.Chest.Weights)
		if kind == "Power" then givePowerFromChest(e, tier, item.Position, out)
		elseif kind == "Card" then giveCard(e, out)
		elseif kind == "Fragment" then giveFragment(e, out)
		else giveResource(e, out) end
	end
	Feedback.Broadcast("LootOpened", { Position = item.Position, Kind = "Chest" })
	consume(item)
	lines(e.Player, out)
	return true
end

local function armAltar(item, myToken: number)
	item.Cooling = false
	item.Prompt.Enabled = true
	item.Base.Color = Color3.fromRGB(255, 90, 200)
end

function handlers.Altar(item, e)
	if item.Cooling then return false, "Cooling" end
	item.Cooling = true
	item.Prompt.Enabled = false
	item.Base.Color = Color3.fromRGB(90, 90, 100)
	local out = {}

	local owned = ownedPowers(e)
	local powerId = pickPower({ Rare = 1 }, owned)
	if powerId and not owned[powerId] then
		local ok = PowerService.Equip(e, powerId)
		if ok then
			table.insert(out, "Poder: " .. PowerRegistry.Get(powerId).Name)
		else
			spillOrb(item.Position, powerId)
			table.insert(out, "Orbe de " .. PowerRegistry.Get(powerId).Name .. " caiu no chão")
		end
	else
		giveFragment(e, out)
	end
	giveCard(e, out, Config.Altar.CardRarity)

	Feedback.Broadcast("LootOpened", { Position = item.Position, Kind = "Altar" })
	lines(e.Player, out)

	local respawn = Config.Spawn.Respawn.Altar or 0
	if respawn > 0 then
		local myToken = item.Token
		task.delay(respawn, function()
			if token == myToken and not item.Taken and item.Model.Parent then armAltar(item, myToken) end
		end)
	else
		consume(item)
	end
	return true
end

function handlers.Crystal(item, e)
	local cur = EntityService.GetEnergy(e)
	e.Energy = math.min(e.EnergyMax, cur + Config.Events.Crystals.Energy)
	e.EnergyStamp = Clock.Now()
	EvolutionService.GrantEventReward(e)
	consume(item)
	PowerService.Sync(e)
	lines(e.Player, { ("+%d de energia"):format(Config.Events.Crystals.Energy), "Recompensa de evento" })
	return true
end

-- Coleta validada. Retorna ok, motivo.
function LootService.Collect(item, player: Player)
	if not item or item.Taken or item.Claimed or not item.Model.Parent then return false, "Unavailable" end
	if not MatchService.IsCombatAllowed() then return false, "NotAllowed" end
	local e = player and EntityService.GetFromPlayer(player)
	if not e or not e.Alive then return false, "NoEntity" end
	if (e.Root.Position - item.Base.Position).Magnitude > Config.PickupDistance then return false, "TooFar" end
	local handler = handlers[item.Kind]
	if not handler then return false, "UnknownKind" end
	return handler(item, e)
end

-- Distribuição inicial ---------------------------------------------------------------------------------

local function parseAllowed(str: string?): { [string]: boolean }
	local set = {}
	for word in string.gmatch(str or "Orb,Chest", "[^,%s]+") do set[word] = true end
	return set
end

local function spawnAtPoint(point: BasePart)
	local pos = groundAt(point.Position)
	local lootType = point:GetAttribute("LootType")
	if lootType == "Altar" then
		if active.Altar < Config.Spawn.MaxActive.Altar then createItem("Altar", pos, {}, true) end
		return
	end
	local tier = point:GetAttribute("Tier") or 1
	if rng:NextNumber() > (Config.Spawn.Chance[tier] or 0.5) then return end
	local allowed = parseAllowed(point:GetAttribute("AllowedTypes"))
	for kind in allowed do
		if (active[kind] or math.huge) >= (Config.Spawn.MaxActive[kind] or 0) then allowed[kind] = nil end
	end
	local kind = pickWeighted(Config.Spawn.TypeWeights, allowed)
	if kind == "Orb" then
		local id = pickPower(Config.Orb.TierRarityWeights[tier] or Config.Orb.TierRarityWeights[1])
		if id then createItem("Orb", pos, { PowerId = id }, true) end
	elseif kind == "Chest" then
		createItem("Chest", pos, { Tier = tier }, true)
	end
end

-- Eventos ---------------------------------------------------------------------------------------------

local function sectorName(pos: Vector3): string
	local d = pos - Config.Area.Center
	local ns = d.Z < -Config.Area.Radius * 0.25 and "Norte" or (d.Z > Config.Area.Radius * 0.25 and "Sul" or "")
	local ew = d.X > Config.Area.Radius * 0.25 and "Leste" or (d.X < -Config.Area.Radius * 0.25 and "Oeste" or "")
	local s = ns .. (ns ~= "" and ew ~= "" and "-" or "") .. ew
	return s ~= "" and s or "Centro"
end

local function announce(text: string)
	Feedback.Broadcast("Announce", { Text = text, Seconds = 5 })
end

function LootService.StrikeMeteor(position: Vector3)
	local cfg = Config.Events.Meteor
	for _, e in EntityService.InRadius(position, cfg.Radius) do
		CombatService.ApplyDamage(e, cfg.Damage, { PowerId = "Meteor" })
	end
	Feedback.Broadcast("Area", { PowerId = "Meteor", Position = position, Radius = cfg.Radius })
	return createItem("Crystal", position, {}, false)
end

local events = {}

function events.MeteorShower(myToken: number)
	local cfg = Config.Events.Meteor
	announce("Chuva de meteoros!")
	for _ = 1, cfg.Count do
		if token ~= myToken then return end
		local pos = randomPoint()
		Feedback.Broadcast("MeteorWarn", { Position = pos, Radius = cfg.Radius, Delay = cfg.WarnSeconds })
		task.delay(cfg.WarnSeconds, function()
			if token == myToken then LootService.StrikeMeteor(pos) end
		end)
		task.wait(cfg.Spacing)
	end
end

function events.SupplyCapsule(myToken: number)
	local pos = randomPoint()
	announce("Cápsula de suprimentos caiu no setor " .. sectorName(pos))
	if token == myToken then
		createItem("Chest", pos, { Tier = Config.Events.Capsule.Tier, Beacon = true }, false)
	end
end

function events.EnergyCrystals(myToken: number)
	local cfg = Config.Events.Crystals
	local center = randomPoint()
	announce("Cristais de energia surgiram no setor " .. sectorName(center))
	local created = {}
	for _ = 1, cfg.Count do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = cfg.ClusterRadius * math.sqrt(rng:NextNumber())
		table.insert(created, createItem("Crystal", groundAt(center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)), {}, false))
	end
	task.delay(cfg.Lifetime, function()
		if token ~= myToken then return end
		for _, it in created do consume(it) end
	end)
end

LootService.Events = events

local function scheduleEvents(myToken: number)
	task.spawn(function()
		task.wait(Config.Events.FirstDelay * rng:NextNumber(0.8, 1.2))
		while token == myToken and running do
			local name = pickWeighted(Config.Events.Weights)
			if name and events[name] then
				local ok, err = pcall(events[name], myToken)
				if not ok then warn("[LootService] evento " .. name .. ": " .. tostring(err)) end
			end
			task.wait(rng:NextNumber(Config.Events.Interval[1], Config.Events.Interval[2]))
		end
	end)
end

-- Ciclo de vida -----------------------------------------------------------------------------------------

function LootService.Cleanup()
	token += 1
	running = false
	for _, item in table.clone(items) do consume(item) end
	for k in active do active[k] = 0 end
	itemsFolder:ClearAllChildren()
end

function LootService.StartMatch(seed: number?, withEvents: boolean?)
	LootService.Cleanup()
	token += 1
	running = true
	rng = Random.new(seed or os.time())

	local points = {}
	for _, p in Workspace.LootPoints:GetChildren() do
		if p:IsA("BasePart") then table.insert(points, p) end
	end
	-- embaralha para que os limites por tipo não favoreçam sempre os mesmos pontos
	for i = #points, 2, -1 do
		local j = rng:NextInteger(1, i)
		points[i], points[j] = points[j], points[i]
	end
	for _, p in points do spawnAtPoint(p) end
	if withEvents ~= false then scheduleEvents(token) end
	return #points
end

function LootService.GetToken(): number
	return token
end

function LootService.IsRunning(): boolean
	return running
end

-- Poderes de quem é eliminado viram orbes no local da morte.
EntityService.Died:Connect(function(e)
	if e.PendingPickup then release(e) end
	if not running or not Config.DropOnDeath then return end
	local pos = e.Root.Position
	for i = 1, Balance.Slots do
		local s = e.Slots[i]
		if s then spillOrb(pos, s.Id) end
	end
end)

MatchService.StateChanged:Connect(function(state)
	if state == "InMatch" then
		LootService.StartMatch()
	elseif running then
		LootService.Cleanup()
	end
end)

return LootService
