-- Correr: o cliente só PEDE (boolean); o servidor valida, aplica o multiplicador de Balance e mantém o
-- anti-exploit informado (MovementValidator lê e.Sprinting). Sem custo de energia por enquanto.
local RS = game:GetService("ReplicatedStorage")
local Remotes = require(script.Parent.Parent.Core.Remotes)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)
local EntityService = require(script.Parent.EntityService)
local StatusService = require(script.Parent.StatusService)

local SprintService = {}

function SprintService.Set(e, on: boolean)
	if not e or not e.Alive then return end
	if (e.Sprinting == true) == on then return end
	e.Sprinting = on or nil
	StatusService.Refresh(e)
end

Remotes.Sprint.OnServerEvent:Connect(function(player: Player, on: any)
	if type(on) ~= "boolean" then return end
	if not RateLimiter.Check(player, "Sprint") then return end
	SprintService.Set(EntityService.GetFromPlayer(player), on)
end)

return SprintService
