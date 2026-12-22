

local SmoothShiftLock = {};
SmoothShiftLock.__index = SmoothShiftLock;

--// [ Locals: ]

--// Services
local Workspace = game:GetService("Workspace");
local Players = game:GetService("Players");
local RunService = game:GetService("RunService");
local ContextActionService = game:GetService("ContextActionService");
local UserInputService = game:GetService("UserInputService");

--// Utilities
local Maid = require(script:WaitForChild("Maid"));
local Spring = require(script:WaitForChild("Spring"));
local CameraSpace = require(script:WaitForChild("CameraSpace")); --// jogo: câmera em lugar apertado

--// Instances
local LocalPlayer = Players.LocalPlayer;
local PlayerMouse = LocalPlayer:GetMouse();
local Camera = Workspace.CurrentCamera;
--// LXSTRZG_Movement: the body this copy serves when it runs per body (StarterCharacterScripts); nil when it
--// runs once per player (StarterPlayerScripts, the kit's original), and then it follows every new body
local Body = script:FindFirstAncestorOfClass("Model");

--// Configuration
local Config = {
	MOBILE_SUPPORT              = false,                      --// Adds a button to toggle the shift lock for touchscreen devices
	SMOOTH_CHARACTER_ROTATION   = true,                       --// If your character should rotate smoothly or not
	CHARACTER_ROTATION_SPEED    = 3,                          --// How quickly character rotates smoothly
	TRANSITION_SPRING_DAMPER    = 0.7,                        --// Camera transition spring damper, test it out to see what works for you
	CAMERA_TRANSITION_IN_SPEED  = 10,                         --// How quickly locked camera moves to offset position
	CAMERA_TRANSITION_OUT_SPEED = 14,                         --// How quickly locked camera moves back from offset position
	LOCKED_CAMERA_OFFSET        = Vector3.new(1.75, 0.25, 0), --// Locked camera offset
	LOCKED_MOUSE_ICON           =                             --// Locked mouse icon
		"rbxasset://textures/MouseLockedCursor.png",
	SHIFT_LOCK_KEYBINDS         =                             --// Shift lock keybinds
		{Enum.KeyCode.LeftControl,}
};

--// [ Constructor: ]
function SmoothShiftLock.new()
	local self = setmetatable({}, SmoothShiftLock);

	--// Utilities
	self._runtimeMaid = Maid.new();
	self._shiftlockMaid = Maid.new();
	self._stanceMaid = Maid.new();
	self._cameraOffsetSpring = Spring.new(Vector3.new(0, 0, 0));
	self._cameraOffsetSpring.Damper = Config.TRANSITION_SPRING_DAMPER;

	--// Variables
	self.Enabled = false;
	self._stanceLock = false; --// LXSTRZG_Movement: the lock a weapon's draw turned on (see _followStance)
	self._lockedBefore = false;
	self._retired = false; --// LXSTRZG_Movement: this body's copy is done (see _retire)

	--// Setup
	self:Enable();

	return self;
end;

--// [ Module Functions: ]
function SmoothShiftLock:Enable()
	self:_refreshCharacterVariables();
	self._runtimeMaid:GiveTask(LocalPlayer.CharacterAdded:Connect(function(Character: Model)
		--// LXSTRZG_Movement: a per-body copy outlives its body (the old body is parented away, not destroyed), so on a new
		--// body it lets the lock go and retires, and the new body's own copy takes over. Following the new body too
		--// stacked a copy per respawn or loadout switch: their camera offsets added up (1.75 studs more each) and
		--// they fought over the Ctrl key (Step7 G3h)
		if Body and Character ~= Body then
			self:_retire();
			return;
		end;
		self:_refreshCharacterVariables();

		--// FIX: The engine silently resets UserInputService.MouseBehavior
		--// (and everything visual) on respawn, but self.Enabled stayed true
		--// if it was true when you died. That desync caused the first
		--// Shift press after respawn to silently toggle Enabled to false
		--// (looking like nothing happened), and only the second press
		--// visibly re-enabled it.
		--//
		--// Fix: always reset to a clean, disabled state on spawn, so you
		--// respawn with normal camera/mouse regardless of how you died.
		if self.Enabled then
			self._shiftlockMaid:DoCleaning();
			self.Enabled = false;
			self.Humanoid.AutoRotate = true;
			LocalPlayer:SetAttribute("ShiftLocked", false);
			self:_updateMouseState();
			self:_updateMouseIcon();
			self:_transitionLockOffset();
		end;
		self._stanceLock, self._lockedBefore = false, false;
		self:_followStance();
	end));

	--// Bind Keybinds
	ContextActionService:BindActionAtPriority("ShiftLockSwitchAction", function(Name, State, Input)
		return self:_doShiftLockSwitch(Name, State, Input);
	end, Config.MOBILE_SUPPORT, Enum.ContextActionPriority.Medium.Value, unpack(Config.SHIFT_LOCK_KEYBINDS));

	--// LXSTRZG_Movement (Play specs): firing "ShiftLockKey", a BindableEvent under this module, presses the key (a script
	--// can't send Ctrl through ContextActionService or VirtualInputManager)
	local Key = script:FindFirstChild("ShiftLockKey") or Instance.new("BindableEvent");
	Key.Name = "ShiftLockKey";
	Key.Parent = script;
	self._runtimeMaid:GiveTask(Key.Event:Connect(function()
		self:_doShiftLockSwitch(nil, Enum.UserInputState.Begin);
	end));

	--// Camera Offset
	self._runtimeMaid:GiveTask(RunService.RenderStepped:Connect(function(Delta: number)
		--// jogo: corpo apagado pelo CameraSpace (câmera colada numa parede) não é primeira pessoa
		if self.Head.LocalTransparencyModifier > 0.6 and not (self._space and self._space.Faded) then return; end;

		local CameraCFrame = Camera.CoordinateFrame;
		local Distance = (self.Head.Position - CameraCFrame.p).magnitude;

		--// Camera offset
		if Distance > 1 then	
			if not self._space or self._space.Character ~= self.Character then self._space = CameraSpace.new(self.Character); end;
			self._space:Apply(Camera, self._cameraOffsetSpring.Position, self.Head, self.Enabled, Delta);
			if self.Enabled and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
				self:_updateMouseState();
			end;
		end;
	end));
	self:_followStance();
end;

function SmoothShiftLock:Disable()
	self._runtimeMaid:DoCleaning();
	self._shiftlockMaid:DoCleaning();
	self._stanceMaid:DoCleaning();

	--// Unbind Keybinds
	ContextActionService:UnbindAction("ShiftLockSwitchAction");
end;

--// [ Internal Functions: ]
--// LXSTRZG_Movement: a per-body copy's end (see Enable): the lock let go (the mouse freed, the lock icon gone) and every
--// connection with it; the key's handler does nothing from then on (the new body's copy binds it again)
function SmoothShiftLock:_retire()
	self._retired = true;
	if self.Enabled then
		self.Enabled = false;
		LocalPlayer:SetAttribute("ShiftLocked", false); --// jogo: sem isso o atributo ficava true depois do respawn (botão MIRA aceso, trava inexistente)
		self:_updateMouseState();
		self:_updateMouseIcon();
	end;
	self._shiftlockMaid:DoCleaning();
	self._stanceMaid:DoCleaning();
	self._runtimeMaid:DoCleaning();
end;

function SmoothShiftLock:_refreshCharacterVariables()
	self.Character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait();
	self.RootPart = self.Character:WaitForChild("HumanoidRootPart");
	self.Humanoid = self.Character:WaitForChild("Humanoid");
	self.Head = self.Character:WaitForChild("Head");

	--// LXSTRZG_Movement (Flynn, 13 Oct: "when having a weapon equipped its supposed to be an OTS system"): the lock follows
	--// the root's Stance attribute, which the weapon sets from its draw until it's stowed
	self._stanceMaid:DoCleaning();
	self._stanceMaid:GiveTask(self.RootPart:GetAttributeChangedSignal("Stance"):Connect(function()
		self:_followStance();
	end));
end;

--// LXSTRZG_Movement: a weapon out locks the camera over the shoulder; once it's stowed the lock goes back to what it was
--// before the draw (Ctrl toggles it only while stowed: _doShiftLockSwitch)
function SmoothShiftLock:_followStance()
	local out = self.RootPart ~= nil and self.RootPart:GetAttribute("Stance") ~= nil;
	if out and not self._stanceLock then
		self._stanceLock = true;
		self._lockedBefore = self.Enabled;
		if not self.Enabled then
			self:ToggleShiftLock(true);
		end;
	elseif not out and self._stanceLock then
		self._stanceLock = false;
		if not self._lockedBefore and self.Enabled then
			self:ToggleShiftLock(false);
		end;
	end;
end;

--// Internal function for ContextActionService
function SmoothShiftLock:_doShiftLockSwitch(_, State: Enum.UserInputState)
	if State == Enum.UserInputState.Begin then
		--// LXSTRZG_Movement: a weapon out is always over the shoulder (Flynn, 13 Oct), so the key toggles only while stowed
		if self._retired then return Enum.ContextActionResult.Pass; end;
		if not self._stanceLock then
			self:ToggleShiftLock();
		end;
		return Enum.ContextActionResult.Sink;
	end;

	return Enum.ContextActionResult.Pass;
end;

--// Update the mouse behaviour
function SmoothShiftLock:_updateMouseState()
	UserInputService.MouseBehavior = (self.Enabled and Enum.MouseBehavior.LockCenter) or Enum.MouseBehavior.Default;
end;

--// Update the mouse icon
function SmoothShiftLock:_updateMouseIcon()
	PlayerMouse.Icon = (self.Enabled and Config.LOCKED_MOUSE_ICON :: string) or "";
end;

--// Transition the camera to lock offset
function SmoothShiftLock:_transitionLockOffset()
	if self.Enabled then
		self._cameraOffsetSpring.Speed = Config.CAMERA_TRANSITION_IN_SPEED;
		self._cameraOffsetSpring.Target = Config.LOCKED_CAMERA_OFFSET;
	else
		self._cameraOffsetSpring.Speed = Config.CAMERA_TRANSITION_OUT_SPEED;
		self._cameraOffsetSpring.Target = Vector3.new(0, 0, 0);
	end;
end;

--// [ External Functions: ]
function SmoothShiftLock:IsEnabled(): boolean
	return self.Enabled;
end;

--// ShiftLock toggle function
function SmoothShiftLock:ToggleShiftLock(Enable: boolean?)
	if Enable ~= nil then
		self.Enabled = Enable;
	else
		self.Enabled = not self.Enabled;
	end;
	LocalPlayer:SetAttribute("ShiftLocked", self.Enabled); --// jogo: botão de mira do celular e retícula

	self:_updateMouseState();
	self:_updateMouseIcon();
	self:_transitionLockOffset();
	if self.Enabled then
		self._shiftlockMaid:GiveTask(RunService.RenderStepped:Connect(function(Delta: number)
			--// LXSTRZG_Movement (plan P): a hunt cutscene owns the bodies (Client/Hunt/Cinema sets MovementCutscene on the
			--// player): no turning to the camera's yaw, and the Humanoid turns a walking body itself
			if LocalPlayer:GetAttribute("MovementCutscene") then
				if self.Humanoid then self.Humanoid.AutoRotate = true; end;
				return;
			end;
			if (self.Humanoid and self.RootPart) then 
				self.Humanoid.AutoRotate = not self.Enabled;
			end;

			--// FIX: Skip rotation entirely while crawling or transitioning
			--// in/out of crawl. The Crouch script sets the "CrawlLock"
			--// attribute on the RootPart for exactly this purpose — rotating
			--// the RootPart's upright collider every frame while the crawl
			--// animation has it pressed low against the floor causes the
			--// physics engine to nudge it sideways to resolve the overlap,
			--// which is what produced the slow drift while shift lock was on.
			if self.RootPart:GetAttribute("CrawlLock") then return; end;
			--// LXSTRZG_Movement: a Rift move that holds the body's facing (wall run, slide, dodge, forward dash) sets
			--// "RiftFacing" on the RootPart; turning the body to the camera then would fight it every frame
			if self.RootPart:GetAttribute("RiftFacing") then return; end;

			--// Rotate the character
			if self.Humanoid.Sit then return; end;
			if Config.SMOOTH_CHARACTER_ROTATION then
				local x, y, z = Camera.CFrame:ToOrientation();
				self.RootPart.CFrame = self.RootPart.CFrame:Lerp(CFrame.new(self.RootPart.Position) * CFrame.Angles(0, y, 0), Delta * 5 * Config.CHARACTER_ROTATION_SPEED);
			else
				local x, y, z = Camera.CFrame:ToOrientation();
				self.RootPart.CFrame = CFrame.new(self.RootPart.Position) * CFrame.Angles(0, y, 0);
			end;
		end));
	else
		self.Humanoid.AutoRotate = true;
		self._shiftlockMaid:DoCleaning();
	end;
end;

return SmoothShiftLock.new();