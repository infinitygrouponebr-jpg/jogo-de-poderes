--[[
Stamina (adaptado ao jogo): o SERVIDOR manda (StaminaService, atributo "Stamina" do personagem). Aqui o cliente só
prevê: checa se tem o bastante, desconta na hora (resposta imediata) e avisa o servidor o TIPO do gasto, que cobra o
custo dele (Balance.Stamina.Costs). Esquiva, dash no ar e pulo duplo gastam; bloquear gasta no servidor.

	local s = Stamina.new(player, config)
	s.value
	s:can("AirDash") -> boolean
	s:spend(n, kind?) -> boolean   -- false, e nada gasto, quando não há o bastante
]]
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local Balance = require(RS:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Balance"))
local cfg = Balance.Stamina
local remote: RemoteEvent? = nil
task.spawn(function()
	remote = RS:WaitForChild("Remotes"):WaitForChild("StaminaUse", 30) :: RemoteEvent?
end)

local HOLD = 0.5 -- depois de gastar, ignora valores MAIORES do servidor por esse tempo (o gasto ainda está a caminho)

local Stamina = {}
Stamina.__index = Stamina

function Stamina.new(player: Player, _config)
	local self = setmetatable({}, Stamina)
	self.player = player
	self.value = cfg.Max
	self.holdUntil = 0
	self.connection = RunService.Heartbeat:Connect(function(dt)
		self:step(dt)
	end)
	return self
end

local function costOf(n: number?, kind: string?): number
	return (kind and cfg.Costs[kind]) or n or 0
end

function Stamina:can(kind: string, n: number?): boolean
	return self.value >= costOf(n, kind)
end

function Stamina:spend(n: number?, kind: string?): boolean
	kind = kind or "Dodge"
	local cost = costOf(n, kind)
	if self.value < cost then
		return false
	end
	self.value -= cost
	self.holdUntil = os.clock() + HOLD
	if remote then remote:FireServer(kind) end
	return true
end

-- avisa o servidor de um movimento que não gasta stamina (ex.: "Rope", o gancho), para ele não confundir o impulso com
-- uma esquiva escondida (StaminaService, vigia de rajadas)
function Stamina:announce(kind: string)
	if remote then remote:FireServer(kind) end
end

function Stamina:step(dt: number)
	local char = self.player.Character
	local server = char and char:GetAttribute("Stamina")
	if type(server) == "number" then
		if server < self.value or os.clock() >= self.holdUntil then
			self.value = server
		end
	elseif self.value < cfg.Max then -- (sem servidor: regenera sozinho)
		self.value = math.min(cfg.Max, self.value + cfg.Regen * dt)
	end
end

function Stamina:destroy()
	if self.connection then
		self.connection:Disconnect()
		self.connection = nil
	end
end

return Stamina
