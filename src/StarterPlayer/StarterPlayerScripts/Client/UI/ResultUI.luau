-- Tela de resultado: vencedor, a colocação do próprio jogador e a tabela de todos (colocação, eliminações, dano, cartas, recompensa, poderes).
-- Colunas de largura fixa (cabeçalho e linhas usam a MESMA tabela COLS, então nada desalinha), pódio em ouro/prata/bronze, linha do jogador
-- destacada (e rolada para a vista se ele ficou lá embaixo), poderes como ícones.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local PowerRegistry = require(RS.Shared.Config.PowerRegistry)
local Icons = require(RS.Shared.Config.Icons)
local Remotes = RS:WaitForChild("Remotes")

local player = Players.LocalPlayer

local GOLD = Color3.fromRGB(255, 214, 90)
local SILVER = Color3.fromRGB(205, 214, 228)
local BRONZE = Color3.fromRGB(214, 140, 84)
local TEXT = Color3.fromRGB(240, 242, 250)
local MUTED = Color3.fromRGB(140, 146, 170)
local PANEL = Color3.fromRGB(16, 18, 28)
local ROW_A = Color3.fromRGB(26, 29, 42)
local ROW_B = Color3.fromRGB(22, 24, 35)
local MINE = Color3.fromRGB(40, 62, 98)
local ACCENT = Color3.fromRGB(90, 170, 255)

local PANEL_W, PANEL_H = 720, 520
local PAD = 20
local ROW_H, ROW_GAP = 38, 4
local MAX_ICONS = 3

-- colunas (x e largura em px dentro da linha de 680): o cabeçalho e as linhas usam esta mesma tabela
local COLS = {
	{ key = "rank", title = "#", x = 0, w = 48, align = Enum.TextXAlignment.Center },
	{ key = "name", title = "JOGADOR", x = 56, w = 200, align = Enum.TextXAlignment.Left },
	{ key = "kills", title = "ELIM.", x = 260, w = 64, align = Enum.TextXAlignment.Center },
	{ key = "damage", title = "DANO", x = 328, w = 76, align = Enum.TextXAlignment.Center },
	{ key = "cards", title = "CARTAS", x = 408, w = 70, align = Enum.TextXAlignment.Center },
	{ key = "reward", title = "RECOMPENSA", x = 482, w = 92, align = Enum.TextXAlignment.Center },
	{ key = "powers", title = "PODERES", x = 580, w = 100, align = Enum.TextXAlignment.Center },
}
local ROW_W = 680

local function make(class: string, props: { [string]: any }, parent: Instance?)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end

local function corner(parent: Instance, r: number)
	return make("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
end

local function label(parent: Instance, text: string, size: number, color: Color3, props: { [string]: any }?): TextLabel
	local l = make("TextLabel", { BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = size, TextColor3 = color, Text = text,
		TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd }, parent)
	if props then for k, v in props do (l :: any)[k] = v end end
	return l
end

local gui = make("ScreenGui", { Name = "ResultUI", ResetOnSpawn = false, DisplayOrder = 20, Enabled = false, IgnoreGuiInset = true }, player:WaitForChild("PlayerGui"))
local scale = make("UIScale", {}, gui)
local function updateScale()
	local v = gui.AbsoluteSize
	scale.Scale = math.clamp(math.min(v.X / (PANEL_W + 40), v.Y / (PANEL_H + 40)), 0.5, 1.2)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale)
updateScale()

local panel = make("Frame", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(PANEL_W, PANEL_H),
	BackgroundColor3 = PANEL, BorderSizePixel = 0 }, gui)
corner(panel, 16)
local panelStroke = make("UIStroke", { Color = GOLD, Thickness = 2, Transparency = 0.15 }, panel)

-- faixa do topo -----------------------------------------------------------------------------------------------------------
local banner = make("Frame", { Name = "Banner", Size = UDim2.new(1, 0, 0, 112), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, panel)
corner(banner, 16)
-- (do dourado escuro até a cor do painel: a base da faixa some sem emenda)
make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(78, 62, 22), PANEL) }, banner)
local trophy = make("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 28, 0.5, 0), Size = UDim2.fromOffset(52, 52), BackgroundTransparency = 1,
	Image = Icons.Get("Trophy"), ImageColor3 = GOLD }, banner)
local medal = make("ImageLabel", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -28, 0.5, 0), Size = UDim2.fromOffset(52, 52), BackgroundTransparency = 1,
	Image = Icons.Get("Medal"), ImageColor3 = GOLD }, banner)
local kicker = label(banner, "PARTIDA ENCERRADA", 12, MUTED, { Position = UDim2.fromOffset(100, 12), Size = UDim2.new(1, -200, 0, 16) })
local title = label(banner, "", 32, GOLD, { Font = Enum.Font.GothamBlack, Position = UDim2.fromOffset(100, 28), Size = UDim2.new(1, -200, 0, 40) })
local sub = label(banner, "", 14, Color3.fromRGB(190, 194, 212), { Font = Enum.Font.Gotham, Position = UDim2.fromOffset(100, 72), Size = UDim2.new(1, -200, 0, 20) })

-- "sua colocação" ----------------------------------------------------------------------------------------------------------
local you = make("Frame", { Name = "You", Position = UDim2.fromOffset(PAD, 114), Size = UDim2.new(1, -PAD * 2, 0, 54), BackgroundColor3 = Color3.fromRGB(24, 34, 54), BorderSizePixel = 0 }, panel)
corner(you, 10)
local youStroke = make("UIStroke", { Color = ACCENT, Thickness = 1.5, Transparency = 0.35 }, you)
local youBadge = make("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.fromOffset(38, 38), BackgroundColor3 = ACCENT, BorderSizePixel = 0 }, you)
corner(youBadge, 19)
local youRank = label(youBadge, "", 18, Color3.fromRGB(14, 16, 24), { Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBlack })
local youText = label(you, "", 17, TEXT, { Position = UDim2.fromOffset(62, 6), Size = UDim2.new(0, 250, 0, 24), TextXAlignment = Enum.TextXAlignment.Left })
local youSub = label(you, "", 12, MUTED, { Font = Enum.Font.Gotham, Position = UDim2.fromOffset(62, 30), Size = UDim2.new(0, 250, 0, 16), TextXAlignment = Enum.TextXAlignment.Left })

local chips = {}
local function chip(key: string, title_: string, x: number)
	local c = make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, x, 0.5, 0), Size = UDim2.fromOffset(86, 40), BackgroundColor3 = Color3.fromRGB(16, 22, 36), BorderSizePixel = 0 }, you)
	corner(c, 8)
	local v = label(c, "0", 17, TEXT, { Position = UDim2.fromOffset(0, 3), Size = UDim2.new(1, 0, 0, 20), Font = Enum.Font.GothamBlack })
	label(c, title_, 10, MUTED, { Position = UDim2.fromOffset(0, 23), Size = UDim2.new(1, 0, 0, 14) })
	chips[key] = v
end
chip("reward", "RECOMPENSA", -10)
chip("damage", "DANO", -102)
chip("kills", "ELIMINAÇÕES", -194)

-- tabela --------------------------------------------------------------------------------------------------------------------
local TABLE_TOP = 178
local header = make("Frame", { Name = "Header", Position = UDim2.fromOffset(PAD, TABLE_TOP), Size = UDim2.new(1, -PAD * 2, 0, 24), BackgroundTransparency = 1 }, panel)
for _, c in COLS do
	label(header, c.title, 11, MUTED, { Position = UDim2.fromOffset(c.x, 0), Size = UDim2.fromOffset(c.w, 24), TextXAlignment = c.align, Name = "H_" .. c.key })
end
make("Frame", { Position = UDim2.fromOffset(PAD, TABLE_TOP + 25), Size = UDim2.new(1, -PAD * 2, 0, 1), BackgroundColor3 = Color3.fromRGB(60, 64, 86), BorderSizePixel = 0 }, panel)

local list = make("ScrollingFrame", { Name = "List", Position = UDim2.fromOffset(PAD, TABLE_TOP + 30), Size = UDim2.new(1, -PAD * 2 + 8, 1, -(TABLE_TOP + 30 + 16)),
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, ScrollBarImageColor3 = Color3.fromRGB(110, 116, 150),
	CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
	VerticalScrollBarInset = Enum.ScrollBarInset.None }, panel)
make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, ROW_GAP) }, list)

local function clear()
	for _, c in list:GetChildren() do
		if c:IsA("GuiObject") then c:Destroy() end
	end
end

local function rankColor(n: number): Color3?
	if n == 1 then return GOLD elseif n == 2 then return SILVER elseif n == 3 then return BRONZE end
	return nil
end

local function ordinal(n: number): string
	return ("%dº"):format(n)
end

local function buildRow(i: number, p, best)
	local mine = p.Name == player.Name
	local podium = rankColor(p.Placement)
	local bg = mine and MINE or (i % 2 == 1 and ROW_A or ROW_B)
	local row = make("Frame", { Name = "Row_" .. i, LayoutOrder = i, Size = UDim2.new(0, ROW_W, 0, ROW_H), BackgroundColor3 = bg, BorderSizePixel = 0 }, list)
	corner(row, 8)
	if mine then
		make("UIStroke", { Color = ACCENT, Thickness = 1.5, Transparency = 0.2 }, row)
	elseif p.Winner then
		make("UIStroke", { Color = GOLD, Thickness = 1.5, Transparency = 0.5 }, row)
	end
	if podium and not mine then
		-- faixa de cor na ponta esquerda (ouro/prata/bronze)
		local bar = make("Frame", { Size = UDim2.new(0, 4, 1, -12), Position = UDim2.fromOffset(0, 6), BackgroundColor3 = podium, BorderSizePixel = 0 }, row)
		corner(bar, 2)
	end

	-- colocação: medalha redonda nos 3 primeiros
	local rc = COLS[1]
	local badge = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, rc.x + rc.w / 2, 0.5, 0), Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = podium or Color3.fromRGB(44, 48, 66), BorderSizePixel = 0 }, row)
	corner(badge, 14)
	label(badge, tostring(p.Placement), 14, podium and Color3.fromRGB(20, 20, 28) or MUTED, { Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBlack })

	-- nome (+ coroa do vencedor, etiqueta VOCÊ)
	local nc = COLS[2]
	local nameX = nc.x
	if p.Winner then
		make("ImageLabel", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, nc.x, 0.5, 0), Size = UDim2.fromOffset(18, 18), BackgroundTransparency = 1,
			Image = Icons.Get("Crown"), ImageColor3 = GOLD }, row)
		nameX += 22
	end
	local tagW = mine and 44 or 0
	label(row, p.Name, 15, p.Winner and GOLD or TEXT, { Position = UDim2.fromOffset(nameX, 0), Size = UDim2.fromOffset(nc.w - (nameX - nc.x) - tagW, ROW_H),
		TextXAlignment = Enum.TextXAlignment.Left })
	if mine then
		local tag = make("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(0, nc.x + nc.w, 0.5, 0), Size = UDim2.fromOffset(40, 18), BackgroundColor3 = ACCENT, BorderSizePixel = 0 }, row)
		corner(tag, 9)
		label(tag, "VOCÊ", 10, Color3.fromRGB(12, 16, 26), { Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBlack })
	end

	-- números (zero fica apagado; o melhor da coluna fica em destaque)
	local function number(col, value: number, prefix: string?, hot: boolean?, color: Color3?)
		local text = (prefix or "") .. tostring(value)
		local c = hot and GOLD or (value == 0 and Color3.fromRGB(96, 102, 126) or (color or TEXT))
		label(row, text, 15, c, { Font = hot and Enum.Font.GothamBlack or Enum.Font.GothamMedium, Position = UDim2.fromOffset(col.x, 0), Size = UDim2.fromOffset(col.w, ROW_H) })
	end
	number(COLS[3], p.Kills, nil, p.Kills > 0 and p.Kills == best.Kills)
	number(COLS[4], p.Damage, nil, p.Damage > 0 and p.Damage == best.Damage)
	number(COLS[5], p.CardsCollected)
	number(COLS[6], p.Reward, "+", false, Color3.fromRGB(255, 226, 130))

	-- poderes: um ícone por poder usado
	local pc = COLS[7]
	local ids = p.PowersUsed or {}
	if #ids == 0 then
		label(row, "—", 15, Color3.fromRGB(96, 102, 126), { Position = UDim2.fromOffset(pc.x, 0), Size = UDim2.fromOffset(pc.w, ROW_H) })
	else
		local shown = math.min(#ids, MAX_ICONS)
		local size, gap = 28, 6
		local total = shown * size + (shown - 1) * gap
		local x0 = pc.x + (pc.w - total) / 2
		for k = 1, shown do
			local id = ids[k]
			local def = PowerRegistry.Get(id)
			local holder = make("Frame", { Name = "Power_" .. tostring(id), Position = UDim2.fromOffset(x0 + (k - 1) * (size + gap), (ROW_H - size) / 2), Size = UDim2.fromOffset(size, size),
				BackgroundColor3 = Color3.fromRGB(14, 16, 24), BorderSizePixel = 0 }, row)
			corner(holder, 7)
			make("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Image = Icons.ForPower(id), ImageColor3 = Icons.PowerTint(id, Color3.new(1, 1, 1)),
				Name = def and def.Name or tostring(id) }, holder)
			corner(holder:FindFirstChildOfClass("ImageLabel"), 7)
		end
	end
	return row
end

local currentTween
local function show(result)
	clear()
	local winners = result.Winners or {}
	if #winners > 0 then
		kicker.Text = #winners > 1 and "VENCEDORES" or "VENCEDOR"
		title.Text = table.concat(winners, ", ")
		title.TextColor3 = GOLD
	else
		kicker.Text = "PARTIDA ENCERRADA"
		title.Text = "EMPATE"
		title.TextColor3 = TEXT
	end
	local dur = tonumber(result.Duration) or 0
	sub.Text = ("Modo %s  •  duração %d:%02d  •  %d jogadores"):format(tostring(result.Mode), dur // 60, dur % 60, #result.Players)

	local best = { Kills = 0, Damage = 0 }
	local mineData, mineIndex
	for i, p in result.Players do
		if p.Kills > best.Kills then best.Kills = p.Kills end
		if p.Damage > best.Damage then best.Damage = p.Damage end
		if p.Name == player.Name then mineData, mineIndex = p, i end
	end

	if mineData then
		you.Visible = true
		local col = rankColor(mineData.Placement) or ACCENT
		youBadge.BackgroundColor3 = col
		youStroke.Color = col
		youRank.Text = tostring(mineData.Placement)
		if mineData.Winner then
			youText.Text = "Você venceu!"
		else
			youText.Text = ("Você ficou em %s de %d"):format(ordinal(mineData.Placement), #result.Players)
		end
		youSub.Text = mineData.CardsCollected > 0 and ("%d carta%s coletada%s"):format(mineData.CardsCollected, mineData.CardsCollected == 1 and "" or "s", mineData.CardsCollected == 1 and "" or "s") or "Sua partida"
		chips.kills.Text = tostring(mineData.Kills)
		chips.damage.Text = tostring(mineData.Damage)
		chips.reward.Text = "+" .. tostring(mineData.Reward)
	else
		you.Visible = false
	end

	for i, p in result.Players do
		buildRow(i, p, best)
	end
	list.CanvasPosition = Vector2.zero
	gui.Enabled = true

	-- se o jogador ficou lá embaixo, rola a lista até ele (a linha dele já está destacada)
	if mineIndex then
		task.defer(function()
			local rowTop = (mineIndex - 1) * (ROW_H + ROW_GAP)
			local view = list.AbsoluteSize.Y / math.max(scale.Scale, 0.01)
			if rowTop + ROW_H > view then
				list.CanvasPosition = Vector2.new(0, math.max(0, rowTop - (view - ROW_H) / 2))
			end
		end)
	end

	-- entrada suave
	if currentTween then currentTween:Cancel() end
	panel.Position = UDim2.fromScale(0.5, 0.53)
	currentTween = TweenService:Create(panel, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = UDim2.fromScale(0.5, 0.5) })
	currentTween:Play()
end

Remotes:WaitForChild("MatchState").OnClientEvent:Connect(function(state, _endsAt, _alive, result)
	if state == "Result" and type(result) == "table" and type(result.Players) == "table" then
		show(result)
	else
		gui.Enabled = false
	end
end)

return {}
