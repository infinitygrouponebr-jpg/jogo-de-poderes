-- Passeio livre pela cidade (Workspace.Cidade), só no Studio. Com o atributo AbrirNoPlay = true no modelo, o Play:
-- não começa partida, libera o combate, equipa poderes e coloca o jogador no ponto Entrada (atributo do modelo). false = Play normal.
-- Fora do Studio (servidor publicado) este módulo não faz nada. Tem de ser carregado ANTES do MatchService.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TestDistrict = {}
TestDistrict.Active = false

local model = Workspace:FindFirstChild("Cidade")
if not RunService:IsStudio() or not model or model:GetAttribute("AbrirNoPlay") ~= true then return TestDistrict end

TestDistrict.Active = true
-- (atributos só desta sessão de Play: não ficam salvos no lugar)
Workspace:SetAttribute("DevMinPlayers", 999)
Workspace:SetAttribute("DevCombatAlways", true)
if not Workspace:GetAttribute("DevAutoLoadout") then Workspace:SetAttribute("DevAutoLoadout", "Fireball,Singularity,Chain") end

function TestDistrict.Start()
	local EntityService = require(script.Parent.Parent.Combat.EntityService)
	local MovementValidator = require(script.Parent.Parent.AntiExploit.MovementValidator)
	local at = model:GetAttribute("Entrada")
	local function enter(e)
		if not e.Player then return end
		task.spawn(function()
			pcall(function() e.Player:RequestStreamAroundAsync(at.Position, 6) end)
			task.wait(0.3)
			if not e.Alive or not e.Root.Parent then return end
			MovementValidator.Grant(e, 4)
			e.Model:PivotTo(at)
			e.FallTrack = nil
		end)
	end
	EntityService.Registered:Connect(enter)
	for _, e in EntityService.All() do enter(e) end
end

return TestDistrict
