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

local PropService = {}

type Entry = {
	Model: Model, Parts: { BasePart }, Root: BasePart, Desc: any, Hits: number, State: string, Size: Vector3,
	Prompt: ProximityPrompt?, Holder: any?, Welds: { Instance },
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

local function physicsOn(en: Entry)
	for _, p in en.Parts do
		if p.Parent then
			p.Massless = false
			p.CanCollide = true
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
	prompt.MaxActivationDistance = Props.PickupRange
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Enabled = false
	CollectionService:AddTag(prompt, "PropPrompt") -- o cliente ajusta a tecla (LootKey)
	prompt.Parent = en.Root
	prompt.Triggered:Connect(function(player) PropService.Pickup(EntityService.GetFromPlayer(player), en.Model) end)
	en.Prompt = prompt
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
	en.Model.PrimaryPart = en.Root
	en.State = "Loose"
	looseCount += 1
	en.Model:SetAttribute("PropState", "Loose")
	createPrompt(en)
	-- estouro: empurra para longe de quem bateu e um pouco para cima
	local away = from and Vector3.new(en.Root.Position.X - from.X, 0, en.Root.Position.Z - from.Z) or Vector3.zero
	away = away.Magnitude > 0.1 and away.Unit or Vector3.zero
	local mass = en.Root.AssemblyMass
	en.Root:ApplyImpulse((away * 16 + Vector3.new(0, 14, 0)) * mass)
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
local function heldOffset(en: Entry): Vector3
	local s = en.Size
	local hold = en.Desc.Hold
	local depth = math.max(s.X, s.Z) / 2
	if hold == "OneHand" then return Vector3.new(1.4, 0.3, -1.2)
	elseif hold == "TwoHandsLow" then return Vector3.new(0, -0.3 + s.Y / 2 - 0.6, -(1.2 + depth))
	elseif hold == "Overhead" then
		if s.Y > math.max(s.X, s.Z) * 1.4 then return Vector3.new(0, 2.7, -0.2) end -- comprido: deitado sobre o ombro/mãos
		return Vector3.new(0, 2.4 + s.Y / 2, -0.4)
	end
	return Vector3.new(0, 0.2, -(1.1 + depth)) -- TwoHands: na frente do peito
end

local function heldRotation(en: Entry, rootCf: CFrame): CFrame
	-- Overhead (poste/árvore): deita o objeto para a frente em cima das mãos; os outros ficam como estavam, de frente para o jogador
	local yaw = CFrame.fromEulerAnglesYXZ(0, select(2, rootCf:ToEulerAnglesYXZ()), 0)
	if en.Desc.Hold == "Overhead" and en.Size.Y > math.max(en.Size.X, en.Size.Z) * 1.4 then
		return yaw * CFrame.Angles(math.rad(-80), 0, 0)
	end
	return yaw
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
	end
end

function PropService.Pickup(e, model: Model): boolean
	if not e or not e.Alive or e.Dropping or e.Carry or not StatusService.CanMove(e) then return false end
	local en = entries[model]
	if not en or en.State ~= "Loose" or not en.Root.Parent then return false end
	if os.clock() < (e.PropReadyAt or 0) then return false end
	local dist = (en.Root.Position - e.Root.Position).Magnitude - math.max(en.Size.X, en.Size.Y, en.Size.Z) / 2
	if dist > Props.PickupRange + 3 then return false end
	-- tira da física do mapa: solta, mas SEM assentar enquanto estiver na mão
	for _, p in en.Parts do
		if p.Parent then
			MapInteraction.Release(p, 1)
			MapInteraction.Retime(p, 1e9)
		end
	end
	local offset = heldOffset(en)
	local rootCf = e.Root.CFrame
	local target = CFrame.new((rootCf * CFrame.new(offset)).Position) * heldRotation(en, rootCf)
	for _, p in en.Parts do
		p.AssemblyLinearVelocity = Vector3.zero
		p.AssemblyAngularVelocity = Vector3.zero
	end
	-- (as peças já estão soldadas entre si: mover a maior leva todas)
	en.Model:PivotTo(target * en.Model:GetPivot():ToObjectSpace(en.Root.CFrame):Inverse())
	for _, p in en.Parts do
		p.CanCollide = false
		p.Massless = true
	end
	local w = Instance.new("WeldConstraint")
	w.Name = "PropHold"
	w.Part0, w.Part1 = e.Root, en.Root
	w.Parent = en.Root
	table.insert(en.Welds, w)
	en.State = "Held"
	en.Holder = e
	en.Model:SetAttribute("PropState", "Held")
	setPrompt(en, false)
	e.Carry = { Entry = en, Since = os.clock(), Throwing = false }
	setCarryAttrs(e, en, offset)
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

-- voo do objeto arremessado: o servidor procura os acertos
local function endFlight(en: Entry)
	flights[en] = nil
	if en.State ~= "Flying" then return end
	makeLoose(en)
	settle(en, 1.2)
end

local function launch(e, en: Entry, dir: Vector3)
	local d = en.Desc
	local origin = en.Root.Position
	local v = dir * d.Speed + Vector3.new(0, d.Speed * 0.1, 0)
	en.State = "Flying"
	en.Model:SetAttribute("PropState", "Flying")
	own(en)
	flights[en] = { Owner = e, Start = Clock.Now(), Hit = {}, Dir = dir }
	for _, p in en.Parts do
		MapInteraction.Retime(p, 6)
		p.AssemblyLinearVelocity = v
	end
	en.Root.AssemblyAngularVelocity = Vector3.new(-dir.Z, 0, dir.X) * 4 -- gira um pouco
	return origin
end

function PropService.Throw(e, dir: Vector3): boolean
	local c = e and e.Carry
	if not c or c.Throwing or not e.Alive or not StatusService.CanCast(e) then return false end
	if os.clock() - c.Since < 0.25 then return false end
	if typeof(dir) ~= "Vector3" or dir ~= dir or dir.Magnitude < 0.5 or dir.Magnitude > 1.5 then return false end
	dir = dir.Unit
	-- não arremessa para trás (o servidor confere contra a frente do corpo) e limita a inclinação
	local look = e.Root.CFrame.LookVector
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 0.2 then return false end
	if flat.Unit:Dot(Vector3.new(look.X, 0, look.Z)) < -0.2 then dir = look end
	dir = Vector3.new(dir.X, math.clamp(dir.Y, -0.5, 0.75), dir.Z).Unit
	c.Throwing = true
	local en = c.Entry
	Feedback.Broadcast("PropThrow", { Model = e.Model, Style = en.Desc.Throw, Duration = en.Desc.Windup, Direction = dir })
	task.delay(en.Desc.Windup, function()
		if e.Carry ~= c or not e.Alive or not en.Root.Parent then return end
		-- o corpo foi atordoado no preparo: solta no chão, sem arremesso
		if not StatusService.CanCast(e) then PropService.Drop(e) return end
		release(e)
		launch(e, en, dir)
	end)
	return true
end

RunService.Heartbeat:Connect(function()
	if next(flights) == nil then return end
	local now = Clock.Now()
	for en, f in flights do
		local root = en.Root
		if not root.Parent or en.State ~= "Flying" then
			flights[en] = nil
		else
			local speed = root.AssemblyLinearVelocity.Magnitude
			local age = now - f.Start
			if age > 4 or (age > 0.5 and speed < 9) then
				endFlight(en)
			elseif speed > 12 then
				local owner = f.Owner
				local cf, size = en.Model:GetBoundingBox()
				local params = OverlapParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { en.Model, owner.Model }
				local scale = math.clamp(speed / en.Desc.Speed, 0.4, 1.2)
				local hitSomething = false
				for _, part in Workspace:GetPartBoundsInBox(cf, size * 0.9 + Vector3.new(0.6, 0.6, 0.6), params) do
					local t = EntityService.GetFromInstance(part)
					if t then
						if t.Alive and not f.Hit[t] and t ~= owner and not EntityService.AreAllies(owner, t) then
							f.Hit[t] = true
							hitSomething = true
							local dmg = en.Desc.Damage * scale
							CombatService.ApplyDamage(t, dmg, { Source = owner, Tag = "Thrown" })
							if t.Alive then
								StatusService.Interrupt(t)
								if en.Desc.Knock > 0 then MotionService.Move(t, f.Dir * en.Desc.Knock + Vector3.new(0, 8, 0), 0.2) end
							end
							Feedback.Broadcast("PropImpact", { Position = t.Root.Position, Class = en.Desc.Class, Size = en.Size })
						end
					else
						local m = modelOf(part)
						if m and m ~= en.Model and not f.Hit[m] then
							local other = entryOf(m)
							if other and other.State == "Intact" then
								f.Hit[m] = true
								-- bater em outro objeto frena menos se ele quebrou (atravessa quase inteiro)
								local broke = PropService.Damage(m, math.max(1, math.ceil(en.Desc.Damage / 6)), root.Position - f.Dir * 2)
								root.AssemblyLinearVelocity *= broke and 0.85 or 0.55
							end
						end
					end
				end
				if hitSomething then
					root.AssemblyLinearVelocity *= 0.35
				end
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
	for _, en in entries do if en.State ~= "Intact" then n += 1 end end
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

return PropService
