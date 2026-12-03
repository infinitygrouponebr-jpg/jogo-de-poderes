--[[
Sfx: one-shot and looping sounds for the Rift moves (ids in MovementConfig.sounds). They play on this client only.

	Sfx.play(id, volume?, { parent = Instance?, cut = seconds?, speed = number? }) -> Sound  -- cleans itself up;
	                                                                         -- `cut` fades it out (0.2 s) from that
	                                                                         -- point; speed: its PlaybackSpeed (pitch)
	Sfx.loop(id, volume?, parent?) -> Sound                                  -- the caller stops it with Sfx.stop
	Sfx.stop(sound, fade?)                                                   -- fades out (default 0.15 s), then gone
]]
local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Sfx = {}

function Sfx.stop(sound: Sound, fade: number?)
	if not sound.Parent then
		return
	end
	local t = fade or 0.15
	TweenService:Create(sound, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Volume = 0 }):Play()
	Debris:AddItem(sound, t + 0.05)
end

function Sfx.play(id: string, volume: number?, opts: { parent: Instance?, cut: number?, speed: number? }?): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.PlaybackSpeed = opts and opts.speed or 1
	s.Parent = (opts and opts.parent) or SoundService
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	if opts and opts.cut then
		task.delay(opts.cut, Sfx.stop, s, 0.2)
	end
	Debris:AddItem(s, 8)
	return s
end

function Sfx.loop(id: string, volume: number?, parent: Instance?): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.5
	s.Looped = true
	s.Parent = parent or SoundService
	s:Play()
	return s
end

return Sfx
