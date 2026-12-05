-- Ferramentas de desenvolvimento. Controladas por atributos do Workspace:
--   DevCombatAlways (bool)  permite combate fora da partida
--   DevMinPlayers (number)  jogadores mínimos para iniciar partida
--   DevAutoLoadout (string) "Fireball,ElectricFist,Singularity" equipa ao nascer
--   DevDemoOrbs (bool)      3 orbes de demonstração perto do spawn no lobby (somem quando a partida começa)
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

-- Orbes de demonstração: só no Studio, só no lobby, não ficam salvas no mapa (são criadas ao iniciar o servidor).
local DEMO_POWERS = { { "Fireball", Vector3.new(-9, 0, -13) }, { "ElectricFist", Vector3.new(0, 0, -15) }, { "Singularity", Vector3.new(9, 0, -13) } }
local demo = {}
local function spawnDemoOrbs()
	if not game:GetService("RunService"):IsStudio() or Workspace:GetAttribute("DevDemoOrbs") ~= true then return end
	local LootService = require(script.Parent.Parent.Loot.LootService)
	for i, d in DEMO_POWERS do
		if not (demo[i] and demo[i].Model.Parent) then
			local hit = Workspace:Raycast(d[2] + Vector3.new(0, 60, 0), Vector3.new(0, -150, 0))
			demo[i] = LootService.CreateItem("Orb", hit and hit.Position or d[2], { PowerId = d[1] }, false)
		end
	end
end
task.defer(function()
	task.wait(2)
	spawnDemoOrbs()
	require(script.Parent.Parent.Match.MatchService).StateChanged:Connect(function(state)
		if state == "Waiting" then task.wait(1); spawnDemoOrbs() end
	end)
end)

return DevTools
