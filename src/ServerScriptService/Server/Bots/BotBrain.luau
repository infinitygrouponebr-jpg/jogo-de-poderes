-- Cérebro dos bots: sentidos (o que um jogador saberia) + escolha de objetivo por utilidade, com compromisso (histerese) para
-- não ficar trocando de objetivo toda hora (o erro clássico que mata bots no gás). Objetivos:
--   Zone  fugir/ir para a zona segura   Fight  lutar   Loot  pegar poder   Flee  recuar com pouca vida   Roam  andar pela zona
-- Pensar (Think) roda a ~4 Hz por bot; executar (Tick) a 10 Hz. Tudo que o bot faz passa pelas APIs/validações dos jogadores.
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Bots)
local Balance = require(RS.Shared.Config.Balance)
local LootConfig = require(RS.Shared.Config.Loot)
local CardsConfig = require(RS.Shared.Config.Cards)
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Clock = require(RS.Shared.Utilities.Clock)
local ZoneMath = require(RS.Shared.Utilities.ZoneMath)

local MatchLog = require(script.Parent.Parent.Core.MatchLog)
local EntityService = require(script.Parent.Parent.Combat.EntityService)
local SprintService = require(script.Parent.Parent.Combat.SprintService)
local StatusService = require(script.Parent.Parent.Combat.StatusService)
local EvolutionService = require(script.Parent.Parent.Evolution.EvolutionService)
local LootService = require(script.Parent.Parent.Loot.LootService)
local ConsumableService = require(script.Parent.Parent.Loot.ConsumableService)
local ZoneService = require(script.Parent.Parent.Zone.ZoneService)
local MatchService = require(script.Parent.Parent.Match.MatchService)
local BotNav = require(script.Parent.BotNav)
local BotCombat = require(script.Parent.BotCombat)
local BotParkour = require(script.Parent.BotParkour)
local BotStairs = require(script.Parent.BotStairs)

local BotBrain = {}

local S = Config.Senses

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatDist(a: Vector3, b: Vector3): number
	return flat(a - b).Magnitude
end

-- Pontos de chão do mapa (LootPoints não-telhado): destinos seguros para andar sem calcular rota até um telhado.
local groundPoints: { Vector3 }? = nil
local function getGroundPoints(): { Vector3 }
	if groundPoints then return groundPoints end
	local list = {}
	local folder = Workspace:FindFirstChild("LootPoints")
	if folder then
		for _, p in folder:GetChildren() do
			if p:IsA("BasePart") and not p:GetAttribute("Roof") then table.insert(list, p.Position) end
		end
	end
	groundPoints = list
	return list
end

-- Ponto de chão dentro de um círculo, o mais próximo de `from` (nil se nenhum).
local function groundPointIn(center: Vector3, radius: number, from: Vector3, bot): Vector3?
	local best, bestD
	for _, p in getGroundPoints() do
		if flatDist(p, center) <= radius and not BotNav.WasUnreachable(bot, p) then
			local d = flatDist(p, from)
			if d > 12 and (not bestD or d < bestD) then best, bestD = p, d end
		end
	end
	return best
end

local function randomGroundPoint(center: Vector3, radius: number, near: Vector3, maxFromBot: number, bot): Vector3?
	local pool = {}
	for _, p in getGroundPoints() do
		if flatDist(p, center) <= radius and flatDist(p, near) <= maxFromBot and flatDist(p, near) > 30
			and not BotNav.WasUnreachable(bot, p) then
			table.insert(pool, p)
		end
	end
	if #pool == 0 then return nil end
	return pool[bot.Rng:NextInteger(1, #pool)]
end

-- Sentidos ----------------------------------------------------------------------------------------------------------------

local function eyePos(e): Vector3
	local head = e.Model:FindFirstChild("Head")
	return head and head.Position or (e.Root.Position + Vector3.new(0, 1.5, 0))
end

local function rayParams(bot)
	local p = bot.SightRay
	if not p then
		p = RaycastParams.new()
		p.FilterType = Enum.RaycastFilterType.Exclude
		p.FilterDescendantsInstances = { bot.Model }
		p.IgnoreWater = true
		bot.SightRay = p
	end
	return p
end

local function canSee(bot, other, now: number): boolean
	local from = eyePos(bot.Entity)
	local to = other.Root.Position
	local d = to - from
	local dist = d.Magnitude
	if dist > S.SightRange then return false end
	if dist > S.CloseRange then
		local look = bot.Root.CFrame.LookVector
		local ang = math.deg(math.acos(math.clamp(look:Dot(d.Unit), -1, 1)))
		if ang > S.SightFov * 0.5 then return false end
	end
	local hit = Workspace:Raycast(from, d, rayParams(bot))
	if not hit then return true end
	return hit.Instance:IsDescendantOf(other.Model)
end

local function isEnemy(bot, other): boolean
	return other ~= bot.Entity and other.Alive and not other.Dropping and not EntityService.IsTraining(other)
		and not EntityService.AreAllies(bot.Entity, other)
end

-- Atualiza a memória: quem está à vista agora e quem foi ouvido/sentido.
local function scan(bot, now: number)
	local e = bot.Entity
	local pos = e.Root.Position
	local memory = bot.Memory
	local visible = {}
	for _, o in EntityService.All() do
		if isEnemy(bot, o) then
			local d = (o.Root.Position - pos).Magnitude
			local seen = d <= S.SightRange and canSee(bot, o, now)
			-- ouvir: poderes sendo preparados por perto, golpes ao lado
			local heard = d <= S.HearCastRange and (o.Casting ~= nil) -- (só poder sendo preparado se ouve; golpe de perto só se vê)
			if seen or heard then
				local m = memory[o]
				if not m or now - m.Time > S.MemorySeconds then
					-- inimigo novo: tempo de reação antes de agir
					bot.ReactUntil = math.max(bot.ReactUntil, now + bot.Rng:NextNumber(bot.Tier.ReactMin, bot.Tier.ReactMax))
				end
				memory[o] = { Pos = o.Root.Position, Time = now, Seen = seen }
				if seen then visible[o] = true end
			end
		end
	end
	-- quem me bateu (mesmo fora do campo de visão): o bot "sente" e se vira
	local ld = e.LastDamager
	if ld and ld.Entity and ld.Entity.Alive and now - ld.Time < 2.5 and isEnemy(bot, ld.Entity) then
		local o = ld.Entity
		if not memory[o] or now - memory[o].Time > 1 then
			memory[o] = { Pos = o.Root.Position, Time = now, Seen = false }
		end
	end
	for o, m in memory do
		if not o.Alive or now - m.Time > S.MemorySeconds then memory[o] = nil end
	end
	bot.Visible = visible
end

-- escolhe o inimigo mais relevante (o mais perto entre os lembrados, preferindo os visíveis)
local function pickTarget(bot, now: number)
	local pos = bot.Root.Position
	local best, bestScore
	for o, m in bot.Memory do
		local d = (m.Pos - pos).Magnitude
		local score = d - (bot.Visible[o] and 30 or 0) - (bot.Target == o and 25 or 0)
		if not bestScore or score < bestScore then best, bestScore = o, score end
	end
	return best
end

-- Zona -----------------------------------------------------------------------------------------------------------------------

-- Urgência (0-100) de ir para a zona segura e o ponto para onde ir.
local function zoneInfo(bot, now: number): (number, Vector3?)
	local state = ZoneService.GetState()
	if not state then return 0, nil end
	local pos = bot.Root.Position
	local c, r = ZoneMath.Current(state, now)
	local d = flatDist(pos, c)
	local tc, tr = state.TargetCenter, state.TargetRadius
	if d > r - 6 then
		-- fora (ou na borda): corre para dentro da zona-alvo
		return 100, groundPointIn(tc, tr * 0.8, pos, bot) or groundPointIn(c, r * 0.7, pos, bot) or c
	end
	local safeDist = flatDist(pos, tc) - tr * 0.85
	if safeDist > 0 then
		local walkTime = safeDist / 17
		local avail = (state.Stage == "Hold") and (state.ShrinkStart - now + 22) or (state.ShrinkEnd - now)
		avail = math.max(avail, 1)
		local need = walkTime + 8
		local urgency = need >= avail and 92 or (20 + 55 * (need / avail))
		return urgency, groundPointIn(tc, tr * 0.8, pos, bot) or tc
	end
	return 0, nil
end

-- Loot ------------------------------------------------------------------------------------------------------------------------

local function ownedPowers(e): { [string]: boolean }
	local set = {}
	for i = 1, Balance.Slots do
		local s = e.Slots[i]
		if s then set[s.Id] = true end
	end
	return set
end

local function slotCount(e): number
	local n = 0
	for i = 1, Balance.Slots do
		if e.Slots[i] then n += 1 end
	end
	return n
end

-- Orbe/cristal mais interessante e alcançável.
local function pickLoot(bot, pos: Vector3, now: number)
	local e = bot.Entity
	local owned = ownedPowers(e)
	local full = slotCount(e) >= Balance.Slots
	local best, bestScore
	for _, item in LootService.Items do
		if not item.Taken and not item.Claimed and item.Model.Parent then
			local want = false
			if item.Kind == "Orb" then
				want = not full and not owned[item.Data.PowerId]
			elseif item.Kind == "Crystal" then
				want = EntityService.GetEnergy(e) < e.EnergyMax * 0.7 or slotCount(e) > 0
			elseif item.Kind == "Crate" or item.Kind == "Card" then
				-- caixa (carta, fragmento, energia ou vida) e carta solta no chão: com as cartas cheias não compensa
				want = #e.Cards < CardsConfig.MaxCards
			elseif item.Kind == "Capsule" then
				want = ConsumableService.CanHold(e, item.Data.CapsuleKind)
			end
			if want and not BotNav.WasUnreachable(bot, item.Position) then
				local d = flatDist(item.Position, pos)
				-- caixa: vale depois dos poderes (sem poder nenhum o bot prefere a orbe); com os slots cheios ela passa a ser o loot dele
				local score = d + (item.Kind == "Crystal" and 120 or 0) + (item.Kind == "Crate" and (full and 0 or 60) or 0) + bot.Rng:NextNumber(0, 25)
				-- telhado: dá trabalho (andar até a fachada e escalar), então só compensa um pouco mais
				if item.Position.Y > BotParkour.ROOF_Y then score += 45 end
				if bot.LootItem == item then score -= 40 end
				if not bestScore or score < bestScore then best, bestScore = item, score end
			end
		end
	end
	return best, bestScore
end

-- Objetivos --------------------------------------------------------------------------------------------------------------------

local function setGoal(bot, goal: string, now: number)
	if bot.Goal ~= goal then
		if bot.Goal == "Loot" and bot.Hold then
			LootService.EndHold(bot.Hold.Item, bot.Entity)
			bot.Hold = nil
		end
		bot.Goal = goal
		MatchLog.BotGoal(bot.Entity, goal)
		bot.GoalSince = now
		bot.GoalUntil = now + bot.Rng:NextNumber(2.2, 3.5)
		BotNav.Stop(bot)
		bot.WantsNavTo = nil
		if goal ~= "Fight" then BotCombat.ReleaseGuard(bot) end
	end
end

function BotBrain.Think(bot, now: number)
	local e = bot.Entity
	if not e.Alive then return end
	local pos = e.Root.Position
	local p = bot.Personality

	-- escolhas de evolução pendentes: o bot "pensa" um pouco e escolhe
	local pu = e.PendingUpgrade
	if pu then
		bot.UpgradeAt = bot.UpgradeAt or (now + bot.Rng:NextNumber(1.2, 3.2))
		if now >= bot.UpgradeAt then
			local slot = e.Slots[pu.Slot]
			local def = slot and PowerRegistry.Get(slot.Id)
			local options = def and def.Choices and def.Choices[pu.Level]
			if options and #options > 0 then
				EvolutionService.Choose(e, pu.Slot, options[bot.Rng:NextInteger(1, #options)].Id)
			end
			bot.UpgradeAt = nil
		end
	else
		bot.UpgradeAt = nil
	end

	scan(bot, now)
	local target = pickTarget(bot, now)
	bot.Target = target
	local tmem = target and bot.Memory[target]
	local hpFrac = e.Humanoid.Health / math.max(e.Humanoid.MaxHealth, 1)
	local powers = slotCount(e)
	local combatOn = MatchService.IsCombatAllowed()

	-- notas de cada objetivo
	local scores = {}
	local zoneUrgency, zonePoint = zoneInfo(bot, now)
	scores.Zone = zoneUrgency
	bot.ZonePoint = zonePoint

	if target and tmem and combatOn then
		local dist = (tmem.Pos - pos).Magnitude
		local prox = math.clamp(1.35 - dist / 130, 0.25, 1.3)
		local base = 28 + 55 * bot.Tier.Aggro * p.Fight
		local armed = powers > 0 and 1 or 0.55
		local fresh = (now - tmem.Time) < 2.5 and 1 or 0.5
		local fight = base * armed * (0.45 + 0.55 * hpFrac) * prox * fresh
		local ld = e.LastDamager
		if ld and ld.Entity == target and now - ld.Time < 4 then fight += 30 end
		scores.Fight = fight
		-- recuar: pouca vida e o inimigo perto
		if hpFrac < 0.38 and dist < 60 then scores.Flee = (1 - hpFrac) * 75 * p.Caution * (powers > 0 and 1 or 1.3) end
	end

	local lootItem, lootDist = pickLoot(bot, pos, now)
	if lootItem then
		local d = flatDist(lootItem.Position, pos)
		local need = (Balance.Slots - powers) / Balance.Slots
		local score = (28 + 62 * need) * p.Loot * math.clamp(1.25 - d / 650, 0.25, 1.25)
		if powers == 0 then score += 18 end
		scores.Loot = score
		bot.LootCandidate = lootItem
	else
		bot.LootCandidate = nil
	end
	scores.Roam = 12

	-- compromisso: o objetivo atual ganha bônus até GoalUntil
	local cur = bot.Goal
	local best, bestScore
	for goal, sc in scores do
		local s = sc
		if goal == cur and now < bot.GoalUntil then s = s * 1.35 + 8 end
		if not bestScore or s > bestScore then best, bestScore = goal, s end
	end
	best = best or "Roam"
	-- zona crítica sempre vence; fora disso só troca depois do compromisso
	if best ~= cur and cur and cur ~= "Idle" and zoneUrgency < 90 and now < bot.GoalUntil and (scores[cur] or 0) > 0 then
		best = cur
	end
	setGoal(bot, best, now)
end

-- Executa o objetivo (chamado a cada Tick). Define bot.MoveDir (nil = seguir o BotNav), bot.FaceDir, bot.Sprint.
-- Consumíveis: como um jogador, o bot bebe o de vida quando está ferido e o de energia quando a barra está baixa (pela mesma
-- ConsumableService.Use dos jogadores: mesmas regras e mesmo tempo bebendo).
local function useCapsules(bot, e, now: number)
	if now < (bot.NextCapsuleAt or 0) or e.UsingConsumable or e.Dropping then return end
	bot.NextCapsuleAt = now + 1.0
	local hum = e.Humanoid
	local want
	if hum.Health < hum.MaxHealth * 0.55 and ConsumableService.Count(e, "Health") > 0 then
		want = "Health"
	elseif EntityService.GetEnergy(e) < e.EnergyMax * 0.3 and ConsumableService.Count(e, "Energy") > 0 then
		want = "Energy"
	end
	if not want then return end
	for slot = 1, LootConfig.Consumables.Slots do
		local c = e.Consumables[slot]
		if c and c.Kind == want then
			ConsumableService.Use(e, slot)
			return
		end
	end
end

function BotBrain.Tick(bot, now: number, dt: number)
	local e = bot.Entity
	useCapsules(bot, e, now)
	local goal = bot.Goal
	local pos = e.Root.Position
	bot.WantsNavTo = nil
	bot.MoveDir = nil
	bot.Sprint = false

	-- parkour: escalando um telhado, ou descendo de um telhado onde não há mais o que fazer (controla o movimento sozinho)
	if bot.Climb and not StatusService.CanMove(e) then BotParkour.Abort(bot, "sem controle (atordoado)") end
	if BotParkour.Tick(bot, goal, bot.LootCandidate, goal == "Fight", now) then return end

	if not StatusService.CanMove(e) or e.Casting then
		bot.MoveDir = Vector3.zero
		if goal == "Fight" and bot.Target and e.Casting then
			local tm = bot.Memory[bot.Target]
			if tm then bot.FaceDir = flat(tm.Pos - pos) end
		end
		return
	end

	if goal == "Zone" then
		bot.Sprint = true
		local pt = bot.ZonePoint
		if pt then bot.WantsNavTo = pt end
		if BotNav.Status(bot) == "Failed" and pt then
			BotNav.MarkUnreachable(bot, pt)
		end
		return
	end

	if goal == "Fight" then
		local target = bot.Target
		local m = target and bot.Memory[target]
		if target and m and target.Alive then
			-- usa a posição lembrada se o alvo saiu de vista (procura onde o viu)
			local visible = bot.Visible[target] == true
			BotCombat.Step(bot, target, visible, now, dt)
			if not visible then bot.WantsNavTo = m.Pos end
		else
			bot.WantsNavTo = nil
		end
		return
	end

	if goal == "Flee" then
		local target = bot.Target
		local m = target and bot.Memory[target]
		if m then
			local away = flat(pos - m.Pos)
			away = away.Magnitude > 0.1 and away.Unit or Vector3.new(1, 0, 0)
			local c = ZoneService.Current() or Vector3.zero
			local toCenter = flat(c - pos)
			local dir = away * 0.8 + (toCenter.Magnitude > 1 and toCenter.Unit or Vector3.zero) * 0.4
			bot.MoveDir = dir.Unit
			bot.FaceDir = dir.Unit
			bot.Sprint = true
		end
		return
	end

	if goal == "Loot" then
		local item = bot.LootCandidate
		-- segurando F numa orbe: fica parado até completar (a coleta cancela sozinha se levar dano)
		if bot.Hold then
			local h = bot.Hold
			bot.MoveDir = Vector3.zero
			if not h.Item.Model.Parent or h.Item.Taken then
				bot.Hold = nil
			elseif not LootService.IsChanneling(e) then
				bot.Hold = nil -- cancelado (dano)
			elseif now - h.Start >= LootService.HoldSeconds(h.Item) * 0.97 then
				LootService.CompleteHold(h.Item, e)
				bot.Hold = nil
				BotNav.Stop(bot)
			end
			return
		end
		if not item then return end
		bot.LootItem = item
		local base = item.Base
		local d3 = (e.Root.Position - base.Position).Magnitude
		local lootOn = MatchService.CanLoot(e)
		if d3 <= 9 then
			if not lootOn then
				bot.MoveDir = Vector3.zero -- ainda caindo: espera pousar (como um jogador, fica ao lado do orbe)
				return
			end
			if item.Kind == "Orb" or item.Kind == "Crate" then
				if LootService.BeginHold(item, e) then
					bot.Hold = { Item = item, Start = now }
					bot.MoveDir = Vector3.zero
				else
					BotNav.MarkUnreachable(bot, item.Position)
				end
			else
				LootService.Collect(item, e)
			end
			return
		end
		-- orbe em telhado e o bot está no chão: vai até a fachada e escala (BotParkour)
		if item.Position.Y > BotParkour.ROOF_Y and not BotParkour.OnRoof(bot) then
			local rp = bot.RoofPlan
			if not rp or rp.Item ~= item then
				rp = { Item = item, Cands = BotParkour.Plan(item.Position), Used = {} }
				rp.Cur = BotParkour.Choose(rp.Cands, pos, rp.Used)
				bot.RoofPlan = rp
			end
			if bot.ClimbResult == "abort" then
				-- a subida anterior falhou: troca de fachada
				bot.ClimbResult = nil
				if rp.Cur then rp.Used[rp.Cur] = true end
				rp.Cur = BotParkour.Choose(rp.Cands, pos, rp.Used)
				rp.NearSince = nil
			end
			local cand = rp.Cur
			if not cand and rp.Stairs == nil then rp.Stairs = BotStairs.BuildingAt(item.Position) ~= nil end
			if not cand and rp.Stairs then
				-- sem fachada para escalar: entra no prédio e sobe pela escada
				bot.StairItem = item
				bot.WantsNavTo = item.Position
				bot.Sprint = true
				if BotNav.Status(bot) == "Failed" then rp.Stairs = false end
				return
			end
			if not cand then
				BotNav.MarkUnreachable(bot, item.Position)
				bot.LootCandidate = nil
				bot.RoofPlan = nil
				BotNav.Stop(bot)
				return
			end
			local toBase = flat(cand.Base - pos)
			if toBase.Magnitude < 5 and math.abs(cand.Base.Y - pos.Y) < 5 then
				-- chegou na fachada: encosta na posição de partida e escala
				BotNav.Stop(bot)
				rp.NearSince = rp.NearSince or now
				if toBase.Magnitude < 0.9 then
					BotParkour.StartClimb(bot, cand)
					rp.NearSince = nil
				elseif now - rp.NearSince > 3.5 then
					rp.Used[cand] = true -- não consegue se posicionar: tenta outra fachada
					rp.Cur = BotParkour.Choose(rp.Cands, pos, rp.Used)
					rp.NearSince = nil
				else
					bot.MoveDir = toBase.Unit
					bot.FaceDir = cand.WallDir
				end
				return
			end
			rp.NearSince = nil
			bot.WantsNavTo = cand.Base
			bot.Sprint = true
			if BotNav.Status(bot) == "Failed" then
				rp.Used[cand] = true
				rp.Cur = BotParkour.Choose(rp.Cands, pos, rp.Used)
				BotNav.Stop(bot)
			end
			return
		end
		bot.RoofPlan = nil
		bot.WantsNavTo = item.Position
		bot.Sprint = true
		if BotNav.Status(bot) == "Failed" then
			BotNav.MarkUnreachable(bot, item.Position)
			bot.LootCandidate = nil
			BotNav.Stop(bot)
		end
		return
	end

	-- Roam: anda para um ponto de chão dentro da zona
	do
		local st = BotNav.Status(bot)
		if not bot.RoamPoint or st == "Arrived" or st == "Failed" then
			if st == "Failed" and bot.RoamPoint then BotNav.MarkUnreachable(bot, bot.RoamPoint) end
			local c, r = ZoneService.Current()
			if not c then c, r = LootConfig.Area.Center, LootConfig.Area.Radius end
			bot.RoamPoint = randomGroundPoint(c, r * 0.8, pos, 320, bot)
			BotNav.Stop(bot)
		end
		bot.WantsNavTo = bot.RoamPoint
		bot.Sprint = false
	end
end

return BotBrain
