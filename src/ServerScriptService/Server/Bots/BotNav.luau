-- Navegação dos bots: anda reto quando está perto e com linha livre; senão usa o PathfindingService com fila e orçamento
-- (cada cálculo custa ~125-170 ms na cidade: no máximo Path.MaxConcurrent ao mesmo tempo e um intervalo mínimo por bot).
-- Recalcula quando a rota é bloqueada à frente (Path.Blocked: a Singularidade muda o mapa) e quando o bot fica preso.
local PathfindingService = game:GetService("PathfindingService")
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Bots)
local Clock = require(RS.Shared.Utilities.Clock)
local BotStairs = require(script.Parent.BotStairs)

local BotNav = {}

local cfg = Config.Path
local queue: { any } = {}
local activeComputes = 0

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function rayParams(bot)
	local p = bot.NavRay
	if not p then
		p = RaycastParams.new()
		p.FilterType = Enum.RaycastFilterType.Exclude
		p.FilterDescendantsInstances = { bot.Model }
		p.IgnoreWater = true
		bot.NavRay = p
	end
	return p
end

-- Linha livre (à altura do joelho e do peito) até o ponto: sem parede nem prédio no caminho.
local function clearLine(bot, to: Vector3): boolean
	local from = bot.Root.Position
	local params = rayParams(bot)
	for _, dy in { -1.2, 1.5 } do
		local o = from + Vector3.new(0, dy, 0)
		local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
		if Workspace:Raycast(o, d, params) then return false end
	end
	-- sem buraco/precipício à frente: chão a pouca distância logo antes do destino
	local f = flat(to - from)
	if f.Magnitude < 0.1 then return true end
	local ahead = from + f.Unit * math.min(6, f.Magnitude)
	local ground = Workspace:Raycast(ahead + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), params)
	return ground ~= nil
end

local function newNav()
	return {
		Dest = nil, Version = 0, Waypoints = nil, Index = 1, Mode = "Idle", -- Idle | Direct | Path | Pending
		Status = "Idle", -- Idle | Moving | Arrived | Failed
		LastCompute = -math.huge, Dirty = false, Blocked = nil,
		StuckT = 0, CheckAt = 0, LastPos = nil, StuckCount = 0,
	}
end

function BotNav.Init(bot)
	bot.Nav = newNav()
end

local function disconnect(nav)
	if nav.Blocked then nav.Blocked:Disconnect() nav.Blocked = nil end
end

function BotNav.Stop(bot)
	local nav = bot.Nav
	disconnect(nav)
	nav.Dest, nav.Waypoints, nav.Mode, nav.Status = nil, nil, "Idle", "Idle"
	nav.Version += 1
	bot.MoveDir = Vector3.zero
end

-- Destino novo (ou o mesmo: não recalcula à toa).
-- tolerance: quanto o destino pode andar sem recalcular (alvo em movimento = maior).
function BotNav.SetDestination(bot, dest: Vector3, tolerance: number?)
	local nav = bot.Nav
	if nav.Dest and flat(nav.Dest - dest).Magnitude < (tolerance or 5) then
		-- mesmo destino: só tenta de novo depois de falhar se já passou um tempo
		if nav.Status ~= "Failed" or Clock.Now() - (nav.FailedAt or 0) < 3 then return end
	end
	disconnect(nav)
	nav.Dest = dest
	nav.Version += 1
	nav.Waypoints = nil
	nav.Mode = "Pending"
	nav.Status = "Moving"
	nav.StuckT, nav.StuckCount = 0, 0
	nav.Dirty = true
end

function BotNav.Status(bot): string
	return bot.Nav.Status
end

function BotNav.HasDestination(bot): boolean
	return bot.Nav.Dest ~= nil and bot.Nav.Status == "Moving"
end

-- Fila de cálculos ------------------------------------------------------------------------------------------------------

local function runCompute(bot, version: number)
	local nav = bot.Nav
	activeComputes += 1
	local dest = nav.Dest
	local ok, path = pcall(function()
		-- destino ou bot num andar/telhado: liga as escadas do prédio
		local new = dest.Y > 6 and BotStairs.Ensure(dest)
		if bot.Root.Position.Y > 9 then new = BotStairs.Ensure(bot.Root.Position) or new end
		if new then task.wait(1) end
		local tight = dest.Y > 6 or bot.Root.Position.Y > 9 -- porta do telhado e escada são estreitas
		local p = PathfindingService:CreatePath({
			AgentRadius = tight and 1.2 or cfg.AgentRadius, AgentHeight = cfg.AgentHeight, AgentCanJump = true,
			WaypointSpacing = cfg.WaypointSpacing,
			Costs = { Water = 20 },
		})
		p:ComputeAsync(bot.Root.Position, dest)
		return p
	end)
	activeComputes -= 1
	if nav.Version ~= version or not bot.Entity.Alive then return end -- o destino mudou enquanto calculava
	if ok and path.Status == Enum.PathStatus.Success then
		nav.Waypoints = path:GetWaypoints()
		nav.Index = math.min(2, #nav.Waypoints)
		nav.Mode = "Path"
		nav.Dirty = false
		nav.StuckT = 0
		disconnect(nav)
		nav.Blocked = path.Blocked:Connect(function(blockedIdx: number)
			if blockedIdx >= nav.Index then nav.Dirty = true end
		end)
	else
		nav.Mode = "Idle"
		nav.Status = "Failed"
		nav.FailedDest = dest
		nav.FailedAt = Clock.Now()
		nav.Dirty = false
	end
end

local function pump()
	while activeComputes < cfg.MaxConcurrent and #queue > 0 do
		local job = table.remove(queue, 1)
		local bot, version = job.Bot, job.Version
		if bot.Nav and bot.Nav.Version == version and bot.Entity.Alive then
			bot.Nav.Queued = false
			task.spawn(runCompute, bot, version)
		end
	end
end

local function requestCompute(bot)
	local nav = bot.Nav
	if nav.Queued then return end
	local now = Clock.Now()
	if now - nav.LastCompute < cfg.MinRepathSeconds then return end
	nav.LastCompute = now
	nav.Queued = true
	nav.Dirty = false
	table.insert(queue, { Bot = bot, Version = nav.Version })
	pump()
end

-- Segue o caminho. Chamado a cada Tick. Devolve a direção de movimento (plana) e se deve pular.
function BotNav.Update(bot, dt: number): (Vector3, boolean)
	local nav = bot.Nav
	local root = bot.Root
	if not nav.Dest or nav.Status ~= "Moving" then return Vector3.zero, false end
	pump()
	local pos = root.Position
	local toDest = flat(nav.Dest - pos)
	local dist = toDest.Magnitude
	local jump = false

	if dist < cfg.ReachDistance + 1 and math.abs(nav.Dest.Y - pos.Y) < 9 then
		nav.Status = "Arrived"
		return Vector3.zero, false
	end

	-- perto e com linha livre: anda reto (não precisa de rota)
	if dist <= cfg.DirectDistance and math.abs(nav.Dest.Y - pos.Y) < 7 and (nav.Mode == "Pending" or nav.Mode == "Direct" or nav.Mode == "Idle") then
		if clearLine(bot, nav.Dest) then
			nav.Mode = "Direct"
			bot.NavDirect = true
		elseif nav.Mode == "Direct" then
			nav.Mode = "Pending"
			nav.Dirty = true
		end
	end

	local dir = Vector3.zero
	if nav.Mode == "Direct" then
		dir = toDest.Unit
	elseif nav.Mode == "Path" and nav.Waypoints then
		local wps = nav.Waypoints
		local wp = wps[nav.Index]
		-- passou do waypoint (ou chegou perto)? avança; salta no que pede pulo
		while wp and flat(wp.Position - pos).Magnitude < cfg.ReachDistance do
			if wp.Action == Enum.PathWaypointAction.Jump then jump = true end
			nav.Index += 1
			wp = wps[nav.Index]
		end
		if wp then
			dir = flat(wp.Position - pos)
			if dir.Magnitude > 0.01 then dir = dir.Unit end
			if wp.Action == Enum.PathWaypointAction.Jump and flat(wp.Position - pos).Magnitude < 6 then jump = true end
		else
			-- acabaram os waypoints: o resto é reto até o destino
			dir = dist > 0.1 and toDest.Unit or Vector3.zero
			if dist < cfg.ReachDistance + 2 then
				nav.Status = "Arrived"
				return Vector3.zero, false
			end
			nav.Mode = "Pending"
			nav.Dirty = true
		end
	end

	-- rota precisa (re)calcular
	if nav.Dirty or nav.Mode == "Pending" then
		requestCompute(bot)
		if nav.Mode == "Pending" and dist > 6 then dir = toDest.Unit end -- enquanto calcula, vai na direção do destino
	end

	-- preso: pouca coisa andada em meio segundo
	local now = Clock.Now()
	if now >= nav.CheckAt then
		if nav.LastPos and dir.Magnitude > 0.1 then
			local moved = flat(pos - nav.LastPos).Magnitude
			if moved < 1.1 then
				nav.StuckT += 0.5
				if nav.StuckT >= cfg.StuckSeconds then
					nav.StuckT = 0
					nav.StuckCount += 1
					jump = true
					nav.Dirty = true
					if nav.StuckCount >= 4 then
						nav.Status = "Failed"
						nav.FailedDest = nav.Dest
						nav.FailedAt = now
					end
				end
			else
				nav.StuckT = 0
				if moved > 3 then nav.StuckCount = 0 end
			end
		end
		nav.LastPos = pos
		nav.CheckAt = now + 0.5
	end
	return dir, jump
end

-- Marca um destino como inalcançável por um tempo (o cérebro escolhe outro).
function BotNav.WasUnreachable(bot, dest: Vector3): boolean
	local list = bot.Unreachable
	if not list then return false end
	local now = Clock.Now()
	for i = #list, 1, -1 do
		local u = list[i]
		if now > u.Until then
			table.remove(list, i)
		elseif flat(u.Pos - dest).Magnitude < 8 then
			return true
		end
	end
	return false
end

function BotNav.MarkUnreachable(bot, dest: Vector3)
	bot.Unreachable = bot.Unreachable or {}
	table.insert(bot.Unreachable, { Pos = dest, Until = Clock.Now() + cfg.UnreachableSeconds })
end

return BotNav
