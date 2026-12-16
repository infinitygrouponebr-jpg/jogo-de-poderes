-- Todos os projéteis são simulados AQUI (servidor), em um único loop Heartbeat.
-- O cliente só desenha o visual a partir dos eventos ProjectileSpawn/ProjectileEnd.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local Balance = require(RS.Shared.Config.Balance)
local Clock = require(RS.Shared.Utilities.Clock)
local EntityService = require(script.Parent.EntityService)
local CombatService = require(script.Parent.CombatService)
local StatusService = require(script.Parent.StatusService)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local AreaUtil = require(script.Parent.Parent.Powers.AreaUtil)
local PowerUtil = require(script.Parent.Parent.Powers.PowerUtil)

local ProjectileService = {}

local active = {}
local count = 0
local perOwner = {} -- [entidade que lançou] = projéteis vivos (teto Balance.Projectile.MaxPerOwner: um jogador não enche o laço do servidor)
local lastSpec = nil
local nextId = 0

local function setExcluded(p, list)
	p.Excluded = list
	p.Params.FilterDescendantsInstances = list
end

local function finish(p, position: Vector3)
	if active[p.Id] then
		active[p.Id] = nil
		count -= 1
		if p.Counted then
			perOwner[p.Counted] = math.max((perOwner[p.Counted] or 1) - 1, 0)
			if perOwner[p.Counted] == 0 then perOwner[p.Counted] = nil end
		end
		Feedback.Broadcast("ProjectileEnd", { Id = p.Id, Position = position })
	end
end

-- spec: Owner, PowerId, Origin, Direction, Speed, Radius, Range, Damage, ControlKind?, ControlDuration?,
--       AreaRadius, Flags, ReflectMult?
--       OnHit?(entity?, instance?, position): projétil "de efeito" (ex.: marca da Troca). Substitui dano/explosão/reflexo:
--       chamado uma vez quando acerta uma entidade (aliados inclusive), um objeto (entity nil) ou acaba o alcance (os dois nil).
function ProjectileService.Spawn(spec)
	if count >= Balance.Projectile.MaxActive then return nil end
	if (perOwner[spec.Owner] or 0) >= Balance.Projectile.MaxPerOwner then return nil end
	spec.Counted = spec.Owner -- (o dono pode mudar na reflexão; a contagem fica com quem lançou)
	perOwner[spec.Owner] = (perOwner[spec.Owner] or 0) + 1
	nextId += 1
	spec.Id = nextId
	spec.Position = spec.Origin
	spec.Traveled = 0
	spec.Born = Clock.Now()
	spec.Reflected = false
	spec.Params = RaycastParams.new()
	spec.Params.FilterType = Enum.RaycastFilterType.Exclude
	setExcluded(spec, { spec.Owner.Model })
	active[spec.Id] = spec
	lastSpec = spec
	count += 1
	Feedback.Broadcast("ProjectileSpawn", {
		Id = spec.Id, PowerId = spec.PowerId, Origin = spec.Origin, Direction = spec.Direction,
		Speed = spec.Speed, Range = spec.Range, Radius = spec.Radius, Model = spec.Owner.Model, -- (animação de lançamento)
	})
	return spec.Id
end

-- Somente para testes.
function ProjectileService.Last()
	return lastSpec
end

function ProjectileService.ActiveCount(): number
	return count
end

local function chain(p, first)
	local best, bestDist
	local firstPos = first.Root.Position
	for _, e in EntityService.InRadius(firstPos, Balance.Projectile.MaxChainRange) do
		if e ~= first and e ~= p.Owner and not EntityService.AreAllies(p.Owner, e) then
			local d = (e.Root.Position - firstPos).Magnitude
			if d <= Balance.Projectile.MaxChainRange and (not bestDist or d < bestDist) then
				local blocked = Workspace:Raycast(firstPos, e.Root.Position - firstPos, PowerUtil.ParamsExcluding(first.Model, e.Model))
				if not blocked then best, bestDist = e, d end
			end
		end
	end
	if best then
		CombatService.ApplyDamage(best, p.Damage * Balance.Projectile.ChainDamageFraction, { Source = p.Owner, PowerId = p.PowerId })
		Feedback.Broadcast("Chain", { From = firstPos, To = best.Root.Position, PowerId = p.PowerId })
	end
end

local function explode(p, position: Vector3, directHit)
	AreaUtil.Burst(p.Owner, position, p.AreaRadius, p.Damage * Balance.Projectile.ExplodeDamageFraction, p.PowerId, {
		Exclude = directHit, ControlKind = p.ControlKind, ControlDuration = p.ControlDuration,
	})
end

-- Retorna true se o projétil terminou.
local function hitEntity(p, ent, position: Vector3): boolean
	if p.OnHit then
		finish(p, position)
		task.spawn(p.OnHit, ent, ent.Model, position)
		return true
	end
	if EntityService.AreAllies(p.Owner, ent) then
		local list = table.clone(p.Excluded)
		table.insert(list, ent.Model)
		setExcluded(p, list)
		return false
	end

	-- Reflexão: inverte o projétil uma única vez, mirando no dono original.
	if not p.Reflected and ent.ReflectUntil > Clock.Now() then
		local original = p.Owner
		p.Reflected = true
		p.Owner = ent
		p.Damage *= ent.ReflectMult
		p.Traveled = 0
		local target = original.Root.Position + Vector3.new(0, 1, 0)
		local dir = target - position
		p.Direction = dir.Magnitude > 0.1 and dir.Unit or -p.Direction
		p.Position = position + p.Direction * (p.Radius + 1.5)
		setExcluded(p, { ent.Model })
		Feedback.Broadcast("Reflect", { Model = ent.Model, Position = position })
		Feedback.Broadcast("ProjectileSpawn", {
			Id = p.Id, PowerId = p.PowerId, Origin = p.Position, Direction = p.Direction,
			Speed = p.Speed, Range = p.Range, Radius = p.Radius,
		})
		return false
	end

	CombatService.ApplyDamage(ent, p.Damage, { Source = p.Owner, PowerId = p.PowerId })
	if p.ControlKind and ent.Alive then
		StatusService.ApplyControl(ent, p.ControlKind, p.ControlDuration or 0)
	end
	if p.Flags and p.Flags.Chain then chain(p, ent) end
	if p.Flags and p.Flags.Explode and p.AreaRadius > 0 then explode(p, position, ent) end
	finish(p, position)
	return true
end

RunService.Heartbeat:Connect(function(dt)
	if count == 0 then return end
	local now = Clock.Now()
	for _, p in active do
		if now - p.Born > Balance.Projectile.MaxLifetime then
			finish(p, p.Position)
			continue
		end
		local step = math.min(p.Speed * dt, p.Range - p.Traveled)
		if step <= 0 then
			finish(p, p.Position)
			continue
		end
		local result = Workspace:Spherecast(p.Position, p.Radius, p.Direction * step, p.Params)
		if result then
			local ent = EntityService.GetFromInstance(result.Instance)
			if ent then
				if ent.Alive then
					hitEntity(p, ent, result.Position)
				else
					local list = table.clone(p.Excluded)
					table.insert(list, ent.Model)
					setExcluded(p, list)
				end
			else
				if p.OnHit then
					finish(p, result.Position)
					task.spawn(p.OnHit, nil, result.Instance, result.Position)
					continue
				end
				if p.Flags and p.Flags.Explode and p.AreaRadius > 0 then explode(p, result.Position, nil) end
				finish(p, result.Position)
			end
		else
			p.Position += p.Direction * step
			p.Traveled += step
			if p.Traveled >= p.Range - 0.01 then
				if p.OnHit then
					finish(p, p.Position)
					task.spawn(p.OnHit, nil, nil, p.Position)
					continue
				end
				if p.Flags and p.Flags.Explode and p.AreaRadius > 0 then explode(p, p.Position, nil) end
				finish(p, p.Position)
			end
		end
	end
end)

return ProjectileService
