--[[
Input: the player's movement inputs (spec section 5). One per player; it survives respawns.

Run: Left Shift held (keyboard), L3 toggles (gamepad), a stick pushed past config.touchRunStick on touch-only
devices (the Motor reads the tilt). The Motor turns config.sprintAfter of running into a sprint. setOverride(true/nil)
and setTouch(true/nil) let the Debug hook force run intent and touch-only for Play specs.

Actions (step 2): Jumped, Dodged and Crouched are edge-triggered Signals with no arguments that every device feeds.
- Jumped: a JumpRequest (Space, ButtonA, the touch jump button) at least JUMP_GAP s after the previous one, so a held
  jump, which repeats JumpRequest every frame, fires once.
- Dodged: Q or ButtonB pressed. Crouched: C or ButtonR3 pressed (the kit's Crouching still sees C: the actions pass).
press(action) fires one directly (the Debug hook); counts holds how many times each has fired.
- Hook (the grapple): the right mouse button while mouseHooks says so (the client: always; mouseHook(down) is its way
  in, a release letting go only the hold it started), R or ButtonL1 always (touch: the Hook button, Moves/RiftLines). The
  bind passes every press on, so the camera keeps the right mouse button. hookHeld is true from the press
  (HookPressed, counts.hook) until the release (HookReleased); losing focus releases it too. hook(true) / hook(false)
  do the same (the Debug hook's and the touch button's way in). Held, the line pulls; let go, it lets go (14 Oct
  night, the ODM gear's feel: spec 2026-10-14-odm-line-design s2).
- Jump held (step 9, the thrust): jumpHeld() is true while Space or a gamepad's A is down, while the JumpRequests keep
  coming (the touch jump button; a held key repeats them only while the body can jump, never in the air), or while
  the Debug hook's jump(true) holds it (no input comes while the viewport doesn't draw).
- Locked (your game's cutscenes, menus): setLocked(true, reason) and every press (the devices', the Debug hook's)
  does nothing until every reason is let go (setLocked(false, reason)); the game's own presses (press(action, true))
  pass.
]]
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Signal = require(ReplicatedStorage:WaitForChild("LXSTRZG_Movement"):WaitForChild("Signal"))

-- teclas trocáveis do jogo (Client.Keybinds, Configurações > Controles). Sem o módulo (testes isolados) valem os padrões.
local function loadKeybinds()
	local ok, mod = pcall(function()
		local ps = game:GetService("Players").LocalPlayer:WaitForChild("PlayerScripts", 10)
		local client = ps and ps:WaitForChild("Client", 10)
		local m = client and client:WaitForChild("Keybinds", 10)
		return m and require(m) or nil
	end)
	return ok and mod or nil
end
local Keybinds = loadKeybinds()
local function keyOf(id: string, default: Enum.KeyCode): Enum.KeyCode
	return Keybinds and Keybinds.Get(id) or default
end

local TOUCH_HYSTERESIS = 0.1 -- a touch run stops below touchRunStick minus this, so a stick held at the edge doesn't flicker
local JUMP_GAP = 0.12 -- JumpRequests closer together than this are one held press

local Input = {}
Input.__index = Input

function Input.new(config)
	local self = setmetatable({}, Input)
	self.config = config
	self.runHeld = false
	self.override = nil
	self.touch = nil
	self.touchRun = false
	self.Jumped = Signal.new()
	self.Dodged = Signal.new()
	self.Crouched = Signal.new()
	self.HookPressed = Signal.new()
	self.HookReleased = Signal.new()
	self.hookHeld = false
	self.hookByMouse = false -- the hold the right mouse button started (its release lets go only that)
	self.mouseHooks = nil :: (() -> boolean)? -- whether the right mouse button hooks now (the client: always)
	self.jumpForced = nil :: boolean?
	self.crouchDown, self.crouchForced = false, nil :: boolean?
	self.counts = { jump = 0, dodge = 0, crouch = 0, hook = 0 }
	self.lastJumpRequest = -math.huge
	self.locked = false
	self:_bindKeys()
	if Keybinds then
		self.keybindsConnection = Keybinds.Changed:Connect(function() self:_bindKeys() end)
	end
	self.jumpConnection = UserInputService.JumpRequest:Connect(function()
		self:_onJumpRequest()
	end)
	self.focusConnection = UserInputService.WindowFocusReleased:Connect(function()
		self:focusLost()
	end)
	return self
end

-- liga (ou religa, quando o jogador troca uma tecla) as ações do teclado e do controle
function Input:_bindKeys()
	ContextActionService:BindAction("MovementRun", function(_, inputState, inputObject)
		if inputObject.KeyCode == Enum.KeyCode.ButtonL3 then
			if inputState == Enum.UserInputState.Begin and not self.locked then
				self.runHeld = not self.runHeld
			end
		elseif inputState == Enum.UserInputState.Begin and not self.locked then
			self.runHeld = true
		elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			self.runHeld = false
		end
		return Enum.ContextActionResult.Pass
	end, false, keyOf("Run", Enum.KeyCode.LeftShift), Enum.KeyCode.ButtonL3)
	ContextActionService:BindAction("MovementDodge", function(_, inputState)
		if inputState == Enum.UserInputState.Begin and not self.locked then
			self:press("dodge")
		end
		return Enum.ContextActionResult.Pass
	end, false, keyOf("Dodge", Enum.KeyCode.C), Enum.KeyCode.ButtonB) -- jogo: Q/E/R são poderes
	ContextActionService:BindAction("MovementCrouch", function(_, inputState)
		if inputState == Enum.UserInputState.Begin and not self.locked then
			self:crouchButton(true)
		elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			self:crouchButton(false)
		end
		return Enum.ContextActionResult.Pass
	end, false, keyOf("Crouch", Enum.KeyCode.X), Enum.KeyCode.ButtonR3)
	ContextActionService:BindAction("MovementHook", function(_, inputState, inputObject)
		local mouse = inputObject ~= nil and inputObject.UserInputType == Enum.UserInputType.MouseButton2
		if inputState == Enum.UserInputState.Begin and not self.locked then
			if mouse then
				self:mouseHook(true)
			else
				self:hook(true)
			end
		elseif inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel then
			if mouse then
				self:mouseHook(false)
			else
				self:hook(false)
			end
		end
		return Enum.ContextActionResult.Pass
	end, false, keyOf("Hook", Enum.KeyCode.G), Enum.KeyCode.ButtonL1) -- jogo: M2 = golpe pesado, R = poder
end

-- the hook held (true: a line fires and holds) or let go (false: the release, once); `touch`: from the touch Hook
-- button (its aim assist is wider)
function Input:hook(down: boolean, touch: boolean?)
	if down and self.locked then
		return
	end
	if down then
		if not self.hookHeld then
			self.hookHeld = true
			self.hookTouch = touch == true
			self.counts.hook += 1
			self.HookPressed:Fire()
		end
	elseif self.hookHeld then
		self.hookHeld = false
		self.hookByMouse = false
		self.HookReleased:Fire()
	end
end

-- the right mouse button pressed (true) or let go (false): a hook only while mouseHooks says so, and its
-- release lets go only the hold it started (R's or L1's stays)
function Input:mouseHook(down: boolean)
	if down then
		if not self.hookHeld and self.mouseHooks and self.mouseHooks() then
			self:hook(true)
			self.hookByMouse = true
		end
	elseif self.hookByMouse then
		self:hook(false)
	end
end

-- jump held now: Space or a gamepad's A down, the JumpRequests still coming (the touch jump button), or the Debug
-- hook's hold (true: held, false: not, nil: the devices). A held key repeats JumpRequest only while the body can jump,
-- so in the air the requests stop (14 Oct evening, Flynn: "on that double jump i hold it down i get no flight"; the
-- keys logged in Play: none came after the press)
function Input:jumpHeld(): boolean
	if self.jumpForced ~= nil then
		return self.jumpForced
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
		return true
	end
	for _, pad in UserInputService:GetConnectedGamepads() do
		if UserInputService:IsGamepadButtonDown(pad, Enum.KeyCode.ButtonA) then
			return true
		end
	end
	return os.clock() - self.lastJumpRequest < JUMP_GAP
end

-- the Debug hook's jump: true presses (a Jumped) and holds it, false lets go, nil hands it back to the JumpRequests
function Input:jump(down: boolean?)
	if down and not self.jumpForced then
		self.jumpForced = true
		self:press("jump")
	else
		self.jumpForced = if down == nil then nil else false
	end
end

-- (14 Oct evening, the jet slide) crouch held now: C, a gamepad's R3 or the touch SLIDE button down since its press
-- (crouchButton), or the Debug hook's hold (true: held, false: not, nil: the devices)
function Input:crouchHeld(): boolean
	if self.crouchForced ~= nil then
		return self.crouchForced
	end
	return self.crouchDown
end

-- a device's crouch button: down presses (a Crouched) and holds, up lets go
function Input:crouchButton(down: boolean)
	if down and not self.crouchDown then
		self.crouchDown = true
		self:press("crouch")
	elseif not down then
		self.crouchDown = false
	end
end

-- the Debug hook's crouch: true presses (a Crouched) and holds it, false lets go, nil hands it back to the devices
function Input:crouch(down: boolean?)
	if down and not self.crouchForced then
		self.crouchForced = true
		self:press("crouch")
	else
		self.crouchForced = if down == nil then nil else false
	end
end

-- the window lost focus: nothing held stays held (a line would stick)
function Input:focusLost()
	self:hook(false)
	self.crouchDown = false
end

local SIGNALS = { jump = "Jumped", dodge = "Dodged", crouch = "Crouched" }

-- an action pressed (the devices' binds, the Debug hook); `scripted`: the game's own press, which a lock lets through
function Input:press(action: string, scripted: boolean?)
	local signal = SIGNALS[action]
	assert(signal, "Input:press: unknown action " .. tostring(action))
	if self.locked and not scripted then
		return
	end
	self.counts[action] += 1;
	(self :: any)[signal]:Fire()
end

-- your game's locks (a cutscene, a menu), each by its reason: while any holds, the devices' presses do nothing (the
-- binds pass them on) and nothing stays held; the scripted presses (press(action, true)) still work
function Input:setLocked(on: boolean, reason: string?)
	self.lockReasons = self.lockReasons or {}
	self.lockReasons[reason or "cutscene"] = if on then true else nil
	local was = self.locked
	self.locked = next(self.lockReasons) ~= nil
	if self.locked and not was then
		self:focusLost()
		self.runHeld = false
	end
end

-- JumpRequest repeats every frame while jump is held: only one after a gap is a new press
function Input:_onJumpRequest()
	if self.locked then
		return
	end
	local now = os.clock()
	local fresh = now - self.lastJumpRequest >= JUMP_GAP
	self.lastJumpRequest = now
	if fresh then
		self:press("jump")
	end
end

local function touchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled and not UserInputService.GamepadEnabled
end

-- tilt: the move stick's tilt (0..1) as the Motor reads it, or nil while it isn't known yet
function Input:wantsRun(tilt: number?): boolean
	if self.override ~= nil then
		return self.override
	end
	if self.runHeld then
		return true
	end
	local touch = if self.touch ~= nil then self.touch else touchOnly()
	if not touch or tilt == nil then
		self.touchRun = false
	elseif tilt >= self.config.touchRunStick then
		self.touchRun = true
	elseif tilt < self.config.touchRunStick - TOUCH_HYSTERESIS then
		self.touchRun = false
	end
	return self.touchRun
end

function Input:setOverride(value: boolean?)
	self.override = value
end

function Input:setTouch(value: boolean?)
	self.touch = value
end

-- playing by touch: the Debug hook's override, else a touch-only device (the touch Hook button shows then)
function Input:isTouch(): boolean
	if self.touch ~= nil then
		return self.touch
	end
	return touchOnly()
end

function Input:destroy()
	ContextActionService:UnbindAction("MovementRun")
	ContextActionService:UnbindAction("MovementDodge")
	ContextActionService:UnbindAction("MovementCrouch")
	ContextActionService:UnbindAction("MovementHook")
	if self.keybindsConnection then self.keybindsConnection.Disconnect() end
	self.jumpConnection:Disconnect()
	self.focusConnection:Disconnect()
	self.Jumped:DisconnectAll()
	self.Dodged:DisconnectAll()
	self.Crouched:DisconnectAll()
	self.HookPressed:DisconnectAll()
	self.HookReleased:DisconnectAll()
end

return Input
