-- Dano de queda do movimento LXSTRZG, decidido pelo SERVIDOR: ele acompanha a altura de cada jogador no ar e, ao pousar,
-- calcula a queda (ponto mais alto desde o último chão menos a altura do pouso) e aplica pelo CombatService. O cliente
-- (StarterCharacterScripts.FallSystem) ainda manda a altura, mas ela é ignorada: quem não reportasse escaparia do dano.
-- Isenções: descida de queda livre (Dropping), graça de movimento do servidor (knockback, blink...), pouso de pancada no
-- chão (o cliente avisa "Slam" por StaminaUse; vale 4 s) e água.
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local EntityService = require(script.Parent.EntityService)
local CombatService = require(script.Parent.CombatService)
local Clock = require(RS.Shared.Utilities.Clock)
local MovementConfig = require(RS:WaitForChild("LXSTRZG_Movement"):WaitForChild("MovementConfig"))

local FallDamageService = {}
FallDamageService.Gate = nil :: ((any) -> boolean)? -- Main liga em MatchService.IsCombatAllowed

local MIN_HEIGHT = MovementConfig.fallDamageHeight
local MULT = 1.5
local GROUND_RAY = 4.6 -- do HRP (cerca de 3 studs acima dos pés) um pouco além dos pés
local SLAM_WINDOW = 4  -- s

function FallDamageService.Damage(height: number): number
	if height <= MIN_HEIGHT then return 0 end
	return math.floor((height - MIN_HEIGHT) * MULT)
end

-- Aplica a queda medida (separado para testes). Retorna o dano pedido (0 se isento).
function FallDamageService.Land(e, height: number): number
	if height <= MIN_HEIGHT or not e.Alive or e.Dropping then return 0 end
	local now = Clock.Now()
	if (e.Model:GetAttribute("MoveGrace") or 0) > now then return 0 end
	if now - ((e.MoveUse and e.MoveUse.Slam) or -math.huge) < SLAM_WINDOW then return 0 end
	if FallDamageService.Gate and not FallDamageService.Gate(e) then return 0 end
	local dmg = FallDamageService.Damage(height)
	if dmg > 0 then CombatService.ApplyDamage(e, dmg, { PowerId = "Fall" }) end
	return dmg
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function step(e)
	local root = e.Root
	rayParams.FilterDescendantsInstances = { e.Model }
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -GROUND_RAY, 0), rayParams)
	local track = e.FallTrack
	if not track then
		track = { Air = false, Peak = root.Position.Y }
		e.FallTrack = track
	end
	if not hit then
		local y = root.Position.Y
		if not track.Air then track.Air = true; track.Peak = y else track.Peak = math.max(track.Peak, y) end
		return
	end
	if track.Air then
		track.Air = false
		if hit.Material ~= Enum.Material.Water then
			FallDamageService.Land(e, track.Peak - root.Position.Y)
		end
	end
	track.Peak = root.Position.Y
end

RunService.Heartbeat:Connect(function()
	for _, e in EntityService.All() do
		if e.Player and e.Alive and e.Root.Parent then step(e) end
	end
end)

-- remote antigo: o cliente ainda manda, mas o servidor não confia nele (e não precisa)
RS:WaitForChild("FallDamageEvent").OnServerEvent:Connect(function() end)

return FallDamageService
