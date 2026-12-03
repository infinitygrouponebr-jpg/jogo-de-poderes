--[[
Anim: the Rift moves' clips on one character (src/Shared/Clips names, registered through AnimIds).

	local a = Anim.new(character)
	a:play("Rift/DoubleJump", 0.05, 1.2) -> AnimationTrack   -- fade (default 0.1), rate (default 1)
	a:stop("Rift/DoubleJump", 0.15)
	a:length("Rift/DodgeFront") -> seconds   -- the clip's length, from its KeyframeSequence (a track's Length can read 0
	                                    -- until it has loaded)
	a:freshFall()                       -- the kit's fall loop (its Animate's track) from its first frame, if it plays
	a:destroy()

Tracks are loaded once per clip and cached. A clip with a Clips `stop` time ends there: the track stops with a 0.15 s
fade once it has played stop / rate seconds (a later play of the same clip restarts that timer).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LXSTRZG_Movement")
local AnimIds = require(Shared:WaitForChild("AnimIds"))
local Clips = require(Shared:WaitForChild("Clips"))

local STOP_FADE = 0.15

local Anim = {}
Anim.__index = Anim

function Anim.new(character: Model)
	local self = setmetatable({}, Anim)
	self.animator = character:WaitForChild("Humanoid"):WaitForChild("Animator") :: Animator
	self.tracks = {} :: { [string]: AnimationTrack }
	self.plays = {} :: { [string]: number }
	return self
end

function Anim:track(name: string): AnimationTrack
	local track = self.tracks[name]
	if not track then
		local animation = AnimIds.animation(name)
		track = self.animator:LoadAnimation(animation)
		animation:Destroy()
		self.tracks[name] = track
	end
	return track
end

local lengths: { [string]: number } = {}
function Anim:length(name: string): number
	local cached = lengths[name]
	if cached then
		return cached
	end
	local def = Clips[name]
	local kfs = ReplicatedStorage:WaitForChild("LXSTRZG_MovementAnims"):WaitForChild(def.folder):WaitForChild(def.clip)
	local len = 0
	for _, kf in (kfs :: KeyframeSequence):GetKeyframes() do
		len = math.max(len, (kf :: Keyframe).Time)
	end
	lengths[name] = len
	return len
end

function Anim:play(name: string, fade: number?, rate: number?): AnimationTrack
	local track = self:track(name)
	local speed = rate or 1
	track:Play(fade or 0.1, 1, speed)
	local stopAt = Clips[name].stop
	if stopAt then
		local play = (self.plays[name] or 0) + 1
		self.plays[name] = play
		task.delay(stopAt / speed, function()
			if self.plays[name] == play and track.IsPlaying then
				track:Stop(STOP_FADE)
			end
		end)
	end
	return track
end

function Anim:stop(name: string, fade: number?)
	local track = self.tracks[name]
	if track and track.IsPlaying then
		track:Stop(fade or STOP_FADE)
	end
	self.plays[name] = (self.plays[name] or 0) + 1
end

-- (14 Oct evening, Flynn, after the bow's air shot: "the legs still kick back and fourth", and "the fall animation we
-- have now is good") The kit's fall loop swings the legs +-50 deg all through; under a held Rift pose it plays on, so
-- letting the pose go mid-air showed it mid-swing (the leg 57 deg in 0.15 s). From its first frame, the body falls as a
-- fresh fall does
function Anim:freshFall()
	local id = AnimIds.get("Base/fall")
	for _, track in self.animator:GetPlayingAnimationTracks() do
		if track.Animation and track.Animation.AnimationId == id then
			track.TimePosition = 0
		end
	end
end

function Anim:destroy()
	for _, track in self.tracks do
		track:Stop(0)
		track:Destroy()
	end
	table.clear(self.tracks)
end

return Anim
