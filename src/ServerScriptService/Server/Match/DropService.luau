-- Queda: todos começam sem poderes, em posições distribuídas ao longo de uma linha de voo, e planam
-- (o cliente aplica o movimento; o servidor valida o pouso e coloca no chão quem passar do limite).
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(RS.Shared.Config.Match)
local LootConfig = require(RS.Shared.Config.Loot)
local Clock = require(RS.Shared.Utilities.Clock)
local EntityService = require(script.Parent.Parent.Combat.EntityService)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local MovementValidator = require(script.Parent.Parent.AntiExploit.MovementValidator)

local DropService = {}

local function groundBelow(e, fromY: number?): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { e.Model }
	local origin = e.Root.Position
	local hit = Workspace:Raycast(origin, Vector3.new(0, -(fromY or 6) , 0), params)
	return hit and hit.Position or nil
end

local function endDrop(e)
	e.Dropping = false
	MovementValidator.Grant(e, 2.5)
	if e.Player then Remotes.DropControl:FireClient(e.Player, false) end
end

-- Bloqueia até todos pousarem ou o tempo máximo acabar. Retorna a lista de entidades usadas.
function DropService.Run(entities, rng: Random?, overrides)
	rng = rng or Random.new()
	local cfg = table.clone(Config.Drop)
	if overrides then for k, v in overrides do cfg[k] = v end end

	local order = table.clone(entities)
	for i = #order, 2, -1 do
		local j = rng:NextInteger(1, i)
		order[i], order[j] = order[j], order[i]
	end

	local angle = rng:NextNumber(0, math.pi * 2)
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local half = LootConfig.Area.Radius * cfg.LineScale
	local n = #order
	for i, e in order do
		local t = n == 1 and 0.5 or (i - 1) / (n - 1)
		local pos = LootConfig.Area.Center + dir * (half * (1 - 2 * t)) + Vector3.new(0, cfg.Altitude, 0)
		e.Dropping = true
		MovementValidator.Grant(e, 2)
		e.Model:PivotTo(CFrame.new(pos))
		e.Root.AssemblyLinearVelocity = Vector3.zero
		if e.Player then
			Remotes.DropControl:FireClient(e.Player, true, { HSpeed = cfg.HSpeed, VSpeed = cfg.VSpeed, Altitude = cfg.Altitude })
		end
	end

	local deadline = Clock.Now() + cfg.MaxSeconds
	while Clock.Now() < deadline do
		local pending = 0
		for _, e in order do
			if e.Dropping then
				if not e.Alive or not e.Model.Parent then
					e.Dropping = false
				elseif groundBelow(e, 5) then
					endDrop(e)
				else
					pending += 1
				end
			end
		end
		if pending == 0 then break end
		task.wait(0.25)
	end

	-- quem não pousou: posiciona no chão (justo para todos: mesmo limite de tempo)
	for _, e in order do
		if e.Dropping then
			if e.Alive and e.Model.Parent then
				local hit = groundBelow(e, 2000)
				if hit then
					e.Model:PivotTo(CFrame.new(hit + Vector3.new(0, 3.5, 0)))
					e.Root.AssemblyLinearVelocity = Vector3.zero
				end
			end
			endDrop(e)
		end
	end
	return order
end

return DropService
