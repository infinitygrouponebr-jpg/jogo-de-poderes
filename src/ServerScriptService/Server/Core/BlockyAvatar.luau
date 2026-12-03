-- Avatar R6 no padrão do rig clássico (ServerStorage.ClassicR6Template = asset 9983142905):
-- sem malhas de pacote (CharacterMesh), cabeça clássica (2x1x1 + SpecialMesh "Head" 1.25) e os pontos de encaixe
-- da cabeça/corpo iguais aos do rig, com as soldas dos acessórios refeitas, para cabelo e chapéu ficarem no lugar.
-- Roupas, cores e acessórios do jogador continuam. Vale para jogadores e bonecos (tag CombatDummy).
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local BlockyAvatar = {}
local TEMPLATE = ServerStorage:WaitForChild("ClassicR6Template", 10)
local HEAD_SIZE = Vector3.new(2, 1, 1)
local HEAD_SCALE = Vector3.new(1.25, 1.25, 1.25)

local function templatePart(name: string): BasePart?
	local p = TEMPLATE and TEMPLATE:FindFirstChild(name)
	return if p and p:IsA("BasePart") then p else nil
end

-- copia a posição dos Attachments do rig (mesmos nomes) para a peça do personagem
local function matchAttachments(part: BasePart)
	local ref = templatePart(part.Name)
	if not ref then return end
	for _, a in part:GetChildren() do
		if a:IsA("Attachment") then
			local r = ref:FindFirstChild(a.Name)
			if r and r:IsA("Attachment") and a.CFrame ~= r.CFrame then a.CFrame = r.CFrame end
		end
	end
end

-- refaz a solda de cada acessório no ponto de encaixe atual
local function refitAccessories(model: Model)
	for _, acc in model:GetChildren() do
		if not acc:IsA("Accessory") then continue end
		local handle = acc:FindFirstChild("Handle")
		if not handle or not handle:IsA("BasePart") then continue end
		local hAtt = handle:FindFirstChildOfClass("Attachment")
		if not hAtt then continue end
		local cAtt: Attachment? = nil
		for _, d in model:GetDescendants() do
			if d:IsA("Attachment") and d.Name == hAtt.Name and d.Parent ~= handle and d.Parent and d.Parent.Parent == model then
				cAtt = d
				break
			end
		end
		local weld = handle:FindFirstChild("AccessoryWeld")
		if cAtt and weld and weld:IsA("Weld") then
			weld.Part0, weld.Part1 = handle, cAtt.Parent :: BasePart
			weld.C0, weld.C1 = hAtt.CFrame, cAtt.CFrame
		end
	end
end

function BlockyAvatar.Apply(model: Model)
	for _, d in model:GetChildren() do
		if d:IsA("CharacterMesh") then d:Destroy() end
	end
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		if head.Size ~= HEAD_SIZE then head.Size = HEAD_SIZE end
		local mesh = head:FindFirstChildOfClass("SpecialMesh")
		if not mesh then
			mesh = Instance.new("SpecialMesh")
			mesh.Name = "Mesh"
			mesh.Parent = head
		end
		if mesh.MeshType ~= Enum.MeshType.Head then mesh.MeshType = Enum.MeshType.Head end
		if mesh.MeshId ~= "" then mesh.MeshId = "" end
		if mesh.TextureId ~= "" then mesh.TextureId = "" end
		if mesh.Scale ~= HEAD_SCALE then mesh.Scale = HEAD_SCALE end
		if mesh.Offset ~= Vector3.zero then mesh.Offset = Vector3.zero end
	end
	for _, n in { "Head", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
		local p = model:FindFirstChild(n)
		if p and p:IsA("BasePart") then matchAttachments(p) end
	end
	refitAccessories(model)
end

local function watchHead(model: Model, head: Instance)
	if not head:IsA("BasePart") or head:GetAttribute("_ClassicWatch") then return end
	head:SetAttribute("_ClassicWatch", true)
	local function hook(mesh: Instance)
		if not mesh:IsA("SpecialMesh") then return end
		-- a aparência do Roblox troca a malha da cabeça depois: volta para a clássica
		mesh:GetPropertyChangedSignal("MeshType"):Connect(function()
			if mesh.MeshType ~= Enum.MeshType.Head then task.defer(BlockyAvatar.Apply, model) end
		end)
		mesh:GetPropertyChangedSignal("MeshId"):Connect(function()
			if mesh.MeshId ~= "" then task.defer(BlockyAvatar.Apply, model) end
		end)
	end
	for _, c in head:GetChildren() do hook(c) end
	head.ChildAdded:Connect(function(c)
		if c:IsA("SpecialMesh") then hook(c); task.defer(BlockyAvatar.Apply, model) end
	end)
	head:GetPropertyChangedSignal("Size"):Connect(function()
		if (head :: BasePart).Size ~= HEAD_SIZE then task.defer(BlockyAvatar.Apply, model) end
	end)
end

local function watch(model: Model)
	BlockyAvatar.Apply(model)
	local head = model:FindFirstChild("Head")
	if head then watchHead(model, head) end
	model.ChildAdded:Connect(function(c)
		if c:IsA("CharacterMesh") then task.defer(c.Destroy, c)
		elseif c:IsA("Accessory") then task.delay(0.1, refitAccessories, model)
		elseif c.Name == "Head" then task.defer(function() BlockyAvatar.Apply(model); watchHead(model, c) end) end
	end)
end

local function onPlayer(p: Player)
	p.CharacterAdded:Connect(watch)
	p.CharacterAppearanceLoaded:Connect(function(m) BlockyAvatar.Apply(m); task.delay(0.2, refitAccessories, m) end)
	if p.Character then watch(p.Character) end
end
Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do onPlayer(p) end
CollectionService:GetInstanceAddedSignal("CombatDummy"):Connect(function(m) if m:IsA("Model") then watch(m) end end)
for _, m in CollectionService:GetTagged("CombatDummy") do if m:IsA("Model") then watch(m) end end

return BlockyAvatar
