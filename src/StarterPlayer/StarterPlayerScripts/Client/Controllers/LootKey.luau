-- Tecla de coletar (segurar): o servidor cria os ProximityPrompts do loot com F; aqui o cliente troca a tecla DO PRÓPRIO jogador
-- pela que ele escolheu em Configurações > Controles (a mudança de propriedade no cliente não replica para ninguém).
-- (Sem registro de prompts: uma tabela fraca com Instâncias perde as entradas quando o Lua coleta o objeto; ao trocar a tecla
-- basta varrer a pasta.)
local Workspace = game:GetService("Workspace")

local Keybinds = require(script.Parent.Parent.Keybinds)

local LootKey = {}

local root: Instance? = nil

local function apply(p: ProximityPrompt)
	local want = Keybinds.Get("Loot")
	if p.KeyboardKeyCode ~= want then p.KeyboardKeyCode = want end
end

local function applyAll()
	if not root then return end
	for _, d in root:GetDescendants() do
		if d:IsA("ProximityPrompt") then apply(d) end
	end
end

task.spawn(function()
	local folder = Workspace:WaitForChild("LootItems", 60)
	if not folder then return end
	root = folder
	applyAll()
	folder.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") then apply(d) end
	end)
end)

Keybinds.Changed:Connect(function(id)
	if id ~= nil and id ~= "Loot" then return end
	applyAll()
end)

return LootKey
