--[[
LXSTRZG Movement client (StarterPlayerScripts.LXSTRZG_Movement). One controller per character: State, Motor, Stamina, Landing,
Feel (with the heavy-landing VFX), SpeedLines, the Rift Pack (its charges, vents and pods), the clips the moves play,
the momentum carry and the move set. Input, the aim dot (Reticle), the jets' fuel gauge (ThrustBar), the Hook button
and the touch buttons are per player and survive respawns. Nothing else is on the screen: no controls card, no health
or stamina bars (Flynn, 15 Oct: "just a plane nothing on the ui besides the aiming reticle"). A respawn destroys the
old controller before building the new one, so nothing leaks (spec check S9).
As it starts, the client preloads every clip (ContentProvider:PreloadAsync), so a first dodge animates at once; the
player's ClipsPreloaded attribute (this client only) marks the end.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")

local Shared = ReplicatedStorage:WaitForChild("LXSTRZG_Movement")
local Config = require(Shared:WaitForChild("MovementConfig"))
local State = require(script:WaitForChild("State"))
local Input = require(script:WaitForChild("Input"))
local Motor = require(script:WaitForChild("Motor"))
local Momentum = require(script:WaitForChild("Momentum"))
local Stamina = require(script:WaitForChild("Stamina"))
local Landing = require(script:WaitForChild("Landing"))
local Feel = require(script:WaitForChild("Feel"))
local SpeedLines = require(script:WaitForChild("SpeedLines"))
local RiftPack = require(script:WaitForChild("RiftPack"))
local Anim = require(script:WaitForChild("Anim"))
local MoveSet = require(script:WaitForChild("MoveSet"))
local Mover = require(script:WaitForChild("Mover"))
local Reticle = require(script:WaitForChild("Reticle"))
local HookButton = require(script:WaitForChild("HookButton"))
local TouchControls = require(script:WaitForChild("TouchControls"))

local player = Players.LocalPlayer
local input = Input.new(Config)
do -- jogo: aparelho de toque (mesmo com teclado) corre empurrando o analógico até o fim
	local ok, Settings = pcall(require, player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Settings"))
	if ok and Settings.IsTouch then input:setTouch(true) end
end

task.spawn(function()
	local Clips = require(Shared:WaitForChild("Clips"))
	local AnimIds = require(Shared:WaitForChild("AnimIds"))
	local anims = {}
	for name in Clips do
		-- jogo: só os clipes publicados (os Spare não têm upload)
		local a = AnimIds.published[name] and AnimIds.animation(name)
		if a then
			table.insert(anims, a)
		end
	end
	pcall(ContentProvider.PreloadAsync, ContentProvider, anims)
	player:SetAttribute("ClipsPreloaded", true)
	for _, a in anims do
		a:Destroy()
	end
end)
local reticle = Reticle.new() -- the grapple's aim dot, per player
local hookButton = nil -- jogo: o botão de gancho é desenhado pelo TouchControls (estilo do jogo)
local touchControls = TouchControls.new(input, hookButton) -- the touch buttons round the jump button
local generation, controllers = 0, 0
local current = nil
-- the right mouse button always throws the grapple
input.mouseHooks = function(): boolean return false end -- jogo: botão direito é o golpe pesado
-- jogo: a queda (DropController) trava os golpes e o movimento do kit enquanto o jogador controla o planeio
player:GetAttributeChangedSignal("MovementLock"):Connect(function()
	local on = player:GetAttribute("MovementLock") == true
	input:setLocked(on, "game")
	if current then current.motor:hold(on) end
end)

local function unbind()
	if current then
		current.moveSet:destroy()
		current.momentum:destroy()
		current.mover:destroy()
		current.anim:destroy()
		current.pack:destroy()
		current.speedLines:destroy()
		current.feel:destroy()
		current.landing:destroy()
		current.stamina:destroy()
		current.motor:destroy()
		current.state:destroy()
		current = nil
		controllers -= 1
	end
end

local function bind(character: Model)
	unbind()
	generation += 1
	controllers += 1
	local humanoid = character:WaitForChild("Humanoid")
	local state = State.new(character)
	local motor = Motor.new(character, Config, state, input)
	local stamina = Stamina.new(player, Config)
	local landing = Landing.new(character, motor, Config)
	local feel = Feel.new(character, Config, landing)
	local speedLines = SpeedLines.new(character, Config)
	local pack = RiftPack.new(character, Config, motor)
	local anim = Anim.new(character)
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	-- the move set gets the controller itself as its context: { character, humanoid, root, config, state, input,
	-- motor, pack, mover, anim, feel, stamina, momentum }
	current = {
		speedLines = speedLines,
		character = character,
		humanoid = humanoid,
		root = root,
		mover = Mover.new(root),
		config = Config,
		input = input,
		state = state,
		motor = motor,
		stamina = stamina,
		landing = landing,
		feel = feel,
		pack = pack,
		anim = anim,
	}
	current.momentum = Momentum.new(current) -- the carry over the cap (the moves hand speed to it)
	current.moveSet = MoveSet.new(current)
	reticle:bind(current)
end

-- the Play specs' handle on the live modules, only with workspace's MovementTests attribute set (as the server's test
-- course): a shipped place has neither (tools/studio/ship.luau deletes the module)
if workspace:GetAttribute("MovementTests") == true then
	local DebugHook = require(script:WaitForChild("DebugHook"))
	DebugHook.install(script, function()
		return {
			motor = current and current.motor,
			state = current and current.state,
			humanoid = current and current.humanoid,
			stamina = current and current.stamina,
			landing = current and current.landing,
			feel = current and current.feel,
			pack = current and current.pack,
			moveSet = current and current.moveSet,
			anim = current and current.anim,
			root = current and current.root,
			character = current and current.character,
			input = input,
			touchControls = touchControls,
			generation = generation,
			controllers = controllers,
		}
	end)
end

player.CharacterAdded:Connect(bind)
player.CharacterRemoving:Connect(function(character)
	if current and current.character == character then
		unbind()
	end
end)
if player.Character then
	bind(player.Character)
end
