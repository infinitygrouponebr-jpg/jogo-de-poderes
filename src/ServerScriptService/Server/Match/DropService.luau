-- Queda: todos começam sem poderes, em posições distribuídas ao longo de uma linha de voo, e descem controlando a direção
-- (o cliente aplica o movimento: DropController; o servidor posiciona, marca a fase pelo atributo DropPhase do personagem
-- — "Freefall" ou "Land" (pouso de impacto, sem paraquedas), usado pelo visual de todos os clientes — valida o pouso e coloca
-- no chão quem passar do limite).
local RS = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(RS.Shared.Config.Match)
local LootConfig = require(RS.Shared.Config.Loot)
local Clock = require(RS.Shared.Utilities.Clock)
local EntityService = require(script.Parent.Parent.Combat.EntityService)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local MatchLog = require(script.Parent.Parent.Core.MatchLog)
local MovementValidator = require(script.Parent.Parent.AntiExploit.MovementValidator)

local DropService = {}
-- Bots descem como os jogadores: o servidor guia a descida deles (BotService liga este gancho: (entidade, payload|nil, ligado)).
DropService.BotDrive = nil

local LAND_DISTANCE = 5 -- raiz a este tanto do chão = pousou (o HRP fica ~3 studs acima dos pés)

local rayParams = setmetatable({}, { __mode = "k" })

-- Distância da raiz até o chão logo abaixo (nil se não houver chão em maxDist).
local function groundDistance(e, maxDist: number): number?
	local params = rayParams[e]
	if not params then
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { e.Model }
		rayParams[e] = params
	end
	local origin = e.Root.Position
	local hit = Workspace:Raycast(origin, Vector3.new(0, -maxDist, 0), params)
	return hit and (origin.Y - hit.Position.Y) or nil
end

local function setPhase(e, phase: string?)
	if e.Model:GetAttribute("DropPhase") ~= phase then e.Model:SetAttribute("DropPhase", phase) end
end

local function endDrop(e)
	e.Dropping = false
	MatchLog.Landed(e)
	setPhase(e, nil)
	MovementValidator.Grant(e, 2.5)
	if e.Player then Remotes.DropControl:FireClient(e.Player, false)
	elseif e.IsBot and DropService.BotDrive then DropService.BotDrive(e, nil, false) end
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
	local payload = {
		Altitude = cfg.Altitude, Modes = cfg.Modes, Land = cfg.Land, Accel = cfg.Accel, Strafe = cfg.Strafe,
		Center = LootConfig.Area.Center, Radius = LootConfig.Area.Radius,
	}
	for i, e in order do
		local t = n == 1 and 0.5 or (i - 1) / (n - 1)
		local pos = LootConfig.Area.Center + dir * (half * (1 - 2 * t)) + Vector3.new(0, cfg.Altitude, 0)
		e.Dropping = true
		setPhase(e, "Freefall")
		MovementValidator.Grant(e, 2)
		e.Model:PivotTo(CFrame.new(pos))
		e.Root.AssemblyLinearVelocity = Vector3.zero
		if e.Player then Remotes.DropControl:FireClient(e.Player, true, payload)
		elseif e.IsBot and DropService.BotDrive then DropService.BotDrive(e, payload, true) end
	end

	local landHeight = cfg.Land.Height
	local deadline = Clock.Now() + cfg.MaxSeconds
	while Clock.Now() < deadline do
		local pending = 0
		for _, e in order do
			if e.Dropping then
				if not e.Alive or not e.Model.Parent then
					e.Dropping = false
					if e.Model.Parent then setPhase(e, nil) end
				else
					local agl = groundDistance(e, cfg.Altitude + 400)
					if agl and agl <= LAND_DISTANCE then
						endDrop(e)
					else
						setPhase(e, (agl and agl <= landHeight) and "Land" or "Freefall")
						pending += 1
					end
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
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = { e.Model }
				local hit = Workspace:Raycast(e.Root.Position, Vector3.new(0, -4000, 0), params)
				if hit then
					e.Model:PivotTo(CFrame.new(hit.Position + Vector3.new(0, 3.5, 0)))
					e.Root.AssemblyLinearVelocity = Vector3.zero
				end
			end
			endDrop(e)
		end
	end
	return order
end

return DropService
