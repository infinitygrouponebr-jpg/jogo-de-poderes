-- Motor dos efeitos voxel (cliente, só apresentação). Cubos opacos presos numa grade; a FORMA muda a 24 quadros por
-- segundo (cara de pixel art) e o que está preso a algo em movimento acompanha em todos os quadros (sem engasgo).
--   VoxelKit.Voxel(base, tone, delay, life, fn, grid?)  fn(k, t) -> posição local (studs), tamanho (pixels), tone?
--   VoxelKit.Body(anchor, grid)                         corpo redesenhado por body.Set({ {pos em pixels, tamanho, tone}, ... })
--   VoxelKit.Tick(fn)                                   fn(agora, dt) a cada quadro de animação; devolver false encerra
-- base = CFrame fixo ou anchor { Part, Off = CFrame?, Flat = true? } (Flat ignora a rotação da peça). tone = { C = cor, G = brilha? }
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Kit = {}
Kit.GRID = 0.3
Kit.STEP = 1 / 24
Kit.MAX = 1300 -- teto de cubos vivos somando todos os efeitos

local PARK = CFrame.new(0, 1e5, 0)
local active, pool, bodies, tickers = {}, {}, {}, {}
local inBodies = 0
local conn: RBXScriptConnection? = nil
local acc, last, frameId = 0, 0, 0
local folder: Folder? = nil

function Kit.Tone(r: number, g: number, b: number, glow: boolean?) return { C = Color3.fromRGB(r, g, b), G = glow == true } end
function Kit.OutQuad(k: number): number return 1 - (1 - k) * (1 - k) end
function Kit.OutCubic(k: number): number return 1 - (1 - k) ^ 3 end

local function take(): BasePart?
	if #active + inBodies >= Kit.MAX then return nil end
	local p = table.remove(pool)
	while p and not p.Parent do p = table.remove(pool) end
	if p then return p end
	if not folder or not folder.Parent then
		folder = Instance.new("Folder")
		folder.Name = "VFX_Voxels"
		folder.Parent = Workspace
	end
	p = Instance.new("Part")
	p.Name = "Voxel"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CFrame = PARK
	p.Parent = folder
	return p
end

local function paint(p: BasePart, tone)
	p.Color = tone.C
	p.Material = tone.G and Enum.Material.Neon or Enum.Material.SmoothPlastic
end

local function cframeOf(base): CFrame
	if typeof(base) == "CFrame" then return base end
	if base.F ~= frameId then
		base.F = frameId
		if base.Part.Parent then
			local cf = base.Flat and CFrame.new(base.Part.Position) or base.Part.CFrame
			base.CF = base.Off and cf * base.Off or cf
		end
	end
	return base.CF or PARK
end

local function step(now: number, dt: number, parts, frames)
	for i = #tickers, 1, -1 do
		local ok, keep = pcall(tickers[i], now, dt)
		if not ok then warn("[VoxelKit] " .. tostring(keep)) end
		if not ok or keep == false then table.remove(tickers, i) end
	end
	for i = #active, 1, -1 do
		local v = active[i]
		local t = now - v.T0
		if t >= v.Life or not v.Part.Parent then
			active[i] = active[#active]
			active[#active] = nil
			if v.Part.Parent then
				table.insert(parts, v.Part)
				table.insert(frames, PARK)
				table.insert(pool, v.Part)
			end
		elseif t >= 0 then
			local g = v.Grid
			local p, s, tone = v.Fn(t / v.Life, t)
			s = math.max(0, math.round(s * 2) / 2) * g -- o tamanho só muda de meio em meio pixel
			if s <= 0 then
				v.Off = nil
				table.insert(parts, v.Part)
				table.insert(frames, PARK)
			else
				if tone and tone ~= v.Tone then v.Tone = tone paint(v.Part, tone) end
				if math.abs(v.Part.Size.X - s) > 0.01 then v.Part.Size = Vector3.one * s end
				v.Off = CFrame.new(math.round(p.X / g) * g, math.round(p.Y / g) * g, math.round(p.Z / g) * g)
				if not v.Live then
					table.insert(parts, v.Part)
					table.insert(frames, v.Base * v.Off)
				end
			end
		end
	end
end

local function frame(dt: number)
	local now = os.clock()
	frameId += 1
	acc += dt
	local parts, frames = {}, {}
	if acc >= Kit.STEP then
		acc %= Kit.STEP
		step(now, math.min(now - last, 0.1), parts, frames)
		last = now
	end
	for _, v in active do
		if v.Live and v.Off then
			table.insert(parts, v.Part)
			table.insert(frames, cframeOf(v.Base) * v.Off)
		end
	end
	for b in bodies do
		local cf = cframeOf(b.Anchor)
		for i = 1, b.N do
			table.insert(parts, b.Parts[i])
			table.insert(frames, cf * b.Offs[i])
		end
	end
	if #parts > 0 then Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged) end
	if #active == 0 and #tickers == 0 and next(bodies) == nil and conn then
		conn:Disconnect()
		conn = nil
	end
end

local function wake()
	if conn then return end
	acc, last = Kit.STEP, os.clock()
	conn = RunService.RenderStepped:Connect(frame)
end

function Kit.Voxel(base, tone, delay: number, life: number, fn, grid: number?)
	local p = take()
	if not p then return end
	paint(p, tone)
	table.insert(active, { Part = p, T0 = os.clock() + delay, Life = life, Base = base, Live = typeof(base) ~= "CFrame", Fn = fn, Grid = grid or Kit.GRID, Tone = tone })
	wake()
end

function Kit.Tick(fn)
	table.insert(tickers, fn)
	wake()
end

function Kit.Body(anchor, grid: number)
	local b = { Anchor = anchor, Parts = {}, Offs = {}, Tones = {}, Sizes = {}, N = 0 }
	function b.Set(list)
		if b.Dead then return end
		local n = 0
		for _, e in list do
			local i = n + 1
			local p = b.Parts[i]
			if not p then
				p = take()
				if not p then break end
				inBodies += 1
				b.Parts[i] = p
			end
			n = i
			if b.Tones[i] ~= e[3] then b.Tones[i] = e[3] paint(p, e[3]) end
			if b.Sizes[i] ~= e[2] then b.Sizes[i] = e[2] p.Size = Vector3.one * (e[2] * grid) end
			b.Offs[i] = CFrame.new(e[1] * grid)
		end
		for i = n + 1, b.N do b.Parts[i].CFrame = PARK end
		b.N = n
	end
	function b.Destroy()
		if b.Dead then return end
		b.Dead = true
		bodies[b] = nil
		for _, p in b.Parts do
			inBodies -= 1
			if p.Parent then p.CFrame = PARK table.insert(pool, p) end
		end
	end
	bodies[b] = true
	wake()
	return b
end

function Kit.Light(pos: Vector3, color: Color3, brightness: number, range: number, life: number)
	local p = Instance.new("Part")
	p.Name = "VoxelLight"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency = true, false, false, false, 1
	p.Size, p.Position = Vector3.one * 0.2, pos
	local l = Instance.new("PointLight")
	l.Color, l.Brightness, l.Range = color, brightness, range
	l.Parent = p
	p.Parent = Workspace
	game:GetService("TweenService"):Create(l, TweenInfo.new(life), { Brightness = 0 }):Play()
	task.delay(life + 0.05, p.Destroy, p)
end

function Kit.Count() return { Active = #active, Bodies = inBodies, Pool = #pool, Tickers = #tickers, Running = conn ~= nil } end

return Kit
