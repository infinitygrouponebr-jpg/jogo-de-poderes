-- Combate dos bots: mira com erro e atraso humanos, usa poderes e golpes pelas MESMAS APIs que os remotes dos jogadores chamam
-- (PowerService.TryCast, MeleeService.Attack/SetBlocking/Dash) e, portanto, pelas mesmas regras (energia, recarga, estamina, hitstun).
-- A dificuldade só muda a execução: tempo de reação, erro de mira, velocidade de giro, chance de bloquear/esquivar.
local RS = game:GetService("ReplicatedStorage")

local Clock = require(RS.Shared.Utilities.Clock)
local Balance = require(RS.Shared.Config.Balance)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local MeleeService = require(script.Parent.Parent.Combat.MeleeService)
local SprintService = require(script.Parent.Parent.Combat.SprintService)
local StaminaService = require(script.Parent.Parent.Combat.StaminaService)
local StatusService = require(script.Parent.Parent.Combat.StatusService)
local PowerService = require(script.Parent.Parent.Powers.PowerService)
local BotAnim = require(script.Parent.BotAnim)
local SwapBehavior = require(script.Parent.Parent.Powers.Behaviors.Swap)

-- Troca (fuga): objeto solto a 20+ studs do bot, mais longe do inimigo do que o bot está, com linha livre. nil se não houver.
local function swapEscapeTarget(bot, target, s): BasePart?
	local e = bot.Entity
	local pos = e.Root.Position
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { e.Model, target.Model }
	op.MaxParts = 250
	local myDist = (pos - target.Root.Position).Magnitude
	local best, bestScore = nil, -math.huge
	for _, p in workspace:GetPartBoundsInRadius(pos, s.Range * 0.95, op) do
		local d = (p.Position - pos).Magnitude
		if d >= 20 and SwapBehavior.IsSwappableObject(p, s) then
			local away = (p.Position - target.Root.Position).Magnitude
			if away > myDist + 10 and away > bestScore then
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Exclude
				rp.FilterDescendantsInstances = { e.Model, p }
				if not workspace:Raycast(pos + Vector3.new(0, 1.5, 0), p.Position - (pos + Vector3.new(0, 1.5, 0)), rp) then
					best, bestScore = p, away
				end
			end
		end
	end
	return best
end

local BotCombat = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Gira um vetor por um erro aleatório de até `deg` graus (distribuição concentrada no centro: soma de dois sorteios).
local function jitter(dir: Vector3, deg: number, rng: Random): Vector3
	if deg <= 0 then return dir end
	local a = (rng:NextNumber(-1, 1) + rng:NextNumber(-1, 1)) * 0.5 * math.rad(deg)
	local b = (rng:NextNumber(-1, 1) + rng:NextNumber(-1, 1)) * 0.5 * math.rad(deg)
	local right = dir:Cross(Vector3.yAxis)
	if right.Magnitude < 0.01 then right = Vector3.xAxis end
	right = right.Unit
	local up = right:Cross(dir).Unit
	return (CFrame.fromAxisAngle(up, a) * CFrame.fromAxisAngle(right, b)).Rotation * dir
end

local function velocityOf(e): Vector3
	return e.Root.AssemblyLinearVelocity
end

-- Ponto para onde mirar: o alvo + a velocidade dele x o tempo de voo, na medida da qualidade de previsão do bot.
-- velocidade do alvo ESTIMADA pelo bot (deslocamento a cada 0,25 s), não a velocidade exata: arranca/para/vira pega o bot de surpresa
local function estimatedVelocity(bot, target, now: number): Vector3
	local s = bot.VelSample
	if not s or s.Target ~= target or now - s.T > 0.8 then
		bot.VelSample = { Target = target, Pos = target.Root.Position, T = now, V = Vector3.zero }
		return Vector3.zero
	end
	if now - s.T >= 0.25 then
		s.V = flat(target.Root.Position - s.Pos) / (now - s.T)
		s.Pos, s.T = target.Root.Position, now
	end
	return s.V
end

local function aimPoint(bot, target, projSpeed: number?): Vector3
	local pos = target.Root.Position
	local v = estimatedVelocity(bot, target, Clock.Now())
	local dist = (pos - bot.Root.Position).Magnitude
	local t = projSpeed and (dist / projSpeed) or 0.15
	return pos + v * t * bot.Tier.Lead
end

local function facing(bot, dir: Vector3): number
	local look = flat(bot.Root.CFrame.LookVector)
	if look.Magnitude < 0.01 or dir.Magnitude < 0.01 then return 0 end
	return math.deg(math.acos(math.clamp(look.Unit:Dot(dir.Unit), -1, 1)))
end

local function electricActive(e): boolean
	local untilT = e.Model:GetAttribute("ElectricFistUntil")
	return type(untilT) == "number" and untilT > Clock.Now()
end

-- Usa um poder se a situação serve. Retorna true se lançou.
local function tryPowers(bot, target, dist: number, visible: boolean, now: number): boolean
	local e = bot.Entity
	if e.Casting or not StatusService.CanCast(e) then return false end
	if now < bot.NextPowerAt then return false end
	bot.NextPowerAt = now + bot.Rng:NextNumber(0.35, 0.7)
	if bot.Rng:NextNumber() > bot.Tier.Power then return false end
	for i = 1, Balance.Slots do
		local slot = e.Slots[i]
		if slot and now >= slot.ReadyAt then
			local def = PowerRegistry.Get(slot.Id)
			local s = slot.Stats
			local arch = def.Archetype
			local use, speed = false, s.ProjectileSpeed
			if arch == "Projectile" or arch == "Chain" then
				use = visible and dist >= 7 and dist <= (s.Range or 60) * 0.95
			elseif arch == "ElectricFist" then
				use = dist <= 22 and not electricActive(e)
			elseif arch == "Singularity" then
				speed = s.ProjectileSpeed or 65
				use = visible and dist >= 12 and dist <= (s.Range or 55) * 0.95
			elseif arch == "Swap" then
				-- Troca: só para FUGIR (pouca vida e inimigo perto): dispara a marca num objeto solto longe e, com ele marcado,
				-- "agacha" (Swap.Activate) para trocar de lugar com ele
				local st = e.SwapState
				local dir
				if st and not st.Pending and st.First.Kind == "Object" then
					if SwapBehavior.Activate(e) then return true end
				elseif not st and e.Humanoid.Health / e.Humanoid.MaxHealth < 0.35 and dist < 18 then
					local obj = swapEscapeTarget(bot, target, s)
					if obj then dir = obj.Position - (e.Root.Position + Vector3.new(0, 1.5, 0)) end
				end
				if dir and dir.Magnitude > 0.5 then
					local ok = PowerService.TryCast(e, i, dir.Unit)
					if ok then return true end
				end
			end
			if use then
				local point = aimPoint(bot, target, speed)
				local dir = point - e.Root.Position
				if dir.Magnitude > 0.5 then
					dir = jitter(dir.Unit, bot.Tier.AimError * (arch == "ElectricFist" and 0.3 or 1), bot.Rng)
					if facing(bot, flat(dir)) < 70 or arch == "ElectricFist" then
						local ok = PowerService.TryCast(e, i, dir)
						if ok then return true end
					end
				end
			end
		end
	end
	return false
end

local function raiseGuard(bot, e, now: number)
	MeleeService.SetBlocking(e, true)
	if e.Melee and e.Melee.Blocking then
		BotAnim.Block(bot, true)
		bot.BlockUntil = Clock.Now() + bot.Rng:NextNumber(0.5, 1.0)
	end
end

-- Guarda, com as MESMAS regras do jogador (sem hitlock não levanta, cooldown de guarda, defesa perfeita só por timing):
--   * reação: vê um golpe novo do inimigo e só reage depois do tempo de reação (mínimo 0,25 s desde o começo do golpe), então não
--     defende o 1º golpe leve (acerta em 0,18 s), mas pode aparar um pesado (que demora mais) e golpes seguintes do combo;
--   * antecipação: com o inimigo perto e virado para ele, às vezes já fica de guarda (como um jogador), sem ler nada.
local function handleBlock(bot, target, dist: number, now: number)
	local e = bot.Entity
	local m = e.Melee
	local blocking = m and m.Blocking
	if blocking then
		if now >= bot.BlockUntil or not StatusService.CanCast(e) then
			MeleeService.SetBlocking(e, false)
			BotAnim.Block(bot, false)
		end
		return
	end
	if now < bot.BlockCooldown or (m and m.AttackUntil and m.AttackUntil > now) or StaminaService.Get(e) <= 25 then return end
	local tm = target.Melee
	local swinging = tm and tm.AttackUntil and tm.AttackUntil > now
	if swinging and dist < 8.5 then
		if bot.SeenSwing ~= tm.LastAt then -- golpe novo à vista: sorteia se vai tentar defender e quando
			bot.SeenSwing = tm.LastAt
			bot.BlockReactAt = tm.LastAt + math.max(0.25, bot.Rng:NextNumber(bot.Tier.ReactMin * 0.7, bot.Tier.ReactMax * 0.7))
			bot.BlockDecide = bot.Rng:NextNumber() < bot.Tier.Block
		end
		if bot.BlockDecide and now >= bot.BlockReactAt then
			bot.BlockDecide = false
			bot.BlockCooldown = now + bot.Rng:NextNumber(1.2, 2.4)
			raiseGuard(bot, e, now)
		end
	elseif not swinging and dist < 7.5 and now >= (bot.NextGuardRoll or 0) then
		-- antecipação: de vez em quando fica de guarda perto do inimigo
		bot.NextGuardRoll = now + bot.Rng:NextNumber(0.6, 1.4)
		local toMe = flat(e.Root.Position - target.Root.Position)
		local facingMe = toMe.Magnitude > 0.1 and toMe.Unit:Dot(flat(target.Root.CFrame.LookVector)) > 0.5
		if facingMe and bot.Rng:NextNumber() < bot.Tier.Block * 0.6 then
			bot.BlockCooldown = now + bot.Rng:NextNumber(1.2, 2.4)
			raiseGuard(bot, e, now)
		end
	end
end

-- Esquiva: vê o inimigo preparando um poder e dá um dash de lado.
local function handleDodge(bot, target, dist: number, now: number)
	if now < bot.DodgeCooldown or dist > 40 then return end
	local casting = target.Casting ~= nil
	if casting then
		bot.DodgeCooldown = now + bot.Rng:NextNumber(1.8, 3.2)
		if bot.Rng:NextNumber() < bot.Tier.Dodge then
			local toTarget = flat(target.Root.Position - bot.Root.Position)
			if toTarget.Magnitude > 0.1 then
				local side = toTarget.Unit:Cross(Vector3.yAxis) * (bot.Rng:NextNumber() < 0.5 and 1 or -1)
				task.delay(bot.Rng:NextNumber(math.max(0.2, bot.Tier.ReactMin * 0.6), math.max(0.3, bot.Tier.ReactMax * 0.8)), function()
					if bot.Entity.Alive then MeleeService.Dash(bot.Entity, side) end
				end)
			end
		end
	end
end

-- Um passo de combate contra `target` (entidade). Define bot.MoveDir/bot.FaceDir/bot.Sprint (o BotService aplica).
-- Retorna true se está lutando de perto (para o cérebro não largar o alvo).
function BotCombat.Step(bot, target, visible: boolean, now: number, dt: number)
	local e = bot.Entity
	local pos, tpos = e.Root.Position, target.Root.Position
	local to = flat(tpos - pos)
	local dist = to.Magnitude
	local dir = dist > 0.05 and to.Unit or Vector3.zero
	bot.FaceDir = dir
	local canMove = StatusService.CanMove(e)

	local reacted = now >= bot.ReactUntil
	if reacted and visible then
		handleBlock(bot, target, dist, now)
		handleDodge(bot, target, dist, now)
		local blocking = e.Melee and e.Melee.Blocking
		if not blocking then
			if tryPowers(bot, target, dist, visible, now) then
				bot.Sprint = false
			elseif dist <= 6.8 and facing(bot, dir) < 38 and math.abs(tpos.Y - pos.Y) < 5 and not e.Casting and now >= (bot.RestUntil or 0) then
				-- golpe: combo leve, pesado de vez em quando (a cadência é do MeleeService)
				local heavy = false
				local idx = e.Melee and e.Melee.Index or 0
				if idx >= 2 and bot.Rng:NextNumber() < 0.28 then heavy = true end
				if MeleeService.Attack(e, heavy) then
					bot.LastSwingAt = now
					-- depois do finalizador ou de um pesado o bot fica aberto: recua e não ataca por um instante (dá abertura de contra-ataque)
					if heavy or (e.Melee and e.Melee.Index >= 5) then bot.RestUntil = now + bot.Rng:NextNumber(0.6, 1.0) end
				end
			end
		end
	end

	-- movimento
	if not canMove or e.Casting then
		bot.MoveDir = Vector3.zero
		bot.Sprint = false
		return
	end
	local blocking = e.Melee and e.Melee.Blocking
	local prefersRange = false
	for i = 1, Balance.Slots do
		local s = e.Slots[i]
		if s and PowerRegistry.Get(s.Id).Archetype == "Projectile" then prefersRange = true end
	end
	if dist > 9 or not visible then
		-- aproximar (rota quando não está à vista ou longe)
		bot.WantsNavTo = tpos
		bot.Sprint = dist > 14
		bot.MoveDir = nil -- o BotService usa o BotNav
		if visible and dist < 40 then
			bot.WantsNavTo = nil
			bot.MoveDir = dir
		end
	else
		bot.WantsNavTo = nil
		bot.Sprint = false
		-- perto: encosta para bater e circula de leve; bot de longo alcance abre distância
		bot.StrafeDir = bot.StrafeDir or 1
		if now >= (bot.StrafeUntil or 0) then
			bot.StrafeUntil = now + bot.Rng:NextNumber(0.8, 1.9)
			bot.StrafeDir = bot.Rng:NextNumber() < 0.5 and 1 or -1
		end
		local side = dir:Cross(Vector3.yAxis) * bot.StrafeDir
		if blocking then
			bot.MoveDir = side * 0.4
		elseif now < (bot.RestUntil or 0) then
			bot.MoveDir = -dir * 0.6 + side * 0.5
		elseif prefersRange and dist < 11 and e.Slots then
			bot.MoveDir = (-dir * 0.7 + side * 0.7)
		elseif dist > 5 then
			bot.MoveDir = dir * 0.9 + side * 0.3
		else
			bot.MoveDir = side * 0.5 + dir * 0.25
		end
		if bot.MoveDir.Magnitude > 1 then bot.MoveDir = bot.MoveDir.Unit end
	end
	if dist > 0.1 then bot.FaceDir = dir end
end

function BotCombat.ReleaseGuard(bot)
	local e = bot.Entity
	if e.Melee and e.Melee.Blocking then
		MeleeService.SetBlocking(e, false)
		BotAnim.Block(bot, false)
	end
end

return BotCombat
