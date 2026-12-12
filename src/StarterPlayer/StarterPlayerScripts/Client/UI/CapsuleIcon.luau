-- Ícone 3D do consumível para a interface (barra do HUD e mochila): um ViewportFrame com o mesmo modelo do mundo
-- (Shared/Utilities/CapsuleModel), inclinado e girando devagar. Só aparência.
--   local icon = CapsuleIcon.Create(parent, { Size = UDim2.fromScale(1, 1), Spin = true })
--   icon.SetKind("Health" | "Energy" | nil)   -- nil esconde
local RunService = game:GetService("RunService")
local RS = game:GetService("ReplicatedStorage")

local CapsuleModel = require(RS.Shared.Utilities.CapsuleModel)

local CapsuleIcon = {}

local TILT = math.rad(38)

-- props: Size, Position, AnchorPoint, ZIndex, Spin (gira devagar), Fill (0..1, padrão 1)
function CapsuleIcon.Create(parent: Instance, props: { [string]: any }?)
	props = props or {}
	local vp = Instance.new("ViewportFrame")
	vp.Name = "CapsuleIcon"
	vp.BackgroundTransparency = 1
	vp.Size = props.Size or UDim2.fromScale(1, 1)
	vp.Position = props.Position or UDim2.new()
	vp.AnchorPoint = props.AnchorPoint or Vector2.zero
	vp.ZIndex = props.ZIndex or 1
	vp.Ambient = Color3.fromRGB(190, 190, 205)
	vp.LightColor = Color3.new(1, 1, 1)
	vp.LightDirection = Vector3.new(-0.6, -0.8, -0.7)
	vp.Active = false
	vp.Visible = false
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 0, 3.3), Vector3.zero)
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = parent

	local self = { Frame = vp, Kind = nil :: string?, Cap = nil :: any }
	local conn: RBXScriptConnection? = nil

	local function drawOnce()
		if self.Cap then
			self.Cap:Place(CFrame.Angles(0, 0, TILT), props.Fill or 1, 1)
		end
	end

	function self.SetKind(kind: string?)
		if kind == self.Kind then return end
		self.Kind = kind
		if self.Cap then
			self.Cap:Destroy()
			self.Cap = nil
		end
		if conn then conn:Disconnect() conn = nil end
		vp.Visible = kind ~= nil
		if not kind then return end
		self.Cap = CapsuleModel.Build(kind, vp, { Scale = 1 })
		drawOnce()
		if props.Spin then
			conn = RunService.RenderStepped:Connect(function()
				if not vp.Parent then
					if conn then conn:Disconnect() conn = nil end
					return
				end
				if vp.Visible and self.Cap then
					self.Cap:Place(CFrame.Angles(0, os.clock() * 1.4, 0) * CFrame.Angles(0, 0, TILT), props.Fill or 1, 1)
				end
			end)
		end
	end

	vp.Destroying:Connect(function()
		if conn then conn:Disconnect() conn = nil end
	end)
	return self
end

return CapsuleIcon
