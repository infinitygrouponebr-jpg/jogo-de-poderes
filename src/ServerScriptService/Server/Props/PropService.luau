-- Objetos do mapa: quebrar com golpes, pegar, arremessar e puxar com a Corrente. Config em Shared/Config/Props.
--   * Golpe (MeleeService -> OnSwing): o prop mais perto na hitbox perde 1 golpe (pesado/finalizador = 2). Chegou a 0, QUEBRA: o modelo
--     vira UM objeto solto (as peças são soldadas à maior) e passa a ser controlado pelo MapInteraction (cai, assenta, congela como
--     entulho e volta ao lugar no reset da partida, como os pedaços dos poderes destrutivos).
--   * Pegar: ProximityPrompt (segurar; PC e celular). O servidor confere vida, distância, posse e estado. O objeto é soldado ao corpo.
--   * Arremessar: o cliente PEDE (direção); o servidor confere posse, direção e cadência, solta o objeto depois do preparo e, em voo, é
--     ele quem acha os acertos (dano pela classe do objeto x velocidade, uma vez por alvo, nunca em aliado nem em quem arremessou).
--   * Corrente: Pull() puxa um objeto solto (ou pedaço pequeno de entulho) até o dono.
-- Estados do prop: Intact -> Loose <-> Held / Flying (voando ou sendo puxado) -> (reset) Intact.
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local Props = require(RS.Shared.Config.Props)
local MapConfig = require(RS.Shared.Config.MapInteraction)
local Clock = require(RS.Shared.Utilities.Clock)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)
local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local StatusService = require(script.Parent.Parent.Combat.StatusService)
local MotionService = require(script.Parent.Parent.Combat.MotionService)
local MapInteraction = require(script.Parent.Parent.Powers.MapInteraction)
local Destruction = require(script.Parent.Parent.Destruction.DestructionService)
local DestructionConfig = require(RS.Shared.Config.Destruction)

local PropService = {}

type Entry = {
	Model: Model, Parts: { BasePart }, Root: BasePart, Desc: any, Hits: number, State: string, Size: Vector3,
	Prompt: ProximityPrompt?, Holder: any?, Charge: number?, Welds: { Instance },
}
local entries: { [Model]: Entry } = {}
local looseCount = 0 -- Loose + Held + Flying
local flights: { [Entry]: any } = {}

-- Modelo (prop) a que a peça pertence, ou nil
local function modelOf(part: Instance): Model?
	local cur: Instance? = part
	while cur and cur ~= Workspace do
		if cur:IsA("Model") and Props.Names[cur.Name] then return cur end
		cur = cur.Parent
	end
	return nil
end

local function bigPart(parts: { BasePart }): BasePart
	local best, bestV = parts[1], -1
	for _, p in parts do
		local v = p.Size.X * p.Size.Y * p.Size.Z
		if v > bestV then best, bestV = p, v end
	end
	return best
end

local function collectParts(model: Model): { BasePart }
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and not d:IsA("Terrain") then table.insert(parts, d) end
	end
	return parts
end

-- registra o prop (primeira vez que alguém mexe nele); nil se não for um prop permitido
local function entryOf(model: Model): Entry?
	local en = entries[model]
	if en then return en end
	if not model:IsDescendantOf(Workspace) or model:FindFirstChildOfClass("Humanoid") then return nil end
	local parts = collectParts(model)
	if #parts == 0 or #parts > Props.MaxParts then return nil end
	local size = model:GetExtentsSize()
	if math.max(size.X, size.Y, size.Z) > Props.MaxExtent then return nil end
	local root = bigPart(parts)
	if not MapInteraction.PlaceAllowed(root) then return nil end
	local desc = Props.Describe(model.Name, size)
	en = { Model = model, Parts = parts, Root = root, Desc = desc, Hits = desc.Hits, State = "Intact", Size = size, Welds = {} }
	entries[model] = en
	return en
end

function PropService.IsProp(inst: Instance): boolean
	local m = modelOf(inst)
	return m ~= nil and entryOf(m) ~= nil
end

local function setPrompt(en: Entry, enabled: boolean)
	if en.Prompt then en.Prompt.Enabled = enabled end
end

-- copa de árvore do pack: nunca colide. Com colisão ela enganchava em prédio, poste e outras copas, e a árvore congelava em pé no ar.
local function isCanopy(p: BasePart): boolean
	return p.Name == "Folhas" and p.Parent ~= nil and p.Parent:FindFirstChild("Tronco") ~= nil
end

local function physicsOn(en: Entry)
	for _, p in en.Parts do
		if p.Parent then
			p.Massless = false
			p.CanCollide = not isCanopy(p)
		end
	end
end

local function cleanWelds(en: Entry)
	for _, w in en.Welds do if w.Parent then w:Destroy() end end
	table.clear(en.Welds)
end

-- depois de solto/arremessado: assenta e vira entulho (MapInteraction congela) e o prompt volta
local function settle(en: Entry, seconds: number)
	for _, p in en.Parts do
		if p.Parent and MapInteraction.IsDisplaced(p) then MapInteraction.Retime(p, seconds) end
	end
end

local function makeLoose(en: Entry)
	en.State = "Loose"
	en.Holder = nil
	en.Model:SetAttribute("PropState", "Loose")
	setPrompt(en, true)
end

-- QUEBRAR ---------------------------------------------------------------------------------------------------------------------
local function createPrompt(en: Entry)
	if en.Prompt then return end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Pegar"
	prompt.ObjectText = Props.Display[en.Model.Name] or en.Model.Name
	prompt.HoldDuration = Props.PickupSeconds
	prompt.MaxActivationDistance = Props.PickupRange + math.max(en.Size.X, en.Size.Y, en.Size.Z) / 2 -- (o servidor confere a borda)
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Enabled = false
	CollectionService:AddTag(prompt, "PropPrompt") -- o cliente ajusta a tecla (LootKey)
	prompt.Parent = en.Root
	prompt.Triggered:Connect(function(player) PropService.Pickup(EntityService.GetFromPlayer(player), en.Model) end)
	en.Prompt = prompt
end

-- árvore cortada TOMBA: gira para o lado do golpe e só pode parar deitada (ou encostada em algo). Se congelar em pé ou sem tocar em
-- nada, volta para a física e leva outro empurrão.
local function topple(en: Entry, trunk: BasePart, away: Vector3)
	if away.Magnitude < 0.1 then
		local a = math.random() * 6.283
		away = Vector3.new(math.cos(a), 0, math.sin(a))
	end
	local axis = Vector3.yAxis:Cross(away)
	local function push(k: number)
		-- gira pela BASE (e não pelo meio): o centro de massa anda junto para o lado da queda
		local h = math.max(en.Root.AssemblyCenterOfMass.Y - (trunk.Position.Y - trunk.Size.Y / 2), 1)
		en.Root.AssemblyAngularVelocity = axis * k
		en.Root.AssemblyLinearVelocity = away * k * h * 0.8 + Vector3.new(0, 2, 0)
	end
	local function touching(): boolean
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Exclude
		op.FilterDescendantsInstances = { en.Model }
		op.RespectCanCollide = true
		if #Workspace:GetPartBoundsInBox(trunk.CFrame, trunk.Size + Vector3.one * 0.5, op) > 0 then return true end
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { Workspace.Terrain }
		return Workspace:Raycast(trunk.Position, Vector3.new(0, -trunk.Size.Magnitude / 2, 0), rp) ~= nil
	end
	push(1.8)
	task.spawn(function()
		local again, stuck = 0, 0
		while again < 5 do
			task.wait(0.5)
			if en.State ~= "Loose" or entries[en.Model] ~= en or not trunk.Parent then return end
			local up = en.Model:GetPivot().UpVector.Y
			if MapInteraction.IsFrozen(en.Root) then
				if up < 0.6 and touching() then return end
				again += 1
				for _, p in en.Parts do
					if p.Parent then
						MapInteraction.Release(p, 1)
						if isCanopy(p) then p.CanCollide = false end
					end
				end
				push(2 + again * 0.8)
			elseif up > 0.75 and en.Root.AssemblyAngularVelocity.Magnitude < 0.6 then
				stuck += 1 -- raiz larga se equilibra em pé: empurra cada vez mais forte
				push(math.min(1.8 + stuck * 0.9, 6))
			end
		end
	end)
end

local function breakProp(en: Entry, from: Vector3?): boolean
	if looseCount >= Props.MaxLoose then return false end
	local parts = collectParts(en.Model)
	if MapInteraction.ActiveCount() + #parts > MapConfig.MaxActive or MapInteraction.ActiveCount() + MapInteraction.RubbleCount() + #parts > MapConfig.MaxRubble then
		return false
	end
	en.Parts = parts
	en.Root = bigPart(parts)
	-- uma peça só: solda tudo na maior (a cidade é toda ancorada e sem solda)
	for _, p in parts do
		if p ~= en.Root then
			local w = Instance.new("WeldConstraint")
			w.Name = "PropWeld"
			w.Part0, w.Part1 = en.Root, p
			w.Parent = p
			table.insert(en.Welds, w)
		end
	end
	for _, p in parts do MapInteraction.Release(p, Props.BreakSettle) end
	-- árvore do pack: a raiz fica enterrada; sobe até a base do tronco ficar no chão (senão a física a cuspiria para fora do piso)
	local grip = en.Model:FindFirstChild("Cabo", true)
	if grip and grip:IsA("Attachment") then
		local trunk = grip.Parent :: BasePart
		local buried = grip.WorldPosition.Y - (trunk.Position.Y - trunk.Size.Y / 2)
		en.Root.CFrame += Vector3.new(0, math.max(buried, 0) + 0.45, 0) -- (0,45: passa por cima do meio-fio do canteiro)
		for _, p in parts do if isCanopy(p) then p.CanCollide = false end end
	end
	en.Model.PrimaryPart = en.Root
	en.State = "Loose"
	looseCount += 1
	en.Model:SetAttribute("PropState", "Loose")
	createPrompt(en)
	-- estouro: empurra para longe de quem bateu e um pouco para cima
	local away = from and Vector3.new(en.Root.Position.X - from.X, 0, en.Root.Position.Z - from.Z) or Vector3.zero
	away = away.Magnitude > 0.1 and away.Unit or Vector3.zero
	local mass = en.Root.AssemblyMass
	if grip and grip:IsA("Attachment") then
		en.Root:ApplyImpulse((away * 6 + Vector3.new(0, 5, 0)) * mass)
		topple(en, grip.Parent :: BasePart, away)
	else
		en.Root:ApplyImpulse((away * 16 + Vector3.new(0, 14, 0)) * mass)
	end
	Feedback.Broadcast("PropBreak", { Position = en.Root.Position, Size = en.Size, Color = en.Root.Color, Material = en.Root.Material.Name })
	task.delay(0.8, function()
		if en.State == "Loose" then setPrompt(en, true) end
	end)
	return true
end

-- tira `hits` golpes do prop; true se quebrou
function PropService.Damage(model: Model, hits: number, from: Vector3?): boolean
	local en = entryOf(model)
	if not en or en.State ~= "Intact" then return false end
	en.Hits -= hits
	if en.Hits <= 0 then return breakProp(en, from) end
	Feedback.Broadcast("PropHit", { Position = en.Root.Position, Size = en.Size, Left = en.Hits, Total = en.Desc.Hits })
	return false
end

-- golpe corpo a corpo de `e` na direção `look`: o prop intacto mais perto dentro da hitbox leva o golpe
function PropService.OnSwing(e, hit, look: Vector3, hits: number)
	local root = e.Root
	local center = CFrame.lookAt(root.Position, root.Position + look) * CFrame.new(0, 0, -(hit.Range / 2 + 0.5))
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { e.Model }
	local best, bestD
	for _, part in Workspace:GetPartBoundsInBox(center, Vector3.new(hit.Width + 1.5, 6, hit.Range), params) do
		local m = modelOf(part)
		if m then
			local en = entryOf(m)
			if en and en.State == "Intact" then
				local d = (part.Position - root.Position).Magnitude
				if not bestD or d < bestD then best, bestD = m, d end
			end
		end
	end
	if best then PropService.Damage(best, hits, root.Position) end
end

-- PEGAR / SOLTAR / ARREMESSAR -----------------------------------------------------------------------------------------------
-- o "cabo" do objeto (espaço da caixa): na cabeça = a peça mais baixa (tronco); em pé / uma mão = a peça mais alta (poste, caule)
local function stemOf(en: Entry, bb: CFrame): Vector3
	local grip = en.Model:FindFirstChild("Cabo", true) -- árvores do pack: a base do tronco, marcada no molde
	if grip and grip:IsA("Attachment") then return bb:PointToObjectSpace(grip.WorldPosition) end
	local best, score = Vector3.zero, -math.huge
	for _, p in en.Parts do
		local l = bb:ToObjectSpace(p.CFrame)
		local tall = math.abs(l.UpVector.Y) * p.Size.Y + math.abs(l.RightVector.Y) * p.Size.X + math.abs(l.LookVector.Y) * p.Size.Z
		local v = en.Desc.Hold == "Overhead" and -(l.Position.Y - tall / 2) or tall
		if v > score then best, score = l.Position, v end
	end
	return best
end

-- onde o centro da caixa do objeto fica, no espaço do tronco (em pé, de frente para quem segura; mesmo cálculo do cliente)
local function heldCFrame(en: Entry, bb: CFrame): CFrame
	local fit = Props.HoldFit(en.Desc.Hold, en.Size)
	local pos = fit.Offset
	if fit.Stem then
		local s = stemOf(en, bb)
		pos = Vector3.new(fit.Stem.X - s.X, pos.Y, fit.Stem.Z - s.Z)
	end
	return CFrame.new(pos)
end

-- o servidor volta a mandar na física do objeto solto (depois de sair da solda com o corpo)
local function own(en: Entry)
	pcall(function() en.Root:SetNetworkOwner(nil) end)
end

local function setCarryAttrs(e, en: Entry?, offset: Vector3?)
	local m = e.Model
	if en and offset then
		m:SetAttribute("Carry", en.Desc.Hold)
		m:SetAttribute("CarryThrow", en.Desc.Throw)
		m:SetAttribute("CarrySize", en.Size)
		m:SetAttribute("CarryOffset", offset)
	else
		m:SetAttribute("Carry", nil)
		m:SetAttribute("CarryThrow", nil)
		m:SetAttribute("CarrySize", nil)
		m:SetAttribute("CarryOffset", nil)
		m:SetAttribute("CarryChargeAt", nil)
	end
end

function PropService.Pickup(e, model: Model): boolean
	if not e or not e.Alive or e.Dropping or e.Carry or not StatusService.CanMove(e) then return false end
	local en = entries[model]
	if not en or en.State ~= "Loose" or not en.Root.Parent then return false end
	if os.clock() < (e.PropReadyAt or 0) then return false end
	-- distância até a BORDA do objeto (uma árvore caída se pega por qualquer parte)
	local bb, bs = en.Model:GetBoundingBox()
	local l = bb:PointToObjectSpace(e.Root.Position)
	local dist = Vector3.new(math.max(math.abs(l.X) - bs.X / 2, 0), math.max(math.abs(l.Y) - bs.Y / 2, 0), math.max(math.abs(l.Z) - bs.Z / 2, 0)).Magnitude
	if dist > Props.PickupRange + 3 then return false end
	-- tira da física do mapa: solta, mas SEM assentar enquanto estiver na mão
	for _, p in en.Parts do
		if p.Parent then
			MapInteraction.Release(p, 1)
			MapInteraction.Retime(p, 1e9)
		end
	end
	local offset = heldCFrame(en, bb)
	local body = (e.Model:FindFirstChild("Torso") or e.Root) :: BasePart
	for _, p in en.Parts do
		p.AssemblyLinearVelocity = Vector3.zero
		p.AssemblyAngularVelocity = Vector3.zero
	end
	-- (as peças já estão soldadas entre si: mover a maior leva todas)
	local rootInBox = bb:ToObjectSpace(en.Root.CFrame)
	en.Model:PivotTo(body.CFrame * offset * bb:ToObjectSpace(en.Model:GetPivot()))
	for _, p in en.Parts do
		p.CanCollide = false
		p.Massless = true
	end
	-- Weld (e não WeldConstraint): cada cliente move o C0 para o objeto acompanhar as mãos na carga e no arremesso (CarryPose)
	local w = Instance.new("Weld")
	w.Name = "PropHold"
	w.C0 = offset * rootInBox
	w.Part0, w.Part1 = body, en.Root
	w.Parent = en.Root
	table.insert(en.Welds, w)
	en.State = "Held"
	en.Holder = e
	en.Model:SetAttribute("PropState", "Held")
	setPrompt(en, false)
	e.Carry = { Entry = en, Since = os.clock(), Throwing = false }
	setCarryAttrs(e, en, offset.Position)
	StatusService.Refresh(e)
	return true
end

-- solta o que está na mão (sem arremessar)
local function release(e, velocity: Vector3?)
	local c = e.Carry
	if not c then return end
	local en = c.Entry
	e.Carry = nil
	setCarryAttrs(e, nil)
	e.PropReadyAt = os.clock() + Props.ThrowRecovery
	if e.Model.Parent then StatusService.Refresh(e) end
	if not en.Root.Parent then return end
	for _, w in en.Welds do if w.Name == "PropHold" and w.Parent then w:Destroy() end end
	physicsOn(en)
	en.Holder = nil
	en.Model:SetAttribute("PropState", "Loose")
	return en
end

function PropService.Drop(e)
	local en = release(e)
	if not en then return end
	en.State = "Loose"
	own(en)
	en.Root.AssemblyLinearVelocity = e.Root.AssemblyLinearVelocity * 0.3 + e.Root.CFrame.LookVector * 4
	settle(en, 1.5)
	setPrompt(en, true)
end

-- ARREMESSO / QUEBRA NO IMPACTO -----------------------------------------------------------------------------------------------
-- cancela (quase toda) a gravidade durante o voo: o objeto vai para onde a câmera mirou; passado o alcance da carga, volta a cair
local function antiGravity(en: Entry, on: boolean)
	local old = en.Root:FindFirstChild("PropLift")
	if not on then
		if old then old:Destroy() end
		local a = en.Root:FindFirstChild("PropLiftAtt")
		if a then a:Destroy() end
		return
	end
	if old then return end
	local att = Instance.new("Attachment")
	att.Name = "PropLiftAtt"
	att.Parent = en.Root
	local vf = Instance.new("VectorForce")
	vf.Name = "PropLift"
	vf.Attachment0 = att
	vf.RelativeTo = Enum.ActuatorRelativeTo.World
	vf.ApplyAtCenterOfMass = true
	vf.Force = Vector3.new(0, en.Root.AssemblyMass * Workspace.Gravity * Props.Gravity, 0)
	vf.Parent = en.Root
end

-- some com o objeto (fica "Gone" até o reset): esconde tudo e guarda o que mudou para o RestoreAll
local function hide(en: Entry)
	local saved = {}
	for _, d in en.Model:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(saved, { d, "Transparency", d.Transparency })
			table.insert(saved, { d, "CanCollide", d.CanCollide })
			d.Transparency = 1
			d.CanCollide = false
		elseif d:IsA("Decal") or d:IsA("Texture") then
			table.insert(saved, { d, "Transparency", d.Transparency })
			d.Transparency = 1
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") then
			table.insert(saved, { d, "Enabled", d.Enabled })
			d.Enabled = false
		end
	end
	en.Hidden = saved
	for _, p in en.Parts do
		if p.Parent then
			p.AssemblyLinearVelocity = Vector3.zero
			MapInteraction.Retime(p, 0.05) -- assenta e congela (sai da contagem de peças ativas)
		end
	end
end

local function restoreHidden(en: Entry)
	if en.Root and en.Root.Parent then antiGravity(en, false) end
	if en.Hidden then
		for _, r in en.Hidden do pcall(function() r[1][r[2]] = r[3] end) end
		en.Hidden = nil
	end
end

-- cores/tamanhos das maiores peças (o cliente monta os cacos com isto: o objeto some antes do efeito)
local function palette(en: Entry)
	local parts = table.clone(en.Parts)
	table.sort(parts, function(a, b) return a.Size.Magnitude > b.Size.Magnitude end)
	local list = {}
	for i = 1, math.min(#parts, 6) do
		list[i] = { C = parts[i].Color, M = parts[i].Material.Name, S = parts[i].Size }
	end
	return list
end

-- o objeto arremessado se DESMONTA ao bater (alguém, chão, parede ou algo firme) e some até o reset
local function shatter(en: Entry, pos: Vector3, normal: Vector3, why: string)
	if en.State == "Gone" then return end
	local flight = flights[en]
	flights[en] = nil
	if why == "Solid" and flight then -- parede destrutível: o objeto abre um buraco (maior com a carga cheia)
		local r = (DestructionConfig.Prop[en.Desc.Class] or 2) * (0.6 + 0.4 * (en.Charge or 0))
		task.defer(Destruction.Carve, pos - normal * 0.6, r, { Source = flight.Owner, Direction = flight.Dir })
	end
	antiGravity(en, false)
	en.State = "Gone"
	en.Holder = nil
	en.Model:SetAttribute("PropState", "Gone")
	setPrompt(en, false)
	Feedback.Broadcast("PropShatter", {
		Position = pos, Normal = normal, Size = en.Size, Class = en.Desc.Class, Why = why, Parts = palette(en),
	})
	hide(en)
end

-- primeira coisa FIRME do mapa entre dois pontos (ignora corpos, objetos da lista e entulho solto)
local function solidBetween(from: Vector3, to: Vector3, ignore: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local list = table.clone(ignore)
	for _ = 1, 6 do
		params.FilterDescendantsInstances = list
		local r = Workspace:Raycast(from, to - from, params)
		if not r then return nil end
		local m = modelOf(r.Instance)
		if not EntityService.GetFromInstance(r.Instance) and not MapInteraction.IsDisplaced(r.Instance) and not (m and entryOf(m)) then return r end
		table.insert(list, r.Instance)
	end
	return nil
end

local function launch(e, en: Entry, dir: Vector3, charge: number)
	local d = en.Desc
	local speed = d.Speed * (Props.SpeedMin + (Props.SpeedMax - Props.SpeedMin) * charge)
	local range = (Props.RangeMin + (Props.RangeMax - Props.RangeMin) * charge) * (Props.RangeFactor[d.Class] or 1)
	en.State = "Flying"
	en.Charge = charge
	en.Model:SetAttribute("PropState", "Flying")
	-- objeto do outro lado de uma parede (jogador encostado nela): quebra ali mesmo, não atravessa
	local wall = solidBetween(e.Root.Position, en.Root.Position, { e.Model, en.Model })
	if wall then shatter(en, wall.Position, wall.Normal, "Solid") return end
	own(en)
	for _, p in en.Parts do
		MapInteraction.Retime(p, 8)
		p.AssemblyLinearVelocity = dir * speed
	end
	antiGravity(en, true)
	en.Root.AssemblyAngularVelocity = Vector3.new(-dir.Z, 0, dir.X) * (2 + charge * 6) -- gira mais quando é forte
	flights[en] = {
		Owner = e, Start = Clock.Now(), Hit = {}, Dir = dir, Origin = en.Root.Position, MaxRange = range, Speed = speed,
		Vel = dir * speed, Last = en.Root.Position,
		DmgScale = Props.DamageMin + (Props.DamageMax - Props.DamageMin) * charge, Lift = true,
	}
	Feedback.Broadcast("PropFly", { Model = en.Model, Class = d.Class, Charge = charge, Duration = range / speed + 1.5 })
end

-- segurar o botão de golpe com um objeto na mão: o servidor começa a contar a força
function PropService.Charge(e)
	local c = e and e.Carry
	if not c or c.Throwing or not e.Alive or not StatusService.CanCast(e) then return end
	c.ChargeAt = os.clock()
	e.Model:SetAttribute("CarryChargeAt", Workspace:GetServerTimeNow()) -- os outros clientes puxam o braço para trás
end

function PropService.Throw(e, dir: Vector3): boolean
	local c = e and e.Carry
	if not c or c.Throwing or not e.Alive or not StatusService.CanCast(e) then return false end
	if os.clock() - c.Since < 0.25 then return false end
	if typeof(dir) ~= "Vector3" or dir ~= dir or dir.Magnitude < 0.5 or dir.Magnitude > 1.5 then return false end
	dir = dir.Unit
	-- (o cliente vira o corpo para o lado do arremesso; aqui só se limita a inclinação)
	if Vector3.new(dir.X, 0, dir.Z).Magnitude < 0.2 then return false end
	dir = Vector3.new(dir.X, math.clamp(dir.Y, -0.5, 0.75), dir.Z).Unit
	-- força = tempo segurando medido AQUI (o cliente não manda número nenhum)
	local charge = c.ChargeAt and math.clamp((os.clock() - c.ChargeAt) / Props.ChargeTime, 0, 1) or 0
	c.ChargeAt = nil
	e.Model:SetAttribute("CarryChargeAt", nil)
	c.Throwing = true
	local en = c.Entry
	Feedback.Broadcast("PropThrow", { Model = e.Model, Style = en.Desc.Throw, Duration = en.Desc.Windup, Direction = dir, Charge = charge })
	task.delay(en.Desc.Windup, function()
		if e.Carry ~= c or not e.Alive or not en.Root.Parent then return end
		-- o corpo foi atordoado no preparo: solta no chão, sem arremesso
		if not StatusService.CanCast(e) then PropService.Drop(e) return end
		release(e)
		launch(e, en, dir, charge)
	end)
	return true
end

-- voo: o servidor acha os acertos. Alvo, chão, parede ou objeto firme = o objeto se desmonta; objeto frágil no caminho quebra e ele segue.
RunService.Heartbeat:Connect(function(dt: number)
	if next(flights) == nil then return end
	local now = Clock.Now()
	for en, f in flights do
		local root = en.Root
		if not root.Parent or en.State ~= "Flying" then
			flights[en] = nil
		else
			local age = now - f.Start
			local pos = root.Position
			local vel = root.AssemblyLinearVelocity
			if f.Lift and (pos - f.Origin).Magnitude >= f.MaxRange then
				f.Lift = false
				antiGravity(en, false) -- acabou a força: começa a cair
			end
			local stop: string? = nil
			local stopPos, stopNormal = pos, nil
			-- bateu em algo firme? 1) o caminho deste quadro cruza o mapa; 2) a física mudou a velocidade de repente ou freou o objeto
			local ray = solidBetween(f.Last, pos + vel * dt, { en.Model, f.Owner.Model })
			if ray then
				stop, stopPos, stopNormal = "Solid", ray.Position, ray.Normal
			elseif f.Lift and age > 0.05 then
				-- em voo a velocidade é previsível: qualquer desvio grande é uma batida (mesmo raspando)
				local expected = f.Dir * f.Speed - Vector3.new(0, Workspace.Gravity * (1 - Props.Gravity) * age, 0)
				if (vel - expected).Magnitude > math.max(12, f.Speed * 0.3) then stop = "Solid" end
			elseif not f.Lift and (vel - f.Vel).Magnitude > 14 then
				stop = "Solid"
			end
			f.Last, f.Vel = pos, vel
			if age > 6 then
				stop = "Timeout"
			else
				local owner = f.Owner
				local cf, size = en.Model:GetBoundingBox()
				local params = OverlapParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { en.Model, owner.Model }
				local scale = f.DmgScale * math.clamp(vel.Magnitude / f.Speed, 0.5, 1.1)
				for _, part in Workspace:GetPartBoundsInBox(cf, size * 0.9 + Vector3.new(0.6, 0.6, 0.6), params) do
					local t = EntityService.GetFromInstance(part)
					if t then
						if t.Alive and not f.Hit[t] and t ~= owner and not EntityService.AreAllies(owner, t) then
							f.Hit[t] = true
							CombatService.ApplyDamage(t, en.Desc.Damage * scale, { Source = owner, Tag = "Thrown" })
							if t.Alive then
								StatusService.Interrupt(t)
								if en.Desc.Knock > 0 then MotionService.Move(t, f.Dir * en.Desc.Knock + Vector3.new(0, 8, 0), 0.2) end
							end
							Feedback.Broadcast("PropImpact", { Position = t.Root.Position, Class = en.Desc.Class, Size = en.Size })
							stop = "Hit"
						end
					else
						local m = modelOf(part)
						if m and m ~= en.Model then
							local other = entryOf(m)
							if other then
								if other.State == "Intact" and not f.Hit[m] then
									f.Hit[m] = true
									local broke = PropService.Damage(m, math.max(1, math.ceil(en.Desc.Damage * scale / 6)), pos - f.Dir * 2)
									if broke then
										root.AssemblyLinearVelocity *= 0.8 -- levou um objeto frágil junto: segue mais devagar
										f.Speed *= 0.8
										f.Vel = root.AssemblyLinearVelocity
									else
										stop = "Solid"
									end
								end
								-- (objetos soltos/na mão/voando não contam: ficam no caminho sem parar nada)
							elseif age > Props.ShatterGrace then
								stop = "Solid" -- modelo da lista grande demais para quebrar
							end
						elseif not f.Lift and part.CanCollide and not MapInteraction.IsDisplaced(part) then
							stop = stop or "Solid" -- já caindo: encostou no chão/parede
						end
					end
				end
			end
			if stop then
				if stop == "Solid" and not stopNormal then
					-- raspou/quicou (a velocidade já é a de depois da batida): pergunta ao mapa se foi o chão
					local floor = solidBetween(pos, pos - Vector3.new(0, en.Size.Y / 2 + 2, 0), { en.Model, f.Owner.Model })
					if floor then stopPos, stopNormal = floor.Position, floor.Normal end
				end
				local n = stopNormal or -f.Dir
				shatter(en, stopPos, n, stop)
			end
		end
	end
end)

-- CORRENTE ---------------------------------------------------------------------------------------------------------------------
-- A peça atingida é um objeto que a Corrente puxa? (prop solto, ou pedaço pequeno de entulho). Devolve o alvo do puxão (Model/Part) ou nil.
function PropService.PullTarget(inst: Instance): Instance?
	local m = modelOf(inst)
	if m then
		local en = entries[m]
		if en and en.State == "Loose" then return m end
		if en then return nil end -- intacto, em uso ou voando: não puxa
	end
	if inst:IsA("BasePart") and MapInteraction.IsDisplaced(inst) then
		local s = inst.Size
		if math.max(s.X, s.Y, s.Z) <= 8 then return inst end
	end
	return nil
end

-- puxa o alvo (de PullTarget) até `caster`; chama onDone quando chega/acaba
function PropService.Pull(caster, target: Instance, speed: number, maxTime: number, stopDistance: number, onDone: (() -> ())?)
	local en = target:IsA("Model") and entries[target] or nil
	local parts: { BasePart } = en and en.Parts or { target :: BasePart }
	local root: BasePart = en and en.Root or (target :: BasePart)
	if en then
		if en.State ~= "Loose" then return false end
		en.State = "Flying"
		en.Model:SetAttribute("PropState", "Flying")
		setPrompt(en, false)
	end
	for _, p in parts do
		if p.Parent then MapInteraction.Release(p, maxTime + 1.5) end
	end
	task.spawn(function()
		local start = os.clock()
		while caster.Alive and root.Parent and os.clock() - start < maxTime do
			local goal = caster.Root.Position + Vector3.new(0, 1, 0)
			local delta = goal - root.Position
			local dist = delta.Magnitude
			if dist <= stopDistance then break end
			local v = delta.Unit * math.min(speed, dist / 0.1) + Vector3.new(0, 5, 0)
			for _, p in parts do if p.Parent then p.AssemblyLinearVelocity = v end end
			task.wait(0.06)
		end
		if root.Parent then
			for _, p in parts do if p.Parent then p.AssemblyLinearVelocity *= 0.2 end end
		end
		if en then
			if en.State == "Flying" then makeLoose(en) settle(en, 1.5) end
		else
			if target.Parent then MapInteraction.Retime(target :: BasePart, 1.5) end
		end
		if onDone then onDone() end
	end)
	return true
end

-- RESET -------------------------------------------------------------------------------------------------------------------------
-- (antes do MapInteraction.RestoreAll devolver as peças ao lugar) larga o que está nas mãos, apaga soldas e prompts
MapInteraction.OnRestore(function()
	for _, e in EntityService.All() do
		if e.Carry then
			e.Carry = nil
			setCarryAttrs(e, nil)
			if e.Alive then StatusService.Refresh(e) end
		end
	end
	for model, en in table.clone(entries) do
		flights[en] = nil
		cleanWelds(en)
		restoreHidden(en)
		if en.Prompt then en.Prompt:Destroy() end
		for _, p in en.Parts do
			if p.Parent then
				p.Massless = false
			end
		end
		if model.Parent then
			model.PrimaryPart = nil
			model:SetAttribute("PropState", nil)
		end
		entries[model] = nil
	end
	looseCount = 0
end)

-- quem fica atordoado, morre ou perde o controle larga o objeto
EntityService.Died:Connect(function(e)
	if e.Carry then PropService.Drop(e) end
end)
EntityService.Changed:Connect(function(e)
	if e.Carry and (not e.Alive or e.Dropping or not StatusService.CanMove(e)) then PropService.Drop(e) end
end)

-- looseCount acompanha o estado (Loose/Held/Flying contam; reset zera)
local function recount()
	local n = 0
	for _, en in entries do if en.State ~= "Intact" and en.State ~= "Gone" then n += 1 end end
	looseCount = n
end
task.spawn(function()
	while true do
		task.wait(2)
		recount()
	end
end)

-- Remotes -----------------------------------------------------------------------------------------------------------------------
Remotes.PropThrow.OnServerEvent:Connect(function(player: Player, dir: any)
	if typeof(dir) ~= "Vector3" or not RateLimiter.Check(player, "PropThrow") then return end
	local e = EntityService.GetFromPlayer(player)
	if e then PropService.Throw(e, dir) end
end)
Remotes.PropDrop.OnServerEvent:Connect(function(player: Player)
	if not RateLimiter.Check(player, "PropDrop") then return end
	local e = EntityService.GetFromPlayer(player)
	if e and e.Carry and not e.Carry.Throwing then PropService.Drop(e) end
end)
Remotes.PropCharge.OnServerEvent:Connect(function(player: Player)
	if not RateLimiter.Check(player, "PropCharge") then return end
	local e = EntityService.GetFromPlayer(player)
	if e then PropService.Charge(e) end
end)

return PropService
