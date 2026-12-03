--[[
Clips: every animation the game plays, by name -> where its KeyframeSequence lives and how to play it.

	{ folder = <ReplicatedStorage.LXSTRZG_MovementAnims child>, clip = <KeyframeSequence name>, label = <plain name>,
	  loop = bool?, priority = Enum.AnimationPriority?, start = seconds?, stop = seconds?, rate = number?,
	  arms = bool? }

loop and priority are written onto the KeyframeSequence before it's registered (AnimIds); start/stop/rate are
applied by whoever plays the track. arms = true registers an arms-only copy (AnimIds.armsOnly): the clip moves the
arms only, and the legs, torso and head stay with whatever plays under it (the base gait). Folders: Base = the walk,
run, jump, fall, crouch and crawl set; Parkour = the rolls, wall runs, flips, slides and dashes; Action = the dodges,
vaults, slide hop and landings.

label is the clip's plain name: its rig in the animation gallery (Workspace.LXSTRZG_AnimationGallery), its Animation
Editor save and its AnimationIds slot go by it (AnimIds.saveName). A label ending "(Spare)" is a clip nothing plays.
]]
local P = Enum.AnimationPriority

return {
	-- the base set (the kit's own scripts play these; names are its AnimSaves)
	["Base/idle v2"] = { folder = "Base", clip = "idle v2", label = "Idle", loop = true },
	["Base/walk v3"] = { folder = "Base", clip = "walk v3", label = "Walk", loop = true },
	["Base/run v4"] = { folder = "Base", clip = "run v4", label = "Run", loop = true },
	["Base/Climbing"] = { folder = "Base", clip = "Climbing", label = "Climb", loop = true },
	["Base/fall"] = { folder = "Base", clip = "fall", label = "Fall", loop = true },
	["Base/jump"] = { folder = "Base", clip = "jump", label = "Jump", loop = false },
	["Base/Long"] = { folder = "Base", clip = "Long", label = "Land (Long Fall)", loop = false },
	["Base/Short"] = { folder = "Base", clip = "Short", label = "Land (Short Fall)", loop = false },
	["Base/Normal Land"] = { folder = "Base", clip = "Normal Land", label = "Land (Small Drop)", loop = false },
	["Base/Crouch"] = { folder = "Base", clip = "Crouch", label = "Crouch Idle", loop = true, priority = P.Action },
	["Base/CrouchWalk"] = { folder = "Base", clip = "CrouchWalk", label = "Crouch Walk", loop = true, priority = P.Action },
	["Base/Crouchtocrawl"] = { folder = "Base", clip = "Crouchtocrawl", label = "Crouch to Crawl", loop = false, priority = P.Action },
	["Base/CrawlIdle"] = { folder = "Base", clip = "CrawlIdle", label = "Crawl Idle", loop = true, priority = P.Action },
	["Base/Crawl"] = { folder = "Base", clip = "Crawl", label = "Crawl", loop = true, priority = P.Action },
	["Base/crawltocrouch"] = { folder = "Base", clip = "crawltocrouch", label = "Crawl to Crouch", loop = false, priority = P.Action },

	-- the moves
	["Rift/LandRoll"] = { folder = "Parkour", clip = "[#1] Land Roll", label = "Land Roll", loop = false, priority = P.Action },
	["Rift/LandRoll2"] = { folder = "Parkour", clip = "[#2] Land Roll", label = "Land Roll (Spare)", loop = false, priority = P.Action },
	["Rift/HeroLanding"] = { folder = "Action", clip = "Landing_Animation", label = "Ground Pound Landing", loop = false, priority = P.Action },
	["Rift/WallRunLeft"] = { folder = "Parkour", clip = "Wall Running Left", label = "Wall Run Left", loop = true, priority = P.Action },
	["Rift/WallRunRight"] = { folder = "Parkour", clip = "Wall Running Right", label = "Wall Run Right", loop = true, priority = P.Action },
	["Rift/WallKick"] = { folder = "Parkour", clip = "Wall Jump Flip", label = "Wall Kick", loop = false, priority = P.Action },
	["Rift/DoubleJump"] = { folder = "Parkour", clip = "Flip Spin", label = "Double Jump", loop = false, priority = P.Action, stop = 0.5 },
	["Rift/SlideStart"] = { folder = "Parkour", clip = "[#1] Slide", label = "Slide Start", loop = false, priority = P.Action },
	["Rift/Sliding"] = { folder = "Parkour", clip = "[#1] Sliding", label = "Slide", loop = true, priority = P.Action },
	["Rift/SlideHop"] = { folder = "Action", clip = "Slide Jump", label = "Slide Hop", loop = false, priority = P.Action },
	["Rift/DashForward"] = { folder = "Parkour", clip = "[#2] Dash Front", label = "Air Dash Forward", loop = false, priority = P.Action },
	["Rift/DashLeft"] = { folder = "Parkour", clip = "[#2] Dash Left", label = "Air Dash Left", loop = false, priority = P.Action },
	["Rift/DashRight"] = { folder = "Parkour", clip = "[#2] Dash Right", label = "Air Dash Right", loop = false, priority = P.Action },
	["Rift/DashBack"] = { folder = "Action", clip = "Back_Dash", label = "Air Dash Back", loop = false, priority = P.Action },
	-- the ground dodge: the Action dash family (played at dodge.clipRate)
	["Rift/DodgeFront"] = { folder = "Action", clip = "Front_Dash", label = "Dodge Forward", loop = false, priority = P.Action },
	["Rift/DodgeBack"] = { folder = "Action", clip = "Back_Dash", label = "Dodge Back", loop = false, priority = P.Action },
	["Rift/DodgeLeft"] = { folder = "Action", clip = "Left_Dash", label = "Dodge Left", loop = false, priority = P.Action },
	["Rift/DodgeRight"] = { folder = "Action", clip = "Right_Dash", label = "Dodge Right", loop = false, priority = P.Action },
	["Rift/Mantle"] = { folder = "Parkour", clip = "Ledge Vault", label = "Ledge Climb", loop = false, priority = P.Action },
	["Rift/Vault"] = { folder = "Action", clip = "Vault1", label = "Vault", loop = false, priority = P.Action },
	["Rift/Hover"] = { folder = "Parkour", clip = "Super Jump", label = "Jump Pack Hover", loop = false, priority = P.Action },

	-- fallbacks
	["Rift/WallRunLeftAlt"] = { folder = "Action", clip = "WallRunLeft", label = "Wall Run Left (Spare)", loop = true, priority = P.Action },
	["Rift/WallRunRightAlt"] = { folder = "Action", clip = "WallRunRight", label = "Wall Run Right (Spare)", loop = true, priority = P.Action },
	["Rift/SlideAlt"] = { folder = "Action", clip = "Sliding_Animation", label = "Slide (Spare)", loop = true, priority = P.Action },
	-- a stun's flinch (MoveSet:stun)
	["Player/Stun"] = { folder = "Action", clip = "Stun1", label = "Stun", loop = false, priority = P.Action4 },
}
