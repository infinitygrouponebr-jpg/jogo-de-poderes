-- Bonecos de treino do mapa (tag CombatDummy + atributo Respawn): recebem golpes e poderes como um jogador,
-- recuperam a vida depois de alguns segundos sem apanhar e renascem no lugar original quando morrem.
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local REGEN_AFTER = 4   -- s sem dano para encher a vida
local RESPAWN = 3       -- s depois de morrer

local templates = Instance.new("Folder")
templates.Name = "DummyTemplates"
templates.Parent = ServerStorage

local function setup(model: Model)
	if not model:IsA("Model") or model:GetAttribute("Respawn") ~= true or model:GetAttribute("_DummySetup") then return end
	model:SetAttribute("_DummySetup", true)
	local hum = model:FindFirstChildOfClass("Humanoid") :: Humanoid?
	if not hum then return end
	-- molde para renascer (guardado uma vez por boneco)
	local id = model:GetAttribute("DummyId") or model:GetFullName()
	model:SetAttribute("DummyId", id)
	if not templates:FindFirstChild(id) then
		model:SetAttribute("_DummySetup", nil)
		local t = model:Clone()
		t.Name = id
		CollectionService:RemoveTag(t, "CombatDummy")
		t.Parent = templates
		model:SetAttribute("_DummySetup", true)
	end
	local parent, home = model.Parent, model:GetPivot()
	local lastHit = 0
	hum.HealthChanged:Connect(function(h)
		if h < hum.MaxHealth then lastHit = os.clock() end
	end)
	task.spawn(function()
		while model.Parent and hum.Health > 0 do
			task.wait(0.5)
			if hum.Health < hum.MaxHealth and os.clock() - lastHit >= REGEN_AFTER then hum.Health = hum.MaxHealth end
			-- caiu do mapa / foi arremessado longe: volta
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and (root.Position - home.Position).Magnitude > 120 then model:PivotTo(home) end
		end
	end)
	hum.Died:Once(function()
		task.wait(RESPAWN)
		local t = templates:FindFirstChild(id)
		if model.Parent then model:Destroy() end
		if t and parent and parent.Parent then
			local fresh = t:Clone()
			fresh.Name = model.Name
			fresh:SetAttribute("_DummySetup", nil)
			fresh:PivotTo(home)
			fresh.Parent = parent
			CollectionService:AddTag(fresh, "CombatDummy")
		end
	end)
end

CollectionService:GetInstanceAddedSignal("CombatDummy"):Connect(function(m) task.defer(setup, m) end)
for _, m in CollectionService:GetTagged("CombatDummy") do task.defer(setup, m) end
return {}
