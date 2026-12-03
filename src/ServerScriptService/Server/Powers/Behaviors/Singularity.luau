-- Singularidade: esfera → buraco negro que PUXA players e blocos → EXPLOSÃO que arremessa tudo.
-- Tudo no servidor; o cliente só desenha (SingularityThrow / SingularityOpen / SingularityCollapse).
-- Objetos: peças soltas (não ancoradas) e blocos fixos do mapa (até MaxObjectSize). Os fixos são soltos só durante
-- o efeito e VOLTAM ao lugar original depois de BlockReturn segundos (o mapa não fica destruído).
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local EntityService = require(script.Parent.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Parent.Combat.CombatService)
local StatusService = require(script.Parent.Parent.Parent.Combat.StatusService)
local MotionService = require(script.Parent.Parent.Parent.Combat.MotionService)
local Feedback = require(script.Parent.Parent.Parent.Core.Feedback)
local PowerUtil = require(script.Parent.Parent.PowerUtil)

local STEP = 0.1
local displaced: { [BasePart]: { cf: CFrame, anchored: boolean, collide: boolean, token: number } } = {}

local function impactPoint(ctx, origin: Vector3, dir: Vector3, range: number, radius: number): Vector3
	local params = PowerUtil.ParamsExcluding(ctx.Caster.Model)
	local hit = Workspace:Spherecast(origin, radius, dir * range, params)
	if hit then return hit.Position - dir * radius end
	return origin + dir * range
end

-- peças que o buraco negro pode mover
local function isMovable(p: BasePart, maxSize: number): boolean
	if p:IsA("Terrain") or not p:IsDescendantOf(Workspace) then return false end
	if p.Size.X > maxSize or p.Size.Y > maxSize or p.Size.Z > maxSize then return false end
	if p.Name == "Baseplate" or p:IsA("SpawnLocation") or p.Transparency >= 1 then return false end
	if p.Locked and p.Anchored then return false end
	local model = p:FindFirstAncestorOfClass("Model")
	if model and model:FindFirstChildOfClass("Humanoid") then return false end -- personagens: MotionService
	if CollectionService:HasTag(p, "NoSingularity") then return false end
	if p.Anchored then
		-- só blocos do mapa (cobertura); nada de pontos de spawn/loot, efeitos etc.
		local map = Workspace:FindFirstChild("Map")
		return map ~= nil and p:IsDescendantOf(map)
	end
	return true
end

local function gatherObjects(center: Vector3, s): { BasePart }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local chars = {}
	for _, pl in Players:GetPlayers() do if pl.Character then table.insert(chars, pl.Character) end end
	params.FilterDescendantsInstances = chars
	local list = {}
	for _, p in Workspace:GetPartBoundsInRadius(center, s.ObjectRadius, params) do
		if #list >= s.MaxObjects then break end
		if isMovable(p, s.MaxObjectSize) then
			-- só a raiz de uma montagem solta (o resto vai junto)
			local rootPart = p.Anchored and p or p.AssemblyRootPart
			if rootPart and not table.find(list, rootPart) then table.insert(list, rootPart) end
		end
	end
	return list
end

local function release(p: BasePart, s)
	if not p.Anchored then
		pcall(function() p:SetNetworkOwner(nil) end)
		return
	end
	local rec = displaced[p]
	if not rec then
		rec = { cf = p.CFrame, anchored = true, collide = p.CanCollide, token = 0 }
		displaced[p] = rec
	end
	rec.token += 1
	p.Anchored = false
	pcall(function() p:SetNetworkOwner(nil) end)
	local token = rec.token
	-- volta ao lugar depois do efeito (desliza de onde parou até a posição original)
	task.delay(s.Duration + s.BlockReturn, function()
		if not p.Parent or displaced[p] ~= rec or rec.token ~= token then return end
		p.Anchored = true
		p.CanCollide = false
		local from, t = p.CFrame, 0
		local conn
		conn = RunService.Heartbeat:Connect(function(dt)
			t = math.min(1, t + dt / 0.8)
			local e = 1 - (1 - t) ^ 3
			p.CFrame = from:Lerp(rec.cf, e)
			if t >= 1 then
				conn:Disconnect()
				p.CFrame = rec.cf
				p.CanCollide = rec.collide
				displaced[p] = nil
			end
		end)
	end)
end

-- o vórtice só existe enquanto o conjurador está vivo e o combate está liberado (a partida não acabou)
local function mayContinue(ctx): boolean
	local PowerService = require(script.Parent.Parent.PowerService) -- (lazy: PowerService carrega os comportamentos)
	return ctx.Caster.Alive and PowerService.CombatGate()
end

local function openVortex(ctx, center: Vector3)
	if not mayContinue(ctx) then return end
	local s, caster = ctx.Stats, ctx.Caster
	local ground = Workspace:Raycast(center + Vector3.new(0, 1, 0), Vector3.new(0, -6, 0), PowerUtil.ParamsExcluding(caster.Model))
	if ground then center = ground.Position + Vector3.new(0, 3.5, 0) end
	Feedback.Broadcast("SingularityOpen", { PowerId = ctx.Def.Id, Position = center, Radius = s.PullRadius, Duration = s.Duration })

	local objects = gatherObjects(center, s)
	for _, p in objects do release(p, s) end

	-- objetos: a cada quadro (vence a gravidade): sobem até o núcleo girando em volta dele
	local pull = RunService.Heartbeat:Connect(function()
		for _, p in objects do
			if p.Parent and not p.Anchored then
				local to = center - p.Position
				local dist = to.Magnitude
				local inward = dist > 0.1 and to.Unit or Vector3.zero
				local swirl = Vector3.new(inward.Z, 0, -inward.X)
				local radial = math.clamp((dist - 5) * 2.5, -8, s.PullSpeed * 1.3) -- orbita a ~5 studs do núcleo
				p.AssemblyLinearVelocity = inward * radial + swirl * s.PullSpeed * 0.9
				p.AssemblyAngularVelocity = p.AssemblyAngularVelocity:Lerp(Vector3.new(2, 3, 1.5), 0.1)
			end
		end
	end)
	local elapsed, tickAcc = 0, 0
	local aborted = false
	while elapsed < s.Duration do
		task.wait(STEP)
		if not mayContinue(ctx) then aborted = true break end
		elapsed += STEP
		tickAcc += STEP
		local doTick = tickAcc >= s.TickEvery
		if doTick then tickAcc -= s.TickEvery end
		-- players / bonecos
		for _, e in EntityService.InRadius(center, s.PullRadius) do
			if e ~= caster and e.Alive and not EntityService.AreAllies(caster, e) then
				local to = center - e.Root.Position
				local dist = to.Magnitude
				if dist > 1.5 then
					local inward = to.Unit
					local swirl = inward:Cross(Vector3.yAxis)
					local k = 0.55 + 0.45 * (1 - math.clamp(dist / s.PullRadius, 0, 1))
					MotionService.Move(e, (inward * s.PullSpeed + swirl * s.PullSpeed * 0.35) * k, STEP + 0.05)
				end
				if doTick then
					CombatService.ApplyDamage(e, s.TickDamage, { Source = caster, PowerId = ctx.Def.Id })
					if e.Alive then StatusService.Interrupt(e) end
				end
			end
		end
	end

	pull:Disconnect()
	if aborted then return end -- conjurador morreu ou a partida acabou: sem explosão (os blocos soltos voltam pelo release)
	-- EXPLOSÃO
	Feedback.Broadcast("SingularityCollapse", { PowerId = ctx.Def.Id, Position = center, Radius = s.AreaRadius, PullRadius = s.PullRadius })
	for _, e in EntityService.InRadius(center, s.PullRadius + 2) do
		if e ~= caster and e.Alive and not EntityService.AreAllies(caster, e) then
			local away = Vector3.new(e.Root.Position.X - center.X, 0, e.Root.Position.Z - center.Z)
			local dist = away.Magnitude
			away = dist > 0.1 and away.Unit or Vector3.new(math.random() - 0.5, 0, math.random() - 0.5).Unit
			if dist <= s.AreaRadius then
				CombatService.ApplyDamage(e, s.Damage or 0, { Source = caster, PowerId = ctx.Def.Id })
			end
			if e.Alive then
				local k = 1 - 0.4 * math.clamp(dist / (s.PullRadius + 2), 0, 1)
				MotionService.Move(e, away * s.KnockbackSpeed * k + Vector3.new(0, s.KnockbackUp, 0), 0.35)
				StatusService.Interrupt(e)
			end
		end
	end
	for _, p in objects do
		if p.Parent and not p.Anchored then
			local away = p.Position - center
			away = away.Magnitude > 0.1 and away.Unit or Vector3.new(math.random() - 0.5, 0.3, math.random() - 0.5).Unit
			local mass = math.max(p.AssemblyMass, 1)
			local boost = math.clamp(60 / math.sqrt(mass), 0.6, 1.3) -- leves voam mais
			p.AssemblyLinearVelocity = (away * s.KnockbackSpeed * 0.9 + Vector3.new(0, s.KnockbackUp * 1.4, 0)) * boost
			p.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 18
		end
	end
end

return {
	Execute = function(ctx)
		local s = ctx.Stats
		local root = ctx.Caster.Root
		local origin = root.Position + Vector3.new(0, 1.5, 0) + ctx.Dir * 2
		local target = impactPoint(ctx, origin, ctx.Dir, s.Range, s.ProjectileRadius or 1)
		local travel = (target - origin).Magnitude / math.max(s.ProjectileSpeed, 1)
		Feedback.Broadcast("SingularityThrow", { PowerId = ctx.Def.Id, From = origin, To = target, Time = travel, Model = ctx.Caster.Model })
		task.delay(travel, openVortex, ctx, target)
	end,
}
