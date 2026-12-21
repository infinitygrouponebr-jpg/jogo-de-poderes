-- Efeitos de controle com contrajogo embutido:
--  * Root/Stun: um por vez, com retornos decrescentes (DR), teto de duração e imunidade ao terminar.
--  * Slow: reduz velocidade (piso de 40%).
--  * Stagger: apenas interrompe conjuração, com imunidade curta.
local RS = game:GetService("ReplicatedStorage")
local Balance = require(RS.Shared.Config.Balance)
local Melee = require(RS.Shared.Config.Melee)
local Clock = require(RS.Shared.Utilities.Clock)
local EntityService = require(script.Parent.EntityService)
local Feedback = require(script.Parent.Parent.Core.Feedback)

local StatusService = {}

local SLOW_FLOOR = 0.4

function StatusService.IsActive(e, kind: string): boolean
	local s = e.Status[kind]
	return s ~= nil and s.Until > Clock.Now()
end

function StatusService.CanMove(e): boolean
	return not (StatusService.IsActive(e, "Root") or StatusService.IsActive(e, "Stun"))
end

function StatusService.CanCast(e): boolean
	return e.Alive and not StatusService.IsActive(e, "Stun")
end

-- Recalcula WalkSpeed/JumpHeight a partir dos efeitos ativos (idempotente).
function StatusService.Refresh(e)
	if not e.Alive then return end
	local h = e.Humanoid
	local ws = Balance.Movement.WalkSpeed * (1 + e.SpeedBonus)
	-- corpo a corpo (MeleeService): bloquear e atacar deixam mais lento; bloquear cancela a corrida
	local m = e.Melee
	if m and m.Blocking then
		ws *= Melee.Block.MoveFactor
	elseif e.Sprinting then
		ws *= Balance.Movement.SprintMultiplier -- ligado pelo SprintService
	end
	if m and m.AttackUntil > Clock.Now() then ws *= Melee.AttackMoveFactor end
	if e.Carry then ws *= e.Carry.Entry.Desc.MoveFactor end -- carregando um objeto (PropService): mais pesado, mais lento
	local jump = Balance.Movement.JumpHeight
	local slow = e.Status.Slow
	if slow and slow.Until > Clock.Now() then
		ws *= slow.Factor
	end
	if not StatusService.CanMove(e) then
		ws, jump = 0, 0
	end
	h.WalkSpeed = ws
	h.JumpHeight = jump
	-- Movimento LXSTRZG: o Motor no cliente multiplica a própria velocidade por MovementSlow enquanto
	-- MovementSlowUntil (tempo do servidor) for válido. MovementLocked trava os movimentos especiais.
	local base = Balance.Movement.WalkSpeed
	local sprintMul = (e.Sprinting and not (m and m.Blocking)) and Balance.Movement.SprintMultiplier or 1
	local factor = ws / (base * sprintMul)
	local root = e.Root
	if root and root.Parent then
		if math.abs(factor - 1) > 0.001 then
			root:SetAttribute("MovementSlow", factor)
			root:SetAttribute("MovementSlowUntil", math.huge)
		else
			root:SetAttribute("MovementSlow", nil)
			root:SetAttribute("MovementSlowUntil", nil)
		end
		root:SetAttribute("MovementLocked", (not StatusService.CanMove(e)) or nil)
	end
end

function StatusService.Interrupt(e)
	if e.Casting and e.Casting.Interruptible then
		EntityService.Interrupted:Fire(e)
	end
end

-- Retorna a duração efetivamente aplicada (0 = imune/ignorado).
function StatusService.ApplyControl(target, kind: string, duration: number, opts)
	if not target.Alive or duration <= 0 then return 0 end
	local now = Clock.Now()
	local cfg = Balance.Control

	if kind == "Stagger" then
		if now < target.StaggerImmuneUntil then return 0 end
		target.StaggerImmuneUntil = now + 0.5
		StatusService.Interrupt(target)
		Feedback.Broadcast("Control", { Model = target.Model, Kind = kind, Duration = duration })
		return duration
	end

	if kind == "Slow" then
		local d = math.min(duration, cfg.MaxDuration)
		local factor = math.max(SLOW_FLOOR, opts and opts.Factor or 0.6)
		local cur = target.Status.Slow
		target.Status.Slow = { Until = math.max(cur and cur.Until or 0, now + d), Factor = math.min(cur and cur.Factor or 1, factor) }
		StatusService.Refresh(target)
		task.delay(d + 0.05, StatusService.Refresh, target)
		Feedback.Broadcast("Control", { Model = target.Model, Kind = kind, Duration = d })
		return d
	end

	-- Root / Stun
	if now < target.ControlImmuneUntil then return 0 end
	local dr = target.DR
	if now > dr.WindowEnd then dr.Count = 0 end
	dr.Count += 1
	dr.WindowEnd = now + cfg.DRWindow
	local mult = cfg.DiminishingReturns[math.min(dr.Count, #cfg.DiminishingReturns)]
	local d = math.min(duration * mult, cfg.MaxDuration)

	target.Status[kind] = { Until = now + d }
	target.ControlImmuneUntil = now + d + cfg.ImmunityAfter
	StatusService.Refresh(target)
	task.delay(d + 0.05, StatusService.Refresh, target)
	if kind == "Stun" then StatusService.Interrupt(target) end
	Feedback.Broadcast("Control", { Model = target.Model, Kind = kind, Duration = d })
	EntityService.Changed:Fire(target)
	return d
end

-- Remove todos os efeitos (usado ao resetar a partida).
function StatusService.ClearAll(e)
	e.Status = {}
	StatusService.Refresh(e)
end

return StatusService
