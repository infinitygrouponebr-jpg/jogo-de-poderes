-- Reproduz sons a partir dos eventos de feedback do servidor. Usa um pequeno conjunto de Sounds reutilizados
-- (sem criar instâncias por efeito), atenuação por distância e limite de sons simultâneos.
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local RS = game:GetService("ReplicatedStorage")

local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Settings = require(script.Parent.Parent.Settings)
local SoundBank = require(script.Parent.SoundBank)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Remotes = RS:WaitForChild("Remotes")

local player = Players.LocalPlayer
local MAX_VOICES = 10
local HEARING_RANGE = 160

local group = Instance.new("SoundGroup")
group.Name = "SFX"
group.Volume = 1
group.Parent = SoundService

-- música de fundo: um único Sound em loop. Defina Settings.MusicTrackId para tocar uma faixa.
local musicGroup = Instance.new("SoundGroup")
musicGroup.Name = "Music"
musicGroup.Parent = SoundService
local music = Instance.new("Sound")
music.Name = "Theme"
music.Looped = true
music.SoundGroup = musicGroup
music.Parent = musicGroup

local function applyVolumes()
	group.Volume = Settings.SoundOn and Settings.SfxVolume or 0
	musicGroup.Volume = Settings.MusicOn and Settings.MusicVolume or 0
	if Settings.MusicTrackId ~= "" and music.SoundId ~= Settings.MusicTrackId then music.SoundId = Settings.MusicTrackId end
	if music.SoundId ~= "" and Settings.MusicOn and not music.Playing then music:Play()
	elseif (not Settings.MusicOn) and music.Playing then music:Pause() end
end
Settings.Changed:Connect(applyVolumes)
applyVolumes()

local voices = {}
for i = 1, MAX_VOICES do
	local snd = Instance.new("Sound")
	snd.Name = "Voice" .. i
	snd.SoundGroup = group
	snd.Parent = group
	voices[i] = snd
end

local AudioManager = { Played = 0, Dropped = 0 }
local rng = Random.new()

local function acquire(): Sound?
	for _, v in voices do
		if not v.Playing then return v end
	end
	return nil
end

function AudioManager.Play(key: string, position: Vector3?): boolean
	if not Settings.SoundOn then return false end
	local def = SoundBank[key]
	if not def then return false end
	local volume = def.Volume
	if position then
		local cam = workspace.CurrentCamera
		if cam then
			local att = 1 - (cam.CFrame.Position - position).Magnitude / HEARING_RANGE
			if att <= 0.03 then return false end
			volume *= att
		end
	end
	local snd = acquire()
	if not snd then
		AudioManager.Dropped += 1
		return false
	end
	snd.SoundId = def.Id
	snd.Volume = volume
	snd.PlaybackSpeed = def.Pitch * (1 + (rng:NextNumber() - 0.5) * 0.1)
	snd.TimePosition = 0
	snd:Play()
	AudioManager.Played += 1
	if def.Cut then
		local id = def.Id
		task.delay(def.Cut, function()
			if snd.Playing and snd.SoundId == id then snd:Stop() end
		end)
	end
	return true
end

local function categoryOf(powerId: string?): string
	local def = powerId and PowerRegistry.Get(powerId)
	return def and def.Category or "Attack"
end

local function modelRoot(model: Instance?): Vector3?
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return root and root.Position or nil
end

local function ownModel(model: Instance?): boolean
	return model ~= nil and model == player.Character
end

-- toca "<Base>_<PowerId>" se existir som próprio do poder; senão o genérico
local function playFor(base: string, powerId: string?, fallback: string?, position: Vector3?)
	if powerId and SoundBank[base .. "_" .. powerId] then
		AudioManager.Play(base .. "_" .. powerId, position)
	elseif fallback then
		AudioManager.Play(fallback, position)
	end
end

local handlers = {
	ProjectileSpawn = function(d) playFor("Cast", d.PowerId, "Cast_" .. categoryOf(d.PowerId), d.Origin) end,
	CastStart = function(d) AudioManager.Play("Charge", modelRoot(d.Model)) end,
	-- dash de PODER (tem PowerId) tem som novo; o dash básico do combate corpo a corpo (BasicDash) segue igual
	Dash = function(d) AudioManager.Play(d.PowerId and "PowerDash" or "Dash", modelRoot(d.Model)) end,
	BasicDash = function(d) AudioManager.Play("Dash", modelRoot(d.Model)) end,
	MeleeSwing = function(d) AudioManager.Play("Swing", modelRoot(d.Model)) end,
	MeleeHit = function(d) if d.Blocked or d.GuardBreak then AudioManager.Play("Reflect", d.Position) end end,
	Blink = function(d) AudioManager.Play("Blink", d.To) end,
	Shield = function(d) AudioManager.Play("Shield", modelRoot(d.Model)) end,
	ShieldBreak = function(d) AudioManager.Play("ShieldBreak", modelRoot(d.Model)) end,
	ReflectStart = function(d) AudioManager.Play("Reflect", modelRoot(d.Model)) end,
	Reflect = function(d) AudioManager.Play("Reflect", d.Position) end,
	-- golpe corpo a corpo (sem PowerId): sons de sempre. Golpe de PODER: som próprio do poder, ou o genérico de poder
	Hit = function(d)
		if not d.PowerId then
			AudioManager.Play(ownModel(d.Model) and "HitTaken" or "Hit", modelRoot(d.Model))
		elseif d.PowerId == "ElectricFist" then
			return -- o Punho Elétrico já toca FistHit / FistChain
		elseif ownModel(d.Model) and not SoundBank["Hit_" .. d.PowerId] then
			AudioManager.Play("PowerHitTaken", modelRoot(d.Model))
		else
			playFor("Hit", d.PowerId, "PowerHit", modelRoot(d.Model))
		end
	end,
	HitConfirm = function() AudioManager.Play("HitConfirm") end,
	Area = function(d) playFor("Explosion", d.PowerId, "Explosion", d.Position) end,
	ElectricFist = function(d) AudioManager.Play("ElectricFist", modelRoot(d.Model)) end,
	FistHit = function(d) AudioManager.Play(d.Strong and "FistHitStrong" or "FistHit", d.Position) end,
	FistChain = function(d) AudioManager.Play("Chain", d.To) end,
	SingularityThrow = function(d) AudioManager.Play("SingularityThrow", d.From) end,
	SingularityOpen = function(d) AudioManager.Play("SingularityOpen", d.Position) end,
	SingularityCollapse = function(d)
		AudioManager.Play("SingularityCollapse", d.Position)
		AudioManager.Play("SingularityDebris", d.Position)
	end,
	Control = function(d) AudioManager.Play("Control", modelRoot(d.Model)) end,
	Chain = function(d) AudioManager.Play("Chain", d.To) end,
	Evolve = function(d) if ownModel(d.Model) then AudioManager.Play("Evolve") end end,
	UpgradeReady = function() AudioManager.Play("UpgradeReady") end,
	LootGained = function() AudioManager.Play("Pickup") end,
	LootOpened = function(d) AudioManager.Play("LootOpened", d.Position) end,
	CardGranted = function() AudioManager.Play("CardGranted") end,
	Elimination = function(d) AudioManager.Play("Elimination", d.Position) end,
	Announce = function() AudioManager.Play("Announce") end,
	MeteorWarn = function(d) AudioManager.Play("MeteorWarn", d.Position) end,
	Notice = function() AudioManager.Play("Denied") end,
}

Remotes:WaitForChild("CombatFeedback").OnClientEvent:Connect(function(kind, data)
	if type(kind) ~= "string" or type(data) ~= "table" then return end
	local h = handlers[kind]
	if h then
		local ok, err = pcall(h, data)
		if not ok then warn("[Audio] " .. kind .. ": " .. tostring(err)) end
	end
end)

StateController.CastDenied:Connect(function() AudioManager.Play("Denied") end)

return AudioManager
