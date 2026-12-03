-- Movimento forçado (dash, knockback). Jogadores: o cliente dono aplica a velocidade; NPCs: servidor.
local RS = game:GetService("ReplicatedStorage")
local MotionUtil = require(RS.Shared.Utilities.MotionUtil)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local MovementValidator = require(script.Parent.Parent.AntiExploit.MovementValidator)

local MotionService = {}

function MotionService.Move(entity, velocity: Vector3, duration: number)
	if entity.Player then
		MovementValidator.Grant(entity, duration + 1)
		Remotes.ApplyMotion:FireClient(entity.Player, velocity, duration)
	else
		MotionUtil.Apply(entity.Root, velocity, duration)
	end
end

return MotionService
