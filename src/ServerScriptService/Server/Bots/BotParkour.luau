-- Parkour dos bots: subir em telhados (onde ficam 30% das orbes) e descer de volta.
-- O PathfindingService não liga o chão aos telhados (os jogadores sobem com o parkour do LXSTRZG: parede, mantle, dash), então
-- o bot faz o equivalente por conta própria:
--   1) PLANO (Plan): a partir do ponto da orbe no telhado, acha as bordas do telhado e, para cada uma, a base da fachada no chão
--      (parede reta, sem beiral em cima, chão firme). Cada candidato guarda a altura e a direção da parede. É calculado uma vez
--      por ponto de telhado e fica em cache (raycasts estáticos).
--   2) SUBIR (StartClimb/Step): o bot anda até a base (BotNav, rota normal), vira para a parede e sobe com velocidade constante
--      (LinearVelocity, animação "Base/Climbing" que o jogador também usa), passa da beirada e dá um passo para dentro do telhado.
--      Tempo limite e conferências abortam a subida se algo der errado (o cérebro marca a orbe como inalcançável).
--   3) DESCER (Descent): sem nenhuma rota do telhado para o chão, o bot anda até a borda mais próxima e sai por ela (um jogador
--      pularia do mesmo jeito; bots não levam dano de queda, como já era).
-- Tudo roda no servidor, no mesmo passo do BotBrain.Tick; nada aqui é visível como "bot" para os clientes.
local Workspace = game:GetService("Workspace")

local Clock = require(game:GetService("ReplicatedStorage").Shared.Utilities.Clock)
local BotAnim = require(script.Parent.BotAnim)

local BotParkour = {}

-- contadores (testes/depuração): subidas começadas, concluídas, abortadas e descidas
BotParkour.Stats = { Started = 0, Ok = 0, Aborted = 0, Descents = 0 }

BotParkour.ROOF_Y = 12          -- orbe/bot acima disto está num telhado (o chão da cidade fica abaixo de ~4)
local CLIMB_SPEED = 17          -- studs/s subindo
local PUSH_INTO_WALL = 1.2      -- studs/s contra a parede, para não se afastar dela
local OVER_CLEARANCE = 5.5      -- sobe até este tanto acima do telhado (passa de parapeitos)
local OVER_SPEED = 9
local OVER_SECONDS = 0.6
local MAX_HEIGHT = 75
local STAND_OFF = 1.9           -- distância da parede onde o bot começa a subir
local DESCENT_TIMEOUT = 9

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.IgnoreWater = true
params.RespectCanCollide = true

-- Raio estático: ignora corpos (jogadores/bots) e os itens de loot.
local function cast(origin: Vector3, dir: Vector3): RaycastResult?
	local filter: { Instance } = {}
	local items = Workspace:FindFirstChild("LootItems")
	if items then table.insert(filter, items) end
	for _ = 1, 4 do
		params.FilterDescendantsInstances = filter
		local r = Workspace:Raycast(origin, dir, params)
		if not r then return nil end
		local m = r.Instance:FindFirstAncestorOfClass("Model")
		if m and m:FindFirstChildOfClass("Humanoid") then
			table.insert(filter, m)
		else
			return r
		end
	end
	return nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Anda de `from` na direção `dir` sobre o telhado de altura roofY até a borda. Devolve a distância da borda (nil: não achou borda
-- limpa, ou há obstáculo alto no caminho).
local function marchToEdge(from: Vector3, dir: Vector3, roofY: number, maxDist: number): number?
	local last = 0
	local s = 2.5
	while s <= maxDist do
		local q = from + dir * s
		local h = cast(Vector3.new(q.X, roofY + 2, q.Z), Vector3.new(0, -5, 0))
		if h and math.abs(h.Position.Y - roofY) < 1.6 then
			last = s
		elseif h and h.Position.Y > roofY + 1.6 and h.Position.Y <= roofY + 4.5 then
			last = s -- parapeito/muretinha: conta como telhado (a subida passa por cima)
		elseif h and h.Position.Y > roofY + 4.5 then
			return nil -- caixa d'água, casa de máquinas...
		else
			-- a borda está entre `last` e `s`: refina de meio em meio stud
			local edge = last
			for t = last + 0.5, s, 0.5 do
				local qq = from + dir * t
				local hh = cast(Vector3.new(qq.X, roofY + 2, qq.Z), Vector3.new(0, -5, 0))
				if hh and hh.Position.Y > roofY - 1.6 and hh.Position.Y <= roofY + 4.5 then edge = t else break end
			end
			return edge
		end
		s += 2.5
	end
	return nil
end

-- Superfície do telhado embaixo de um ponto (Y), ou nil.
local function roofSurfaceY(pos: Vector3): number?
	local h = cast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -9, 0))
	return h and h.Position.Y or nil
end

local planCache: { [string]: any } = {}

local function keyOf(pos: Vector3): string
	return ("%d,%d,%d"):format(math.floor(pos.X / 2), math.floor(pos.Y / 2), math.floor(pos.Z / 2))
end

-- Candidatos de subida até o ponto do telhado. Cada um: { Base = Vector3 (chão), WallDir = Vector3 (da base para a parede),
-- RoofY = number, Height = number, Edge = Vector3 }. Lista vazia = ninguém sobe até ali.
function BotParkour.Plan(roofPos: Vector3): { any }
	local key = keyOf(roofPos)
	local cached = planCache[key]
	if cached then return cached end
	local cands = {}
	planCache[key] = cands
	local roofY = roofSurfaceY(roofPos)
	if not roofY then return cands end
	local from = Vector3.new(roofPos.X, roofY, roofPos.Z)
	for i = 0, 15 do
		local ang = i * math.pi / 8
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local dist = marchToEdge(from, dir, roofY, 90)
		if dist then
			local edge = from + dir * dist
			local out = edge + dir * 2.5
			local ground = cast(Vector3.new(out.X, roofY + 1, out.Z), Vector3.new(0, -(roofY + 40), 0))
			if ground and roofY - ground.Position.Y >= 6 and roofY - ground.Position.Y <= MAX_HEIGHT and ground.Position.Y < BotParkour.ROOF_Y - 4 then
				local gy = ground.Position.Y
				-- fachada: parede logo na frente da borda, na altura do peito de quem está no chão
				local wall = cast(Vector3.new(out.X, gy + 3, out.Z), -dir * 9)
				if wall then
					local base = Vector3.new(wall.Position.X, gy + 3, wall.Position.Z) + dir * STAND_OFF
					local floorHit = cast(base + Vector3.new(0, 1, 0), Vector3.new(0, -8, 0))
					-- coluna acima da base livre (sem marquise/varanda) e parede ainda reta lá em cima
					local blocked = cast(base, Vector3.new(0, roofY - base.Y + OVER_CLEARANCE, 0))
					local top = cast(Vector3.new(base.X, roofY - 1, base.Z), -dir * 5)
					if floorHit and not blocked and top and flat(top.Position - wall.Position).Magnitude < 2.5 then
						table.insert(cands, {
							Base = Vector3.new(base.X, floorHit.Position.Y + 3, base.Z), WallDir = -dir,
							RoofY = roofY, Height = roofY - floorHit.Position.Y, Edge = edge,
						})
					end
				end
			end
		end
	end
	return cands
end

-- Candidato mais perto do bot que ainda não falhou.
function BotParkour.Choose(cands: { any }, from: Vector3, used: { [any]: boolean }?): any?
	local best, bestD
	for _, c in cands do
		if not (used and used[c]) then
			local d = flat(c.Base - from).Magnitude
			if not bestD or d < bestD then best, bestD = c, d end
		end
	end
	return best
end

-- Estado ---------------------------------------------------------------------------------------------------------------------

function BotParkour.OnRoof(bot): boolean
	return bot.Humanoid.FloorMaterial ~= Enum.Material.Air and bot.Root.Position.Y > BotParkour.ROOF_Y and not bot.Entity.Dropping
end

function BotParkour.IsClimbing(bot): boolean
	return bot.Climb ~= nil
end

local function endClimb(bot, ok: boolean, reason: string?)
	local c = bot.Climb
	if not c then return end
	bot.Climb = nil
	if c.LV and c.LV.Parent then c.LV:Destroy() end
	if c.Att and c.Att.Parent then c.Att:Destroy() end
	BotAnim.SetClimb(bot, false)
	bot.ClimbResult = ok and "ok" or "abort"
	if ok then BotParkour.Stats.Ok += 1 else BotParkour.Stats.Aborted += 1 end
	if not ok and Workspace:GetAttribute("DevBotDebug") == true then
		warn(("[BotParkour] subida abortada (%s) altura=%.0f pos=%s"):format(tostring(reason), c.Cand.Height, tostring(bot.Root.Position)))
	end
	bot.ClimbReason = reason
	bot.ClimbEnded = Clock.Now()
end

function BotParkour.StartClimb(bot, cand): boolean
	if bot.Climb or not cand then return false end
	local root = bot.Root
	local att = Instance.new("Attachment")
	att.Name = "ClimbAtt"
	att.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "ClimbVel"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = 1e6
	lv.VectorVelocity = cand.WallDir * PUSH_INTO_WALL + Vector3.new(0, CLIMB_SPEED, 0)
	lv.Parent = root
	BotParkour.Stats.Started += 1
	bot.Climb = { Cand = cand, LV = lv, Att = att, Phase = "Up", Start = Clock.Now(), PhaseStart = Clock.Now() }
	bot.ClimbResult = nil
	BotAnim.SetClimb(bot, true)
	return true
end

-- Um passo da subida (a cada Tick). Devolve true se ainda está subindo.
local function stepClimb(bot, now: number): boolean
	local c = bot.Climb
	local cand = c.Cand
	local pos = bot.Root.Position
	if not bot.Entity.Alive then endClimb(bot, false, "morreu") return false end
	-- limites: tempo e distância da parede (se foi empurrado para longe, desiste); na passada para dentro do telhado ela se afasta de propósito
	local expected = cand.Height / CLIMB_SPEED
	if now - c.Start > expected + 3.5 then
		endClimb(bot, false, ("tempo (y=%.1f)"):format(pos.Y))
		return false
	end
	if c.Phase == "Up" and flat(pos - cand.Base).Magnitude > 5 then
		endClimb(bot, false, ("longe da parede (%.1f)"):format(flat(pos - cand.Base).Magnitude))
		return false
	end
	bot.MoveDir = Vector3.zero
	bot.FaceDir = cand.WallDir
	if c.Phase == "Up" then
		-- corrige a deriva lateral (mantém-se na coluna da base) sem se afastar da parede
		local off = flat(cand.Base - pos)
		local side = off - cand.WallDir * off:Dot(cand.WallDir)
		if side.Magnitude > 6 then side = side.Unit * 6 end
		c.LV.VectorVelocity = cand.WallDir * PUSH_INTO_WALL + side * 3 + Vector3.new(0, CLIMB_SPEED, 0)
		if pos.Y >= cand.RoofY + OVER_CLEARANCE then
			c.Phase, c.PhaseStart = "Over", now
			c.LV.VectorVelocity = cand.WallDir * OVER_SPEED + Vector3.new(0, 1, 0)
		end
	else
		if now - c.PhaseStart >= OVER_SECONDS then
			endClimb(bot, true)
			return false
		end
	end
	return true
end

-- Descida ---------------------------------------------------------------------------------------------------------------------

-- Borda de telhado mais próxima de `pos` (para onde o bot caminha e pula). Devolve { Edge, Dir } ou nil.
local function nearestEdge(pos: Vector3)
	local roofY = roofSurfaceY(Vector3.new(pos.X, pos.Y - 2, pos.Z)) or (pos.Y - 3)
	local from = Vector3.new(pos.X, roofY, pos.Z)
	local best
	for i = 0, 15 do
		local ang = i * math.pi / 8
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local dist = marchToEdge(from, dir, roofY, 120)
		if dist and (not best or dist < best.Dist) then
			local out = from + dir * (dist + 2.5)
			local ground = cast(Vector3.new(out.X, roofY + 1, out.Z), Vector3.new(0, -(roofY + 40), 0))
			if ground and roofY - ground.Position.Y >= 5 then
				best = { Edge = from + dir * dist, Dir = dir, Dist = dist, RoofY = roofY }
			end
		end
	end
	return best
end

function BotParkour.StartDescent(bot): boolean
	if bot.Descent then return true end
	local pos = bot.Root.Position
	local e = nearestEdge(pos)
	if not e then return false end
	BotParkour.Stats.Descents += 1
	bot.Descent = { Edge = e.Edge, Dir = e.Dir, RoofY = e.RoofY, Start = Clock.Now(), Stage = "ToEdge", StuckAt = nil }
	return true
end

local function stepDescent(bot, now: number)
	local d = bot.Descent
	local pos = bot.Root.Position
	if now - d.Start > DESCENT_TIMEOUT then
		bot.Descent = nil
		bot.DescentFailedAt = now
		return
	end
	local grounded = bot.Humanoid.FloorMaterial ~= Enum.Material.Air
	if d.Stage == "ToEdge" then
		local to = flat(d.Edge - pos)
		if to.Magnitude < 1.4 then
			d.Stage = "Off"
			d.OffAt = now
		else
			bot.MoveDir = to.Unit
			bot.FaceDir = to.Unit
			return
		end
	end
	-- "Off": segue para fora da borda; pula se ficar parado (parapeito) e termina ao pisar no chão lá embaixo
	bot.MoveDir = d.Dir
	bot.FaceDir = d.Dir
	if grounded and pos.Y < BotParkour.ROOF_Y then
		bot.Descent = nil
		return
	end
	if grounded and now - d.OffAt > 0.8 then
		local v = bot.Root.AssemblyLinearVelocity
		if flat(v).Magnitude < 2 then bot.ForceJump = true end
	end
end

-- Tick: chamado antes do objetivo. Devolve true se o parkour está no controle do movimento neste passo.
-- goal/lootItem: o que o cérebro quer; se estiver num telhado sem motivo para ficar, desce.
function BotParkour.Tick(bot, goal: string, lootItem: any?, fighting: boolean, now: number): boolean
	if bot.Climb then
		return stepClimb(bot, now)
	end
	if bot.Descent then
		stepDescent(bot, now)
		return bot.Descent ~= nil
	end
	if fighting or not BotParkour.OnRoof(bot) then return false end
	if now - (bot.DescentFailedAt or -math.huge) < 4 then return false end
	-- tem orbe neste mesmo telhado para pegar? então fica
	if goal == "Loot" and lootItem and lootItem.Position.Y > BotParkour.ROOF_Y
		and math.abs(lootItem.Position.Y - bot.Root.Position.Y) < 10 and flat(lootItem.Position - bot.Root.Position).Magnitude < 70 then
		return false
	end
	if BotParkour.StartDescent(bot) then
		stepDescent(bot, now)
		return bot.Descent ~= nil
	end
	return false
end

function BotParkour.Abort(bot, reason: string?)
	endClimb(bot, false, reason or "abortada")
	bot.Descent = nil
end

return BotParkour
