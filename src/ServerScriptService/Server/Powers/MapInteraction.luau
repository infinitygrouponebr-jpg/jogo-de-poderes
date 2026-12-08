-- Interação dos poderes com o mapa: escolhe quais peças da cidade um poder pode soltar, solta, e devolve tudo ao lugar.
-- Config em Shared/Config/MapInteraction. Quem usa: Behaviors/Singularity (puxa e arremessa pedaços de casas).
--   Gather(center, radius, max, maxSize) -> peças permitidas, as mais próximas do centro primeiro
--   Release(part, seconds)               -> solta a peça (física ligada, sem colidir com personagens) e a devolve depois de `seconds`
--   RestoreAll()                         -> devolve tudo na hora (fim de partida)
-- Regras: nunca solta chão/rua/água/relevo/limite; no máximo Config.MaxActive peças soltas ao mesmo tempo; peça que cai no vazio
-- volta na hora; soltar a mesma peça de novo só estende o tempo (a posição original é guardada uma vez).
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local PhysicsService = game:GetService("PhysicsService")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.MapInteraction)

local MapInteraction = {}

type Record = { Cf: CFrame, Collide: boolean, Group: string, Token: number, ReturnAt: number, Returning: boolean, From: CFrame?, T: number }
local displaced: { [BasePart]: Record } = {}
local activeCount = 0

-- grupos de colisão: peça solta bate no mapa, não bate em personagens nem em outras peças soltas (evita montes e custo)
do
	local ok = pcall(function()
		if not PhysicsService:IsCollisionGroupRegistered(Config.CollisionGroup) then
			PhysicsService:RegisterCollisionGroup(Config.CollisionGroup)
		end
		PhysicsService:CollisionGroupSetCollidable(Config.CollisionGroup, Config.CollisionGroup, false)
		if not PhysicsService:IsCollisionGroupRegistered(Config.CharacterGroup) then
			PhysicsService:RegisterCollisionGroup(Config.CharacterGroup)
		end
		PhysicsService:CollisionGroupSetCollidable(Config.CollisionGroup, Config.CharacterGroup, false)
		PhysicsService:CollisionGroupSetCollidable(Config.CollisionGroup, "Default", true)
	end)
	if not ok then warn("[MapInteraction] não consegui configurar os grupos de colisão") end
end

local allowedRoots = {}
for _, n in Config.AllowedRoots do allowedRoots[n] = true end
local excludedAncestors = {}
for _, n in Config.ExcludedAncestors do excludedAncestors[n] = true end

function MapInteraction.ActiveCount(): number
	return activeCount
end

function MapInteraction.IsDisplaced(p: BasePart): boolean
	return displaced[p] ~= nil
end

-- a peça pode ser solta por um poder?
function MapInteraction.IsDisplaceable(p: Instance, maxSize: number?): boolean
	if not p:IsA("BasePart") or p:IsA("Terrain") or not p:IsDescendantOf(Workspace) then return false end
	if displaced[p] then return true end -- já solta: pode ser puxada de novo
	if Config.ExcludedNames[p.Name] or p:IsA("SpawnLocation") or p.Transparency >= 1 then return false end
	if CollectionService:HasTag(p, "NoSingularity") or CollectionService:HasTag(p, "NoDisplace") then return false end
	local s = p.Size
	local big = math.max(s.X, s.Y, s.Z)
	if big > (maxSize or 16) or big < Config.MinSize then return false end
	-- ancestrais: tem de estar numa raiz permitida e em nenhum grupo excluído
	local inRoot = false
	local cur: Instance? = p.Parent
	while cur and cur ~= Workspace do
		if excludedAncestors[cur.Name] then return false end
		if cur:FindFirstChildOfClass("Humanoid") then return false end -- personagens: MotionService
		if cur.Parent == Workspace and allowedRoots[cur.Name] then inRoot = true end
		cur = cur.Parent
	end
	return inRoot
end

-- peças permitidas num raio, as mais próximas do centro primeiro (limitadas pelo teto global de peças soltas)
function MapInteraction.Gather(center: Vector3, radius: number, maxCount: number, maxSize: number?): { BasePart }
	local room = Config.MaxActive - activeCount
	local want = math.min(maxCount, math.max(room, 0))
	if want <= 0 then return {} end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {}
	local found = Workspace:GetPartBoundsInRadius(center, radius, params)
	local list = {}
	for _, p in found do
		if MapInteraction.IsDisplaceable(p, maxSize) then
			table.insert(list, { Part = p, D = (p.Position - center).Magnitude + math.random() * 3 })
		end
	end
	table.sort(list, function(a, b) return a.D < b.D end)
	local out = {}
	for i = 1, math.min(want, #list) do out[i] = list[i].Part end
	return out
end

local function restore(p: BasePart, rec: Record)
	displaced[p] = nil
	activeCount = math.max(0, activeCount - 1)
	if not p.Parent then return end
	p.AssemblyLinearVelocity = Vector3.zero
	p.AssemblyAngularVelocity = Vector3.zero
	p.Anchored = true
	p.CFrame = rec.Cf
	p.CanCollide = rec.Collide
	p.CollisionGroup = rec.Group
end

-- solta a peça e agenda a volta ao lugar `seconds` depois
function MapInteraction.Release(p: BasePart, seconds: number): boolean
	local rec = displaced[p]
	if not rec then
		if activeCount >= Config.MaxActive then return false end
		rec = { Cf = p.CFrame, Collide = p.CanCollide, Group = p.CollisionGroup, Token = 0, ReturnAt = 0, Returning = false, T = 0 }
		displaced[p] = rec
		activeCount += 1
	end
	rec.Token += 1
	rec.Returning = false
	rec.ReturnAt = os.clock() + seconds
	p.CollisionGroup = Config.CollisionGroup
	p.Anchored = false
	pcall(function() p:SetNetworkOwner(nil) end)
	return true
end

-- devolve todas as peças na hora (fim de partida, limpeza)
function MapInteraction.RestoreAll()
	for p, rec in table.clone(displaced) do restore(p, rec) end
end

-- um único Heartbeat cuida da volta (deslize), do vazio e do tempo de cada peça
RunService.Heartbeat:Connect(function(dt)
	if next(displaced) == nil then return end
	local now = os.clock()
	for p, rec in displaced do
		if not p.Parent then
			displaced[p] = nil
			activeCount = math.max(0, activeCount - 1)
		elseif p.Position.Y < Config.FallY then
			restore(p, rec) -- caiu no vazio: volta antes de o motor apagar a peça
		elseif rec.Returning then
			rec.T = math.min(1, rec.T + dt / Config.ReturnSeconds)
			local e = 1 - (1 - rec.T) ^ 3
			p.CFrame = (rec.From :: CFrame):Lerp(rec.Cf, e)
			if rec.T >= 1 then restore(p, rec) end
		elseif now >= rec.ReturnAt then
			-- começa a voltar: congela onde está e desliza até o lugar de origem (sem colidir enquanto desliza)
			rec.Returning = true
			rec.From = p.CFrame
			rec.T = 0
			p.Anchored = true
			p.CanCollide = false
		end
	end
end)

return MapInteraction
