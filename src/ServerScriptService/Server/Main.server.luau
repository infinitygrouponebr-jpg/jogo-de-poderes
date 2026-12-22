-- Bootstrap do servidor: ordem explícita de inicialização.
local RS = game:GetService("ReplicatedStorage")

local Remotes = require(script.Parent.Core.Remotes)
require(script.Parent.PlayerData.PlayerData)
require(script.Parent.AntiExploit.MovementValidator)
local EntityService = require(script.Parent.Combat.EntityService)
require(script.Parent.Combat.StatusService)
require(script.Parent.Combat.SprintService)
local MeleeService = require(script.Parent.Combat.MeleeService)
require(script.Parent.Combat.CombatService)
require(script.Parent.Combat.ProjectileService)
local FallDamageService = require(script.Parent.Combat.FallDamageService)
local PowerService = require(script.Parent.Powers.PowerService)
require(script.Parent.Evolution.EvolutionService)
require(script.Parent.Cards.CardService)
require(script.Parent.Loot.LootService)
require(script.Parent.Zone.ZoneService)
require(script.Parent.Destruction.DestructionService)
local TestDistrict = require(script.Parent.Dev.TestDistrict) -- (antes do MatchService)
local MatchService = require(script.Parent.Match.MatchService)
require(script.Parent.Match.EliminationService)
require(script.Parent.Dev.DevTools)
require(script.Parent.Dev.TrainingDummies)
require(script.Parent.Core.BlockyAvatar)
require(script.Parent.Bots.BotService)

PowerService.CombatGate = MatchService.IsCombatAllowed
MeleeService.CombatGate = MatchService.IsCombatAllowed
require(script.Parent.Combat.ElectricFistService).CombatGate = MatchService.IsCombatAllowed
FallDamageService.Gate = function(e) return MatchService.IsCombatAllowed(e, e) end

if TestDistrict.Active then TestDistrict.Start() end

print("[Server] Power Battle Royale inicializado")
