-- Loot do mapa: orbes de poder, caixas de suprimentos (cartas e mais) e cristais de energia, mais eventos temporários
-- (meteoros, cristais).
-- O servidor decide tudo: o ProximityPrompt só avisa que alguém tentou coletar; distância, estado e
-- disponibilidade são revalidados em Collect(). O orbe no servidor é só o ponto de coleta (invisível, com os
-- atributos Kind e PowerId); a arte, a flutuação, o VFX e o nome ficam no cliente (Client/VFX/LootOrbVFX).
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Config = require(RS.Shared.Config.Loot)
local Balance = require(RS.Shared.Config.Balance)
local CardsConfig = require(RS.Shared.Config.Cards)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Clock = require(RS.Shared.Utilities.Clock)
local Icons = require(RS.Shared.Config.Icons)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local PowerService = require(script.Parent.Parent.Powers.PowerService)
local EvolutionService = require(script.Parent.Parent.Evolution.EvolutionService)
local CardService = require(script.Parent.Parent.Cards.CardService)
local ConsumableService = require(script.Parent.ConsumableService)
local MatchService = require(script.Parent.Parent.Match.MatchService)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local MatchLog = require(script.Parent.Parent.Core.MatchLog)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local MapInteraction = require(script.Parent.Parent.Powers.MapInteraction)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)
local Validate = require(RS.Shared.Utilities.Validate)

local LootService = {}

local itemsFolder = Workspace:FindFirstChild("LootItems") or Instance.new("Folder")
itemsFolder.Name = "LootItems"
itemsFolder.Parent = Workspace

local items = {}          -- [Model] = item
local active = { Orb = 0, Crate = 0 }
local nextId = 0
local token = 0
local running = false
local rng = Random.new()
local channels = setmetatable({}, { __mode = "k" }) -- [entidade] = { Item, Start }: quem está segurando F numa orbe

LootService.Items = items

-- Marcadores das orbes para o MAPA: com StreamingEnabled o cliente não enxerga as orbes longe, então cada orbe ganha um
-- Vector3Value em ReplicatedStorage.LootMarkers (nome = nome da orbe, atributo PowerId). Nasce e some junto com a orbe.
local markersFolder = RS:FindFirstChild("LootMarkers") or Instance.new("Folder")
markersFolder.Name = "LootMarkers"
markersFolder.Parent = RS

-- Alertas de coleta para o MAPA: quem começa a segurar F numa orbe vira um Vector3Value em ReplicatedStorage.LootAlerts (posição da
-- orbe, atributo State = "Channel" enquanto segura; "Done" / "Cancel" depois, quando fica um tempo e some sozinho).
local alertsFolder = RS:FindFirstChild("LootAlerts") or Instance.new("Folder")
alertsFolder.Name = "LootAlerts"
alertsFolder.Parent = RS

-- Utilidades ---------------------------------------------------------------------------

local function pickWeighted(weights: { [string]: number }, allowed: { [string]: boolean }?, random: Random?): string?
	local r0 = random or rng
	local total = 0
	for k, w in weights do
		if not allowed or allowed[k] then total += w end
	end
	if total <= 0 then return nil end
	local r = r0:NextNumber(0, total)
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

-- Posição de um ponto do mapa. Telhado: como está. Rua e INTERIOR: procura o piso logo abaixo do ponto (começar bem acima, como
-- groundAt, jogaria no telhado o que é de dentro do prédio).
local function pointPosition(point: BasePart): Vector3
	if point:GetAttribute("Roof") then return point.Position end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { itemsFolder }
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(point.Position + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), params)
	return hit and hit.Position or point.Position
end

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Zona segura atual (centro, raio): a da partida (ZoneState) ou, sem zona ativa, a área inteira do mapa.
local function zoneNow(): (Vector3, number)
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
	end
	return center, radius
end

-- Eventos caem dentro da zona segura atual (quando existe), nunca fora dela.
local function randomPoint(): Vector3
	local center, radius = zoneNow()
	if RS:FindFirstChild("ZoneState") and RS.ZoneState:GetAttribute("Active") then radius *= 0.9 end
	local a = rng:NextNumber(0, math.pi * 2)
	local r = radius * math.sqrt(rng:NextNumber())
	return groundAt(center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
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

-- Caixa de suprimentos: clone de ServerStorage.LootCrate (Body + Lid + Body_Part2), aumentado por Config.Crate.Scale, no chão
-- (ou telhado) em `position`, girado em `yaw`. Sem o modelo no lugar, cai numa caixa simples (e avisa uma vez).
local crateWarned = false
local function buildCrate(position: Vector3, yaw: number?): (Model, BasePart)
	local template = ServerStorage:FindFirstChild("LootCrate")
	local model: Model
	if template and template:IsA("Model") and template:FindFirstChild("Body") then
		model = template:Clone()
	else
		if not crateWarned then
			crateWarned = true
			warn("[LootService] ServerStorage.LootCrate não existe: usando uma caixa simples no lugar")
		end
		model = Instance.new("Model")
		local body = part(model, { Name = "Body", Size = Vector3.new(2.2, 1.4, 5.1), Material = Enum.Material.Wood,
			Color = Color3.fromRGB(150, 105, 60), CFrame = CFrame.new(0, 0.7, 0) })
		part(model, { Name = "Lid", Size = Vector3.new(2.2, 0.5, 4.9), Material = Enum.Material.Wood,
			Color = Color3.fromRGB(125, 85, 48), CFrame = CFrame.new(0, 1.65, 0) })
		model.PrimaryPart = body
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, false, false -- projéteis e corpos atravessam (como a orbe)
		end
	end
	model:ScaleTo(Config.Crate.Scale)
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, yaw or 0, 0))
	local cf, size = model:GetBoundingBox()
	model:PivotTo(model:GetPivot() + Vector3.new(position.X - cf.Position.X, position.Y - (cf.Position.Y - size.Y / 2), position.Z - cf.Position.Z))
	local base = model:FindFirstChild("Body") :: BasePart
	model.PrimaryPart = base
	return model, base
end

local function crateIcon(adornee: BasePart)
	local bb = Instance.new("BillboardGui")
	bb.Name = "Icon"
	bb.Size = UDim2.fromOffset(40, 40)
	bb.StudsOffset = Vector3.new(0, 3.4, 0)
	bb.MaxDistance = Config.Crate.IconMaxDistance
	bb.AlwaysOnTop = true
	bb.Adornee = adornee
	local img = Instance.new("ImageLabel")
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.Image = Icons.Get("Chest")
	img.Parent = bb
	bb.Parent = adornee
end

local function createItem(kind: string, position: Vector3, data, counted: boolean?)
	nextId += 1
	local model = if kind == "Crate" then nil else Instance.new("Model")
	local base
	local object = kind

	if kind == "Orb" then
		-- só o ponto de coleta: invisível. O cliente desenha a esfera, o VFX e o nome do poder (LootOrbVFX).
		local def = PowerRegistry.Get(data.PowerId)
		base = part(model, { Name = "Base", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.2, Transparency = 1,
			Position = position + Vector3.new(0, 3, 0) })
		model:SetAttribute("Kind", "Orb")
		model:SetAttribute("PowerId", data.PowerId)
		object = "" -- o nome fica sobre o orbe, não no prompt
	elseif kind == "Crate" then
		model, base = buildCrate(position, data and data.Yaw)
		model:SetAttribute("Kind", "Crate")
		crateIcon(base)
		object = "Caixa de suprimentos"
	elseif kind == "Card" then
		-- só o ponto de coleta, invisível (flutua Hover acima do chão): o cliente desenha a carta, a aura e a animação (VFX/CardDropVFX)
		local def = CardsConfig.Cards[data.CardId]
		base = part(model, { Name = "Base", Size = Vector3.one * 1.4, Transparency = 1,
			Position = position + Vector3.new(0, Config.Crate.CardDrop.Hover, 0) })
		model:SetAttribute("Kind", "Card")
		model:SetAttribute("CardId", data.CardId)
		model:SetAttribute("Rarity", data.Rarity)
		model:SetAttribute("From", data.From or base.Position)   -- de onde saltou (a caixa)
		model:SetAttribute("Born", Workspace:GetServerTimeNow())
		object = ("%s (%s)"):format(def.Name, CardsConfig.RarityNames[data.Rarity] or data.Rarity)
	elseif kind == "Capsule" then
		-- só o ponto de coleta, invisível (flutua Hover acima do chão): o cliente desenha o consumível e a luz (VFX/CapsuleDropVFX)
		local def = Config.Consumables.Kinds[data.CapsuleKind]
		base = part(model, { Name = "Base", Size = Vector3.one * 1.2, Transparency = 1,
			Position = position + Vector3.new(0, Config.Consumables.Hover, 0) })
		model:SetAttribute("Kind", "Capsule")
		model:SetAttribute("CapsuleKind", data.CapsuleKind)
		model:SetAttribute("From", data.From or base.Position)   -- de onde saltou (a caixa)
		model:SetAttribute("Born", Workspace:GetServerTimeNow())
		object = def.Name
	elseif kind == "Crystal" then
		base = part(model, { Name = "Base", Size = Vector3.new(1.4, 3, 1.4), Material = Enum.Material.Neon,
			Color = Color3.fromRGB(90, 220, 255), CFrame = CFrame.new(position + Vector3.new(0, 2, 0)) * CFrame.Angles(0.3, 0, 0.3) })
		worldIcon(base, Icons.Get("Crystal"), Color3.fromRGB(110, 225, 255))
		object = "Cristal de energia"
	end

	model.Name = kind .. nextId
	model.PrimaryPart = base
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = kind == "Crate" and "Abrir" or ((kind == "Card" or kind == "Capsule") and "Pegar" or "Coletar")
	prompt.ObjectText = object
	prompt.HoldDuration = kind == "Orb" and Config.Orb.CollectSeconds or (kind == "Crate" and Config.Crate.CollectSeconds or 0)
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F   -- E/Q/R são dos poderes
	prompt.Parent = base

	local item = { Kind = kind, Model = model, Base = base, Prompt = prompt, Position = position, Data = data,
		Taken = false, Claimed = false, Counted = counted == true, Token = token }
	items[model] = item
	if item.Counted then active[kind] += 1 end
	if kind == "Orb" or kind == "Crate" then
		local marker = Instance.new("Vector3Value")
		marker.Name = model.Name
		marker.Value = position
		marker:SetAttribute("Kind", kind)
		marker:SetAttribute("PowerId", data.PowerId)
		marker.Parent = markersFolder
		item.Marker = marker
	end
	model.Parent = itemsFolder
	if kind == "Card" or kind == "Capsule" then
		-- durante o salto da caixa ainda não dá para pegar
		prompt.Enabled = false
		task.delay(Config.Crate.CardDrop.PopSeconds, function()
			if not item.Taken and not item.Claimed and model.Parent then prompt.Enabled = true end
		end)
	end
	if kind == "Orb" or kind == "Crate" then
		prompt.PromptButtonHoldBegan:Connect(function(player) LootService.BeginHold(item, player) end)
		prompt.PromptButtonHoldEnded:Connect(function(player) LootService.EndHold(item, player) end)
		prompt.Triggered:Connect(function(player) LootService.CompleteHold(item, player) end)
	else
		prompt.Triggered:Connect(function(player) LootService.Collect(item, player) end)
	end
	return item
end

local function consume(item)
	if item.Taken then return end
	item.Taken = true
	if item.Counted then active[item.Kind] -= 1 end
	items[item.Model] = nil
	if item.Marker then item.Marker:Destroy() end
	item.Model:Destroy()
end

LootService.CreateItem = createItem

-- Aceita um Player (remotes/prompts) ou direto uma entidade (bots, que coletam pelas mesmas regras e validações).
local function resolveEntity(who)
	if who == nil then return nil end
	if typeof(who) == "Instance" then return EntityService.GetFromPlayer(who :: Player) end
	return who
end

-- Coleta de orbe com tempo (segurar F) ----------------------------------------------------------------------------
-- BeginHold/EndHold/CompleteHold ligam ao ProximityPrompt. O servidor mede o tempo desde o início da segurada e cancela
-- se o jogador sofrer dano ou morrer; quem foi cancelado tem de soltar e segurar F de novo. O cliente só desenha
-- (braço esticado, fluxo de energia, barra e brilho final: Client/VFX/LootOrbVFX) a partir dos eventos OrbChannel.
local function holdSeconds(item): number
	return item.Kind == "Crate" and Config.Crate.CollectSeconds or Config.Orb.CollectSeconds
end
LootService.HoldSeconds = holdSeconds

local function endChannel(e, reason: string)
	local ch = channels[e]
	if not ch then return end
	channels[e] = nil
	local alert = ch.Alert
	if alert then
		if reason == "Restart" then
			alert:Destroy() -- (o BeginHold cria um novo logo em seguida)
		else
			local done = reason == "Done"
			alert:SetAttribute("State", done and "Done" or "Cancel")
			alert:SetAttribute("EndedAt", Clock.Now())
			task.delay(done and Config.Orb.AlertDoneSeconds or Config.Orb.AlertCancelSeconds, function()
				if alert.Parent then alert:Destroy() end
			end)
		end
	end
	if ch.Item.Kind == "Crate" then
		Feedback.Broadcast("CrateChannel", { Model = e.Model, Crate = ch.Item.Model, Active = false, Reason = reason })
	else
		Feedback.Broadcast("OrbChannel", { Model = e.Model, Orb = ch.Item.Model, Active = false, Reason = reason })
	end
end

-- Vira a caixa para quem vai abri-la: a tampa gira na borda -X e levanta o lado +X, então o +X (a face livre) tem de
-- apontar para o jogador: a tampa abre "para o lado dele", sem lhe dar as costas, e ele vê o interior. Só vira se mais
-- ninguém está abrindo a mesma caixa (não desfaz o giro de outro). Gira em torno do centro da caixa, em ~0.25 s.
local function faceCrateTo(item, e)
	local model, lid = item.Model, item.Model:FindFirstChild("Lid")
	if not (lid and lid:IsA("BasePart")) then return end
	for other, ch in channels do
		if other ~= e and ch.Item == item then return end
	end
	local center = model:GetBoundingBox().Position
	local want = e.Root.Position - center
	want = Vector3.new(want.X, 0, want.Z)
	local cur = lid.CFrame.RightVector
	cur = Vector3.new(cur.X, 0, cur.Z)
	if want.Magnitude < 0.1 or cur.Magnitude < 0.1 then return end
	local delta = math.atan2(cur:Cross(want.Unit).Y, cur.Unit:Dot(want.Unit))
	if math.abs(delta) < math.rad(3) then return end
	local start = model:GetPivot()
	local pivotAt = CFrame.new(center)
	local value = Instance.new("NumberValue")
	value.Parent = model
	local tween = TweenService:Create(value, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = delta })
	value.Changed:Connect(function(a)
		if model.Parent then model:PivotTo(pivotAt * CFrame.Angles(0, a, 0) * pivotAt:Inverse() * start) end
	end)
	tween.Completed:Once(function() value:Destroy() end)
	tween:Play()
end

function LootService.BeginHold(item, player: any)
	local e = resolveEntity(player)
	if not e or not e.Alive or not item or item.Taken or item.Claimed or not item.Model.Parent then return false end
	if not MatchService.CanLoot(e) then return false end
	if (e.Root.Position - item.Base.Position).Magnitude > Config.PickupDistance then return false end
	if item.Kind == "Crate" then faceCrateTo(item, e) end
	endChannel(e, "Restart")
	local alert = Instance.new("Vector3Value")
	alert.Name = "Alert" .. e.Model.Name .. "_" .. math.floor(Clock.Now() * 10)
	alert.Value = item.Position
	alert:SetAttribute("State", "Channel")
	alert.Parent = alertsFolder
	local mine = { Item = item, Start = Clock.Now(), Alert = alert }
	channels[e] = mine
	-- rede de segurança: se o jogador sair/sumir no meio, o canal e o alerta não ficam presos
	task.delay(holdSeconds(item) + 3, function()
		if channels[e] == mine then endChannel(e, "Timeout") end
	end)
	if item.Kind == "Crate" then
		Feedback.Broadcast("CrateChannel", { Model = e.Model, Crate = item.Model, Active = true, Seconds = holdSeconds(item) })
	else
		Feedback.Broadcast("OrbChannel", { Model = e.Model, Orb = item.Model, PowerId = item.Data.PowerId, Active = true,
			Seconds = Config.Orb.CollectSeconds })
	end
	return true
end

function LootService.EndHold(item, player: any)
	local e = resolveEntity(player)
	local ch = e and channels[e]
	if not (ch and ch.Item == item) then return end
	if Clock.Now() - ch.Start >= holdSeconds(item) * 0.8 then
		-- o motor dispara HoldEnded no MESMO instante do Triggered, e ANTES dele (medido no Studio): se já segurou o tempo,
		-- mantém o canal por um instante para o Triggered chegar; se ele não vier, fecha.
		task.delay(0.5, function()
			if channels[e] == ch then endChannel(e, "Released") end
		end)
	else
		endChannel(e, "Released")
	end
end

-- o prompt completou a segurada: só vale se o servidor viu o início há tempo suficiente e nada cancelou
function LootService.CompleteHold(item, player: any)
	local e = resolveEntity(player)
	if not e then return false, "NoEntity" end
	local ch = channels[e]
	local valid = ch ~= nil and ch.Item == item and Clock.Now() - ch.Start >= holdSeconds(item) * 0.8
	endChannel(e, valid and "Done" or "Rejected")
	if not valid then return false, "NotHeld" end
	return LootService.Collect(item, player)
end

function LootService.IsChanneling(e): boolean
	return channels[e] ~= nil
end

CombatService.DamageDealt:Connect(function(victim, _source, amount)
	if amount and amount > 0 and channels[victim] then endChannel(victim, "Damaged") end
end)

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

-- Soltar do inventário (arrastar para fora do painel) -------------------------------------------------------------
-- O poder sai do slot e cai no chão à frente do jogador como uma orbe NOVA (Nv1, sem XP nem melhorias), que qualquer um pode coletar.
local function dropPoint(e): Vector3
	local root = e.Root
	local flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	flat = flat.Magnitude > 0.01 and flat.Unit or Vector3.new(0, 0, -1)
	local from = root.Position + flat * Config.Drop.Distance
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { itemsFolder, e.Model }
	local hit = Workspace:Raycast(from, Vector3.new(0, -25, 0), params)
	return hit and hit.Position or (root.Position - Vector3.new(0, 3, 0))
end

-- Retorna ok, motivo, item
function LootService.DropPower(e, slot, powerId)
	if type(powerId) ~= "string" then return false, "BadPower" end
	local ok, why = PowerService.RemoveSlot(e, slot, powerId)
	if not ok then return false, why end
	local item = createItem("Orb", dropPoint(e), { PowerId = powerId }, false)
	lines(e.Player, { "Poder jogado no chão: " .. PowerRegistry.Get(powerId).Name })
	return true, nil, item
end

-- Carta no chão: a ligação (remote, validação, limite) já está pronta; falta o item de carta no mundo.
function LootService.DropCard(e, uid)
	if not Config.Drop.Cards then return false, "Disabled" end
	return false, "NotImplemented"
end

Remotes.DropPower.OnServerEvent:Connect(function(player: Player, slot, powerId)
	if not RateLimiter.Check(player, "DropPower") then return end
	local e = EntityService.GetFromPlayer(player)
	if not e then return end
	LootService.DropPower(e, slot, powerId)
end)

Remotes.DropCard.OnServerEvent:Connect(function(player: Player, uid)
	if not RateLimiter.Check(player, "DropCard") then return end
	if not Validate.IsInt(uid, 1, 1e9) then return end
	local e = EntityService.GetFromPlayer(player)
	if not e or not e.Alive then return end
	LootService.DropCard(e, uid)
end)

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
		Feedback.Broadcast("OrbCollected", { Model = e.Model, PowerId = p.PowerId })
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
		Feedback.Broadcast("OrbCollected", { Model = e.Model, PowerId = powerId })
		lines(e.Player, { "Poder: " .. PowerRegistry.Get(powerId).Name })
		return true
	elseif result == "Pending" then
		return true
	elseif result == "Duplicate" then
		notice(e.Player, "Você já possui este poder")
	end
	return false, result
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

-- Caixa de suprimentos ---------------------------------------------------------------------------------------------
-- Sorteia o que sai de uma caixa: de Rolls.Min a Rolls.Max coisas, cada uma pelo peso de Contents.Weights (Card / Fragment /
-- Energy / Heal); carta tem raridade (CardRarityWeights) e id (CardWeights, padrão 1 cada). Retorna a lista de entradas
-- { Type, CardId?, Rarity? }. `random` só para testes (mesma semente, mesmo resultado).
function LootService.RollCrate(random: Random?)
	local cfg = Config.Crate
	local r = random or rng
	local out = {}
	for _ = 1, r:NextInteger(cfg.Rolls.Min, cfg.Rolls.Max) do
		local kind = pickWeighted(cfg.Contents.Weights, nil, r) or cfg.Contents.Fallback
		if kind == "Card" then
			local weights = {}
			for id in CardsConfig.Cards do weights[id] = cfg.CardWeights[id] or 1 end
			table.insert(out, { Type = "Card", CardId = pickWeighted(weights, nil, r), Rarity = pickWeighted(cfg.CardRarityWeights, nil, r) })
		else
			table.insert(out, { Type = kind })
		end
	end
	return out
end

-- Entrada do sorteio que age na hora: só o fragmento de evolução (sem poder para evoluir ele não rende nada e vira um consumível de
-- energia, o Contents.Fallback). Vida e energia NÃO entram direto: saem da caixa como consumíveis físicos (ver dropLoot).
-- Devolve o texto para o jogador e, quando o fragmento não rendeu, a entrada que o substitui.
local function applyCrateEntry(e, entry): (string?, any?)
	if entry.Type == "Fragment" then
		if EvolutionService.GrantFragment(e) > 0 then return "Fragmento de evolução", nil end
		local fb = Config.Crate.Contents.Fallback
		return nil, { Type = (fb == "Card" or fb == "Fragment") and "Energy" or fb }
	end
	return nil, entry
end

-- A caixa aberta fica no chão (tampa levantada) por Crate.OpenedSeconds; não vale mais como loot.
local function openCrate(item)
	if item.Taken then return end
	item.Taken = true
	if item.Counted then active.Crate -= 1 end
	items[item.Model] = nil
	if item.Marker then item.Marker:Destroy() item.Marker = nil end
	item.Prompt.Enabled = false
	local icon = item.Base:FindFirstChild("Icon")
	if icon then icon:Destroy() end
	local model = item.Model
	local lid = model:FindFirstChild("Lid")
	if lid and lid:IsA("BasePart") then
		-- a tampa gira em torno da borda do lado -X (ao longo do comprimento) e levanta o lado +X
		local hx, hy = lid.Size.X / 2, -lid.Size.Y / 2
		local open = lid.CFrame * CFrame.new(-hx, hy, 0) * CFrame.Angles(0, 0, math.rad(105)) * CFrame.new(hx, -hy, 0)
		TweenService:Create(lid, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { CFrame = open }):Play()
	end
	task.delay(Config.Crate.OpenedSeconds, function()
		if model.Parent then model:Destroy() end
	end)
end

-- Onde a carta cai: a superfície (chão ou telhado) logo abaixo de `pos`, a partir de uma altura perto da caixa
local function surfaceNear(pos: Vector3, refY: number): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { itemsFolder }
	local hit = Workspace:Raycast(Vector3.new(pos.X, refY + 6, pos.Z), Vector3.new(0, -14, 0), params)
	return hit and hit.Position or Vector3.new(pos.X, refY, pos.Z)
end

-- As cartas e os consumíveis sorteados saltam da caixa aberta e caem em volta dela, cada um um item físico (Kind "Card" ou "Capsule")
-- que se pega com F. entry = { Type = "Card", CardId, Rarity } | { Type = "Heal" | "Energy" } (consumível de vida / de energia).
local CAPSULE_OF = { Heal = "Health", Energy = "Energy" }
local function dropLoot(crate, drops)
	local cfg = Config.Crate.CardDrop
	local myToken = token
	local origin = crate.Base.Position + Vector3.new(0, 1.5, 0)
	local center = crate.Position
	task.delay(cfg.Delay, function()
		if token ~= myToken or not running then return end
		local a0 = rng:NextNumber(0, math.pi * 2)
		for i, entry in drops do
			local a = a0 + (i - 1) * math.pi * 2 / #drops + rng:NextNumber(-0.35, 0.35)
			local r = rng:NextNumber(cfg.MinRadius, cfg.MaxRadius)
			local at = surfaceNear(center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), center.Y)
			if entry.Type == "Card" then
				createItem("Card", at, { CardId = entry.CardId, Rarity = entry.Rarity, From = origin }, false)
			else
				createItem("Capsule", at, { CapsuleKind = CAPSULE_OF[entry.Type], From = origin }, false)
			end
		end
	end)
end

function handlers.Crate(item, e)
	local entries = (item.Data and item.Data.Contents) or LootService.RollCrate()
	local got, drops, nCards, nCaps = {}, {}, 0, 0
	for _, entry in entries do
		local text, rest = applyCrateEntry(e, entry)
		if text then table.insert(got, text) end
		if rest then
			if rest.Type == "Card" and CardsConfig.Cards[rest.CardId] and CardsConfig.Cards[rest.CardId].Values[rest.Rarity] then
				table.insert(drops, rest)
				nCards += 1
			elseif CAPSULE_OF[rest.Type] then
				table.insert(drops, rest)
				nCaps += 1
			else
				-- entrada inválida (carta que não existe...): vira um consumível de energia
				table.insert(drops, { Type = "Energy" })
				nCaps += 1
			end
		end
	end
	PowerService.Sync(e)
	openCrate(item)
	if #drops > 0 then
		dropLoot(item, drops)
		if nCards > 0 then table.insert(got, nCards == 1 and "Uma carta saiu da caixa" or ("%d cartas saíram da caixa"):format(nCards)) end
		if nCaps > 0 then table.insert(got, nCaps == 1 and "Um consumível saiu da caixa" or ("%d consumíveis saíram da caixa"):format(nCaps)) end
	end
	Feedback.Broadcast("CrateOpened", { Crate = item.Model, Position = item.Position, Model = e.Model })
	lines(e.Player, got)
	return true
end

-- Carta no chão: pegar (F na hora) entrega ao jogador pelo CardService (tetos e MaxCards valem); cartas cheias: fica no chão.
function handlers.Card(item, e)
	local def = CardsConfig.Cards[item.Data.CardId]
	local ok, why = CardService.Grant(e, item.Data.CardId, item.Data.Rarity)
	if not ok then
		if why == "Full" then notice(e.Player, ("Cartas cheias (máximo %d)"):format(CardsConfig.MaxCards)) end
		return false, why
	end
	consume(item)
	Feedback.Broadcast("CardCollected", { Model = e.Model, Position = item.Position, CardId = item.Data.CardId, Rarity = item.Data.Rarity })
	lines(e.Player, { ("Carta: %s (%s)"):format(def.Name, CardsConfig.RarityNames[item.Data.Rarity] or item.Data.Rarity) })
	return true
end

-- Consumível no chão: pegar (F na hora) guarda na mochila (ConsumableService); sem espaço para o tipo: fica no chão e avisa.
function handlers.Capsule(item, e)
	local kind = item.Data.CapsuleKind
	local def = Config.Consumables.Kinds[kind]
	local ok, why = ConsumableService.Grant(e, kind)
	if not ok then
		if why == "Full" then notice(e.Player, "Sem espaço para consumíveis (use uma antes)") end
		return false, why
	end
	consume(item)
	Feedback.Broadcast("CapsuleCollected", { Model = e.Model, Position = item.Position, CapsuleKind = kind })
	lines(e.Player, { ("%s guardada"):format(def.Name) })
	return true
end

-- Coleta validada. Retorna ok, motivo.
function LootService.Collect(item, player: any)
	if not item or item.Taken or item.Claimed or not item.Model.Parent then return false, "Unavailable" end
	local e = resolveEntity(player)
	if not e or not e.Alive then return false, "NoEntity" end
	if not MatchService.CanLoot(e) then return false, "NotAllowed" end
	if (e.Root.Position - item.Base.Position).Magnitude > Config.PickupDistance then return false, "TooFar" end
	local handler = handlers[item.Kind]
	if not handler then return false, "UnknownKind" end
	local powerId = item.Data and item.Data.PowerId
	local kind = item.Kind
	local ok, why = handler(item, e)
	if ok then MatchLog.Loot(e, kind, powerId) end
	return ok, why
end

-- Distribuição inicial ---------------------------------------------------------------------------------

local function parseAllowed(str: string?): { [string]: boolean }
	local set = {}
	for word in string.gmatch(str or "Orb", "[^,%s]+") do set[word] = true end
	return set
end

-- Pontos de telhado (Roof = true) já estão em cima do telhado: usa a posição deles como está. Fazer raio para baixo a partir
-- de 60 studs acima poderia começar dentro/acima de uma peça maior e "cair" no teto de outro prédio.
local function spawnOrbAt(point: BasePart): boolean
	if active.Orb >= Config.Spawn.MaxActive.Orb then return false end
	local tier = point:GetAttribute("Tier") or 1
	local id = pickPower(Config.Orb.TierRarityWeights[tier] or Config.Orb.TierRarityWeights[1])
	if not id then return false end
	local pos = pointPosition(point)
	createItem("Orb", pos, { PowerId = id }, true)
	return true
end

-- Escolhe `want` pontos com afastamento mínimo entre eles (rejeição, estilo blue noise): o loot se espalha pelo mapa em vez
-- de formar bolos. Telhados recebem a cota RoofShare e o tier 2 do chão (centro urbano) a cota Tier2Share. Se não couber, o
-- afastamento relaxa 30% por rodada.
local function selectPoints(points: { BasePart }, want: number): { BasePart }
	local cfg = Config.Spawn
	local tier1, tier2, roofs = {}, {}, {}
	for _, p in points do
		if p:GetAttribute("LootType") ~= "Altar" and parseAllowed(p:GetAttribute("AllowedTypes")).Orb then
			if p:GetAttribute("Roof") then
				table.insert(roofs, p)
			else
				table.insert(((p:GetAttribute("Tier") or 1) >= 2) and tier2 or tier1, p)
			end
		end
	end
	local chosen, used = {}, {}
	local function fill(list: { BasePart }, quota: number)
		local got, spacing = 0, cfg.MinSpacing
		for _ = 1, 5 do
			for _, p in list do
				if got >= quota then return got end
				if not used[p] then
					local ok = true
					for _, q in chosen do
						if flatDistance(p.Position, q.Position) < spacing then ok = false break end
					end
					if ok then used[p] = true table.insert(chosen, p) got += 1 end
				end
			end
			spacing *= 0.7
		end
		return got
	end
	local gotR = fill(roofs, math.min(#roofs, math.floor(want * cfg.RoofShare + 0.5)))
	local got2 = fill(tier2, math.min(#tier2, math.floor(want * cfg.Tier2Share + 0.5)))
	local got1 = fill(tier1, want - gotR - got2)
	local total = gotR + got2 + got1
	-- o chão tier 1 não deu: completa com o que sobrou do tier 2 e dos telhados
	if total < want then total += fill(tier2, want - total) end
	if total < want then fill(roofs, want - total) end
	return chosen
end

-- Caixas: mesmo pool de pontos das orbes (chão e telhados), com afastamento entre caixas (MinSpacing) e das orbes
-- (MinOrbDistance). RoofShare delas vai para telhados. Se não couber, o afastamento relaxa 30% por rodada.
local function spawnCrateAt(point: BasePart): boolean
	if active.Crate >= Config.Crate.Spawn.MaxActive then return false end
	local pos = pointPosition(point)
	createItem("Crate", pos, { Yaw = rng:NextNumber(0, math.pi * 2) }, true)
	return true
end

local function selectCratePoints(points: { BasePart }, want: number, orbs: { Vector3 }): { BasePart }
	local cfg = Config.Crate.Spawn
	local ground, roofs = {}, {}
	for _, p in points do
		if p:GetAttribute("LootType") ~= "Altar" then
			table.insert(p:GetAttribute("Roof") and roofs or ground, p)
		end
	end
	local chosen, used = {}, {}
	local function fill(list: { BasePart }, quota: number): number
		local got, spacing = 0, cfg.MinSpacing
		for _ = 1, 5 do
			for _, p in list do
				if got >= quota then return got end
				if not used[p] then
					local ok = true
					for _, o in orbs do
						if flatDistance(p.Position, o) < cfg.MinOrbDistance then ok = false break end
					end
					if ok then
						for _, q in chosen do
							if flatDistance(p.Position, q.Position) < spacing then ok = false break end
						end
					end
					if ok then used[p] = true table.insert(chosen, p) got += 1 end
				end
			end
			spacing *= 0.7
		end
		return got
	end
	local gotR = fill(roofs, math.min(#roofs, math.floor(want * cfg.RoofShare + 0.5)))
	local total = gotR + fill(ground, want - gotR)
	if total < want then fill(roofs, want - total) end
	return chosen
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

-- cristais vivos (não coletados) e se há algum a menos de `spacing` studs (no plano) de `pos`
local function crystalCount(): number
	local n = 0
	for _, it in items do
		if it.Kind == "Crystal" and not it.Taken then n += 1 end
	end
	return n
end

local function crystalNear(pos: Vector3, spacing: number): boolean
	for _, it in items do
		if it.Kind == "Crystal" and not it.Taken and flatDistance(it.Position, pos) < spacing then return true end
	end
	return false
end

-- O meteoro sempre machuca; só às vezes deixa um cristal (CrystalChance), e nunca perto de outro cristal nem passando do teto
-- de cristais. `forceCrystal` (testes) pula o sorteio e os limites. Retorna o cristal ou nil.
function LootService.StrikeMeteor(position: Vector3, forceCrystal: boolean?)
	local cfg = Config.Events.Meteor
	for _, e in EntityService.InRadius(position, cfg.Radius) do
		CombatService.ApplyDamage(e, cfg.Damage, { PowerId = "Meteor" })
	end
	Feedback.Broadcast("Area", { PowerId = "Meteor", Position = position, Radius = cfg.Radius })
	if not forceCrystal then
		if rng:NextNumber() >= cfg.CrystalChance then return nil end
		if crystalCount() >= Config.Events.Crystals.MaxActive or crystalNear(position, cfg.CrystalSpacing) then return nil end
	end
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

function events.EnergyCrystals(myToken: number)
	local cfg = Config.Events.Crystals
	local center = randomPoint()
	announce("Cristais de energia surgiram no setor " .. sectorName(center))
	local created = {}
	for _ = 1, cfg.Count do
		if crystalCount() >= cfg.MaxActive then break end
		-- tenta alguns pontos do setor até achar um com afastamento (cristal não nasce colado em outro)
		for _ = 1, 25 do
			local a = rng:NextNumber(0, math.pi * 2)
			local r = cfg.ClusterRadius * math.sqrt(rng:NextNumber())
			local pos = groundAt(center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
			if not crystalNear(pos, cfg.MinSpacing) then
				table.insert(created, createItem("Crystal", pos, {}, false))
				break
			end
		end
	end
	task.delay(cfg.Lifetime, function()
		if token ~= myToken then return end
		for _, it in created do consume(it) end
	end)
end

LootService.Events = events

-- Reposição de poderes durante a luta (Config.Resupply): conta os orbes soltos DENTRO da zona e, se houver menos que
-- PerAlive por jogador vivo, cria até Count orbes novos em pontos do pool (chão e telhados) dentro da zona, a MinSpacing de
-- qualquer outro orbe. Retorna quantos criou.
local poolPoints: { BasePart } = {}

function LootService.Resupply(): number
	local cfg = Config.Resupply
	if not running then return 0 end
	local alive = 0
	for _, e in EntityService.All() do
		if (e.Player or e.IsBot) and e.Alive then alive += 1 end
	end
	local center, radius = zoneNow()
	local orbs, inside = {}, 0
	for _, it in items do
		if it.Kind == "Orb" and not it.Taken then
			table.insert(orbs, it.Position)
			if flatDistance(it.Position, center) <= radius then inside += 1 end
		end
	end
	local need = math.min(cfg.Count, math.ceil(alive * cfg.PerAlive) - inside)
	if need <= 0 then return 0 end
	local candidates = {}
	for _, p in poolPoints do
		if p.Parent and flatDistance(p.Position, center) <= radius * 0.92 and p:GetAttribute("LootType") ~= "Altar"
			and parseAllowed(p:GetAttribute("AllowedTypes")).Orb then
			table.insert(candidates, p)
		end
	end
	for i = #candidates, 2, -1 do
		local j = rng:NextInteger(1, i)
		candidates[i], candidates[j] = candidates[j], candidates[i]
	end
	local made = 0
	for _, p in candidates do
		if made >= need then break end
		local ok = true
		for _, q in orbs do
			if flatDistance(p.Position, q) < cfg.MinSpacing then ok = false break end
		end
		if ok and spawnOrbAt(p) then
			made += 1
			table.insert(orbs, p.Position)
		end
	end
	return made
end

local function scheduleEvents(myToken: number)
	task.spawn(function()
		task.wait(Config.Resupply.FirstDelay)
		while token == myToken and running do
			local ok, err = pcall(LootService.Resupply)
			if not ok then warn("[LootService] reposição: " .. tostring(err)) end
			task.wait(Config.Resupply.Interval)
		end
	end)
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
	table.clear(channels)
	running = false
	for _, item in table.clone(items) do consume(item) end
	for k in active do active[k] = 0 end
	itemsFolder:ClearAllChildren()
	markersFolder:ClearAllChildren()
	alertsFolder:ClearAllChildren()
	MapInteraction.RestoreAll() -- peças da cidade que algum poder soltou voltam ao lugar
end

function LootService.StartMatch(seed: number?, withEvents: boolean?, playerCount: number?)
	LootService.Cleanup()
	token += 1
	running = true
	rng = Random.new(seed or os.time())

	local points = {}
	for _, p in Workspace.LootPoints:GetChildren() do
		if p:IsA("BasePart") then table.insert(points, p) end
	end
	-- embaralha para que o sorteio não favoreça sempre os mesmos pontos (mesma semente = mesmo mapa)
	for i = #points, 2, -1 do
		local j = rng:NextInteger(1, i)
		points[i], points[j] = points[j], points[i]
	end
	poolPoints = points
	local cfg = Config.Spawn
	local players = playerCount or #Players:GetPlayers()
	local want = math.clamp(math.floor(players * cfg.PerPlayer + 0.5), cfg.Min, math.min(cfg.Max, cfg.MaxActive.Orb))
	for _, p in selectPoints(points, want) do spawnOrbAt(p) end
	local crates = Config.Crate.Spawn
	local wantCrates = math.clamp(math.floor(players * crates.PerPlayer + 0.5), crates.Min, math.min(crates.Max, crates.MaxActive))
	local orbPositions = {}
	for _, it in items do
		if it.Kind == "Orb" then table.insert(orbPositions, it.Position) end
	end
	for _, p in selectCratePoints(points, wantCrates, orbPositions) do spawnCrateAt(p) end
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
	endChannel(e, "Died")
	if e.PendingPickup then release(e) end
	if not running or not Config.DropOnDeath then return end
	local pos = e.Root.Position
	for i = 1, Balance.Slots do
		local s = e.Slots[i]
		if s then spillOrb(pos, s.Id) end
	end
end)

MatchService.StateChanged:Connect(function(state)
	if state == "Drop" then
		-- os orbes já estão no mapa durante a queda: dá para escolher o pouso vendo onde está o loot
		-- (pegar continua só em InMatch, ver IsCombatAllowed); os eventos começam quando a luta começa
		LootService.StartMatch(nil, false, MatchService.GetExpectedParticipants())
	elseif state == "InMatch" then
		if running then scheduleEvents(token) else LootService.StartMatch() end
	elseif running then
		LootService.Cleanup()
	end
end)

return LootService
