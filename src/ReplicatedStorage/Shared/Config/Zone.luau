-- Zona segura (independente do mapa). Cada fase: espera (zona marcada), depois encolhe até o novo raio.
-- O novo círculo sempre fica dentro do anterior. Valores iniciais de teste.
local Loot = require(script.Parent.Loot)

return {
	Initial = { Center = Loot.Area.Center, Radius = Loot.Area.Radius },
	TickSeconds = 1,       -- frequência da checagem de dano (1 Hz, não por frame)
	Phases = {
		{ Hold = 40, Shrink = 35, Radius = 120, Damage = 1.5 },
		{ Hold = 30, Shrink = 30, Radius = 80,  Damage = 3 },
		{ Hold = 25, Shrink = 25, Radius = 45,  Damage = 5 },
		{ Hold = 20, Shrink = 20, Radius = 20,  Damage = 8 },
		{ Hold = 15, Shrink = 15, Radius = 6,   Damage = 12 },
	},
}
