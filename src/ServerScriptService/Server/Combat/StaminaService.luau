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

Remotes.StaminaUse.OnServerEvent:Connect(function(player: Player, kind: any)
	if type(kind) ~= "string" then return end
	local cost = cfg.Costs[kind]
	if not cost or not RateLimiter.Check(player, "StaminaUse") then return end
	local e = EntityService.GetFromPlayer(player)
	if e and e.Alive then StaminaService.Drain(e, cost) end -- o cliente já checou; aqui só cobra (nunca negativo)
end)

return StaminaService
