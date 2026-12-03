-- LXSTRZG_Movement: RegisterCollisionGroup and BasePart.CollisionGroup (CreateCollisionGroup and SetPartCollisionGroup are
-- deprecated); same behaviour: players' bodies don't collide with each other.
local PhysicsService = game:GetService("PhysicsService")
if not PhysicsService:IsCollisionGroupRegistered("p") then
	PhysicsService:RegisterCollisionGroup("p")
end

PhysicsService:CollisionGroupSetCollidable("p","p",false)

function NoCollision(Model)
	for k,v in pairs(Model:GetChildren()) do
		if v:IsA("BasePart") then
			v.CollisionGroup = "p"
		end
	end
end

for i,Child in workspace:GetDescendants() do
	if Child and Child:FindFirstChild("HumanoidRootPart") then
		NoCollision(Child)
	end
end

game.Players.PlayerAdded:Connect(function(plr)
	plr.CharacterAdded:Connect(function()
		wait()
		NoCollision(plr.Character)
	end)
end)

game:GetService("Workspace").ChildAdded:Connect(function(Child)
	if Child and Child:FindFirstChild("HumanoidRootPart") then
		NoCollision(Child)
	end
end)
