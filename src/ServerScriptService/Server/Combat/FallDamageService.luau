-- Dano de queda do movimento LXSTRZG: o cliente (StarterCharacterScripts.FallSystem) só manda a ALTURA da queda;
-- o servidor valida, ignora quedas do salto inicial (Dropping/graça) e aplica pelo CombatService.
local RS = game:GetService("ReplicatedStorage")
local EntityService = require(script.Parent.EntityService)
local CombatService = require(script.Parent.CombatService)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)
local Clock = require(RS.Shared.Utilities.Clock)
local MovementConfig = require(RS:WaitForChild("LXSTRZG_Movement"):WaitForChild("MovementConfig"))

local FallDamageService = {}
FallDamageService.Gate = nil :: ((any) -> boolean)? -- Main liga em MatchService.IsCombatAllowed

local MIN_HEIGHT = MovementConfig.fallDamageHeight
local MULT = 1.5

function FallDamageService.Damage(height: number): number
	if height <= MIN_HEIGHT then return 0 end
	return math.floor((height - MIN_HEIGHT) * MULT)
end

RS:WaitForChild("FallDamageEvent").OnServerEvent:Connect(function(player: Player, height: any)
	if type(height) ~= "number" or height ~= height or height <= 0 or height > 500 then return end
	if not RateLimiter.Check(player, "FallDamage") then return end
	local e = EntityService.GetFromPlayer(player)
	if not e or not e.Alive or e.Dropping then return end
	if (e.Model:GetAttribute("MoveGrace") or 0) > Clock.Now() then return end
	if FallDamageService.Gate and not FallDamageService.Gate(e) then return end
	local dmg = FallDamageService.Damage(height)
	if dmg > 0 then
		-- dano ambiental: sem Source (Source é uma entidade; uma string quebrava o ApplyDamage e ninguém tomava dano)
		CombatService.ApplyDamage(e, dmg, { PowerId = "Fall" })
	end
end)

return FallDamageService
