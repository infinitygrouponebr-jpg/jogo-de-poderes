-- Fiação dos postes (PosteRede). O fio esticado do mapa é uma peça reta ("Fio") presa às cruzetas de dois postes. Quando um deles cai ou
-- alguém corta o fio, a peça sai e entra uma corda de verdade (RopeConstraint) presa ao poste que ficou: a ponta solta cai e balança.
--   Check(poste)          depois de qualquer dano: os fios das cruzetas que saíram do lugar se soltam
--   CutNear(centro, raio) golpe/explosão/Singularidade em cima do fio: rompe no ponto atingido, um pedaço para cada lado
--   RestoreAll()          (chamado pelo DestructionService no reset) apaga as cordas e estica os fios de novo
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Destruction)
local MapConfig = require(RS.Shared.Config.MapInteraction)
local MapInteraction = require(script.Parent.Parent.Powers.MapInteraction)

local WireService = {}

type Wire = { Part: BasePart, Parent: Instance, A: BasePart?, B: BasePart?, P0: Vector3, P1: Vector3, Loose: boolean }
local wires: { Wire } = {}
local byPole: { [Instance]: { Wire } } = {}
local byPart: { [BasePart]: Wire } = {}
local ropes: { Instance } = {}
local ends = 0
local epoch = 0
local folder: Folder? = nil
local ready = false

-- liga cada fio às cruzetas que ele toca (uma vez; ~1100 postes)
local function index()
	if ready then return end
	ready = true
	local cross: { [Vector3]: { BasePart } } = {}
	local function key(p: Vector3): Vector3 return Vector3.new(p.X // 8, 0, p.Z // 8) end
	local found = {}
	for _, root in CollectionService:GetTagged(Config.RootTag) do
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") then
				if d.Name == "Cruzeta" then
					local k = key(d.Position)
					cross[k] = cross[k] or {}
					table.insert(cross[k], d)
				elseif d.Name == "Fio" then
					table.insert(found, d)
				end
			end
		end
	end
	local function near(p: Vector3): BasePart?
		local best, bestD = nil, 4
		local k = key(p)
		for x = -1, 1 do
			for z = -1, 1 do
				for _, c in cross[k + Vector3.new(x, 0, z)] or {} do
					local d = (c.Position - p).Magnitude
					if d < bestD then best, bestD = c, d end
				end
			end
		end
		return best
	end
	for _, f in found do
		local half = f.CFrame.LookVector * f.Size.Z / 2
		local w: Wire = { Part = f, Parent = f.Parent, P0 = f.Position - half, P1 = f.Position + half, Loose = false }
		w.A, w.B = near(w.P0), near(w.P1)
		table.insert(wires, w)
		byPart[f] = w
		for _, c in { w.A, w.B } do
			local pole = c.Parent
			if pole then
				byPole[pole] = byPole[pole] or {}
				table.insert(byPole[pole], w)
			end
		end
	end
end

local function standing(c: BasePart?): boolean
	return c ~= nil and c.Parent ~= nil and c.Anchored and c.Transparency < 1 and not MapInteraction.IsDisplaced(c)
end

-- corda presa em `c` no ponto `top`, com a ponta solta em `tip`
local function hang(c: BasePart, top: Vector3, tip: Vector3, push: Vector3)
	if ends >= Config.MaxLooseWires then return end
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "FiosSoltos"
		folder.Parent = Workspace
	end
	ends += 1
	local weight = Instance.new("Part")
	weight.Name = "PontaFio"
	weight.Shape = Enum.PartType.Ball
	weight.Size = Vector3.one * 0.5
	weight.Transparency = 1
	weight.CanQuery, weight.CanTouch, weight.CastShadow = false, false, false
	weight.CollisionGroup = MapConfig.CollisionGroup
	weight.CustomPhysicalProperties = PhysicalProperties.new(4, 1.4, 0)
	weight.Position = tip
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Name = "FioSolto"
	a0.Parent = c
	a0.WorldPosition = top
	a1.Parent = weight
	local rope = Instance.new("RopeConstraint")
	rope.Attachment0, rope.Attachment1 = a0, a1
	rope.Length = (tip - top).Magnitude + 0.3
	rope.Thickness = 0.14
	rope.Color = BrickColor.new("Black")
	rope.Visible = true
	rope.Parent = weight
	weight.Parent = folder
	pcall(function() weight:SetNetworkOwner(nil) end)
	weight.AssemblyLinearVelocity = push
	table.insert(ropes, a0)
	table.insert(ropes, weight)
	-- depois de parar de balançar, prende a ponta onde ela ficou (sem custo de física)
	local born = epoch
	task.delay(Config.WireSettle, function()
		if epoch == born and weight.Parent and standing(c) then weight.Anchored = true end
	end)
	-- o poste que segurava também se foi: a corda some com ele
	local con
	con = c.AncestryChanged:Connect(function()
		if not c:IsDescendantOf(Workspace) then
			con:Disconnect()
			weight:Destroy()
			a0:Destroy()
		end
	end)
	weight.Destroying:Connect(function() con:Disconnect() end)
end

local function loosen(w: Wire, cut: Vector3?)
	if w.Loose then return end
	w.Loose = true
	w.Part.Parent = nil
	local okA, okB = standing(w.A), standing(w.B)
	if cut then
		if okA then hang(w.A :: BasePart, w.P0, cut, Vector3.zero) end
		if okB then hang(w.B :: BasePart, w.P1, cut, Vector3.zero) end
	elseif okA then
		hang(w.A :: BasePart, w.P0, w.P1, Vector3.zero)
	elseif okB then
		hang(w.B :: BasePart, w.P1, w.P0, Vector3.zero)
	else
		-- os dois postes caindo: o fio vai junto com a cruzeta que ainda estiver no mapa
		local c, top, tip = w.A, w.P0, w.P1
		if not c or not c.Parent then c, top, tip = w.B, w.P1, w.P0 end
		if c and c.Parent then hang(c, top, tip, Vector3.zero) end
	end
end

function WireService.Check(pole: Instance)
	if pole.Name ~= "PosteRede" then return end
	index()
	for _, w in byPole[pole] or {} do
		if not w.Loose and (not standing(w.A) or not standing(w.B)) then loosen(w) end
	end
end

function WireService.CutNear(center: Vector3, radius: number)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = CollectionService:GetTagged(Config.RootTag)
	for _, p in Workspace:GetPartBoundsInRadius(center, radius, op) do
		if p.Name == "Fio" then
			index()
			local w = byPart[p]
			if w then
				local d = w.P1 - w.P0
				local t = math.clamp((center - w.P0):Dot(d) / d:Dot(d), 0.04, 0.96)
				loosen(w, w.P0 + d * t)
			end
		end
	end
end

function WireService.RestoreAll()
	epoch += 1
	for _, r in ropes do r:Destroy() end
	table.clear(ropes)
	ends = 0
	for _, w in wires do
		if w.Loose then
			w.Loose = false
			w.Part.Parent = w.Parent
		end
	end
end

task.delay(1, index) -- no começo do servidor: percorrer a cidade no primeiro poste quebrado daria um engasgo na luta

return WireService
