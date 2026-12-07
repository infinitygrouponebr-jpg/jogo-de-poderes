--[[
MovementConfig: every movement number. Spec section 5 (Flynn's build spec) plus the step-1 decisions (plan Global
Constraints). Speeds in studs/s, times in seconds, heights in studs.
]]
return {
	-- ground speeds and momentum. Gaits (Flynn, 12 Oct): walk by default, run while run is held, sprint after
	-- sprintAfter of running
	walk = 14,
	run = 22,
	sprint = 30,
	cap = 48, -- momentum cap
	accelTime = 0.1, -- 0 -> run (the Humanoid adds ~0.06 s of its own; spec: instant response)
	sprintRampTime = 0.25, -- run -> sprint
	sprintAfter = 1, -- seconds of running before the sprint builds
	gaitDropTime = 0.4, -- sprint -> walk when the gait drops (run let go)
	boostFriction = 6, -- studs/s per second while a boost holds the speed above sprint on the ground
	stopResetTime = 0.15, -- no move input on the ground this long: momentum gone
	blockedResetTime = 0.2, -- pushing into a wall this long: back to the gait's speed
	sprintCone = 0.5, -- run and sprint only while moving within 60 deg of facing (dot)
	touchRunStick = 0.9, -- touch: a stick pushed this far runs

	-- gravity and landings
	fallGravity = 1.4, -- x gravity while falling
	fallDamageHeight = 60,
	heavyLanding = { fallHeight = 15, downSpeed = 60 },
	landRollMinSpeed = 20,
	landAnimMaxSpeed = 8, -- the kit's landing animations play only slower than this (shake, sound and dust always)

	-- presentation
	walkRunSwitch = 18, -- walk clip and lean below, run clip and lean from here (between walk and run)
	-- the kit's clips measured with tools/clipkit.py natural_speed (planted feet, 13 Oct): walk v3 5.7, run v4 21.5,
	-- CrouchWalk 3.3 studs/s
	runNatural = 21.5, -- run clip rate = ground speed / this, so the feet stay planted (clamped 0.7-2)
	walkRateSpeed = 14.5, -- walk clip rate = ground speed / this: the kit's own tuning (clamped 0.5-1.6; planted feet
	-- would need 2.5x at 14)
	ikMaxSpeed = 16, -- the kit's foot IK only below this (walking) and grounded
	fov = { base = 70, max = 85, smoothing = 0.12, punchBoost = 6, punchDodge = 4, punchDecay = 0.25, crouch = -8, crawl = -15,
		punchHook = 7 },
	speedLines = { from = 30, full = 48 },
	-- wind: Roblox library "Plasma Trails Constant Airy Whooshing Windy 1", 18 s
	wind = { from = 18, full = 48, volume = 0.6, pitchLow = 0.9, pitchHigh = 1.15, sound = "rbxassetid://9125742111" },
	heavyDip = { studs = 0.6, time = 0.25 }, -- on top of the kit's landing shake
	heavyShake = { magnitude = 1.5, roughness = 6, fadeOut = 0.4 }, -- through the kit's CameraShaker

	-- (kit default, NOT used by the game: the real values are in Shared/Config/Balance.Stamina; kept in sync so nobody is misled)
	stamina = { max = 100, dodgeCost = 18, regen = 12, regenDelay = 1.5 },

	-- Rift Pack (step 2): spec section 5 plus the plan's decisions. A double jump or an air dash spends a charge;
	-- touching ground or a wall refills them
	riftPack = { charges = 2 },
	doubleJump = { height = 7 },
	airDash = { distance = 12, time = 0.2, exitSpeed = 40 }, -- leaves you at least at exitSpeed
	-- recovery: after the burst, before State hands back; clipRate: the dash clips played fast enough to fit
	dodge = { distance = 14, time = 0.22, iframes = 0.18, cooldown = 0.8, recovery = 0.08, clipRate = 1.4 },
	-- boost: added to the speed, at most once per boostCooldown; friction + drag x the speed: studs/s lost per second
	-- while sliding, slope x gravity's pull along the floor gained down a slope (15 Oct, Flynn: "sliding slides as
	-- long as u have the momentum for it"; "make slides gain speed when going down hill ... like apex legends": spec
	-- 2026-10-15-momentum-design s5); buffer: s a crouch press in the air waits for the landing (the landing slide);
	-- maxTime: a safety;
	-- hopKeep: a slide-hop keeps this much of the slide's speed. jet (14 Oct evening, Flynn: "if c is pressed to start a
	-- slide make the thruster activate a little giving more of a boost allways and if its held it dose the boosted
	-- slide until run out of booster"; a jump out of it "even higher"): a boosted start puffs the pack's jets for
	-- `puff` s at `puffPower`; crouch held burns the thrust's fuel, the speed climbing toward `speed` at `accel`
	-- studs/s^2 with no friction and no time limit; a hop within `window` s of a burn rises `hop` studs
	-- steer, steerCone (14 Oct night, Flynn: "make it so u can turn when in slides ... not very sharp abrupt turns"):
	-- the slide turns toward the move input at steer deg/s (a ~24-stud circle at 55); past steerCone deg it doesn't
	slide = { boost = 16, boostCooldown = 1.0, friction = 8, drag = 0.5, slope = 0.6, buffer = 0.3, maxTime = 8,
		hopKeep = 0.9, steer = 120, steerCone = 120,
		jet = { puff = 0.3, puffPower = 0.6, speed = 55, accel = 90, hop = 12, window = 0.3 } },
	-- minSpeed: the horizontal speed needed to start; reach: the wall ray's length from the root; clearance: the
	-- height above ground needed; after sinkAfter s the run sinks at sinkSpeed; jumpOut/jumpUp: the jump-off's push
	-- away from the wall and up; regrabTime: no new wall run this soon after leaving one; tilt in degrees
	wallRun = { time = 1.5, minSpeed = 12, reach = 2.6, clearance = 1.5, sinkAfter = 1.0, sinkSpeed = 6,
		jumpOut = 24, jumpUp = 42, regrabTime = 0.35, tilt = 7, tiltTime = 0.1 },
	-- minHeight: above the ground to start; hang: the pause at the top before the dive; speed: the dive's
	-- downward speed; maxTime: the pound gives up this long after the press (a drop with no floor)
	groundPound = { minHeight = 6, hang = 0.12, speed = 120, maxTime = 3,
		dip = { studs = 1.2, time = 0.35 }, shake = { magnitude = 3, roughness = 8, fadeOut = 0.5 } },
	-- Roblox library: boost "Thruster Blast 11" 2.2 s, dodge "Whooshes Fast Wipes Quick Airy
	-- Slices 3" 0.5 s, slide "Gravel Slide 1" 2.0 s, slam "Body Impact 3 (Fall, Hard Hit or Thump)" 2.0 s
	sounds = {
		boost = "rbxassetid://9120009535",
		dodge = "rbxassetid://9120704978",
		slide = "rbxassetid://9114658416",
		slam = "rbxassetid://9113524242",
	},
	-- Rift Lines, the movement half (Flynn's brief, 13 Oct; spec 2026-10-14-rift-lines-movement-design s8): a hook bites
	-- within range (15 Oct, Flynn: "make the range on it heaps longer": 200, the cable crossing it in a quarter second,
	-- the longest pull 6 s). Each of the charges comes back `recharge` s after it was spent. Assist: an anchor within
	-- assistDeg (touch: assistTouchDeg) of the aim when the aim finds nothing, or within assistNear of the centre.
	-- The line, the ODM gear's feel (14 Oct night, Flynn: "like how we had the swining grapple but also it pulls u in
	-- aswell ... you only gain height and stuff if u activate the booster"; spec 2026-10-14-odm-line-design s3-s7): held,
	-- a winch reels a rope in (from reelStart studs/s at reelAccel to reelMax; reelSteer while the move input steers
	-- round the anchor at `steer` studs/s^2; the booster's boostReelMax at boostReelAccel) while the body keeps its speed
	-- across the line: gravity x lineGravity swings it, the booster pushes it round at boostSpin, the spin round the
	-- anchor at most `spin` rad/s, the floor skimmed (within `skim` the rise at least skimUp), at most lineCap. The bite
	-- yanks biteYank toward the anchor (off the floor at least `lift` up). It ends zipStop short (or blocked, or after
	-- lineMaxTime), leaving at zipKeep of its velocity plus zipPop up; let go (the hook released, at least minHold s
	-- after the bite) or hidden sightRelease s, it flies on (over the Motor's cap: momentum's carry). The booster burns
	-- the thrust's fuel at boostBurn a second;
	-- the jets burn at reelPower reeling, full boosting. Steering, the speed coming in faster than the winch turns round
	-- the anchor at orbitTurn deg/s, kept (an orbit holds off a fast pull)
	riftLines = { range = 200, charges = 3, recharge = 2, cableSpeed = 800, zipStop = 2.5, zipKeep = 0.5, zipPop = 26,
		lineGravity = 0.25, reelStart = 20, reelAccel = 160, reelMax = 70, reelSteer = 10, boostReelMax = 115,
		boostReelAccel = 260, boostSpin = 90, boostBurn = 0.6, steer = 55, spin = 5, orbitTurn = 720, biteYank = 26,
		lift = 16, skim = 3, skimUp = 12, lineCap = 125, lineMaxTime = 6, minHold = 0.3, sightRelease = 0.25,
		reelPower = 0.35, assistDeg = 12, assistTouchDeg = 20, assistNear = 4,
		kick = { magnitude = 0.8, roughness = 9, fadeOut = 0.2 }, -- the taut yank's camera kick (Feel:impact)
		-- Roblox library, picked by their descriptions: fire "Buggy Whip Quick Swish Crack 2" 0.5 s,
		-- taut "Wobble Board 8" 1.2 s (plexiglass warps), release "Buggy Whip Light Crack Swish Many Versions 6" 0.7 s
		sounds = { fire = "rbxassetid://9113612424", taut = "rbxassetid://9120785776",
			release = "rbxassetid://9113611449" },
		-- a zip reeled fully in on a GrappleMount part (Shared/Mounts) mounts it: held `out` off the surface, a jump
		-- hops off (`hop`: out along the surface's normal and up, studs/s), letting go by itself after `max` s
		mount = { out = 1.6, hop = { out = 18, up = 30 }, max = 8 } },
	-- one carry for speed over the cap (15 Oct; spec 2026-10-15-momentum-design s3): a let-go's fling (and a slide's
	-- hop, a cut's end) flies on over the Motor's cap, easing at carryDrag studs/s^2 toward it, turning carryTurn deg/s
	-- toward the move input
	momentum = { carryDrag = 40, carryTurn = 90 },
	-- (14 Oct, Flynn: Black Ops 3's thrust in step 9's hover's place; spec 2026-10-14-bo3-thrust-design s2) thrust: an
	-- air press held (after the double jump: once the rise is under `start` studs/s) climbs toward `climb` studs/s at
	-- `accel` studs/s^2 while `fuel` s of thrust last; the move input pushes the level speed toward the larger of its
	-- own and `cap` at `steer` studs/s^2; on the ground it refills after `delay` s, full over `refill` s
	thrust = { fuel = 1.5, climb = 6, accel = 60, start = 6, steer = 24, cap = 26, delay = 0.3, refill = 1.2 },
	-- a jump in the air face-on to a wall (within `reach`, its normal within `faceDeg` of facing back): up `height`
	-- studs, `push` studs/s out off the wall; once per airtime
	wallKick = { height = 6, reach = 2.6, faceDeg = 40, push = 4 },
	-- auto-climb a ledge `low`-`high` studs over the feet hit at chest height (a wall within `reach`, open `clear` over
	-- the root), over `time` s, leaving at `keep` of the speed; not rising faster than `rise`. In the air any ledge from
	-- `air` over the feet up to `high` (the hands catch its edge after a jump or a kick)
	mantle = { reach = 2.4, clear = 3.2, low = 3, high = 5.6, time = 0.3, keep = 0.6, rise = 20, air = 0.5 },
	-- running (`minSpeed`+) into an obstacle `low` to mantle.low over the feet (the R6 torso's bottom is 2 over the feet:
	-- the Humanoid steps up anything lower itself): hop onto it over `time` s, keeping `keep`; slower, it's a mantle
	vault = { low = 1.9, minSpeed = 20, time = 0.22, keep = 0.85 },
}
