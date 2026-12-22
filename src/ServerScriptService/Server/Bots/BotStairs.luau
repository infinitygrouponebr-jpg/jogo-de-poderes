--!strict
-- Escadas internas dos prédios para os bots. O PathfindingService acha a escada íngreme demais e não liga um andar ao outro (o
-- personagem sobe normalmente), então cada lance ganha um PathfindingLink do pé ao topo. São ~4 mil lances na cidade: as ligações
-- só nascem no prédio que algum bot quer visitar (ou onde ele está). Ficam dentro da peça da escada: se ela for destruída, somem.
local Workspace = game:GetService("Workspace")

local BotStairs = {}

local linked: { [Instance]: boolean } = {}

local function root(): Instance?
	local city = Workspace:FindFirstChild("Cidade")
	return city and city:FindFirstChild("Predios")
end

-- Prédio com escada em volta do ponto (dentro dele ou no telhado), ou nil.
function BotStairs.BuildingAt(pos: Vector3): Model?
	local predios = root()
	if not predios then return nil end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = { predios }
	for _, p in Workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(6, 12, 6), op) do
		local m = p:FindFirstAncestorOfClass("Model")
		if m and m:GetAttribute("Andares") and m:FindFirstChild("Escada") and m:FindFirstChild("Laje") then return m end
	end
	return nil
end

-- Cria as ligações do prédio em volta do ponto. Devolve true se acabou de criar (a malha de navegação leva um instante para ver).
function BotStairs.Ensure(pos: Vector3): boolean
	local b = BotStairs.BuildingAt(pos)
	if not b or linked[b] then return false end
	linked[b] = true
	b.Destroying:Once(function() linked[b] = nil end)
	for _, s in b:GetChildren() do
		if s.Name == "Escada" and s:IsA("BasePart") then
			-- a escada sobe no +X dela
			local foot, top = Instance.new("Attachment"), Instance.new("Attachment")
			foot.Name, top.Name = "EscadaPe", "EscadaTopo"
			foot.Position = Vector3.new(-s.Size.X / 2 - 2.2, -s.Size.Y / 2 + 0.5, 0)
			top.Position = Vector3.new(s.Size.X / 2 + 2, s.Size.Y / 2 + 0.5, 0)
			foot.Parent, top.Parent = s, s
			local link = Instance.new("PathfindingLink")
			link.Attachment0, link.Attachment1, link.IsBidirectional, link.Label = foot, top, true, "Escada"
			link.Parent = s
		end
	end
	return true
end

-- Há teto em cima (está num andar, não no telhado)?
function BotStairs.Indoors(pos: Vector3): boolean
	local predios = root()
	if not predios then return false end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { predios }
	return Workspace:Raycast(pos, Vector3.new(0, 16, 0), rp) ~= nil
end

return BotStairs
