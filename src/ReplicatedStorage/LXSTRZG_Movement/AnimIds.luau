--[[
AnimIds: clip name (see Clips) -> an AnimationId that plays. CLIENT ONLY (and the Publish Animations plugin).

	AnimIds.get("Base/run v4") -> "rbxassetid://..." (or a temporary registered id; "" for an unknown clip)
	AnimIds.animation(name) -> Animation?          -- an Animation for the clip (callers own it); nil for an unknown clip
	AnimIds.prepared(name) -> KeyframeSequence?    -- the clip as it plays: Clips' loop and priority written on, an arms
	                                               -- clip's arms-only copy (what the plugin uploads)
	AnimIds.armsCopy(name) -> KeyframeSequence?    -- an arms clip's arms-only copy (what plays), for inspection
	AnimIds.published                              -- PublishedAnims' table (your game's uploads)

A clip your game has uploaded plays that asset, in Studio and live: its id pasted into the clip's Animation in
LXSTRZG_Movement.AnimationIds (named AnimIds.saveName(clip), like the clip's rig in Workspace.LXSTRZG_AnimationGallery
and its Animation Editor save), or listed in PublishedAnims. Otherwise its KeyframeSequence is registered with
KeyframeSequenceProvider, which gives a temporary id that works in Studio only (outside Studio a failed registration
gives "", so a missing upload can't stop the scripts).

	AnimIds.saveName("Base/Long") -> "Land (Long Fall)"   -- the clip's label (Clips): its gallery rig, save and slot
Results are cached per name. An unknown clip name warns once and gives "" (animation: nil).

A clip with arms = true registers its arms-only copy (AnimIds.armsOnly), kept in AnimIds.copies[name].
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")

local Clips = require(script.Parent:WaitForChild("Clips"))
local publishedModule = script.Parent:FindFirstChild("PublishedAnims")

local AnimIds = {}
AnimIds.published = (if publishedModule then require(publishedModule) else {}) :: { [string]: number }
local cache: { [string]: string } = {}
local warned: { [string]: boolean } = {}
AnimIds.copies = {} :: { [string]: KeyframeSequence }

local ARMS = { ["Right Arm"] = true, ["Left Arm"] = true }
local PATH = { HumanoidRootPart = true, Torso = true } -- kept as weight-0 placeholders: the arms hang off them

-- a copy that moves the arms only: the Right Arm and Left Arm poses stay; the HumanoidRootPart and Torso poses stay
-- as weight-0 placeholders (they hold the arms in the pose tree but drive nothing); every other pose (legs, head, a
-- tool's handle under a hand) goes
function AnimIds.armsOnly(kfs: KeyframeSequence): KeyframeSequence
	local copy = kfs:Clone()
	copy.Name = kfs.Name .. " (arms)"
	for _, kf in copy:GetKeyframes() do
		for _, pose in kf:GetDescendants() do
			if pose:IsA("Pose") and pose.Parent then
				local parentPose = pose.Parent:IsA("Pose") and pose.Parent
				if parentPose and ARMS[parentPose.Name] then
					pose:Destroy() -- a handle under a hand
				elseif PATH[pose.Name] then
					pose.Weight = 0
				elseif not ARMS[pose.Name] then
					pose:Destroy()
				end
			end
		end
	end
	return copy
end

-- the clip's KeyframeSequence in ReplicatedStorage.LXSTRZG_MovementAnims
local function sequence(def): KeyframeSequence?
	local root = ReplicatedStorage:WaitForChild("LXSTRZG_MovementAnims", 15)
	local folder = root and root:WaitForChild(def.folder, 15)
	local kfs = folder and folder:WaitForChild(def.clip, 15)
	return if kfs and kfs:IsA("KeyframeSequence") then kfs else nil
end

local function unknown(name: string)
	if not warned[name] then
		warned[name] = true
		warn(("AnimIds: no clip %q (the names are in LXSTRZG_Movement.Clips)"):format(tostring(name)))
	end
end

function AnimIds.prepared(name: string): KeyframeSequence?
	local def = Clips[name]
	if not def then
		unknown(name)
		return nil
	end
	local kfs = sequence(def)
	if not kfs then
		return nil
	end
	local source = kfs
	if def.arms then
		source = AnimIds.copies[name] or AnimIds.armsOnly(kfs)
		AnimIds.copies[name] = source
	end
	if def.loop ~= nil then
		source.Loop = def.loop
	end
	if def.priority then
		source.Priority = def.priority
	end
	return source
end

-- the clip's name in the animation gallery (its Clips label): its rig, its Animation Editor save and its AnimationIds slot
function AnimIds.saveName(name: string): string
	local entry = Clips[name]
	return if entry and entry.label then entry.label else (string.gsub(name, "/", " - "))
end

-- the id pasted into the clip's AnimationIds slot ("rbxassetid://123", or just the number), if any
local function slotId(name: string): string?
	local folder = script.Parent:FindFirstChild("AnimationIds")
	local slot = folder and folder:FindFirstChild(AnimIds.saveName(name))
	local digits = slot and slot:IsA("Animation") and string.match(slot.AnimationId, "%d+")
	return if digits then "rbxassetid://" .. digits else nil
end

function AnimIds.get(name: string): string
	local id = cache[name]
	if id then
		return id
	end
	local def = Clips[name]
	if not def then
		unknown(name)
		return ""
	end
	local published = AnimIds.published[name]
	local slot = slotId(name)
	if slot then
		id = slot
	elseif published then
		id = "rbxassetid://" .. published
	else
		local source = AnimIds.prepared(name)
		assert(source, ("AnimIds: %s -> %s/%s not found"):format(name, def.folder, def.clip))
		local ok, registered = pcall(KeyframeSequenceProvider.RegisterKeyframeSequence, KeyframeSequenceProvider, source)
		id = if ok then registered else ""
	end
	cache[name] = id
	return id
end

-- the arms-only copy of an arms clip, as AnimIds plays it: built from its KeyframeSequence when it isn't cached yet;
-- nil for a full-body clip
function AnimIds.armsCopy(name: string): KeyframeSequence?
	local def = Clips[name]
	if not (def and def.arms) then
		return nil
	end
	local copy = AnimIds.copies[name]
	if not copy then
		local kfs = sequence(def)
		if not kfs then
			return nil
		end
		copy = AnimIds.armsOnly(kfs)
		AnimIds.copies[name] = copy
	end
	return copy
end

-- an Animation instance for a clip (callers own it); nil for an unknown clip
function AnimIds.animation(name: string): Animation?
	if not Clips[name] then
		unknown(name)
		return nil
	end
	local a = Instance.new("Animation")
	a.Name = name
	a.AnimationId = AnimIds.get(name)
	return a
end

return AnimIds
