-- Parkour dos bots: subir em telhados (onde ficam 30% das orbes) e descer de volta.
-- O PathfindingService não liga o chão aos telhados (os jogadores sobem com o parkour do LXSTRZG: parede, mantle, dash), então
-- o bot faz o equivalente por conta própria:
--   1) PLANO (Plan): a partir do ponto da orbe no telhado, acha as bordas do telhado e, para cada uma, a base da fachada no chão
--      (parede reta, sem beiral em cima, chão firme). Cada candidato guarda a altura e a direção da parede. É calculado uma vez
--      por ponto de telhado e fica em cache (raycasts estáticos).
--   2) SUBIR (StartClimb): o bot anda até a base (BotNav, rota normal), vira para a parede e faz a MESMA sequência do jogador:
--      pulo -> chute na parede -> pulo duplo -> escalada de borda (mantle), com as alturas do MovementConfig e os mesmos clipes.
--      Por isso só sobe telhados de até MAX_HEIGHT (~24 studs), como um jogador sem gancho. Tempo limite e conferências
--      abortam a subida se algo der errado (o cérebro marca a orbe como inalcançável).
--      Mais alto que isso (ou sem fachada limpa), o bot entra no prédio e sobe pela escada (BotStairs).
--   3) DESCER (Descent): sem nenhuma rota do telhado para o chão, o bot anda até a borda mais próxima e sai por ela (um jogador
--      pularia do mesmo jeito; bots não levam dano de queda, como já era).
-- Tudo roda no servidor, no mesmo passo do BotBrain.Tick; nada aqui é visível como "bot" para os clientes.
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local PhysicsService = game:GetService("PhysicsService")

local Clock = require(game:GetService("ReplicatedStorage").Shared.Utilities.Clock)
local BotAnim = require(script.Parent.BotAnim)
local BotStairs = require(script.Parent.BotStairs)

local BotParkour = {}

-- contadores (testes/depuração): subidas começadas, concluídas, abortadas e descidas
BotParkour.Stats = { Started = 0, Ok = 0, Aborted = 0, Descents = 0 }

BotParkour.ROOF_Y = 12          -- orbe/bot acima disto está num telhado (o chão da cidade fica abaixo de ~4)
local MovementConfig = require(game:GetService("ReplicatedStorage").LXSTRZG_Movement.MovementConfig)
local Mantle = MovementConfig.mantle
local WallKickCfg = MovementConfig.wallKick
local DoubleJumpCfg = MovementConfig.doubleJump
local JUMP_HEIGHT = 7.2         -- Balance.Movement.JumpHeight (o Humanoid do bot já usa esse valor)
local OVER_CLEARANCE = 5.5      -- espaço livre acima do telhado (o corpo cabe na borda, como o FIT do Mantle)
-- o mais alto que pulo + chute + pulo duplo + mantle alcança (7.2 + 6 + 7 + 5.6 = 25.8), com folga
local MAX_HEIGHT = 24
local STAND_OFF = 1.9           -- distância da parede onde o bot começa a subir
local HOLD = 1.9                -- distância da face da parede mantida no ar (o chute pede a parede a até 2.6)
local BODY_RADIUS = 1.0         -- a coluna da subida é testada com uma esfera do tamanho do corpo (peitoris, marquises)
local MANTLE_RISE = 0.6         -- fração do mantle subindo (depois entra na borda), igual ao Moves/Mantle
local MANTLE_IN = 1.3           -- o quanto o corpo termina para dentro da borda além da face (Moves/Mantle: 0.9 + IN - 0.9)
local CLIMB_TIMEOUT = 4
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

-- O mesmo, com uma esfera (o corpo inteiro, não só uma linha).
local function castSphere(origin: Vector3, radius: number, dir: Vector3): RaycastResult?
	local filter: { Instance } = {}
	local items = Workspace:FindFirstChild("LootItems")
	if items then table.insert(filter, items) end
	for _ = 1, 4 do
		params.FilterDescendantsInstances = filter
		local r = Workspace:Spherecast(origin, radius, dir, params)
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
				-- fachada: parede logo na frente da borda, medida em três alturas (pé, meio, topo). Vale a face mais saliente: um
				-- MeshPart com colisão em caixa vai até a borda do telhado mesmo onde o raio ao nível da rua acha um recuo, e o corpo
				-- bateria nela. Faces muito diferentes (marquise, recuo grande) = não é uma parede reta: sem subida aqui.
				local wall = cast(Vector3.new(out.X, gy + 3, out.Z), -dir * 9)
				local mid = cast(Vector3.new(out.X, (gy + roofY) / 2, out.Z), -dir * 9)
				local hi = cast(Vector3.new(out.X, roofY - 1, out.Z), -dir * 9)
				local straight = false
				local outer = 0
				if wall and mid and hi then
					local dW = (wall.Position - out):Dot(dir)
					local dM = (mid.Position - out):Dot(dir)
					local dH = (hi.Position - out):Dot(dir)
					outer = math.max(dW, dM, dH)
					straight = outer - math.min(dW, dM, dH) < 2.5
					outer -= dW
				end
				if straight then
					local face = Vector3.new(wall.Position.X, 0, wall.Position.Z) + dir * outer
					local base = Vector3.new(face.X, gy + 3, face.Z) + dir * STAND_OFF
					local floorHit = cast(base + Vector3.new(0, 1, 0), Vector3.new(0, -8, 0))
					-- coluna acima da base livre para o corpo inteiro (sem marquise/varanda/peitoril)
					local blocked = castSphere(base, BODY_RADIUS, Vector3.new(0, roofY - base.Y + OVER_CLEARANCE, 0))
					-- a borda que as mãos pegam: o topo logo depois da face (telhado ou parapeito), como o Mantle.probe
					local overLedge = Vector3.new(face.X, roofY + 5, face.Z) - dir * 0.9
					local ledge = cast(overLedge, Vector3.new(0, -9, 0))
					local ledgeY = ledge and ledge.Normal.Y > 0.7 and ledge.Position.Y or nil
					local height = (ledgeY and floorHit) and ledgeY - floorHit.Position.Y or math.huge
					if floorHit and not blocked and ledgeY and height <= MAX_HEIGHT then
						table.insert(cands, {
							Base = Vector3.new(base.X, floorHit.Position.Y + 3, base.Z), WallDir = -dir, Face = face,
							RoofY = roofY, LedgeY = ledgeY, Height = height, Edge = edge,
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

-- Durante a subida só a raiz do bot colide (como a física do jogador, que é a da raiz): os clipes de mortal giram cabeça e
-- tronco contra a parede, e o atrito roubava metade do pulo duplo.
local CLIMB_GROUP = "BotClimb"
local function ensureClimbGroup()
	if PhysicsService:IsCollisionGroupRegistered(CLIMB_GROUP) then return true end
	local ok = pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, CLIMB_GROUP)
	if not ok then return false end
	for _, g in PhysicsService:GetRegisteredCollisionGroups() do
		pcall(PhysicsService.CollisionGroupSetCollidable, PhysicsService, CLIMB_GROUP, g.name, false)
	end
	return true
end

local function ghostBody(bot, c)
	if not ensureClimbGroup() then return end
	c.Groups = {}
	for _, part in bot.Model:GetChildren() do
		if part:IsA("BasePart") and part ~= bot.Root then
			c.Groups[part] = part.CollisionGroup
			part.CollisionGroup = CLIMB_GROUP
		end
	end
end

local function restoreBody(c)
	if not c.Groups then return end
	for part, g in c.Groups do
		if part.Parent then part.CollisionGroup = g end
	end
	c.Groups = nil
end

local function endClimb(bot, ok: boolean, reason: string?)
	local c = bot.Climb
	if not c then return end
	bot.Climb = nil
	if c.Conn then c.Conn:Disconnect() c.Conn = nil end
	if c.LV and c.LV.Parent then c.LV:Destroy() end
	if c.Att and c.Att.Parent then c.Att:Destroy() end
	restoreBody(c)
	BotAnim.SetClimb(bot, false)
	bot.ClimbResult = ok and "ok" or "abort"
	if ok then BotParkour.Stats.Ok += 1 else BotParkour.Stats.Aborted += 1 end
	if not ok and Workspace:GetAttribute("DevBotDebug") == true then
		warn(("[BotParkour] subida abortada (%s) altura=%.0f pos=%s"):format(tostring(reason), c.Cand.Height, tostring(bot.Root.Position)))
	end
	bot.ClimbReason = reason
	bot.ClimbEnded = Clock.Now()
end

-- A subida é a mesma sequência que o jogador faz (LXSTRZG_Movement): pulo -> chute na parede no topo do pulo (WallKick) ->
-- pulo duplo no topo do chute (DoubleJump) -> assim que a borda fica ao alcance das mãos, escalada de borda (Mantle). Alturas,
-- alcance da borda e duração do mantle vêm do MovementConfig; as animações são os mesmos clipes publicados. A física é a do
-- Humanoid (gravidade real): o passo de cada quadro só mantém o bot rente à parede e dá os impulsos verticais.
local function launchSpeed(h: number): number
	return math.sqrt(2 * Workspace.Gravity * h)
end

local function endPhysics(c)
	if c.Conn then c.Conn:Disconnect() c.Conn = nil end
	if c.LV and c.LV.Parent then c.LV:Destroy() end
	if c.Att and c.Att.Parent then c.Att:Destroy() end
	c.LV, c.Att = nil, nil
end

local function startMantle(bot, c, now: number)
	local cand = c.Cand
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
	lv.VectorVelocity = Vector3.zero
	lv.Parent = root
	c.Att, c.LV = att, lv
	c.Phase, c.PhaseStart = "Mantle", now
	c.From = root.Position
	c.Peak = cand.LedgeY + 3.15
	c.Target = Vector3.new(cand.Face.X, c.Peak, cand.Face.Z) + cand.WallDir * MANTLE_IN
	BotAnim.PlayParkour(bot, "Mantle", Mantle.time)
end

-- Um quadro da subida (Heartbeat): impulsos, parede e mantle.
local function physicsStep(bot)
	local c = bot.Climb
	if not c then return end
	local cand = c.Cand
	local root = bot.Root
	local now = Clock.Now()
	local pos = root.Position
	local v = root.AssemblyLinearVelocity
	local feetY = pos.Y - 3
	if c.Phase == "Mantle" then
		local t = now - c.PhaseStart
		if t >= Mantle.time then
			endPhysics(c)
			root.AssemblyLinearVelocity = cand.WallDir * 8
			c.Phase = "Done"
			return
		end
		local riseEnd = Mantle.time * MANTLE_RISE
		local waypoint, left
		if t < riseEnd then
			waypoint = Vector3.new(c.From.X, c.Peak, c.From.Z):Lerp(c.Target, 0.2)
			left = riseEnd - t
		else
			waypoint, left = c.Target, Mantle.time - t
		end
		c.LV.VectorVelocity = (waypoint - pos) / math.max(left, 1 / 60)
		return
	end
	-- borda ao alcance das mãos (como Mantle.probe no ar: de mantle.air a mantle.high acima dos pés, sem subir rápido demais)
	local over = cand.LedgeY - feetY
	if c.Phase ~= "Jump" or now - c.PhaseStart > 0.05 then
		if over <= Mantle.high and over >= -0.5 and v.Y <= Mantle.rise then
			startMantle(bot, c, now)
			return
		end
	end
	-- rente à parede: distância da face e deriva lateral corrigidas (o jogador faz isso segurando o direcional contra a parede)
	local off = flat(pos - cand.Face)
	local dist = -off:Dot(cand.WallDir)
	local side = off + cand.WallDir * dist
	local want = math.clamp((dist - HOLD) * 6, -6, 10)
	local h = cand.WallDir * want - side * 4
	if c.Phase == "Kick" and now - c.PhaseStart < 0.15 then
		h += -cand.WallDir * WallKickCfg.push -- o chute empurra um pouco para fora da parede, como no jogador
	end
	local vy = v.Y
	if c.Phase == "Jump" and now - c.PhaseStart > 0.1 and vy <= 2 then
		c.Phase, c.PhaseStart = "Kick", now
		c.Log ..= ("kick@%.1f(d=%.1f) "):format(feetY, dist)
		vy = launchSpeed(WallKickCfg.height)
		BotAnim.PlayParkour(bot, "WallKick")
	elseif c.Phase == "Kick" and now - c.PhaseStart > 0.1 and vy <= 2 then
		c.Phase, c.PhaseStart = "Double", now
		c.Log ..= ("double@%.1f(d=%.1f) "):format(feetY, dist)
		vy = launchSpeed(DoubleJumpCfg.height)
		BotAnim.PlayParkour(bot, "DoubleJump")
	elseif c.Phase == "Double" and now - c.PhaseStart > 0.1 and vy < -4 then
		c.Log ..= ("top@%.1f "):format(feetY)
		c.Phase = "Failed" -- passou do topo do pulo duplo sem alcançar a borda
		return
	end
	root.AssemblyLinearVelocity = Vector3.new(h.X, vy, h.Z)
end

function BotParkour.StartClimb(bot, cand): boolean
	if bot.Climb or not cand then return false end
	local root = bot.Root
	local hum: Humanoid = bot.Humanoid
	BotParkour.Stats.Started += 1
	local now = Clock.Now()
	local c = { Cand = cand, Phase = "Jump", Start = now, PhaseStart = now, Log = ("pés@%.1f borda@%.1f "):format(root.Position.Y - 3, cand.LedgeY) }
	bot.Climb = c
	bot.ClimbResult = nil
	ghostBody(bot, c)
	BotAnim.SetClimb(bot, true)
	hum:ChangeState(Enum.HumanoidStateType.Jumping)
	local v = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(v.X, launchSpeed(bot.Humanoid.JumpHeight > 0 and bot.Humanoid.JumpHeight or JUMP_HEIGHT), v.Z)
	BotAnim.PlayParkour(bot, "Jump")
	c.Conn = RunService.Heartbeat:Connect(function()
		local ok, err = pcall(physicsStep, bot)
		if not ok then warn("[BotParkour] " .. tostring(err)) end
	end)
	return true
end

-- Um passo da subida (a cada Tick do cérebro): só fiscaliza. Devolve true se ainda está subindo.
local function stepClimb(bot, now: number): boolean
	local c = bot.Climb
	local pos = bot.Root.Position
	bot.MoveDir = Vector3.zero
	bot.FaceDir = c.Cand.WallDir
	if not bot.Entity.Alive then endClimb(bot, false, "morreu") return false end
	if c.Phase == "Done" then endClimb(bot, true) return false end
	if c.Phase == "Failed" then endClimb(bot, false, ("não alcançou a borda (%s)"):format(c.Log)) return false end
	if now - c.Start > CLIMB_TIMEOUT then
		endClimb(bot, false, ("tempo (y=%.1f fase=%s)"):format(pos.Y, c.Phase))
		return false
	end
	if c.Phase ~= "Mantle" and flat(pos - c.Cand.Base).Magnitude > 5 then
		endClimb(bot, false, ("longe da parede (%.1f)"):format(flat(pos - c.Cand.Base).Magnitude))
		return false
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
	if goal == "Loot" and lootItem and bot.StairItem == lootItem then return false end -- subindo pela escada do prédio
	if BotStairs.Indoors(bot.Root.Position) then return false end -- num andar: desce pela escada (rota normal)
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
