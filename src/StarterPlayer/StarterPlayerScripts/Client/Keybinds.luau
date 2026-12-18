-- Teclas das ações do jogo no PC (troca em Configurações > Controles). Cada sistema pergunta aqui qual é a tecla da ação:
--   CastController (poderes), ConsumableController (consumíveis: teclas 1 a 4), CombatController (defender), Crouching e LXSTRZG_Movement/Input (esquiva, agachar, correr, gancho),
--   MapUI (mapa), InventoryPanel (mochila), LootService (coletar: ProximityPrompt, ajustado no cliente em LootKey).
-- Só presentação/entrada do jogador local: o servidor continua decidindo tudo. As teclas valem enquanto você está no jogo
-- (como as posições do layout).
local UserInputService = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")

local Signal = require(RS.Shared.Utilities.Signal)

local K = Enum.KeyCode

local Keybinds = { Changed = Signal.new() } -- Changed:Fire(actionId?)  (nil = várias de uma vez)

-- ordem = ordem da lista nas configurações
Keybinds.Actions = {
	{ Id = "Cast1", Label = "Poder 1", Default = K.Q },
	{ Id = "Cast2", Label = "Poder 2", Default = K.E },
	{ Id = "Cast3", Label = "Poder 3", Default = K.R },
	{ Id = "Dodge", Label = "Esquiva / Dash", Default = K.C },
	{ Id = "Crouch", Label = "Agachar / Deslizar", Default = K.X },
	{ Id = "Run", Label = "Correr", Default = K.LeftShift },
	{ Id = "Hook", Label = "Gancho", Default = K.G },
	{ Id = "Heavy", Label = "Golpe pesado", Default = K.V },
	{ Id = "Block", Label = "Defender", Default = K.F },
	{ Id = "Loot", Label = "Coletar (segurar)", Default = K.F },
	{ Id = "Map", Label = "Mapa (ampliar)", Default = K.M },
	{ Id = "Bag", Label = "Mochila", Default = K.B },
	{ Id = "Use1", Label = "Consumível 1", Default = K.One },
	{ Id = "Use2", Label = "Consumível 2", Default = K.Two },
	{ Id = "Use3", Label = "Consumível 3", Default = K.Three },
	{ Id = "Use4", Label = "Consumível 4", Default = K.Four },
}

-- Defender e Coletar podem dividir a tecla (é o padrão: F); qualquer outra repetição troca as duas ações de lugar.
local SHARED_OK = { Block = "Loot", Loot = "Block" }

-- Teclas que o jogo/Roblox já usa e não podem ser atribuídas.
local RESERVED = {
	[K.Escape] = true, [K.W] = true, [K.A] = true, [K.S] = true, [K.D] = true, [K.Space] = true, [K.Tab] = true,
	[K.Return] = true, [K.Backspace] = true, [K.Delete] = true, [K.Up] = true, [K.Down] = true, [K.Left] = true, [K.Right] = true,
	[K.Slash] = true, [K.Backquote] = true, [K.LeftSuper] = true, [K.RightSuper] = true, [K.Unknown] = true,
}

local SHORT = {
	LeftShift = "Shift", RightShift = "R-Shift", LeftControl = "Ctrl", RightControl = "R-Ctrl", LeftAlt = "Alt", RightAlt = "R-Alt",
	CapsLock = "Caps", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
	Comma = ",", Period = ".", Semicolon = ";", Quote = "'", LeftBracket = "[", RightBracket = "]", BackSlash = "\\", Minus = "-", Equals = "=",
	KeypadZero = "N0", KeypadOne = "N1", KeypadTwo = "N2", KeypadThree = "N3", KeypadFour = "N4", KeypadFive = "N5", KeypadSix = "N6",
	KeypadSeven = "N7", KeypadEight = "N8", KeypadNine = "N9", Insert = "Ins", PageUp = "PgUp", PageDown = "PgDn", Home = "Home", End = "End",
}

local byId: { [string]: any } = {}
local current: { [string]: Enum.KeyCode } = {}
for _, a in Keybinds.Actions do
	byId[a.Id] = a
	current[a.Id] = a.Default
end

function Keybinds.Get(id: string): Enum.KeyCode
	return current[id] or Enum.KeyCode.Unknown
end

function Keybinds.Default(id: string): Enum.KeyCode
	local a = byId[id]
	return a and a.Default or Enum.KeyCode.Unknown
end

function Keybinds.KeyName(key: Enum.KeyCode): string
	return SHORT[key.Name] or key.Name
end

-- texto curto para mostrar na tela (ex.: "Q", "Shift")
function Keybinds.Label(id: string): string
	return Keybinds.KeyName(Keybinds.Get(id))
end

function Keybinds.IsAllowed(key: Enum.KeyCode): boolean
	return not RESERVED[key]
end

-- a entrada é a tecla da ação?
function Keybinds.Matches(id: string, input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == current[id]
end

-- Troca a tecla de uma ação. Se outra ação já usa a tecla, as duas trocam de lugar.
-- Retorna ok, mensagem (qual ação foi trocada ou o motivo da recusa).
function Keybinds.Set(id: string, key: Enum.KeyCode): (boolean, string?)
	local a = byId[id]
	if not a then return false, "ação desconhecida" end
	if not Keybinds.IsAllowed(key) then return false, "essa tecla é reservada" end
	local old = current[id]
	if old == key then return true, nil end
	local swapped
	for _, other in Keybinds.Actions do
		if other.Id ~= id and current[other.Id] == key and SHARED_OK[id] ~= other.Id then
			current[other.Id] = old
			swapped = other
			break
		end
	end
	current[id] = key
	Keybinds.Changed:Fire(id)
	if swapped then
		Keybinds.Changed:Fire(swapped.Id)
		return true, ("%s ficou com %s"):format(swapped.Label, Keybinds.KeyName(old))
	end
	return true, nil
end

function Keybinds.Reset(id: string?)
	if id then
		local a = byId[id]
		if a and current[id] ~= a.Default then
			-- (o padrão pode estar com outra ação: ela troca de lugar)
			Keybinds.Set(id, a.Default)
		end
		return
	end
	for _, a in Keybinds.Actions do current[a.Id] = a.Default end
	Keybinds.Changed:Fire(nil)
end

-- só faz sentido mostrar a troca de teclas em quem tem teclado (PC)
function Keybinds.Available(): boolean
	return UserInputService.KeyboardEnabled and not (UserInputService.TouchEnabled and not UserInputService.MouseEnabled)
end

return Keybinds
