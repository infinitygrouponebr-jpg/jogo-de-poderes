-- Queda dos bots. Nos jogadores o cliente move o personagem (DropController); aqui o servidor faz o mesmo com um
-- LinearVelocity, com as MESMAS velocidades, aceleração, pouso de impacto e limite do mapa (payload do DropService), para
-- a queda ser justa. O bot escolhe um ponto de pouso e alterna planar / mergulho / frear para chegar perto dele.
local Workspace = game:GetService("Workspace")

local BotDrop = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function BotDrop.Start(bot, payload, target: Vector3)
	BotDrop.Stop(bot)
	local root: BasePart = bot.Root
	local att = Instance.new("Attachment")
	att.Name = "DropAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "DropLV"
	lv.Attachment0 = att
	lv.MaxForce = 1e7
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = Vector3.zero
	lv.Parent = root
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { bot.Model }
	bot.Drop = { Cfg = payload, Target = target, Vel = Vector3.zero, Att = att, LV = lv, Params = params, Fwd = Vector3.new(0, 0, -1) }
end

function BotDrop.Stop(bot)
	local d = bot.Drop
	if not d then return end
	bot.Drop = nil
	if d.LV then d.LV:Destroy() end
	if d.Att then d.Att:Destroy() end
end

function BotDrop.SetTarget(bot, target: Vector3)
	if bot.Drop then bot.Drop.Target = target end
end

-- Alcance horizontal estimado (studs) de cada modo a partir da altura `agl` (mesma conta do cliente).
local function reach(cfg, agl: number, mode): number
	local c = cfg.Land
	local freeDrop = math.max(0, agl - c.Height)
	local landTime = math.min(agl, c.Height) / c.V
	return mode.H * (freeDrop / mode.V) + c.H * landTime
end

-- Um passo da queda (chamado a cada Tick). Devolve a direção para onde o bot deve olhar.
function BotDrop.Step(bot, dt: number): Vector3?
	local d = bot.Drop
	if not d then return nil end
	local cfg, c = d.Cfg, d.Cfg.Land
	local root: BasePart = bot.Root
	local origin = root.Position
	local hit = Workspace:Raycast(origin, Vector3.new(0, -(cfg.Altitude + 600), 0), d.Params)
	local agl = hit and (origin.Y - hit.Position.Y) or origin.Y

	local to = flat(d.Target - origin)
	local dist = to.Magnitude
	local fwd = dist > 2 and to.Unit or d.Fwd
	d.Fwd = fwd

	local chute = agl <= c.Height
	local H, V
	local dive, brake = false, false
	if chute then
		-- pouso de impacto: perto do alvo segue reto; longe, empurra um pouco (BoostH) ao mergulhar
		dive = dist > c.H * (math.min(agl, c.Height) / c.V) * 1.1
		brake = dist < c.BrakeH * (math.min(agl, c.Height) / c.BrakeV) * 0.7
		H = dive and c.BoostH or (brake and c.BrakeH or c.H)
		V = brake and c.BrakeV or c.V
		if agl <= 22 then V = math.min(V, 11) end
	else
		local glideReach = reach(cfg, agl, cfg.Modes.Glide)
		local diveReach = reach(cfg, agl, cfg.Modes.Dive)
		local brakeReach = reach(cfg, agl, cfg.Modes.Brake)
		local m = cfg.Modes.Glide
		if dist >= diveReach * 0.97 then
			m = cfg.Modes.Glide
		elseif dist >= brakeReach then
			m = cfg.Modes.Dive
		else
			m = cfg.Modes.Brake
		end
		-- se nem planando chega (alvo longe demais), planar é o melhor possível
		if glideReach < dist then m = cfg.Modes.Glide end
		H, V = m.H, m.V
	end

	local horizontal = fwd * H
	-- limite do mapa (como no cliente)
	local off = Vector3.new(origin.X - cfg.Center.X, 0, origin.Z - cfg.Center.Z)
	if off.Magnitude > cfg.Radius * 0.96 then
		local outward = off.Unit
		local out = horizontal:Dot(outward)
		if out > 0 then horizontal -= outward * out end
	end
	local target = horizontal + Vector3.new(0, -V, 0)
	local delta = target - d.Vel
	local step = cfg.Accel * dt
	d.Vel = (delta.Magnitude <= step) and target or (d.Vel + delta.Unit * step)
	d.LV.VectorVelocity = d.Vel
	return fwd
end

return BotDrop
