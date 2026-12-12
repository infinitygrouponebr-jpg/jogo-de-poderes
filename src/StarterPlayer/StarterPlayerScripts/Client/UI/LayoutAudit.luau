-- Ferramenta de desenvolvimento: verifica sobreposição e elementos fora da tela no layout atual.
-- Força a exibição dos elementos temporários (avisos, painéis laterais) para auditar o pior caso.
-- Uso (cliente): print(require(...UI.LayoutAudit).Run())
local Players = game:GetService("Players")

local LayoutAudit = {}

local player = Players.LocalPlayer

-- Elementos que podem aparecer ao mesmo tempo durante a partida (não podem se sobrepor).
local HUD_SET = {
	{ "HUD", "Vitals" }, { "HUD", "Slot1" }, { "HUD", "Slot2" }, { "HUD", "Slot3" }, { "HUD", "Consumables" }, { "SettingsButton", "Gear" }, { "HUD", "Match" }, { "HUD", "Feed" }, { "ZoneUI", "ZoneLabel" }, { "ZoneUI", "ZoneWarning" }, { "LootUI", "TextLabel" },
	{ "CardsPanel", "Frame" }, { "InventoryButton", "OpenInventory" }, { "CombatStatusUI", "StatusRow" }, { "CombatStatusUI", "CastBar" },
	{ "CombatButtons", "Attack" }, { "CombatButtons", "Block" }, { "MovementTouch", "Dodge" }, { "MovementTouch", "Hook" }, { "TouchGui", "JumpButton" },
}
-- Painéis modais: precisam caber na tela.
local MODAL_SET = {
	{ "InventoryPanel", "Frame" }, { "EvolutionPanel", "Frame" }, { "ResultUI", "Frame" },
}

local function find(guiName: string, childName: string): GuiObject?
	local gui = player.PlayerGui:FindFirstChild(guiName)
	if not gui then return nil end
	local obj = gui:FindFirstChild(childName, true)
	return obj and obj:IsA("GuiObject") and obj or nil
end

local function rectOf(o: GuiObject)
	-- AbsolutePosition é relativo à origem abaixo do inset da barra superior
	local p, s = o.AbsolutePosition + game:GetService("GuiService"):GetGuiInset(), o.AbsoluteSize
	return { x1 = p.X, y1 = p.Y, x2 = p.X + s.X, y2 = p.Y + s.Y }
end

local function overlap(a, b): number
	local w = math.min(a.x2, b.x2) - math.max(a.x1, b.x1)
	local h = math.min(a.y2, b.y2) - math.max(a.y1, b.y1)
	return (w > 1 and h > 1) and w * h or 0
end

-- Retorna { Viewport, Issues = {string}, Rects = {name = rect} }
function LayoutAudit.Run()
	local cam = workspace.CurrentCamera
	local vp = cam.ViewportSize
	local issues, rects = {}, {}
	local restore = {}

	-- força o pior caso visível
	local function force(o: GuiObject?)
		if o and not o.Visible then
			table.insert(restore, o)
			o.Visible = true
		end
	end
	force(find("CardsPanel", "Frame"))
	force(find("CombatStatusUI", "CastBar"))
	force(find("LootUI", "TextLabel"))
	local zoneGui = player.PlayerGui:FindFirstChild("ZoneUI")
	if zoneGui then zoneGui:SetAttribute("AuditForce", true) end
	local panelsForced = {}
	for _, guiName in { "InventoryPanel", "EvolutionPanel", "ResultUI" } do
		local g = player.PlayerGui:FindFirstChild(guiName)
		if g and g:IsA("ScreenGui") and not g.Enabled then
			g.Enabled = true
			table.insert(panelsForced, g)
		end
	end
	task.wait(0.1)

	local function collect(set, label)
		local list = {}
		for _, ref in set do
			local o = find(ref[1], ref[2])
			if o and o.Visible then
				local name = ref[1] .. "." .. ref[2]
				local r = rectOf(o)
				rects[name] = r
				table.insert(list, { name = name, rect = r })
				if r.x1 < -1 or r.y1 < -1 or r.x2 > vp.X + 1 or r.y2 > vp.Y + 1 then
					table.insert(issues, ("%s fora da tela (%.0f,%.0f)-(%.0f,%.0f) em %dx%d"):format(name, r.x1, r.y1, r.x2, r.y2, vp.X, vp.Y))
				end
			end
		end
		return list
	end

	local hud = collect(HUD_SET, "hud")
	for i = 1, #hud do
		for j = i + 1, #hud do
			local area = overlap(hud[i].rect, hud[j].rect)
			if area > 0 then
				table.insert(issues, ("%s sobrepõe %s (%d px²)"):format(hud[i].name, hud[j].name, area))
			end
		end
	end
	collect(MODAL_SET, "modal")

	-- alvos de toque mínimos
	local btn = find("InventoryButton", "OpenInventory")
	if btn and (btn.AbsoluteSize.X < 44 or btn.AbsoluteSize.Y < 44) then
		table.insert(issues, ("botão de inventário pequeno: %dx%d"):format(btn.AbsoluteSize.X, btn.AbsoluteSize.Y))
	end

	if zoneGui then zoneGui:SetAttribute("AuditForce", nil) end
	for _, o in restore do o.Visible = false end
	for _, g in panelsForced do g.Enabled = false end
	return { Viewport = vp, Issues = issues, Rects = rects }
end

return LayoutAudit
