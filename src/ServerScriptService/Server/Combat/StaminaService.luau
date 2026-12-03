-- Stamina autoritativa. Vive na entidade (e.Stamina) e é replicada no atributo "Stamina" do personagem (HUD e previsão
-- do cliente). Movimentos (esquiva / dash no ar / pulo duplo) são feitos no cliente, que avisa o tipo; o servidor
-- cobra o custo dele (não aceita número do cliente). O bloqueio é todo do servidor (MeleeService).
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Balance = require(RS.Shared.Config.Balance)
local Clock = require(RS.Shared.Utilities.Clock)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)
local EntityService = require(script.Parent.EntityService)
local MovementValidator = require(script.Parent.Parent.AntiExploit.MovementValidator)

local cfg = Balance.Stamina
local StaminaService = {}
-- chamado quando a stamina zera segurando a guarda (MeleeService liga)
StaminaService.OnEmpty = function(_e) end

local function init(e)
	if e.Stamina == nil then
		e.Stamina, e.StaminaSpentAt, e.StaminaWritten = cfg.Max, -math.huge, nil
		e.Model:SetAttribute("StaminaMax", cfg.Max)
	end
end

local function write(e)
	local v = math.floor(e.Stamina + 0.5)
	if e.StaminaWritten ~= v then
		e.StaminaWritten = v
		e.Model:SetAttribute("Stamina", v)
	end
end

function StaminaService.Get(e): number
	init(e)
	return e.Stamina
end

-- gasta se tiver; false sem gastar nada
function StaminaService.Spend(e, n: number): boolean
	init(e)
	if e.Stamina < n then return false end
	e.Stamina -= n
	e.StaminaSpentAt = Clock.Now()
	write(e)
	return true
end

-- tira o que der (até zero); retorna true se ainda sobrou
function StaminaService.Drain(e, n: number): boolean
	init(e)
	e.Stamina = math.max(0, e.Stamina - n)
	e.StaminaSpentAt = Clock.Now()
	write(e)
	return e.Stamina > 0
end

function StaminaService.Refill(e)
	init(e)
	e.Stamina = cfg.Max
	write(e)
end

EntityService.Registered:Connect(function(e)
	init(e)
	write(e)
end)
EntityService.Reset:Connect(function(e) StaminaService.Refill(e) end)

RunService.Heartbeat:Connect(function(dt)
	local now = Clock.Now()
	for _, e in EntityService.All() do
		if e.Alive and e.Stamina ~= nil then
			local blocking = e.Melee and e.Melee.Blocking
			if blocking and e.Player then -- (bonecos de treino seguram a guarda à vontade)
				e.Stamina = math.max(0, e.Stamina - cfg.BlockDrain * dt)
				e.StaminaSpentAt = now
				write(e)
				if e.Stamina <= 0 then StaminaService.OnEmpty(e) end
			elseif not blocking and e.Stamina < cfg.Max and now - e.StaminaSpentAt >= cfg.RegenDelay then
				e.Stamina = math.min(cfg.Max, e.Stamina + cfg.Regen * dt)
				write(e)
			end
		end
	end
end)

-- Cobra o gasto de um movimento avisado pelo cliente e confere se o aviso é plausível: cadência mínima por tipo
-- (Balance.Stamina.MinInterval) e stamina suficiente (o cliente prevê com o valor do servidor, então não pode gastar sem ter).
-- Aviso suspeito é cobrado do mesmo jeito e conta como "flag"; flags demais numa janela viram violação de movimento
-- (MovementValidator.Flag: correção de posição e, fora do Studio, expulsão). Retorna se o aviso foi plausível.
-- Limite conhecido: o servidor não vê o movimento em si (é feito no cliente), então quem NUNCA avisa não é pego por aqui.
function StaminaService.Use(e, kind: string): boolean
	local cost = cfg.Costs[kind]
	if not cost then return false end
	init(e)
	local now = Clock.Now()
	local last = e.MoveUse or {}
	e.MoveUse = last
	local plausible = true
	if now - (last[kind] or -math.huge) < (cfg.MinInterval[kind] or 0) then plausible = false end
	if e.Stamina < cost * 0.5 then plausible = false end
	last[kind] = now
	StaminaService.Drain(e, cost)
	if not plausible then
		local log = e.MoveFlagLog or {}
		e.MoveFlagLog = log
		table.insert(log, now)
		while #log > 0 and now - log[1] > cfg.FlagWindow do table.remove(log, 1) end
		if #log >= cfg.FlagsToViolation then
			table.clear(log)
			MovementValidator.Flag(e, "uso de stamina implausível (" .. kind .. ")")
		end
	end
	return plausible
end

Remotes.StaminaUse.OnServerEvent:Connect(function(player: Player, kind: any)
	if type(kind) ~= "string" then return end
	if not cfg.Costs[kind] or not RateLimiter.Check(player, "StaminaUse") then return end
	local e = EntityService.GetFromPlayer(player)
	if e and e.Alive then StaminaService.Use(e, kind) end
end)

return StaminaService
