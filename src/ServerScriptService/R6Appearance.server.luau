--[[
R6Appearance (ServerScriptService): everyone spawns as StarterPlayer.StarterCharacter (an R6 rig: the system is built
for R6), dressed in their own avatar's clothes, accessories and colours.
]]
local Players = game:GetService("Players")

local function dress(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	local ok, description = pcall(Players.GetHumanoidDescriptionFromUserId, Players, math.max(player.UserId, 1))
	if ok and description then
		local applied, err = pcall(humanoid.ApplyDescription, humanoid, description)
		if not applied then
			warn("R6Appearance: " .. tostring(err))
		end
	end
end

local function watch(player: Player)
	player.CharacterAdded:Connect(function(character)
		dress(player, character)
	end)
	if player.Character then
		task.spawn(dress, player, player.Character)
	end
end
Players.PlayerAdded:Connect(watch)
for _, p in Players:GetPlayers() do
	watch(p)
end
