-- Interação dos poderes com o mapa: escolhe quais peças da cidade um poder pode soltar, solta, e deixa o entulho no chão.
-- Config em Shared/Config/MapInteraction. Quem usa: Behaviors/Singularity (puxa e arremessa pedaços de casas).
--   Gather(center, radius, max, maxSize, fractureBig) -> peças permitidas, as mais próximas do centro primeiro; com fractureBig, blocos de
--                                           prédio e paredes grandes são quebrados em blocos (ver Config.Fracture*)
--   Release(part, seconds)               -> solta a peça (física ligada, sem colidir com personagens); depois de `seconds` ela assenta
--   RestoreAll()                         -> devolve TUDO ao lugar original na hora (começo/fim de partida)
-- Ciclo de uma peça: Active (solta, o poder a controla) -> Settling (física livre, cai) -> Frozen (parou: ancorada onde está, entulho).
-- Peças NÃO voltam sozinhas ao lugar: a casa fica desmontada até RestoreAll. Entulho pode ser puxado de novo por outra Singularidade.
-- Regras: nunca solta chão/rua/água/relevo/limite; no máximo Config.MaxActive peças com física ao mesmo tempo e Config.MaxRubble fora do
-- lugar; peça que cai no vazio volta na hora; a posição original é guardada uma vez.
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local PhysicsService = game:GetService("PhysicsService")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.MapInteraction)

local MapInteraction = {}

type Record = {
	Cf: CFrame, Collide: boolean, Group: string,
	State: string, ReleaseAt: number, CalmT: number, SettleAt: number, NextTry: number, Tries: number,
}
local displaced: { [BasePart]: Record } = {} -- todas as peças fora do lugar (soltas + entulho)
local live: { [BasePart]: Record } = {}      -- só as com física ligada (Active / Settling)
local activeCount = 0
local rubbleCount = 0
-- peças grandes quebradas em blocos: a original fica invisível e guarda o que mudou; os blocos são clones (apagados no RestoreAll)
local fractured: { [BasePart]: { Transp: number, Collide: boolean, Chunks: { BasePart } } } = {}
local chunkTotal = 0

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

function MapInteraction.RubbleCount(): number
	return rubbleCount
end

-- grupo de colisão dos corpos (raios "onde um corpo pisaria" usam este grupo e ignoram o entulho que atravessa personagens)
function MapInteraction.CharacterGroup(): string
	return Config.CharacterGroup
end

function MapInteraction.IsDisplaced(p: BasePart): boolean
	return displaced[p] ~= nil
end

function MapInteraction.IsFrozen(p: BasePart): boolean
	local rec = displaced[p]
	return rec ~= nil and rec.State == "Frozen"
end

-- o lugar da peça permite soltar? (nome, tag, raiz e ancestrais; sem olhar o tamanho)
local function placeAllowed(p: BasePart): boolean
	if Config.ExcludedNames[p.Name] or p:IsA("SpawnLocation") or p.Transparency >= 1 then return false end
	if CollectionService:HasTag(p, "NoSingularity") or CollectionService:HasTag(p, "NoDisplace") then return false end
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

-- o LUGAR da peça permite soltar? (sem olhar o tamanho; para quem solta modelos inteiros, como o PropService)
function MapInteraction.PlaceAllowed(p: BasePart): boolean
	return p:IsDescendantOf(Workspace) and placeAllowed(p)
end

-- refaz o tempo de efeito de uma peça já solta (Release só aumenta): `seconds` a partir de agora ela começa a assentar
function MapInteraction.Retime(p: BasePart, seconds: number)
	local rec = displaced[p]
	if not rec or rec.State == "Frozen" then return end
	rec.State = "Active"
	rec.CalmT = 0
	rec.ReleaseAt = os.clock() + seconds
end

-- quem precisa limpar algo antes de tudo voltar ao lugar (RestoreAll) registra aqui
local restoreHooks: { () -> () } = {}
function MapInteraction.OnRestore(fn: () -> ())
	table.insert(restoreHooks, fn)
end

-- a peça pode ser solta por um poder?
function MapInteraction.IsDisplaceable(p: Instance, maxSize: number?): boolean
	if not p:IsA("BasePart") or p:IsA("Terrain") or not p:IsDescendantOf(Workspace) then return false end
	if displaced[p] then return true end -- já solta (ou entulho): pode ser puxada de novo
	local s = p.Size
	local big = math.max(s.X, s.Y, s.Z)
	if big > (maxSize or 16) or big < Config.MinSize then return false end
	return placeAllowed(p)
end

-- peça grande demais para voar inteira, mas que pode ser quebrada em blocos (blocos de prédio, paredes, lajes)
function MapInteraction.IsFracturable(p: Instance, maxSize: number?): boolean
	if not p:IsA("Part") or not p:IsDescendantOf(Workspace) or displaced[p] or fractured[p] then return false end
	if p.Shape ~= Enum.PartType.Block then return false end
	local s = p.Size
	local big = math.max(s.X, s.Y, s.Z)
	if big <= (maxSize or 16) or big > Config.FractureMaxDim then return false end
	return placeAllowed(p)
end

function MapInteraction.ChunkCount(): number
	return chunkTotal
end

-- quebra a peça em uma grade de blocos (clones ancorados no mesmo lugar) e esconde a original até RestoreAll
local function fracture(p: Part): { BasePart }
	local s = p.Size
	local function cells(dim: number): number
		return math.clamp(math.ceil(dim / Config.FractureTarget), 1, Config.FractureMaxPerAxis)
	end
	local nx, ny, nz = cells(s.X), cells(s.Y), cells(s.Z)
	local cx, cy, cz = s.X / nx, s.Y / ny, s.Z / nz
	local chunks = {}
	for i = 1, nx do
		for j = 1, ny do
			for k = 1, nz do
				local c = p:Clone()
				c:ClearAllChildren() -- decalques/texturas da peça inteira não valem para o pedaço
				c.Size = Vector3.new(cx, cy, cz)
				c.CFrame = p.CFrame * CFrame.new(-s.X / 2 + (i - 0.5) * cx, -s.Y / 2 + (j - 0.5) * cy, -s.Z / 2 + (k - 0.5) * cz)
				c.Anchored = true
				c:SetAttribute("MapChunk", true)
				c.Parent = p.Parent
				table.insert(chunks, c)
			end
		end
	end
	fractured[p] = { Transp = p.Transparency, Collide = p.CanCollide, Chunks = chunks }
	chunkTotal += #chunks
	p.Transparency = 1
	p.CanCollide = false
	return chunks
end

-- distância do ponto até a caixa da peça (0 se estiver dentro)
local function distToBox(p: BasePart, point: Vector3): number
	local lp = p.CFrame:PointToObjectSpace(point)
	local h = p.Size / 2
	local clamped = Vector3.new(math.clamp(lp.X, -h.X, h.X), math.clamp(lp.Y, -h.Y, h.Y), math.clamp(lp.Z, -h.Z, h.Z))
	return (lp - clamped).Magnitude
end

-- peças permitidas num raio, as mais próximas do centro primeiro (limitadas pelos tetos globais).
-- fracture = true: peças grandes perto do centro (blocos de prédio, paredes) são quebradas e seus blocos entram na lista.
function MapInteraction.Gather(center: Vector3, radius: number, maxCount: number, maxSize: number?, fractureBig: boolean?): { BasePart }
	local room = Config.MaxActive - activeCount
	local want = math.min(maxCount, math.max(room, 0))
	if want <= 0 then return {} end
	local newRoom = Config.MaxRubble - activeCount - rubbleCount -- quantas peças NOVAS ainda podem sair do lugar
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {}
	local found = Workspace:GetPartBoundsInRadius(center, radius, params)
	local list, bigOnes = {}, {}
	for _, p in found do
		if MapInteraction.IsDisplaceable(p, maxSize) then
			table.insert(list, { Part = p, D = (p.Position - center).Magnitude + math.random() * 3 })
		elseif fractureBig and MapInteraction.IsFracturable(p, maxSize) then
			local d = distToBox(p, center)
			if d <= radius * 0.75 then table.insert(bigOnes, { Part = p, D = d }) end
		end
	end
	table.sort(list, function(a, b) return a.D < b.D end)

	-- quebra as peças grandes mais próximas e junta os blocos que ficam perto do núcleo
	local chunkList = {}
	if #bigOnes > 0 and chunkTotal < Config.FractureTotal then
		table.sort(bigOnes, function(a, b) return a.D < b.D end)
		for i = 1, math.min(#bigOnes, Config.FracturePerUse) do
			if chunkTotal >= Config.FractureTotal then break end
			for _, c in fracture(bigOnes[i].Part :: Part) do
				local d = (c.Position - center).Magnitude
				if d <= radius + 6 then table.insert(chunkList, { Part = c, D = d + math.random() * 3 }) end
			end
		end
		table.sort(chunkList, function(a, b) return a.D < b.D end)
	end

	local out = {}
	local function take(it): boolean
		if #out >= want then return false end
		if displaced[it.Part] then
			table.insert(out, it.Part)
		elseif newRoom > 0 then
			newRoom -= 1
			table.insert(out, it.Part)
		end
		return true
	end
	-- primeiro uma cota de blocos grandes (para o prédio realmente abrir), depois as peças pequenas mais próximas, depois o que sobrar
	local quota = math.floor(want * Config.ChunkShare)
	local ci = 1
	while ci <= #chunkList and ci <= quota do take(chunkList[ci]) ci += 1 end
	for _, it in list do
		if not take(it) then break end
	end
	while ci <= #chunkList and #out < want do take(chunkList[ci]) ci += 1 end
	-- árvore do pack: tronco e copa saem juntos (só o tronco puxado deixaria a copa parada no ar)
	local has = {}
	for _, p in out do has[p] = true end
	for i = 1, #out do
		local m = out[i].Parent
		if m and (out[i].Name == "Tronco" or out[i].Name == "Folhas") and m:FindFirstChild("Tronco") then
			for _, q in m:GetChildren() do
				if q:IsA("BasePart") and not has[q] then
					has[q] = true
					table.insert(out, q)
				end
			end
		end
	end
	return out
end

local function forget(p: BasePart, rec: Record)
	displaced[p] = nil
	live[p] = nil
	if rec.State == "Frozen" then rubbleCount = math.max(0, rubbleCount - 1) else activeCount = math.max(0, activeCount - 1) end
end

-- a peça saiu do controle daqui (outro serviço a apagou ou guardou)
function MapInteraction.Forget(p: BasePart)
	local rec = displaced[p]
	if rec then forget(p, rec) end
end

-- devolve a peça ao lugar original (instantâneo)
local function restore(p: BasePart, rec: Record)
	forget(p, rec)
	if not p.Parent then return end
	p.AssemblyLinearVelocity = Vector3.zero
	p.AssemblyAngularVelocity = Vector3.zero
	p.Anchored = true
	p.CFrame = rec.Cf
	p.CanCollide = rec.Collide
	p.CollisionGroup = rec.Group
end

-- congela a peça onde ela está (entulho). Se um personagem estiver dentro dela, espera um pouco para não prendê-lo.
local function tryFreeze(p: BasePart, rec: Record, now: number)
	local ghost = false
	local overlapping = false
	for _, q in Workspace:GetPartBoundsInBox(p.CFrame, p.Size + Vector3.new(1, 1, 1)) do
		if q ~= p and q.Parent and q.Parent:FindFirstChildOfClass("Humanoid") then overlapping = true break end
	end
	if overlapping then
		rec.Tries += 1
		if rec.Tries < Config.FreezeMaxRetries then
			rec.NextTry = now + Config.FreezeRetry
			return
		end
		ghost = true -- não saiu de dentro do jogador: fica atravessável
	end
	p.AssemblyLinearVelocity = Vector3.zero
	p.AssemblyAngularVelocity = Vector3.zero
	p.Anchored = true
	p.CanCollide = rec.Collide
	p.CollisionGroup = ghost and Config.CollisionGroup or rec.Group
	rec.State = "Frozen"
	live[p] = nil
	activeCount = math.max(0, activeCount - 1)
	rubbleCount += 1
end

-- solta a peça; `seconds` depois ela começa a assentar (cai e congela). Soltar entulho de novo o religa.
function MapInteraction.Release(p: BasePart, seconds: number): boolean
	local rec = displaced[p]
	if rec and rec.State == "Frozen" then
		if activeCount >= Config.MaxActive then return false end
		rubbleCount = math.max(0, rubbleCount - 1)
		activeCount += 1
	elseif not rec then
		if activeCount >= Config.MaxActive or activeCount + rubbleCount >= Config.MaxRubble then return false end
		rec = {
			Cf = p.CFrame, Collide = p.CanCollide, Group = p.CollisionGroup,
			State = "Active", ReleaseAt = 0, CalmT = 0, SettleAt = 0, NextTry = 0, Tries = 0,
		}
		displaced[p] = rec
		activeCount += 1
	end
	rec.State = "Active"
	rec.CalmT = 0
	rec.Tries = 0
	rec.ReleaseAt = math.max(rec.ReleaseAt, os.clock() + seconds)
	live[p] = rec
	p.CollisionGroup = Config.CollisionGroup
	-- solta sempre sólida (o grupo Debris não colide com personagens): peça de enfeite sem colisão (caule de flor, etc.) atravessaria o
	-- chão e "voltaria ao lugar" na hora; ao congelar volta ao CanCollide original (rec.Collide)
	-- (copa de árvore já soldada ao tronco: sem colisão, senão engancha e a árvore para no ar; ver PropService.topple)
	p.CanCollide = not (p.Name == "Folhas" and p.Parent ~= nil and p.Parent:GetAttribute("PropState") ~= nil)
	p.Anchored = false
	pcall(function() p:SetNetworkOwner(nil) end)
	return true
end

-- devolve todas as peças na hora (começo/fim de partida, limpeza)
function MapInteraction.RestoreAll()
	for _, fn in restoreHooks do pcall(fn) end
	-- peças quebradas: apaga os blocos e mostra a original de novo
	for orig, f in table.clone(fractured) do
		for _, c in f.Chunks do
			local rec = displaced[c]
			if rec then forget(c, rec) end
			c:Destroy()
		end
		if orig.Parent then
			orig.Transparency = f.Transp
			orig.CanCollide = f.Collide
		end
	end
	table.clear(fractured)
	chunkTotal = 0
	for p, rec in table.clone(displaced) do restore(p, rec) end
end

-- um único Heartbeat cuida do tempo, do assentar e do vazio de cada peça com física
RunService.Heartbeat:Connect(function(dt)
	if next(live) == nil then return end
	local now = os.clock()
	for p, rec in live do
		if not p.Parent then
			forget(p, rec)
		elseif p.Position.Y < Config.FallY then
			restore(p, rec) -- caiu no vazio: volta antes de o motor apagar a peça
		elseif rec.State == "Active" then
			if now >= rec.ReleaseAt then
				rec.State = "Settling"
				rec.SettleAt = now
				rec.CalmT = 0
			end
		elseif now >= rec.NextTry then -- Settling
			local calm = p.AssemblyLinearVelocity.Magnitude < Config.SettleSpeed and p.AssemblyAngularVelocity.Magnitude < Config.SettleSpeed
			rec.CalmT = calm and rec.CalmT + dt or 0
			if rec.CalmT >= Config.SettleCalm or now - rec.SettleAt > Config.SettleTimeout then
				tryFreeze(p, rec, now)
			end
		end
	end
end)

return MapInteraction
