-- Ferramentas de desenvolvimento. Controladas por atributos do Workspace:
--   DevCombatAlways (bool)  permite combate fora da partida
--   DevMinPlayers (number)  jogadores mínimos para iniciar partida
--   DevAutoLoadout (string) "Fireball,ElectricFist,Singularity" equipa ao nascer
-- REMOVA estes atributos antes de publicar.
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local PowerService = require(script.Parent.Parent.Powers.PowerService)

local DevTools = {}

function DevTools.SpawnDummy(position: Vector3, name: string?)
	local model = Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R6)
	model.Name = name or "Dummy"
	model.Parent = Workspace
	model:PivotTo(CFrame.new(position))
	CollectionService:AddTag(model, "CombatDummy")
	local deadline = os.clock() + 3
	while not EntityService.Get(model) and os.clock() < deadline do task.wait() end
	return EntityService.Get(model)
end

local function devLoadout(e)
	if not e.Player or not game:GetService("RunService"):IsStudio() then return end
	local loadout = Workspace:GetAttribute("DevAutoLoadout")
	if type(loadout) ~= "string" or loadout == "" then return end
	-- o perfil do jogador carrega depois do registro e pode zerar os slots: tenta por alguns segundos
	task.spawn(function()
		for _ = 1, 20 do
			if not e.Alive and e.Alive ~= nil then return end
			for id in string.gmatch(loadout, "[^,%s]+") do
				local has = false
				for _, s in e.Slots do if s.Id == id or s.PowerId == id then has = true end end
				if not has then pcall(PowerService.Equip, e, id) end
			end
			task.wait(0.5)
		end
	end)
end
EntityService.Registered:Connect(devLoadout)
for _, p in Players:GetPlayers() do
	local e = p.Character and EntityService.Get(p.Character)
	if e and #e.Slots == 0 then task.spawn(devLoadout, e) end
end

return DevTools
