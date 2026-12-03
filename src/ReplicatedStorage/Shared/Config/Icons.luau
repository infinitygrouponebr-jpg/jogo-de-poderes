-- Ícones da interface (Free Icon Pack v3.1 © gvesster — uso permitido neste projeto; proibido revender/redistribuir).
-- Versões "White" são tingidas por ImageColor3; "Chest" e "Coin" são coloridos. Para trocar um ícone, troque só o id aqui.
local ids = {
	Attack = "rbxassetid://97694772830035", Defense = "rbxassetid://84100389896793", Mobility = "rbxassetid://99909684022712",
	Control = "rbxassetid://129790996783201", Fire = "rbxassetid://117247285807242", Lightning = "rbxassetid://88514264422326",
	Heart = "rbxassetid://100827688009733", Shoe = "rbxassetid://126427455991594", Target = "rbxassetid://130137131928468",
	BrokenHeart = "rbxassetid://105321130795547", Upgrade = "rbxassetid://101521550842246", Teleport = "rbxassetid://90097170621664",
	Hammer = "rbxassetid://104626651287795", Star = "rbxassetid://129154793271251", Settings = "rbxassetid://110854497585043",
	Backpack = "rbxassetid://128376820345759", Stats = "rbxassetid://121634555290249", SoundOn = "rbxassetid://120327772472764",
	SoundOff = "rbxassetid://101680812396744", Trash = "rbxassetid://96393111840525", Trophy = "rbxassetid://125285740620225",
	Crown = "rbxassetid://113160131354861", Medal = "rbxassetid://83222867015462", Pin = "rbxassetid://136180726714021",
	Clock = "rbxassetid://138564352504899", Lock = "rbxassetid://85982990233730", Trade = "rbxassetid://71935526089029",
	Bomb = "rbxassetid://115473461519327", Key = "rbxassetid://129294978156536", Potion = "rbxassetid://81273326726038",
	Crystal = "rbxassetid://131325930870621", Chest = "rbxassetid://99110572365531", Coin = "rbxassetid://76087836972144",
	Box = "rbxassetid://128376820345759", MusicOn = "rbxassetid://75689399242788", MusicOff = "rbxassetid://73668369210664",
	Wheel = "rbxassetid://74866828726127", Save = "rbxassetid://73961839131150", Verify = "rbxassetid://78615241823005",
	Rebirth = "rbxassetid://133729339080141", Close = "rbxassetid://113381934807376", Plus = "rbxassetid://118734993143205",
	Minus = "rbxassetid://138649434874943", Info = "rbxassetid://118099839165322", Skull = "rbxassetid://107760030489183",
	Hoverboard = "rbxassetid://111878116429224",
	-- ícones próprios dos controles (brancos, tingíveis)
	TouchAttack = "rbxassetid://76415951410867", TouchDefense = "rbxassetid://101157172242137", TouchDodge = "rbxassetid://95704785772149",
	TouchHook = "rbxassetid://100565180205494", ElectricFist = "rbxassetid://78828144664547", Singularity = "rbxassetid://100635283596891",
}

local powerIcons = {
	ElectricFist = "ElectricFist", ElectricDash = "Mobility", Teleport = "Teleport", IcePrison = "Lock", RepulsionWave = "Control", Fireball = "Fire",
	ElectricLance = "Lightning", SeismicBlast = "Hammer", Singularity = "Singularity", Reflection = "Trade",
}

local statIcons = {
	Health = "Heart", Resist = "Defense", Speed = "Shoe", Energy = "Lightning", Regen = "Upgrade", Precision = "Target", Lifesteal = "BrokenHeart",
}

local Icons = {}

function Icons.Get(key: string): string
	return ids[key] or ""
end

function Icons.ForPower(powerId: string): string
	return ids[powerIcons[powerId] or "Star"] or ""
end

function Icons.ForCategory(category: string): string
	return ids[category] or ""
end

function Icons.ForStat(stat: string): string
	return ids[statIcons[stat] or "Star"] or ""
end

-- Todos os ids (usado para pré-carregar)
function Icons.All(): { string }
	local list = {}
	for _, id in ids do table.insert(list, id) end
	return list
end

return Icons
