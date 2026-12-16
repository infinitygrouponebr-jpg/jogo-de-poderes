-- Punho Elétrico (estado por entidade, servidor). Ativado pelo behavior ElectricFist; o MeleeService chama OnHit em
-- cada golpe que acerta; o cliente pede a descarga (FistDash) quando a esquiva do movimento começa com o punho ativo.
local Workspace = game:GetService("Workspace")
local RS = game:GetService("ReplicatedStorage")
local Clock = require(RS.Shared.Utilities.Clock)
local Remotes = require(script.Parent.Parent.Core.Remotes)
local Feedback = require(script.Parent.Parent.Core.Feedback)
local RateLimiter = require(script.Parent.Parent.AntiExploit.RateLimiter)
local EntityService = require(script.Parent.EntityService)
local CombatService = require(script.Parent.CombatService)
local StatusService = require(script.Parent.StatusService)

local ElectricFistService = {}
ElectricFistService.CombatGate = nil :: (() -> boolean)?

local POWER = "ElectricFist"
local DASH_WINDOW = 0.3 -- tempo da esquiva que o servidor observa para traçar o caminho

function ElectricFistService.Activate(e, s, flags)
	local fist = {
		Until = Clock.Now() + s.Duration, Bonus = s.Damage, Chain = s.ChainDamage, ChainRange = s.ChainRange,
		DashDamage = s.DashDamage, Charges = math.max(1, math.floor(s.DashCharges + 0.01)), Width = s.AreaRadius,
		ChainEvery = flags and flags.ChainEvery or false, ChainEveryFraction = s.ChainEveryFraction or 1,
	}
	e.Fist = fist
	e.Model:SetAttribute("ElectricFistUntil", Workspace:GetServerTimeNow() + s.Duration)
	e.Model:SetAttribute("ElectricFistCharges", fist.Charges)
	Feedback.Broadcast("ElectricFist", { Model = e.Model, Duration = s.Duration })
	task.delay(s.Duration, function()
		if e.Fist == fist then ElectricFistService.Clear(e) end
	end)
end

function ElectricFistService.Clear(e)
	e.Fist = nil
	if e.Model.Parent then
		e.Model:SetAttribute("ElectricFistUntil", nil)
		e.Model:SetAttribute("ElectricFistCharges", nil)
	end
end

function ElectricFistService.IsActive(e): boolean
	local f = e and e.Fist
	return f ~= nil and f.Until > Clock.Now() and e.Alive
end

local function nearestOther(e, t, range: number)
	local best, bestD = nil, range
	for _, o in EntityService.InRadius(t.Root.Position, range) do
		if o ~= e and o ~= t and o.Alive and not EntityService.AreAllies(e, o) then
			local d = (o.Root.Position - t.Root.Position).Magnitude
			if d < bestD then best, bestD = o, d end
		end
	end
	return best
end

-- golpe corpo a corpo que acertou (não defendido). strong = último golpe do combo ou golpe pesado
function ElectricFistService.OnHit(e, t, strong: boolean)
	if not ElectricFistService.IsActive(e) or not t.Alive then return end
	local f = e.Fist
	CombatService.ApplyDamage(t, f.Bonus, { Source = e, PowerId = POWER })
	Feedback.Broadcast("FistHit", { Position = t.Root.Position, Strong = strong or nil })
	if strong or f.ChainEvery then
		local o = nearestOther(e, t, f.ChainRange)
		if o then
			CombatService.ApplyDamage(o, if strong then f.Chain else f.Chain * f.ChainEveryFraction, { Source = e, PowerId = POWER })
			if o.Alive then StatusService.ApplyControl(o, "Stun", 0.35) end
			Feedback.Broadcast("FistChain", { From = t.Root.Position, To = o.Root.Position })
			Feedback.Broadcast("FistHit", { Position = o.Root.Position })
		end
	end
end

-- distância de um ponto ao segmento a-b (no plano)
local function segDist(p: Vector3, a: Vector3, b: Vector3): number
	local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local ap = Vector3.new(p.X - a.X, 0, p.Z - a.Z)
	local len2 = ab:Dot(ab)
	local u = if len2 > 0 then math.clamp(ap:Dot(ab) / len2, 0, 1) else 0
	return (ap - ab * u).Magnitude
end

Remotes.FistDash.OnServerEvent:Connect(function(player: Player, dir: any)
	if typeof(dir) ~= "Vector3" or dir ~= dir then return end
	if not RateLimiter.Check(player, "FistDash") then return end
	local e = EntityService.GetFromPlayer(player)
	if not ElectricFistService.IsActive(e) or not StatusService.CanMove(e) then return end
	local f = e.Fist
	if f.Charges <= 0 or (f.NextDashAt or 0) > Clock.Now() then return end
	f.Charges -= 1
	f.NextDashAt = Clock.Now() + 0.35
	e.Model:SetAttribute("ElectricFistCharges", f.Charges)
	local flat = Vector3.new(dir.X, 0, dir.Z)
	flat = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(e.Root.CFrame.LookVector.X, 0, e.Root.CFrame.LookVector.Z).Unit
	Feedback.Broadcast("Dash", { Model = e.Model, Direction = flat, Duration = DASH_WINDOW, PowerId = POWER })
	local start = e.Root.Position
	task.delay(DASH_WINDOW, function()
		if not e.Alive or not e.Root.Parent then return end
		if ElectricFistService.CombatGate and not ElectricFistService.CombatGate() then return end
		local finish = e.Root.Position
		local len = (finish - start).Magnitude
		if len > 40 then finish = start + (finish - start).Unit * 40 end -- teto: esquiva normal anda bem menos
		local mid = (start + finish) / 2
		for _, t in EntityService.InRadius(mid, len / 2 + f.Width + 2) do
			if t ~= e and t.Alive and not EntityService.AreAllies(e, t) and segDist(t.Root.Position, start, finish) <= f.Width then
				CombatService.ApplyDamage(t, f.DashDamage, { Source = e, PowerId = POWER })
				if t.Alive then StatusService.ApplyControl(t, "Stun", 0.45) end
				Feedback.Broadcast("FistHit", { Position = t.Root.Position, Strong = true })
			end
		end
	end)
end)

return ElectricFistService
