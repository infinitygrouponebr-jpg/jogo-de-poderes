-- Zona segura em fases. Estado autoritativo no servidor; clientes recebem só os parâmetros da fase
-- (atributos de ReplicatedStorage.ZoneState) e interpolam o visual localmente. Dano a 1 Hz.
local RS = game:GetService("ReplicatedStorage")

local Config = require(RS.Shared.Config.Zone)
local Clock = require(RS.Shared.Utilities.Clock)
local ZoneMath = require(RS.Shared.Utilities.ZoneMath)

local EntityService = require(script.Parent.Parent.Combat.EntityService)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local MatchService = require(script.Parent.Parent.Match.MatchService)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local MatchLog = require(script.Parent.Parent.Core.MatchLog)

local ZoneService = {}

local stateFolder = RS:FindFirstChild("ZoneState") or Instance.new("Configuration")
stateFolder.Name = "ZoneState"
stateFolder.Parent = RS

local state = nil
local token = 0
local running = false

local function publish()
	for _, name in { "StartCenter", "StartRadius", "TargetCenter", "TargetRadius", "ShrinkStart", "ShrinkEnd", "Phase", "Stage", "Damage", "Active" } do
		stateFolder:SetAttribute(name, nil)
	end
	if not state then
		stateFolder:SetAttribute("Active", false)
		return
	end
	stateFolder:SetAttribute("Active", true)
	for k, v in state do stateFolder:SetAttribute(k, v) end
end

local function announce(text: string)
	Feedback.Broadcast("Announce", { Text = text, Seconds = 5 })
end

function ZoneService.IsRunning(): boolean
	return running
end

function ZoneService.GetState()
	return state
end

-- Centro e raio no instante atual.
function ZoneService.Current(): (Vector3?, number?)
	if not state then return nil, nil end
	return ZoneMath.Current(state, Clock.Now())
end

function ZoneService.IsInside(position: Vector3): boolean
	if not state then return true end
	return ZoneMath.IsInside(state, position, Clock.Now())
end

-- opts: { Phases = {...}, Seed = number, Center = Vector3, Radius = number }
function ZoneService.Start(opts)
	ZoneService.Stop()
	opts = opts or {}
	token += 1
	local myToken = token
	running = true

	local phases = opts.Phases or Config.Phases
	local rng = Random.new(opts.Seed or os.time())
	local center = opts.Center or Config.Initial.Center
	local radius = opts.Radius or Config.Initial.Radius
	local plan = ZoneMath.BuildPlan(center, radius, phases, rng)

	state = {
		StartCenter = center, StartRadius = radius, TargetCenter = center, TargetRadius = radius,
		ShrinkStart = math.huge, ShrinkEnd = math.huge, Phase = 0, Stage = "Idle", Damage = 0,
	}
	publish()

	task.spawn(function()
		local prevDamage = 0 -- dano valendo (o da fase anterior até a nova zona começar a fechar)
		for i, ph in phases do
			if token ~= myToken then return end
			local now = Clock.Now()
			local target = plan[i]
			state = {
				StartCenter = center, StartRadius = radius, TargetCenter = target.Center, TargetRadius = target.Radius,
				ShrinkStart = now + ph.Hold, ShrinkEnd = now + ph.Hold + ph.Shrink,
				Phase = i, Stage = "Hold", Damage = prevDamage,
			}
			publish()
			MatchLog.Zone({ Phase = i, Stage = "Hold", Radius = radius, Damage = prevDamage })
			announce(("Nova área segura marcada! O gás avança em %ds"):format(ph.Hold))
			task.wait(ph.Hold)
			if token ~= myToken then return end

			state.Stage = "Shrink"
			state.Damage = ph.Damage -- a nova zona começou a fechar: agora vale o dano dela
			stateFolder:SetAttribute("Stage", "Shrink")
			stateFolder:SetAttribute("Damage", ph.Damage)
			MatchLog.Zone({ Phase = i, Stage = "Shrink", Radius = target.Radius, Damage = ph.Damage })
			announce("O gás está avançando!")
			task.wait(ph.Shrink)
			if token ~= myToken then return end

			prevDamage = ph.Damage
			center, radius = target.Center, target.Radius
			state.Stage = i == #phases and "Final" or "Closed"
			stateFolder:SetAttribute("Stage", state.Stage)
		end
	end)

	-- Dano da zona: um único loop de 1 Hz (não por frame).
	task.spawn(function()
		while token == myToken do
			task.wait(Config.TickSeconds)
			if token ~= myToken or not state then break end
			local now = Clock.Now()
			local c, r = ZoneMath.Current(state, now)
			local dps = state.Damage
			if dps > 0 then
				for _, e in EntityService.All() do
					if e.Alive and not e.Dropping and ZoneMath.FlatDistance(e.Root.Position, c) > r then
						CombatService.ApplyDamage(e, dps * Config.TickSeconds, { True = true, PowerId = "Zone" })
					end
				end
			end
		end
	end)
end

function ZoneService.Stop()
	token += 1
	running = false
	state = nil
	publish()
end

MatchService.StateChanged:Connect(function(s)
	if s == "InMatch" then
		ZoneService.Start()
	elseif running then
		ZoneService.Stop()
	end
end)

return ZoneService
